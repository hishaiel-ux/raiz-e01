#!/usr/bin/env bash
# Identidad en la nube (arquitectura distribuida): Keycloak + PostgreSQL en nube-app01, publicado por el Caddy del
# portal en https://<fqdn>/sso, federado con el OpenLDAP de Xalapa (ldap01) y su replica de Huatusco (srv01).
# Sustituye a idp01 (que quedaba en hv02): Keycloak corre en una CPU real (sin TCG) y su caida ya no depende de un equipo.
# Uso: sedes/nube/identidad.sh desplegar   (CONFIRMO=1; requiere ldap01 y el tunel)
#      sedes/nube/identidad.sh validar     pruebas desde ctl01 (las mismas 8 de keycloak.sh, con las URL nuevas)
set -euo pipefail
SEDES=$(cd "$(dirname "$0")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
NUBE=$RAIZ/aprovisionamiento/nube
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
# shellcheck disable=SC1090
[ ! -f "$SECRETS" ] || . "$SECRETS"
morir() { echo "ERROR: $*" >&2; exit 1; }
salida() { (cd "$NUBE" && tofu output -raw "$1" 2>/dev/null); }
IP=$(salida ip_publica) || morir "no hay nube desplegada"
FQDN=$(salida fqdn)
KC_PUBLICO=https://$FQDN/sso
NUBE_IP=10.20.1.10
LDAP_URLS="ldaps://10.10.1.10:636 ldaps://10.10.33.10:636"
S=(-o BatchMode=yes -o ConnectTimeout=10)
en_nube() { ssh "${S[@]}" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP" "$@"; }
en_ldap() { ssh "${S[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10 "$@"; }
en_ctl()  { ssh "${S[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  local tmp; tmp=$(en_nube mktemp -d)
  en_nube "cat > $tmp/compose.yaml" < "$RAIZ/contenedores/identidad/compose.nube.yaml"
  en_ldap 'cat /etc/ldap/tls/ca.crt' | en_nube "cat > $tmp/ldap-ca.pem"
  en_nube "cat > $tmp/remoto.sh" < "$RAIZ/configuracion/identidad/remoto.sh"
  # Dentro de la VM, el nombre publico apunta a ella misma (Caddy local), sin depender del retorno por Internet.
  en_nube "grep -q ' $FQDN\$' /etc/hosts || echo '$NUBE_IP $FQDN' | sudo -n tee -a /etc/hosts >/dev/null"
  echo "== Keycloak en la nube ($KC_PUBLICO)"
  en_ldap 'sudo -n sed -n "s/^svc-keycloak=//p" /root/raiz-ldap.env' \
    | en_nube "sudo -n env ORIGEN=$tmp RAIZ_IP=$NUBE_IP KC_RUTA=/sso KC_PUBLICO='$KC_PUBLICO' LDAP_URL='$LDAP_URLS' \
        GRAFANA_URL=http://10.10.33.10:3000 MON_PUBLICO=true SIN_GRAFANA=1 ESPERA_MIN=10 \
        bash $tmp/remoto.sh; r=\$?; rm -rf $tmp; exit \$r"
  echo "== cliente ctl01 (credencial de rsolis para probar el MFA)"
  # shellcheck disable=SC2016  # se expande en ctl01
  en_ldap 'sudo -n sed -n "s/^rsolis=//p" /root/raiz-ldap.env' | en_ctl 'sudo -n bash -c "
    umask 077; install -d -m 700 /root/raiz-ldap; tr -d \"\\n\" > /root/raiz-ldap/rsolis.nuevo
    cmp -s /root/raiz-ldap/rsolis.nuevo /root/raiz-ldap/rsolis && rm /root/raiz-ldap/rsolis.nuevo \
      || { mv /root/raiz-ldap/rsolis.nuevo /root/raiz-ldap/rsolis; echo \"CAMBIO: credencial rsolis\"; }"'
}

validar() {
  # Las mismas pruebas que configuracion/identidad/keycloak.sh, apuntando a la nube y al Grafana de Huatusco.
  KC_K=$KC_PUBLICO KC_H=http://$NUBE_IP:9000 KC_G=http://10.10.33.10:3000 "$RAIZ/configuracion/identidad/keycloak.sh" validar
}

case ${1:-} in
  desplegar|validar) "$1" ;;
  *) sed -n '4,6p' "$0" >&2; exit 2 ;;
esac
