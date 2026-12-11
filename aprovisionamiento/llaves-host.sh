#!/usr/bin/env bash
# Registra en ~/.ssh/known_hosts las llaves de host de ctl01, ldap01 e idp01 despues de 'make up'.
# OpenTofu puede recrear las VMs (llaves nuevas) y en un equipo nuevo no hay ninguna: los scripts de servicios
# usan BatchMode y saltos (-J), que no pueden aceptar una llave por su cuenta. Antes era un paso manual
# (ssh-keygen -R, ensayo de reconstruccion 2). Las llaves se piden a traves de hv01, que ya es de confianza:
# ctl01 desde hv01 (red de gestion) y ldap01/idp01 desde ctl01 (VLAN 1).
# Uso: llaves-host.sh   (idempotente; espera hasta 5 min a que cada VM tenga SSH)
set -euo pipefail
HV1=root@10.10.15.10
CTL=10.10.15.20
INTERNAS="10.10.1.20 10.10.1.10 10.10.1.11"
KH=$HOME/.ssh/known_hosts
S=(-o BatchMode=yes -o ConnectTimeout=10)

morir() { echo "ERROR: $*" >&2; exit 1; }
escanear() {   # $1 = como ejecutar (texto), $2 = ip; devuelve las llaves por stdout
  local fin=$(( SECONDS + 300 )) k
  while :; do
    k=$(eval "$1 ssh-keyscan -T 10 $2" 2>/dev/null | grep -v '^#' || true)
    [ -n "$k" ] && { printf '%s\n' "$k"; return 0; }
    [ $SECONDS -lt $fin ] || morir "sin llave de host de $2 tras 5 min"
    sleep 10
  done
}
registrar() {   # $1 = ip, $2 = llaves
  local actual
  actual=$(ssh-keygen -F "$1" -f "$KH" 2>/dev/null | grep -v '^#' | awk '{print $2, $3}' | sort || true)
  if [ "$actual" = "$(awk '{print $2, $3}' <<<"$2" | sort)" ]; then echo "OK     llave de host de $1"; return 0; fi
  ssh-keygen -R "$1" -f "$KH" >/dev/null 2>&1 || true
  printf '%s\n' "$2" >> "$KH"
  echo "CAMBIO llave de host de $1 registrada (obtenida via hv01)"
}

touch "$KH"; chmod 600 "$KH"
ssh "${S[@]}" "$HV1" true || morir "sin acceso a $HV1"
registrar "$CTL" "$(escanear "ssh ${S[*]} $HV1" "$CTL")"
for ip in $INTERNAS; do
  registrar "$ip" "$(escanear "ssh ${S[*]} -J $HV1 raizadmin@$CTL" "$ip")"
done
