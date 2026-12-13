#!/usr/bin/env bash
# Se ejecuta DENTRO del servidor como root. DNS secundario (CoreDNS) de la arquitectura distribuida:
#   - lab.litoralcafe.mx: copia por transferencia de zona (AXFR) del primario (mail01 de Coatepec), que genera la
#     clave DKIM. CoreDNS reintenta solo si el primario aun no responde y conserva la zona si luego se cae.
#   - int.litoralcafe.mx: el mismo archivo del repositorio que usa el primario (no depende de ninguna otra sede).
#   - el resto se reenvia a Internet.
# Entorno: ORIGEN (compose.yaml e int.litoralcafe.mx.zone), PRIMARIO (IP del primario), DNS_IP (donde escucha).
# Idempotente.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${PRIMARIO:?}" "${DNS_IP:?}"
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
for f in compose.yaml int.litoralcafe.mx.zone; do
  cmp -s "$ORIGEN/$f" "$B/$f" || { install -m 644 "$ORIGEN/$f" "$B/$f"; cambio "$f"; }
done
core=$(cat <<EOF
lab.litoralcafe.mx:53 {
    bind $DNS_IP
    secondary {
        transfer from $PRIMARIO
    }
}
int.litoralcafe.mx:53 {
    bind $DNS_IP
    file /etc/coredns/int.litoralcafe.mx.zone
    reload 10s
}
.:53 {
    bind $DNS_IP
    forward . 1.1.1.1 9.9.9.9
    cache 30
}
EOF
)
if [ "$core" != "$(cat "$B/Corefile" 2>/dev/null)" ]; then printf '%s\n' "$core" > "$B/Corefile"; cambio Corefile; fi
cd "$B"
if [ "$cambios" -gt 0 ]; then "${DC[@]}" up -d --force-recreate; else "${DC[@]}" up -d; fi
# La primera transferencia tarda unos segundos; si el primario no esta, solo se avisa (CoreDNS sigue reintentando).
for _ in $(seq 10); do dig +short +time=2 @"$DNS_IP" mail.lab.litoralcafe.mx | grep -q . && break; sleep 3; done
if dig +short +time=2 @"$DNS_IP" mail.lab.litoralcafe.mx | grep -q .; then echo "OK    lab.litoralcafe.mx copiada de $PRIMARIO"
else echo "AVISO aun sin copia de lab.litoralcafe.mx (primario $PRIMARIO encendido y con tunel?); CoreDNS reintenta solo"; fi
echo "cambios=$cambios"
