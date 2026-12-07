#!/usr/bin/env bash
# Mide el RTO del portal de trazabilidad en ctl01 (copia de contingencia; el mismo procedimiento vale en la nube):
#   borrar contenedores app y caddy -> deteccion en Gatus -> portal.sh desplegar -> portal.sh validar (10/10).
# Uso: CONFIRMO=1 pruebas/rto-portal.sh
# La base (PostgreSQL y /opt/raiz/portal/postgres) no se toca: se mide la caida del servicio web.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
[ "${CONFIRMO:-}" = 1 ] || { echo "define CONFIRMO=1 (borra los contenedores del portal en ctl01)" >&2; exit 1; }
CTL=(ssh -n -o BatchMode=yes -J root@10.10.15.10 raizadmin@10.10.15.20)
ahora() { date +%s; }
estado() {   # ok|falla de la ultima comprobacion de Gatus para portal-lab
  "${CTL[@]}" 'curl -fsS http://10.10.1.20:8080/api/v1/endpoints/portal_portal-lab/statuses' \
    | python3 -c 'import json,sys; r=json.load(sys.stdin)["results"]; print("ok" if r and r[-1]["success"] else "falla")'
}

echo "estado inicial en Gatus: $(estado)"
t0=$(ahora); echo "$(date +%T) t0: docker rm -f app caddy"
"${CTL[@]}" 'sudo -n docker rm -f raiz-portal-app-1 raiz-portal-caddy-1' >/dev/null
until [ "$(estado)" = falla ]; do sleep 2; done
t1=$(ahora); echo "$(date +%T) detectado por Gatus: $((t1 - t0)) s"
CONFIRMO=1 configuracion/portal/portal.sh desplegar lab >/dev/null 2>&1 || { echo "ERROR: el despliegue fallo"; exit 1; }
t2=$(ahora); echo "$(date +%T) desplegado: $((t2 - t0)) s"
configuracion/portal/portal.sh validar lab | tail -1
t3=$(ahora); echo "$(date +%T) validado (SSO y escritura): $((t3 - t0)) s"
until [ "$(estado)" = ok ]; do sleep 2; done
t4=$(ahora); echo "$(date +%T) Gatus en verde: $((t4 - t0)) s"
echo "RTO (borrado -> validado) = $((t3 - t0)) s; deteccion = $((t1 - t0)) s"
