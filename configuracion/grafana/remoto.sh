#!/usr/bin/env bash
# Se ejecuta DENTRO de ben-hua-srv01 como root. Grafana con SSO contra el Keycloak de la nube.
# Entorno: ORIGEN (compose.yaml), GRAFANA_IP, KC_PUBLICO (https://<fqdn>/sso). Idempotente.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${GRAFANA_IP:?}" "${KC_PUBLICO:?}"
B=/opt/raiz/grafana
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
faltan=()
for p in docker.io docker-cli docker-compose openssl curl; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
systemctl enable -q --now docker
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi
install -d -m 755 "$B"
install -d -m 755 -o 472 -g 0 "$B/datos"
cmp -s "$ORIGEN/compose.yaml" "$B/compose.yaml" || { install -m 644 "$ORIGEN/compose.yaml" "$B/compose.yaml"; cambio compose.yaml; }
printf 'GRAFANA_IP=%s\nKC_PUBLICO=%s\n' "$GRAFANA_IP" "$KC_PUBLICO" > "$B/.env.nuevo"
if cmp -s "$B/.env.nuevo" "$B/.env"; then rm "$B/.env.nuevo"; else mv "$B/.env.nuevo" "$B/.env"; cambio ".env ($KC_PUBLICO)"; fi
if [ ! -f "$B/grafana.env" ]; then
  (umask 077; printf 'GF_SECURITY_ADMIN_PASSWORD=%s\n' "$(openssl rand -base64 24 | tr -d '/+=')" > "$B/grafana.env")
  cambio "grafana.env (administrador local, no se muestra)"
fi
cd "$B"
if [ "$cambios" -gt 0 ]; then "${DC[@]}" up -d --force-recreate; else "${DC[@]}" up -d; fi
for _ in $(seq 30); do curl -fsS "http://$GRAFANA_IP:3000/api/health" >/dev/null 2>&1 && break; sleep 3; done
curl -fsS "http://$GRAFANA_IP:3000/api/health" >/dev/null || { echo "ERROR: Grafana no responde" >&2; exit 1; }
echo "cambios=$cambios"
