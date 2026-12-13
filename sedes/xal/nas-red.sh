#!/usr/bin/env bash
# Se ejecuta DENTRO del NAS como root. Mueve la IP de clientes del NAS de la VLAN 17 (10.10.17.12, que ahora es de
# Coatepec en otro equipo) a la VLAN 1 de Xalapa sin etiqueta (10.10.1.12, puerta 10.10.1.1), en caliente: la
# gestion (10.10.15.12) no se toca, asi que la sesion SSH no se corta. Idempotente. Lo llama sedes/xal/migrar.sh.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
NUEVA=10.10.1.12/24 PUERTA=10.10.1.1 VIEJA=10.10.17.12/24
I=/etc/network/interfaces
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }

sub=$(ip -4 -o addr | awk -v v="$VIEJA" '$4==v {print $2; exit}')
T=$(ip -4 -o addr | awk -v n="$NUEVA" '$4==n {print $2; exit}')
if [ -z "$T" ]; then
  [ -n "$sub" ] || morir "no encuentro $VIEJA ni $NUEVA en ninguna interfaz"
  T=${sub%.*}; T=${T%@*}
fi
[ -f "$I.antes-distribuido" ] || { cp "$I" "$I.antes-distribuido"; cambio "copia $I.antes-distribuido"; }
# Reescribe la estrofa del trunk: quita "iface $T inet manual" y la subinterfaz .17; pone la IP en $T.
nuevo=$(awk -v t="$T" -v ip="$NUEVA" -v gw="$PUERTA" '
  BEGIN { salta=0 }
  $1=="auto" && $2==t".17" { salta=1; next }
  $1=="iface" && $2==t".17" { salta=1; next }
  salta && /^[[:space:]]/ { next }
  salta && /^$/ { salta=0; next }
  { salta=0 }
  $1=="iface" && $2==t && $4=="manual" { print "iface " t " inet static"; print "    address " ip; print "    gateway " gw; next }
  { print }' "$I")
if [ "$nuevo" != "$(cat "$I")" ]; then printf '%s\n' "$nuevo" > "$I"; cambio "$I (IP de clientes en $T sin etiqueta)"; fi
# En caliente
ip -4 addr show dev "$T" | grep -q " ${NUEVA%/*}/" || { ip addr add "$NUEVA" dev "$T"; cambio "IP $NUEVA en $T"; }
if ! ip route show default | grep -q "via $PUERTA "; then ip route replace default via "$PUERTA" dev "$T"; cambio "ruta por defecto via $PUERTA"; fi
if ip link show "$T.17" >/dev/null 2>&1; then ip link delete "$T.17"; cambio "subinterfaz $T.17 retirada"; fi
ping -c1 -W3 "$PUERTA" >/dev/null 2>&1 && echo "OK    alcanza $PUERTA" || echo "AVISO aun no alcanza $PUERTA (gw01 sin VLAN 1?)"
echo "trunk=$T cambios=$cambios"
