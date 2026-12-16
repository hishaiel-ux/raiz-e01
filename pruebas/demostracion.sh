#!/usr/bin/env bash
# Comprobacion previa a la defensa: dice en una pantalla si el laboratorio esta listo para demostrar.
# Solo lectura: no despliega, no destruye, no envia correos. Correr 10-15 min antes de empezar.
# Uso: pruebas/demostracion.sh [rapido]    ('rapido' omite 'make check', que tarda ~25 s)
# Lo que NO puede comprobar: el equipo de los companeros. Al final lista lo que depende de ellos.
set -uo pipefail
RAIZ=$(cd "$(dirname "$0")/.." && pwd)
cd "$RAIZ" || exit 1
NUBE=$RAIZ/aprovisionamiento/nube
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
# shellcheck disable=SC1090
[ ! -f "$SECRETS" ] || . "$SECRETS"
# shellcheck disable=SC1091
[ ! -f "$HOME/.config/raiz/equipo.env" ] || . "$HOME/.config/raiz/equipo.env"

S=(-n -o BatchMode=yes -o ConnectTimeout=6)
KH_NUBE=$HOME/.ssh/known_hosts_raiz_nube
pve()  { ssh "${S[@]}" "root@$1" "${@:2}" 2>/dev/null; }
nas()  { ssh "${S[@]}" usuario1@10.10.1.12 "$@" 2>/dev/null || ssh "${S[@]}" usuario1@10.10.15.12 "$@" 2>/dev/null; }
nube() { ssh "${S[@]}" -o UserKnownHostsFile="$KH_NUBE" "raizadmin@$IP_NUBE" "$@" 2>/dev/null; }

bien=0; avisos=0; mal=0
ok()    { printf '  \033[32mOK\033[0m    %-34s %s\n' "$1" "${2:-}"; bien=$((bien+1)); }
aviso() { printf '  \033[33mAVISO\033[0m %-34s %s\n' "$1" "${2:-}"; avisos=$((avisos+1)); }
falla() { printf '  \033[31mFALLA\033[0m %-34s %s\n' "$1" "${2:-}"; mal=$((mal+1)); }
titulo(){ printf '\n== %s\n' "$1"; }

echo "Comprobacion previa a la demostracion - $(date '+%d-%m-%Y %H:%M')"
echo "Modo: ${RAIZ_MODO:-un solo equipo}"

# ---------------------------------------------------------------- anfitrion
titulo "Anfitrion"
libre=$(free -m | awk '/^Mem:/{print $7}')
[ "$libre" -ge 1200 ] && ok "RAM disponible" "$libre MB" \
  || aviso "RAM disponible" "$libre MB (poco margen: cierra el navegador antes de empezar)"
vms=$(VBoxManage list runningvms 2>/dev/null | cut -d'"' -f2 | paste -sd ' ')
[ -n "$vms" ] && ok "VMs de VirtualBox" "$vms" || falla "VMs de VirtualBox" "ninguna encendida"
# La red ADMIN se busca por su IP, no por nombre: VirtualBox renumera las vboxnetN entre reinstalaciones
# (hoy es vboxnet2, antes vboxnet0) y la regla 8 del proyecto prohibe fijarlas. La TRUNK no lleva IP, asi
# que su salud se demuestra abajo: si el clúster y las VMs responden, el trunk funciona.
admin=$(ip -br -4 a | awk '$3 ~ /^10\.10\.15\.1\// {print $1; exit}')
if [ -z "$admin" ]; then
  falla "Red ADMIN (10.10.15.1/24)" "ninguna interfaz la tiene: enciende una VM o revisa VirtualBox"
else
  est=$(ip -br a show "$admin" | awk '{print $2}')
  [ "$est" = UP ] && ok "Red ADMIN" "$admin UP" \
    || falla "Red ADMIN" "$admin $est (sudo ip link set $admin up)"
fi

# ---------------------------------------------------------------- proxmox
titulo "Proxmox (hv01)"
votos=$(pve 10.10.15.10 'pvecm status' | awk -F': *' '/^Total votes:/{print $2}')
[ "${votos:-0}" -ge 2 ] && ok "Votos del clúster" "$votos" || falla "Votos del clúster" "${votos:-sin respuesta}"
nfs=$(pve 10.10.15.10 'pvesm status --storage nfs-proxmox-shared' | awk 'NR==2{print $3}')
[ "$nfs" = active ] && ok "Almacenamiento NFS" "active" || falla "Almacenamiento NFS" "${nfs:-sin respuesta}"
corriendo=$(pve 10.10.15.10 'qm list' | awk 'NR>1 && $3=="running"{printf "%s ", $1}')
[ -n "$corriendo" ] && ok "VMs en marcha" "$corriendo" || falla "VMs en marcha" "ninguna"
ha=$(pve 10.10.15.10 'ha-manager status' | sed -n 's/^service \(vm:[0-9]*\).*(\(.*\))/\1=\2/p' | paste -sd ' ')
[ -n "$ha" ] && ok "HA" "$ha" || aviso "HA" "sin servicios en HA"

# ---------------------------------------------------------------- NAS
titulo "NAS"
raid=$(nas "grep -A1 '^md' /proc/mdstat | grep -o '\[[U_]*\]'")
[ "$raid" = "[UU]" ] && ok "RAID1" "$raid" || falla "RAID1" "${raid:-sin respuesta} (se espera [UU])"
serv=$(nas 'systemctl is-active nfs-server smbd corosync-qnetd' | paste -sd ' ')
case $serv in *inactive*|*failed*|"") falla "Servicios del NAS" "${serv:-sin respuesta}" ;;
  *) ok "Servicios del NAS" "$serv" ;; esac
resp=$(nas 'sudo -n find /srv/storage/respaldos -name "*.gz" | wc -l')
[ "${resp:-0}" -gt 0 ] && ok "Respaldos guardados" "$resp archivos" || falla "Respaldos guardados" "ninguno"

# ---------------------------------------------------------------- nube
titulo "Nube (Azure)"
IP_NUBE=$( (cd "$NUBE" && tofu output -raw ip_publica 2>/dev/null) )
FQDN=$( (cd "$NUBE" && tofu output -raw fqdn 2>/dev/null) )
if [ -z "$IP_NUBE" ]; then
  falla "Nube desplegada" "sin estado de OpenTofu (make nube-up)"
else
  ok "Nube desplegada" "$IP_NUBE"
  cont=$(nube 'sudo docker ps --format "{{.Names}}" | wc -l')
  [ "${cont:-0}" -ge 6 ] && ok "Contenedores" "$cont en marcha" || falla "Contenedores" "${cont:-0} (se esperan 6)"
  salud=$(curl -s --max-time 10 "https://$FQDN/salud" 2>/dev/null)
  case $salud in *'"estado":"ok"'*) ok "Portal /salud" "$salud" ;;
    *) falla "Portal /salud" "${salud:-sin respuesta}" ;; esac
  codigo=$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "https://$FQDN/sso/realms/litoralcafe/.well-known/openid-configuration" 2>/dev/null)
  [ "$codigo" = 200 ] && ok "Keycloak /sso" "HTTP 200" || falla "Keycloak /sso" "HTTP ${codigo:-sin respuesta}"
fi

# ---------------------------------------------------------------- tuneles
titulo "Tuneles de las sedes (handshake con el hub)"
if [ -n "${IP_NUBE:-}" ]; then
  # Cada par del hub es una sede; el /20 identifica cual.
  nube 'sudo wg show wg-lab' | awk '
    /allowed ips:/ { red=$NF }
    /latest handshake:/ { sub(/^[ \t]*latest handshake: /,""); print red"|"$0 }' |
  while IFS='|' read -r red cuando; do
    case $red in
      10.10.0.0/20)  sede="Xalapa  " ;; 10.10.16.0/20) sede="Coatepec" ;;
      10.10.32.0/20) sede="Huatusco" ;; 10.10.48.0/20) sede="Cordoba " ;; *) sede="$red" ;;
    esac
    case $cuando in
      *hour*|*day*|*"minutes"*) printf '  \033[33mAVISO\033[0m %-34s %s\n' "Sede $sede" "handshake $cuando (equipo apagado?)" ;;
      *) printf '  \033[32mOK\033[0m    %-34s %s\n' "Sede $sede" "handshake $cuando" ;;
    esac
  done
else
  aviso "Tuneles" "no se pueden comprobar sin la nube"
fi

# ---------------------------------------------------------------- monitoreo
titulo "Tablero (Gatus en la nube)"
if [ -n "${IP_NUBE:-}" ]; then
  nube 'curl -fsS --max-time 8 http://127.0.0.1:8081/api/v1/endpoints/statuses' | python3 -c '
import json,sys
try: d=json.load(sys.stdin)
except Exception: print("  \033[31mFALLA\033[0m Gatus no respondio"); sys.exit(1)
mal=[e["name"] for e in d if not (e.get("results") and e["results"][-1]["success"])]
verde=len(d)-len(mal)
color="32" if not mal else ("33" if verde >= len(d)-4 else "31")
print("  \033[%sm%s\033[0m %-34s %d/%d en verde" % (color, "OK   " if not mal else "AVISO", "Comprobaciones", verde, len(d)))
if mal: print("        fallan: " + ", ".join(mal))' || falla "Gatus" "sin respuesta"
fi

# ---------------------------------------------------------------- codigo
titulo "Codigo e infraestructura como codigo"
sucio=$(git status --porcelain | wc -l)
[ "$sucio" -eq 0 ] && ok "Arbol de Git" "limpio" || aviso "Arbol de Git" "$sucio archivos sin confirmar"
git fetch -q origin main 2>/dev/null
detras=$(git rev-list --count HEAD..origin/main 2>/dev/null)
adelante=$(git rev-list --count origin/main..HEAD 2>/dev/null)
if [ "${detras:-0}" = 0 ] && [ "${adelante:-0}" = 0 ]; then ok "Rama main" "al dia con origin"
else aviso "Rama main" "${adelante:-?} sin empujar, ${detras:-?} sin traer (make sedes-al-dia)"; fi
if [ "${1:-}" = rapido ]; then
  aviso "make check" "omitido (modo rapido)"
else
  if make check >/tmp/demo-check.$$ 2>&1; then ok "make check" "$(grep -c 'No changes' /tmp/demo-check.$$ >/dev/null && echo 'No changes, codigo 0')"
  else falla "make check" "$(tail -2 /tmp/demo-check.$$ | tr -d '\033' | tr '\n' ' ')"; fi
  rm -f /tmp/demo-check.$$
fi

# ---------------------------------------------------------------- resumen
titulo "Resumen"
printf '  %d bien, %d avisos, %d fallas\n' "$bien" "$avisos" "$mal"
if [ "$mal" -gt 0 ]; then
  echo "  NO LISTO: resuelve las fallas antes de empezar (docs/demostracion.md, seccion 'Si algo falla')."
elif [ "$avisos" -gt 0 ]; then
  echo "  LISTO CON AVISOS: casi todo son equipos de companeros apagados. Revisa la lista de abajo."
else
  echo "  LISTO."
fi

cat <<'FIN'

== Depende de otras personas (no se puede comprobar desde aqui)
  - Coatepec (Daniel): 'sede.sh coa validar' = 13/13 para el correo y el DNS primario.
  - Huatusco (Jacob):  replica LDAP en 636 y Grafana en 3000.
  - Cordoba (Alexander): 'sede.ps1 validar'; sin su equipo, 4 comprobaciones de Gatus quedan en rojo.
  Avisales con una hora de antelacion: sus VMs tardan en arrancar.
FIN
