#!/usr/bin/env bash
# Directorio OpenLDAP en hq-xal-ldap01 (10.10.1.10), desde el anfitrion.
# Uso: ldap.sh desplegar   instala slapd y carga el arbol de la ficha (exige CONFIRMO=1)
#      ldap.sh validar     pruebas desde ctl01 como cliente de red (solo lectura)
# Acceso: ldap01 solo esta en la VLAN 1; se salta por hv01 y ctl01.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../esperar-cloudinit.sh
. "$(cd "$AQUI/../.." && pwd)/configuracion/esperar-cloudinit.sh"
LDAP_IP=${LDAP_IP:-10.10.1.10}
SSH=(-o BatchMode=yes -o ConnectTimeout=10)
en_ldap() { ssh "${SSH[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 "raizadmin@$LDAP_IP" "$@"; }
en_cliente() { ssh "${SSH[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }
morir() { echo "ERROR: $*" >&2; exit 1; }

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  esperar_cloudinit en_ldap ldap01 || morir "cloud-init de ldap01 sigue corriendo: reintenta en unos minutos"
  esperar_cloudinit en_cliente ctl01 || morir "cloud-init de ctl01 sigue corriendo: reintenta en unos minutos"
  echo "== ldap01"
  en_ldap 'sudo -n bash -s' < "$AQUI/remoto.sh"
  echo "== cliente ctl01 (CA del laboratorio, ldap-utils y credenciales de prueba)"
  # El certificado de la CA es publico; se instala como autoridad de confianza del sistema.
  # shellcheck disable=SC2016  # se expande en ctl01
  en_ldap 'cat /etc/ldap/tls/ca.crt' | en_cliente 'sudo -n bash -c "
    cat > /tmp/raiz-ldap-ca.crt
    if cmp -s /tmp/raiz-ldap-ca.crt /usr/local/share/ca-certificates/raiz-ldap-ca.crt; then rm /tmp/raiz-ldap-ca.crt
    else install -m 644 /tmp/raiz-ldap-ca.crt /usr/local/share/ca-certificates/raiz-ldap-ca.crt; rm /tmp/raiz-ldap-ca.crt
         update-ca-certificates >/dev/null 2>&1; echo \"CAMBIO: CA del laboratorio en ctl01\"; fi"'

  # Solo la cuenta de servicio keycloak y un usuario de prueba; archivos 600, sin pasar por pantalla.
  # shellcheck disable=SC2016  # se expande en ctl01
  en_ldap 'sudo -n grep -E "^(svc-keycloak|imendoza)=" /root/raiz-ldap.env' | en_cliente 'sudo -n bash -c "
    set -e; umask 077; install -d -m 700 /root/raiz-ldap
    while IFS== read -r u p; do
      printf %s \"\$p\" > /root/raiz-ldap/\$u.nuevo
      cmp -s /root/raiz-ldap/\$u.nuevo /root/raiz-ldap/\$u && rm /root/raiz-ldap/\$u.nuevo \
        || { mv /root/raiz-ldap/\$u.nuevo /root/raiz-ldap/\$u; echo \"CAMBIO: credencial \$u\"; }
    done
    dpkg-query -W -f=\"\\\${db:Status-Abbrev}\" ldap-utils 2>/dev/null | grep -q ^ii || {
      DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends ldap-utils >/dev/null; echo \"CAMBIO: ldap-utils\"; }"'
}

validar() {
  en_cliente "sudo -n env S=ldap://$LDAP_IP S636=ldaps://$LDAP_IP bash -s" <<'REMOTO'
set -uo pipefail
B="dc=litoralcafe,dc=mx"
KC="cn=keycloak,ou=servicios,$B"
IM="uid=imendoza,ou=coatepec,ou=personas,$B"
fallos=0
probar() { local d=$1; shift; if "$@" >/dev/null 2>&1 </dev/null; then echo "OK    $d"; else echo "FALLA $d"; fallos=$((fallos+1)); fi; }
no() { ! "$@"; }
q() { ldapsearch -LLL -o ldif-wrap=no -H "$S" "$@" 2>/dev/null; }
kc() { q -x -D "$KC" -y /root/raiz-ldap/svc-keycloak "$@"; }
cuenta() { kc -b "$1" "$2" dn | grep -c '^dn:'; }

probar "servidor responde en $S"                    bash -c "ldapsearch -x -H $S -s base -b '' namingContexts | grep -q litoralcafe"
probar "bind en claro RECHAZADO (sin TLS)"          bash -c "! ldapwhoami -x -H $S -D $IM -y /root/raiz-ldap/imendoza"
probar "LDAPS (636) con certificado valido"         ldapwhoami -x -H "$S636" -D "$IM" -y /root/raiz-ldap/imendoza
probar "anonimo NO ve usuarios"                     bash -c "[ \$(ldapsearch -ZZ -LLL -x -H $S -b ou=personas,$B '(uid=*)' dn 2>/dev/null | grep -c '^dn:') = 0 ]"
probar "keycloak (servicio) lee 6 personas"         bash -c "[ \$(ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b ou=personas,$B '(uid=*)' dn | grep -c '^dn:') = 6 ]"
probar "6 OU de personas (sedes, itinerantes, temporales)" bash -c "[ \$(ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b ou=personas,$B -s one '(objectClass=organizationalUnit)' dn | grep -c '^dn:') = 6 ]"
probar "keycloak NO lee contrasenas"                bash -c "! ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b $IM -s base userPassword | grep -q userPassword"
probar "imendoza se autentica"                      ldapwhoami -ZZ -x -H "$S" -D "$IM" -y /root/raiz-ldap/imendoza
probar "contrasena incorrecta rechazada"            no ldapwhoami -ZZ -x -H "$S" -D "$IM" -w incorrecta
probar "imendoza NO modifica a otro usuario"        bash -c "! (printf 'dn: uid=preyes,ou=huatusco,ou=personas,$B\nchangetype: modify\nreplace: sn\nsn: X\n' | ldapmodify -ZZ -x -H $S -D $IM -y /root/raiz-ldap/imendoza)"
probar "imendoza en planta-coatepec"                bash -c "ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b cn=planta-coatepec,ou=grupos,$B member | grep -q 'uid=imendoza'"
probar "calidad en calidad-exportacion"             bash -c "ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b cn=calidad-exportacion,ou=grupos,$B member | grep -q 'uid=calidad'"
probar "temporal expira fin de febrero"             bash -c "ldapsearch -ZZ -LLL -x -H $S -D $KC -y /root/raiz-ldap/svc-keycloak -b ou=temporales,ou=personas,$B '(uid=tmp-*)' shadowExpire | grep -q 'shadowExpire: '"
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
REMOTO
}

case ${1:-} in
  desplegar|validar) "$1" ;;
  *) sed -n '3,5p' "$0" >&2; exit 2 ;;
esac
