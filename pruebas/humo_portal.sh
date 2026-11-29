#!/usr/bin/env bash
# Prueba de humo: salud, registrar un lote y consultarlo. Uso: ./humo_portal.sh [URL_BASE]
set -euo pipefail
BASE="${1:-http://localhost:8000}"
echo "== salud";   curl -fsS "$BASE/health"; echo
echo "== registrar lote"
RESP=$(curl -fsS -X POST "$BASE/api/lotes" -H 'Content-Type: application/json' -d '{
  "planta_origen":"coatepec","fecha_recepcion":"2026-11-20","fecha_beneficio":"2026-11-21",
  "fecha_secado":"2026-11-25","humedad_pct":11.2,"puntaje_cata":84.5,
  "notas_cata":"chocolate, nuez","responsable":"imendoza"}')
echo "$RESP"
COD=$(echo "$RESP" | python3 -c 'import sys,json; print(json.load(sys.stdin)["codigo"])')
echo "== consultar $COD"; curl -fsS "$BASE/api/lotes/$COD"; echo
echo "== OK"
