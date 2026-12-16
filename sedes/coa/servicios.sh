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
  # Igual con la clave DKIM: si se regenera, los secundarios (ctl01 y Huatusco) tardan hasta 2 h en
  # copiar la zona nueva y mientras tanto el correo firmado falla la verificacion para quien los use.
  # Conservandola, recrear mail01 no cambia la zona y no hay nada que propagar.
  local dkim_remoto=/opt/raiz/correo/dms/config/opendkim/keys/lab.litoralcafe.mx/raiz2026.private
  # Cada entrada: respaldo en el anfitrion -> ruta en mail01 y modo de su directorio (como lo deja remoto.sh).
  local -A guardado=( [$CFG/$SEDE-correo-cuentas.env]="/opt/raiz/correo/cuentas.env 755"
                      [$CFG/$SEDE-correo-dkim.key]="$dkim_remoto 700" )
  local respaldo remoto modo
  for respaldo in "${!guardado[@]}"; do
    read -r remoto modo <<<"${guardado[$respaldo]}"
    [ -s "$respaldo" ] || continue
    en_vm mail01 "sudo -n install -d -m $modo '$(dirname "$remoto")' &&
      sudo -n tee '$remoto' >/dev/null && sudo -n chmod 600 '$remoto'" < "$respaldo"
    echo "OK    $(basename "$remoto") restaurado desde $respaldo (no se muestra)"
  done
  local tmp; tmp=$(en_vm mail01 mktemp -d)
  tar -C "$RAIZ/contenedores/correo" -cf - compose.yaml mail.conf int.litoralcafe.mx.zone | en_vm mail01 "tar -C $tmp -xf -"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/remoto.sh" ORIGEN="$tmp" RAIZ_IP="$CORREO_IP" TRANSFERIR=1
  en_vm mail01 "rm -rf $tmp; free -m | sed -n 2p"
  # Despues del despliegue los dos archivos estan completos: se guardan o se actualizan los respaldos.
  install -d -m 700 "$CFG"
  local nuevo
  for respaldo in "${!guardado[@]}"; do
    read -r remoto modo <<<"${guardado[$respaldo]}"
    nuevo=$respaldo.nuevo
    (umask 077; en_vm mail01 "sudo -n cat '$remoto'" > "$nuevo") || true
    if [ ! -s "$nuevo" ]; then
      rm -f "$nuevo"; echo "AVISO no se pudo leer $(basename "$remoto"): no se toca el respaldo"
    elif cmp -s "$nuevo" "$respaldo"; then
      rm -f "$nuevo"; echo "OK    respaldo de $(basename "$remoto") al dia"
    else
      mv "$nuevo" "$respaldo"; chmod 600 "$respaldo"
      echo "CAMBIO respaldo de $(basename "$remoto") en $respaldo (600; no va a Git)"
    fi
  done
}

servicios_validar() {
  paso "correo (13 pruebas)"
  script_en "$CORREO_IP" "$RAIZ/configuracion/correo/validar-remoto.sh" RAIZ_IP="$CORREO_IP"
}
