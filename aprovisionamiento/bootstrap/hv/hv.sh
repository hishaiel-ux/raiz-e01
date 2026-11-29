#!/usr/bin/env bash
# VMs de Proxmox (hv01/hv02) sobre VirtualBox. La instalacion de Proxmox sigue siendo MANUAL:
# VBoxManage unattended no reconoce la ISO de PVE 9.3 (IsInstallSupported=off).
# Uso: hv.sh crear <vm> | datos <vm> | expulsar <vm>
#   crear    crea la VM con la ISO de Proxmox (no la arranca)
#   datos    muestra los valores para el instalador (MAC de gestion, IP, FQDN)
#   expulsar retira la ISO con la VM apagada (evita volver al instalador, incidente 7)
set -euo pipefail

ESTADO=${RAIZ_REDES:-$HOME/.config/raiz/redes.env}
ISO=${ISO:-$HOME/isos/proxmox-ve_9.3-1.iso}
HV_RAM=${HV_RAM:-4608}
HV_CPUS=${HV_CPUS:-4}
HV_DISCO_GB=${HV_DISCO_GB:-32}

morir() { echo "ERROR: $*" >&2; exit 1; }
VM=${2:-}
case $VM in
  hq-xal-hv01) IP=10.10.15.10 ;;
  hq-xal-hv02) IP=10.10.15.11 ;;
  *) morir "VM desconocida: '${VM}' (usa hq-xal-hv01 o hq-xal-hv02)" ;;
esac
info() { VBoxManage showvminfo "$VM" --machinereadable | sed -n "s/^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p"; }

crear() {
  VBoxManage showvminfo "$VM" >/dev/null 2>&1 && morir "ya existe $VM"
  [ -f "$ESTADO" ] || morir "falta $ESTADO (ejecuta redes.sh crear)"
  # shellcheck disable=SC1090
  . "$ESTADO"
  [ -f "$ISO" ] || morir "no esta la ISO: $ISO"
  LC_ALL=C VBoxManage list hostinfo | grep -qiE 'nested.*(yes|true)' \
    || echo "AVISO: VirtualBox no informa virtualizacion anidada; revisar KVM del anfitrion"

  local base disco
  base=$(LC_ALL=C VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  disco="$base/$VM/$VM.vdi"
  VBoxManage createvm --name "$VM" --ostype Debian_64 --basefolder "$base" --register
  VBoxManage modifyvm "$VM" --memory "$HV_RAM" --cpus "$HV_CPUS" --vram 16 --graphicscontroller vmsvga \
    --nested-hw-virt on --boot1 disk --boot2 dvd --boot3 none --boot4 none \
    --nic1 hostonly --hostonlyadapter1 "$RAIZ_ADMIN_IF" --nictype1 82540EM \
    --nic2 hostonly --hostonlyadapter2 "$RAIZ_TRUNK_IF" --nictype2 82540EM --nicpromisc2 allow-all \
    --nic3 nat --nictype3 82540EM
  VBoxManage createmedium disk --filename "$disco" --size $(( HV_DISCO_GB * 1024 ))
  VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2
  VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$disco"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$ISO"
  echo "CREADA: $VM (apagada, con la ISO de Proxmox)."
  datos
}

datos() {
  local m; m=$(info macaddress1 | sed 's/../&:/g; s/:$//')
  cat <<EOF
Datos para el instalador de Proxmox ($VM):
  Disco ............ el de ${HV_DISCO_GB} GB, ext4
  Zona horaria ..... America/Mexico_City
  Contrasena root .. <SECRETO>
  NIC de gestion ... la de MAC $m
  FQDN ............. $VM.int.litoralcafe.mx
  IP / gateway / DNS $IP/24 / 10.10.15.1 / 1.1.1.1
Al terminar: apaga la VM y ejecuta '$0 expulsar $VM' antes de volver a arrancarla.
EOF
}

expulsar() {
  [ "$(info VMState)" = poweroff ] || morir "apaga $VM primero"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
  echo "ISO retirada de $VM"
}

case ${1:-} in
  crear|datos|expulsar) "$1" ;;
  *) echo "Uso: $0 crear|datos|expulsar <hq-xal-hv01|hq-xal-hv02>" >&2; exit 2 ;;
esac
