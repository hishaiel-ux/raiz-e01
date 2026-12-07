#!/usr/bin/env bash
# Simulacro de alerta en DESARROLLO LOCAL: detiene el portal, espera el correo del Gatus
# local en Mailpit, lo restaura y espera el de recuperación.
# Uso (desde la raíz del repo):
#   (cd contenedores && docker compose --profile monitoreo-local up -d)
#   ./pruebas/prueba_alerta.sh
# La alerta real (correo por ctl01) la envía el Gatus de hq-xal-ctl01: ver docs/GUIA.md, sección 5.
set -euo pipefail
cd "$(dirname "$0")/../contenedores"
MAILPIT="${MAILPIT_URL:-http://localhost:8025}"
MAX="${TIEMPO_MAX:-300}"

cuenta() { curl -fsS "$MAILPIT/api/v1/messages" | python3 -c 'import sys,json; print(json.load(sys.stdin)["total"])'; }
ultimo() { curl -fsS "$MAILPIT/api/v1/messages" | python3 -c 'import sys,json; m=json.load(sys.stdin)["messages"]; print("  -", m[0]["Subject"] if m else "(vacío)")'; }
esperar_nuevo() {   # $1 = correos antes; imprime los segundos que tardó
  local t0=$SECONDS
  while (( SECONDS - t0 < MAX )); do
    (( $(cuenta) > $1 )) && { echo $(( SECONDS - t0 )); return 0; }
    sleep 3
  done
  return 1
}

curl -fsS "$MAILPIT/api/v1/info" >/dev/null || { echo "Mailpit no responde en $MAILPIT (perfil monitoreo-local)"; exit 1; }
docker compose ps --status running --services | grep -qx gatus-local || { echo "gatus-local no está corriendo (perfil monitoreo-local)"; exit 1; }
trap 'docker compose start portal >/dev/null 2>&1 || true' EXIT

echo "== Simulacro de alerta (Gatus local + Mailpit), $(date '+%F %T')"
N=$(cuenta); echo "[$(date +%T)] correos antes: $N. Deteniendo el portal..."
docker compose stop portal >/dev/null
T=$(esperar_nuevo "$N") || { echo "FALLO: no llegó la alerta en ${MAX} s"; exit 1; }
echo "[$(date +%T)] ALERTA recibida $T s después de detener el portal:"; ultimo
N=$(cuenta); echo "[$(date +%T)] Restaurando el portal..."
docker compose start portal >/dev/null
T=$(esperar_nuevo "$N") || { echo "FALLO: no llegó la recuperación en ${MAX} s"; exit 1; }
echo "[$(date +%T)] RECUPERACIÓN notificada $T s después de restaurar:"; ultimo
echo "OK"
