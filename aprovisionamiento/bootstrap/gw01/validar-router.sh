#!/usr/bin/env bash
# Se ejecuta DENTRO del router. Solo lectura. Argumentos: MAC trunk y MAC NAT.
set -uo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
fallos=0
probar() {
  local nombre=$1; shift
  if "$@" >/dev/null 2>&1 </dev/null; then echo "OK    $nombre"; else echo "FALLA $nombre"; fallos=$((fallos+1)); fi
}
# Internet: ICMP o, si la red del anfitrion o el NAT de VirtualBox bloquean ICMP, TCP 443 (dice cual paso).
internet() {
  if ping -c 2 -W 3 1.1.1.1 >/dev/null 2>&1; then echo "OK    salida a Internet${1:-} (ICMP)"
  elif timeout 5 bash -c "exec 3<>/dev/tcp/1.1.1.1/443" 2>/dev/null; then echo "OK    salida a Internet${1:-} (TCP 443; ICMP bloqueado)"
  else echo "FALLA salida a Internet${1:-} (ni ICMP ni TCP 443)"; fallos=$((fallos+1)); fi
}
por_mac() { ip -o link | grep -v '@' | grep -i "link/ether $1" | awk -F': ' '{print $2; exit}'; }
T=$(por_mac "$1"); N=$(por_mac "$2")
tiene_ip() { ip -4 -o addr show dev "$1" | grep -qF "inet $2 "; }
nat_ok() { sudo -n iptables -t nat -C POSTROUTING -s 10.10.0.0/16 -o "$N" -j MASQUERADE; }

# Las VLAN que debe servir este router dependen del modo, igual que en configurar-router.sh: con
# RAIZ_MODO=distribuido las sedes 17, 33 y 49 tienen su propio router en otro equipo y aqui NO existen.
# Sin esta distincion el validador daba 6 fallos falsos sobre una configuracion correcta (16-dic-2026).
if [ "${RAIZ_MODO:-}" = distribuido ]; then SERVIDORES="" USUARIOS="2"
else SERVIDORES="17 33 49" USUARIOS="2 18 34 50"; fi
probar "10.10.1.1 en $T"      tiene_ip "$T"    10.10.1.1/24
for v in $SERVIDORES; do
  probar "10.10.$v.1 en $T.$v" tiene_ip "$T.$v" "10.10.$v.1/24"
done
for v in $USUARIOS; do
  probar "10.10.$v.1 en $T.$v (usuarios)" tiene_ip "$T.$v" "10.10.$v.1/24"
done
[ "${RAIZ_MODO:-}" = distribuido ] && echo "INFO  modo distribuido: VLAN 17, 33 y 49 viven en las otras sedes"
probar "DHCP (dnsmasq) activo"        systemctl is-active -q dnsmasq
probar "DHCP escucha en UDP 67"       bash -c "ss -lun | grep -q ':67 '"
probar "reenvio IPv4"         test "$(cat /proc/sys/net/ipv4/ip_forward)" = 1
probar "regla MASQUERADE"     nat_ok
probar "reglas persistidas"   sudo -n grep -q MASQUERADE /etc/iptables/rules.v4
internet ""
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
