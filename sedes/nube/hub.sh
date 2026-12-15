#!/usr/bin/env bash
# Hub WireGuard de la arquitectura distribuida en nube-app01 (Azure). Lo ejecuta el responsable de la nube.
# shellcheck disable=SC2154  # WG_* y SITIO_* vienen de sedes/red.conf
# Uso: sedes/nube/hub.sh            llave estable del hub, sedes/nube/hub.conf y pares de todas las sedes (idempotente)
#      sedes/nube/hub.sh estado     handshake de cada sede (solo lectura)
# Las llaves publicas de las sedes salen del repositorio (sedes/<sede>/wg.pub, las sube cada integrante);
# la de gw01 (Xalapa) se lee del propio gw01. La llave privada del hub se respalda en ~/.config/raiz/nube-wg.key
# (600, fuera de Git) y se reinstala si la VM se recrea: asi hub.conf no cambia y nadie tiene que reconfigurar.
set -euo pipefail
SEDES=$(cd "$(dirname "$0")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
NUBE=$RAIZ/aprovisionamiento/nube
CFG=${RAIZ_CFG:-$HOME/.config/raiz}
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
# shellcheck disable=SC1090
[ ! -f "$SECRETS" ] || . "$SECRETS"
# shellcheck disable=SC1091
. "$SEDES/red.conf"
morir() { echo "ERROR: $*" >&2; exit 1; }
salida() { (cd "$NUBE" && tofu output -raw "$1" 2>/dev/null); }
IP=$(salida ip_publica) || morir "no hay nube desplegada (make nube-up)"
FQDN=$(salida fqdn)
en_nube() {
  ssh -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP" "$@"
}
WG=wg-lab

llave_hub() {
  local k=$CFG/nube-wg.key
  install -d -m 700 "$CFG"
  if [ -s "$k" ]; then
    if [ "$(wg pubkey < "$k" 2>/dev/null || en_nube 'wg pubkey' < "$k")" != "$(en_nube "sudo -n sh -c 'wg pubkey < /etc/wireguard/nube.key'")" ]; then
      en_nube "sudo -n sh -c 'umask 077; cat > /etc/wireguard/nube.key && systemctl restart wg-quick@$WG'" < "$k"
      echo "CAMBIO llave del hub restaurada desde $k (la VM era nueva)"
    else echo "OK    llave del hub estable"; fi
  else
    (umask 077; en_nube 'sudo -n cat /etc/wireguard/nube.key' > "$k")
    echo "CAMBIO llave del hub respaldada en $k (600; no va a Git)"
  fi
  PUB=$(en_nube "sudo -n sh -c 'wg pubkey < /etc/wireguard/nube.key'")
  local nuevo
  nuevo=$(printf '# Generado por sedes/nube/hub.sh: datos PUBLICOS del hub (sin secretos). Haz commit y push al cambiar.\nHUB_FQDN=%s\nHUB_ENDPOINT=%s:%s\nHUB_PUBKEY=%s\nKC_PUBLICO=https://%s/sso\n' \
    "$FQDN" "$FQDN" "$HUB_PUERTO" "$PUB" "$FQDN")
  if [ "$nuevo" != "$(cat "$SEDES/nube/hub.conf" 2>/dev/null)" ]; then
    printf '%s\n' "$nuevo" > "$SEDES/nube/hub.conf"
    echo "CAMBIO sedes/nube/hub.conf: git add sedes/nube/hub.conf && git commit && git push (los integrantes hacen pull y 'configurar')"
  else echo "OK    sedes/nube/hub.conf al dia"; fi
}

pares() {   # una linea por sede: nombre llave ip_tunel red
  local gw01 s f v t
  gw01=$(env VM=hq-xal-gw01 SSH_PORT=2201 "$RAIZ/aprovisionamiento/bootstrap/gw01/gw01.sh" llave-vpn 2>/dev/null | tail -n1 || true)
  [[ "$gw01" =~ ^[A-Za-z0-9+/]{42,43}=$ ]] || gw01=${TF_VAR_gw01_wg_pubkey:-}
  [ -n "$gw01" ] && echo "xal $gw01 $WG_xal $SITIO_xal" || echo "AVISO sin llave de gw01 (Xalapa)" >&2
  for s in coa hua cor; do
    f=$SEDES/$s/wg.pub; v="WG_$s"; t="SITIO_$s"
    if [ -s "$f" ]; then echo "$s $(head -n1 "$f") ${!v} ${!t}"
    else echo "AVISO sin sedes/$s/wg.pub (esa sede aun no corrio 'configurar' o no hizo push)" >&2; fi
  done
}

aplicar() {
  local conf n k ip red rutas=""
  conf=$(printf '# Generado por sedes/nube/hub.sh: no editar a mano.\n[Interface]\nAddress = %s/24\nListenPort = %s\nMTU = %s\nPostUp = wg set %%i private-key /etc/wireguard/nube.key\nPostUp = iptables -I FORWARD 1 -i %%i -o %%i -j ACCEPT\nPostDown = iptables -D FORWARD -i %%i -o %%i -j ACCEPT\n' \
    "$HUB_IP" "$HUB_PUERTO" "$WG_MTU")
  while read -r n k ip red; do
    [[ "$k" =~ ^[A-Za-z0-9+/]{42,43}=$ ]] || { echo "AVISO llave invalida para $n: se omite"; continue; }
    conf+=$(printf '\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32, %s\n' "$n" "$k" "$ip" "$red")
    rutas+=" $red"
    echo "par   $n $ip $red"
  done < <(pares)
  # Se aplica sin cortar los tuneles activos (syncconf) y se anaden las rutas de cada /20.
  # shellcheck disable=SC2016
  printf '%s\n' "$conf" | en_nube "sudo -n bash -c '
    umask 077; cat > /tmp/wg-lab.nuevo
    if cmp -s /tmp/wg-lab.nuevo /etc/wireguard/$WG.conf; then rm /tmp/wg-lab.nuevo; echo \"OK    pares del hub sin cambios\"
    else mv /tmp/wg-lab.nuevo /etc/wireguard/$WG.conf; echo \"CAMBIO pares del hub\"; fi
    systemctl is-active -q wg-quick@$WG || systemctl start wg-quick@$WG
    wg syncconf $WG <(wg-quick strip $WG)
    # La config no lleva PrivateKey (la carga PostUp) y syncconf la borra: hay que volver a cargarla.
    wg set $WG private-key /etc/wireguard/nube.key
    for r in $rutas; do ip route replace \$r dev $WG; done
    sysctl -q -w net.ipv4.ip_forward=1'"
}

estado() {
  # shellcheck disable=SC2016
  en_nube "sudo -n wg show $WG dump" | awk -v ahora="$(date +%s)" 'NR>1 {
    ips=$4; hs=$5; printf "  %-34s %s\n", ips, (hs>0 ? "handshake hace " ahora-hs " s" : "sin handshake") }'
}

case ${1:-aplicar} in
  aplicar) llave_hub; aplicar; estado ;;
  estado)  estado ;;
  *) sed -n '2,7p' "$0" >&2; exit 2 ;;
esac
