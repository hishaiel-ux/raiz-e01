#!/usr/bin/env bash
# Se ejecuta DENTRO del servidor como root. DNS secundario con las zonas copiadas del primario.
# Entorno: ORIGEN (compose.yaml), ZONAS (carpeta con *.zone), DNS_IP (IP donde escucha). Idempotente.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${ZONAS:?}" "${DNS_IP:?}"
B=/opt/raiz/dns
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
faltan=()
for p in docker.io docker-cli docker-compose bind9-dnsutils; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
systemctl enable -q --now docker
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi
install -d -m 755 "$B"
cmp -s "$ORIGEN/compose.yaml" "$B/compose.yaml" || { install -m 644 "$ORIGEN/compose.yaml" "$B/compose.yaml"; cambio compose.yaml; }
core=""
for z in "$ZONAS"/*.zone; do
  [ -f "$z" ] || continue
  n=$(basename "$z" .zone)
  cmp -s "$z" "$B/$n.zone" || { install -m 644 "$z" "$B/$n.zone"; cambio "zona $n"; }
  core+=$(printf '%s:53 {\n    bind %s\n    file /etc/coredns/%s.zone\n    reload 10s\n}\n' "$n" "$DNS_IP" "$n")$'\n'
done
[ -n "$core" ] || { echo "ERROR: no llegaron zonas" >&2; exit 1; }
core+=$(printf '.:53 {\n    bind %s\n    forward . 1.1.1.1 9.9.9.9\n    cache 30\n}\n' "$DNS_IP")
if [ "$core" != "$(cat "$B/Corefile" 2>/dev/null)" ]; then printf '%s\n' "$core" > "$B/Corefile"; cambio Corefile; fi
cd "$B"
if [ "$cambios" -gt 0 ]; then "${DC[@]}" up -d --force-recreate; else "${DC[@]}" up -d; fi
echo "cambios=$cambios"
