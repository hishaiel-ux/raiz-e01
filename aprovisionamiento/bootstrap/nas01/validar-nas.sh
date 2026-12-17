#!/usr/bin/env bash
# Se ejecuta DENTRO del NAS como root. Solo lectura.
# Recibe por entorno las mismas variables que configurar-nas.sh.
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
A=$(por_mac "$MAC_ADMIN"); T=$(por_mac "$MAC_TRUNK")
MD=$(readlink -f "$(findmnt -no SOURCE /srv/storage 2>/dev/null)" 2>/dev/null)

tiene_ip()   { ip -4 -o addr show dev "$1" | grep -qF "inet $2 "; }
raid_uu()    { grep -A1 "^${MD##*/} :" /proc/mdstat | grep -q '\[UU\]'; }
etiqueta()   { [ "$(blkid -o value -s LABEL "$MD")" = RAID_RAIZ ]; }
en_conf()    { grep -q "UUID=$(mdadm --detail --export "$MD" | sed -n 's/^MD_UUID=//p')" /etc/mdadm/mdadm.conf; }
exportado()  { exportfs -v | tr -d '\n' | grep -q "/srv/storage/proxmox.*$1("; }
solo_hv()    { [ "$(exportfs -v | grep -c '(')" = "$(echo "${HV_IPS//,/ }" | wc -w)" ]; }
escucha()    { ss -ltn | grep -q ":$1 "; }
# SEDE_VLAN=0 significa IP sin etiqueta en el trunk (VLAN 1 de Xalapa, arquitectura distribuida), como ya
# contempla configurar-nas.sh. El validador buscaba siempre "$T.$SEDE_VLAN" y preguntaba por una interfaz
# inexistente (enp0s8.0): dos fallos falsos que abortaban el bootstrap (16-dic-2026).
if [ "$SEDE_VLAN" = 0 ]; then DEV_SEDE=$T; else DEV_SEDE=$T.$SEDE_VLAN; fi
ruta()       { [ "$(ip -4 route show default | wc -l)" = 1 ] && \
               ip -4 route show default | grep -qE "^default via $GW dev $DEV_SEDE( |$)"; }
modo700()    { [ "$(stat -c %a /srv/storage/iac-backups)" = 700 ]; }

probar "RAID1 [UU] en ${MD:-?}"            raid_uu
probar "montaje /srv/storage desde md"     test -n "$MD"
probar "etiqueta RAID_RAIZ"                etiqueta
probar "fstab por etiqueta"                grep -q '^LABEL=RAID_RAIZ ' /etc/fstab
probar "arreglo en mdadm.conf"             en_conf
probar "iac-backups con permisos 700"      modo700
for ip in ${HV_IPS//,/ }; do
  probar "export para $ip"                 exportado "$ip"
done
probar "export solo para los nodos"        solo_hv
probar "nfs-server activo"                 systemctl is-active -q nfs-server
probar "corosync-qnetd activo"             systemctl is-active -q corosync-qnetd
probar "puerto 2049 (NFS)"                 escucha 2049
probar "puerto 5403 (qnetd)"               escucha 5403
probar "$ADMIN_IP en $A"                   tiene_ip "$A" "$ADMIN_IP"
probar "$SEDE_IP en $DEV_SEDE"             tiene_ip "$DEV_SEDE" "$SEDE_IP"
probar "una sola ruta default por $GW"     ruta
probar "ping a la puerta $GW"              ping -c 2 -W 3 "$GW"
internet " por $GW"
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
