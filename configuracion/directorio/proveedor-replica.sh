#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-ldap01 como root, DESPUES de remoto.sh (que crea cn=replicador y su ACL).
# Prepara ldap01 como proveedor de replicacion (syncprov) y emite el certificado de la replica con la CA del
# laboratorio. Por stdout entrega un tar (ca.crt, replica.crt, replica.key, replicador.pw) que el anfitrion pasa
# por tuberia a la replica sin mostrarlo. Los mensajes van a stderr. Entorno: REPLICA_IP, REPLICA_NOMBRE.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${REPLICA_IP:?}" "${REPLICA_NOMBRE:?}"
BASE="dc=litoralcafe,dc=mx"
TLS=/etc/ldap/tls
log() { echo "$*" >&2; }
L() { ldapsearch -Q -LLL -o ldif-wrap=no -Y EXTERNAL -H ldapi:/// "$@"; }
M() { ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null; }
DB=$(L -b cn=config "(olcSuffix=$BASE)" dn | sed -n 's/^dn: //p')
[ -n "$DB" ] || { log "ERROR: sin base $BASE"; exit 1; }

if ! L -b cn=config '(olcModuleLoad=*syncprov*)' dn | grep -q '^dn:'; then
  MOD=$(L -b cn=config '(objectClass=olcModuleList)' dn | sed -n 's/^dn: //p' | head -n1)
  printf 'dn: %s\nchangetype: modify\nadd: olcModuleLoad\nolcModuleLoad: syncprov\n' "$MOD" | M
  log "CAMBIO: modulo syncprov"
fi
if ! L -b "$DB" '(objectClass=olcSyncProvConfig)' dn | grep -q '^dn:'; then
  printf 'dn: olcOverlay=syncprov,%s\nobjectClass: olcOverlayConfig\nobjectClass: olcSyncProvConfig\nolcOverlay: syncprov\nolcSpCheckpoint: 100 10\nolcSpSessionLog: 100\n' "$DB" \
    | ldapadd -Q -Y EXTERNAL -H ldapi:/// >/dev/null
  log "CAMBIO: overlay syncprov en $DB"
fi
for i in entryCSN entryUUID; do
  L -b "$DB" -s base olcDbIndex | grep -qi "^olcDbIndex: $i " || {
    printf 'dn: %s\nchangetype: modify\nadd: olcDbIndex\nolcDbIndex: %s eq\n' "$DB" "$i" | M; log "CAMBIO: indice $i"; }
done

# Certificado de la replica (SAN con su IP), firmado por la CA del laboratorio; se reemite solo si falta.
C=$TLS/replica-$REPLICA_NOMBRE
if [ ! -f "$C.crt" ]; then
  openssl req -newkey rsa:2048 -nodes -subj "/CN=$REPLICA_NOMBRE.int.litoralcafe.mx" -keyout "$C.key" -out "$C.csr" 2>/dev/null
  printf 'subjectAltName=DNS:%s.int.litoralcafe.mx,DNS:%s,IP:%s\nextendedKeyUsage=serverAuth\n' "$REPLICA_NOMBRE" "$REPLICA_NOMBRE" "$REPLICA_IP" > "$C.cnf"
  openssl x509 -req -in "$C.csr" -CA "$TLS/ca.crt" -CAkey "$TLS/ca.key" -CAcreateserial -days 825 -extfile "$C.cnf" -out "$C.crt" 2>/dev/null
  chmod 600 "$C.key"; rm -f "$C.csr" "$C.cnf"
  log "CAMBIO: certificado de $REPLICA_NOMBRE ($REPLICA_IP)"
fi
pw=$(sed -n 's/^svc-replicador=//p' /root/raiz-ldap.env)
[ -n "$pw" ] || { log "ERROR: falta svc-replicador (ejecuta antes remoto.sh)"; exit 1; }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
cp "$TLS/ca.crt" "$t/ca.crt"; cp "$C.crt" "$t/replica.crt"; cp "$C.key" "$t/replica.key"
(umask 077; printf '%s' "$pw" > "$t/replicador.pw"); unset pw
tar -C "$t" -cf - ca.crt replica.crt replica.key replicador.pw
