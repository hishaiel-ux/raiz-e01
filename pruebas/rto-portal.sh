#!/usr/bin/env bash
# Mide el RTO del portal de trazabilidad:
#   borrar contenedores app y caddy -> deteccion en Gatus -> portal.sh desplegar -> portal.sh validar (10/10).
# Uso: CONFIRMO=1 pruebas/rto-portal.sh [lab|nube]   (por defecto nube; lab = copia de contingencia en ctl01)
# La base (PostgreSQL y /opt/raiz/portal/postgres) no se toca: se mide la caida del servicio web.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
D=${1:-nube}
[ "${CONFIRMO:-}" = 1 ] || { echo "define CONFIRMO=1 (borra los contenedores del portal en $D)" >&2; exit 1; }
CTL=(ssh -n -o BatchMode=yes -J root@10.10.15.10 raizadmin@10.10.15.20)
case $D in
  lab)  OBJ=("${CTL[@]}") CLAVE=portal_portal-lab ;;
  nube) # shellcheck disable=SC1091
        [ ! -f "$HOME/.raiz_secrets.env" ] || . "$HOME/.raiz_secrets.env"
        IP=$(cd aprovisionamiento/nube && tofu output -no-color -raw ip_publica) || { echo "nube sin desplegar" >&2; exit 1; }
        OBJ=(ssh -n -o BatchMode=yes -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP") CLAVE=nube_nube-portal ;;
  *) echo "uso: $0 [lab|nube]" >&2; exit 2 ;;
esac
ahora() { date +%s; }
estado() {   # ok|falla de la ultima comprobacion de Gatus para el portal
  "${CTL[@]}" "curl -fsS http://10.10.1.20:8080/api/v1/endpoints/$CLAVE/statuses" \
    | python3 -c 'import json,sys; r=json.load(sys.stdin)["results"]; print("ok" if r and r[-1]["success"] else "falla")'
}

echo "estado inicial en Gatus: $(estado)"
t0=$(ahora); echo "$(date +%T) t0: docker rm -f app caddy"
"${OBJ[@]}" 'sudo -n docker rm -f raiz-portal-app-1 raiz-portal-caddy-1' >/dev/null
until [ "$(estado)" = falla ]; do sleep 2; done
t1=$(ahora); echo "$(date +%T) detectado por Gatus: $((t1 - t0)) s"
CONFIRMO=1 configuracion/portal/portal.sh desplegar "$D" >/dev/null 2>&1 || { echo "ERROR: el despliegue fallo"; exit 1; }
t2=$(ahora); echo "$(date +%T) desplegado: $((t2 - t0)) s"
configuracion/portal/portal.sh validar "$D" | tail -1
t3=$(ahora); echo "$(date +%T) validado (SSO y escritura): $((t3 - t0)) s"
until [ "$(estado)" = ok ]; do sleep 2; done
t4=$(ahora); echo "$(date +%T) Gatus en verde: $((t4 - t0)) s"
echo "RTO (borrado -> validado) = $((t3 - t0)) s; deteccion = $((t1 - t0)) s"
