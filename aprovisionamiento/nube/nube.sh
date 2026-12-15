#!/usr/bin/env bash
# Sede NUBE de punta a punta (U7, C3). Se ejecuta en el anfitrion con el laboratorio encendido.
# Uso: nube.sh requisitos   comprueba herramientas, sesion de Azure y variables (solo lectura)
#      nube.sh plan         tofu plan (solo lectura)
#      nube.sh crear        tofu apply -> espera cloud-init -> VPN con gw01 -> portal -> monitoreo (CONFIRMO=1)
#      nube.sh vpn          solo el tunel (repetible)
#      nube.sh estado       IP, URL, handshake del tunel, /salud y costo estimado
#      nube.sh destruir     tofu destroy y evidencia en docs/evidencias/nube-destruccion-<fecha>.log (CONFIRMO=1)
# Variables (en ~/.raiz_secrets.env o el entorno; nunca en Git):
#   TF_VAR_responsable (matricula), TF_VAR_admin_cidr (tu IP publica /32), TF_VAR_ssh_public_key,
#   TF_ENCRYPTION (cifra el estado), ARM_SUBSCRIPTION_ID y 'az login' (o ARM_CLIENT_ID/SECRET/TENANT_ID).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
GW=(env VM=hq-xal-gw01 SSH_PORT=2201 "$RAIZ/aprovisionamiento/bootstrap/gw01/gw01.sh")
morir() { echo "ERROR: $*" >&2; exit 1; }
# shellcheck disable=SC1090
[ -f "$SECRETS" ] && . "$SECRETS"
# Perfil del equipo (RAIZ_MODO=distribuido: la nube es el hub de las 4 sedes, sedes/LEEME.md)
# shellcheck disable=SC1091
[ ! -f "$HOME/.config/raiz/equipo.env" ] || . "$HOME/.config/raiz/equipo.env"
DISTRIBUIDO=0
if [ "${RAIZ_MODO:-}" = distribuido ]; then DISTRIBUIDO=1; export RAIZ_MODO TF_VAR_gw01_redes=10.10.0.0/20; fi
tf() { (cd "$AQUI" && tofu "$@"); }

# ---------- Lo que depende del equipo se deduce aqui (antes estaba fijo o a mano: laptop, 11-12) ----------
# Suscripcion: la de la sesion de az si no se definio.
if [ -z "${ARM_SUBSCRIPTION_ID:-}" ] && command -v az >/dev/null; then
  ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv 2>/dev/null || true); export ARM_SUBSCRIPTION_ID
fi
# IP publica de este equipo (cambia con la red: casa, universidad). TF_VAR_admin_cidr definida manda.
ip_propia() { curl -fsS -m 10 https://api.ipify.org 2>/dev/null | grep -E '^[0-9]+(\.[0-9]+){3}$' || true; }
if [ -z "${TF_VAR_admin_cidr:-}" ]; then
  IP_PROPIA=$(ip_propia); [ -z "$IP_PROPIA" ] || export TF_VAR_admin_cidr="$IP_PROPIA/32"
fi
# Llave WireGuard del gw01 de ESTE equipo (cada gw01 genera la suya). Sin gw01 queda el valor de variables.tf.
llave_gw01() {
  local k; k=$("${GW[@]}" llave-vpn 2>/dev/null | tail -n1)
  [[ "$k" =~ ^[A-Za-z0-9+/]{42,43}=$ ]] && export TF_VAR_gw01_wg_pubkey="$k"
}
salida() { tf output -raw "$1" 2>/dev/null; }
en_nube() {
  ssh -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$(salida ip_publica)" "$@"
}

# shellcheck disable=SC2015  # echo siempre devuelve 0
requisitos() {
  local f=0
  for c in tofu jq ssh; do command -v $c >/dev/null && echo "OK    $c" || { echo "FALTA $c"; f=1; }; done
  if command -v az >/dev/null; then
    az account show --query '{suscripcion:name, estado:state}' -o tsv >/dev/null 2>&1 \
      && echo "OK    sesion de Azure (az account show)" || { echo "FALTA az login"; f=1; }
  elif [ -n "${ARM_CLIENT_ID:-}" ]; then echo "OK    principal de servicio (ARM_CLIENT_ID)"
  else echo "FALTA az (instalar: sudo apt install -y pipx && pipx install azure-cli && az login)"; f=1; fi
  for v in ARM_SUBSCRIPTION_ID TF_VAR_responsable TF_VAR_admin_cidr TF_VAR_ssh_public_key TF_ENCRYPTION; do
    [ -n "${!v:-}" ] && echo "OK    $v definida" || { echo "FALTA $v"; f=1; }
  done
  [ -n "${TF_VAR_responsable:-}" ] || echo "      (agrega a $SECRETS: export TF_VAR_responsable=\"<matricula>\")"
  local ip; ip=$(ip_propia)
  if [ -n "$ip" ] && [ "${TF_VAR_admin_cidr:-}" != "$ip/32" ]; then
    echo "AVISO TF_VAR_admin_cidr (${TF_VAR_admin_cidr:-vacia}) no es la IP publica actual ($ip/32): SSH a la nube fallara"
  fi
  if llave_gw01; then echo "OK    llave WireGuard de gw01 de este equipo"
  else echo "AVISO gw01 aun sin llave WireGuard ('crear' la genera)"; fi
  ssh -o BatchMode=yes -o ConnectTimeout=5 -p 2201 usuario1@127.0.0.1 true 2>/dev/null \
    && echo "OK    gw01 accesible (VPN)" || echo "AVISO gw01 no responde: la VPN no se podra configurar"
  [ $f -eq 0 ]
}

plan() { requisitos >/dev/null || morir "faltan requisitos (nube.sh requisitos)"; llave_gw01 || true; tf init -input=false >/dev/null; tf plan -input=false; }

esperar_vm() {
  echo "esperando SSH y cloud-init en $(salida ip_publica)..."
  for _ in $(seq 60); do en_nube true 2>/dev/null && break; sleep 10; done
  # rc 2 = "degraded done": solo errores recuperables (en Azure, el sondeo de IMDS reprovisiondata da 404 a
  # veces; laptop, 11-12). Se acepta si "errors: []"; cualquier error real detiene.
  local st rc=0
  st=$(en_nube 'sudo cloud-init status --wait >/dev/null; cloud-init status --long') || rc=$?
  if [ "$rc" -eq 0 ]; then echo "OK    cloud-init terminado"
  elif [ "$rc" -eq 2 ] && grep -q '^errors: \[\]' <<<"$st"; then
    echo "AVISO cloud-init terminado con $(grep -c '^\s*- ' <<<"$st") aviso(s) recuperable(s), sin errores:"
    grep -E '^\s*- ' <<<"$st" | sort -u | cut -c1-160
  else printf '%s\n' "$st"; morir "cloud-init no termino bien (rc=$rc)"; fi
}

vpn() {
  local pub; pub=$(en_nube "sudo sh -c 'wg pubkey < /etc/wireguard/nube.key'")
  [ -n "$pub" ] || morir "sin llave WireGuard en la nube"
  NUBE_ENDPOINT=$(salida wg_endpoint) NUBE_PUBKEY=$pub "${GW[@]}" vpn
  local prueba='curl -fsS -m 5 -o /dev/null http://10.10.1.11:8080/realms/litoralcafe' destino="Keycloak (10.10.1.11:8080)"
  # Distribuido: Keycloak vive en la nube; se prueba LDAPS de ldap01, que es lo que la nube necesita de Xalapa.
  [ "$DISTRIBUIDO" = 1 ] && prueba='timeout 5 bash -c "</dev/tcp/10.10.1.10/636"' destino="LDAPS de ldap01 (10.10.1.10:636)"
  echo "comprobando el tunel desde la nube hacia $destino..."
  for _ in $(seq 20); do
    en_nube "$prueba" 2>/dev/null && { echo "OK    tunel y reglas RAIZ-NUBE"; return 0; }
    sleep 6
  done
  morir "la nube no alcanza $destino por el tunel"
}

crear() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  requisitos || morir "faltan requisitos"
  local t0=$SECONDS
  # gw01 genera su llave (idempotente, sin tunel aun) y la VM de la nube la recibe por cloud-init.
  NUBE_ENDPOINT='' NUBE_PUBKEY='' "${GW[@]}" vpn | grep -E '^(CAMBIO|cambios=)' || true
  llave_gw01 || morir "no pude leer la llave WireGuard de gw01"
  tf init -input=false >/dev/null
  local reg; reg=$(mktemp)
  tf apply -auto-approve -input=false | tee "$reg"
  # Una VM recreada conserva la IP pero trae otra llave de host: sin borrar la vieja, SSH la rechaza (rc=255).
  if grep -q 'azurerm_linux_virtual_machine\.app: Creation complete' "$reg"; then
    ssh-keygen -f "$HOME/.ssh/known_hosts_raiz_nube" -R "$(salida ip_publica)" >/dev/null 2>&1 || true
  fi
  rm -f "$reg"
  esperar_vm
  if [ "$DISTRIBUIDO" = 1 ]; then
    "$RAIZ/sedes/nube/hub.sh"            # llave estable, hub.conf y pares de las sedes con wg.pub en el repo
    vpn
    CONFIRMO=1 "$RAIZ/sedes/nube/identidad.sh" desplegar
    CONFIRMO=1 "$RAIZ/configuracion/portal/portal.sh" desplegar nube
    CONFIRMO=1 "$RAIZ/sedes/nube/monitoreo.sh" desplegar || echo "AVISO monitoreo pendiente (necesita el correo de Coatepec): sedes/nube/monitoreo.sh desplegar"
    echo "nube lista en $(( (SECONDS - t0) / 60 )) min $(( (SECONDS - t0) % 60 )) s: $(salida url_portal)"
    echo "Siguiente: git add sedes/nube/hub.conf && git commit && git push (los integrantes hacen pull y 'configurar')"
    return 0
  fi
  vpn
  CONFIRMO=1 "$RAIZ/configuracion/portal/portal.sh" desplegar nube
  CONFIRMO=1 "$RAIZ/configuracion/monitoreo/monitoreo.sh" desplegar
  echo "nube lista en $(( (SECONDS - t0) / 60 )) min $(( (SECONDS - t0) % 60 )) s: $(salida url_portal)"
}

estado() {
  local ip; ip=$(salida ip_publica) || morir "no hay nube desplegada (sin estado)"
  echo "IP publica: $ip  URL: $(salida url_portal)"
  curl -fsS -m 10 "$(salida url_portal)/salud" && echo
  local hs; hs=$(en_nube "sudo wg show wg-lab latest-handshakes | awk '{print \$2}'")
  if [ "${hs:-0}" -gt 0 ]; then echo "tunel: handshake hace $(( $(date +%s) - hs )) s"; else echo "tunel: sin handshake"; fi
  tf state list | sed 's/^/  /'
}

destruir() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  local ev; ev="$RAIZ/docs/evidencias/nube-destruccion-$(date +%Y%m%d-%H%M%S).log"
  {
    echo "# Destruccion de la sede NUBE (C3) - $(date -Is)"
    echo "## recursos antes"; tf state list
    echo "## tofu destroy"
    local t0=$SECONDS
    tf destroy -auto-approve -input=false -no-color 2>&1 | grep -vE 'Refreshing state|Reading\.\.\.|Read complete'
    echo "## recursos despues (debe quedar vacio)"; tf state list || true
    echo "## grupo de recursos en Azure"
    if command -v az >/dev/null; then az group exists -n "raiz-${TF_VAR_equipo:-e01}-nube-rg"; else echo "(sin az CLI: comprobar en el portal)"; fi
    echo "duracion: $(( SECONDS - t0 )) s"
  } 2>&1 | tee "$ev"
  echo "evidencia: $ev"
}

case ${1:-} in
  requisitos|plan|crear|vpn|estado|destruir) "$1" ;;
  *) sed -n '2,12p' "$0" >&2; exit 2 ;;
esac
