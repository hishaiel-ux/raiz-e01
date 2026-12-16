# shellcheck shell=bash
# shellcheck disable=SC2034  # variables que usa sede.sh
# Servicios de Coatepec (los carga sedes/comun/sede.sh). mail01: correo SPF/DKIM/DMARC + DNS primario
# (CoreDNS con lab.litoralcafe.mx e int.litoralcafe.mx). Reutiliza los scripts que ya corrian en ctl01.
CORREO_IP=$RED.10

servicios_desplegar() {
  paso "correo y DNS en $(nombre_vm mail01) ($CORREO_IP)"
  # Las contrasenas del correo viven en /opt/raiz/correo/cuentas.env, DENTRO de mail01: si la VM se
  # recrea, remoto.sh genera otras nuevas y la credencial que Gatus guardo en la nube deja de servir
  # (y falla en silencio: solo se nota cuando toca mandar una alerta). Mismo patron que la llave de
  # WireGuard en sedes/comun/sede.sh: respaldo en el anfitrion, 600 y fuera de Git. Con el archivo
  # puesto, remoto.sh conserva cada contrasena existente (solo crea las cuentas que falten).
  local respaldo=$CFG/$SEDE-correo-cuentas.env
  if [ -s "$respaldo" ]; then
    en_vm mail01 'sudo -n install -d -m 755 /opt/raiz/correo &&
      sudo -n tee /opt/raiz/correo/cuentas.env >/dev/null &&
      sudo -n chmod 600 /opt/raiz/correo/cuentas.env' < "$respaldo"
    echo "OK    contrasenas del correo restauradas desde $respaldo (no se muestran)"
  fi
  local tmp; tmp=$(en_vm mail01 mktemp -d)
  tar -C "$RAIZ/contenedores/correo" -cf - compose.yaml mail.conf int.litoralcafe.mx.zone | en_vm mail01 "tar -C $tmp -xf -"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/remoto.sh" ORIGEN="$tmp" RAIZ_IP="$CORREO_IP" TRANSFERIR=1
  en_vm mail01 "rm -rf $tmp; free -m | sed -n 2p"
  # Despues del despliegue el archivo ya tiene todas las cuentas: se guarda o se actualiza el respaldo.
  install -d -m 700 "$CFG"
  local nuevo=$respaldo.nuevo
  (umask 077; en_vm mail01 'sudo -n cat /opt/raiz/correo/cuentas.env' > "$nuevo")
  if [ ! -s "$nuevo" ]; then
    rm -f "$nuevo"; echo "AVISO no se pudo leer cuentas.env: no hay respaldo nuevo"
  elif cmp -s "$nuevo" "$respaldo"; then
    rm -f "$nuevo"; echo "OK    respaldo de las contrasenas del correo al dia"
  else
    mv "$nuevo" "$respaldo"; chmod 600 "$respaldo"
    echo "CAMBIO respaldo de las contrasenas del correo en $respaldo (600; no va a Git)"
  fi
}

servicios_validar() {
  paso "correo (13 pruebas)"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/validar-remoto.sh" RAIZ_IP="$CORREO_IP"
}
