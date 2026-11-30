#!/usr/bin/env bash
# Se ejecuta DENTRO del router como root. Lado del laboratorio de la VPN sitio-a-nube (S11).
# gw01 inicia el tunel WireGuard hacia la VM de la nube (atraviesa las NAT de VirtualBox y de casa).
# Entorno: NUBE_ENDPOINT (ip:puerto) y NUBE_PUBKEY (llave publica del par). Sin ellos, solo prepara
# la llave y las reglas y muestra la llave publica de gw01 para configurar el otro extremo.
# Idempotente. La llave privada nunca sale de /etc/wireguard (600) ni se escribe en el .conf.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
WG=wg-nube
DIR=/etc/wireguard
TUNEL=10.20.15.2/24          # gestion de la nube (F p.6); la VM de la nube usa 10.20.15.1
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
escribir() {   # escribe stdin en $1 (modo $2) solo si difiere
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; return 1; fi
  install -m "$2" "$tmp" "$1"; rm -f "$tmp"; cambio "$1"
}

dpkg-query -W -f='${db:Status-Abbrev}' wireguard-tools 2>/dev/null | grep -q '^ii' || {
  apt-get update -q; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends wireguard-tools
  cambio "paquete wireguard-tools"; }

install -d -m 700 "$DIR"
if [ ! -f "$DIR/raiz.key" ]; then
  (umask 077; wg genkey > "$DIR/raiz.key"); cambio "llave privada de gw01 (no se muestra)"
fi
PUB=$(wg pubkey < "$DIR/raiz.key")

# ---------- Reglas minimas desde la nube (cadena propia, idempotente) ----------
# Permitido desde la nube: Keycloak (OIDC del portal), SMB de respaldos del NAS (A5) y envio de correo.
REGLAS="-A RAIZ-NUBE -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A RAIZ-NUBE -d 10.10.1.11/32 -p tcp -m tcp --dport 8080 -j ACCEPT
-A RAIZ-NUBE -d 10.10.17.12/32 -p tcp -m tcp --dport 445 -j ACCEPT
-A RAIZ-NUBE -d 10.10.1.20/32 -p tcp -m tcp --dport 587 -j ACCEPT
-A RAIZ-NUBE -p icmp -j ACCEPT
-A RAIZ-NUBE -j DROP"
if iptables -N RAIZ-NUBE 2>/dev/null; then cambio "cadena RAIZ-NUBE"; fi
if [ "$(iptables -S RAIZ-NUBE | grep -v '^-N')" != "$REGLAS" ]; then
  iptables -F RAIZ-NUBE
  while read -r r; do read -ra a <<<"${r#-A RAIZ-NUBE }"; iptables -A RAIZ-NUBE "${a[@]}"; done <<<"$REGLAS"
  cambio "reglas RAIZ-NUBE"
fi
for c in FORWARD INPUT; do
  iptables -C "$c" -i "$WG" -j RAIZ-NUBE 2>/dev/null || { iptables -I "$c" 1 -i "$WG" -j RAIZ-NUBE; cambio "$c -i $WG -> RAIZ-NUBE"; }
done
[ "$cambios" -eq 0 ] || netfilter-persistent save >/dev/null

# ---------- Tunel (solo si ya se conoce el otro extremo) ----------
if [ -n "${NUBE_ENDPOINT:-}" ] && [ -n "${NUBE_PUBKEY:-}" ]; then
  if escribir "$DIR/$WG.conf" 600 <<EOF
# Gestionado por configurar-vpn.sh. La llave privada se carga desde raiz.key (no se copia aqui).
[Interface]
Address = $TUNEL
PostUp = wg set %i private-key $DIR/raiz.key

[Peer]
PublicKey = $NUBE_PUBKEY
Endpoint = $NUBE_ENDPOINT
AllowedIPs = 10.20.0.0/16
PersistentKeepalive = 25
EOF
  then systemctl enable -q "wg-quick@$WG"; systemctl restart "wg-quick@$WG"; fi
  systemctl is-active -q "wg-quick@$WG" || { systemctl enable -q --now "wg-quick@$WG"; cambio "tunel $WG activo"; }
  echo "estado: $(wg show "$WG" latest-handshakes 2>/dev/null | awk '{print ($2>0) ? "con handshake" : "sin handshake aun"}')"
else
  echo "estado: esperando NUBE_ENDPOINT y NUBE_PUBKEY (el tunel no se levanta todavia)"
fi
echo "llave_publica_gw01=$PUB"
echo "cambios=$cambios"
