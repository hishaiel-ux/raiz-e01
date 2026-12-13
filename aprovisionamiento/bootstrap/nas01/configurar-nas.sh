#!/usr/bin/env bash
# Se ejecuta DENTRO del NAS como root. Idempotente: al repetirlo informa cambios=0.
# Recibe por entorno: MAC_ADMIN MAC_TRUNK MAC_NAT SERIE1 SERIE2 RAID_BYTES
#                     ADMIN_IP SEDE_VLAN SEDE_IP GW HV_IPS CREAR_RAID
# Codigos: 0 bien, 1 error, 3 RAID pendiente de confirmacion (no se toco ningun disco).
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${MAC_ADMIN:?}" "${MAC_TRUNK:?}" "${SERIE1:?}" "${SERIE2:?}" "${RAID_BYTES:?}"
: "${ADMIN_IP:?}" "${SEDE_VLAN:?}" "${SEDE_IP:?}" "${GW:?}" "${HV_IPS:?}"
CREAR_RAID=${CREAR_RAID:-0}
ETIQUETA=RAID_RAIZ
PUNTO=/srv/storage

morir() { echo "ERROR: $*" >&2; exit 1; }
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
escribir() {   # escribe stdin en $1 solo si difiere; devuelve 0 si cambio
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; return 1; fi
  install -m 644 "$tmp" "$1"; rm -f "$tmp"; cambio "$1"
}
por_mac() {
  local d
  for d in /sys/class/net/*; do
    case ${d##*/} in *.*) continue ;; esac
    [ "$(cat "$d/address")" = "$1" ] && { echo "${d##*/}"; return 0; }
  done
  morir "ninguna interfaz con MAC $1"
}

# ---------- 1. Paquetes (antes de tocar la red: aun hay salida por la NAT) ----------
faltan=()
for p in mdadm nfs-kernel-server corosync-qnetd vlan; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
escribir /etc/modules-load.d/8021q.conf <<<'8021q' || true
modprobe 8021q

# ---------- 2. Discos del RAID: por numero de serie, nunca por letra ----------
por_serie() {
  local l
  l=$(find /dev/disk/by-id -maxdepth 1 -name "ata-*_$1" | head -n1)
  if [ -z "$l" ]; then
    echo "Discos visibles por id:" >&2
    find /dev/disk/by-id -maxdepth 1 -name 'ata-*' ! -name '*-part*' -printf '  %f\n' >&2
    morir "no hay disco con serie $1"
  fi
  readlink -f "$l"
}
D1=$(por_serie "$SERIE1")
D2=$(por_serie "$SERIE2")
[ "$D1" != "$D2" ] || morir "las dos series apuntan al mismo disco"
RAIZ_DISCO=$(lsblk -no PKNAME "$(findmnt -no SOURCE /)" | head -n1)
for d in "$D1" "$D2"; do
  [ "${d##*/}" != "$RAIZ_DISCO" ] || morir "$d es el disco del sistema"
done

md_de() {   # arreglo md activo que contiene el disco $1
  local s
  for s in /sys/block/md*/slaves/"${1##*/}"; do
    [ -e "$s" ] && { echo "/dev/$(basename "$(dirname "$(dirname "$s")")")"; return 0; }
  done
  return 1
}
uuid_md() { mdadm --examine --export "$1" 2>/dev/null | sed -n 's/^MD_UUID=//p'; }
vacio() {   # tamano exacto, sin particiones, sin firmas y primeros 4 MiB en ceros
  [ "$(blockdev --getsize64 "$1")" = "$RAID_BYTES" ] || return 1
  [ "$(lsblk -nro NAME "$1" | wc -l)" = 1 ] || return 1
  [ -z "$(wipefs -n "$1")" ] || return 1
  cmp -s -n 4194304 "$1" /dev/zero
}

MD=$(md_de "$D1" || true)
if [ -n "$MD" ]; then
  [ "$(md_de "$D2" || true)" = "$MD" ] || morir "$D1 esta en $MD pero $D2 no"
elif [ -n "$(uuid_md "$D1")" ] && [ "$(uuid_md "$D1")" = "$(uuid_md "$D2")" ]; then
  mdadm --assemble /dev/md/raiz "$D1" "$D2"
  MD=$(md_de "$D1")
  cambio "RAID ensamblado en $MD"
elif vacio "$D1" && vacio "$D2"; then
  echo "Discos nuevos y vacios encontrados:"
  lsblk -dno NAME,SIZE,SERIAL "$D1" "$D2" | sed 's/^/  /'
  if [ "$CREAR_RAID" != 1 ]; then
    echo "PENDIENTE: no se creo el RAID (falta CONFIRMO_RAID=1). Ningun disco fue modificado."
    exit 3
  fi
  # --assume-clean solo porque ambos discos son nuevos y se verificaron vacios.
  mdadm --create /dev/md/raiz --run --level=1 --raid-devices=2 --metadata=1.2 --name=raiz --assume-clean "$D1" "$D2"
  MD=$(md_de "$D1")
  cambio "RAID1 creado en $MD"
else
  lsblk -o NAME,SIZE,FSTYPE,SERIAL "$D1" "$D2" >&2
  morir "los discos tienen datos que no son de este RAID; no se toca nada"
fi
[ "$(cat "/sys/block/${MD##*/}/md/degraded")" = 0 ] || morir "$MD esta degradado"

UUID=$(mdadm --detail --export "$MD" | sed -n 's/^MD_UUID=//p')
if ! grep -q "UUID=$UUID" /etc/mdadm/mdadm.conf; then
  mdadm --detail --brief "$MD" >> /etc/mdadm/mdadm.conf
  update-initramfs -u
  cambio "/etc/mdadm/mdadm.conf e initramfs"
fi

# ---------- 3. Sistema de archivos y montaje por etiqueta ----------
TIPO=$(blkid -o value -s TYPE "$MD" || true)
if [ -z "$TIPO" ]; then
  mkfs.ext4 -q -L "$ETIQUETA" "$MD"
  cambio "ext4 $ETIQUETA en $MD"
elif [ "$TIPO" != ext4 ] || [ "$(blkid -o value -s LABEL "$MD")" != "$ETIQUETA" ]; then
  morir "$MD tiene $TIPO con otra etiqueta; no se formatea"
fi
install -d "$PUNTO"
if ! grep -q "^LABEL=$ETIQUETA " /etc/fstab; then
  echo "LABEL=$ETIQUETA $PUNTO ext4 defaults,noatime,nofail 0 2" >> /etc/fstab
  systemctl daemon-reload
  cambio "/etc/fstab"
fi
findmnt "$PUNTO" >/dev/null || { mount "$PUNTO"; cambio "montado $PUNTO"; }
[ "$(readlink -f "$(findmnt -no SOURCE "$PUNTO")")" = "$(readlink -f "$MD")" ] || morir "$PUNTO no esta montado desde $MD"

install -d "$PUNTO/proxmox" "$PUNTO/sedes"
install -d -m 700 "$PUNTO/iac-backups"

# ---------- 4. NFS (solo para los nodos Proxmox) y QDevice ----------
install -d /etc/systemd/system/nfs-server.service.d
if escribir /etc/systemd/system/nfs-server.service.d/override.conf <<EOF
[Unit]
RequiresMountsFor=$PUNTO
EOF
then systemctl daemon-reload; fi

clientes=""
for ip in ${HV_IPS//,/ }; do clientes+=" $ip(rw,sync,no_subtree_check,no_root_squash)"; done
if escribir /etc/exports <<<"$PUNTO/proxmox$clientes"; then
  systemctl is-active -q nfs-server && exportfs -ra
fi
systemctl enable -q --now nfs-server corosync-qnetd

# ---------- 5. Red definitiva (al final; se aplica reiniciando) ----------
A=$(por_mac "$MAC_ADMIN")
T=$(por_mac "$MAC_TRUNK")
nat=""
if [ -n "${MAC_NAT:-}" ]; then
  N=$(por_mac "$MAC_NAT")
  # La NAT queda solo para gestion durante el bootstrap: IP actual y sin puerta de enlace.
  NAT_IP=$(ip -4 -o addr show dev "$N" | awk '{print $4; exit}')
  [ -n "$NAT_IP" ] || NAT_IP=$(awk -v n="$N" '$1=="iface" && $2==n {f=1} f && $1=="address" {print $2; exit}' /etc/network/interfaces)
  [ -n "$NAT_IP" ] || morir "la NIC NAT $N no tiene IPv4"
  nat=$(printf '\n# NAT de gestion (bootstrap): sin puerta de enlace\nauto %s\niface %s inet static\n    address %s\n' "$N" "$N" "$NAT_IP")
fi
[ -f /etc/network/interfaces.orig ] || cp /etc/network/interfaces /etc/network/interfaces.orig
# SEDE_VLAN=0: IP sin etiqueta en el trunk (VLAN 1 de Xalapa, arquitectura distribuida); si no, subinterfaz etiquetada.
if [ "$SEDE_VLAN" = 0 ]; then
  sede=$(printf 'auto %s\niface %s inet static\n    address %s\n    gateway %s\n' "$T" "$T" "$SEDE_IP" "$GW")
else
  sede=$(printf 'auto %s\niface %s inet manual\n\nauto %s.%s\niface %s.%s inet static\n    address %s\n    gateway %s\n' \
    "$T" "$T" "$T" "$SEDE_VLAN" "$T" "$SEDE_VLAN" "$SEDE_IP" "$GW")
fi
reiniciar=0
if escribir /etc/network/interfaces <<EOF
source /etc/network/interfaces.d/*

auto lo
iface lo inet loopback

# ADMIN
auto $A
iface $A inet static
    address $ADMIN_IP

# TRUNK
$sede
$nat
EOF
then reiniciar=1; fi
escribir /etc/resolv.conf <<<'nameserver 1.1.1.1' || true

echo "admin=$A trunk=$T raid=$MD cambios=$cambios"
echo "REINICIAR=$reiniciar"
