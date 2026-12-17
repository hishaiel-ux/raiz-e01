#!/usr/bin/env bash
# NAS Debian (RAID1 + NFS + qnetd) sobre VirtualBox: crear, instalar, configurar, validar y borrar.
# Uso: nas01.sh crear|instalar|configurar|validar|borrar
# Por defecto trabaja sobre la VM de prueba "nas01-test" en redes internas aisladas.
# El RAID solo se crea con CONFIRMO_RAID=1 (regla del proyecto: confirmar antes de mdadm --create).
set -euo pipefail
set +x

AQUI=$(cd "$(dirname "$0")" && pwd)
VM=${VM:-nas01-test}
FQDN=${FQDN:-ben-coa-nas01.int.litoralcafe.mx}
ISO=${ISO:-$HOME/isos/debian-13.8.0-amd64-netinst.iso}
PUBKEY=${PUBKEY:-$HOME/.ssh/id_ed25519.pub}
SSH_PORT=${SSH_PORT:-2298}
ADMIN=${ADMIN:-intnet:raiz-test-admin}   # real: hostonly:<interfaz ADMIN>
TRUNK=${TRUNK:-intnet:raiz-test-trunk}   # misma red que gw01-test para probar la salida por 10.10.17.1
SYS_GB=${SYS_GB:-10}                     # real: 20
RAID_GB=${RAID_GB:-2}                    # real: 120
RAM_INSTALL=1024                         # con 768 MB el instalador pide interaccion
RAM_FINAL=${RAM_FINAL:-1536}
RAM_MINIMA=800
SERIE1=RAIZRAID1                         # numero de serie fijado por extradata (max. 20 caracteres)
SERIE2=RAIZRAID2
ADMIN_IP=${ADMIN_IP:-10.10.15.12/24}
# Distribuido (sedes/LEEME.md): la VLAN 17 es de Coatepec en otro equipo; el NAS pasa a la VLAN 1 de Xalapa.
if [ "${RAIZ_MODO:-}" = distribuido ]; then
  SEDE_VLAN=${SEDE_VLAN:-0} SEDE_IP=${SEDE_IP:-10.10.1.12/24} GW=${GW:-10.10.1.1}
fi
SEDE_VLAN=${SEDE_VLAN:-17}
SEDE_IP=${SEDE_IP:-10.10.17.12/24}
GW=${GW:-10.10.17.1}
HV_IPS=${HV_IPS:-10.10.15.10,10.10.15.11}

morir() { echo "ERROR: $*" >&2; exit 1; }
existe() { VBoxManage showvminfo "$VM" >/dev/null 2>&1; }
info() { VBoxManage showvminfo "$VM" --machinereadable | sed -n "s/^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p"; }
carpeta() { dirname "$(info CfgFile)"; }
# known_hosts en una ruta SIN espacios: ssh separa el valor de UserKnownHostsFile por espacios, y la
# carpeta de VirtualBox puede llevarlos ("~/VirtualBox VMs"), con lo que la llave acababa en ~/VirtualBox
# y sobrevivia al borrado de la VM, rompiendo la reinstalacion (16-dic-2026).
kh() { printf '%s\n' "${TMPDIR:-/tmp}/raiz-known-hosts-$VM"; }
disponible() { awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo; }
mac() { info "macaddress$1" | tr 'A-F' 'a-f' | sed 's/../&:/g; s/:$//'; }

en_vm() {
  ssh -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=8 \
    -o UserKnownHostsFile="$(kh)" -o StrictHostKeyChecking=accept-new \
    usuario1@127.0.0.1 "$@"
}

entorno() {   # variables para los scripts que corren dentro de la VM
  printf 'env MAC_ADMIN=%s MAC_TRUNK=%s MAC_NAT=%s SERIE1=%s SERIE2=%s RAID_BYTES=%s ADMIN_IP=%s SEDE_VLAN=%s SEDE_IP=%s GW=%s HV_IPS=%s' \
    "$(mac 1)" "$(mac 2)" "$(mac 3)" "$SERIE1" "$SERIE2" $(( RAID_GB * 1024 * 1024 * 1024 )) \
    "$ADMIN_IP" "$SEDE_VLAN" "$SEDE_IP" "$GW" "$HV_IPS"
}

encender() {
  local pide=$(( $1 + 900 ))
  [ "$(disponible)" -ge "$pide" ] || morir "solo $(disponible) MB disponibles; se piden $pide"
  VBoxManage startvm "$VM" --type headless
}

apagada() {
  for _ in $(seq 60); do
    [ "$(info VMState)" = poweroff ] && { sleep 3; return 0; }
    sleep 2
  done
  morir "la VM no se apago en 2 min"
}

ssh_abierto() { timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/$SSH_PORT; head -c4 <&3" 2>/dev/null | grep -q SSH-; }

esperar_ssh() {   # $1 = minutos
  local fin=$(( SECONDS + $1 * 60 )) m aviso=0 lento=$(( SECONDS + 25 * 60 ))
  while [ $SECONDS -lt $fin ]; do
    m=$(disponible)
    if [ "$m" -lt "$RAM_MINIMA" ]; then
      VBoxManage controlvm "$VM" poweroff
      morir "RAM disponible $m MB (< $RAM_MINIMA): VM apagada"
    fi
    [ "$(info VMState)" = running ] || morir "la VM se apago sola"
    if ssh_abierto; then echo "$(date +%T) SSH responde"; return 0; fi
    if [ $SECONDS -ge $aviso ]; then
      echo "$(date +%T) esperando; RAM disponible $m MB"; aviso=$(( SECONDS + 60 ))
      if [ $lento -gt 0 ] && [ $SECONDS -ge $lento ]; then lento=0
        echo "AVISO mas de 25 min sin SSH. Mira la pantalla: VBoxManage controlvm $VM screenshotpng /tmp/$VM.png"
        echo "      Una pantalla roja (\"Failed to run preseeded command\") es un instalador detenido: Ctrl+C y revisar."
      fi
    fi
    sleep 5
  done
  morir "tiempo agotado; la VM sigue encendida (revisar pantalla)"
}

conectar() {   # $1 = numero de NIC, $2 = intnet:<nombre> u hostonly:<interfaz>
  local tipo=${2%%:*} red=${2#*:}
  case $tipo in
    intnet)   VBoxManage modifyvm "$VM" "--nic$1" intnet "--intnet$1" "$red" ;;
    hostonly) VBoxManage modifyvm "$VM" "--nic$1" hostonly "--hostonlyadapter$1" "$red" ;;
    *) morir "red invalida: $2 (usa intnet:<nombre> u hostonly:<interfaz>)" ;;
  esac
  VBoxManage modifyvm "$VM" "--nictype$1" 82540EM
}

crear() {
  existe && morir "ya existe la VM $VM"
  rm -f -- "$(kh)"   # VM nueva: la llave de host de una anterior invalidaria accept-new
  [ -f "$ISO" ] || morir "no esta la ISO: $ISO"
  [ -f "$PUBKEY" ] || morir "no esta la llave publica: $PUBKEY"
  ssh-keygen -lf "$PUBKEY" >/dev/null || morir "llave publica invalida"
  ss -ltn | grep -qw ":$SSH_PORT" && morir "el puerto $SSH_PORT esta ocupado"
  if [ -z "${RAIZ_NAS_PASS:-}" ]; then
    [ -t 0 ] || morir "define RAIZ_NAS_PASS o ejecuta en una terminal"
    read -rsp "Contrasena para usuario1 y root (no se muestra): " RAIZ_NAS_PASS; echo
    [ -n "$RAIZ_NAS_PASS" ] || morir "contrasena vacia"
  fi

  local base disco clave carga
  base=$(LC_ALL=C VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  disco="$base/$VM/$VM.vdi"
  VBoxManage createvm --name "$VM" --ostype Debian13_64 --basefolder "$base" --register
  # Durante la instalacion solo existen la NAT y el disco del sistema:
  # el preseed de VirtualBox particiona /dev/sda y no debe ver los discos del RAID.
  VBoxManage modifyvm "$VM" --memory $RAM_INSTALL --cpus 2 --vram 16 --graphicscontroller vmsvga \
    --boot1 disk --boot2 dvd --boot3 none --boot4 none \
    --nic1 none --nic2 none --nic3 nat --nictype3 82540EM --natpf3 "ssh,tcp,127.0.0.1,$SSH_PORT,,22"
  VBoxManage createmedium disk --filename "$disco" --size $(( SYS_GB * 1024 ))
  VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 4
  VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$disco"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive

  clave=$(head -n1 "$PUBKEY")
  carga=$(base64 -w0 <<EOF
set -e
install -d -m 700 -o usuario1 -g usuario1 /home/usuario1/.ssh
echo '$clave' > /home/usuario1/.ssh/authorized_keys
chown usuario1:usuario1 /home/usuario1/.ssh/authorized_keys
chmod 600 /home/usuario1/.ssh/authorized_keys
echo 'usuario1 ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/90-raiz
chmod 440 /etc/sudoers.d/90-raiz
visudo -cf /etc/sudoers.d/90-raiz
EOF
)
  printf '%s' "$RAIZ_NAS_PASS" | VBoxManage unattended install "$VM" \
    --iso="$ISO" --user=usuario1 --user-password-file=stdin --hostname="$FQDN" \
    --locale=en_US --country=MX --time-zone=America/Mexico_City \
    --no-install-additions --package-selection-adjustment=minimal \
    --post-install-command="chroot /target /bin/sh -c \"echo $carga | base64 -d | sh\"" \
    --start-vm=none 2>&1 | sed -E 's/(password[[:space:]]*=).*/\1 [oculta]/'
  unset RAIZ_NAS_PASS

  find "$base/$VM" -maxdepth 1 -name 'Unattended-*' -exec chmod 600 {} +
  grep -qF "echo $carga | base64 -d | sh" "$base/$VM"/Unattended-*-vboxpostinstall.sh \
    || morir "VirtualBox altero el comando de post-instalacion; no arrancar"
  echo "CREADA: $VM (apagada). Siguiente: $0 instalar"
}

instalar() {
  existe || morir "primero: $0 crear"
  [ "$(info VMState)" = poweroff ] || morir "la VM debe estar apagada"
  [ "$(info nic1)" = none ] || morir "la VM ya paso por la instalacion"
  encender $RAM_INSTALL
  esperar_ssh 60
  sleep 5
  en_vm 'sudo -n true' || morir "no hay acceso por llave con sudo; revisar la post-instalacion"
  en_vm 'sudo -n poweroff' || true
  apagada

  local dir n serie; dir=$(carpeta)
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
  rm -f -- "$dir"/Unattended-*            # contienen el hash de la contrasena

  # Discos nuevos del RAID, con numero de serie fijo para identificarlos por /dev/disk/by-id.
  for n in 1 2; do
    [ ! -e "$dir/raid$n.vdi" ] || morir "ya existe $dir/raid$n.vdi; no se reutiliza"
    VBoxManage createmedium disk --filename "$dir/raid$n.vdi" --size $(( RAID_GB * 1024 ))
    VBoxManage storageattach "$VM" --storagectl SATA --port $(( n + 1 )) --device 0 --type hdd --medium "$dir/raid$n.vdi"
    serie=SERIE$n
    VBoxManage setextradata "$VM" "VBoxInternal/Devices/ahci/0/Config/Port$(( n + 1 ))/SerialNumber" "${!serie}"
  done

  conectar 1 "$ADMIN"
  conectar 2 "$TRUNK"
  VBoxManage modifyvm "$VM" --nicpromisc2 allow-all --memory "$RAM_FINAL"
  encender "$RAM_FINAL"
  esperar_ssh 5
  echo "INSTALADA: $VM. Siguiente: $0 configurar"
}

pasada() {   # ejecuta configurar-nas.sh dentro de la VM; deja la salida en $SALIDA
  local crear=$1 rc
  set +e
  en_vm "sudo -n $(entorno) CREAR_RAID=$crear bash -s" < "$AQUI/configurar-nas.sh" | tee "$SALIDA"
  rc=${PIPESTATUS[0]}
  set -e
  return "$rc"
}

configurar() {
  [ "$(info VMState)" = running ] || morir "la VM debe estar encendida"
  SALIDA=$(mktemp); trap 'rm -f "$SALIDA"' EXIT
  local rc=0
  pasada "${CONFIRMO_RAID:-0}" || rc=$?
  if [ $rc -eq 3 ]; then
    echo "Revisa los discos de arriba. Si son los correctos: CONFIRMO_RAID=1 $0 configurar"
    exit 3
  fi
  [ $rc -eq 0 ] || morir "la configuracion fallo (codigo $rc)"

  if grep -q '^REINICIAR=1' "$SALIDA"; then
    echo "$(date +%T) reiniciando para aplicar la red"
    en_vm 'sudo -n systemctl reboot' || true
    for _ in $(seq 30); do ssh_abierto || break; sleep 2; done
    sleep 5
    esperar_ssh 5
    echo "$(date +%T) segunda pasada (debe informar cambios=0)"
    pasada 0 || morir "la segunda pasada fallo"
  fi
}

validar() {
  [ "$(info VMState)" = running ] || morir "la VM debe estar encendida"
  en_vm "sudo -n $(entorno) bash -s" < "$AQUI/validar-nas.sh"
}

borrar() {
  case $VM in *-test) ;; *) morir "borrar solo admite VMs terminadas en -test" ;; esac
  existe || morir "no existe $VM"
  local dir r; dir=$(carpeta)
  read -rp "Escribe el nombre de la VM para borrarla ($VM): " r
  [ "$r" = "$VM" ] || morir "cancelado"
  if [ "$(info VMState)" != poweroff ]; then VBoxManage controlvm "$VM" poweroff; apagada; fi
  VBoxManage unregistervm "$VM" --delete       # borra tambien los discos conectados (sistema y RAID)
  rm -f -- "$dir"/Unattended-* "$dir/known_hosts" "$(kh)"
  [ ! -d "$dir" ] || rmdir -- "$dir" || echo "AVISO: quedan archivos en $dir"
  echo "BORRADA: $VM"
}

case ${1:-} in
  crear|instalar|configurar|validar|borrar) "$1" ;;
  *) echo "Uso: $0 crear|instalar|configurar|validar|borrar" >&2; exit 2 ;;
esac
