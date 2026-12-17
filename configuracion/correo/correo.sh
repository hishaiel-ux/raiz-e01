#!/usr/bin/env bash
# Correo y DNS en contenedores sobre hq-xal-ctl01, desde el anfitrion.
# Uso: correo.sh comprobar | desplegar | validar
#   comprobar  solo lectura: RAM, disco, Docker y contenedores
#   desplegar  instala Docker si falta y levanta los contenedores (exige CONFIRMO=1)
#   validar    DNS (MX, SPF, DKIM, DMARC), envio entre buzones y firma DKIM
# Acceso: ctl01 por su NIC de gestion saltando por hv01 (el anfitrion no la alcanza directo).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
# shellcheck source=../esperar-cloudinit.sh
. "$RAIZ/configuracion/esperar-cloudinit.sh"
SALTO=${SALTO:-root@10.10.15.10}
DESTINO=${DESTINO:-raizadmin@10.10.15.20}
RAIZ_IP=${RAIZ_IP:-10.10.1.20}
RAM_MINIMA=${RAM_MINIMA:-550}     # MB disponibles en ctl01 antes de desplegar

morir() { echo "ERROR: $*" >&2; exit 1; }
en() { ssh -o BatchMode=yes -o ConnectTimeout=10 -J "$SALTO" "$DESTINO" "$@"; }

comprobar() {
  # shellcheck disable=SC2016  # se expande en ctl01, no aqui
  en 'echo "== $(hostname -f)"; free -m | sed -n 2p; df -h / | tail -1
      command -v docker >/dev/null && sudo -n docker ps --format "{{.Names}} {{.Status}}" || echo "Docker no instalado"'
}

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  esperar_cloudinit en ctl01 || morir "cloud-init de ctl01 sigue corriendo: reintenta en unos minutos"
  local libre; libre=$(en "awk '/^MemAvailable:/{print int(\$2/1024)}' /proc/meminfo")
  # El minimo solo aplica al primer despliegue; si ya corre, la RAM de los contenedores ya esta contada.
  if ! en 'sudo -n docker ps -q --filter name=raiz-correo-mail 2>/dev/null | grep -q .'; then
    [ "$libre" -ge "$RAM_MINIMA" ] || morir "ctl01 solo tiene $libre MB disponibles (minimo $RAM_MINIMA)"
  fi
  local tmp; tmp=$(en mktemp -d)
  tar -C "$RAIZ/contenedores/correo" -cf - compose.yaml mail.conf int.litoralcafe.mx.zone \
    | en "tar -C $tmp -xf -"
  en "sudo -n env ORIGEN=$tmp RAIZ_IP=$RAIZ_IP bash -s; r=\$?; rm -rf $tmp; exit \$r" < "$AQUI/remoto.sh"
  en 'free -m | sed -n 2p'
}

validar() {
  en "sudo -n env RAIZ_IP=$RAIZ_IP bash -s" < "$AQUI/validar-remoto.sh"
}

case ${1:-} in
  comprobar|desplegar|validar) "$1" ;;
  *) sed -n '3,8p' "$0" >&2; exit 2 ;;
esac
