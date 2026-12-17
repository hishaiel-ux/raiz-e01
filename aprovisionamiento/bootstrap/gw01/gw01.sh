#!/usr/bin/env bash
# Router Debian (gw01) sobre VirtualBox: crear, instalar, configurar, validar y borrar.
# Uso: gw01.sh crear|instalar|configurar|validar|vpn|borrar
#   vpn: lado del laboratorio de la VPN (NUBE_ENDPOINT=ip:puerto NUBE_PUBKEY=... opcionales)
# Por defecto trabaja sobre la VM de prueba "gw01-test" en una red interna aislada.
set -euo pipefail
set +x

AQUI=$(cd "$(dirname "$0")" && pwd)
VM=${VM:-gw01-test}
FQDN=${FQDN:-hq-xal-gw01.int.litoralcafe.mx}
ISO=${ISO:-$HOME/isos/debian-13.8.0-amd64-netinst.iso}
PUBKEY=${PUBKEY:-$HOME/.ssh/id_ed25519.pub}
SSH_PORT=${SSH_PORT:-2299}
TRUNK=${TRUNK:-intnet:raiz-test-trunk}   # o hostonly:<interfaz> para el router real
RAM_INSTALL=1024                          # con 768 MB el instalador pide interaccion
RAM_FINAL=512
RAM_MINIMA=800                            # MB disponibles en el anfitrion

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

esperar_ssh() {   # $1 = minutos
  local fin=$(( SECONDS + $1 * 60 )) m aviso=0 lento=$(( SECONDS + 25 * 60 ))
  while [ $SECONDS -lt $fin ]; do
    m=$(disponible)
    if [ "$m" -lt "$RAM_MINIMA" ]; then
      VBoxManage controlvm "$VM" poweroff
      morir "RAM disponible $m MB (< $RAM_MINIMA): VM apagada"
    fi
    [ "$(info VMState)" = running ] || morir "la VM se apago sola"
    if timeout 3 bash -c "exec 3<>/dev/tcp/127.0.0.1/$SSH_PORT; head -c4 <&3" 2>/dev/null | grep -q SSH-; then
      echo "$(date +%T) SSH responde"; return 0
    fi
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

crear() {
  existe && morir "ya existe la VM $VM"
  rm -f -- "$(kh)"   # VM nueva: la llave de host de una anterior invalidaria accept-new
  [ -f "$ISO" ] || morir "no esta la ISO: $ISO"
  [ -f "$PUBKEY" ] || morir "no esta la llave publica: $PUBKEY"
  ssh-keygen -lf "$PUBKEY" >/dev/null || morir "llave publica invalida"
  ss -ltn | grep -qw ":$SSH_PORT" && morir "el puerto $SSH_PORT esta ocupado"
  if [ -z "${RAIZ_GW_PASS:-}" ]; then
    [ -t 0 ] || morir "define RAIZ_GW_PASS o ejecuta en una terminal"
    read -rsp "Contrasena para usuario1 y root (no se muestra): " RAIZ_GW_PASS; echo
    [ -n "$RAIZ_GW_PASS" ] || morir "contrasena vacia"
  fi

  local base disco clave carga
  base=$(LC_ALL=C VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  disco="$base/$VM/$VM.vdi"
  VBoxManage createvm --name "$VM" --ostype Debian13_64 --basefolder "$base" --register
  # NIC1 (trunk) queda apagada hasta despues de instalar: el instalador solo ve la NAT.
  VBoxManage modifyvm "$VM" --memory $RAM_INSTALL --cpus 1 --vram 16 --graphicscontroller vmsvga \
    --boot1 disk --boot2 dvd --boot3 none --boot4 none \
    --nic1 none --nic2 nat --nictype2 82540EM --natpf2 "ssh,tcp,127.0.0.1,$SSH_PORT,,22"
  VBoxManage createmedium disk --filename "$disco" --size 10240
  VBoxManage storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2
  VBoxManage storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$disco"
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive

  # Post-instalacion: llave SSH y sudo sin contrasena. Va en base64 para evitar problemas de comillas.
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
  # La contrasena entra por stdin y VBoxManage la imprime: se oculta con sed.
  printf '%s' "$RAIZ_GW_PASS" | VBoxManage unattended install "$VM" \
    --iso="$ISO" --user=usuario1 --user-password-file=stdin --hostname="$FQDN" \
    --locale=en_US --country=MX --time-zone=America/Mexico_City \
    --no-install-additions --package-selection-adjustment=minimal \
    --post-install-command="chroot /target /bin/sh -c \"echo $carga | base64 -d | sh\"" \
    --start-vm=none 2>&1 | sed -E 's/(password[[:space:]]*=).*/\1 [oculta]/'
  unset RAIZ_GW_PASS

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

  local dir; dir=$(carpeta)
  VBoxManage storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
  rm -f -- "$dir"/Unattended-*            # contienen el hash de la contrasena
  local tipo=${TRUNK%%:*} red=${TRUNK#*:}
  case $tipo in
    intnet)   VBoxManage modifyvm "$VM" --nic1 intnet --intnet1 "$red" ;;
    hostonly) VBoxManage modifyvm "$VM" --nic1 hostonly --hostonlyadapter1 "$red" ;;
    *) morir "TRUNK debe ser intnet:<nombre> u hostonly:<interfaz>" ;;
  esac
  VBoxManage modifyvm "$VM" --nictype1 82540EM --nicpromisc1 allow-all --memory $RAM_FINAL
  encender $RAM_FINAL
  esperar_ssh 5
  echo "INSTALADA: $VM. Siguiente: $0 configurar"
}

configurar() {
  [ "$(info VMState)" = running ] || morir "la VM debe estar encendida"
  en_vm "sudo -n env RAIZ_MODO=${RAIZ_MODO:-} bash -s -- $(mac 1) $(mac 2)" < "$AQUI/configurar-router.sh"
}

validar() {
  [ "$(info VMState)" = running ] || morir "la VM debe estar encendida"
  en_vm "env RAIZ_MODO=${RAIZ_MODO:-} bash -s -- $(mac 1) $(mac 2)" < "$AQUI/validar-router.sh"
}

vpn() {
  [ "$(info VMState)" = running ] || morir "la VM debe estar encendida"
  en_vm "sudo -n env NUBE_ENDPOINT=${NUBE_ENDPOINT:-} NUBE_PUBKEY=${NUBE_PUBKEY:-} RAIZ_MODO=${RAIZ_MODO:-} bash -s" < "$AQUI/configurar-vpn.sh"
}

# Solo lectura: llave publica WireGuard de gw01 (vacia si 'vpn' aun no la genero). La usa nube.sh.
llave_vpn() { en_vm "sudo -n sh -c 'wg pubkey < /etc/wireguard/raiz.key' 2>/dev/null" || true; }

borrar() {
  case $VM in *-test) ;; *) morir "borrar solo admite VMs terminadas en -test" ;; esac
  existe || morir "no existe $VM"
  local dir r; dir=$(carpeta)
  read -rp "Escribe el nombre de la VM para borrarla ($VM): " r
  [ "$r" = "$VM" ] || morir "cancelado"
  if [ "$(info VMState)" != poweroff ]; then VBoxManage controlvm "$VM" poweroff; apagada; fi
  VBoxManage unregistervm "$VM" --delete
  rm -f -- "$dir"/Unattended-* "$dir/known_hosts" "$(kh)"
  [ ! -d "$dir" ] || rmdir -- "$dir"
  echo "BORRADA: $VM"
}

case ${1:-} in
  crear|instalar|configurar|validar|vpn|borrar) "$1" ;;
  llave-vpn) llave_vpn ;;
  *) echo "Uso: $0 crear|instalar|configurar|validar|vpn|llave-vpn|borrar" >&2; exit 2 ;;
esac
