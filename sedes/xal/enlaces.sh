#!/usr/bin/env bash
# Enlaces entre sedes que necesitan a Xalapa (ldap01, NAS, ctl01). Los corre el responsable de Xalapa cuando las
# shellcheck disable=SC2016,SC2029,SC2015  # comandos que se expanden en la VM remota; A && B || C con echo
# otras sedes ya tienen tunel (sedes/<sede>/sede.sh estado). Idempotentes; se pueden repetir.
# Uso: sedes/xal/enlaces.sh ldap-replica      replica LDAP de solo lectura en ben-hua-srv01 (syncrepl sobre LDAPS)
#      sedes/xal/enlaces.sh respaldo-replica  segunda copia diaria de los respaldos del NAS en ben-hua-srv01 (rsync)
#      sedes/xal/enlaces.sh dns-xalapa        ctl01 sirve una copia de las zonas del primario (mail01 de Coatepec)
#      sedes/xal/enlaces.sh monitoreo         Gatus en la nube con la cuenta de correo de Coatepec
#      sedes/xal/enlaces.sh todo              los cuatro, en ese orden (CONFIRMO=1)
# Acceso: la llave del responsable debe estar en sedes/llaves/ (las VMs de las sedes la autorizan al crearse);
# a las otras sedes se llega saltando por hv01 y ctl01, y de ahi por gw01 y el hub.
set -euo pipefail
SEDES=$(cd "$(dirname "$0")/.." && pwd)
RAIZ=$(cd "$SEDES/.." && pwd)
S=(-o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$HOME/.ssh/known_hosts_raiz_sedes")
J=root@10.10.15.10,raizadmin@10.10.15.20
morir() { echo "ERROR: $*" >&2; exit 1; }
confirmar() { [ "${CONFIRMO:-}" = 1 ] || morir "define CONFIRMO=1"; }
en_ldap() { ssh -o BatchMode=yes -o ConnectTimeout=10 -J "$J" raizadmin@10.10.1.10 "$@"; }
en_ctl()  { ssh -o BatchMode=yes -o ConnectTimeout=10 -J root@10.10.15.10 raizadmin@10.10.15.20 "$@"; }
en_nas()  { ssh -o BatchMode=yes -o ConnectTimeout=10 usuario1@10.10.15.12 "$@"; }
en_sede() { local ip=$1; shift; ssh "${S[@]}" -J "$J" "raizadmin@$ip" "$@"; }
SRV=10.10.33.10 MAIL=10.10.17.10

ldap_replica() {
  confirmar
  echo "== ldap01: cuenta replicador y ACL (remoto.sh), proveedor syncprov y certificado de la replica"
  en_ldap 'sudo -n bash -s' < "$RAIZ/configuracion/directorio/remoto.sh"
  local t; t=$(en_ldap mktemp)
  en_ldap "cat > $t" < "$RAIZ/configuracion/directorio/proveedor-replica.sh"
  local r; r=$(en_sede $SRV mktemp)
  en_sede $SRV "cat > $r" < "$RAIZ/configuracion/directorio/replica.sh"
  echo "== ben-hua-srv01: replica (el paquete con la credencial y la llave TLS va por tuberia, sin mostrarse)"
  en_ldap "sudo -n env REPLICA_IP=$SRV REPLICA_NOMBRE=ben-hua-srv01 bash $t; r=\$?; rm -f $t; exit \$r" \
    | en_sede $SRV "sudo -n env PROVEEDOR=ldaps://10.10.1.10:636 bash $r; x=\$?; rm -f $r; exit \$x"
}

respaldo_replica() {
  confirmar
  echo "== ben-hua-srv01: destino"
  en_sede $SRV "sudo -n env PASO=preparar bash -s" < "$RAIZ/configuracion/almacenamiento/replica-respaldos.sh"
  echo "== NAS: llave propia para la copia (solo puede escribir en /srv/replica de srv01)"
  local r; r=$(en_sede $SRV mktemp)
  en_sede $SRV "cat > $r" < "$RAIZ/configuracion/almacenamiento/replica-respaldos.sh"
  en_nas 'sudo -n sh -c "test -f /root/.ssh/raiz-replica || ssh-keygen -q -t ed25519 -N \"\" -C nas-replica -f /root/.ssh/raiz-replica; cat /root/.ssh/raiz-replica.pub"' \
    | en_sede $SRV "sudo -n env PASO=autorizar bash $r; x=\$?; rm -f $r; exit \$x"
  echo "== NAS: temporizador diario (y una copia ahora)"
  # shellcheck disable=SC2016  # se expande en el NAS
  en_nas "sudo -n env SRV=$SRV bash -s" <<'REMOTO'
set -euo pipefail
dpkg-query -W -f='${db:Status-Abbrev}' rsync 2>/dev/null | grep -q '^ii' || { apt-get install -y -q rsync >/dev/null; echo "CAMBIO: rsync"; }
ORIGEN=$(testparm -s --section-name=respaldos --parameter-name=path 2>/dev/null)
[ -d "$ORIGEN" ] || { echo "ERROR: no encuentro el recurso [respaldos] de Samba" >&2; exit 1; }
cat > /etc/systemd/system/raiz-replica.service.nuevo <<EOF
[Unit]
Description=Segunda copia de los respaldos del NAS en ben-hua-srv01 (3-2-1)
After=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/bin/rsync -a --delete -e "ssh -i /root/.ssh/raiz-replica -o BatchMode=yes -o StrictHostKeyChecking=accept-new" $ORIGEN/ replica@$SRV:nas/
EOF
cat > /etc/systemd/system/raiz-replica.timer.nuevo <<'EOF'
[Unit]
Description=Copia diaria de los respaldos a Huatusco
[Timer]
OnCalendar=*-*-* 04:15:00
Persistent=true
[Install]
WantedBy=timers.target
EOF
for f in service timer; do
  if cmp -s /etc/systemd/system/raiz-replica.$f.nuevo /etc/systemd/system/raiz-replica.$f; then rm /etc/systemd/system/raiz-replica.$f.nuevo
  else mv /etc/systemd/system/raiz-replica.$f.nuevo /etc/systemd/system/raiz-replica.$f; echo "CAMBIO: raiz-replica.$f"; fi
done
systemctl daemon-reload
systemctl enable -q --now raiz-replica.timer
systemctl start raiz-replica.service && echo "OK    copia enviada a $SRV" || { journalctl -u raiz-replica.service -n 5 --no-pager; exit 1; }
REMOTO
}

dns_xalapa() {
  confirmar
  echo "== ctl01: copia de las zonas de mail01 (Coatepec)"
  en_sede $MAIL 'sudo -n tar -C /opt/raiz/correo/coredns -cf - $(cd /opt/raiz/correo/coredns && ls *.zone)' \
    | en_ctl 'umask 022; rm -rf /tmp/raiz-zonas; mkdir /tmp/raiz-zonas; tar -C /tmp/raiz-zonas -xf -'
  local tmp; tmp=$(en_ctl mktemp -d)
  en_ctl "cat > $tmp/compose.yaml" < "$RAIZ/contenedores/dns/compose.yaml"
  en_ctl "cat > $tmp/secundario.sh" < "$RAIZ/configuracion/dns/secundario.sh"
  en_ctl "sudo -n env ORIGEN=$tmp ZONAS=/tmp/raiz-zonas DNS_IP=10.10.1.20 bash $tmp/secundario.sh; r=\$?; rm -rf $tmp /tmp/raiz-zonas; exit \$r"
}

monitoreo() {
  CONFIRMO=1 "$SEDES/nube/monitoreo.sh" desplegar
}

case ${1:-} in
  ldap-replica) ldap_replica ;;
  respaldo-replica) respaldo_replica ;;
  dns-xalapa) dns_xalapa ;;
  monitoreo) confirmar; monitoreo ;;
  todo) confirmar; ldap_replica; respaldo_replica; dns_xalapa; monitoreo ;;
  *) sed -n '2,11p' "$0" >&2; exit 2 ;;
esac
