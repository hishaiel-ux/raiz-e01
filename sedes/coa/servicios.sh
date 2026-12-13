# shellcheck shell=bash
# shellcheck disable=SC2034  # variables que usa sede.sh
# Servicios de Coatepec (los carga sedes/comun/sede.sh). mail01: correo SPF/DKIM/DMARC + DNS primario
# (CoreDNS con lab.litoralcafe.mx e int.litoralcafe.mx). Reutiliza los scripts que ya corrian en ctl01.
CORREO_IP=$RED.10

servicios_desplegar() {
  paso "correo y DNS en $(nombre_vm mail01) ($CORREO_IP)"
  local tmp; tmp=$(en_vm mail01 mktemp -d)
  tar -C "$RAIZ/contenedores/correo" -cf - compose.yaml mail.conf int.litoralcafe.mx.zone | en_vm mail01 "tar -C $tmp -xf -"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/remoto.sh" ORIGEN="$tmp" RAIZ_IP="$CORREO_IP" TRANSFERIR=1
  en_vm mail01 "rm -rf $tmp; free -m | sed -n 2p"
}

servicios_validar() {
  paso "correo (13 pruebas)"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/validar-remoto.sh" RAIZ_IP="$CORREO_IP"
}
