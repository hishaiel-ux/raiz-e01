#!/usr/bin/env bash
# Resumen del estado del laboratorio en una pantalla (para la defensa y el video). Solo lectura:
# no envia correos ni cambia nada. Para la validacion completa usa "make validar".
# shellcheck disable=SC2029  # expansion local intencionada
set -uo pipefail
S=(-n -o BatchMode=yes -o ConnectTimeout=6)
pve() { ssh "${S[@]}" "root@$1" "${@:2}" 2>/dev/null; }
ctl() { ssh "${S[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@" 2>/dev/null; }
nas() { ssh "${S[@]}" usuario1@10.10.15.12 "$@" 2>/dev/null; }
ok() { printf '  %-28s %s\n' "$1" "$2"; }

echo "== Anfitrion ($(date '+%d-%m-%Y %H:%M'))"
ok "RAM disponible" "$(free -m | awk '/^Mem:/{print $7" MB de "$2}')"
ok "VMs de VirtualBox" "$(VBoxManage list runningvms | wc -l) en marcha: $(VBoxManage list runningvms | cut -d'"' -f2 | paste -sd ' ')"
echo "== Proxmox"
ok "Cluster" "$(pve 10.10.15.10 'pvecm status' | awk -F': *' '/^Total votes:/{t=$2} /^Flags:/{f=$2} END{print t" votos, "f}')"
ok "NFS compartido" "$(for h in 10.10.15.10 10.10.15.11; do pve $h 'pvesm status --storage nfs-proxmox-shared' | awk 'NR==2{printf "%s ", $3}'; done)"
ok "HA" "$(pve 10.10.15.10 'ha-manager status' | sed -n 's/^service \(vm:[0-9]*\) (\([^,]*\), \(.*\))/\1@\2=\3/p' | paste -sd ' ')"
ok "VMs" "$(for h in 10.10.15.10 10.10.15.11; do pve $h 'qm list' | awk 'NR>1 && $3=="running"{printf "%s ", $1}'; done)"
echo "== NAS"
ok "RAID" "$(nas "grep -A1 '^md' /proc/mdstat | grep -o '\[[U_]*\]'")"
ok "Servicios" "$(nas 'systemctl is-active nfs-server smbd corosync-qnetd' | paste -sd ' ')"
echo "== Monitoreo (Gatus en ctl01)"
ctl "curl -fsS http://10.10.1.20:8080/api/v1/endpoints/statuses" | python3 -c '
import json,sys
d=json.load(sys.stdin); mal=[e["name"] for e in d if not (e.get("results") and e["results"][-1]["success"])]
print("  %-28s %d/%d en verde%s" % ("Comprobaciones", len(d)-len(mal), len(d), ("; FALLAN: "+", ".join(mal)) if mal else ""))' \
  || echo "  Gatus no responde (ctl01 caido o contenedor detenido)"
ok "Tablero" "configuracion/monitoreo/monitoreo.sh tablero"
