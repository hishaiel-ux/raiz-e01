#!/usr/bin/env bash
# Simulacro de alerta: detiene el portal, espera el correo de Zabbix (Mailpit) y lo restaura.
# Uso (desde la raíz del repo, con el perfil monitoreo arriba):  ./pruebas/prueba_alerta.sh
set -euo pipefail
cd "$(dirname "$0")/../contenedores"
MAILPIT="${MAILPIT_URL:-http://localhost:8025}"
cuenta() { curl -fsS "$MAILPIT/api/v1/messages" | python3 -c 'import sys,json; print(json.load(sys.stdin)["total"])'; }
ASUNTOS() { curl -fsS "$MAILPIT/api/v1/messages" | python3 -c '
import sys,json
for m in json.load(sys.stdin)["messages"][:3]: print("  -", m["Subject"])'; }

ANTES=$(cuenta)
echo "[$(date +%T)] correos antes: $ANTES. Deteniendo el portal..."
T0=$(date +%s)
docker compose stop portal
for i in $(seq 1 60); do
  [ "$(cuenta)" -gt "$ANTES" ] && break
  sleep 5
done
[ "$(cuenta)" -gt "$ANTES" ] || { echo "FALLO: no llegó correo de alerta en 5 min"; docker compose start portal; exit 1; }
echo "[$(date +%T)] ALERTA recibida $(( $(date +%s) - T0 )) s después de detener el servicio:"; ASUNTOS
echo "Restaurando el portal..."
docker compose start portal
RECUP=$(cuenta)
for i in $(seq 1 60); do
  [ "$(cuenta)" -gt "$RECUP" ] && { echo "[$(date +%T)] RECUPERACIÓN notificada:"; ASUNTOS; exit 0; }
  sleep 5
done
echo "Aviso: no llegó el correo de recuperación (revisa Zabbix > Problemas)"
