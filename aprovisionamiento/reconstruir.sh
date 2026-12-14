#!/usr/bin/env bash
# Un solo comando desde VirtualBox vacio hasta 'make validar' (C1). Pregunta solo al inicio (sudo y una contrasena);
# despues corre sin atencion. Retoma: lo que ya existe se comprueba y se omite.
# Uso: CONFIRMO=1 CONFIRMO_RAID=1 aprovisionamiento/reconstruir.sh   (o make reconstruir)
#   NAS_SYS_GB / NAS_RAID_GB   discos del NAS en equipos con poco espacio (p. ej. 10 y 40)
#   PORTAL=lab|nube            donde se valida el portal; por defecto nube si hay estado de la nube, si no lab
#   PARALELO=1                 VMs que OpenTofu crea a la vez (1 por defecto: evita congelar hv01 en equipos justos)
# Cada paso guarda su tiempo; el resumen final queda en docs/evidencias/reconstruccion-<fecha>.txt (sin secretos).
set -euo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
cd "$RAIZ"
morir() { echo "ERROR: $*" >&2; exit 1; }
if [ "${CONFIRMO:-}" != 1 ] || [ "${CONFIRMO_RAID:-}" != 1 ]; then morir "define CONFIRMO=1 y CONFIRMO_RAID=1: crea VMs, el RAID del NAS y despliega con OpenTofu"; fi

# OpenTofu sube archivos a Proxmox por SSH con el agente (providers.tf): se arranca uno si no hay.
rc=0; ssh-add -l >/dev/null 2>&1 || rc=$?        # 0 con llaves, 1 sin llaves, 2 sin agente
if [ $rc = 2 ]; then eval "$(ssh-agent -s)" >/dev/null; trap 'ssh-agent -k >/dev/null' EXIT; rc=1; fi
if [ $rc = 1 ]; then ssh-add || morir "no se pudo cargar la llave en ssh-agent"; fi

if [ -z "${PORTAL:-}" ]; then
  if [ -s aprovisionamiento/nube/terraform.tfstate ]; then PORTAL=nube; else PORTAL=lab; fi
fi
export PORTAL
# Una VM a la vez en make up (ver PARALELO en el Makefile); en un equipo holgado: PARALELO=10.
export PARALELO=${PARALELO:-1}

EVID="docs/evidencias/reconstruccion-$(date +%Y%m%d-%H%M).txt"
declare -a RES=()
inicio=$SECONDS
etapa() {   # $1 = nombre; resto = comando
  local n=$1 t=$SECONDS; shift
  echo; echo "######## $n ($(date +%T))"
  "$@"
  RES+=("$(printf '%-22s %4d s' "$n" $(( SECONDS - t )))")
}

# Con 15 GB las VMs de Capa 0 reservan 11,2: si el escritorio (navegador...) se come el resto, Linux le quita
# memoria a VirtualBox y hv01 se congela (RCU stall, laptop 10-12 con 1,1 GB libres). Se corta antes.
ram() {   # $1 = etapa
  local m; m=$(awk '/^MemAvailable:/{print int($2/1024)}' /proc/meminfo)
  [ "$m" -ge "${RAM_LIBRE_MINIMA:-1500}" ] && return 0
  morir "antes de '$1' el anfitrion tiene $m MB disponibles (< ${RAM_LIBRE_MINIMA:-1500}): cierra el navegador y otras aplicaciones y vuelve a lanzar (retoma)"
}

etapa "capa 0 + Proxmox"   aprovisionamiento/bootstrap/bootstrap.sh ejecutar
ram "make up"
etapa "make up"            make up
etapa "make check"         make check
ram "make servicios"
etapa "make servicios"     make servicios
etapa "make validar"       make validar

{ echo "Reconstruccion con make reconstruir, $(date '+%F %T'), equipo $(hostname), PORTAL=$PORTAL"
  echo "CPU: $(LC_ALL=C lscpu | sed -n 's/^Model name: *//p'); RAM: $(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo) MB; VirtualBox $(VBoxManage --version)"
  printf '%s\n' "${RES[@]}"
  echo "TOTAL $(( (SECONDS - inicio) / 60 )) min"; } | tee "$EVID"
echo "Evidencia: $EVID"
