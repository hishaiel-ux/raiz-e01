#!/usr/bin/env bash
# shellcheck disable=SC2029,SC1090,SC1091  # expansion local intencionada; archivos de entorno del sistema
# Genera docs/as-built.md a partir del codigo (variables.tf, compose, inventario) y del estado real
# (VirtualBox, Proxmox, servicios). Solo lectura; nunca imprime cipassword, llaves ni secretos.
# Uso: pruebas/as-built.sh [> otro_archivo]   (por defecto escribe docs/as-built.md)
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
SALIDA=${1:-$RAIZ/docs/as-built.md}
S=(-n -o BatchMode=yes -o ConnectTimeout=8)   # -n: ssh no consume la entrada de los bucles
pve() { ssh "${S[@]}" "root@$1" "${@:2}" 2>/dev/null; }
ctl() { ssh "${S[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@" 2>/dev/null; }
ldap() { ssh "${S[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10 "$@" 2>/dev/null; }
idp() { ssh "${S[@]}" -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.11 "$@" 2>/dev/null; }
nas() { ssh "${S[@]}" usuario1@10.10.15.12 "$@" 2>/dev/null; }
vbox() { VBoxManage showvminfo "$1" --machinereadable 2>/dev/null | sed -n "s/^$2=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p"; }

{
echo "# Ficha técnica *as-built*: Proyecto RAÍZ"
echo
echo "Generada por \`pruebas/as-built.sh\` el $(date '+%d-%m-%Y %H:%M') a partir del código del repositorio (commit \`$(git -C "$RAIZ" rev-parse --short HEAD)\`) y del estado real del laboratorio. **No editar a mano:** vuelve a ejecutar el script."
echo
echo "## 1. Anfitrión"
echo
echo "| Dato | Valor |"
echo "|---|---|"
echo "| Sistema | $(. /etc/os-release; echo "$PRETTY_NAME"), kernel $(uname -r) |"
echo "| CPU / RAM | $(nproc) hilos / $(free -m | awk '/^Mem:/{print $2}') MB |"
echo "| VirtualBox | $(VBoxManage --version) |"
echo "| OpenTofu | $(tofu version 2>/dev/null | head -1 | awk '{print $2}') |"
echo "| Disco de las VMs | $(df -h "$HOME" | awk 'NR==2{print $1", "$4" libres de "$2}') |"
echo
echo "## 2. Capa 0: VMs de VirtualBox (código: \`aprovisionamiento/bootstrap/\`)"
echo
echo "| VM | Rol | vCPU | RAM (MB) | Anidación | Estado | Creación |"
echo "|---|---|---|---|---|---|---|"
for v in hq-xal-gw01:router:gw01/gw01.sh ben-coa-nas01:"NAS (RAID1, NFS, SMB, qnetd)":nas01/nas01.sh \
         hq-xal-hv01:"nodo Proxmox":"hv/hv.sh + instalación manual" hq-xal-hv02:"nodo Proxmox":"hv/hv.sh + instalación manual"; do
  IFS=: read -r n r c <<<"$v"
  echo "| $n | $r | $(vbox "$n" cpus) | $(vbox "$n" memory) | $(vbox "$n" nested-hw-virt) | $(vbox "$n" VMState) | \`$c\` |"
done
echo
echo "## 3. Proxmox"
echo
echo "| Dato | Valor |"
echo "|---|---|"
echo "| Versión | $(pve 10.10.15.10 pveversion | cut -d/ -f2) |"
echo "| Clúster | $(pve 10.10.15.10 "pvecm status" | awk -F': *' '/^Name:/{n=$2} /^Total votes:/{t=$2} /^Flags:/{f=$2} END{print n", "t" votos, "f}') |"
echo "| Almacenamiento compartido | $(pve 10.10.15.10 "pvesm status --storage nfs-proxmox-shared" | awk 'NR==2{print $1" ("$2", "$3")"}') |"
echo "| HA | $(pve 10.10.15.10 "ha-manager status" | grep -c '^service') recursos: $(pve 10.10.15.10 "ha-manager status" | sed -n 's/^service \(vm:[0-9]*\) (\([^,]*\), \(.*\))/\1 en \2 (\3)/p' | paste -sd ';' | sed 's/;/; /g') |"
echo "| Plantilla 9000 | $(pve 10.10.15.10 "qm config 9000" | grep -E '^(name|cores|memory):' | tr '\n' ' ') |"
echo
echo "## 4. VMs de servicio (código: \`aprovisionamiento/variables.tf\`, OpenTofu)"
echo
echo "| VM | VMID | Nodo actual | vCPU | RAM (MB) | VLAN / IP | Habilitada | Estado |"
echo "|---|---|---|---|---|---|---|---|"
sed -nE 's/^ *"([a-z0-9-]+)" *= *\{ *vm_id *= *([0-9]+),.*cores *= *([0-9]+), *mem *= *([0-9]+),.*vlan *= *([0-9]+), *ip *= *"([^"]+)".*enabled *= *(true|false).*/\1 \2 \3 \4 \5 \6 \7/p' \
  "$RAIZ/aprovisionamiento/variables.tf" | while read -r n id c m vl ip en; do
  nodo=""; est="no creada"
  for h in 10.10.15.10 10.10.15.11; do
    s=$(pve "$h" "qm status $id" | awk '{print $2}')
    [ -n "$s" ] && { nodo=$(pve "$h" hostname); est=$s; }
  done
  echo "| $n | $id | ${nodo:-—} | $c | $m | $vl / $ip | $en | $est |"
done
echo
echo "## 5. Servicios"
echo
echo "| Servicio | Host | Componente y versión | Código | Validación |"
echo "|---|---|---|---|---|"
img() { ctl "sudo -n docker inspect -f '{{.Config.Image}}' $1"; }
echo "| Correo (SPF, DKIM \`raiz2026\`, DMARC) | ctl01 | \`$(img raiz-correo-mail-1)\` | \`configuracion/correo/\`, \`contenedores/correo/\` | \`correo.sh validar\` |"
echo "| DNS (\`lab\` e \`int.litoralcafe.mx\`) | ctl01 | \`$(img raiz-correo-dns-1)\` | idem | idem |"
echo "| Monitoreo ($(ctl "curl -fsS http://10.10.1.20:8080/api/v1/endpoints/statuses" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))') comprobaciones) | ctl01 | \`$(img raiz-monitoreo-gatus-1)\` | \`configuracion/monitoreo/\` | \`monitoreo.sh validar\` |"
echo "| Directorio LDAP (TLS obligatorio) | ldap01 | slapd $(ldap "dpkg-query -W -f='\${Version}' slapd") | \`configuracion/directorio/\` | \`ldap.sh validar\` |"
echo "| Recurso compartido SMB por sede | NAS | samba $(nas "dpkg-query -W -f='\${Version}' samba") | \`configuracion/almacenamiento/\` | \`compartido.sh validar\` |"
echo "| Respaldo diario de ctl01 | ctl01 → NAS | \`raiz-respaldo.timer\`: $(ctl "systemctl show raiz-respaldo.timer -p NextElapseUSecRealtime --value") | idem | \`compartido.sh respaldo\` |"
echo "| RAID1 | NAS | $(nas "grep -A1 '^md' /proc/mdstat" | tr -s ' \n' ' ') | \`nas01/configurar-nas.sh\` | \`nas01.sh validar\` |"
iimg() { idp "sudo -n docker inspect -f '{{.Config.Image}}' $1" || echo "no desplegado"; }
echo "| Identidad (Keycloak, realm \`litoralcafe\`) | idp01 | \`$(iimg raiz-identidad-keycloak-1)\` + \`$(iimg raiz-identidad-db-1)\` | \`configuracion/identidad/\`, \`contenedores/identidad/\` | \`keycloak.sh validar\` |"
echo "| Grafana (OIDC contra Keycloak) | idp01 | \`$(iimg raiz-identidad-grafana-1)\` | idem | idem |"
echo "| Portal de trazabilidad (contingencia, SSO) | ctl01 :8443 | \`$(img raiz-portal-caddy-1)\` + \`$(img raiz-portal-app-1)\` + \`$(img raiz-portal-db-1)\` | \`configuracion/portal/\`, \`contenedores/portal/\` | \`portal.sh validar lab\` |"
nube=$(cd "$RAIZ/aprovisionamiento/nube" 2>/dev/null && tofu output -no-color -raw url_portal 2>/dev/null) || nube=""
case $nube in https://*) ;; *) nube="" ;; esac
echo "| Portal en la nube (Azure) | nube-app01 | ${nube:-no desplegado} | \`aprovisionamiento/nube/\` | \`portal.sh validar nube\` |"
echo
echo "## 6. Redes"
echo
echo "| Red | Interfaz del anfitrión | Rango | Puerta |"
echo "|---|---|---|---|"
. "${RAIZ_REDES:-$HOME/.config/raiz/redes.env}" 2>/dev/null || true
echo "| ADMIN (gestión) | ${RAIZ_ADMIN_IF:-$(VBoxManage list hostonlyifs | awk -F': *' '/^Name:/{n=$2} /^IPAddress:.*10\.10\.15\.1$/{print n}')} | 10.10.15.0/24 | sin puerta |"
echo "| TRUNK (VLAN 1, 17, 33, 49) | ${RAIZ_TRUNK_IF:-$(vbox hq-xal-gw01 hostonlyadapter1)} | 10.10.1/17/33/49.0/24 | gw01 .1 |"
echo
echo "## 7. Deudas declaradas"
echo
echo "Instalación manual de Proxmox (ISO desatendida en código, sin probar) · nube sin desplegar (falta \`az login\`) · VDI en HDD rotacional (incidente 29) · Windows Server 2025 no desplegado (RAM) · NAT temporal en hv01/hv02 · monitoreo y correo en el mismo ctl01 · NAS punto único de falla. Detalle: \`docs/referencia/requisitos.md\` y \`docs/runbook.md\`."
} > "$SALIDA"
echo "escrito: $SALIDA"
