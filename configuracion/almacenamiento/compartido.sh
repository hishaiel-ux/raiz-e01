#!/usr/bin/env bash
# Recurso compartido del NAS (SMB por sede con permisos por area) y respaldo automatico de ctl01.
# Uso: compartido.sh desplegar   NAS (Samba) + cliente ctl01 (smbclient, respaldo diario) - CONFIRMO=1
#      compartido.sh validar     matriz de permisos desde ctl01 (cliente Linux, via gw01) - solo prueba
#      compartido.sh respaldo    respalda ahora y restaura en una carpeta temporal para comprobarlo
#      compartido.sh restaurar   RESTAURA de verdad /opt/raiz de ctl01 desde el ultimo respaldo (CONFIRMO=1)
#      compartido.sh portal-restaurar  devuelve el volcado a la base viva del portal (CONFIRMO=1, VOLCADO=<archivo>)
# Requisito: llave SSH y sudo sin contrasena para usuario1 en el NAS (igual que deja nas01.sh).
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
RAIZ=$(cd "$AQUI/../.." && pwd)
# shellcheck source=../esperar-cloudinit.sh
. "$RAIZ/configuracion/esperar-cloudinit.sh"
NAS_SSH=${NAS_SSH:-usuario1@10.10.15.12}
# shellcheck disable=SC1091
[ ! -f "$HOME/.config/raiz/equipo.env" ] || . "$HOME/.config/raiz/equipo.env"
if [ "${RAIZ_MODO:-}" = distribuido ]; then NAS_IP=${NAS_IP:-10.10.1.12}; SEDE_RED=10.10.1.   # VLAN 1 de Xalapa
else NAS_IP=${NAS_IP:-10.10.17.12}; SEDE_RED=10.10.17.; fi     # el cliente entra por la VLAN de Coatepec, enrutado por gw01
CLIENTE=(-J root@10.10.15.10 raizadmin@10.10.15.20)

morir() { echo "ERROR: $*" >&2; exit 1; }
en_nas() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$NAS_SSH" "$@"; }
en_cliente() { ssh -o BatchMode=yes -o ConnectTimeout=10 "${CLIENTE[@]}" "$@"; }

desplegar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"
  # El NAS no lleva cloud-init (se instala por preseed); el cliente es una invitada y si.
  esperar_cloudinit en_cliente ctl01 || morir "cloud-init de ctl01 sigue corriendo: reintenta en unos minutos"
  en_nas 'sudo -n true' || morir "sin sudo por llave en $NAS_SSH (ver README de almacenamiento)"
  echo "== NAS"
  en_nas "sudo -n env SEDE_RED=$SEDE_RED bash -s" < "$RAIZ/aprovisionamiento/bootstrap/nas01/configurar-samba.sh"
  echo "== cliente ctl01"
  # Credenciales: del NAS al cliente sin pasar por la pantalla (archivos 600 en ambos lados).
  # shellcheck disable=SC2016  # las variables se expanden en ctl01
  en_nas 'sudo -n cat /root/raiz-samba.env' | en_cliente 'sudo -n bash -c "
    set -e; umask 077; install -d -m 700 /root/raiz-smb
    while IFS== read -r u p; do
      [ -n \"\$u\" ] || continue
      printf \"username=%s\npassword=%s\n\" \"\$u\" \"\$p\" > /root/raiz-smb/\$u.cred.nuevo
      cmp -s /root/raiz-smb/\$u.cred.nuevo /root/raiz-smb/\$u.cred && rm /root/raiz-smb/\$u.cred.nuevo \
        || { mv /root/raiz-smb/\$u.cred.nuevo /root/raiz-smb/\$u.cred; echo \"CAMBIO: credencial \$u\"; }
    done
    ln -sf /root/raiz-smb/respaldo.cred /root/raiz-respaldo.cred"'
  en_cliente "sudo -n env NAS=$NAS_IP bash -s" <<REMOTO
set -euo pipefail
dpkg-query -W -f='\${db:Status-Abbrev}' smbclient 2>/dev/null | grep -q '^ii' || {
  apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends smbclient
  echo "CAMBIO: smbclient"; }
cat > /usr/local/sbin/raiz-respaldo.nuevo <<'SCRIPT'
$(cat "$AQUI/raiz-respaldo.sh")
SCRIPT
cmp -s /usr/local/sbin/raiz-respaldo.nuevo /usr/local/sbin/raiz-respaldo && rm /usr/local/sbin/raiz-respaldo.nuevo \
  || { install -m 750 /usr/local/sbin/raiz-respaldo.nuevo /usr/local/sbin/raiz-respaldo; rm /usr/local/sbin/raiz-respaldo.nuevo; echo "CAMBIO: raiz-respaldo"; }
cat > /etc/systemd/system/raiz-respaldo.service.nuevo <<'UNIT'
[Unit]
Description=Respaldo de /opt/raiz en el NAS (proyecto RAIZ)
After=network-online.target
[Service]
Type=oneshot
Environment=NAS=$NAS_IP
ExecStart=/usr/local/sbin/raiz-respaldo respaldar
UNIT
cat > /etc/systemd/system/raiz-respaldo.timer.nuevo <<'UNIT'
[Unit]
Description=Respaldo diario de /opt/raiz en el NAS
[Timer]
OnCalendar=*-*-* 02:30:00
Persistent=true
RandomizedDelaySec=10m
[Install]
WantedBy=timers.target
UNIT
recarga=0
for u in raiz-respaldo.service raiz-respaldo.timer; do
  if cmp -s /etc/systemd/system/\$u.nuevo /etc/systemd/system/\$u; then rm /etc/systemd/system/\$u.nuevo
  else mv /etc/systemd/system/\$u.nuevo /etc/systemd/system/\$u; echo "CAMBIO: \$u"; recarga=1; fi
done
[ \$recarga = 0 ] || systemctl daemon-reload
systemctl enable -q --now raiz-respaldo.timer
systemctl list-timers raiz-respaldo.timer --no-pager | sed -n 2p
REMOTO
}

validar() {
  en_cliente "sudo -n env NAS=$NAS_IP bash -s" <<'REMOTO'
set -uo pipefail
fallos=0
smb() {   # usuario recurso comando -> codigo de salida de smbclient ("nadie" = anonimo)
  if [ "$1" = nadie ]; then smbclient "//$NAS/$2" -N -m SMB3 -c "$3" >/dev/null 2>&1
  else smbclient "//$NAS/$2" -A "/root/raiz-smb/$1.cred" -m SMB3 -c "$3" >/dev/null 2>&1; fi
}
esperado() {   # descripcion resultado_esperado(si|no) usuario recurso comando
  local d=$1 e=$2; shift 2
  if smb "$@"; then r=si; else r=no; fi
  if [ "$r" = "$e" ]; then echo "OK    $d"; else echo "FALLA $d (esperado $e, obtenido $r)"; fallos=$((fallos+1)); fi
}
f=$(mktemp); echo "prueba RAIZ $(date)" > "$f"
esperado "imendoza escribe en coatepec"            si imendoza sedes "cd coatepec; put $f prueba-imendoza.txt; del prueba-imendoza.txt"
esperado "imendoza NO escribe en huatusco"         no imendoza sedes "cd huatusco; put $f intruso.txt"
esperado "preyes escribe en huatusco"              si preyes   sedes "cd huatusco; put $f prueba-preyes.txt; del prueba-preyes.txt"
esperado "turibe escribe en cordoba/evidencias"    si turibe   sedes "cd cordoba/evidencias; put $f lote-prueba.txt"
esperado "calidad lee cordoba/evidencias"          si calidad  sedes "cd cordoba/evidencias; get lote-prueba.txt /dev/null"
esperado "calidad NO escribe en evidencias"        no calidad  sedes "cd cordoba/evidencias; put $f intruso.txt"
esperado "calidad NO lista la raiz de coatepec"    no calidad  sedes "cd coatepec; ls"
esperado "rsolis (TI) escribe en todas las sedes"  si rsolis   sedes "cd xalapa; put $f ti.txt; del ti.txt; cd ../coatepec; put $f ti.txt; del ti.txt"
esperado "rsolis borra la prueba de cordoba"       si rsolis   sedes "cd cordoba/evidencias; del lote-prueba.txt"
esperado "imendoza NO entra a respaldos"           no imendoza respaldos "ls"
esperado "anonimo rechazado"                       no nadie    sedes "ls"
rm -f "$f"
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
REMOTO
}

respaldo() {
  # NAS=$NAS_IP explicito: el temporizador lo recibe de systemd (Environment=), pero una corrida a mano
  # se quedaria con el valor por defecto del script, que es la IP de antes del modo distribuido.
  en_cliente "sudo -n env NAS=$NAS_IP /usr/local/sbin/raiz-respaldo respaldar &&
              sudo -n env NAS=$NAS_IP /usr/local/sbin/raiz-respaldo restaurar-prueba"
  echo "== en el NAS"
  en_nas 'sudo -n ls -l /srv/storage/respaldos/ctl01/ | tail -n +2'
}

portal_restaurar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 (sustituye las tablas del portal de ctl01)"
  # 'restaurar' devuelve la configuracion pero CONSERVA la base viva a proposito: los datos del portal
  # solo vuelven por su volcado, y esta es la accion que lo hace (ensayo de ctl01, bitacora §48).
  en_cliente "sudo -n env NAS=$NAS_IP /usr/local/sbin/raiz-respaldo portal-restaurar ${VOLCADO:-}"
}

restaurar() {
  [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1 (detiene correo, DNS y monitoreo mientras restaura)"
  en_cliente "sudo -n env NAS=$NAS_IP /usr/local/sbin/raiz-respaldo restaurar ${RESPALDO:-}"
}

case ${1:-} in
  desplegar|validar|respaldo|restaurar) "$1" ;;
  portal-restaurar) portal_restaurar ;;
  *) sed -n '3,7p' "$0" >&2; exit 2 ;;
esac
