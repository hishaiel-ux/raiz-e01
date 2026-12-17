# shellcheck shell=bash
# Biblioteca compartida por levantar-local.sh (un solo equipo) y levantar-sedes.sh (varios equipos).
# No se ejecuta sola. Aporta: registro con colores, bitacoras, barreras de puerto y opciones de SSH.
# shellcheck disable=SC2034  # variables para quien la carga

LOGS=${LOGS:-/tmp/raiz-levantar-$(date +%H%M%S)}
SIMULAR=${SIMULAR:-0}
ESPERA_S=${ESPERA_S:-300}          # cuanto esperar como maximo a que un puerto abra
mkdir -p "$LOGS"; chmod 700 "$LOGS"

c()     { printf '\033[%sm%s\033[0m' "$1" "$2"; }
paso()  { printf '\n== %s\n' "$1"; }
info()  { printf '   %s\n' "$*"; }
ok()    { printf '   %s %s\n' "$(c 32 'OK   ')" "$*"; BIEN=$((${BIEN:-0}+1)); }
aviso() { printf '   %s %s\n' "$(c 33 AVISO)" "$*"; AVISOS=$((${AVISOS:-0}+1)); }
falla() { printf '   %s %s\n' "$(c 31 FALLA)" "$*"; MAL=$((${MAL:-0}+1)); }
morir() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }
simulado() { [ "$SIMULAR" = 1 ]; }

# Opciones de SSH comunes. -n para que ssh no se coma la entrada estandar dentro de un bucle;
# BatchMode para fallar rapido en vez de pedir contrasena; ControlMaster para reusar la conexion.
ssh_opciones() {   # $1 = archivo de known_hosts
  printf '%s\n' -n -o BatchMode=yes -o ConnectTimeout=8 -o ServerAliveInterval=15 \
    -o ServerAliveCountMax=4 -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="$1" -o ControlMaster=auto -o ControlPersist=120 \
    -o ControlPath="$LOGS/mux-%r@%h:%p"
}

# --- barreras -------------------------------------------------------------
# Un 'startvm' con codigo 0 solo dice que el hipervisor arranco la VM, no que el servicio atienda.
# Cada capa se cierra esperando a un puerto real: es la diferencia entre "arranque" y "listo".
esperar_puerto() {   # $1 = ip, $2 = puerto, $3 = etiqueta, [$4 = segundos]
  local fin=$(( SECONDS + ${4:-ESPERA_S} ))
  simulado && { ok "$3 [simulado]"; return 0; }
  while [ $SECONDS -lt $fin ]; do
    timeout 3 bash -c ": >/dev/tcp/$1/$2" 2>/dev/null && { ok "$3 ($1:$2)"; return 0; }
    sleep 5
  done
  falla "$3 ($1:$2) no abrio en ${4:-$ESPERA_S}s"; return 1
}

# Igual, pero la comprobacion se hace DESDE otra maquina (p.ej. desde hv01 hacia una VLAN
# que el anfitrion no enruta). Recibe una funcion que ejecuta en esa maquina.
esperar_puerto_remoto() {   # $1 = funcion ejecutora, $2 = ip, $3 = puerto, $4 = etiqueta, [$5 = segundos]
  local fin=$(( SECONDS + ${5:-ESPERA_S} ))
  simulado && { ok "$4 [simulado]"; return 0; }
  while [ $SECONDS -lt $fin ]; do
    "$1" "timeout 3 bash -c ': >/dev/tcp/$2/$3'" 2>/dev/null && { ok "$4 ($2:$3)"; return 0; }
    sleep 5
  done
  falla "$4 ($2:$3) no abrio en ${5:-$ESPERA_S}s"; return 1
}

# --- utilidades del anfitrion ---------------------------------------------
ram_libre() { free -m | awk '/^Mem:/{print $7}'; }

vm_estado() { VBoxManage showvminfo "$1" --machinereadable 2>/dev/null |
  sed -n 's/^VMState="\(.*\)"$/\1/p'; }

# Enciende una VM de VirtualBox si no esta ya encendida (idempotente: repetir no molesta).
encender_vm() {   # $1 = nombre en VirtualBox
  local e; e=$(vm_estado "$1")
  case $e in
    running) ok "$1 ya encendida"; return 0 ;;
    '') falla "$1 no existe en VirtualBox"; return 1 ;;
  esac
  simulado && { ok "$1 encendida [simulado] (estaba $e)"; return 0; }
  if VBoxManage startvm "$1" --type headless >>"$LOGS/vbox.log" 2>&1; then ok "$1 encendida (estaba $e)"
  else falla "$1 no arranco: $(tail -1 "$LOGS/vbox.log")"; return 1; fi
}

# Red ADMIN del anfitrion: se busca por su IP, nunca por nombre (vboxnetN cambia entre equipos; regla 8).
# Tras un reinicio puede quedar DOWN: se avisa con el comando exacto en vez de hacer sudo a escondidas.
comprobar_red() {   # $1 = IP del anfitrion en esa red, $2 = etiqueta
  local red est
  red=$(ip -br -4 a | awk -v ip="$1/" '$3 ~ "^"ip {print $1; exit}')
  [ -n "$red" ] || { aviso "$2 ($1) sin interfaz: aparece al encender la primera VM"; return 1; }
  est=$(ip -br a show "$red" | awk '{print $2}')
  [ "$est" = UP ] && { ok "$2 en $red UP"; return 0; }
  falla "$2 en $red esta $est -> sudo ip link set $red up"; return 1
}

resumen_simple() {
  paso Resumen
  printf '   %d bien, %d avisos, %d fallas\n' "${BIEN:-0}" "${AVISOS:-0}" "${MAL:-0}"
  info "bitacoras en $LOGS"
  [ "${MAL:-0}" -eq 0 ]
}
