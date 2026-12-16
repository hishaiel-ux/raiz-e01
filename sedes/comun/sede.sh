#!/usr/bin/env bash
# Sede satelite (Coatepec, Huatusco) sobre VirtualBox en un anfitrion Linux, sin Proxmox ni OpenTofu.
# shellcheck disable=SC2015,SC2016  # A && B || C con echo; comillas simples que se expanden en la VM
# Uso: sedes/comun/sede.sh <sede> <accion> [vm]       (o sedes/<sede>/sede.sh <accion>)
#   requisitos   solo lectura: herramientas, red host-only permitida, RAM, disco, llaves, hub.conf
#   precarga     descarga y verifica la imagen Debian 13 y la convierte en disco base (hazlo en casa, no en el hotspot)
#   redes        crea la red host-only de la sede (anfitrion = <RED>.254, sin DHCP de VirtualBox)
#   crear [vm]   crea y enciende las VMs que falten desde la imagen base + cloud-init (minutos, no instalador)
#   configurar   router: NAT, cortafuegos, DNS y tunel al hub; guarda la llave publica en sedes/<sede>/wg.pub
#   servicios    despliega los servicios de la sede (sedes/<sede>/servicios.sh)
#   validar      pruebas de la sede (servicios.sh) y alcance a las otras sedes
#   estado       VMs, tunel y alcance (solo lectura)
#   encender | apagar    todas las VMs de la sede (el router primero al encender, al final al apagar)
#   ruta         rutas del anfitrion hacia 10.10.0.0/16 y 10.20.0.0/16 por el router (pide sudo; no en Xalapa)
#   ssh <vm> | consola <vm>     entrar a una VM | ver su consola serie (arranque y cloud-init)
#   borrar <vm>  apaga y BORRA una VM (pide escribir su nombre; sin terminal: CONFIRMO_BORRAR=<nombre>)
#   todo         requisitos precarga redes crear configurar servicios estado
set -euo pipefail
# shellcheck source=/dev/null
. "$(cd "$(dirname "$0")" && pwd)/lib.sh"

SEDE_ARG=${1:-}; ACCION=${2:-}; VM_ARG=${3:-}
[ -n "$SEDE_ARG" ] && [ -n "$ACCION" ] || { sed -n '2,17p' "$0" >&2; exit 2; }
cargar_sede "$SEDE_ARG"
BASE_VDI=$IMAGENES/$DEBIAN_IMG.vdi
SERVICIOS=$SEDES/$SEDE/servicios.sh
# shellcheck disable=SC1090
[ ! -f "$SERVICIOS" ] || . "$SERVICIOS"

vbox_info() { VBoxManage showvminfo "$1" --machinereadable 2>/dev/null | sed -n "s/^$2=\"\{0,1\}\([^\"]*\)\"\{0,1\}$/\1/p"; }
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
estado_vm() { existe "$1" && vbox_info "$1" VMState || echo "no existe"; }
mac_vbox() { vbox_info "$1" "macaddress$2" | tr 'A-F' 'a-f' | sed 's/../&:/g; s/:$//'; }
disponible() { awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo; }

# Red host-only de la sede: se busca por la IP del anfitrion, nunca por nombre (vboxnetN cambia entre equipos).
red_hostonly() {
  VBoxManage list hostonlyifs | awk -v ip="$HOST_IP" '/^Name:/{sub(/^Name: +/,""); n=$0} /^IPAddress:/{if ($2==ip) {print n; exit}}'
}

llaves_autorizadas() {   # las de sedes/llaves/*.pub y la del usuario de este anfitrion
  local f
  for f in "$SEDES"/llaves/*.pub "$HOME"/.ssh/id_ed25519.pub "$HOME"/.ssh/id_rsa.pub; do
    [ -f "$f" ] || continue
    grep -E '^(ssh-(ed25519|rsa)|ecdsa-sha2-[a-z0-9-]+) [A-Za-z0-9+/=]+' "$f" | head -n1
  done | awk '!visto[$2]++'     # la misma llave con otro comentario cuenta una vez
}

herramienta_iso() {
  local c
  for c in xorriso genisoimage mkisofs; do command -v "$c" >/dev/null && { echo "$c"; return 0; }; done
  return 1
}

# shellcheck disable=SC2015
requisitos() {
  local f=0 c
  for c in VBoxManage curl ssh sha512sum tar; do command -v "$c" >/dev/null && echo "OK    $c" || { echo "FALTA $c"; f=1; }; done
  herramienta_iso >/dev/null && echo "OK    $(herramienta_iso) (disco de cloud-init)" || { echo "FALTA xorriso o genisoimage (sudo apt install xorriso)"; f=1; }
  echo "INFO  VirtualBox $(VBoxManage --version 2>/dev/null) (probado con 7.2; se espera >= 7.0)"
  if lsmod 2>/dev/null | grep -qE '^kvm(_intel|_amd)? '; then
    echo "AVISO modulos kvm cargados: VirtualBox puede fallar (VERR_VMX_IN_VMX_ROOT_MODE). sudo modprobe -r kvm_intel kvm_amd kvm"
  fi
  if [ -f /etc/vbox/networks.conf ] && grep -qE '^\s*\*\s+10\.10\.0\.0/16' /etc/vbox/networks.conf; then echo "OK    /etc/vbox/networks.conf permite 10.10.0.0/16"
  else echo "FALTA permiso de red host-only: echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf"; f=1; fi
  local ram=0 n r _c _d _o; while read -r n r _c _d _o; do ram=$((ram + r)); done < <(vms)
  [ "$(disponible)" -ge $((ram + 1024)) ] && echo "OK    RAM: $(disponible) MB disponibles, la sede pide $ram MB" \
    || echo "AVISO RAM: $(disponible) MB disponibles y la sede pide $ram MB (+1 GB de margen)"
  local carpeta; carpeta=$(LC_ALL=C VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  echo "INFO  disco libre en $carpeta: $(df -h --output=avail "$carpeta" 2>/dev/null | tail -1 | tr -d ' ')"
  [ -n "$(llaves_autorizadas)" ] && echo "OK    $(llaves_autorizadas | wc -l) llave(s) SSH autorizadas en las VMs" || { echo "FALTA ~/.ssh/id_ed25519.pub (ssh-keygen -t ed25519)"; f=1; }
  [ -f "$BASE_VDI" ] && echo "OK    imagen base $BASE_VDI" || echo "AVISO falta la imagen base: $0 $SEDE precarga"
  [ -n "$HUB_PUBKEY" ] && echo "OK    hub: $HUB_ENDPOINT" || echo "AVISO falta sedes/nube/hub.conf (lo publica el responsable de la nube; sin el, no hay tunel)"
  [ $f -eq 0 ]
}

precarga() {
  [ -f "$BASE_VDI" ] && { echo "OK    ya existe $BASE_VDI"; return 0; }
  install -d "$IMAGENES"
  local tar=$IMAGENES/$DEBIAN_IMG.tar.xz sumas=$IMAGENES/SHA512SUMS
  paso "descargando $DEBIAN_URL/$DEBIAN_IMG.tar.xz (~310 MB; reanuda si se corta)"
  curl -fL --retry 3 -C - --progress-bar -o "$tar" "$DEBIAN_URL/$DEBIAN_IMG.tar.xz"
  curl -fsSL -o "$sumas" "$DEBIAN_URL/SHA512SUMS"
  local esperada; esperada=$(awk -v f="$DEBIAN_IMG.tar.xz" '$2==f {print $1}' "$sumas")
  [ -n "$esperada" ] || morir "SHA512SUMS no lista $DEBIAN_IMG.tar.xz"
  [ "$(sha512sum "$tar" | awk '{print $1}')" = "$esperada" ] || { rm -f "$tar"; morir "SHA512 no coincide: archivo borrado, repite precarga"; }
  echo "OK    SHA512 verificada"
  local tmp; tmp=$(mktemp -d "$IMAGENES/extraer.XXXX")
  tar -C "$tmp" -xJf "$tar"
  [ -f "$tmp/disk.raw" ] || morir "el archivo no trae disk.raw"
  VBoxManage convertfromraw "$tmp/disk.raw" "$BASE_VDI" --format VDI
  rm -rf "$tmp"
  echo "OK    disco base: $BASE_VDI (el .tar.xz se conserva para reconstruirlo)"
}

redes() {
  local n; n=$(red_hostonly)
  if [ -z "$n" ]; then
    n=$(VBoxManage hostonlyif create 2>&1 | sed -n "s/.*Interface '\([^']*\)'.*/\1/p")
    [ -n "$n" ] || morir "no pude crear la red host-only"
    VBoxManage hostonlyif ipconfig "$n" --ip "$HOST_IP" --netmask 255.255.255.0 \
      || morir "VirtualBox rechazo $HOST_IP: agrega '* 10.10.0.0/16' a /etc/vbox/networks.conf"
    echo "CAMBIO red host-only $n = $HOST_IP/24"
  else echo "OK    red host-only $n = $HOST_IP/24"; fi
  # Sin DHCP de VirtualBox: las IP son fijas (cloud-init) y el router es .1
  if VBoxManage list dhcpservers | grep -q "HostInterfaceNetworking-$n"; then
    VBoxManage dhcpserver remove --interface="$n" && echo "CAMBIO DHCP de VirtualBox quitado de $n"
  fi
  # VirtualBox la levanta al encender la primera VM; si quedo DOWN tras reiniciar el anfitrion, se intenta con sudo.
  if ip link show "$n" 2>/dev/null | grep -q 'state DOWN'; then
    if sudo ip link set "$n" up 2>/dev/null; then echo "CAMBIO $n levantada"
    else echo "INFO  $n esta DOWN: VirtualBox la levanta al encender una VM (o: sudo ip link set $n up)"; fi
  fi
}

mac_nueva() { printf '080027%06X' $(( (RANDOM << 9 ^ RANDOM) & 0xFFFFFF )); }
con_puntos() { tr 'A-F' 'a-f' <<<"$1" | sed 's/../&:/g; s/:$//'; }

semilla() {   # $1 = corto, $2 = dir, $3 = mac lan, $4 = mac nat (solo router) -> crea $2/semilla.iso
  local corto=$1 dir=$2 lan=$3 nat=${4:-} vm ip d
  vm=$(nombre_vm "$corto"); ip=$(ip_vm "$corto")
  d=$(mktemp -d)
  printf 'instance-id: %s-%s\nlocal-hostname: %s\n' "$vm" "$(date +%Y%m%d%H%M%S)" "$vm" > "$d/meta-data"
  if [ -n "$nat" ]; then
    cat > "$d/network-config" <<EOF
version: 2
ethernets:
  lan:
    match: {macaddress: "$(con_puntos "$lan")"}
    addresses: [$ip/24]
  nat:
    match: {macaddress: "$(con_puntos "$nat")"}
    dhcp4: true
EOF
  else
    cat > "$d/network-config" <<EOF
version: 2
ethernets:
  lan:
    match: {macaddress: "$(con_puntos "$lan")"}
    addresses: [$ip/24]
    routes: [{to: default, via: $RED.1}]
    nameservers: {addresses: [$RED.1], search: [int.litoralcafe.mx]}
EOF
  fi
  {
    echo '#cloud-config'
    echo "hostname: $vm"
    echo "fqdn: $vm.int.litoralcafe.mx"
    echo 'manage_etc_hosts: true'
    echo 'timezone: America/Mexico_City'
    echo 'ssh_pwauth: false'
    echo 'disable_root: true'
    echo 'package_update: false'
    echo 'users:'
    echo '  - name: raizadmin'
    echo '    groups: [sudo]'
    echo '    shell: /bin/bash'
    echo '    sudo: "ALL=(ALL) NOPASSWD:ALL"'
    echo '    lock_passwd: true'
    echo '    ssh_authorized_keys:'
    llaves_autorizadas | sed 's/.*/      - "&"/'
  } > "$d/user-data"
  case $(herramienta_iso) in
    xorriso) xorriso -as mkisofs -quiet -o "$dir/semilla.iso" -V cidata -J -r "$d" ;;
    *)       "$(herramienta_iso)" -quiet -o "$dir/semilla.iso" -V cidata -J -r "$d" ;;
  esac
  rm -rf "$d"
}

crear_una() {   # $1 = corto
  local corto=$1 vm ram cpus disco carpeta dir hostif lan nat=''
  vm=$(nombre_vm "$corto")
  existe "$vm" && { echo "OK    $vm ya existe ($(estado_vm "$vm"))"; return 0; }
  [ -f "$BASE_VDI" ] || morir "falta la imagen base: $0 $SEDE precarga"
  hostif=$(red_hostonly); [ -n "$hostif" ] || morir "falta la red: $0 $SEDE redes"
  ram=$(vm_dato "$corto" ram); cpus=$(vm_dato "$corto" cpus); disco=$(vm_dato "$corto" disco)
  [ "$(disponible)" -ge $((ram + 700)) ] || morir "solo $(disponible) MB disponibles; $vm pide $ram (+700)"
  carpeta=$(LC_ALL=C VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  dir=$carpeta/$vm
  paso "creando $vm ($ram MB, $cpus CPU, $disco GB)"
  VBoxManage createvm --name "$vm" --ostype Debian_64 --basefolder "$carpeta" --register >/dev/null
  VBoxManage clonemedium disk "$BASE_VDI" "$dir/$vm.vdi" --format VDI >/dev/null
  VBoxManage modifymedium disk "$dir/$vm.vdi" --resize $((disco * 1024)) >/dev/null
  lan=$(mac_nueva)
  VBoxManage modifyvm "$vm" --memory "$ram" --cpus "$cpus" --ioapic on --rtc-use-utc on \
    --graphicscontroller vmsvga --vram 16 --audio-enabled off \
    --boot1 disk --boot2 none --boot3 none --boot4 none \
    --uart1 0x3F8 4 --uart-mode1 file "$dir/consola.log" \
    --nic1 hostonly --hostonlyadapter1 "$hostif" --nictype1 virtio --macaddress1 "$lan"
  if [ "$corto" = gw01 ]; then
    nat=$(mac_nueva)
    VBoxManage modifyvm "$vm" --nic2 nat --nictype2 virtio --macaddress2 "$nat"
  fi
  VBoxManage storagectl "$vm" --name SATA --add sata --controller IntelAhci --portcount 2 --hostiocache on
  VBoxManage storageattach "$vm" --storagectl SATA --port 0 --device 0 --type hdd --medium "$dir/$vm.vdi" --nonrotational on --discard on
  semilla "$corto" "$dir" "$lan" "$nat"
  VBoxManage storageattach "$vm" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$dir/semilla.iso"
  ssh-keygen -R "$(ip_vm "$corto")" -f "$KH" >/dev/null 2>&1 || true
  VBoxManage startvm "$vm" --type headless >/dev/null
  echo "CAMBIO $vm creada y encendida"
}

quitar_semilla() {   # despues del primer arranque la semilla sobra (cloud-init no la vuelve a leer)
  local vm dir; vm=$(nombre_vm "$1"); dir=$(dirname "$(vbox_info "$vm" CfgFile)")
  [ "$(vbox_info "$vm" '"SATA-1-0"')" = "$dir/semilla.iso" ] || return 0
  # El invitado bloquea la bandeja: sin --forceunmount la expulsion falla. Solo se borra el ISO si ya no esta
  # puesto; borrarlo puesto impediria arrancar la VM la proxima vez (medio inaccesible).
  if VBoxManage storageattach "$vm" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive --forceunmount >/dev/null 2>&1; then
    VBoxManage closemedium dvd "$dir/semilla.iso" >/dev/null 2>&1 || true
    rm -f "$dir/semilla.iso"
  else
    echo "AVISO no pude expulsar la semilla de $vm (queda puesta; no estorba)"
  fi
}

listo() {   # espera SSH y cloud-init de una VM
  local corto=$1 ip; ip=$(ip_vm "$corto")
  esperar_ssh "$ip" 10 "$(nombre_vm "$corto")"
  en_ip "$ip" 'cloud-init status --wait >/dev/null 2>&1; s=$?; [ $s -eq 0 ] || [ $s -eq 2 ]' || morir "cloud-init fallo en $(nombre_vm "$corto") (consola)"
  quitar_semilla "$corto"
  echo "OK    $(nombre_vm "$corto") lista en $ip"
}

crear() {
  local t0=$SECONDS n
  if [ -n "$VM_ARG" ]; then crear_una "$VM_ARG"; listo "$VM_ARG"; return; fi
  # El router primero: los demas salen a Internet y resuelven DNS por el.
  crear_una gw01
  for n in $(nombres); do [ "$n" = gw01 ] || crear_una "$n"; done
  for n in $(nombres); do listo "$n"; done
  echo "VMs de $NOMBRE listas en $(( SECONDS - t0 )) s"
}

configurar() {
  local gw=gw01 ip pub respaldo=$CFG/$SEDE-gw01-wg.key
  ip=$(ip_vm $gw)
  paso "router $(nombre_vm $gw)"
  if [ -s "$respaldo" ]; then en_ip "$ip" 'umask 077; cat > /tmp/raiz-wg.key' < "$respaldo"; fi
  script_en "$ip" "$SEDES/comun/configurar-gw.sh" RED="$RED" SITIO="$SITIO" WG_IP="$WG_IP" \
    LAN_MAC="$(mac_vbox "$(nombre_vm $gw)" 1)" NAT_MAC="$(mac_vbox "$(nombre_vm $gw)" 2)" \
    DNS_INTERNOS="$DNS_INTERNOS" DNS_AD="$DNS_AD" DNS_EXTERNOS="$DNS_EXTERNOS" WG_MTU="$WG_MTU" \
    HUB_ENDPOINT="$HUB_ENDPOINT" HUB_PUBKEY="$HUB_PUBKEY"
  # Respaldo de la llave privada en el anfitrion (600, fuera de Git): si la VM se recrea, el hub la sigue reconociendo.
  if [ ! -s "$respaldo" ]; then
    install -d -m 700 "$CFG"
    (umask 077; en_ip "$ip" 'sudo -n cat /etc/wireguard/raiz.key' > "$respaldo")
    echo "CAMBIO respaldo de la llave WireGuard en $respaldo (600; no va a Git)"
  fi
  pub=$(en_ip "$ip" "sudo -n sh -c 'wg pubkey < /etc/wireguard/raiz.key'")
  if [ "$(cat "$SEDES/$SEDE/wg.pub" 2>/dev/null)" != "$pub" ]; then
    echo "$pub" > "$SEDES/$SEDE/wg.pub"
    echo "CAMBIO sedes/$SEDE/wg.pub: haz commit y push para que el hub te agregue (git add sedes/$SEDE/wg.pub)"
  else echo "OK    sedes/$SEDE/wg.pub al dia"; fi
}

servicios() {
  declare -F servicios_desplegar >/dev/null || { echo "INFO  $NOMBRE no tiene servicios propios"; return 0; }
  servicios_desplegar
}

alcance() {   # desde el router: hub, routers de las otras sedes y DNS interno
  local ip; ip=$(ip_vm gw01)
  # shellcheck disable=SC2016
  en_ip "$ip" "hs=\$(sudo -n wg show wg0 latest-handshakes 2>/dev/null | awk '{print \$2}')
    if [ \"\${hs:-0}\" -gt 0 ]; then echo \"OK    tunel: handshake hace \$(( \$(date +%s) - hs )) s\"; else echo 'FALLA tunel sin handshake'; fi
    for d in $HUB_IP:hub 10.10.1.1:xalapa 10.10.17.1:coatepec 10.10.33.1:huatusco 10.10.49.1:cordoba; do
      if ping -c1 -W3 \${d%%:*} >/dev/null 2>&1; then echo \"OK    alcanza \${d#*:} (\${d%%:*})\"; else echo \"--    no alcanza \${d#*:} (\${d%%:*})\"; fi
    done"
  # El DNS de la sede (dnsmasq en el router) se prueba desde un servidor, que lo usa como resolvedor.
  local srv; srv=$(vms | awk '$1 != "gw01" {print $1; exit}')
  [ -n "$srv" ] && [ "$(estado_vm "$(nombre_vm "$srv")")" = running ] || return 0
  if en_vm "$srv" 'timeout 8 getent hosts mail.lab.litoralcafe.mx' >/dev/null 2>&1; then echo "OK    DNS de la sede resuelve mail.lab.litoralcafe.mx (desde $srv)"
  else echo "--    DNS de la sede no resuelve mail.lab.litoralcafe.mx (desde $srv)"; fi
}

estado() {
  local n vm
  paso "VMs de $NOMBRE"
  for n in $(nombres); do vm=$(nombre_vm "$n"); printf '  %-16s %-10s %s\n' "$vm" "$(estado_vm "$vm")" "$(ip_vm "$n")"; done
  [ "$(estado_vm "$(nombre_vm gw01)")" = running ] || return 0
  paso "alcance desde el router"
  alcance || true
}

validar() {
  alcance
  declare -F servicios_validar >/dev/null && servicios_validar
}

encender() {
  local n vm
  redes
  # El router primero: los servidores salen y resuelven por el.
  for n in gw01 $(nombres | grep -vx gw01); do
    vm=$(nombre_vm "$n")
    [ "$(estado_vm "$vm")" = running ] || { VBoxManage startvm "$vm" --type headless >/dev/null; echo "encendida $vm"; }
  done
  for n in $(nombres); do esperar_ssh "$(ip_vm "$n")" 5 "$(nombre_vm "$n")"; done
  estado
}

apagar() {
  local n vm
  for n in $(nombres); do
    vm=$(nombre_vm "$n"); [ "$n" != gw01 ] || continue
    [ "$(estado_vm "$vm")" != running ] || { VBoxManage controlvm "$vm" acpipowerbutton; echo "apagando $vm"; }
  done
  sleep 20
  vm=$(nombre_vm gw01); [ "$(estado_vm "$vm")" != running ] || { VBoxManage controlvm "$vm" acpipowerbutton; echo "apagando $vm"; }
  local fin=$((SECONDS + 120)) quedan
  while :; do
    quedan=$(for n in $(nombres); do [ "$(estado_vm "$(nombre_vm "$n")")" != running ] || echo "$n"; done)
    [ -n "$quedan" ] || { echo "OK    sede apagada"; return 0; }
    [ $SECONDS -lt $fin ] || { echo "AVISO siguen encendidas: $quedan (VBoxManage controlvm <vm> poweroff)"; return 1; }
    sleep 3
  done
}

ruta() {
  local r
  for r in 10.10.0.0/16 10.20.0.0/16; do
    if ip route show "$r" | grep -q "via $RED.1"; then echo "OK    ruta $r via $RED.1"
    else sudo ip route replace "$r" via "$RED.1" && echo "CAMBIO ruta $r via $RED.1 (se pierde al reiniciar el anfitrion)"; fi
  done
}

borrar() {
  [ -n "$VM_ARG" ] || morir "uso: $0 $SEDE borrar <vm>"
  local vm r; vm=$(nombre_vm "$VM_ARG")
  existe "$vm" || morir "no existe $vm"
  # Sin terminal (sesion automatizada) 'read' se queda colgado: ahi se confirma con CONFIRMO_BORRAR=<nombre>.
  if [ -n "${CONFIRMO_BORRAR:-}" ]; then r=$CONFIRMO_BORRAR
  elif [ -t 0 ]; then read -rp "Se BORRA $vm con su disco. Escribe su nombre para confirmar: " r
  else morir "sin terminal: confirma con CONFIRMO_BORRAR=$vm $0 $SEDE borrar $VM_ARG"; fi
  [ "$r" = "$vm" ] || morir "cancelado"
  [ "$(estado_vm "$vm")" = poweroff ] || { VBoxManage controlvm "$vm" poweroff; sleep 3; }
  VBoxManage unregistervm "$vm" --delete
  ssh-keygen -R "$(ip_vm "$VM_ARG")" -f "$KH" >/dev/null 2>&1 || true
  echo "BORRADA $vm"
}

case $ACCION in
  requisitos|precarga|redes|crear|configurar|servicios|validar|estado|encender|apagar|ruta|borrar) "$ACCION" ;;
  ssh)     [ -n "$VM_ARG" ] || morir "uso: ssh <vm>"; exec ssh "${SSHO[@]/BatchMode=yes/BatchMode=no}" "raizadmin@$(ip_vm "$VM_ARG")" ;;
  consola) [ -n "$VM_ARG" ] || morir "uso: consola <vm>"; tail -n 60 -f "$(dirname "$(vbox_info "$(nombre_vm "$VM_ARG")" CfgFile)")/consola.log" ;;
  todo)    t0=$SECONDS; requisitos || morir "faltan requisitos"; precarga; redes; crear; configurar; servicios; estado
           echo "sede $NOMBRE completa en $(( (SECONDS - t0) / 60 )) min $(( (SECONDS - t0) % 60 )) s" ;;
  *) sed -n '2,17p' "$0" >&2; exit 2 ;;
esac
