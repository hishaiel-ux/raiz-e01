#!/usr/bin/env bash
# Configuracion de Proxmox despues de instalarlo a mano (hv.sh): red, cluster, QDevice,
# NFS compartido, snippet de cloud-init, plantilla 9000 y usuario de la API.
# Uso: pve.sh comprobar                         (solo lectura, todo el estado)
#      pve.sh nodo <hq-xal-hv01|hq-xal-hv02>     red, hosts, repos, paquetes
#      pve.sh cluster | qdevice | almacenamiento | plantilla
#      pve.sh corosync                           token de 10 s contra congelamientos (incidente 29)
#      pve.sh api                                (lo ejecuta la persona: muestra el token una vez)
# Cada paso que cambia algo acepta --simular y, sin el, exige CONFIRMO=1.
# Requisito: llave SSH del anfitrion en root de cada nodo (ssh-copy-id root@<ip>).
set -euo pipefail

AQUI=$(cd "$(dirname "$0")" && pwd)
HV1=10.10.15.10 HV2=10.10.15.11 NAS=10.10.15.12
CLUSTER=raiz-cluster
ALMACEN=nfs-proxmox-shared
EXPORT=/srv/storage/proxmox
SNIPPET=vendor-qga.yaml
TPL_ID=9000 TPL_NOMBRE=tpl-debian13-cloud
# Perfil del equipo (bootstrap.sh perfil): SIN_KVM=1 en Intel. La plantilla lleva 'kvm: 0' y los clones lo heredan.
# shellcheck disable=SC1090
[ -f "${RAIZ_EQUIPO:-$HOME/.config/raiz/equipo.env}" ] && . "${RAIZ_EQUIPO:-$HOME/.config/raiz/equipo.env}"
SIN_KVM=${SIN_KVM:-0}
IMG_DIR=${IMG_DIR:-20261123-2671}
IMG=debian-13-genericcloud-amd64-$IMG_DIR.qcow2
IMG_URL=https://cloud.debian.org/images/cloud/trixie/$IMG_DIR
VECINOS="$HV1 hq-xal-hv01.int.litoralcafe.mx hq-xal-hv01;$HV2 hq-xal-hv02.int.litoralcafe.mx hq-xal-hv02;$NAS ben-coa-nas01.int.litoralcafe.mx ben-coa-nas01"

morir() { echo "ERROR: $*" >&2; exit 1; }
# accept-new: en un equipo nuevo la primera conexion a un nodo o al NAS no tiene su llave de host y BatchMode
# la rechazaba en silencio (QDevice en la laptop, 10-12); una llave CAMBIADA se sigue rechazando.
SSH_OPC=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)
en() { local h=$1; shift; ssh "${SSH_OPC[@]}" "root@$h" "$@"; }
simular() { [ "${OPCION:-}" = --simular ]; }
permiso() { simular || [ "${CONFIRMO:-}" = 1 ] || morir "usa --simular o define CONFIRMO=1"; }
hacer() {   # muestra o ejecuta un comando en un nodo
  local h=$1; shift
  if simular; then echo "SIMULA [$h] $*"; else echo "EJECUTA [$h] $*"; en "$h" "$@"; fi
}
mac_vbox() { VBoxManage showvminfo "$1" --machinereadable | sed -n "s/^macaddress$2=\"\(.*\)\"$/\1/p" | tr 'A-F' 'a-f' | sed 's/../&:/g; s/:$//'; }

contenido_snippet() {
  cat <<'EOF'
#cloud-config
packages:
  - qemu-guest-agent
runcmd:
  - systemctl enable --now qemu-guest-agent
EOF
}

# ---------------------------------------------------------------- nodo
nodo() {
  local vm=$1 ip
  case $vm in hq-xal-hv01) ip=$HV1 ;; hq-xal-hv02) ip=$HV2 ;; *) morir "nodo desconocido: $vm" ;; esac
  permiso
  local mnat; mnat=$(mac_vbox "$vm" 3)
  en "$ip" "env IP=$ip/24 MAC_MGMT=$(mac_vbox "$vm" 1) MAC_TRUNK=$(mac_vbox "$vm" 2) MAC_NAT=$mnat \
      RETIRAR_NAT=${RETIRAR_NAT:-0} SIMULAR=$(simular && echo 1 || echo 0) VECINOS='$VECINOS' bash -s" \
      < "$AQUI/nodo-remoto.sh"
}

# ---------------------------------------------------------------- cluster
cluster() {
  permiso
  if en $HV1 'test -f /etc/pve/corosync.conf'; then
    echo "OK     cluster en hv01: $(en $HV1 "pvecm status | awk -F': *' '/^Name:/{print \$2}'")"
  else
    hacer $HV1 pvecm create "$CLUSTER" --link0 "$HV1"
  fi
  # Tras 'pvecm create', pmxcfs se reinicia y /etc/pve (donde apunta /root/.ssh/authorized_keys) queda unos
  # segundos en solo lectura: escribir la llave de hv02 en ese momento daba 'Permission denied' (laptop, 10-12).
  if ! simular; then
    local fin=$(( SECONDS + 120 ))
    until en $HV1 'pvecm status 2>/dev/null | grep -q "Quorate: *Yes" && touch /etc/pve/priv/.raiz-escritura && rm -f /etc/pve/priv/.raiz-escritura'; do
      [ $SECONDS -lt $fin ] || morir "/etc/pve de hv01 sigue sin quorum o en solo lectura tras 2 min"
      sleep 5
    done
  fi
  if en $HV2 'test -f /etc/pve/corosync.conf'; then
    echo "OK     hv02 ya pertenece al cluster"
    return 0
  fi
  # hv02 se une por SSH (--use_ssh): necesita confiar en hv01 y que hv01 acepte su llave.
  local llave; llave=$(en $HV2 'cat /root/.ssh/id_rsa.pub')
  if ! en $HV1 "grep -qF '${llave##* }' /root/.ssh/authorized_keys"; then
    hacer $HV1 "echo '$llave' >> /root/.ssh/authorized_keys"
  fi
  hacer $HV2 "ssh-keyscan -H $HV1 >> /root/.ssh/known_hosts 2>/dev/null"
  hacer $HV2 pvecm add "$HV1" --use_ssh 1 --link0 "$HV2"
}

# ---------------------------------------------------------------- qdevice
qdevice() {
  permiso
  if en $HV1 'pvecm status | grep -q "Flags:.*Qdevice"'; then echo "OK     QDevice activo"; return 0; fi
  local llave; llave=$(en $HV1 'cat /root/.ssh/id_rsa.pub')
  # El NAS bootstrapeado (nas01.sh) acepta la llave del anfitrion con sudo sin contrasena.
  if ssh "${SSH_OPC[@]}" "usuario1@$NAS" true 2>/dev/null; then
    if simular; then echo "SIMULA [NAS] anadir la llave de root de hv01 a /root/.ssh/authorized_keys"
    else
      echo "$llave" | ssh "${SSH_OPC[@]}" "usuario1@$NAS" \
        'sudo -n install -d -m 700 /root/.ssh && sudo -n touch /root/.ssh/authorized_keys && \
         l=$(cat); sudo -n grep -qF "$l" /root/.ssh/authorized_keys || echo "$l" | sudo -n tee -a /root/.ssh/authorized_keys >/dev/null'
      echo "EJECUTA [NAS] llave de root de hv01 en authorized_keys"
    fi
  else
    echo "AVISO  sin acceso por llave a usuario1@$NAS: la llave de root de hv01 debe estar ya en root del NAS"
    echo "       (prueba: ssh usuario1@$NAS true; el NAS de nas01.sh acepta la llave del anfitrion)"
  fi
  hacer $HV1 "ssh-keyscan -H $NAS >> /root/.ssh/known_hosts 2>/dev/null"
  hacer $HV1 pvecm qdevice setup "$NAS"
}

# ---------------------------------------------------------------- almacenamiento
almacenamiento() {
  permiso
  if en $HV1 "pvesm status --storage $ALMACEN >/dev/null 2>&1"; then
    echo "OK     almacenamiento $ALMACEN"
  else
    hacer $HV1 pvesm add nfs "$ALMACEN" --server "$NAS" --export "$EXPORT" \
      --content snippets,backup,iso,vztmpl,images --options vers=4.2
  fi
  local ruta=/mnt/pve/$ALMACEN/snippets/$SNIPPET
  if [ "$(en $HV1 "cat $ruta 2>/dev/null" || true)" = "$(contenido_snippet)" ]; then
    echo "OK     snippet $SNIPPET"
  elif simular; then
    echo "SIMULA [$HV1] escribir $ruta"
  else
    contenido_snippet | en $HV1 "install -d /mnt/pve/$ALMACEN/snippets && cat > $ruta"
    echo "EJECUTA [$HV1] escrito $ruta"
  fi
}

# ---------------------------------------------------------------- plantilla
plantilla() {
  permiso
  if en $HV1 "qm config $TPL_ID >/dev/null 2>&1"; then
    echo "OK     VM $TPL_ID existe (no se recrea)"
    local sin=0; en $HV1 "qm config $TPL_ID | grep -q '^kvm: 0'" && sin=1
    if [ "$sin" = "$SIN_KVM" ]; then echo "OK     $TPL_ID con SIN_KVM=$SIN_KVM"
    elif [ "$SIN_KVM" = 1 ]; then hacer $HV1 qm set $TPL_ID --kvm 0
    else hacer $HV1 qm set $TPL_ID --delete kvm; fi
    return 0
  fi
  # Sin virt-customize (causo Guru Meditation): el agente se instala con el snippet de cloud-init.
  hacer $HV1 "install -d /root/raiz-img && cd /root/raiz-img && \
    wget -q -c $IMG_URL/$IMG && wget -q -O SHA512SUMS $IMG_URL/SHA512SUMS && \
    grep ' $IMG\$' SHA512SUMS | sha512sum -c -"
  hacer $HV1 qm create $TPL_ID --name $TPL_NOMBRE --memory 2048 --cores 2 \
    --scsihw virtio-scsi-single --net0 virtio,bridge=vmbr1 --serial0 socket --vga serial0 --agent enabled=1
  hacer $HV1 qm set $TPL_ID --scsi0 "$ALMACEN:0,import-from=/root/raiz-img/$IMG,discard=on,iothread=1"
  hacer $HV1 qm set $TPL_ID --ide2 "$ALMACEN:cloudinit" --boot order=scsi0 \
    --cicustom "vendor=$ALMACEN:snippets/$SNIPPET"
  [ "$SIN_KVM" = 1 ] && hacer $HV1 qm set $TPL_ID --kvm 0
  hacer $HV1 qm template $TPL_ID
}

# ---------------------------------------------------------------- corosync
# Incidente 29: con E/S saturada en el anfitrion los nodos se congelan 20-40 s, corosync (token 3 s) pierde el
# quorum y el watchdog de HA los reinicia. Un token de 10 s tolera esas pausas; a cambio, HA tarda unos 7 s mas
# en detectar una caida real. Procedimiento de Proxmox: copia, editar, subir config_version, mover a su sitio.
TOKEN=${TOKEN:-10000}
corosync() {
  permiso
  local actual nuevo
  actual=$(en $HV1 cat /etc/pve/corosync.conf)
  if grep -qE "^ *token: $TOKEN$" <<<"$actual"; then echo "OK     token de corosync = $TOKEN ms"; return 0; fi
  nuevo=$(awk -v t="$TOKEN" '
    /^totem \{/ {dentro=1}
    dentro && /^ *token:/ {next}
    dentro && /^ *config_version:/ {sub(/[0-9]+/, $2+1)}
    {print}
    dentro && /^ *cluster_name:/ {print "  token: " t}
    dentro && /^\}/ {dentro=0}' <<<"$actual")
  diff -u <(echo "$actual") <(echo "$nuevo") | sed -n '3,$p' | sed 's/^/       /' || true
  if simular; then echo "SIMULA [$HV1] escribir /etc/pve/corosync.conf (token $TOKEN ms)"; return 0; fi
  en $HV1 "pvecm status | grep -q 'Flags:.*Quorate'" || morir "sin quorum: no se toca corosync"
  en $HV1 "cp /etc/pve/corosync.conf /root/corosync.conf.raiz-\$(date +%Y%m%d%H%M%S) && cat > /etc/pve/corosync.conf.new && mv /etc/pve/corosync.conf.new /etc/pve/corosync.conf" <<<"$nuevo"
  sleep 5
  en $HV1 "corosync-cmapctl | grep -E 'runtime.config.totem.token '"
}

# ---------------------------------------------------------------- api
# GUARDAR=<archivo de secretos>: el token va directo a ese archivo (600) y no se muestra; sin GUARDAR se
# muestra una vez y solo en una terminal. Con GUARDAR, si el token ya existe pero el del archivo no funciona
# contra la API (archivo nuevo, otro equipo), se borra y se crea otro.
token_sirve() {   # el archivo se carga en un subshell; el valor no sale de el
  ( set +u; # shellcheck disable=SC1090
    . "$1"; [ -n "${PROXMOX_VE_API_TOKEN:-}" ] || exit 1
    curl -fsk --max-time 10 -o /dev/null -H "Authorization: PVEAPIToken=$PROXMOX_VE_API_TOKEN" \
      "https://$HV1:8006/api2/json/version" )
}
api() {
  local g=${GUARDAR:-} valor t
  [ -n "$g" ] || [ -t 1 ] || morir "este paso muestra un token: ejecutalo tu en tu terminal o usa GUARDAR=<archivo de secretos>"
  if en $HV1 'pveum user token list opentofu@pve 2>/dev/null | grep -q raiz-iac'; then
    if [ -z "$g" ]; then echo "OK     token opentofu@pve!raiz-iac ya existe (no se puede volver a mostrar)"; return 0; fi
    if token_sirve "$g"; then echo "OK     token opentofu@pve!raiz-iac en $g y aceptado por la API"; return 0; fi
    [ "${CONFIRMO:-}" = 1 ] || morir "el token de $g no sirve; define CONFIRMO=1 para crear otro"
    en $HV1 'pveum user token remove opentofu@pve raiz-iac'
    echo "CAMBIO token anterior borrado (el de $g no servia)"
  fi
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  en $HV1 'pveum user list | grep -q opentofu@pve || pveum user add opentofu@pve; pveum acl modify / --users opentofu@pve --roles Administrator'
  if [ -z "$g" ]; then
    echo "Copia el valor de 'value' a PROXMOX_VE_API_TOKEN en ~/.raiz_secrets.env (opentofu@pve!raiz-iac=<valor>):"
    en $HV1 'pveum user token add opentofu@pve raiz-iac --privsep 0'; return 0
  fi
  valor=$(en $HV1 'pveum user token add opentofu@pve raiz-iac --privsep 0 --output-format json' \
    | sed -n 's/.*"value" *: *"\([^"]*\)".*/\1/p')
  [ -n "$valor" ] || morir "no se obtuvo el valor del token"
  t=$(mktemp "$g.XXXX")
  { grep -v '^export PROXMOX_VE_API_TOKEN=' "$g" || true
    printf 'export PROXMOX_VE_API_TOKEN="opentofu@pve!raiz-iac=%s"\n' "$valor"; } > "$t"
  chmod 600 "$t"; mv "$t" "$g"; unset valor
  token_sirve "$g" || morir "el token nuevo no lo acepta la API"
  echo "CAMBIO token opentofu@pve!raiz-iac creado y guardado en $g (no se muestra); la API lo acepta"
}

# ---------------------------------------------------------------- comprobar
# shellcheck disable=SC2015  # ok() siempre devuelve 0
comprobar() {
  local f=0 vm ip
  ok()  { echo "OK     $*"; }
  mal() { echo "FALTA  $*"; f=$((f+1)); }
  for vm in hq-xal-hv01 hq-xal-hv02; do
    ip=$HV1; [ $vm = hq-xal-hv02 ] && ip=$HV2
    echo "== $vm ($ip): red, hosts, repos y paquetes (simulado)"
    local salida; salida=$(OPCION=--simular nodo "$vm" 2>&1 || true)
    while IFS= read -r l; do echo "  $l"; done <<<"$salida"
    if grep -q 'cambios=0 ' <<<"$salida"; then ok "$vm sin diferencias"
    else mal "$vm tiene diferencias (ver arriba)"; fi
  done
  echo "== cluster"
  en $HV1 "pvecm status | grep -q '^Name: *$CLUSTER\$'" && ok "cluster $CLUSTER" || mal "cluster $CLUSTER"
  [ "$(en $HV1 "pvecm status | awk '/^Nodes:/{print \$2}'")" = 2 ] && ok "2 nodos" || mal "2 nodos"
  en $HV1 'pvecm status | grep -q "Flags:.*Quorate"' && ok "quorum" || mal "quorum"
  en $HV1 'pvecm status | grep -q "Flags:.*Qdevice"' && ok "QDevice ($NAS)" || mal "QDevice"
  echo "== almacenamiento"
  for ip in $HV1 $HV2; do
    en "$ip" "pvesm status --storage $ALMACEN 2>/dev/null | grep -q ' active '" && ok "$ALMACEN activo en $ip" || mal "$ALMACEN en $ip"
  done
  [ "$(en $HV1 "cat /mnt/pve/$ALMACEN/snippets/$SNIPPET 2>/dev/null" || true)" = "$(contenido_snippet)" ] \
    && ok "snippet $SNIPPET" || mal "snippet $SNIPPET"
  echo "== plantilla $TPL_ID"
  local c; c=$(en $HV1 "qm config $TPL_ID 2>/dev/null | grep -vE '^(cipassword|sshkeys):'" || true)
  for e in "^template: 1" "^name: $TPL_NOMBRE" "^cores: 2" "^memory: 2048" "^agent: enabled=1" \
           "^scsihw: virtio-scsi-single" "^net0: virtio=.*bridge=vmbr1" "^scsi0: $ALMACEN:" \
           "^ide2: $ALMACEN:.*cloudinit" "^cicustom: vendor=$ALMACEN:snippets/$SNIPPET"; do
    grep -qE "$e" <<<"$c" && ok "${e#^}" || mal "${e#^}"
  done
  if [ "$SIN_KVM" = 1 ]; then grep -q '^kvm: 0' <<<"$c" && ok "kvm: 0 (SIN_KVM=1)" || mal "kvm: 0 (SIN_KVM=1)"
  else grep -q '^kvm: 0' <<<"$c" && mal "kvm: 0 con SIN_KVM=0" || ok "con KVM"; fi
  echo "== API"
  en $HV1 'pveum user token list opentofu@pve 2>/dev/null | grep -q raiz-iac' && ok "token opentofu@pve!raiz-iac" || mal "token de la API"
  en $HV1 'pveum acl list --output-format json | grep -q "\"path\":\"/\",\"propagate\":1,\"roleid\":\"Administrator\",\"type\":\"user\",\"ugid\":\"opentofu@pve\""' \
    && ok "permiso Administrator en /" || mal "permiso de la API"
  echo "faltan=$f"
  [ $f -eq 0 ]
}

OPCION=${3:-${2:-}}
case ${1:-} in
  comprobar) comprobar ;;
  nodo) OPCION=${3:-}; nodo "${2:-}" ;;
  cluster|qdevice|almacenamiento|plantilla|corosync) "$1" ;;
  api) api ;;
  *) sed -n '4,10p' "$0" >&2; exit 2 ;;
esac
