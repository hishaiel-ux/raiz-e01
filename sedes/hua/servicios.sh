# shellcheck shell=bash
# shellcheck disable=SC2016  # comandos que se expanden en srv01
# Servicios de Huatusco (los carga sedes/comun/sede.sh). srv01 es el "espejo" de las otras sedes:
#   - DNS secundario: copia de las zonas del primario (mail01 de Coatepec)
#   - Grafana con inicio de sesion por Keycloak (en la nube)
#   - destino de la segunda copia de los respaldos del NAS (la envia el NAS: sedes/xal/enlaces.sh)
#   - replica LDAP de solo lectura (la configura el responsable de Xalapa: sedes/xal/enlaces.sh ldap-replica)
SRV_IP=$RED.10
PRIMARIO_DNS=10.10.17.10

servicios_desplegar() {
  paso "DNS secundario en $(nombre_vm srv01)"
  # Las zonas son publicas (registros DNS). Si el primario aun no responde, se omite sin error.
  if en_ip "$PRIMARIO_DNS" 'test -d /opt/raiz/correo/coredns' 2>/dev/null; then
    en_ip "$PRIMARIO_DNS" 'sudo -n tar -C /opt/raiz/correo/coredns -cf - $(cd /opt/raiz/correo/coredns && ls *.zone)' \
      | en_vm srv01 'umask 022; rm -rf /tmp/raiz-zonas; mkdir /tmp/raiz-zonas; tar -C /tmp/raiz-zonas -xf -'
    local tmp; tmp=$(en_vm srv01 mktemp -d)
    en_vm srv01 "cat > $tmp/compose.yaml" < "$RAIZ/contenedores/dns/compose.yaml"
    script_en "$SRV_IP" "$RAIZ/configuracion/dns/secundario.sh" ORIGEN="$tmp" ZONAS=/tmp/raiz-zonas DNS_IP="$SRV_IP"
    en_vm srv01 "rm -rf $tmp /tmp/raiz-zonas"
  else
    echo "AVISO el primario $PRIMARIO_DNS no responde (ruta? sedes/hua/sede.sh ruta; Coatepec encendido?): DNS secundario pendiente"
  fi

  paso "Grafana en $(nombre_vm srv01) (SSO con Keycloak de la nube)"
  if [ -n "${KC_PUBLICO:-}" ]; then
    local t2; t2=$(en_vm srv01 mktemp -d)
    en_vm srv01 "cat > $t2/compose.yaml" < "$RAIZ/contenedores/grafana/compose.yaml"
    script_en "$SRV_IP" "$RAIZ/configuracion/grafana/remoto.sh" ORIGEN="$t2" GRAFANA_IP="$SRV_IP" KC_PUBLICO="$KC_PUBLICO"
    en_vm srv01 "rm -rf $t2"
  else
    echo "AVISO falta KC_PUBLICO en sedes/nube/hub.conf: Grafana pendiente"
  fi

  paso "destino de la copia de respaldos en $(nombre_vm srv01)"
  script_en "$SRV_IP" "$RAIZ/configuracion/almacenamiento/replica-respaldos.sh" PASO=preparar
  en_vm srv01 'free -m | sed -n 2p'
}

servicios_validar() {
  paso "servicios de srv01"
  # shellcheck disable=SC2016
  en_vm srv01 'f=0; p() { if eval "$2" >/dev/null 2>&1; then echo "OK    $1"; else echo "FALLA $1"; f=$((f+1)); fi; }
    p "DNS secundario: mail.lab.litoralcafe.mx" "dig +short @'"$SRV_IP"' mail.lab.litoralcafe.mx | grep -q ."
    p "DNS secundario: zona interna" "dig +short @'"$SRV_IP"' hq-xal-gw01.int.litoralcafe.mx | grep -q 10.10.1.1"
    p "Grafana responde" "curl -fsS http://'"$SRV_IP"':3000/api/health"
    p "replica LDAP: escucha en 636" "timeout 3 bash -c \"</dev/tcp/'"$SRV_IP"'/636\""
    p "replica LDAP: tiene las 6 personas" "[ \$(sudo -n ldapsearch -Q -LLL -Y EXTERNAL -H ldapi:/// -b ou=personas,dc=litoralcafe,dc=mx \"(uid=*)\" dn | grep -c ^dn:) = 6 ]"
    p "copia de respaldos recibida" "sudo -n find /srv/replica -type f -mmin -1500 | grep -q ."
    echo "fallos=$f"; [ $f -eq 0 ]'
}
