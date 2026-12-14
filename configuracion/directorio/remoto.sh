#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-ldap01 como root. OpenLDAP con el arbol de la ficha (F p.7).
# Idempotente: solo anade lo que falta. La administracion es por ldapi:/// como root (sin
# contrasena de administrador); las contrasenas de usuarios y cuentas de servicio se generan
# aqui y quedan en /root/raiz-ldap.env (600). Nunca se muestran.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
BASE="dc=litoralcafe,dc=mx"
SECRETOS=/root/raiz-ldap.env
FIN_COSECHA=2027-02-28        # expiracion de las cuentas temporales (fin de febrero, F p.7)
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
L() { ldapsearch -Q -LLL -o ldif-wrap=no -Y EXTERNAL -H ldapi:/// "$@"; }
existe() { L -b "$1" -s base dn >/dev/null 2>&1; }
anadir() { ldapadd -Q -Y EXTERNAL -H ldapi:/// >/dev/null; }

# ---------- 1. Paquetes (sin dejar contrasena de administrador) ----------
if ! dpkg-query -W -f='${db:Status-Abbrev}' slapd 2>/dev/null | grep -q '^ii'; then
  tmp=$(openssl rand -base64 24)
  debconf-set-selections <<EOF
slapd slapd/no_configuration boolean false
slapd slapd/domain string litoralcafe.mx
slapd shared/organization string Grupo Litoral Cafe
slapd slapd/purge_database boolean false
slapd slapd/move_old_database boolean true
slapd slapd/password1 password $tmp
slapd slapd/password2 password $tmp
EOF
  unset tmp
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends slapd ldap-utils
  printf 'slapd slapd/password1 password \nslapd slapd/password2 password \n' | debconf-set-selections
  cambio "paquetes: slapd ldap-utils"
fi
for p in ldap-utils openssl; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' \
    || { DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "$p"; cambio "paquete $p"; }
done
systemctl enable -q --now slapd

DB=$(L -b cn=config "(olcSuffix=$BASE)" dn | sed -n 's/^dn: //p')
[ -n "$DB" ] || morir "no hay base de datos con sufijo $BASE"

# ---------- 2. Sin contrasena de administrador y ACL ----------
if L -b "$DB" -s base olcRootPW | grep -q '^olcRootPW:'; then
  printf 'dn: %s\nchangetype: modify\ndelete: olcRootPW\n' "$DB" | ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null
  cambio "olcRootPW eliminado (administracion solo por ldapi como root)"
fi
ROOT='dn.exact=gidNumber=0+uidNumber=0,cn=peercred,cn=external,cn=auth'
ACL=(
  "{0}to * by $ROOT manage by * break"
  "{1}to attrs=userPassword,shadowLastChange by self write by dn.exact=\"cn=replicador,ou=servicios,$BASE\" read by anonymous auth by * none"
  "{2}to * by self read by dn.children=\"ou=servicios,$BASE\" read by users read by * none"
)
actual=$(L -b "$DB" -s base olcAccess | sed -n 's/^olcAccess: //p')
if [ "$actual" != "$(printf '%s\n' "${ACL[@]}")" ]; then
  { printf 'dn: %s\nchangetype: modify\nreplace: olcAccess\n' "$DB"
    for a in "${ACL[@]}"; do printf 'olcAccess: %s\n' "$a"; done; } | ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null
  cambio "ACL: sin lectura anonima; servicios y usuarios autenticados leen; contrasenas solo para autenticar"
fi

# ---------- 2b. TLS: CA propia del laboratorio, ldaps:/// y StartTLS; sin binds en claro ----------
TLS=/etc/ldap/tls
install -d -m 755 "$TLS"
if [ ! -f "$TLS/ca.key" ]; then
  openssl req -x509 -newkey rsa:3072 -nodes -days 3650 -subj "/O=Grupo Litoral Cafe/CN=RAIZ CA de laboratorio" \
    -keyout "$TLS/ca.key" -out "$TLS/ca.crt" 2>/dev/null
  chmod 600 "$TLS/ca.key"; cambio "CA del laboratorio (10 anos)"
fi
if [ ! -f "$TLS/ldap01.crt" ]; then
  openssl req -newkey rsa:2048 -nodes -subj "/CN=hq-xal-ldap01.int.litoralcafe.mx" \
    -keyout "$TLS/ldap01.key" -out "$TLS/ldap01.csr" 2>/dev/null
  printf 'subjectAltName=DNS:hq-xal-ldap01.int.litoralcafe.mx,DNS:hq-xal-ldap01,IP:10.10.1.10\nextendedKeyUsage=serverAuth\n' > "$TLS/ext.cnf"
  openssl x509 -req -in "$TLS/ldap01.csr" -CA "$TLS/ca.crt" -CAkey "$TLS/ca.key" -CAcreateserial \
    -days 825 -extfile "$TLS/ext.cnf" -out "$TLS/ldap01.crt" 2>/dev/null
  rm -f "$TLS/ldap01.csr" "$TLS/ext.cnf"; cambio "certificado de ldap01 (SAN con 10.10.1.10)"
fi
chown root:openldap "$TLS/ldap01.key"; chmod 640 "$TLS/ldap01.key"
if [ "$(L -b cn=config -s base olcTLSCertificateFile | sed -n 's/^olcTLSCertificateFile: //p')" != "$TLS/ldap01.crt" ]; then
  printf 'dn: cn=config\nchangetype: modify\nreplace: olcTLSCACertificateFile\nolcTLSCACertificateFile: %s\n-\nreplace: olcTLSCertificateFile\nolcTLSCertificateFile: %s\n-\nreplace: olcTLSCertificateKeyFile\nolcTLSCertificateKeyFile: %s\n-\nreplace: olcTLSProtocolMin\nolcTLSProtocolMin: 3.3\n' \
    "$TLS/ca.crt" "$TLS/ldap01.crt" "$TLS/ldap01.key" | ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null
  cambio "TLS en slapd (minimo TLS 1.2)"
fi
if ! grep -q '^SLAPD_SERVICES=.*ldaps:///' /etc/default/slapd; then
  sed -i 's|^SLAPD_SERVICES=.*|SLAPD_SERVICES="ldap:/// ldaps:/// ldapi:///"|' /etc/default/slapd
  systemctl restart slapd; cambio "slapd escucha tambien en ldaps:/// (636)"
fi
# ssf=56: exige cifrado en red (TLS da 128 o mas) y sigue aceptando ldapi local (71).
if [ "$(L -b "$DB" -s base olcSecurity | sed -n 's/^olcSecurity: //p')" != "ssf=56" ]; then
  printf 'dn: %s\nchangetype: modify\nreplace: olcSecurity\nolcSecurity: ssf=56\n' "$DB" | ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null
  cambio "olcSecurity ssf=56: sin binds ni busquedas en claro"
fi

# ---------- 3. Arbol de la ficha ----------
secreto() {   # contrasena del usuario (la genera la primera vez) -> hash SSHA
  local u=$1 p
  umask 077; touch "$SECRETOS"; chmod 600 "$SECRETOS"
  grep -q "^$u=" "$SECRETOS" || echo "$u=$(openssl rand -base64 18 | tr -d '/+=')" >> "$SECRETOS"
  p=$(sed -n "s/^$u=//p" "$SECRETOS")
  printf '%s' "$p" | slappasswd -T /dev/stdin
}
for ou in personas grupos servicios; do
  existe "ou=$ou,$BASE" || { printf 'dn: ou=%s,%s\nobjectClass: organizationalUnit\nou: %s\n' "$ou" "$BASE" "$ou" | anadir; cambio "ou=$ou"; }
done
for ou in xalapa coatepec huatusco cordoba itinerantes temporales; do
  dn="ou=$ou,ou=personas,$BASE"
  existe "$dn" || { printf 'dn: %s\nobjectClass: organizationalUnit\nou: %s\n' "$dn" "$ou" | anadir; cambio "$dn"; }
done

# uid:ou:nombre:apellido:grupos
PERSONAS="rsolis:xalapa:Renata:Solis:ti
imendoza:coatepec:Ivan:Mendoza:planta-coatepec
preyes:huatusco:Paola:Reyes:planta-huatusco
turibe:cordoba:Tomas:Uribe:planta-cordoba
calidad:itinerantes:Auditor:Calidad:calidad-exportacion
tmp-cosecha01:temporales:Temporal:Cosecha:planta-coatepec"
expira=$(( $(date -ud "$FIN_COSECHA" +%s) / 86400 ))
n=10000
while IFS=: read -r u ou nom ape _; do
  n=$((n+1))
  dn="uid=$u,ou=$ou,ou=personas,$BASE"
  existe "$dn" && continue
  extra=""
  [ "$ou" = temporales ] && extra="shadowExpire: $expira"$'\n'"description: Cuenta de cosecha; expira $FIN_COSECHA"
  anadir <<EOF
dn: $dn
objectClass: inetOrgPerson
objectClass: posixAccount
objectClass: shadowAccount
uid: $u
cn: $nom $ape
givenName: $nom
sn: $ape
mail: $u@lab.litoralcafe.mx
uidNumber: $n
gidNumber: 10000
homeDirectory: /nonexistent
loginShell: /usr/sbin/nologin
userPassword: $(secreto "$u")
${extra}
EOF
  cambio "$dn"
done <<<"$PERSONAS"

# replicador: lo usa la replica de solo lectura de Huatusco (syncrepl, sedes/xal/enlaces.sh ldap-replica); lee tambien
# los hashes de contrasena para que los usuarios puedan autenticarse contra la replica si ldap01 cae.
for s in keycloak nas replicador; do   # cuentas de servicio de solo lectura (bind) por aplicacion
  dn="cn=$s,ou=servicios,$BASE"
  existe "$dn" && continue
  anadir <<EOF
dn: $dn
objectClass: organizationalRole
objectClass: simpleSecurityObject
cn: $s
description: Cuenta de solo lectura para $s
userPassword: $(secreto "svc-$s")
EOF
  cambio "$dn"
done

for g in ti calidad-exportacion planta-coatepec planta-huatusco planta-cordoba; do
  dn="cn=$g,ou=grupos,$BASE"
  miembros=$(while IFS=: read -r u ou _ _ gs; do
    case ",$gs," in *",$g,"*) echo "uid=$u,ou=$ou,ou=personas,$BASE" ;; esac
  done <<<"$PERSONAS")
  if ! existe "$dn"; then
    { printf 'dn: %s\nobjectClass: groupOfNames\ncn: %s\n' "$dn" "$g"
      while read -r m; do printf 'member: %s\n' "$m"; done <<<"$miembros"; } | anadir
    cambio "$dn"
  else
    while read -r m; do
      L -b "$dn" -s base "(member=$m)" dn | grep -q '^dn:' && continue
      printf 'dn: %s\nchangetype: modify\nadd: member\nmember: %s\n' "$dn" "$m" | ldapmodify -Q -Y EXTERNAL -H ldapi:/// >/dev/null
      cambio "$m en $g"
    done <<<"$miembros"
  fi
done
echo "entradas=$(L -b "$BASE" dn | grep -c '^dn:') cambios=$cambios"
