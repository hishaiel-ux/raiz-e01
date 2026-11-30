#!/usr/bin/env bash
# Se ejecuta DENTRO del router como root. Idempotente: al repetirlo informa cambios=0.
# Argumentos: MAC de la NIC trunk y MAC de la NIC NAT.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

por_mac() {
  local d
  for d in /sys/class/net/*; do
    case ${d##*/} in *.*) continue ;; esac   # las subinterfaces heredan la MAC
    [ "$(cat "$d/address")" = "$1" ] && { echo "${d##*/}"; return 0; }
  done
  echo "ERROR: ninguna interfaz con MAC $1" >&2; return 1
}
T=$(por_mac "$1")
N=$(por_mac "$2")
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }

escribir() {   # escribe stdin en $1 solo si difiere; devuelve 0 si cambio
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; return 1; fi
  install -m 644 "$tmp" "$1"; rm -f "$tmp"; cambio "$1"
}

faltan=()
for p in vlan iptables iptables-persistent iputils-ping dnsmasq; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi

escribir /etc/modules-load.d/8021q.conf <<<'8021q' || true
modprobe 8021q

[ -f /etc/network/interfaces.orig ] || cp /etc/network/interfaces /etc/network/interfaces.orig
if escribir /etc/network/interfaces <<EOF
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

# NAT (salida a Internet)
auto $N
iface $N inet dhcp

# TRUNK: VLAN 1 sin etiqueta
auto $T
iface $T inet static
    address 10.10.1.1/24

auto $T.17
iface $T.17 inet static
    address 10.10.17.1/24

auto $T.33
iface $T.33 inet static
    address 10.10.33.1/24

auto $T.49
iface $T.49 inet static
    address 10.10.49.1/24

# Usuarios por sede (F p.6): VLAN = tercer octeto
auto $T.2
iface $T.2 inet static
    address 10.10.2.1/24

auto $T.18
iface $T.18 inet static
    address 10.10.18.1/24

auto $T.34
iface $T.34 inet static
    address 10.10.34.1/24

auto $T.50
iface $T.50 inet static
    address 10.10.50.1/24
EOF
then
  # Sin cortes: no se baja nada; ifup solo levanta lo que aun no existe (la NAT no se toca).
  for i in "$T" "$T.17" "$T.33" "$T.49" "$T.2" "$T.18" "$T.34" "$T.50"; do
    ip link show "$i" >/dev/null 2>&1 || ifup "$i"
  done
fi

# DHCP solo en las VLAN de usuarios, rango .100-.250 (F p.6); DNS del laboratorio en ctl01.
dhcp=$(printf 'port=0
bind-dynamic
dhcp-authoritative
')
for v in 2:xalapa 18:coatepec 34:huatusco 50:cordoba; do
  n=${v%%:*} s=${v#*:}
  dhcp+=$(printf '
interface=%s.%s
dhcp-range=set:%s,10.10.%s.100,10.10.%s.250,255.255.255.0,12h
dhcp-option=tag:%s,option:router,10.10.%s.1' "$T" "$n" "$s" "$n" "$n" "$s" "$n")
done
dhcp+=$(printf '
dhcp-option=option:dns-server,10.10.1.20
dhcp-option=option:domain-name,int.litoralcafe.mx
')
if escribir /etc/dnsmasq.d/raiz.conf <<<"$dhcp"; then systemctl restart dnsmasq; fi
systemctl enable -q --now dnsmasq

escribir /etc/sysctl.d/99-router.conf <<<'net.ipv4.ip_forward=1' || true
sysctl -q -p /etc/sysctl.d/99-router.conf

regla=(POSTROUTING -s 10.10.0.0/16 -o "$N" -j MASQUERADE)
if ! iptables -t nat -C "${regla[@]}" 2>/dev/null; then
  iptables -t nat -A "${regla[@]}"
  netfilter-persistent save
  cambio "regla MASQUERADE"
fi

echo "trunk=$T nat=$N cambios=$cambios"
