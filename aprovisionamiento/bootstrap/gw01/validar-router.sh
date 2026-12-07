#!/usr/bin/env bash
# Se ejecuta DENTRO del router. Solo lectura. Argumentos: MAC trunk y MAC NAT.
set -uo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
fallos=0
probar() {
  local nombre=$1; shift
  if "$@" >/dev/null 2>&1 </dev/null; then echo "OK    $nombre"; else echo "FALLA $nombre"; fallos=$((fallos+1)); fi
}
por_mac() { ip -o link | grep -v '@' | grep -i "link/ether $1" | awk -F': ' '{print $2; exit}'; }
T=$(por_mac "$1"); N=$(por_mac "$2")
tiene_ip() { ip -4 -o addr show dev "$1" | grep -qF "inet $2 "; }
nat_ok() { sudo -n iptables -t nat -C POSTROUTING -s 10.10.0.0/16 -o "$N" -j MASQUERADE; }

probar "10.10.1.1 en $T"      tiene_ip "$T"    10.10.1.1/24
probar "10.10.17.1 en $T.17"  tiene_ip "$T.17" 10.10.17.1/24
probar "10.10.33.1 en $T.33"  tiene_ip "$T.33" 10.10.33.1/24
probar "10.10.49.1 en $T.49"  tiene_ip "$T.49" 10.10.49.1/24
for v in 2 18 34 50; do
  probar "10.10.$v.1 en $T.$v (usuarios)" tiene_ip "$T.$v" "10.10.$v.1/24"
done
probar "DHCP (dnsmasq) activo"        systemctl is-active -q dnsmasq
probar "DHCP escucha en UDP 67"       bash -c "ss -lun | grep -q ':67 '"
probar "reenvio IPv4"         test "$(cat /proc/sys/net/ipv4/ip_forward)" = 1
probar "regla MASQUERADE"     nat_ok
probar "reglas persistidas"   sudo -n grep -q MASQUERADE /etc/iptables/rules.v4
probar "salida a Internet"    ping -c 2 -W 3 1.1.1.1
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
