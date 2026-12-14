#!/usr/bin/env bash
# Xalapa (equipo del responsable): pasa el laboratorio de "todo en un equipo" a la arquitectura distribuida.
# shellcheck disable=SC2016,SC2029,SC2015  # comandos que se expanden en la VM remota; A && B || C con echo
# Uso: sedes/xal/migrar.sh plan            solo lectura: que cambiaria y en que orden
#      sedes/xal/migrar.sh <paso>          CONFIRMO=1; pasos en orden:
#        perfil   RAIZ_MODO=distribuido y TF_VAR_deshabilitar en ~/.config/raiz/equipo.env
#        idp01    quita idp01 (102) de HA y la detiene (Keycloak pasa a la nube; los datos siguen en el disco)
#        nas      IP de clientes del NAS 10.10.17.12 -> 10.10.1.12 y Samba/ctl01 a la nueva IP
#        gw01     gw01 deja las VLAN de las otras sedes (17/33/49 y 18/34/50): las sirven sus propios routers
#        ctl01    detiene en ctl01 el correo y Gatus (se mudan a Coatepec y a la nube; datos intactos) y deja
#                 ctl01 como DNS secundario (copia de Coatepec por AXFR)
#        hv02     apaga hv02 (CONFIRMO_HV02=1): libera 4,6 GB; el clúster sigue con quorum (hv01 + QDevice)
#      sedes/xal/migrar.sh todo           perfil idp01 nas gw01 ctl01 (hv02 aparte, por ser apagar un nodo)
# Reversible: 'RAIZ_MODO=' en equipo.env y volver a correr gw01.sh configurar, nas01 (interfaces.antes-distribuido)
# y 'make servicios'. Ninguna accion destruye discos ni VMs.
set -euo pipefail
SEDES=$(cd "$(dirname "$0")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
PERFIL=$HOME/.config/raiz/equipo.env
S=(-o BatchMode=yes -o ConnectTimeout=10)
morir() { echo "ERROR: $*" >&2; exit 1; }
confirmar() { [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 (cambia red o servicios; ver: $0 plan)"; }
en_nas() { ssh "${S[@]}" usuario1@10.10.15.12 "$@"; }
en_ctl() { ssh "${S[@]}" -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }
en_pve() { ssh "${S[@]}" "root@$1" "${@:2}"; }

plan() {
  cat <<EOF
Orden y efecto (nada se borra):
  1. perfil  -> $PERFIL: export RAIZ_MODO=distribuido, export TF_VAR_deshabilitar='["hq-xal-idp01"]'
  2. idp01   -> ha-manager remove vm:102; qm stop 102  (OpenTofu la destruira en el proximo 'make up': confirmalo entonces)
  3. nas     -> NAS: 10.10.1.12/24 via 10.10.1.1 (en caliente; gestion 10.10.15.12 intacta); Samba y respaldo de ctl01 a la IP nueva
  4. gw01    -> sin VLAN 17/33/49/18/34/50 (cambia /etc/network/interfaces de gw01)
  5. ctl01   -> docker compose down de correo y monitoreo en ctl01 (compose.yaml -> compose.yaml.distribuido);
                DNS secundario en 10.10.1.20 (enlaces.sh dns-xalapa)
  6. hv02    -> poweroff de hv02 (CONFIRMO_HV02=1)
Despues: make nube-up (crea el hub y Keycloak en la nube), git push de sedes/nube/hub.conf, y cuando las sedes
esten arriba: sedes/xal/enlaces.sh todo.
Estado actual:
EOF
  grep -E 'RAIZ_MODO|TF_VAR_deshabilitar' "$PERFIL" 2>/dev/null | sed 's/^/  perfil: /' || echo "  perfil: sin RAIZ_MODO"
  en_nas 'ip -4 -o addr | awk "{print \"  NAS: \" \$2, \$4}" | grep -E "10\.10\.(1|17)\."' 2>/dev/null || echo "  NAS: sin acceso"
  ssh "${S[@]}" -p 2201 usuario1@127.0.0.1 'ip -br link | awk "{print \"  gw01: \" \$1}" | grep -E "\.[0-9]+@"' 2>/dev/null || echo "  gw01: sin acceso"
  en_pve 10.10.15.10 'ha-manager status | grep vm: | sed "s/^/  HA: /"' 2>/dev/null || true
  free -m | awk 'NR==2 {print "  anfitrion: " $7 " MB disponibles"}'
}

perfil() {
  confirmar
  install -d -m 700 "$(dirname "$PERFIL")"; touch "$PERFIL"
  grep -q '^export RAIZ_MODO=distribuido' "$PERFIL" || { echo 'export RAIZ_MODO=distribuido   # sedes/LEEME.md' >> "$PERFIL"; echo "CAMBIO RAIZ_MODO=distribuido"; }
  grep -q '^export TF_VAR_deshabilitar=' "$PERFIL" || { echo "export TF_VAR_deshabilitar='[\"hq-xal-idp01\"]'   # Keycloak en la nube" >> "$PERFIL"; echo "CAMBIO TF_VAR_deshabilitar"; }
  echo "OK    perfil: $PERFIL"
}

idp01() {
  confirmar
  en_pve 10.10.15.10 'ha-manager status | grep -q "vm:102 " && { ha-manager remove vm:102; echo "CAMBIO idp01 fuera de HA"; } || echo "OK    idp01 ya fuera de HA"'
  local nodo; nodo=$(en_pve 10.10.15.10 "pvesh get /cluster/resources --type vm --output-format json" \
    | python3 -c 'import json,sys; print(next((r["node"] for r in json.load(sys.stdin) if r.get("vmid")==102), ""))')
  [ -n "$nodo" ] || { echo "OK    idp01 no existe"; return 0; }
  en_pve 10.10.15.10 "pvesh create /nodes/$nodo/qemu/102/status/shutdown --timeout 120 >/dev/null 2>&1 || true; sleep 5; pvesh get /nodes/$nodo/qemu/102/status/current --output-format json | grep -q stopped"
  echo "OK    idp01 detenida en $nodo (OpenTofu la quitara con 'make up' por TF_VAR_deshabilitar: revisa el plan)"
}

nas() {
  confirmar
  echo "== red del NAS"
  en_nas 'sudo -n bash -s' < "$SEDES/xal/nas-red.sh"
  echo "== Samba y respaldo de ctl01 con la IP nueva"
  RAIZ_MODO=distribuido CONFIRMO=1 "$RAIZ/configuracion/almacenamiento/compartido.sh" desplegar
}

gw01() {
  confirmar
  RAIZ_MODO=distribuido VM=hq-xal-gw01 SSH_PORT=2201 "$RAIZ/aprovisionamiento/bootstrap/gw01/gw01.sh" configurar
}

ctl01() {
  confirmar
  # shellcheck disable=SC2016  # se expande en ctl01
  en_ctl 'for b in /opt/raiz/correo /opt/raiz/monitoreo; do
      [ -f $b/compose.yaml ] || { echo "OK    $b ya detenido"; continue; }
      cd $b; if docker compose version >/dev/null 2>&1; then DC="docker compose"; else DC=docker-compose; fi
      sudo -n $DC down && sudo -n mv compose.yaml compose.yaml.distribuido && echo "CAMBIO $b detenido (compose.yaml.distribuido)"
    done; free -m | sed -n 2p'
  # Sin hueco de DNS: 10.10.1.20 sigue respondiendo (int. y externo al momento; lab. cuando Coatepec este arriba).
  CONFIRMO=1 "$SEDES/xal/enlaces.sh" dns-xalapa
}

hv02() {
  confirmar
  [ "${CONFIRMO_HV02:-}" = 1 ] || morir "apagar un nodo del clúster requiere tambien CONFIRMO_HV02=1"
  en_pve 10.10.15.10 'pvecm status | grep -E "Quorate|Total votes"'
  en_pve 10.10.15.11 'qm list | awk "NR>1 && \$3==\"running\" {print}"' | grep . && morir "hv02 aun tiene VMs encendidas (paso idp01)" || true
  en_pve 10.10.15.11 'poweroff' || true
  echo "OK    hv02 apagandose; quedan hv01 + QDevice (2 de 3 votos). VBoxManage list runningvms para confirmar"
}

case ${1:-plan} in
  plan) plan ;;
  perfil|idp01|nas|gw01|ctl01|hv02) "$1" ;;
  todo) perfil; idp01; nas; gw01; ctl01; echo; echo "Listo. hv02 aparte: CONFIRMO=1 CONFIRMO_HV02=1 $0 hv02" ;;
  *) sed -n '2,14p' "$0" >&2; exit 2 ;;
esac
