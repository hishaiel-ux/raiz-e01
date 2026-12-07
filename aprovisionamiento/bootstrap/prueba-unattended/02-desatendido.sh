#!/usr/bin/env bash
# La contrasena llega por stdin: no aparece en argumentos ni en este archivo.
set -euo pipefail
set +x
: "${PRUEBA_GW_PASS:?exporta PRUEBA_GW_PASS en esta terminal}"
VM=prueba-gw
printf '%s' "$PRUEBA_GW_PASS" | VBoxManage unattended install "$VM" \
  --iso="$HOME/isos/debian-13.8.0-amd64-netinst.iso" \
  --user=usuario1 --user-password-file=stdin \
  --hostname=prueba-gw.int.litoralcafe.mx \
  --locale=en_US --country=MX --time-zone=America/Mexico_City \
  --no-install-additions \
  --package-selection-adjustment=minimal \
  --post-install-command="chroot /target touch /etc/raiz-postinstall-ok" \
  --start-vm=none 2>&1 | sed -E 's/(password[[:space:]]*=).*/\1 [oculta]/'
BASE="$(VBoxManage list systemproperties | sed -n 's/^Default machine folder: *//p')"
find "$BASE/$VM" -maxdepth 1 -name 'Unattended-*' -exec chmod 600 {} +
echo "Configuracion lista. La VM sigue apagada."
