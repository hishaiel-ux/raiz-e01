#!/usr/bin/env bash
# Se ejecuta DENTRO del NAS como root. Recurso compartido SMB por sede con permisos por area
# (ficha p.7) y un recurso de respaldos. Idempotente: al repetirlo informa cambios=0.
# Las contrasenas se generan aqui y quedan en /root/raiz-samba.env (600); no se muestran.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
BASE=/srv/storage
SECRETOS=/root/raiz-samba.env
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
findmnt "$BASE" >/dev/null || morir "$BASE no esta montado (RAID)"

# ---------- Paquetes ----------
faltan=()
for p in samba acl; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi

# ---------- Grupos y usuarios (locales hasta que exista el LDAP) ----------
# usuario:grupo  (uid de la ficha p.7; "calidad" y "respaldo" son cuentas tecnicas de prueba)
CUENTAS="rsolis:ti imendoza:planta-coatepec preyes:planta-huatusco turibe:planta-cordoba calidad:calidad-exportacion respaldo:respaldo"
for g in ti calidad-exportacion planta-coatepec planta-huatusco planta-cordoba respaldo; do
  getent group "$g" >/dev/null || { groupadd "$g"; cambio "grupo $g"; }
done
umask 077; touch "$SECRETOS"; chmod 600 "$SECRETOS"; umask 022
for c in $CUENTAS; do
  u=${c%%:*} g=${c#*:}
  if ! id "$u" >/dev/null 2>&1; then
    useradd -M -d /nonexistent -s /usr/sbin/nologin -g "$g" "$u"; cambio "usuario $u ($g)"
  fi
  grep -q "^$u=" "$SECRETOS" || echo "$u=$(openssl rand -base64 18 | tr -d '/+=')" >> "$SECRETOS"
  if ! pdbedit -L 2>/dev/null | grep -q "^$u:"; then
    p=$(sed -n "s/^$u=//p" "$SECRETOS")
    printf '%s\n%s\n' "$p" "$p" | smbpasswd -s -a "$u" >/dev/null
    unset p
    cambio "cuenta SMB $u (contrasena no se muestra)"
  fi
done

# ---------- Carpetas y permisos ----------
# sedes/<sitio>: escritura del grupo de la planta y de TI; calidad-exportacion solo lee evidencias.
asegurar_dir() {   # ruta dueno:grupo modo
  local d=$1 og=$2 m=$3
  [ -d "$d" ] || { install -d "$d"; cambio "carpeta $d"; }
  [ "$(stat -c '%U:%G %a' "$d")" = "$og $m" ] || { chown "$og" "$d"; chmod "$m" "$d"; cambio "permisos $d"; }
}
asegurar_acl() {   # ruta entradas (separadas por coma), tambien como ACL por defecto
  local d=$1 e=$2 actual deseado
  deseado=$(tr ',' '\n' <<<"$e" | sort)
  actual=$(getfacl -cp "$d" 2>/dev/null | grep -E '^group:[a-z]' | sort || true)
  if [ "$actual" != "$deseado" ] || ! getfacl -cp "$d" | grep -q '^default:'; then
    setfacl -b "$d"
    setfacl -m "$e" "$d"
    [ "${3:-}" = sin-default ] || setfacl -d -m "$e,group::rwx,user::rwx,other::---" "$d"
    cambio "ACL $d"
  fi
}
asegurar_dir "$BASE/sedes" root:root 755
asegurar_dir "$BASE/sedes/xalapa" root:ti 2770
asegurar_acl "$BASE/sedes/xalapa" "group:ti:rwx"
for s in coatepec huatusco cordoba; do
  asegurar_dir "$BASE/sedes/$s" "root:planta-$s" 2770
  asegurar_acl "$BASE/sedes/$s" "group:ti:rwx,group:calidad-exportacion:--x"
  asegurar_dir "$BASE/sedes/$s/evidencias" "root:planta-$s" 2770
  asegurar_acl "$BASE/sedes/$s/evidencias" "group:ti:rwx,group:calidad-exportacion:r-x"
done
asegurar_dir "$BASE/respaldos" respaldo:respaldo 700

# ---------- smb.conf ----------
IP_ADMIN=$(ip -4 -o addr | awk '$4 ~ /^10\.10\.15\./{print $4; exit}')
# SEDE_RED: red por la que entran los clientes (10.10.17. en un solo equipo; 10.10.1. en la arquitectura distribuida)
SEDE_RED=${SEDE_RED:-10.10.17.}
IP_SEDE=$(ip -4 -o addr | awk -v r="$SEDE_RED" 'index($4, r) == 1 {print $4; exit}')
if [ -z "$IP_ADMIN" ] || [ -z "$IP_SEDE" ]; then morir "no encuentro las IPs 10.10.15.x y ${SEDE_RED}x"; fi
tmp=$(mktemp)
cat > "$tmp" <<EOF
# Gestionado por aprovisionamiento/bootstrap/nas01/configurar-samba.sh: no editar a mano.
[global]
   workgroup = LITORAL
   server string = ben-coa-nas01
   server role = standalone server
   interfaces = lo $IP_ADMIN $IP_SEDE
   bind interfaces only = yes
   hosts allow = 127. 10.10.
   map to guest = never
   restrict anonymous = 2
   server min protocol = SMB2_10
   server smb encrypt = desired
   disable netbios = yes
   smb ports = 445
   load printers = no
   printing = bsd
   printcap name = /dev/null
   disable spoolss = yes
   logging = file
   log file = /var/log/samba/log.%m
   max log size = 1000

[sedes]
   path = $BASE/sedes
   read only = no
   valid users = @ti @calidad-exportacion @planta-coatepec @planta-huatusco @planta-cordoba
   inherit acls = yes
   create mask = 0770
   directory mask = 2770

[respaldos]
   path = $BASE/respaldos
   read only = no
   valid users = respaldo
   create mask = 0600
   directory mask = 0700
EOF
testparm -s "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; morir "smb.conf generado no es valido (testparm)"; }
if ! cmp -s "$tmp" /etc/samba/smb.conf; then
  [ -f /etc/samba/smb.conf.orig ] || cp /etc/samba/smb.conf /etc/samba/smb.conf.orig
  install -m 644 "$tmp" /etc/samba/smb.conf
  cambio "/etc/samba/smb.conf"
  systemctl restart smbd
fi
rm -f "$tmp"
systemctl enable -q --now smbd
# nmbd (NetBIOS) no hace falta con SMB2 en el puerto 445: se apaga para ahorrar RAM.
if systemctl is-enabled -q nmbd 2>/dev/null || systemctl is-active -q nmbd; then
  systemctl disable -q --now nmbd; cambio "nmbd desactivado"
fi
echo "cambios=$cambios"
