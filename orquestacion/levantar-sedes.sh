#!/usr/bin/env bash
# Arranque del laboratorio en VARIOS EQUIPOS: modo distribuido.
# Desde Xalapa levanta las cuatro sedes llamando por SSH al punto de entrada de cada sede
# (sedes/<sede>/sede.sh en Linux, sede.ps1 en el Windows de Cordoba). No reimplementa nada: orquesta.
# Para el laboratorio de un solo equipo esta levantar-local.sh; comparten comun.sh.
#
# Uso:  levantar-sedes.sh plan | levantar | estado | validar | apagar
#   SIMULAR=1     no ejecuta nada remoto: imprime los comandos (para revisar el plan)
#   SOLO=coa      limita la operacion a una sede
#   SECUENCIAL=1  no paraleliza las sedes satelite (util para leer la salida)
#   LOCAL=1       ademas levanta Xalapa con levantar-local.sh en vez de solo esperarla
# Salida: 0 todo bien, 1 alguna sede fallo, 2 error de uso.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# El guion vive dentro del repositorio: su raiz es la carpeta de arriba. Sin suponer $HOME/raiz-e01,
# que no existe igual en otra maquina (regla de portabilidad del repositorio).
RAIZ=${RAIZ_REPO:-$(cd "$AQUI/.." && pwd)}
# shellcheck source=comun.sh
. "$AQUI/comun.sh"

CONF=${EQUIPOS_CONF:-$AQUI/equipos.conf}
SOLO=${SOLO:-}; SECUENCIAL=${SECUENCIAL:-0}; LOCAL=${LOCAL:-0}
ESPERA_SSH_MIN=${ESPERA_SSH_MIN:-4}      # cuanto esperar a que una laptop responda
REINTENTOS=${REINTENTOS:-2}
KH=$HOME/.ssh/known_hosts_raiz_sedes
mapfile -t SSHO < <(ssh_opciones "$KH")
declare -A T_ D_ R_ I_ ESTADO

# ---------------------------------------------------------------- inventario
red_de() { case $1 in xal) echo 10.10.1 ;; coa) echo 10.10.17 ;; hua) echo 10.10.33 ;; cor) echo 10.10.49 ;; esac; }

cargar_equipos() {
  [ -f "$CONF" ] || morir "falta $CONF (copia equipos.conf.ejemplo y pon los datos reales)"
  [ -f "$RAIZ/sedes/red.conf" ] || morir "no encuentro el repositorio en $RAIZ (define RAIZ_REPO)"
  # shellcheck disable=SC1091
  . "$RAIZ/sedes/red.conf"
  SEDES_LISTA=()
  local sede transporte destino ruta interprete
  while IFS='|' read -r sede transporte destino ruta interprete; do
    case ${sede:-#} in \#*|'') continue ;; esac
    [ -z "$SOLO" ] || [ "$SOLO" = "$sede" ] || continue
    # transporte 'tunel': no hace falta saber la IP de la laptop, se entra por su anfitrion en <RED>.254
    [ "$transporte" = tunel ] && [ -z "$destino" ] && destino="raizadmin@$(red_de "$sede").254"
    SEDES_LISTA+=("$sede")
    T_[$sede]=$transporte; D_[$sede]=$destino; R_[$sede]=$ruta; I_[$sede]=$interprete
  done < "$CONF"
  [ ${#SEDES_LISTA[@]} -gt 0 ] || morir "ninguna sede seleccionada"
}

# Lo unico que cambia entre Linux y Windows: como se invoca el 'main' de esa sede.
comando_sede() {   # $1 = sede, $2 = accion (encender|servicios|validar|estado|apagar)
  local s=$1 a=$2 ruta=${R_[$1]}
  case ${I_[$s]} in
    bash) printf 'cd %q && sedes/%s/sede.sh %s' "$ruta" "$s" "$a" ;;
    pwsh) printf 'powershell -ExecutionPolicy Bypass -NoProfile -Command "cd %s; .\\sedes\\%s\\sede.ps1 %s"' "$ruta" "$s" "$a" ;;
    *) morir "interprete desconocido para $s: ${I_[$s]}" ;;
  esac
}

# ---------------------------------------------------------------- transporte
remoto() {   # $1 = sede, resto = comando
  local s=$1; shift
  simulado && { printf '   [simulado] ssh %s %s\n' "${D_[$s]}" "$*"; return 0; }
  ssh "${SSHO[@]}" "${D_[$s]}" "$@"
}

# Una fase = una llamada al main remoto, con reintentos y bitacora propia. Es segura de repetir porque
# los guiones de las sedes son idempotentes: ese es el supuesto que sostiene todo el orquestador.
fase() {   # $1 = sede, $2 = accion
  local s=$1 a=$2 log="$LOGS/$1-$2.log" intento=1 cmd
  cmd=$(comando_sede "$s" "$a") || return 1
  while :; do
    info "$(c 36 "$s") $a (intento $intento, bitacora $log)"
    remoto "$s" "$cmd" >>"$log" 2>&1 && { ok "$s $a"; return 0; }
    if [ "$intento" -ge "$REINTENTOS" ]; then
      falla "$s $a - ultimas lineas:"; tail -3 "$log" | sed 's/^/        /'; return 1
    fi
    aviso "$s $a fallo, reintento en 15 s"; sleep 15; intento=$((intento+1))
  done
}

alcanzable() {   # la laptop responde SSH? Se comprueba antes de intentar nada mas.
  local s=$1 fin=$(( SECONDS + ESPERA_SSH_MIN*60 ))
  simulado && { ok "$s alcanzable [simulado]"; return 0; }
  while [ $SECONDS -lt $fin ]; do
    remoto "$s" true 2>/dev/null && { ok "$s alcanzable en ${D_[$s]}"; return 0; }
    sleep 10
  done
  falla "$s sin SSH en ${D_[$s]} tras $ESPERA_SSH_MIN min"; return 1
}

hub() {   # ejecuta en la VM de Azure
  [ -n "${IP_NUBE:-}" ] || return 1
  simulado && { printf '   [simulado] hub: %s\n' "$*"; return 0; }
  ssh "${SSHO[@]}" -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP_NUBE" "$@"
}

# Handshake visto desde el hub + puerto del router: confirma el tunel aunque los servicios tarden.
esperar_tunel() {   # $1 = sede
  local sitio red fin=$(( SECONDS + 180 ))
  red=$(red_de "$1"); sitio=$(eval echo "\${SITIO_$1:-}")
  simulado && { ok "tunel de $1 [simulado]"; return 0; }
  while [ $SECONDS -lt $fin ]; do
    if hub "sudo wg show wg-lab latest-handshakes" 2>/dev/null | grep -q "$sitio" &&
       timeout 3 bash -c ": >/dev/tcp/$red.1/22" 2>/dev/null; then ok "tunel de $1 arriba"; return 0; fi
    sleep 5
  done
  aviso "tunel de $1 sin confirmar (la sede puede seguir trabajando sola)"; return 1
}

# ---------------------------------------------------------------- capas
capa_nube() {
  paso "Capa 0: nube (hub de WireGuard, Keycloak, portal, Gatus)"
  IP_NUBE=$( (cd "$RAIZ/aprovisionamiento/nube" && tofu output -raw ip_publica 2>/dev/null) )
  FQDN=$( (cd "$RAIZ/aprovisionamiento/nube" && tofu output -raw fqdn 2>/dev/null) )
  [ -n "$IP_NUBE" ] || { falla "sin estado de OpenTofu de la nube (make nube-up)"; return 1; }
  info "VM de Azure $IP_NUBE; si esta desasignada: az vm start -g RAIZ-E01-NUBE-RG -n raiz-e01-nube-app01"
  # El hub va primero y solo: sin el, las sedes levantan pero no se ven entre si.
  if simulado; then ok "portal /salud [simulado]"; return 0; fi
  local salud; salud=$(curl -s --max-time 10 "https://$FQDN/salud" 2>/dev/null)
  case $salud in *'"estado":"ok"'*) ok "portal /salud" ;; *) falla "portal /salud: ${salud:-sin respuesta}"; return 1 ;; esac
}

capa_xalapa() {
  paso "Capa 1: Xalapa (sede local: LDAP principal y NAS, de los que dependen las demas)"
  if [ "$LOCAL" = 1 ]; then
    info "delegando en levantar-local.sh (el mismo cuerpo de logica, un solo equipo)"
    SIMULAR=$SIMULAR LOGS=$LOGS "$AQUI/levantar-local.sh" levantar || return 1
  else
    info "Xalapa se levanta aparte (./levantar-local.sh levantar, o LOCAL=1 aqui)"
    esperar_puerto 10.10.15.10 8006 "hv01 de Xalapa" 300 || return 1
    esperar_puerto 10.10.1.10 636 "LDAP de Xalapa" 300 || return 1
  fi
}

capa_satelites() {
  paso "Capa 2: sedes satelite (en paralelo: no dependen entre si)"
  local s pids=()
  for s in "${SEDES_LISTA[@]}"; do
    [ "$s" = xal ] && continue
    (
      alcanzable "$s"     || { echo "FALLA:alcance"   >"$LOGS/$s.res"; exit 1; }
      fase "$s" encender  || { echo "FALLA:encender"  >"$LOGS/$s.res"; exit 1; }
      esperar_tunel "$s"
      fase "$s" servicios || { echo "FALLA:servicios" >"$LOGS/$s.res"; exit 1; }
      echo OK >"$LOGS/$s.res"
    ) >"$LOGS/$s-fases.log" 2>&1 &
    pids+=($!)
    [ "$SECUENCIAL" = 1 ] && wait "${pids[-1]}"
  done
  wait "${pids[@]}" 2>/dev/null
  for s in "${SEDES_LISTA[@]}"; do
    [ "$s" = xal ] && continue
    ESTADO[$s]=$(cat "$LOGS/$s.res" 2>/dev/null || echo "FALLA:sin-resultado")
    sed 's/^/   /' "$LOGS/$s-fases.log"
  done
}

capa_enlaces() {
  paso "Capa 3: enlaces que dependen de Xalapa (replica LDAP, respaldos, DNS, monitoreo)"
  simulado && { info "[simulado] CONFIRMO=1 $RAIZ/sedes/xal/enlaces.sh todo"; return 0; }
  CONFIRMO=1 "$RAIZ/sedes/xal/enlaces.sh" todo >"$LOGS/enlaces.log" 2>&1 &&
    ok "enlaces.sh todo" || { falla "enlaces.sh todo"; tail -3 "$LOGS/enlaces.log" | sed 's/^/        /'; return 1; }
}

capa_validar() {
  paso "Capa 4: validacion"
  local s
  for s in "${SEDES_LISTA[@]}"; do
    [ "$s" = xal ] && continue
    [ "${ESTADO[$s]:-}" = OK ] && fase "$s" validar || aviso "$s omitida (${ESTADO[$s]:-sin levantar})"
  done
  simulado && { info "[simulado] $RAIZ/pruebas/demostracion.sh rapido"; return 0; }
  "$RAIZ/pruebas/demostracion.sh" rapido | tail -20
}

resumen_sedes() {
  paso "Resumen por sede"
  local s malas=0
  for s in "${SEDES_LISTA[@]}"; do
    [ "$s" = xal ] && continue
    case ${ESTADO[$s]:-?} in
      OK) printf '   %-6s %s\n' "$s" "$(c 32 OK)" ;;
      *)  printf '   %-6s %s\n' "$s" "$(c 31 "${ESTADO[$s]:-?}")"; malas=$((malas+1)) ;;
    esac
  done
  info "bitacoras en $LOGS"
  [ "$malas" -eq 0 ] || { info "una sede caida no detiene a las demas: ver 'Si se cae un equipo' en sedes/LEEME.md"; return 1; }
}

# ---------------------------------------------------------------- acciones
cargar_equipos
case ${1:-plan} in
  plan)
    paso "Lo que haria (sin tocar nada)"
    for s in "${SEDES_LISTA[@]}"; do
      printf '   %-5s %-6s %-28s %s\n' "$s" "${T_[$s]}" "${D_[$s]}" "$(comando_sede "$s" encender)"
    done
    info "orden: nube (hub) -> Xalapa -> satelites en paralelo -> enlaces -> validar"
    info "Xalapa: $([ "$LOCAL" = 1 ] && echo 'la levanta levantar-local.sh' || echo 'solo se espera (LOCAL=1 para levantarla)')"
    ;;
  levantar)
    capa_nube    || aviso "se sigue sin nube: las sedes quedan aisladas entre si"
    capa_xalapa  || aviso "Xalapa incompleta: la replica LDAP y los respaldos quedaran pendientes"
    capa_satelites
    capa_enlaces || aviso "enlaces pendientes"
    capa_validar
    resumen_sedes
    ;;
  estado)  for s in "${SEDES_LISTA[@]}"; do alcanzable "$s" && fase "$s" estado; done ;;
  validar) for s in "${SEDES_LISTA[@]}"; do ESTADO[$s]=OK; done; capa_validar ;;
  apagar)
    paso "Apagado (satelites primero; Xalapa y la nube al final y a mano)"
    for s in "${SEDES_LISTA[@]}"; do [ "$s" = xal ] || fase "$s" apagar; done
    info "Xalapa: CONFIRMO=1 ./levantar-local.sh apagar"
    info "Nube al final (al desasignar se corta el hub): az vm deallocate -g RAIZ-E01-NUBE-RG -n raiz-e01-nube-app01"
    ;;
  *) sed -n '2,14p' "$0"; exit 2 ;;
esac
