#!/usr/bin/env bash
# Arranca prueba-gw y la apaga si la RAM disponible baja de 800 MB.
set -euo pipefail
VM=prueba-gw
disp() { awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo; }
[ "$(disp)" -ge 1950 ] || { echo "ABORTO: solo $(disp) MB disponibles antes de arrancar"; exit 2; }
VBoxManage startvm "$VM" --type headless
i=0
while [ $i -lt 480 ]; do          # 480 x 5 s = 40 min
  m=$(disp)
  if [ "$m" -lt 800 ]; then
    VBoxManage controlvm "$VM" poweroff
    echo "DETENIDA: RAM disponible $m MB (< 800)"; exit 3
  fi
  VBoxManage list runningvms | grep -q "\"$VM\"" || { echo "La VM se apago sola"; exit 4; }
  if timeout 3 bash -c 'exec 3<>/dev/tcp/127.0.0.1/2299; head -c4 <&3' 2>/dev/null | grep -q SSH-; then
    echo "$(date +%T) SSH responde; RAM disponible $m MB"; exit 0
  fi
  [ $((i % 12)) -eq 0 ] && echo "$(date +%T) instalando; RAM disponible $m MB"
  i=$((i+1)); sleep 5
done
echo "TIEMPO AGOTADO: revisar la pantalla (la VM sigue encendida)"; exit 5
