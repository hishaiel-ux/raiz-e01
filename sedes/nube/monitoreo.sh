#!/usr/bin/env bash
# Monitoreo de la arquitectura distribuida: Gatus en la nube (hub), con alertas por el correo de Coatepec.
# Uso: sedes/nube/monitoreo.sh generar | desplegar (CONFIRMO=1) | validar | tablero
# Reutiliza las funciones de configuracion/monitoreo/monitoreo.sh con otro inventario (sedes/nube/inventario.tsv).
set -euo pipefail
SEDES=$(cd "$(dirname "$0")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
NUBE=$RAIZ/aprovisionamiento/nube
SECRETS=${SECRETS:-$HOME/.raiz_secrets.env}
# shellcheck disable=SC1090
[ ! -f "$SECRETS" ] || . "$SECRETS"
# El tablero escucha en todas las IP de la VM en el 8081: el NSG solo abre 80/443/51820/22, asi que solo se ve
# por el tunel (http://10.20.1.10:8081 o http://10.20.15.1:8081). 8080 es de Keycloak.
export RAIZ_IP=10.20.1.10 WEB_IP=0.0.0.0 PUERTO=8081 SMTP_HOST=10.10.17.10 SIN_VMS=1 INVENTARIO=$SEDES/nube/inventario.tsv
# shellcheck source=/dev/null
. "$RAIZ/configuracion/monitoreo/monitoreo.sh"
morir() { echo "ERROR: $*" >&2; exit 1; }
salida() { (cd "$NUBE" && tofu output -raw "$1" 2>/dev/null); }
IP=$(salida ip_publica) || morir "no hay nube desplegada"
FQDN=$(salida fqdn)
S=(-o BatchMode=yes -o ConnectTimeout=10)
en() { ssh "${S[@]}" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_nube" "raizadmin@$IP" "$@"; }
# El correo vive en Coatepec: se llega saltando por ctl01 (Xalapa) y el tunel. La llave del responsable debe
# estar en sedes/llaves (las VMs de las sedes la autorizan al crearse).
en_mail() { ssh "${S[@]}" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_sedes" \
  -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.17.10 "$@"; }

generar_todo() {
  generar      # inventario + portal (url_portal de tofu output)
  endpoint nube-keycloak-oidc nube "https://$FQDN/sso/realms/litoralcafe/.well-known/openid-configuration"
}

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  local tmp; tmp=$(en mktemp -d)
  en "cat > $tmp/compose.yaml" < "$RAIZ/contenedores/monitoreo/compose.yaml"
  generar_todo | en "cat > $tmp/config.yaml"
  en "grep -q ' $FQDN\$' /etc/hosts || echo '10.20.1.10 $FQDN' | sudo -n tee -a /etc/hosts >/dev/null"
  # La contrasena de la cuenta monitoreo viaja de mail01 a la nube por tuberia, sin mostrarse.
  en_mail 'sudo -n sed -n "s/^monitoreo=//p" /opt/raiz/correo/cuentas.env' | en "sudo -n bash -c '
    set -euo pipefail; B=/opt/raiz/monitoreo; c=0
    install -d -m 755 \$B \$B/config
    p=\$(cat); [ -n \"\$p\" ] || { echo \"ERROR: no llego la contrasena de monitoreo (correo de Coatepec desplegado?)\" >&2; exit 1; }
    umask 077; printf \"SMTP_PASS=%s\n\" \"\$p\" > \$B/smtp.env.nuevo; unset p; umask 022
    if cmp -s \$B/smtp.env.nuevo \$B/smtp.env; then rm \$B/smtp.env.nuevo; else mv \$B/smtp.env.nuevo \$B/smtp.env; c=1; echo \"CAMBIO: smtp.env (no se muestra)\"; fi
    for f in compose.yaml:\$B/compose.yaml config.yaml:\$B/config/config.yaml; do
      cmp -s $tmp/\${f%%:*} \${f#*:} || { install -m 644 $tmp/\${f%%:*} \${f#*:}; c=1; echo \"CAMBIO: \${f#*:}\"; }
    done
    rm -rf $tmp; cd \$B
    if docker compose version >/dev/null 2>&1; then DC=\"docker compose\"; else DC=docker-compose; fi
    if [ \$c = 1 ]; then \$DC up -d --force-recreate; else \$DC up -d; fi
    echo cambios=\$c'"
}

validar() {
  local n e total=0 malas=0 esperadas
  esperadas=$(generar_todo | grep -c '^  - name:')
  while IFS=$'\t' read -r n e; do
    total=$((total+1))
    if [ "$e" = ok ]; then echo "OK    $n"; else echo "FALLA $n ($e)"; malas=$((malas+1)); fi
  done < <(en "curl -fsS http://127.0.0.1:$PUERTO/api/v1/endpoints/statuses" | python3 -c '
import json, sys
for e in json.load(sys.stdin):
    r = e.get("results") or []
    print(e["name"] + "\t" + ("sin datos" if not r else ("ok" if r[-1]["success"] else "falla")))')
  [ "$total" = "$esperadas" ] || { echo "FALLA se esperaban $esperadas comprobaciones y hay $total"; malas=$((malas+1)); }
  echo "fallos=$malas"
  [ "$malas" -eq 0 ]
}

case ${1:-} in
  generar) generar_todo ;;
  desplegar|validar) "$1" ;;
  tablero) echo "ssh -N -L $PUERTO:127.0.0.1:$PUERTO raizadmin@$IP   y abre http://127.0.0.1:$PUERTO"
           echo "(desde una sede con 'sede.sh ruta': http://10.20.1.10:$PUERTO)" ;;
  *) sed -n '3,4p' "$0" >&2; exit 2 ;;
esac
