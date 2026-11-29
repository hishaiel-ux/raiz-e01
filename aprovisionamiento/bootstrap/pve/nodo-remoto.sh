#!/usr/bin/env bash
# Se ejecuta DENTRO de un nodo Proxmox como root. Idempotente.
# Entorno: IP (10.10.15.10/24), MAC_MGMT, MAC_TRUNK, MAC_NAT (opcional), RETIRAR_NAT (0/1),
#          VECINOS ("ip fqdn corto;ip fqdn corto"), SIMULAR (1 = solo mostrar diferencias)
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${IP:?}" "${MAC_MGMT:?}" "${MAC_TRUNK:?}" "${VECINOS:?}"
RETIRAR_NAT=${RETIRAR_NAT:-0}
SIMULAR=${SIMULAR:-0}

cambios=0
morir() { echo "ERROR: $*" >&2; exit 1; }
por_mac() { ip -o link | grep -v '@' | grep -i "link/ether $1 " | awk -F': ' '{print $2; exit}'; }
fisica() {   # interfaz fisica (no puente) con esa MAC
  local i
  for i in /sys/class/net/*; do
    [ -f "$i/address" ] || continue          # p. ej. bonding_masters
    [ -e "$i/bridge" ] && continue
    case ${i##*/} in *.*|tap*|fw*|veth*) continue ;; esac
    [ "$(cat "$i/address")" = "$1" ] && { echo "${i##*/}"; return 0; }
  done
  morir "ninguna interfaz fisica con MAC $1"
}
asegurar() {   # asegurar <archivo> <modo>: compara stdin con el archivo
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; echo "OK     $1"; return 1; fi
  cambios=$((cambios+1))
  if [ "$SIMULAR" = 1 ]; then
    echo "CAMBIA $1:"; diff -u "$1" "$tmp" 2>/dev/null | sed -n '3,$p' | sed 's/^/       /' || true
    rm -f "$tmp"; return 1
  fi
  [ -f "$1" ] && cp -p "$1" "$1.raiz-$(date +%Y%m%d%H%M%S)"
  install -m "$2" "$tmp" "$1"; rm -f "$tmp"; echo "CAMBIO $1"
}

# ---------- Red: vmbr0 (gestion) y vmbr1 (trunk VLAN-aware) por MAC ----------
G=$(fisica "$MAC_MGMT")
T=$(fisica "$MAC_TRUNK")
nat=""
if [ -n "${MAC_NAT:-}" ] && [ "$RETIRAR_NAT" != 1 ]; then
  N=$(fisica "$MAC_NAT")
  nat=$(printf '\n# TEMPORAL, quitar al final de la fase:\nauto %s\niface %s inet dhcp\n' "$N" "$N")
fi
if asegurar /etc/network/interfaces 644 <<EOF
auto lo
iface lo inet loopback

iface $G inet manual

auto vmbr0
iface vmbr0 inet static
    address $IP
    bridge-ports $G
    bridge-stp off
    bridge-fd 0

iface $T inet manual

auto vmbr1
iface vmbr1 inet manual
    bridge-ports $T
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094
$nat

source /etc/network/interfaces.d/*
EOF
then
  # ifreload recrea los puentes y puede cortar esta sesion SSH (incidente 8): se lanza aparte.
  systemd-run --quiet --on-active=3 --unit=raiz-ifreload /usr/sbin/ifreload -a
  echo "AVISO: ifreload programado en 3 s; la sesion SSH puede cortarse"
fi

# ---------- /etc/hosts: los otros nodos y el NAS ----------
faltan=""
IFS=';' read -ra lineas <<<"$VECINOS"
for l in "${lineas[@]}"; do
  corto=${l##* }
  grep -qE "[[:space:]]$corto([[:space:]]|\$)" /etc/hosts || faltan+="$l"$'\n'
done
if [ -n "$faltan" ]; then
  cambios=$((cambios+1))
  if [ "$SIMULAR" = 1 ]; then printf 'CAMBIA /etc/hosts, se anade:\n%s' "$faltan" | sed '2,$s/^/       + /'
  else printf '%s' "$faltan" >> /etc/hosts; echo "CAMBIO /etc/hosts"; fi
else
  echo "OK     /etc/hosts"
fi

# ---------- Repositorios sin suscripcion ----------
for f in /etc/apt/sources.list.d/pve-enterprise.sources /etc/apt/sources.list.d/ceph.sources; do
  [ -e "$f" ] || continue
  cambios=$((cambios+1))
  if [ "$SIMULAR" = 1 ]; then echo "CAMBIA se borraria $f"; else rm -f "$f"; echo "CAMBIO borrado $f"; fi
done
asegurar /etc/apt/sources.list.d/pve-no-subscription.sources 644 <<'EOF' || true
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF

# ---------- Paquetes ----------
if dpkg-query -W -f='${db:Status-Abbrev}' corosync-qdevice 2>/dev/null | grep -q '^ii'; then
  echo "OK     corosync-qdevice"
else
  cambios=$((cambios+1))
  if [ "$SIMULAR" = 1 ]; then echo "CAMBIA se instalaria corosync-qdevice"
  else apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q corosync-qdevice; echo "CAMBIO corosync-qdevice"; fi
fi

# ---------- Comprobaciones informativas ----------
[ -e /dev/kvm ] && echo "OK     /dev/kvm (virtualizacion anidada)" || echo "AVISO  falta /dev/kvm"
[ -n "$nat" ] && echo "AVISO  NAT temporal $N activa (RETIRAR_NAT=1 para quitarla)"
echo "nodo=$(hostname) gestion=$G trunk=$T cambios=$cambios simulado=$SIMULAR"
