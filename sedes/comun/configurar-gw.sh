#!/usr/bin/env bash
# Se ejecuta DENTRO del router de una sede satelite (ben-<sede>-gw01) como root. Idempotente (cambios=0 al repetir).
# Hace: reenvio + NAT de salida, cortafuegos (nftables), DNS de la sede (dnsmasq) y tunel WireGuard al hub de Azure.
# Entorno: RED (p. ej. 10.10.17), SITIO (/20), WG_IP, LAN_MAC, NAT_MAC, DNS_INTERNOS, DNS_AD, DNS_EXTERNOS, WG_MTU,
#          HUB_ENDPOINT y HUB_PUBKEY (si faltan, todo queda listo salvo el tunel).
# Llave: si existe /tmp/raiz-wg.key (respaldo que trae el anfitrion) se usa esa; si no, se genera una.
#        La privada nunca se imprime; solo se muestra la publica.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${RED:?}" "${SITIO:?}" "${WG_IP:?}" "${LAN_MAC:?}" "${NAT_MAC:?}" "${DNS_INTERNOS:?}" "${DNS_AD:?}"
DNS_EXTERNOS=${DNS_EXTERNOS:-1.1.1.1}
WG_MTU=${WG_MTU:-1380}
HUB_IP=${HUB_IP:-${WG_IP%.*}.1}
WG=wg0
DIR=/etc/wireguard
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
escribir() {   # escribe stdin en $1 (modo $2) solo si difiere; 0 = cambio
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; return 1; fi
  install -D -m "$2" "$tmp" "$1"; rm -f "$tmp"; cambio "$1"
}
por_mac() {
  local d
  for d in /sys/class/net/*; do
    [ "$(cat "$d/address")" = "$1" ] && { echo "${d##*/}"; return 0; }
  done
  morir "ninguna interfaz con MAC $1"
}
LAN=$(por_mac "$LAN_MAC")
NAT=$(por_mac "$NAT_MAC")

# ---------- 1. Paquetes ----------
faltan=()
for p in wireguard-tools nftables dnsmasq-base; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi

# ---------- 2. Reenvio y cortafuegos ----------
escribir /etc/sysctl.d/99-raiz-router.conf 644 <<<'net.ipv4.ip_forward=1' || true
sysctl -q -p /etc/sysctl.d/99-raiz-router.conf

if escribir /etc/nftables.conf 755 <<EOF
#!/usr/sbin/nft -f
# Gestionado por sedes/comun/configurar-gw.sh: no editar a mano.
flush ruleset
table inet raiz {
  chain entrada {
    type filter hook input priority 0; policy drop;
    ct state established,related accept
    iif lo accept
    iifname "$LAN" accept                      # servidores de la sede y el anfitrion (.254)
    iifname "$WG" ip saddr { 10.10.0.0/16, 10.20.0.0/16 } accept
    ip protocol icmp accept
    udp dport 68 accept                        # DHCP de la NIC NAT de VirtualBox
  }
  chain reenvio {
    type filter hook forward priority 0; policy drop;
    oifname "$WG" tcp flags syn tcp option maxseg size set rt mtu   # MSS para el MTU del tunel
    ct state established,related accept
    iifname "$LAN" accept                      # la sede sale a Internet y a las otras sedes
    iifname "$WG" oifname "$LAN" ip saddr { 10.10.0.0/16, 10.20.0.0/16 } accept
  }
}
table ip raiz_nat {
  chain salida {
    type nat hook postrouting priority 100; policy accept;
    oifname "$NAT" ip saddr $SITIO ip daddr != 10.0.0.0/8 masquerade
  }
}
EOF
then nft -f /etc/nftables.conf; fi
systemctl enable -q nftables
nft list table inet raiz >/dev/null 2>&1 || { nft -f /etc/nftables.conf; cambio "reglas nftables cargadas"; }

# ---------- 3. DNS de la sede (dnsmasq solo como reenviador, en la IP del router) ----------
dns=$(printf 'listen-address=%s.1\nbind-interfaces\nno-resolv\nno-hosts\ndomain-needed\ncache-size=1000\n' "$RED")
for z in int.litoralcafe.mx lab.litoralcafe.mx; do
  for s in ${DNS_INTERNOS//,/ }; do dns+=$'\n'"server=/$z/$s"; done
done
dns+=$'\n'"server=/ad.litoralcafe.mx/$DNS_AD"
for s in ${DNS_EXTERNOS//,/ }; do dns+=$'\n'"server=$s"; done
escribir /etc/dnsmasq.d/raiz.conf 644 <<<"$dns" && reiniciar_dns=1 || reiniciar_dns=0
# dnsmasq-base no trae unidad de systemd: se define una minima (sin DHCP).
if escribir /etc/systemd/system/raiz-dns.service 644 <<'EOF'
[Unit]
Description=DNS de la sede (dnsmasq, reenviador)
After=network-online.target
Wants=network-online.target
[Service]
ExecStart=/usr/sbin/dnsmasq --keep-in-foreground --conf-file=/etc/dnsmasq.d/raiz.conf --user=nobody
Restart=on-failure
[Install]
WantedBy=multi-user.target
EOF
then systemctl daemon-reload; reiniciar_dns=1; fi
systemctl enable -q raiz-dns
if [ "$reiniciar_dns" = 1 ]; then systemctl restart raiz-dns; else systemctl start raiz-dns; fi

# ---------- 4. WireGuard hacia el hub ----------
install -d -m 700 "$DIR"
if [ -s /tmp/raiz-wg.key ]; then
  if ! cmp -s /tmp/raiz-wg.key "$DIR/raiz.key"; then install -m 600 /tmp/raiz-wg.key "$DIR/raiz.key"; cambio "llave WireGuard restaurada del respaldo del anfitrion"; fi
  rm -f /tmp/raiz-wg.key
elif [ ! -s "$DIR/raiz.key" ]; then
  (umask 077; wg genkey > "$DIR/raiz.key"); cambio "llave WireGuard nueva (no se muestra)"
fi
PUB=$(wg pubkey < "$DIR/raiz.key")

if [ -n "${HUB_ENDPOINT:-}" ] && [ -n "${HUB_PUBKEY:-}" ]; then
  if escribir "$DIR/$WG.conf" 600 <<EOF
# Gestionado por sedes/comun/configurar-gw.sh. La llave privada se carga de raiz.key.
[Interface]
Address = $WG_IP/24
MTU = $WG_MTU
PostUp = wg set %i private-key $DIR/raiz.key
# Primer paquete hacia el hub: dispara el handshake aunque la sede no tenga trafico propio (si no, el hub no
# conoce la direccion de esta sede y no puede alcanzarla hasta que algo salga de aqui).
PostUp = ping -c1 -W2 $HUB_IP >/dev/null 2>&1 || true

[Peer]
# hub en Azure (nube-app01): reenvia entre sedes
PublicKey = $HUB_PUBKEY
Endpoint = $HUB_ENDPOINT
AllowedIPs = 10.10.0.0/16, 10.20.0.0/16
PersistentKeepalive = 25
EOF
  then systemctl enable -q "wg-quick@$WG"; systemctl restart "wg-quick@$WG"; fi
  systemctl is-active -q "wg-quick@$WG" || { systemctl enable -q --now "wg-quick@$WG"; cambio "tunel $WG activo"; }
  # WireGuard resuelve el nombre del hub solo al arrancar. Si la nube se destruye y se recrea, cambia de IP:
  # cada 2 minutos se vuelve a resolver (con la misma IP no cambia nada).
  recargar=0
  if escribir /etc/systemd/system/raiz-wg-endpoint.service 644 <<EOF
[Unit]
Description=Volver a resolver el nombre del hub de WireGuard
After=wg-quick@$WG.service
[Service]
Type=oneshot
ExecStart=/usr/bin/wg set $WG peer $HUB_PUBKEY endpoint $HUB_ENDPOINT
EOF
  then recargar=1; fi
  if escribir /etc/systemd/system/raiz-wg-endpoint.timer 644 <<'EOF'
[Unit]
Description=Cada 2 minutos: raiz-wg-endpoint
[Timer]
OnBootSec=2min
OnUnitActiveSec=2min
[Install]
WantedBy=timers.target
EOF
  then recargar=1; fi
  if [ "$recargar" = 1 ]; then systemctl daemon-reload; fi
  systemctl enable -q --now raiz-wg-endpoint.timer
  hs=$(wg show "$WG" latest-handshakes 2>/dev/null | awk '{print $2}')
  echo "tunel:$([ "${hs:-0}" -gt 0 ] && echo "handshake hace $(( $(date +%s) - hs )) s" || echo "sin handshake aun (el hub debe conocer esta llave: sedes/nube/hub.sh)")"
else
  echo "tunel: falta sedes/nube/hub.conf (HUB_ENDPOINT y HUB_PUBKEY); todo lo demas quedo listo"
fi
echo "lan=$LAN nat=$NAT"
echo "llave_publica=$PUB"
echo "cambios=$cambios"
