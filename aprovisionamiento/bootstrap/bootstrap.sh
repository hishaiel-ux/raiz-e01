#!/usr/bin/env bash
# Capa 0 desde VirtualBox vacio: redes -> gw01 -> NAS -> VMs de Proxmox.
# Uso: bootstrap.sh plan            (solo lectura: muestra pasos y requisitos)
#      CONFIRMO=1 bootstrap.sh ejecutar
# El RAID del NAS se crea solo si ademas se define CONFIRMO_RAID=1.
# Proxmox: ISO desatendida con hv/hv.sh iso (PROPUESTO, sin probar) o a mano con hv/hv.sh datos. Despues, pve/pve.sh
# configura red, cluster, QDevice, NFS, plantilla 9000 y API (paso a paso, con CONFIRMO=1).
set -euo pipefail

AQUI=$(cd "$(dirname "$0")" && pwd)
ESTADO=${RAIZ_REDES:-$HOME/.config/raiz/redes.env}
GW=hq-xal-gw01
NAS=ben-coa-nas01
HVS="hq-xal-hv01 hq-xal-hv02"
# Presupuesto medido (MB): gw01 512, NAS 1536, hv01 4608, hv02 4608
RAM_TOTAL=$(( 512 + 1536 + 4608 + 4608 ))
VBOX_PROBADA=7.2.22   # version con la que se valido la Capa 0

morir() { echo "ERROR: $*" >&2; exit 1; }
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }

plan() {
  local total libre
  total=$(awk '/^MemTotal:/{print int($2/1024)}' /proc/meminfo)
  local carpeta; carpeta=$(VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  libre=$(df -BG --output=avail "$carpeta" | tail -1 | tr -dc 0-9)
  echo "== Requisitos"
  for c in VBoxManage ssh ssh-keygen base64 gitleaks; do
    command -v "$c" >/dev/null && echo "OK    $c" || echo "FALTA $c"
  done
  local vb; vb=$(VBoxManage --version 2>/dev/null | cut -dr -f1)
  [ "$vb" = "$VBOX_PROBADA" ] && echo "OK    VirtualBox $vb" \
    || echo "AVISO VirtualBox $vb; probado con $VBOX_PROBADA (con 7.2.6 la post-instalacion de Debian fallo en gw01)"
  command -v tofu >/dev/null && echo "OK    tofu" || echo "FALTA tofu (se necesita desde make up)"
  lsmod | grep -qE '^kvm(_amd|_intel)? ' && echo "FALTA descargar KVM del anfitrion (VERR_SVM_IN_USE)" || echo "OK    KVM descargado"
  echo "RAM total $total MB; las VMs de Capa 0 piden $RAM_TOTAL MB"
  local maximo=$(( 10 + ${NAS_SYS_GB:-20} + 2 * ${NAS_RAID_GB:-120} + 2 * 32 ))
  echo "Disco libre en $carpeta: ${libre} GB. Uso inicial estimado ~40-45 GB (sin medir en una instalacion nueva);"
  echo "      maximo si los discos dinamicos se llenan: ${maximo} GB (NAS_SYS_GB=${NAS_SYS_GB:-20}, NAS_RAID_GB=${NAS_RAID_GB:-120})"
  [ "$libre" -ge 50 ] || echo "AVISO menos de 50 GB libres: libera espacio o mueve la carpeta (VBoxManage setproperty machinefolder <ruta>)"
  "$AQUI/isos.sh" comprobar || echo "      (no es un error: 'ejecutar' las descarga de las fuentes oficiales y verifica su SHA256)"
  echo "== Redes"; "$AQUI/redes.sh" detectar
  echo "== VMs"
  for v in $GW $NAS $HVS; do existe "$v" && echo "EXISTE $v (se omite)" || echo "CREAR  $v"; done
  echo "== Pasos de 'ejecutar'"
  cat <<EOF
  0. isos.sh descargar (Debian y Proxmox, SHA256 fijada en el codigo)
  1. redes.sh crear
  2. gw01.sh crear/instalar/configurar/validar  (VM=$GW, trunk host-only, SSH 2201)
  3. nas01.sh crear/instalar/configurar/validar (VM=$NAS, discos ${NAS_SYS_GB:-20}+2x${NAS_RAID_GB:-120} GB, SSH 2202)
  4. hv.sh crear para $HVS
  5. Proxmox: 'hv.sh iso <vm>' (desatendida con answer.toml; requiere proxmox-auto-install-assistant)
     o MANUAL con 'hv.sh datos <vm>'; despues 'hv.sh expulsar <vm>' (la llave SSH ya va en answer.toml)
  6. pve/pve.sh nodo <vm> | cluster | qdevice | almacenamiento | plantilla | api; luego pve.sh comprobar
EOF
}

ejecutar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 para crear VMs"
  "$AQUI/redes.sh" permitir    # la unica pregunta: se hace al inicio para que lo demas corra sin atencion
  "$AQUI/isos.sh" descargar
  "$AQUI/redes.sh" crear
  # shellcheck disable=SC1090
  . "$ESTADO"

  if existe "$GW"; then echo "Se omite $GW: ya existe"; else
    export VM=$GW TRUNK="hostonly:$RAIZ_TRUNK_IF" SSH_PORT=2201
    for p in crear instalar configurar validar; do "$AQUI/gw01/gw01.sh" "$p"; done
  fi

  if existe "$NAS"; then echo "Se omite $NAS: ya existe"; else
    export VM=$NAS ADMIN="hostonly:$RAIZ_ADMIN_IF" TRUNK="hostonly:$RAIZ_TRUNK_IF" \
           SSH_PORT=2202 SYS_GB="${NAS_SYS_GB:-20}" RAID_GB="${NAS_RAID_GB:-120}" RAM_FINAL=1536
    for p in crear instalar configurar validar; do "$AQUI/nas01/nas01.sh" "$p"; done
  fi

  for v in $HVS; do
    if existe "$v"; then echo "Se omite $v: ya existe"; else "$AQUI/hv/hv.sh" crear "$v"; fi
  done
  echo "Capa 0 lista hasta la instalacion manual de Proxmox; despues: pve/pve.sh (ver plan)."
}

case ${1:-plan} in
  plan|ejecutar) "$1" ;;
  *) echo "Uso: $0 plan | CONFIRMO=1 $0 ejecutar" >&2; exit 2 ;;
esac
