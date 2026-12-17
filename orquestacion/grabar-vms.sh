#!/usr/bin/env bash
# Graba la pantalla de cada VM base mientras se instala, y para cuando ya atiende de verdad.
# Los webm que produce NO se commitean: git guarda cada version para siempre (ver LEEME.md).
set -u
DESTINO=${DESTINO:-/home/horus-12/raiz-video}
BIT="$DESTINO/grabacion.log"
anota() { echo "$(date '+%H:%M:%S') $*" >>"$BIT"; }

# Un puerto abierto no demuestra que haya sistema detrás: el reenvío NAT de gw01 acepta la conexion
# desde el primer minuto, estando el instalador a medias. Para SSH se exige el saludo del servidor.
atiende() {   # $1 = ip, $2 = puerto
  case $2 in
    22|2201) timeout 6 bash -c "exec 3<>/dev/tcp/$1/$2 && read -t 4 -u 3 s && [[ \$s == SSH-2.0* ]]" 2>/dev/null ;;
    *)       timeout 4 bash -c ": >/dev/tcp/$1/$2" 2>/dev/null ;;
  esac
}

# VirtualBox le añade el sufijo de pantalla al nombre del archivo.
grabacion_de() { ls -la "$DESTINO/$1"*.webm "$HOME/VirtualBox VMs/$1/$1"*.webm 2>/dev/null; }

vigilar() {   # $1 = VM, $2 = ip, $3 = puerto que demuestra que ya arranco
  local vm=$1 ip=$2 puerto=$3
  local archivo="$DESTINO/$vm.webm"   # separado: con set -u, $vm no existe aun en el mismo 'local'
  until VBoxManage showvminfo "$vm" >/dev/null 2>&1; do sleep 2; done
  anota "$vm registrada"
  # La VM recien creada queda un instante bloqueada por la sesion que la crea y 'modifyvm' rebota con
  # VBOX_E_INVALID_OBJECT_STATE; por eso se reintenta en vez de rendirse al primer intento (hv02 se
  # quedo sin video por esto, 16-dic-2026).
  local i configurada=0
  for i in 1 2 3 4 5 6 7 8 9 10; do
    if VBoxManage modifyvm "$vm" --recording on --recording-screens all \
         --recording-file "$archivo" --recording-video-fps 5 \
         --recording-video-res 1024x768 --recording-max-size 2000 2>/dev/null; then
      configurada=1; anota "$vm grabacion configurada al intento $i (arranca con la VM)"; break
    fi
    VBoxManage showvminfo "$vm" --machinereadable 2>/dev/null | grep -q 'VMState="running"' && break
    sleep 3
  done
  if [ "$configurada" = 0 ]; then
    VBoxManage controlvm "$vm" recording start 2>/dev/null \
      && anota "$vm grabacion en caliente (el archivo queda en la carpeta de la VM)" \
      || anota "$vm NO se pudo grabar"
  fi
  until atiende "$ip" "$puerto"; do
    VBoxManage showvminfo "$vm" >/dev/null 2>&1 || { anota "$vm desaparecio"; return 1; }
    sleep 10
  done
  anota "$vm ya atiende en $ip:$puerto; 2 min mas y paro"
  sleep 120
  VBoxManage controlvm "$vm" recording stop 2>/dev/null && anota "$vm grabacion detenida"
  grabacion_de "$vm" >>"$BIT" 2>&1
}

: >"$BIT"
vigilar hq-xal-gw01   127.0.0.1   2201 &
vigilar ben-coa-nas01 10.10.15.12   22 &
vigilar hq-xal-hv01   10.10.15.10 8006 &
vigilar hq-xal-hv02   10.10.15.11 8006 &
wait
