#!/usr/bin/env bash
# Portal de trazabilidad (U7): despliegue y validacion.
# Uso: portal.sh desplegar lab|nube   (exige CONFIRMO=1; con SI_EXISTE=1 omite la nube si no esta desplegada)
#      portal.sh detener   lab        (para la copia de contingencia de ctl01 y libera su RAM; datos intactos)
#      portal.sh validar   lab|nube   (prueba de extremo a extremo desde ctl01: SSO, escritura, API)
#   lab  -> ctl01 en https://10.10.1.20:8443 (ensayo en el laboratorio, CA interna de Caddy)
#   nube -> VM de la nube; IP y nombre salen de 'tofu output' en aprovisionamiento/nube
# El secreto OIDC viaja de idp01 al servidor por tuberia, sin mostrarse (keycloak-cliente.sh).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
SSH=(-o BatchMode=yes -o ConnectTimeout=10)
J=root@10.10.15.10
KC_URL=http://10.10.1.11:8080
en_idp() { ssh "${SSH[@]}" -J "$J,raizadmin@10.10.15.20" raizadmin@10.10.1.11 "$@"; }
en_ctl() { ssh "${SSH[@]}" -J "$J" raizadmin@10.10.15.20 "$@"; }
morir() { echo "ERROR: $*" >&2; exit 1; }
# shellcheck disable=SC1091
[ ! -f "$HOME/.config/raiz/equipo.env" ] || . "$HOME/.config/raiz/equipo.env"
# RAIZ_MODO=distribuido: Keycloak vive en la nube, en https://<fqdn>/sso, detras del mismo Caddy del portal.
KC_UPSTREAM='' KC_LOCAL=http://localhost:8080

# Datos de la nube (IP publica y FQDN) desde el estado de OpenTofu; vacios si no hay nube desplegada.
salida_nube() { (cd "$RAIZ/aprovisionamiento/nube" && { [ ! -f "$HOME/.raiz_secrets.env" ] || . "$HOME/.raiz_secrets.env"; } && tofu output -json) || echo '{}'; }

destino() {
  case ${1:-} in
    lab)
      URL=https://10.10.1.20:8443 SITIO=https://10.10.1.20:8443 HTTPS=8443 HTTP=8088 PROCESOS=1
      en_destino() { en_ctl "$@"; }
      # Distribuido: idp01 se retiro y Keycloak vive en la nube, asi que el cliente OIDC del portal de
      # contingencia se registra alli. Sin esto, 'portal.sh desplegar lab' se queda esperando a idp01.
      if [ "${RAIZ_MODO:-}" = distribuido ]; then
        local sal; sal=$(salida_nube)
        NUBE_IP=$(jq -r .ip_publica.value <<<"$sal"); FQDN=$(jq -r .fqdn.value <<<"$sal")
        case $NUBE_IP in ""|null) morir "distribuido: Keycloak esta en la nube y no hay nube desplegada (make nube-up)" ;; esac
        KC_URL=https://$FQDN/sso KC_LOCAL=http://localhost:8080/sso
        en_idp() { ssh "${SSH[@]}" -o StrictHostKeyChecking=accept-new \
                     -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$NUBE_IP" "$@"; }
      fi ;;
    nube)
      local salida; salida=$(salida_nube)
      NUBE_IP=$(jq -r .ip_publica.value <<<"$salida"); FQDN=$(jq -r .fqdn.value <<<"$salida")
      case $NUBE_IP in ""|null)
        # make servicios: si no hay nube, no es un error (el portal se despliega con make nube-up).
        [ "${SI_EXISTE:-}" = 1 ] && { echo "AVISO nube sin desplegar: el portal se desplegara con make nube-up"; exit 0; }
        morir "la nube no esta desplegada" ;; esac
      URL=https://$FQDN SITIO=$FQDN HTTPS=443 HTTP=80 PROCESOS=2
      en_destino() { ssh "${SSH[@]}" -o StrictHostKeyChecking=accept-new \
                       -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$NUBE_IP" "$@"; }
      if [ "${RAIZ_MODO:-}" = distribuido ]; then
        KC_URL=https://$FQDN/sso KC_UPSTREAM=10.20.1.10:8080 KC_LOCAL=http://localhost:8080/sso
        en_idp() { en_destino "$@"; }
      fi ;;
    *) morir "destino: lab o nube" ;;
  esac
}

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  destino "$1"
  # Llave de root de ctl01: solo podra pedir el volcado de la base (respaldo al NAS por pull).
  local llave
  llave=$(en_ctl 'sudo -n sh -c "test -f /root/.ssh/id_ed25519 || ssh-keygen -q -t ed25519 -N \"\" -f /root/.ssh/id_ed25519; cat /root/.ssh/id_ed25519.pub"')
  local tmp; tmp=$(en_destino mktemp -d)
  tar -C "$RAIZ/contenedores/portal" -cf - . | en_destino "tar -C $tmp -xf -"
  en_destino "cat > $tmp/remoto.sh" < "$AQUI/remoto.sh"
  echo "== Keycloak (idp01): URL del portal en el cliente portal-trazabilidad"
  local kco=; [ "${SIN_KVM:-0}" = 1 ] && [ -z "$KC_UPSTREAM" ] && kco=-Xint   # JVM de kcadm sin JIT sin KVM (incidente 40)
  en_idp "sudo -n env URLS='$URL' KC_OPTS_CLI='$kco' KC_LOCAL='$KC_LOCAL' bash -s" < "$AQUI/keycloak-cliente.sh" \
    | en_destino "sudo -n env ORIGEN=$tmp PORTAL_SITIO='$SITIO' PORTAL_URL='$URL' PUERTO_HTTPS=$HTTPS PUERTO_HTTP=$HTTP PORTAL_PROCESOS=$PROCESOS \
        KC_URL=$KC_URL KC_UPSTREAM='$KC_UPSTREAM' VOLCADO_LLAVE='$llave' bash $tmp/remoto.sh; r=\$?; rm -rf $tmp; exit \$r"
}

validar() {
  destino "$1"
  local op=""; [ "$1" = lab ] && op=--inseguro
  # imendoza (LDAP, grupo planta-coatepec) entra por SSO; la credencial vive en ctl01 (ldap.sh).
  en_ctl "sudo -n python3 - '$URL' imendoza /root/raiz-ldap/imendoza $op" < "$RAIZ/pruebas/portal_sso.py"
}

# La copia de ctl01 sobra con la nube activa (~116 MiB en la VM mas justa). Se renombra compose.yaml para que
# raiz-respaldo (restaurar) no la vuelva a arrancar; 'desplegar lab' la recrea con los mismos datos.
detener() {
  [ "${1:-}" = lab ] || morir "solo se detiene la copia del laboratorio: detener lab"
  en_ctl 'B=/opt/raiz/portal; cd $B 2>/dev/null || { echo "OK    sin portal en ctl01"; exit 0; }
    if docker compose version >/dev/null 2>&1; then DC="docker compose"; else DC=docker-compose; fi
    [ -f compose.yaml ] || { echo "OK    portal de ctl01 ya detenido"; exit 0; }
    sudo -n $DC down && sudo -n mv compose.yaml compose.yaml.detenido && echo "OK    portal de ctl01 detenido (desplegar lab lo recrea)"'
}

case ${1:-} in
  desplegar|validar|detener) "$1" "${2:-}" ;;
  *) sed -n '2,7p' "$0" >&2; exit 2 ;;
esac
