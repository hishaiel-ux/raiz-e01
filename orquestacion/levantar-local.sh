#!/usr/bin/env bash
# Laboratorio en UN SOLO EQUIPO: de cero a validado, sin atencion.
# Sin Windows y sin sedes: gw01, NAS, hv01 (+hv02) y las invitadas de Proxmox (ctl01, ldap01, idp01).
# Su hermano para varios equipos es levantar-sedes.sh; comparten comun.sh.
#
# Es idempotente de arriba abajo: cada capa comprueba antes de actuar. Lo que ya existe se enciende,
# lo que falta se crea, y lo que ya esta arriba no se toca.
#
# Uso:  levantar-local.sh plan | levantar | estado | apagar
#   CONFIRMO=1   necesario para CREAR lo que falte (bootstrap de la capa 0 y make up); regla 2 del proyecto
#   SIMULAR=1    imprime lo que haria sin tocar nada
#   HV02=1       incluye hq-xal-hv02 e idp01 (en modo distribuido hv02 se queda apagado a proposito)
#   SERVICIOS=0  no redespliega los servicios dentro de las invitadas
#   VALIDAR=0    no corre make validar ni la comprobacion previa a la demostracion
#   SOLO_ENCENDER=1  prohibe crear nada: si falta una VM, falla en vez de reconstruirla
#   GENERAR_SECRETOS=0  no inventa las contrasenas de la capa 0 si faltan (falla y avisa)
# Salida: 0 todo bien, 1 con fallas, 2 error de uso.
set -uo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
# El guion vive dentro del repositorio: su raiz es la carpeta de arriba. Sin suponer $HOME/raiz-e01,
# que no existe igual en otra maquina (regla de portabilidad de CLAUDE.md).
RAIZ=${RAIZ_REPO:-$(cd "$AQUI/.." && pwd)}
# shellcheck source=comun.sh
. "$AQUI/comun.sh"

HV02=${HV02:-0}; SERVICIOS=${SERVICIOS:-1}; VALIDAR=${VALIDAR:-1}; SOLO_ENCENDER=${SOLO_ENCENDER:-0}
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
[ -d "$RAIZ" ] || morir "no encuentro el repositorio en $RAIZ (define RAIZ_REPO)"

# Inventario de la capa 0. Orden de arranque de abajo hacia arriba: primero la red (router),
# luego el almacenamiento (el NAS da el NFS y el tercer voto del quorum) y al final el nodo.
GW_VM=hq-xal-gw01; NAS_VM=ben-coa-nas01; HV1_VM=hq-xal-hv01; HV2_VM=hq-xal-hv02
GW_NAT_PUERTO=2201                  # gw01 no es alcanzable desde el anfitrion: se entra por el reenvio NAT
NAS_IP=10.10.15.12; HV1_IP=10.10.15.10; HV2_IP=10.10.15.11
KH=$HOME/.ssh/known_hosts_raiz_sedes
mapfile -t SSHO < <(ssh_opciones "$KH")

# Invitadas: id en Proxmox, nombre, IP y un puerto que demuestre que el servicio atiende (no solo que arranco).
# Se comprueban DESDE hv01 porque el anfitrion no enruta la VLAN 1.
# id, nombre, DESDE donde se sondea, IP sondeable y puerto que demuestra que el servicio atiende.
# hv01 solo tiene 10.10.15.10 y NO enruta la VLAN 1: a ctl01 se llega por su IP de gestion y a las
# demas saltando por ctl01, igual que hacen enlaces.sh y make validar (defecto del 16-dic-2026).
CTL_ADMIN=10.10.15.20
# Columnas: id nombre | desde-ssh ip-ssh | desde-servicio ip-servicio puerto | descripcion.
# El arranque (SSH) y el servicio se sondean por caminos distintos a proposito: ctl01 abre SSH en su
# IP de gestion, pero sus servicios (CoreDNS, Postfix) solo escuchan en la VLAN 1, en 10.10.1.20.
# Sondear 10.10.15.20:53 era esperar 5 min un puerto que nunca abre ahi (defecto 22, 16-dic-2026).
INVITADAS=(
  "100 ctl01  hv1 10.10.15.20 ctl 10.10.1.20 53   correo, DNS, Gatus y respaldo"
  "101 ldap01 ctl 10.10.1.10  ctl 10.10.1.10 636  OpenLDAP con TLS obligatorio"
  "102 idp01  ctl 10.10.1.11  ctl 10.10.1.11 9000 Keycloak y Grafana (solo con HV02=1)"
)
HA=(101); [ "$HV02" = 1 ] && HA+=(102)

# Reconstruir una VM le cambia la llave de host, y accept-new NO cubre ese caso: solo acepta hosts
# desconocidos. Sin esto, cada ssh fallaba en silencio y el guion lo leia como "sin respuesta"
# (el mismo defecto que se corrigio en el bootstrap del repositorio, 16-dic-2026).
ssh_lab() {   # $1 = usuario@ip, resto = comando; SALTO=usuario@ip para saltar por otra maquina
  local d=$1; shift
  local salto=(); [ -n "${SALTO:-}" ] && salto=(-J "$SALTO")
  local err; err=$(mktemp)
  ssh "${SSHO[@]}" "${salto[@]}" "$d" "$@" 2>"$err"; local r=$?
  if [ $r -ne 0 ] && grep -q "HOST IDENTIFICATION HAS CHANGED\|Host key verification failed" "$err"; then
    # La llave que cambio puede ser la del destino o la del salto: se olvidan las dos.
    ssh-keygen -f "$KH" -R "${d#*@}" >/dev/null 2>&1
    [ -n "${SALTO:-}" ] && ssh-keygen -f "$KH" -R "${SALTO#*@}" >/dev/null 2>&1
    echo "   se olvido la llave de host de ${d#*@} (VM reconstruida) y se reintenta" >&2
    ssh "${SSHO[@]}" "${salto[@]}" "$d" "$@" 2>>"$err"; r=$?
  fi
  [ $r -eq 0 ] || cat "$err" >>"$LOGS/ssh.log"
  rm -f "$err"; return $r
}
en_hv1() { simulado && { info "[simulado] hv01: $*"; return 0; }; ssh_lab "root@$HV1_IP" "$@"; }
# ctl01 es el puente hacia la VLAN 1 (el anfitrion no la enruta y hv01 tampoco).
# Pasa por ssh_lab (no por ssh a pelo): al reconstruir ctl01 su llave de host cambia y el salto
# fallaba en silencio, de modo que ldap01 figuraba como "no arranco" estando arriba (defecto 21).
en_ctl() { simulado && { info "[simulado] ctl01: $*"; return 0; }
  SALTO="root@$HV1_IP" ssh_lab "raizadmin@$CTL_ADMIN" "$@"; }
sonda() { case $1 in ctl) echo en_ctl ;; *) echo en_hv1 ;; esac; }
en_nas() { simulado && { info "[simulado] NAS: $*"; return 0; }; ssh_lab "usuario1@$NAS_IP" "$@"; }
faltan_vms() { local v; for v in "$GW_VM" "$NAS_VM" "$HV1_VM" $([ "$HV02" = 1 ] && echo "$HV2_VM"); do
  [ -n "$(vm_estado "$v")" ] || { echo "$v"; }; done; }
puede_crear() { [ "$SOLO_ENCENDER" != 1 ] && [ "${CONFIRMO:-}" = 1 ]; }

# Las contrasenas del bootstrap salen del archivo de secretos y NUNCA se imprimen ni se pasan por
# la linea de comandos: se cargan al entorno y bootstrap.sh las toma de ahi (si no, preguntaria en consola).
cargar_secretos() {
  [ -f "$SECRETS" ] || { falla "falta $SECRETS: el bootstrap no puede correr sin atencion"; return 1; }
  set -a; . "$SECRETS" >/dev/null 2>&1; set +a
  local v faltan=()
  for v in RAIZ_GW_PASS RAIZ_NAS_PASS RAIZ_PVE_PASS; do [ -n "${!v:-}" ] || faltan+=("$v"); done
  [ ${#faltan[@]} -eq 0 ] && { ok "contrasenas del bootstrap presentes en el archivo de secretos"; return 0; }
  [ "${GENERAR_SECRETOS:-1}" = 1 ] || {
    falla "faltan en $SECRETS: ${faltan[*]} (GENERAR_SECRETOS=1 las crea)"; return 1; }
  # Se generan aleatorias y se guardan en el archivo de secretos (600). Nunca se imprimen, no se pasan
  # por la linea de comandos y el archivo esta fuera del repositorio y cubierto por .gitignore (*.env).
  # Para entrar por consola o a la UI de Proxmox hay que leerlas de ese archivo.
  simulado && { info "[simulado] generaria ${faltan[*]} en $SECRETS"; return 0; }
  command -v openssl >/dev/null || { falla "falta openssl para generar las contrasenas"; return 1; }
  [ -f "$SECRETS" ] || install -m 600 /dev/null "$SECRETS"
  chmod 600 "$SECRETS"
  { echo "# Contrasenas de la capa 0 generadas por levantar-local.sh el $(date +%F-%H:%M)."
    for v in "${faltan[@]}"; do printf "export %s='%s'\n" "$v" "$(openssl rand -base64 24 | tr -d '\n')"; done
  } >> "$SECRETS"
  set -a; . "$SECRETS" >/dev/null 2>&1; set +a
  for v in "${faltan[@]}"; do [ -n "${!v:-}" ] || { falla "no se pudo guardar $v en $SECRETS"; return 1; }; done
  ok "${#faltan[@]} contrasenas generadas y guardadas en el archivo de secretos (no se muestran)"
}

# ---------------------------------------------------------------- capas
# RAM que hay que pedirle al anfitrion: solo la de las VMs que AUN no estan encendidas. Contar
# tambien las que ya corren hacia que el guion se negara a continuar en la segunda pasada, cuando el
# laboratorio ya esta arriba y no hace falta reservar nada (defecto encontrado el 16-dic-2026).
ram_necesaria() {
  local v total=0 r
  for v in "$GW_VM:512" "$NAS_VM:1536" "$HV1_VM:4608" $([ "$HV02" = 1 ] && echo "$HV2_VM:4608"); do
    r=${v##*:}; v=${v%:*}
    [ "$(vm_estado "$v")" = running ] || total=$(( total + r ))
  done
  echo $(( total + 600 ))   # margen para el propio VirtualBox y el escritorio
}

capa_anfitrion() {
  paso "Capa 0: anfitrion"
  local libre necesaria faltantes
  necesaria=$(ram_necesaria)
  libre=$(ram_libre)
  if [ "$necesaria" -le 600 ]; then ok "RAM: las maquinas base ya estan encendidas ($libre MB libres)"
  elif [ "$libre" -ge "$necesaria" ]; then ok "RAM disponible: $libre MB (faltan por encender ~$necesaria)"
  else falla "RAM disponible: $libre MB, para lo que falta encender hacen falta ~$necesaria (cierra el navegador)"; return 1; fi
  lsmod | grep -qE '^kvm' && aviso "modulos KVM cargados: VirtualBox anidado no funcionara" \
                          || ok "modulos KVM descargados (anidacion de VirtualBox)"
  faltantes=$(faltan_vms)
  if [ -n "$faltantes" ]; then
    # Reconstruir pide disco: la capa 0 nueva ronda los 40-45 GB (NAS 20 de sistema + RAID, nodos ~8 cada uno).
    local gb; gb=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc 0-9)
    [ "${gb:-0}" -ge 45 ] && ok "disco libre: $gb GB (la reconstruccion pide ~45)" \
      || aviso "disco libre: ${gb:-?} GB, la reconstruccion pide ~45 (NAS_RAID_GB=40 lo reduce)"
  fi
}

# Capa 1a: si falta alguna VM de la capa 0, se reconstruye con el bootstrap del repositorio.
# No se reimplementa: bootstrap.sh ya crea gw01, el NAS con su RAID, instala Proxmox desatendido
# (answer.toml), arma el clúster con el QDevice, el almacenamiento NFS, la plantilla y el token de la API.
capa_reconstruir() {
  local faltantes motivo; faltantes=$(faltan_vms)
  motivo=$(echo "$faltantes" | paste -sd ' ')
  # Que existan las VMs no significa que la capa 0 este hecha: el clúster, el QDevice, el NFS
  # compartido, la plantilla y el token de la API son pasos posteriores del bootstrap y pueden
  # faltar si se corto a medias. Se pregunta al comprobador del repositorio (defecto del 16-dic).
  if [ -z "$faltantes" ] && ! simulado; then
    if "$RAIZ/aprovisionamiento/bootstrap/pve/pve.sh" comprobar >"$LOGS/pve-comprobar.log" 2>&1; then
      info "capa 0 completa: pve.sh comprobar sin fallos"; return 0
    fi
    motivo="pve.sh comprobar: $(sed -n 's/^faltan=/faltan /p' "$LOGS/pve-comprobar.log" | tail -1) pasos de Proxmox"
  elif [ -z "$faltantes" ]; then
    info "capa 0 completa: nada que crear"; return 0
  fi
  paso "Capa 1a: reconstruir la capa 0 ($motivo)"
  if ! puede_crear; then
    [ "$SOLO_ENCENDER" = 1 ] && falla "faltan VMs y SOLO_ENCENDER=1 lo prohibe" \
                             || falla "faltan VMs: para crearlas define CONFIRMO=1 (regla 2)"
    return 1
  fi
  cargar_secretos || return 1
  info "bootstrap.sh ejecutar: crea VMs, instala Proxmox desatendido y arma el clúster (20-60 min)"
  simulado && { info "[simulado] CONFIRMO=1 CONFIRMO_RAID=1 $RAIZ/aprovisionamiento/bootstrap/bootstrap.sh ejecutar"; return 0; }
  local t=$SECONDS
  if CONFIRMO=1 CONFIRMO_RAID=1 "$RAIZ/aprovisionamiento/bootstrap/bootstrap.sh" ejecutar \
       >"$LOGS/bootstrap.log" 2>&1; then
    ok "capa 0 reconstruida en $(( (SECONDS - t) / 60 )) min"
  else
    falla "bootstrap.sh ejecutar (bitacora $LOGS/bootstrap.log)"; tail -8 "$LOGS/bootstrap.log" | sed 's/^/        /'
    return 1
  fi
}

capa_maquinas() {
  paso "Capa 1b: maquinas de VirtualBox encendidas y atendiendo"
  encender_vm "$GW_VM" || return 1
  # La red ADMIN solo existe cuando hay una VM encendida y tarda unos segundos en pasar a UP:
  # por eso se reintenta en vez de mirar una sola vez (defecto encontrado en la prueba del 16-dic).
  local i
  for i in 1 2 3 4 5 6; do comprobar_red 10.10.15.1 "red ADMIN" && break || sleep 5; done
  esperar_puerto 127.0.0.1 "$GW_NAT_PUERTO" "SSH de gw01 (reenvio NAT)" 240 || return 1

  encender_vm "$NAS_VM" || return 1
  esperar_puerto "$NAS_IP" 22 "SSH del NAS" 300 || return 1
  local raid; raid=$(simulado && echo '[UU]' || en_nas "grep -A1 '^md' /proc/mdstat | grep -o '\[[U_]*\]'" 2>/dev/null)
  [ "$raid" = "[UU]" ] && ok "RAID1 del NAS $raid" || aviso "RAID1 del NAS: ${raid:-sin respuesta} (se espera [UU])"
  esperar_puerto "$NAS_IP" 2049 "NFS del NAS" 180
  esperar_puerto "$NAS_IP" 5403 "QDevice (corosync-qnetd)" 180

  encender_vm "$HV1_VM" || return 1
  esperar_puerto "$HV1_IP" 8006 "interfaz de hv01" 420 || return 1
  if [ "$HV02" = 1 ]; then
    encender_vm "$HV2_VM" && esperar_puerto "$HV2_IP" 8006 "interfaz de hv02" 420
  else
    info "hv02 omitido (HV02=1 para incluirlo)"
  fi
}

capa_proxmox() {
  paso "Capa 2: Proxmox (quorum, almacenamiento e invitadas)"
  # Barreras con reintento: recien arrancado, pvecm y pvesm tardan en estabilizarse. En la prueba del
  # 16-dic el NFS dio 'inactive' y segundos despues 'active': leerlo una sola vez abortaba el arranque.
  local fin=$(( SECONDS + 180 )) votos=0 nfs=''
  if simulado; then ok "votos del clúster: 3 [simulado]"; ok "NFS compartido activo [simulado]"; else
    while [ $SECONDS -lt $fin ]; do
      votos=$(en_hv1 'pvecm status' 2>/dev/null | awk -F': *' '/^Total votes:/{print $2}')
      [ "${votos:-0}" -ge 2 ] && break; sleep 10
    done
    [ "${votos:-0}" -ge 2 ] && ok "votos del clúster: $votos" \
      || { falla "votos del clúster: ${votos:-sin respuesta} (sin quorum no arranca ninguna invitada)"; return 1; }
    fin=$(( SECONDS + 180 ))
    while [ $SECONDS -lt $fin ]; do
      nfs=$(en_hv1 'pvesm status --storage nfs-proxmox-shared' 2>/dev/null | awk 'NR==2{print $3}')
      [ "$nfs" = active ] && break; sleep 10
    done
    [ "$nfs" = active ] && ok "almacenamiento nfs-proxmox-shared activo" \
      || { falla "almacenamiento NFS: ${nfs:-sin respuesta}"; return 1; }
  fi

  # Las invitadas: si no existen en Proxmox, las crea OpenTofu desde el codigo; si existen, se arrancan.
  local existentes; existentes=$(simulado && echo "100 101" || en_hv1 'qm list' 2>/dev/null | awk 'NR>1{print $1}' | paste -sd ' ')
  local esperadas=(100 101); [ "$HV02" = 1 ] && esperadas+=(102)
  local id falta=0
  for id in "${esperadas[@]}"; do grep -qw "$id" <<<"$existentes" || falta=1; done
  if [ "$falta" = 1 ]; then
    paso "Capa 2a: crear las invitadas con OpenTofu (make up)"
    if ! puede_crear; then falla "faltan invitadas y no se puede crear (CONFIRMO=1 / SOLO_ENCENDER)"; return 1; fi
    if simulado; then info "[simulado] make -C $RAIZ up"; else
      local t=$SECONDS
      # PARALELO=1 por defecto: crear dos invitadas a la vez congelo hv01 en esta laptop (bitacora, incidente 29).
      if PARALELO=${PARALELO:-1} make -C "$RAIZ" up >"$LOGS/up.log" 2>&1; then ok "make up en $(( SECONDS - t )) s"
      else falla "make up (bitacora $LOGS/up.log)"; tail -8 "$LOGS/up.log" | sed 's/^/        /'; return 1; fi
    fi
  else
    info "las invitadas ya existen en Proxmox: no se llama a OpenTofu"
  fi

  paso "Capa 2b: invitadas en marcha"
  local n dssh issh dsvc isvc puerto desc
  while read -r id n dssh issh dsvc isvc puerto desc; do
    [ "$id" = 102 ] && [ "$HV02" != 1 ] && { info "$n omitida (necesita hv02)"; continue; }
    if printf '%s\n' "${HA[@]}" | grep -qx "$id"; then
      # En HA no se usa 'qm start': el gestor pelearia con el arranque manual. Se pide el estado deseado.
      en_hv1 "ha-manager set vm:$id --state started" >>"$LOGS/proxmox.log" 2>&1 &&
        ok "$n ($id) pedida al gestor de HA" || aviso "$n ($id): el gestor de HA no la acepto (puede no estar en HA)"
    else
      en_hv1 "qm status $id | grep -q running || qm start $id" >>"$LOGS/proxmox.log" 2>&1 &&
        ok "$n ($id) en marcha" || falla "$n ($id) no arranco"
    fi
  done < <(printf '%s\n' "${INVITADAS[@]}")

  # Aqui solo se exige que la invitada haya ARRANCADO (SSH abierto = cloud-init termino). Los puertos
  # de servicio (53, 636...) no pueden existir todavia: los despliega 'make servicios', en la capa 3.
  # Esperarlos aqui era aguardar 10 min por invitada algo que aun nadie habia instalado (16-dic-2026).
  paso "Capa 2c: las invitadas han arrancado (SSH abierto, comprobado desde hv01)"
  while read -r id n dssh issh dsvc isvc puerto desc; do
    [ "$id" = 102 ] && [ "$HV02" != 1 ] && continue
    esperar_puerto_remoto "$(sonda "$dssh")" "$issh" 22 "$n arrancada" 600
  done < <(printf '%s\n' "${INVITADAS[@]}")

  # SSH abre ANTES de que cloud-init acabe: dentro sigue corriendo apt. 'make servicios' llegaba a
  # dpkg con el candado tomado y moria con "Could not get lock /var/lib/dpkg/lock-frontend"
  # (defecto 24, 17-dic-2026; es el defecto que CLAUDE.md tenia anotado como abierto). Se pregunta al
  # agente invitado, que no necesita llaves ni enrutar la VLAN 1. cloud-init devuelve 2 cuando termino
  # con avisos recuperables, asi que se mira el texto, no el codigo de salida.
  paso "Capa 2d: cloud-init ha terminado dentro de las invitadas"
  while read -r id n dssh issh dsvc isvc puerto desc; do
    [ "$id" = 102 ] && [ "$HV02" != 1 ] && continue
    if simulado; then ok "cloud-init de $n [simulado]"; continue; fi
    local fin=$(( SECONDS + 900 )) listo=0 salida=
    while [ $SECONDS -lt $fin ]; do
      salida=$(en_hv1 "timeout 25 qm guest exec $id -- cloud-init status" 2>/dev/null)
      case $salida in *'status: done'*) listo=1; break ;; esac
      sleep 10
    done
    if [ "$listo" = 1 ]; then ok "cloud-init de $n terminado"
    else falla "cloud-init de $n no termino en 900s: ${salida:-sin respuesta del agente}"; fi
  done < <(printf '%s\n' "${INVITADAS[@]}")
}

# Los puertos de servicio, ya desplegados: la prueba de que el laboratorio sirve para algo.
capa_servicios_atienden() {
  [ "$SERVICIOS" = 1 ] || return 0
  paso "Capa 3b: los servicios atienden (comprobado desde hv01)"
  local id n dssh issh dsvc isvc puerto desc
  while read -r id n dssh issh dsvc isvc puerto desc; do
    [ "$id" = 102 ] && [ "$HV02" != 1 ] && continue
    esperar_puerto_remoto "$(sonda "$dsvc")" "$isvc" "$puerto" "$n: $desc" 300
  done < <(printf '%s\n' "${INVITADAS[@]}")
}

# Donde esta el portal: en la nube (si responde), en ctl01 (lab) o en ninguna parte. La VM de Azure
# suele quedar desasignada para no gastar; sin esto, 'make servicios' moria con un timeout de SSH que
# no tenia nada que ver con el laboratorio local (defecto del 16-dic-2026).
portal_destino() {
  [ -z "${PORTAL:-}" ] || { echo "$PORTAL"; return; }
  # Hay que distinguir tres cosas: que no exista nube, que exista y responda, y que exista pero no se
  # pueda consultar (el estado esta cifrado y sin inicializar). En el tercer caso NO se despliega el
  # portal de contingencia en ctl01, que solo tiene 1 GB y ya carga correo, DNS, Gatus y respaldo.
  [ -s "$RAIZ/aprovisionamiento/nube/terraform.tfstate" ] || { echo lab; return; }
  local ip; ip=$( (cd "$RAIZ/aprovisionamiento/nube" && tofu output -raw ip_publica 2>/dev/null) )
  [ -n "$ip" ] || { echo omitir; return; }   # hay nube, pero no se puede leer su estado
  if timeout 5 bash -c ": >/dev/tcp/$ip/443" 2>/dev/null; then echo nube; else echo omitir; fi
}

capa_servicios() {
  [ "$SERVICIOS" = 1 ] || { info "redespliegue de servicios omitido (SERVICIOS=0)"; return 0; }
  paso "Capa 3: servicios dentro de las invitadas (make servicios)"
  PORTAL_USAR=$(portal_destino)
  info "portal: $PORTAL_USAR$([ "$PORTAL_USAR" = omitir ] && echo " (la VM de Azure no responde: desasignada)")"
  info "idempotente: repetirlo deja 'cambios=0'; es lo que recupera un contenedor caido"
  simulado && { info "[simulado] CONFIRMO=1 make -C $RAIZ servicios"; return 0; }
  local t=$SECONDS
  if CONFIRMO=1 PORTAL=$PORTAL_USAR make -C "$RAIZ" servicios >"$LOGS/servicios.log" 2>&1; then ok "make servicios en $(( SECONDS - t )) s"
  else falla "make servicios (bitacora $LOGS/servicios.log)"; tail -6 "$LOGS/servicios.log" | sed 's/^/        /'; return 1; fi
}

capa_validar() {
  [ "$VALIDAR" = 1 ] || { info "validacion omitida (VALIDAR=0)"; return 0; }
  paso "Capa 4: validacion"
  simulado && { info "[simulado] make -C $RAIZ validar && make -C $RAIZ check"; return 0; }
  if PORTAL=${PORTAL_USAR:-$(portal_destino)} make -C "$RAIZ" validar >"$LOGS/validar.log" 2>&1; then
    ok "make validar"
  else
    # Lo que no existe no puede responder: sin hv02 no hay idp01 (Keycloak, Grafana y su OIDC) y con
    # el portal omitido tampoco hay nube. Gatus los vigila igual y 'validar' los cuenta como fallos.
    # Se distinguen de un fallo de verdad en vez de teñir la corrida entera de rojo (defecto 23).
    local ausentes=() reales
    [ "$HV02" != 1 ] && ausentes+=(idp01-grafana idp01-keycloak idp01-keycloak-oidc vm-hq-xal-idp01)
    [ "${PORTAL_USAR:-}" != nube ] && ausentes+=(nube-portal)
    reales=$(grep -oP '^FALLA \K\S+' "$LOGS/validar.log" |
             grep -vxF "$(printf '%s\n' "${ausentes[@]}")" | paste -sd ' ')
    if [ -z "$reales" ] && [ ${#ausentes[@]} -gt 0 ]; then
      aviso "make validar: solo fallan componentes ausentes a proposito (${ausentes[*]})"
    else
      falla "make validar (bitacora $LOGS/validar.log)"
      printf '%s\n' "${reales:-sin FALLA nombradas: revisa la bitacora}" | sed 's/^/        /'
    fi
  fi
  # 'make check' demuestra que el estado de OpenTofu coincide con el codigo: es la prueba de idempotencia.
  make -C "$RAIZ" check >"$LOGS/check.log" 2>&1
  case $? in
    0) ok "make check: sin cambios pendientes (codigo 0)" ;;
    2) falla "make check: hay cambios pendientes"; grep -E "will be|must be" "$LOGS/check.log" | head -5 | sed 's/^/        /' ;;
    *) falla "make check no pudo planificar"; tail -4 "$LOGS/check.log" | sed 's/^/        /' ;;
  esac
}

# ---------------------------------------------------------------- acciones
case ${1:-plan} in
  plan)
    paso "Lo que haria (sin tocar nada)"
    local_faltan=$(faltan_vms)
    [ -n "$local_faltan" ] && info "faltan en VirtualBox: $(echo "$local_faltan" | paste -sd ' ') -> bootstrap.sh ejecutar" \
                           || info "capa 0 completa: solo encender"
    info "1. anfitrion: RAM, KVM y disco"
    info "2. capa 0: crear lo que falte, luego $GW_VM -> $NAS_VM -> $HV1_VM$([ "$HV02" = 1 ] && echo " -> $HV2_VM")"
    info "3. Proxmox: esperar quorum y NFS; make up si faltan invitadas; qm start / ha-manager"
    info "4. esperar a que cada invitada atienda su puerto (desde hv01)"
    info "5. make servicios y make validar + make check"
    info "crear exige CONFIRMO=1; cada capa espera a la anterior"
    ;;
  levantar)
    T0=$SECONDS
    capa_anfitrion   || morir "el anfitrion no esta listo"
    capa_reconstruir || morir "no se pudo completar la capa 0"
    capa_maquinas    || morir "sin las maquinas base no tiene sentido seguir"
    capa_proxmox     || aviso "Proxmox incompleto: los servicios pueden fallar"
    capa_servicios   || aviso "servicios incompletos"
    capa_servicios_atienden
    capa_validar
    info "tiempo total: $(( (SECONDS - T0) / 60 )) min $(( (SECONDS - T0) % 60 )) s"
    resumen_simple
    ;;
  estado)
    paso "Estado (solo lectura)"
    for v in "$GW_VM" "$NAS_VM" "$HV1_VM" "$HV2_VM"; do printf '   %-16s %s\n' "$v" "$(vm_estado "$v" || echo 'no existe')"; done
    comprobar_red 10.10.15.1 "red ADMIN"
    en_hv1 'pvecm status | grep -E "^(Quorate|Total votes)"; qm list; ha-manager status' 2>/dev/null || aviso "hv01 no responde"
    ;;
  apagar)
    [ "${CONFIRMO:-}" = 1 ] || morir "apagar gw01/NAS/hv01 exige CONFIRMO=1 (regla 2)"
    paso "Apagado ordenado (invitadas -> nodo -> NAS -> router), como la bitacora §50"
    # Solo se toca lo que existe: con el laboratorio a medio borrar, 'qm shutdown' de una VM
    # inexistente ensuciaba la salida con errores (defecto encontrado en la prueba del 16-dic).
    vivas=$(en_hv1 'qm list' 2>/dev/null | awk 'NR>1{print $1}')
    for id in "${HA[@]}"; do grep -qw "$id" <<<"$vivas" &&
      { en_hv1 "ha-manager set vm:$id --state stopped" >/dev/null 2>&1 && ok "vm:$id fuera de HA"; }; done
    grep -qw 100 <<<"$vivas" && { en_hv1 'qm shutdown 100 --timeout 150' >/dev/null 2>&1 && ok "ctl01 apagada"; }
    # hv02 primero: es el nodo secundario y el quorum debe quedar en manos de hv01 + QDevice.
    # Antes se quedaba encendida para siempre, consumiendo 4,6 GB (defecto del 16-dic-2026).
    if [ "$(vm_estado "$HV2_VM")" = running ]; then
      ssh_lab "root@$HV2_IP" 'shutdown -h now' >/dev/null 2>&1
      ok "apagado de hv02 solicitado"
    fi
    [ -n "$(vm_estado "$HV1_VM")" ] && { en_hv1 'shutdown -h now' >/dev/null 2>&1; ok "apagado de hv01 solicitado"; }
    if [ -n "$(vm_estado "$NAS_VM")" ]; then
      # El apagado corta la sesion SSH, asi que el codigo de salida no dice nada: se informa igual.
      en_nas 'sudo -n sync && sudo -n systemctl poweroff --no-block' >/dev/null 2>&1 || true
      ok "apagado del NAS solicitado (RAID sincronizado)"
    fi
    if [ -n "$(vm_estado "$GW_VM")" ] && ! simulado; then
      sleep 60; VBoxManage controlvm "$GW_VM" acpipowerbutton >/dev/null 2>&1 && ok "boton ACPI de gw01"
    fi
    info "la nube, si estaba, se desasigna aparte: az vm deallocate -g RAIZ-E01-NUBE-RG -n raiz-e01-nube-app01"
    ;;
  *) sed -n '2,17p' "$0"; exit 2 ;;
esac
