#!/usr/bin/env bash
# VMs de Proxmox (hv01/hv02) sobre VirtualBox. VBoxManage unattended no reconoce la ISO de PVE 9.3; en su lugar
# 'iso'/'instalar' usan answer.toml (validado en la laptop Intel el 10-12-2026). 'datos' queda para hacerlo a mano.
# Uso: hv.sh crear <vm> | datos <vm> | iso <vm> | instalar <vm> | expulsar <vm>
#   crear    crea la VM con la ISO de Proxmox (no la arranca)
#   iso      prepara y monta una ISO desatendida (answer.toml); requiere proxmox-auto-install-assistant
#   datos    muestra los valores para el instalador (MAC de gestion, IP, FQDN)
#   instalar todo sin atencion: ISO desatendida, instalacion, expulsar y arrancar (retoma segun el estado)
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
  # Un nodo reconstruido trae llave de host NUEVA. 'StrictHostKeyChecking=accept-new' no ayuda: acepta
  # hosts desconocidos, no llaves cambiadas. Sin esto, 'esperar' aguardaba 45 min un SSH que nunca
  # llegaba y pve.sh fallaba al llegar al QDevice (16-dic-2026).
  ssh-keygen -R "$IP" >/dev/null 2>&1 || true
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
    --nic1 hostonly --hostonlyadapter1 "$RAIZ_ADMIN_IF" --nictype1 82540EM --nicpromisc1 allow-all \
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

# ---------- Instalacion desatendida (proxmox-auto-install-assistant, PVE >= 8.2) ----------
# 'respuesta' escribe el answer.toml del nodo; 'iso' prepara una ISO que instala sola con ese archivo.
# La contrasena de root llega en RAIZ_PVE_PASS (o se pide sin eco) y solo se guarda su hash SHA-512.
# La ISO resultante contiene el hash: queda en ~/isos (fuera del repositorio), con permisos 600.
ISO_AUTO=${ISO_AUTO:-$HOME/isos/pve-auto-$VM.iso}
LLAVE_PUB=${LLAVE_PUB:-$HOME/.ssh/id_ed25519.pub}

respuesta() {   # $1 = archivo de salida
  [ -f "$ESTADO" ] || morir "falta $ESTADO (ejecuta redes.sh crear)"
  VBoxManage showvminfo "$VM" >/dev/null 2>&1 || morir "crea antes la VM (la MAC de gestion sale de ella)"
  [ -f "$LLAVE_PUB" ] || morir "no esta la llave publica $LLAVE_PUB"
  if [ -z "${RAIZ_PVE_PASS:-}" ]; then
    [ -t 0 ] || morir "define RAIZ_PVE_PASS o ejecuta en una terminal"
    read -rsp "Contrasena de root para $VM (no se muestra): " RAIZ_PVE_PASS; echo
  fi
  [ ${#RAIZ_PVE_PASS} -ge 8 ] || morir "la contrasena debe tener al menos 8 caracteres"
  local hash mac
  hash=$(printf '%s' "$RAIZ_PVE_PASS" | openssl passwd -6 -stdin)
  mac=$(info macaddress1 | tr 'A-F' 'a-f')
  umask 077
  cat > "$1" <<EOF
# answer.toml generado por hv.sh para $VM (no se versiona: contiene el hash de la contrasena).
[global]
keyboard = "es"
country = "mx"
fqdn = "$VM.int.litoralcafe.mx"
mailto = "root@localhost"
timezone = "America/Mexico_City"
root-password-hashed = "$hash"
root-ssh-keys = ["$(cat "$LLAVE_PUB")"]
reboot-on-error = false

[network]
source = "from-answer"
cidr = "$IP/24"
gateway = "10.10.15.1"
dns = "1.1.1.1"
# La NIC de gestion se elige por MAC (regla 8: nunca por nombre enp*/eth*).
filter.ID_NET_NAME_MAC = "*$mac"

[disk-setup]
filesystem = "ext4"
disk-list = ["sda"]
EOF
  unset RAIZ_PVE_PASS hash
}

# El asistente solo se empaqueta para Debian/Proxmox. Si no esta en el anfitrion, ASISTENTE=root@<nodo>
# lo usa por SSH en un Proxmox ya instalado (sube ISO y answer.toml a /var/tmp, baja la ISO y borra los restos).
ASISTENTE=${ASISTENTE:-}
iso() {
  [ -f "$ISO" ] || morir "no esta la ISO: $ISO"
  local tmp; tmp=$(mktemp -d)
  # Comillas dobles: la ruta se fija ahora; con simples, al salir 'tmp' (local) ya no existe y set -u
  # corta la limpieza (el answer.toml con el hash quedaba en /tmp; visto en la laptop). EXIT: tambien si morir() corta.
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" EXIT
  respuesta "$tmp/answer.toml"
  if [ -z "$ASISTENTE" ]; then
    command -v proxmox-auto-install-assistant >/dev/null \
      || morir "falta proxmox-auto-install-assistant: make herramientas, o define ASISTENTE=root@<nodo Proxmox>"
    proxmox-auto-install-assistant validate-answer "$tmp/answer.toml"
    proxmox-auto-install-assistant prepare-iso "$ISO" --fetch-from iso --answer-file "$tmp/answer.toml" --output "$ISO_AUTO"
  else
    # shellcheck disable=SC2029  # la ruta remota se fija en el cliente a proposito
    local r=/var/tmp/raiz-iso-$$ s=(-o BatchMode=yes)
    ssh "${s[@]}" "$ASISTENTE" "command -v proxmox-auto-install-assistant >/dev/null && umask 077 && mkdir $r" \
      || morir "sin proxmox-auto-install-assistant en $ASISTENTE"
    # shellcheck disable=SC2064  # $r y $ASISTENTE se fijan ahora
    trap "rm -rf '$tmp'; ssh ${s[*]} '$ASISTENTE' 'rm -rf $r'" EXIT
    scp -q "${s[@]}" "$ISO" "$tmp/answer.toml" "$ASISTENTE:$r/"
    ssh "${s[@]}" "$ASISTENTE" "cd $r && proxmox-auto-install-assistant validate-answer answer.toml \
      && proxmox-auto-install-assistant prepare-iso $(basename "$ISO") --fetch-from iso --answer-file answer.toml --output auto.iso" \
      || morir "el asistente fallo en $ASISTENTE"
    (umask 077; scp -q "${s[@]}" "$ASISTENTE:$r/auto.iso" "$ISO_AUTO")
  fi
  chmod 600 "$ISO_AUTO"
  echo "ISO desatendida: $ISO_AUTO"
  if VBoxManage showvminfo "$VM" --machinereadable | grep -q '^VMState="poweroff"'; then
    VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$ISO_AUTO"
    echo "montada en $VM: al arrancarla se instala sola y reinicia desde el disco (el disco va primero en el arranque)"
  fi
}

# ---------- Instalacion completa sin atencion (retoma segun el estado) ----------
# DVD con la ISO original -> prepara la desatendida; con pve-auto-* -> arranca y espera la instalacion;
# despues apaga, expulsa (si no, un disco que no arranque reinstalaria el nodo: incidente 7) y arranca.
# Vacio -> ya instalado: solo se asegura de que este encendido y responda.
ssh_ok() { ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new "root@$IP" true 2>/dev/null; }
arrancar() {
  [ "$(info VMState)" = running ] && return 0
  local m; m=$(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo)
  [ "$m" -ge "${HV_RAM_MINIMA:-2500}" ] || morir "RAM disponible $m MB: no se arranca $VM (minimo ${HV_RAM_MINIMA:-2500})"
  VBoxManage startvm "$VM" --type headless >/dev/null
  echo "$(date +%T) $VM arrancada (RAM disponible antes: $m MB)"
}
esperar() {   # $1 = minutos
  local fin=$(( SECONDS + $1 * 60 )) aviso=$(( SECONDS + 25 * 60 )) cada=0
  until ssh_ok; do
    [ $SECONDS -lt $fin ] || morir "$VM sin SSH tras $1 min; pantalla: VBoxManage controlvm $VM screenshotpng /tmp/$VM.png"
    [ "$(info VMState)" = running ] || morir "$VM se apago sola"
    if [ $SECONDS -ge $cada ]; then echo "$(date +%T) esperando a $VM ($IP)"; cada=$(( SECONDS + 120 )); fi
    if [ $aviso -gt 0 ] && [ $SECONDS -ge $aviso ]; then aviso=0
      echo "AVISO mas de 25 min; mira la pantalla: VBoxManage controlvm $VM screenshotpng /tmp/$VM.png"; fi
    sleep 15
  done
  echo "$(date +%T) $VM responde por SSH"
}
apagar() {
  ssh -o BatchMode=yes "root@$IP" poweroff 2>/dev/null || true
  local fin=$(( SECONDS + 180 ))
  until [ "$(info VMState)" = poweroff ]; do
    [ $SECONDS -lt $fin ] || { VBoxManage controlvm "$VM" poweroff; sleep 3; break; }
    sleep 3
  done
}
# NIC 1 (gestion) en allow-all: ctl01 sale a 10.10.15.0/24 por el puente de su nodo con SU MAC y VirtualBox
# descarta tramas de MAC ajena sin modo promiscuo (Gatus no llegaba a hv02 ni al NAS en la laptop). En el equipo
# original se habia puesto a mano. Se aplica en caliente si la VM esta encendida.
promiscuo() {
  VBoxManage showvminfo "$VM" | grep -E '^NIC 1:' | grep -q 'Promisc Policy: allow-all' && return 0
  if [ "$(info VMState)" = running ]; then VBoxManage controlvm "$VM" nicpromisc1 allow-all
  else VBoxManage modifyvm "$VM" --nicpromisc1 allow-all; fi
  echo "CAMBIO $VM: NIC 1 en modo promiscuo allow-all"
}
instalar() {
  promiscuo
  local medio; medio=$(info '"SATA-1-0"')
  case $medio in
    emptydrive|none|"") echo "OK    $VM ya instalado (sin ISO)"; arrancar; esperar 10; return 0 ;;
    *pve-auto-*) echo "ISO desatendida ya montada en $VM" ;;
    *) [ "$(info VMState)" = poweroff ] || morir "$VM esta encendida con la ISO original: apagala para preparar la desatendida"
       iso ;;
  esac
  arrancar; esperar 45
  echo "$(date +%T) instalado; se apaga $VM para retirar la ISO"
  apagar; expulsar; arrancar; esperar 10
  echo "LISTO $VM: Proxmox instalado sin atencion"
}

expulsar() {
  [ "$(info VMState)" = poweroff ] || morir "apaga $VM primero"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
  echo "ISO retirada de $VM"
}

case ${1:-} in
  crear|datos|iso|instalar|expulsar) "$1" ;;
  *) echo "Uso: $0 crear|datos|iso|instalar|expulsar <hq-xal-hv01|hq-xal-hv02>" >&2; exit 2 ;;
esac
