#!/usr/bin/env bash
# Capa 0 desde VirtualBox vacio, sin atencion: herramientas -> ISOs -> redes -> gw01 -> NAS -> Proxmox desatendido
# en hv01/hv02 -> pve.sh (red, cluster, QDevice, NFS, plantilla, corosync) -> secretos y token de la API.
# Uso: bootstrap.sh plan            (solo lectura: muestra pasos y requisitos)
#      CONFIRMO=1 CONFIRMO_RAID=1 bootstrap.sh ejecutar
# Solo pregunta al inicio: sudo y una contrasena (usuario1/root de gw01 y NAS, root de Proxmox; RAIZ_GW_PASS,
# RAIZ_NAS_PASS o RAIZ_PVE_PASS la sustituyen por separado). Retoma: lo que ya existe se comprueba y se omite.
set -euo pipefail

AQUI=$(cd "$(dirname "$0")" && pwd)
ESTADO=${RAIZ_REDES:-$HOME/.config/raiz/redes.env}
GW=hq-xal-gw01
NAS=ben-coa-nas01
HVS="hq-xal-hv01 hq-xal-hv02"
# Presupuesto medido (MB): gw01 512, NAS 1536, hv01 4608, hv02 4608
RAM_TOTAL=$(( 512 + 1536 + 4608 + 4608 ))
VBOX_PROBADA=7.2.22   # version con la que se valido la Capa 0
EQUIPO=${RAIZ_EQUIPO:-$HOME/.config/raiz/equipo.env}

morir() { echo "ERROR: $*" >&2; exit 1; }
# Perfil del equipo (lo leen el Makefile y pve.sh). En Intel, KVM anidado sobre VirtualBox corrompe el estado de la
# CPU al salir de las VMs de Proxmox (incidente 39): las VMs corren sin KVM (emulacion TCG, mas lenta pero estable)
# y con CPU x86-64-v2-AES. En AMD se mantiene KVM con kvm64 (regla 4). Se puede editar a mano.
perfil() {
  [ -f "$EQUIPO" ] && return 0
  local v; v=$(awk -F': ' '/^vendor_id/{print $2; exit}' /proc/cpuinfo)
  mkdir -p "$(dirname "$EQUIPO")"
  if [ "$v" = GenuineIntel ]; then
    printf '%s\n' "# Generado por bootstrap.sh ($v): Proxmox sin KVM en las VMs (incidente 39)" \
      "export SIN_KVM=1" "export TF_VAR_cpu_type_defecto=x86-64-v2-AES" > "$EQUIPO"
  else
    printf '%s\n' "# Generado por bootstrap.sh ($v): KVM anidado (validado en AMD)" "export SIN_KVM=0" > "$EQUIPO"
  fi
  echo "CREADO $EQUIPO ($v)"
}
existe() { VBoxManage showvminfo "$1" >/dev/null 2>&1; }
# Una VM de capa 0 esta TERMINADA cuando la fase 'instalar' le conecto la NIC del trunk: mientras nic1=none
# la instalacion desatendida quedo a medias. Sin esta distincion, 'retoma' daba por buena una VM incompleta
# y seguia con el clúster sobre un router sin configurar (16-dic-2026).
# Olvidar la llave de host de una VM que se acaba de recrear: la nueva no coincide con la guardada y
# ssh la rechaza aunque se use accept-new (solo acepta hosts desconocidos, no llaves cambiadas).
olvidar_llaves() { local h; for h in "$@"; do ssh-keygen -R "$h" >/dev/null 2>&1 || true; done; }
nic1_de() { VBoxManage showvminfo "$1" --machinereadable 2>/dev/null | sed -n 's/^nic1="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p'; }
terminada() { local n; n=$(nic1_de "$1"); [ -n "$n" ] && [ "$n" != none ]; }
apagar_para_retomar() {   # 'instalar' exige la VM apagada
  encendida "$1" || return 0
  echo "$(date +%T) $1 quedo a medias: se apaga para retomar"
  VBoxManage controlvm "$1" acpipowerbutton >/dev/null 2>&1 || VBoxManage controlvm "$1" poweroff >/dev/null 2>&1
  local fin=$(( SECONDS + 120 ))
  while encendida "$1"; do [ $SECONDS -lt $fin ] || morir "$1 no se apago"; sleep 3; done
}

plan() {
  local total libre
  total=$(awk '/^MemTotal:/{print int($2/1024)}' /proc/meminfo)
  local carpeta; carpeta=$(VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')
  libre=$(df -BG --output=avail "$carpeta" | tail -1 | tr -dc 0-9)
  echo "== Requisitos"
  for c in VBoxManage ssh ssh-keygen base64 curl; do
    command -v "$c" >/dev/null && echo "OK    $c" || echo "FALTA $c"
  done
  "$AQUI/herramientas.sh" comprobar || true
  local vb; vb=$(VBoxManage --version 2>/dev/null | cut -dr -f1)
  [ "$vb" = "$VBOX_PROBADA" ] && echo "OK    VirtualBox $vb" \
    || echo "AVISO VirtualBox $vb; probado con $VBOX_PROBADA (con 7.2.6 la post-instalacion de Debian fallo en gw01)"
  if [ -f "$EQUIPO" ]; then echo "OK    perfil $EQUIPO: $(grep -h '^export' "$EQUIPO" | tr '\n' ' ')"
  else echo "AVISO sin perfil de equipo: 'ejecutar' lo crea ($(awk -F': ' '/^vendor_id/{print $2; exit}' /proc/cpuinfo); Intel = VMs sin KVM)"; fi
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
  4. hv.sh crear e instalar para $HVS (Proxmox desatendido con answer.toml; expulsa la ISO al terminar)
  5. pve/pve.sh nodo x2, cluster, qdevice, almacenamiento, plantilla, corosync
  6. secretos.sh completar y pve.sh api con GUARDAR (el token va a ~/.raiz_secrets.env sin mostrarse); pve.sh comprobar
EOF
}

medio() { VBoxManage showvminfo "$1" --machinereadable | sed -n 's/^"SATA-1-0"="\(.*\)"$/\1/p'; }
encendida() { VBoxManage showvminfo "$1" --machinereadable | grep -q '^VMState="running"'; }
# gw01 y NAS existentes pero apagados (p. ej. tras reiniciar el anfitrion): se encienden y se espera su SSH.
asegurar() {   # $1 = VM, $2 = puerto SSH local
  encendida "$1" && return 0
  VBoxManage startvm "$1" --type headless >/dev/null; echo "$(date +%T) $1 encendida"
  local fin=$(( SECONDS + 300 ))
  until ssh -o BatchMode=yes -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new -p "$2" usuario1@127.0.0.1 true 2>/dev/null; do
    [ $SECONDS -lt $fin ] || morir "$1 no responde por SSH en el puerto $2"; sleep 5
  done
}
paso() { echo; echo "== $* ($(date +%T))"; }

# Una sola pregunta para todo lo que falte instalar; solo si hace falta.
contrasenas() {
  local hace=0 v a b
  existe "$GW" || hace=1
  existe "$NAS" || hace=1
  for v in $HVS; do existe "$v" || { hace=1; continue; }
    case $(medio "$v") in emptydrive|none|""|*pve-auto-*) ;; *) hace=1 ;; esac
  done
  [ $hace = 1 ] || return 0
  if [ -n "${RAIZ_GW_PASS:-}" ] && [ -n "${RAIZ_NAS_PASS:-}" ] && [ -n "${RAIZ_PVE_PASS:-}" ]; then return 0; fi
  [ -t 0 ] || morir "define RAIZ_GW_PASS, RAIZ_NAS_PASS y RAIZ_PVE_PASS o ejecuta en una terminal"
  read -rsp "Contrasena para usuario1/root de gw01 y NAS y root de Proxmox (min. 8, no se muestra): " a; echo
  read -rsp "Repitela: " b; echo
  [ "$a" = "$b" ] || morir "no coinciden"
  [ ${#a} -ge 8 ] || morir "minimo 8 caracteres"
  export RAIZ_GW_PASS=${RAIZ_GW_PASS:-$a} RAIZ_NAS_PASS=${RAIZ_NAS_PASS:-$a} RAIZ_PVE_PASS=${RAIZ_PVE_PASS:-$a}
}

ejecutar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 para crear VMs"
  local inicio=$SECONDS v
  perfil
  # shellcheck disable=SC1090
  . "$EQUIPO"
  # Preguntas al inicio, para que lo demas corra sin atencion.
  "$AQUI/herramientas.sh" comprobar >/dev/null || { paso herramientas; "$AQUI/herramientas.sh" instalar; }
  "$AQUI/redes.sh" permitir
  contrasenas
  paso ISOs; "$AQUI/isos.sh" descargar
  paso redes; "$AQUI/redes.sh" crear
  # shellcheck disable=SC1090
  . "$ESTADO"

  paso "$GW"
  if existe "$GW" && terminada "$GW"; then echo "Se omite $GW: ya existe"; asegurar "$GW" 2201; else
    export VM=$GW TRUNK="hostonly:$RAIZ_TRUNK_IF" SSH_PORT=2201
    if existe "$GW"; then
      apagar_para_retomar "$GW"
      for p in instalar configurar validar; do "$AQUI/gw01/gw01.sh" "$p"; done
    else
      olvidar_llaves 10.10.1.1 "[127.0.0.1]:2201"
      for p in crear instalar configurar validar; do "$AQUI/gw01/gw01.sh" "$p"; done
    fi
  fi

  paso "$NAS"
  if existe "$NAS" && terminada "$NAS"; then echo "Se omite $NAS: ya existe"; asegurar "$NAS" 2202; else
    export VM=$NAS ADMIN="hostonly:$RAIZ_ADMIN_IF" TRUNK="hostonly:$RAIZ_TRUNK_IF" \
           SSH_PORT=2202 SYS_GB="${NAS_SYS_GB:-20}" RAID_GB="${NAS_RAID_GB:-120}" RAM_FINAL=1536
    if existe "$NAS"; then
      apagar_para_retomar "$NAS"
      for p in instalar configurar validar; do "$AQUI/nas01/nas01.sh" "$p"; done
    else
      olvidar_llaves 10.10.15.12 10.10.1.12 "[127.0.0.1]:2202"
      for p in crear instalar configurar validar; do "$AQUI/nas01/nas01.sh" "$p"; done
    fi
  fi
  unset VM TRUNK ADMIN SSH_PORT

  for v in $HVS; do
    paso "Proxmox en $v"
    existe "$v" || "$AQUI/hv/hv.sh" crear "$v" >/dev/null
    "$AQUI/hv/hv.sh" instalar "$v"
  done
  unset RAIZ_GW_PASS RAIZ_NAS_PASS RAIZ_PVE_PASS

  local P="$AQUI/pve/pve.sh"
  for v in $HVS; do paso "pve.sh nodo $v"; CONFIRMO=1 "$P" nodo "$v"; done
  for p in cluster qdevice almacenamiento plantilla corosync; do paso "pve.sh $p"; CONFIRMO=1 "$P" "$p"; done

  paso "secretos y token de la API"
  "$AQUI/secretos.sh" completar
  GUARDAR=${SECRETS:-$HOME/.raiz_secrets.env} CONFIRMO=1 "$P" api

  paso "comprobacion final"
  "$P" comprobar
  echo "Capa 0 y Proxmox listos en $(( (SECONDS - inicio) / 60 )) min. Siguiente: make up (o make reconstruir hace todo)."
}

case ${1:-plan} in
  plan|ejecutar) "$1" ;;
  *) echo "Uso: $0 plan | CONFIRMO=1 $0 ejecutar" >&2; exit 2 ;;
esac
