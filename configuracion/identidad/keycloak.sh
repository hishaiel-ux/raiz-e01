#!/usr/bin/env bash
# Identidad en hq-xal-idp01 (10.10.1.11): Keycloak federado con LDAP y Grafana con SSO.
# Uso: keycloak.sh desplegar   (exige CONFIRMO=1; requiere el LDAP de ldap.sh)
#      keycloak.sh validar     pruebas desde ctl01 como cliente de red
#      keycloak.sh navegador   instrucciones para probar el SSO desde tu navegador
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
IDP_IP=${IDP_IP:-10.10.1.11}
# Minutos de espera al primer arranque de Keycloak: mas sin KVM (perfil del equipo, SIN_KVM=1 en Intel).
ESPERA=${ESPERA_KEYCLOAK_MIN:-$([ "${SIN_KVM:-0}" = 1 ] && echo 45 || echo 10)}
# JVM de kcadm sin JIT cuando no hay KVM (incidente 40).
if [ -z "${KC_OPTS_CLI:-}" ] && [ "${SIN_KVM:-0}" = 1 ]; then KC_OPTS_CLI=-Xint; fi
KC_OPTS_CLI=${KC_OPTS_CLI:-}
SSH=(-o BatchMode=yes -o ConnectTimeout=10)
en_idp() { ssh "${SSH[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 "raizadmin@$IDP_IP" "$@"; }
en_ldap() { ssh "${SSH[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10 "$@"; }
en_cliente() { ssh "${SSH[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }
morir() { echo "ERROR: $*" >&2; exit 1; }

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  # Keycloak + PostgreSQL + Grafana piden hasta ~1150 MB (limites de compose). Solo en el primer despliegue.
  if ! en_idp 'sudo -n docker ps -q --filter name=raiz-identidad-keycloak 2>/dev/null | grep -q .'; then
    local libre; libre=$(en_idp "awk '/^MemAvailable:/{print int(\$2/1024)}' /proc/meminfo")
    [ "$libre" -ge 1300 ] || morir "idp01 solo tiene $libre MB disponibles (minimo 1300)"
  fi
  local tmp; tmp=$(en_idp mktemp -d)
  en_idp "cat > $tmp/compose.yaml" < "$RAIZ/contenedores/identidad/compose.yaml"
  en_ldap 'cat /etc/ldap/tls/ca.crt' | en_idp "cat > $tmp/ldap-ca.pem"     # certificado publico de la CA
  echo "== idp01"
  # La contrasena de la cuenta LDAP keycloak viaja de ldap01 a idp01 por stdin, sin mostrarse.
  # El script remoto va como archivo temporal porque stdin queda para la contrasena.
  en_idp "cat > $tmp/remoto.sh" < "$AQUI/remoto.sh"
  en_ldap 'sudo -n sed -n "s/^svc-keycloak=//p" /root/raiz-ldap.env' \
    | en_idp "sudo -n env ORIGEN=$tmp RAIZ_IP=$IDP_IP ESPERA_MIN=$ESPERA KC_OPTS_CLI=$KC_OPTS_CLI bash $tmp/remoto.sh; r=\$?; rm -rf $tmp; exit \$r"
  echo "== cliente ctl01 (credencial de rsolis para probar el MFA)"
  # shellcheck disable=SC2016  # se expande en ctl01
  en_ldap 'sudo -n sed -n "s/^rsolis=//p" /root/raiz-ldap.env' | en_cliente 'sudo -n bash -c "
    umask 077; tr -d \"\\n\" > /root/raiz-ldap/rsolis.nuevo     # sin salto de linea final (como imendoza)
    cmp -s /root/raiz-ldap/rsolis.nuevo /root/raiz-ldap/rsolis && rm /root/raiz-ldap/rsolis.nuevo \
      || { mv /root/raiz-ldap/rsolis.nuevo /root/raiz-ldap/rsolis; echo \"CAMBIO: credencial rsolis\"; }"'
}

validar() {
  # KC_K/KC_H/KC_G: otras URL (arquitectura distribuida: sedes/nube/identidad.sh validar)
  en_cliente "sudo -n env K=${KC_K:-http://$IDP_IP:8080} H=${KC_H:-http://$IDP_IP:9000} G=${KC_G:-http://$IDP_IP:3000} bash -s" <<'REMOTO'
set -uo pipefail
R=litoralcafe
T="$K/realms/$R/protocol/openid-connect/token"
export K H G R T          # las pruebas corren en bash -c hijos
fallos=0
probar() { local d=$1; shift; if "$@" >/dev/null 2>&1 </dev/null; then echo "OK    $d"; else echo "FALLA $d"; fallos=$((fallos+1)); fi; }
token() {   # usuario archivo_contrasena -> respuesta JSON del token
  curl -sS "$T" -d grant_type=password -d client_id=validacion -d scope=openid \
    --data-urlencode "username=$1" --data-urlencode "password@$2"
}
campo() { python3 -c "import json,sys,base64; d=json.load(sys.stdin); $1"; }
grupos() {   # grupos dentro del access_token
  token imendoza /root/raiz-ldap/imendoza | campo '
p=d["access_token"].split(".")[1]; p+="="*(-len(p)%4)
print(" ".join(json.loads(base64.urlsafe_b64decode(p))["groups"]))'
}
probar "Keycloak listo (/health/ready)"                  bash -c "curl -fsS $H/health/ready | grep -q UP"
probar "realm $R publica su configuracion OIDC"         bash -c "curl -fsS $K/realms/$R/.well-known/openid-configuration | grep -q issuer"
probar "imendoza (usuario LDAP) obtiene token"          bash -c "$(declare -f token campo); token imendoza /root/raiz-ldap/imendoza | campo 'assert \"access_token\" in d'"
probar "contrasena incorrecta rechazada"                bash -c "! curl -sS $T -d grant_type=password -d client_id=validacion -d username=imendoza -d password=incorrecta | grep -q access_token"
probar "el token incluye el grupo planta-coatepec"      bash -c "$(declare -f token campo grupos); grupos | grep -qw planta-coatepec"
# Sin TOTP registrado responde 'not fully set up'; con TOTP, 'invalid_grant'. En ambos casos: sin token.
probar "rsolis (TI) sin token solo con contrasena (MFA)"  bash -c "$(declare -f token campo); token rsolis /root/raiz-ldap/rsolis | campo 'assert \"access_token\" not in d and d.get(\"error\")'"
probar "Grafana responde"                               bash -c "curl -fsS $G/api/health | grep -q ok"
probar "Grafana redirige el inicio de sesion a Keycloak" bash -c "curl -sS -o /dev/null -w '%{redirect_url}' $G/login/generic_oauth | grep -q '$K/realms/$R/protocol/openid-connect/auth'"
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
REMOTO
}

navegador() {
  cat <<EOF
1. En tu terminal abre un proxy SOCKS a traves de ctl01 (dejalo abierto):
     ssh -N -D 1080 -J root@10.10.15.10 raizadmin@10.10.15.20
2. En Firefox: Ajustes > Red > Configuracion manual del proxy > SOCKS v5 127.0.0.1:1080.
3. Abre http://$IDP_IP:3000 y pulsa "Sign in with Keycloak (litoralcafe)".
4. Usuario LDAP de prueba: imendoza. Su contrasena la ves tu (no pasa por el asistente):
     ssh -t -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10 'sudo grep ^imendoza= /root/raiz-ldap.env'
5. Con la misma sesion, abre http://$IDP_IP:8080/realms/litoralcafe/account : no vuelve a pedir contrasena (SSO).
   rsolis (TI) debera registrar un TOTP la primera vez (MFA obligatorio).
EOF
}

case ${1:-} in
  desplegar|validar|navegador) "$1" ;;
  *) sed -n '3,6p' "$0" >&2; exit 2 ;;
esac
