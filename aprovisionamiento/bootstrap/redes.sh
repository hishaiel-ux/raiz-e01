#!/usr/bin/env bash
# Redes host-only de VirtualBox: ADMIN (anfitrion 10.10.15.1/24) y TRUNK (sin IP en el anfitrion).
# No fija nombres vboxnetN: los detecta o los crea y los guarda en un archivo fuera del repo.
# Uso: redes.sh detectar   (solo lectura)
#      redes.sh crear      (crea lo que falte y guarda el archivo)
#      redes.sh permitir   (agrega 10.10.0.0/16 a /etc/vbox/networks.conf, preguntando antes; crear lo llama)
set -euo pipefail

ESTADO=${RAIZ_REDES:-$HOME/.config/raiz/redes.env}
ADMIN_IP=10.10.15.1
ADMIN_MASK=255.255.255.0
GW_VM=${GW_VM:-hq-xal-gw01}     # su NIC1 indica cual es el TRUNK en un laboratorio ya montado

morir() { echo "ERROR: $*" >&2; exit 1; }

lista() {   # nombre;ip por cada interfaz host-only
  LC_ALL=C VBoxManage list hostonlyifs | awk -F': *' '/^Name:/{n=$2} /^IPAddress:/{print n";"$2}'
}
existe_if() { lista | cut -d';' -f1 | grep -qx "$1"; }
admin_detectado() { lista | awk -F';' -v ip="$ADMIN_IP" '$2==ip{print $1; exit}'; }
trunk_detectado() {   # en un equipo nuevo gw01 no existe: no es un error
  { VBoxManage showvminfo "$GW_VM" --machinereadable 2>/dev/null || true; } \
    | sed -n 's/^hostonlyadapter1="\(.*\)"$/\1/p'
}
rango_permitido() { grep -qsE '^\*[[:space:]].*10\.10\.0\.0/16' /etc/vbox/networks.conf; }

guardar() {
  install -d -m 700 "$(dirname "$ESTADO")"
  printf 'RAIZ_ADMIN_IF=%s\nRAIZ_TRUNK_IF=%s\n' "$1" "$2" > "$ESTADO"
  chmod 600 "$ESTADO"
  echo "GUARDADO: $ESTADO (ADMIN=$1, TRUNK=$2)"
}

detectar() {
  local a t
  if [ -f "$ESTADO" ]; then
    # shellcheck disable=SC1090
    . "$ESTADO"
    echo "Archivo: $ESTADO (ADMIN=${RAIZ_ADMIN_IF:-?}, TRUNK=${RAIZ_TRUNK_IF:-?})"
  else
    echo "Archivo: $ESTADO no existe (normal en un equipo nuevo: 'redes.sh crear' lo genera)"
  fi
  a=$(admin_detectado); t=$(trunk_detectado)
  echo "ADMIN detectado por IP $ADMIN_IP: ${a:-ninguno}"
  echo "TRUNK detectado por la NIC1 de $GW_VM: ${t:-ninguno}"
  [ -z "$t" ] || existe_if "$t" || echo "AVISO: $t no existe como host-only"
  [ -z "$a" ] || [ "$a" != "$t" ] || echo "AVISO: ADMIN y TRUNK son la misma interfaz"
  rango_permitido && echo "networks.conf permite 10.10.0.0/16" \
                  || echo "FALTA en /etc/vbox/networks.conf: '* 10.10.0.0/16'"
  for i in $a $t; do
    ip -br link show "$i" 2>/dev/null | grep -q ' UP ' || echo "AVISO: $i esta DOWN (sudo ip link set $i up)"
  done
}

permitir_rango() {   # VirtualBox solo acepta redes host-only en rangos listados en networks.conf
  rango_permitido && return 0
  local r=""
  echo "VirtualBox no permite el rango 10.10.0.0/16: hay que agregar '* 10.10.0.0/16' a /etc/vbox/networks.conf (pide sudo)."
  [ -t 0 ] && read -r -p "¿Agregarlo ahora? [s/N] " r
  case $r in
    s|S|si|sí) sudo mkdir -p /etc/vbox && echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf >/dev/null ;;
    *) morir "falta permitir el rango; ejecuta: echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf" ;;
  esac
  rango_permitido || morir "networks.conf sigue sin permitir 10.10.0.0/16"
  echo "OK    networks.conf permite 10.10.0.0/16"
}

crear() {
  permitir_rango
  if [ -f "$ESTADO" ]; then
    # shellcheck disable=SC1090
    . "$ESTADO"
    if existe_if "${RAIZ_ADMIN_IF:-}" && existe_if "${RAIZ_TRUNK_IF:-}"; then
      echo "Sin cambios: ADMIN=$RAIZ_ADMIN_IF TRUNK=$RAIZ_TRUNK_IF"; return 0
    fi
    morir "$ESTADO apunta a interfaces que no existen; revisalo antes de crear otras"
  fi

  local a t
  a=$(admin_detectado); t=$(trunk_detectado)
  if [ -n "$a" ] && [ -n "$t" ] && [ "$a" != "$t" ] && existe_if "$t"; then
    guardar "$a" "$t"; return 0           # laboratorio ya montado: solo se registra
  fi
  [ -z "$a$t" ] || morir "deteccion parcial (ADMIN=${a:-?}, TRUNK=${t:-?}); resolver a mano"

  nueva() { LC_ALL=C VBoxManage hostonlyif create | sed -n "s/^Interface '\(.*\)' was successfully created$/\1/p"; }
  a=$(nueva); [ -n "$a" ] || morir "no se pudo crear la red ADMIN"
  t=$(nueva); [ -n "$t" ] || morir "no se pudo crear la red TRUNK"
  VBoxManage hostonlyif ipconfig "$a" --ip "$ADMIN_IP" --netmask "$ADMIN_MASK"
  # Sin DHCP en ninguna de las dos (las IPs del laboratorio son fijas).
  for i in "$a" "$t"; do
    VBoxManage dhcpserver remove --interface="$i" >/dev/null 2>&1 || true
  done
  guardar "$a" "$t"
}

case ${1:-} in
  detectar|crear) "$1" ;;
  permitir) permitir_rango ;;
  *) echo "Uso: $0 detectar|crear|permitir" >&2; exit 2 ;;
esac
