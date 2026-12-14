#!/usr/bin/env bash
# Se ejecuta DENTRO de ben-hua-srv01 como root. Destino de la segunda copia de los respaldos del NAS (3-2-1).
# PASO=preparar   usuario "replica" y /srv/replica (idempotente)
# PASO=autorizar  lee por stdin la llave publica del NAS y la limita a escribir en /srv/replica (rrsync)
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
D=/srv/replica
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
dpkg-query -W -f='${db:Status-Abbrev}' rsync 2>/dev/null | grep -q '^ii' || {
  apt-get update -q; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends rsync; cambio "paquete rsync"; }
id replica >/dev/null 2>&1 || { useradd -m -s /bin/sh -p '*' replica; cambio "usuario replica"; }
install -d -m 700 -o replica -g replica "$D" /home/replica/.ssh
if [ "${PASO:-preparar}" = autorizar ]; then
  llave=$(head -n1)
  case $llave in ssh-ed25519\ *|ssh-rsa\ *) ;; *) echo "ERROR: llave publica invalida" >&2; exit 1 ;; esac
  rr=$(command -v rrsync || echo /usr/bin/rrsync)
  linea="command=\"$rr -wo $D\",no-port-forwarding,no-pty,no-agent-forwarding,no-X11-forwarding $llave"
  if ! grep -qxF "$linea" /home/replica/.ssh/authorized_keys 2>/dev/null; then
    echo "$linea" > /home/replica/.ssh/authorized_keys
    chown replica:replica /home/replica/.ssh/authorized_keys; chmod 600 /home/replica/.ssh/authorized_keys
    cambio "llave del NAS (solo escritura en $D)"
  fi
fi
echo "replica: $(du -sh "$D" 2>/dev/null | cut -f1) en $D cambios=$cambios"
