#!/usr/bin/env bash
# Se ejecuta DENTRO de la replica (ben-hua-srv01) como root. OpenLDAP de solo lectura que copia el arbol de
# ldap01 por syncrepl (refreshAndPersist) sobre LDAPS. Mismas reglas que el proveedor: TLS obligatorio y ACL.
# Por stdin: el tar de proveedor-replica.sh. Entorno: PROVEEDOR (ldaps://10.10.1.10:636). Idempotente.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${PROVEEDOR:?}"
BASE="dc=litoralcafe,dc=mx"
TLS=/etc/ldap/tls
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
L() { ldapsearch -Q -LLL -o ldif-wrap=no -Y EXTERNAL -H ldapi:/// "$@"; }
M() { ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null; }

t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
tar -C "$t" -xf - || morir "no llego el paquete del proveedor"
for f in ca.crt replica.crt replica.key replicador.pw; do [ -s "$t/$f" ] || morir "falta $f"; done

if ! dpkg-query -W -f='${db:Status-Abbrev}' slapd 2>/dev/null | grep -q '^ii'; then
  tmp=$(openssl rand -base64 24)
  debconf-set-selections <<EOD
slapd slapd/no_configuration boolean false
slapd slapd/domain string litoralcafe.mx
slapd shared/organization string Grupo Litoral Cafe
slapd slapd/purge_database boolean false
slapd slapd/move_old_database boolean true
slapd slapd/password1 password $tmp
slapd slapd/password2 password $tmp
EOD
  unset tmp
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends slapd ldap-utils
  printf 'slapd slapd/password1 password \nslapd slapd/password2 password \n' | debconf-set-selections
  cambio "paquetes: slapd ldap-utils"
fi
systemctl enable -q --now slapd
DB=$(L -b cn=config "(olcSuffix=$BASE)" dn | sed -n 's/^dn: //p')
[ -n "$DB" ] || morir "sin base $BASE"

# Base vacia la primera vez: lo que creo debconf tiene otros entryUUID y chocaria con la copia del proveedor.
if [ ! -f /var/lib/ldap/.raiz-replica ]; then
  systemctl stop slapd
  find /var/lib/ldap -mindepth 1 -maxdepth 1 ! -name DB_CONFIG -delete
  touch /var/lib/ldap/.raiz-replica; chown -R openldap:openldap /var/lib/ldap
  systemctl start slapd; cambio "base local vaciada para la primera sincronizacion"
fi

install -d -m 755 "$TLS"
for f in ca.crt replica.crt; do cmp -s "$t/$f" "$TLS/$f" || { install -m 644 "$t/$f" "$TLS/$f"; cambio "$TLS/$f"; }; done
cmp -s "$t/replica.key" "$TLS/replica.key" || { install -m 640 -o root -g openldap "$t/replica.key" "$TLS/replica.key"; cambio "$TLS/replica.key"; }
if [ "$(L -b cn=config -s base olcTLSCertificateFile | sed -n 's/^olcTLSCertificateFile: //p')" != "$TLS/replica.crt" ]; then
  printf 'dn: cn=config\nchangetype: modify\nreplace: olcTLSCACertificateFile\nolcTLSCACertificateFile: %s\n-\nreplace: olcTLSCertificateFile\nolcTLSCertificateFile: %s\n-\nreplace: olcTLSCertificateKeyFile\nolcTLSCertificateKeyFile: %s\n-\nreplace: olcTLSProtocolMin\nolcTLSProtocolMin: 3.3\n' \
    "$TLS/ca.crt" "$TLS/replica.crt" "$TLS/replica.key" | M
  cambio "TLS en slapd"
fi
if ! grep -q '^SLAPD_SERVICES=.*ldaps:///' /etc/default/slapd; then
  sed -i 's|^SLAPD_SERVICES=.*|SLAPD_SERVICES="ldap:/// ldaps:/// ldapi:///"|' /etc/default/slapd
  systemctl restart slapd; cambio "slapd en ldaps:/// (636)"
fi
if L -b "$DB" -s base olcRootPW | grep -q '^olcRootPW:'; then
  printf 'dn: %s\nchangetype: modify\ndelete: olcRootPW\n' "$DB" | M; cambio "olcRootPW eliminado"
fi
ROOT='dn.exact=gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth'
ACL=(
  "{0}to * by $ROOT manage by * break"
  "{1}to attrs=userPassword,shadowLastChange by self read by anonymous auth by * none"
  "{2}to * by self read by dn.children=\"ou=servicios,$BASE\" read by users read by * none"
)
if [ "$(L -b "$DB" -s base olcAccess | sed -n 's/^olcAccess: //p')" != "$(printf '%s\n' "${ACL[@]}")" ]; then
  { printf 'dn: %s\nchangetype: modify\nreplace: olcAccess\n' "$DB"; for a in "${ACL[@]}"; do printf 'olcAccess: %s\n' "$a"; done; } | M
  cambio "ACL (iguales al proveedor; la replica es de solo lectura)"
fi
for i in entryCSN entryUUID; do
  L -b "$DB" -s base olcDbIndex | grep -qi "^olcDbIndex: $i " || {
    printf 'dn: %s\nchangetype: modify\nadd: olcDbIndex\nolcDbIndex: %s eq\n' "$DB" "$i" | M; cambio "indice $i"; }
done
PW=$(cat "$t/replicador.pw")
SR="rid=001 provider=$PROVEEDOR bindmethod=simple binddn=\"cn=replicador,ou=servicios,$BASE\" credentials=$PW searchbase=\"$BASE\" scope=sub schemachecking=on type=refreshAndPersist retry=\"30 +\" tls_cacert=$TLS/ca.crt tls_reqcert=demand"
unset PW
# slapd reescribe olcSyncrepl con su propio orden: se compara una huella de lo aplicado, no el texto.
HUELLA=$(printf '%s' "$SR" | sha256sum | cut -c1-64)
if [ "$(cat /etc/ldap/.raiz-syncrepl 2>/dev/null)" != "$HUELLA" ] || ! L -b "$DB" -s base olcSyncrepl | grep -q '^olcSyncrepl:'; then
  printf 'dn: %s\nchangetype: modify\nreplace: olcSyncrepl\nolcSyncrepl: %s\n-\nreplace: olcUpdateRef\nolcUpdateRef: %s\n' "$DB" "$SR" "$PROVEEDOR" | M
  (umask 077; echo "$HUELLA" > /etc/ldap/.raiz-syncrepl)
  cambio "syncrepl desde $PROVEEDOR (credencial no se muestra)"
fi
unset SR
if [ "$(L -b "$DB" -s base olcSecurity | sed -n 's/^olcSecurity: //p')" != "ssf=56" ]; then
  printf 'dn: %s\nchangetype: modify\nreplace: olcSecurity\nolcSecurity: ssf=56\n' "$DB" | M; cambio "olcSecurity ssf=56"
fi
n=0
for _ in $(seq 30); do
  n=$(L -b "ou=personas,$BASE" '(uid=*)' dn 2>/dev/null | grep -c '^dn:' || true)
  [ "$n" -ge 6 ] && break; sleep 4
done
echo "personas_replicadas=$n cambios=$cambios"
[ "$n" -ge 6 ] || morir "la replica no recibio el arbol (revisa la ruta hacia ldap01 y el certificado)"
