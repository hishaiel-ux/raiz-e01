#!/usr/bin/env bash
# Monitoreo con Gatus en hq-xal-ctl01, desde el anfitrion.
# Uso: monitoreo.sh generar        muestra la configuracion generada (local, sin conexion)
#      monitoreo.sh desplegar      la instala y levanta el contenedor (exige CONFIRMO=1)
#      monitoreo.sh validar        estado de todas las comprobaciones
#      monitoreo.sh probar-alerta  detiene el contenedor dns, espera el correo de alerta y el
#                                  de recuperacion, y lo vuelve a arrancar (exige CONFIRMO=1)
#      monitoreo.sh tablero        muestra el comando para ver el tablero por un tunel SSH
set -euo pipefail
AQUI=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
# shellcheck source=../esperar-cloudinit.sh
. "$RAIZ/configuracion/esperar-cloudinit.sh"
SALTO=${SALTO:-root@10.10.15.10}
DESTINO=${DESTINO:-raizadmin@10.10.15.20}
RAIZ_IP=${RAIZ_IP:-10.10.1.20}
PUERTO=${PUERTO:-8080}
WEB_IP=${WEB_IP:-$RAIZ_IP}          # donde escucha el tablero (distribuido: 0.0.0.0 en la nube)
SMTP_HOST=${SMTP_HOST:-$RAIZ_IP}    # servidor de correo para las alertas (distribuido: mail01 de Coatepec)
INVENTARIO=${INVENTARIO:-$AQUI/inventario.tsv}
DOM=lab.litoralcafe.mx
INTERVALO=${INTERVALO:-30s}

morir() { echo "ERROR: $*" >&2; exit 1; }
en() { ssh -o BatchMode=yes -o ConnectTimeout=10 -J "$SALTO" "$DESTINO" "$@"; }

vms_habilitadas() {   # nombre<TAB>ip de cada VM con enabled = true en variables.tf
  [ "${SIN_VMS:-0}" = 1 ] && return 0   # distribuido: las VMs ya estan en el inventario de sedes/nube
  sed -nE 's/^ *"([a-z0-9-]+)" *= *\{.* ip *= *"([0-9.]+)\/[0-9]+".* enabled *= *true.*/\1\t\2/p' \
    "$RAIZ/aprovisionamiento/variables.tf"
}

endpoint() {   # nombre grupo destino
  local n=$1 g=$2 d=$3
  printf '  - name: %s\n    group: %s\n    interval: %s\n' "$n" "$g" "$INTERVALO"
  case $d in
    icmp://*|tcp://*)
      printf '    url: "%s"\n    conditions: ["[CONNECTED] == true"]\n' "$d" ;;
    dns://*)
      local resto=${d#dns://}
      printf '    url: "%s"\n    dns:\n      query-name: "%s"\n      query-type: "A"\n' "${resto%%/*}" "${resto#*/}"
      printf '    conditions: ["[DNS_RCODE] == NOERROR", "[BODY] == pat(*.*.*.*)"]\n' ;;
    http://*)     # servicio interno sin TLS (p. ej. /health de Keycloak o Grafana): basta HTTP 200
      printf '    url: "%s"\n    conditions: ["[STATUS] == 200"]\n' "$d" ;;
    https-interna://*)   # CA interna (Caddy emite certificados de 12 h): solo el codigo HTTP
      printf '    url: "https://%s"\n    client:\n      insecure: true\n    conditions: ["[STATUS] == 200"]\n' "${d#https-interna://}" ;;
    https://*)
      printf '    url: "%s"\n    conditions: ["[STATUS] == 200", "[CERTIFICATE_EXPIRATION] > 48h"]\n' "$d" ;;
    *) morir "destino no reconocido: $d" ;;
  esac
  printf '    alerts:\n      - type: email\n'
}

generar() {
  cat <<EOF
# Generado por configuracion/monitoreo/monitoreo.sh: no editar a mano.
web:
  address: $WEB_IP
  port: $PUERTO
alerting:
  email:
    from: "monitoreo@$DOM"
    username: "monitoreo@$DOM"
    password: "\${SMTP_PASS}"
    host: "$SMTP_HOST"
    port: 587
    to: "rsolis@$DOM"
    client:
      insecure: true
    default-alert:
      enabled: true
      failure-threshold: 2
      success-threshold: 2
      send-on-resolved: true
      description: "Proyecto RAIZ"
endpoints:
EOF
  local n g d
  while IFS=$'\t' read -r n d; do
    endpoint "vm-$n" vms "icmp://$d"
  done < <(vms_habilitadas)
  while IFS=$'\t' read -r n g d; do
    case $n in ''|\#*) continue ;; esac
    endpoint "$n" "$g" "$d"
  done < "$INVENTARIO"
  # La URL del portal en la nube sale del estado de OpenTofu si existe (o de NUBE_URL).
  local nube=${NUBE_URL:-}
  [ -n "$nube" ] || nube=$(cd "$RAIZ/aprovisionamiento/nube" 2>/dev/null && { [ ! -f "$HOME/.raiz_secrets.env" ] || . "$HOME/.raiz_secrets.env"; } && tofu output -raw url_portal 2>/dev/null) || nube=""
  case $nube in https://*) endpoint nube-portal nube "$nube/salud" ;; esac
}

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  esperar_cloudinit en ctl01 || morir "cloud-init de ctl01 sigue corriendo: reintenta en unos minutos"
  local tmp; tmp=$(en mktemp -d)
  generar > "$AQUI/.config.generado.yaml"
  tar -C "$RAIZ" -cf - contenedores/monitoreo/compose.yaml \
    | en "tar -C $tmp -xf -"
  en "cat > $tmp/config.yaml" < "$AQUI/.config.generado.yaml"
  rm -f "$AQUI/.config.generado.yaml"
  en "sudo -n env ORIGEN=$tmp bash -s; r=\$?; rm -rf $tmp; exit \$r" <<'REMOTO'
set -euo pipefail
B=/opt/raiz/monitoreo
cambios=0
install -d -m 755 "$B" "$B/config"
for par in "contenedores/monitoreo/compose.yaml:$B/compose.yaml" "config.yaml:$B/config/config.yaml"; do
  o=$ORIGEN/${par%%:*} d=${par#*:}
  cmp -s "$o" "$d" || { install -m 644 "$o" "$d"; echo "CAMBIO: $d"; cambios=$((cambios+1)); }
done
# La contrasena de la cuenta monitoreo la genera el despliegue del correo; aqui solo se copia.
p=$(sed -n 's/^monitoreo=//p' /opt/raiz/correo/cuentas.env)
[ -n "$p" ] || { echo "ERROR: falta la cuenta monitoreo (ejecuta antes correo.sh desplegar)" >&2; exit 1; }
umask 077
printf 'SMTP_PASS=%s\n' "$p" > "$B/smtp.env.nuevo"
if cmp -s "$B/smtp.env.nuevo" "$B/smtp.env"; then rm -f "$B/smtp.env.nuevo"
else mv "$B/smtp.env.nuevo" "$B/smtp.env"; echo "CAMBIO: $B/smtp.env (no se muestra)"; cambios=$((cambios+1)); fi
unset p
cd "$B"
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi
# Sin "pull": "up -d" descarga solo las imagenes que falten (no consulta el registro si ya estan).
if [ $cambios -gt 0 ]; then "${DC[@]}" up -d --force-recreate; else "${DC[@]}" up -d; fi
echo "cambios=$cambios"
REMOTO
  en 'free -m | sed -n 2p'
}

estados() {   # nombre<TAB>ok|falla de cada comprobacion, segun la API de Gatus
  en "curl -fsS http://$RAIZ_IP:$PUERTO/api/v1/endpoints/statuses" | python3 -c '
import json, sys
for e in json.load(sys.stdin):
    r = e.get("results") or []
    print(e["name"] + "\t" + ("sin datos" if not r else ("ok" if r[-1]["success"] else "falla")))'
}

validar() {
  local n e total=0 malas=0 esperadas
  esperadas=$(generar | grep -c '^  - name:')
  while IFS=$'\t' read -r n e; do
    total=$((total+1))
    if [ "$e" = ok ]; then echo "OK    $n"; else echo "FALLA $n ($e)"; malas=$((malas+1)); fi
  done < <(estados)
  [ "$total" = "$esperadas" ] || { echo "FALLA se esperaban $esperadas comprobaciones y hay $total"; malas=$((malas+1)); }
  en "sudo -n docker stats --no-stream --format '  {{.Name}} {{.MemUsage}}' raiz-monitoreo-gatus-1"
  echo "fallos=$malas"
  [ "$malas" -eq 0 ]
}

contar_alertas() {   # correos de monitoreo en el buzon de rsolis
  en "sudo -n sh -c 'grep -l \"^From: .*monitoreo@$DOM\" /opt/raiz/correo/dms/mail-data/$DOM/rsolis/new/* /opt/raiz/correo/dms/mail-data/$DOM/rsolis/cur/* 2>/dev/null | wc -l'"
}

probar_alerta() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 (detiene el DNS del laboratorio unos minutos)"
  local antes t0
  antes=$(contar_alertas)
  t0=$(date +%s)
  echo "$(date +%T) deteniendo raiz-correo-dns-1"
  en 'sudo -n docker stop raiz-correo-dns-1 >/dev/null'
  trap 'en "sudo -n docker start raiz-correo-dns-1 >/dev/null" || true' EXIT
  for _ in $(seq 36); do
    [ "$(contar_alertas)" -gt "$antes" ] && break
    sleep 5
  done
  [ "$(contar_alertas)" -gt "$antes" ] && echo "$(date +%T) ALERTA recibida en rsolis tras $(( $(date +%s) - t0 )) s" \
    || echo "$(date +%T) SIN alerta tras 3 min"
  antes=$(contar_alertas); t0=$(date +%s)
  en 'sudo -n docker start raiz-correo-dns-1 >/dev/null'; trap - EXIT
  echo "$(date +%T) DNS arrancado de nuevo"
  for _ in $(seq 36); do
    [ "$(contar_alertas)" -gt "$antes" ] && break
    sleep 5
  done
  [ "$(contar_alertas)" -gt "$antes" ] && echo "$(date +%T) RECUPERACION recibida tras $(( $(date +%s) - t0 )) s" \
    || echo "$(date +%T) SIN aviso de recuperacion tras 3 min"
  en "sudo -n sh -c 'ls -t /opt/raiz/correo/dms/mail-data/$DOM/rsolis/new/* | head -2 | xargs grep -h \"^Subject:\"'"
}

tablero() {
  echo "Ejecuta en tu terminal y abre http://127.0.0.1:$PUERTO :"
  echo "  ssh -N -J $SALTO -L $PUERTO:$RAIZ_IP:$PUERTO $DESTINO"
}

# Cargado con "source" (sedes/nube/monitoreo.sh) solo define las funciones.
[ "${BASH_SOURCE[0]}" = "$0" ] || return 0
case ${1:-} in
  generar) generar ;;
  desplegar|validar|tablero) "$1" ;;
  probar-alerta) probar_alerta ;;
  *) sed -n '3,9p' "$0" >&2; exit 2 ;;
esac
