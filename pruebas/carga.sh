#!/usr/bin/env bash
# Prueba de carga del portal (U2) desde hq-xal-ctl01 (F p.9) con muestreo de recursos y del monitoreo.
# Uso: carga.sh lab|nube   [NIVELES=1,2,4,8,16,32] [SEGUNDOS=20]
# Resultado: docs/evidencias/carga-<destino>-<fecha>/ con resultados.jsonl, recursos.csv, gatus.csv,
#            graficas SVG e informe.md (linea base y umbral de capacidad).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/.." && pwd)
NIVELES=${NIVELES:-1,2,4,8,16,32}
SEGUNDOS=${SEGUNDOS:-20}
SSH=(-o BatchMode=yes -o ConnectTimeout=10)
en_ctl() { ssh "${SSH[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }
morir() { echo "ERROR: $*" >&2; exit 1; }

case ${1:-} in
  lab)
    URL=https://10.10.1.20:8443 OPC=--inseguro CLAVE=portal_portal-lab
    en_objetivo() { en_ctl "$@"; } ;;
  nube)
    # El estado esta cifrado: tofu output necesita TF_ENCRYPTION.
    # shellcheck disable=SC1091
    [ ! -f "$HOME/.raiz_secrets.env" ] || . "$HOME/.raiz_secrets.env"
    URL=$(cd "$RAIZ/aprovisionamiento/nube" && tofu output -no-color -raw url_portal 2>/dev/null) || URL=""
    case $URL in https://*) ;; *) morir "la nube no esta desplegada (sin url_portal en tofu output)" ;; esac
    IP=$(cd "$RAIZ/aprovisionamiento/nube" && tofu output -no-color -raw ip_publica)
    OPC="" CLAVE=nube_nube-portal
    en_objetivo() { ssh "${SSH[@]}" -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP" "$@"; } ;;
  *) morir "uso: carga.sh lab|nube" ;;
esac

DIR="$RAIZ/docs/evidencias/carga-$1-$(date +%Y%m%d-%H%M)"
mkdir -p "$DIR"
echo "destino $URL  niveles $NIVELES  $SEGUNDOS s por nivel  ->  $DIR"

# Muestreo de CPU y memoria de los contenedores del portal en el servidor, cada ~3 s, mientras dure la prueba.
# Termina solo (duracion prevista + margen), para no dejar procesos ni tuberias abiertas.
n=$(tr ',' '\n' <<<"$NIVELES" | wc -l)
DUR=$(( n * (SEGUNDOS + 3) + 15 ))
# shellcheck disable=SC2016  # se expande en el servidor
en_objetivo "fin=\$((\$(date +%s) + $DUR))"'; while [ "$(date +%s)" -lt "$fin" ]; do t=$(date +%s)
  sudo -n docker stats --no-stream --format "{{.Name}};{{.CPUPerc}};{{.MemUsage}}" | grep raiz-portal | sed "s/^/$t;/"
  echo "$t;carga1m;$(cut -d" " -f1 /proc/loadavg);"; sleep 1; done' > "$DIR/recursos.csv" 2>/dev/null &
MUESTREO=$!
sleep 3

T0=$(date +%s)
en_ctl "python3 - '$URL' $OPC --niveles $NIVELES --segundos $SEGUNDOS" < "$AQUI/carga.py" | tee "$DIR/resultados.jsonl"
T1=$(date +%s)
wait "$MUESTREO" || true

# Lo que vio el monitoreo (Gatus) durante la prueba: duracion de cada comprobacion del portal.
en_ctl "curl -fsS 'http://10.10.1.20:8080/api/v1/endpoints/$CLAVE/statuses?page=1&pageSize=100'" \
  > "$DIR/gatus.json" || echo "AVISO: sin datos de Gatus"
printf '%s %s\n' "$T0" "$T1" > "$DIR/ventana.txt"

python3 "$AQUI/informe_carga.py" "$DIR" "$1" "$URL"
echo "informe: $DIR/informe.md"
