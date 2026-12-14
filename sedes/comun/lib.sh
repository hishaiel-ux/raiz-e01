# shellcheck shell=bash
# shellcheck disable=SC2034,SC2153,SC2029,SC2015  # variables para quien la carga; expansion local intencional
# Biblioteca comun de las sedes satelite en anfitriones Linux (la carga sede.sh; no se ejecuta sola).
# Define: SEDES, RAIZ, la configuracion de red.conf y <sede>/sede.conf, y en_vm/en_ip para entrar por SSH.

SEDES=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
CFG=${RAIZ_CFG:-$HOME/.config/raiz}
IMAGENES=${RAIZ_IMAGENES:-$HOME/raiz-imagenes}
KH=$HOME/.ssh/known_hosts_raiz_sedes
SSHO=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$KH" -o ServerAliveInterval=15)

morir() { echo "ERROR: $*" >&2; exit 1; }
paso() { echo; echo "== $*"; }

cargar_sede() {   # $1 = coa | hua | cor | <otra con sedes/<x>/sede.conf>
  local s=$1
  [ -f "$SEDES/$s/sede.conf" ] || morir "no existe $SEDES/$s/sede.conf"
  # shellcheck disable=SC1091
  . "$SEDES/red.conf"
  # shellcheck disable=SC1090
  . "$SEDES/$s/sede.conf"
  HUB_ENDPOINT='' HUB_PUBKEY=''
  # shellcheck disable=SC1091
  [ ! -f "$SEDES/nube/hub.conf" ] || . "$SEDES/nube/hub.conf"
  local v="WG_$SEDE" t="SITIO_$SEDE"
  WG_IP=${!v:-} SITIO=${!t:-}
  [ -n "$WG_IP" ] && [ -n "$SITIO" ] || morir "falta WG_$SEDE o SITIO_$SEDE en red.conf"
  HOST_IP=$RED.254
}

# Lista de VMs de la sede: "nombre ram cpus disco octeto" por linea
vms() { tr ',' '\n' <<<"$VMS" | tr ':' ' '; }
# Nombres cortos de las VMs. En bucles que llaman a ssh o VBoxManage se usa "for n in $(nombres)", no
# "while read ... < <(vms)": ssh lee la entrada estandar y se comeria el resto de la lista.
nombres() { vms | awk '{print $1}'; }
vm_dato() {   # $1 = nombre corto (gw01), $2 = campo (ram|cpus|disco|octeto)
  local n r c d o
  while read -r n r c d o; do
    [ "$n" = "$1" ] || continue
    case $2 in ram) echo "$r" ;; cpus) echo "$c" ;; disco) echo "$d" ;; octeto) echo "$o" ;; esac
    return 0
  done < <(vms)
  morir "la VM $1 no esta en VMS de $SEDE"
}
nombre_vm() { echo "$PREFIJO-$1"; }
ip_vm() { echo "$RED.$(vm_dato "$1" octeto)"; }

en_ip() { local ip=$1; shift; ssh "${SSHO[@]}" "raizadmin@$ip" "$@"; }
en_vm() { local n=$1; shift; en_ip "$(ip_vm "$n")" "$@"; }

# Ejecuta un script local dentro de la VM como root, con variables de entorno (sin pasar secretos en la linea)
script_en() {   # $1 = ip, $2 = script local, resto = VAR=valor
  local ip=$1 s=$2; shift 2
  local tmp; tmp=$(en_ip "$ip" mktemp)
  en_ip "$ip" "cat > $tmp" < <(sed 's/\r$//' "$s")
  en_ip "$ip" "sudo -n env $(printf '%q ' "$@") bash $tmp; r=\$?; rm -f $tmp; exit \$r"
}

esperar_ssh() {   # $1 = ip, $2 = minutos, $3 = VM de VirtualBox (para avisar si se apaga)
  local fin=$(( SECONDS + $2 * 60 )) aviso=0
  while [ $SECONDS -lt $fin ]; do
    if [ -n "${3:-}" ] && ! VBoxManage showvminfo "$3" --machinereadable 2>/dev/null | grep -q '^VMState="running"'; then
      morir "$3 no esta encendida"
    fi
    en_ip "$1" true 2>/dev/null && return 0
    if [ $SECONDS -ge $aviso ]; then echo "$(date +%T) esperando SSH en $1..."; aviso=$(( SECONDS + 60 )); fi
    sleep 5
  done
  morir "sin SSH en $1 tras $2 min (consola: sedes/comun/sede.sh $SEDE consola <vm>)"
}
