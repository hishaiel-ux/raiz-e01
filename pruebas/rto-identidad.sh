#!/usr/bin/env bash
# Mide el RTO de Keycloak + Grafana en idp01:
#   borrar contenedores -> deteccion en Gatus -> keycloak.sh desplegar -> keycloak.sh validar (8/8).
# Uso: CONFIRMO=1 pruebas/rto-identidad.sh
# Corte de ~3-4 min en idp01. PostgreSQL y los datos de /opt/raiz/identidad no se tocan.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
[ "${CONFIRMO:-}" = 1 ] || { echo "define CONFIRMO=1 (borra los contenedores de Keycloak y Grafana)" >&2; exit 1; }
OUT=$(mktemp); trap 'rm -f "$OUT"' EXIT
SALTOS="root@10.10.15.10,raizadmin@10.10.15.20"
IDP=(ssh -n -o BatchMode=yes -J "$SALTOS" raizadmin@10.10.1.11)
CTL=(ssh -n -o BatchMode=yes -J root@10.10.15.10 raizadmin@10.10.15.20)
DOM=lab.litoralcafe.mx
ahora() { date +%s; }
estado() {   # nombre ok|falla de las comprobaciones idp01-* de Gatus
  "${CTL[@]}" 'curl -fsS http://10.10.1.20:8080/api/v1/endpoints/statuses' | python3 -c '
import json,sys
for e in json.load(sys.stdin):
    if e["name"].startswith("idp01-"):
        r=e.get("results") or []; print(e["name"], "ok" if r and r[-1]["success"] else "falla")'
}
alertas() {  # correos de Gatus en el buzon de rsolis
  "${CTL[@]}" "sudo -n sh -c 'grep -l \"^From: .*monitoreo@$DOM\" /opt/raiz/correo/dms/mail-data/$DOM/rsolis/new/* /opt/raiz/correo/dms/mail-data/$DOM/rsolis/cur/* 2>/dev/null | wc -l'"
}

a0=$(alertas); echo "alertas antes: $a0"
echo "== estado inicial"; estado
t0=$(ahora); echo "$(date +%T) t0: docker rm -f keycloak grafana"
"${IDP[@]}" 'sudo -n docker rm -f raiz-identidad-keycloak-1 raiz-identidad-grafana-1' >/dev/null
until estado | grep -q 'idp01-keycloak falla'; do sleep 2; done
t1=$(ahora); echo "$(date +%T) deteccion en Gatus: $((t1-t0)) s"; estado
CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar 2>&1 | grep -E '^(==|CAMBIO|ERROR)|cambios='
r=${PIPESTATUS[0]}; t2=$(ahora); echo "$(date +%T) desplegar codigo=$r: $((t2-t1)) s"
for _ in $(seq 40); do
  configuracion/identidad/keycloak.sh validar >"$OUT" 2>&1 && break
  sleep 10
done
t3=$(ahora); grep -E '^(OK|FALLA) |^fallos=' "$OUT"
echo "$(date +%T) validar 8/8 tras: $((t3-t2)) s"
echo "RTO total: $((t3-t0)) s (deteccion $((t1-t0)) + reconstruccion $((t2-t1)) + arranque/validacion $((t3-t2)))"
sleep 90; echo "alertas despues: $(alertas) (antes $a0)"
echo "== estado final"; estado
