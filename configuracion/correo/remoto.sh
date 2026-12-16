#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-ctl01 como root, con los archivos del repo copiados en $ORIGEN.
# Idempotente: no regenera claves, cuentas ni certificados si ya existen.
# Ningun secreto sale de este servidor: las contrasenas quedan en $BASE/cuentas.env (600).
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${RAIZ_IP:?}"
DOM=lab.litoralcafe.mx
SEL=raiz2026
BASE=/opt/raiz/correo
CUENTAS="rsolis imendoza monitoreo" # uid de la ficha (p.7) y cuenta tecnica para alertas (U1)
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
escribir() {   # escribe stdin en $1 (modo $2) solo si difiere
  local tmp; tmp=$(mktemp)
  cat > "$tmp"
  if cmp -s "$tmp" "$1"; then rm -f "$tmp"; return 1; fi
  install -D -m "$2" "$tmp" "$1"; rm -f "$tmp"; cambio "$1"
}

# ---------- 1. Docker ----------
faltan=()
for p in docker.io docker-cli docker-compose openssl bind9-dnsutils swaks libnet-ssleay-perl libio-socket-ssl-perl; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
systemctl enable -q --now docker
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi

# ---------- 2. Archivos del proyecto ----------
install -d -m 755 "$BASE" "$BASE/coredns" "$BASE/dms/config" "$BASE/dms/ssl"
escribir "$BASE/compose.yaml" 644 < "$ORIGEN/compose.yaml" || true
escribir "$BASE/mail.conf" 644 < "$ORIGEN/mail.conf" || true
escribir "$BASE/.env" 644 <<<"RAIZ_IP=$RAIZ_IP" || true

# ---------- 3. Secretos generados aqui (nunca en Git) ----------
umask 077
touch "$BASE/cuentas.env"
# Un reinicio abrupto puede dejar bloques de bytes NUL o lineas rotas (incidente 29): solo se conservan
# las lineas "cuenta=valor" validas. Sin cambios si el archivo esta sano.
if tr -d '\000' < "$BASE/cuentas.env" | grep -aE '^[a-z0-9-]+=[A-Za-z0-9]+$' > "$BASE/cuentas.env.limpio" \
   && ! cmp -s "$BASE/cuentas.env.limpio" "$BASE/cuentas.env"; then
  mv "$BASE/cuentas.env.limpio" "$BASE/cuentas.env"; cambio "cuentas.env saneado (no se muestra)"
else rm -f "$BASE/cuentas.env.limpio"; fi
for u in $CUENTAS; do   # solo se anaden cuentas nuevas; las existentes conservan su contrasena
  grep -q "^$u=" "$BASE/cuentas.env" && continue
  echo "$u=$(openssl rand -base64 18 | tr -d '/+=')" >> "$BASE/cuentas.env"
  cambio "contrasena nueva para $u (no se muestra)"
done
chmod 600 "$BASE/cuentas.env"
cuentas=""
while IFS='=' read -r u p; do
  [ -n "$u" ] || continue
  cuentas+="$u@$DOM|{SHA512-CRYPT}$(printf '%s' "$p" | openssl passwd -6 -stdin)"$'\n'
done < "$BASE/cuentas.env"
# El hash cambia en cada corrida (sal aleatoria): solo se escribe si cambian los usuarios.
if [ "$(cut -d'|' -f1 "$BASE/dms/config/postfix-accounts.cf" 2>/dev/null)" != "$(cut -d'|' -f1 <<<"${cuentas%$'\n'}")" ]; then
  printf '%s' "$cuentas" > "$BASE/dms/config/postfix-accounts.cf"
  cambio "postfix-accounts.cf"
fi
chmod 600 "$BASE/dms/config/postfix-accounts.cf"
umask 022
escribir "$BASE/dms/config/postfix-virtual.cf" 644 <<EOF || true
postmaster@$DOM rsolis@$DOM
dmarc@$DOM rsolis@$DOM
EOF

# -s y la comprobacion de openssl: un reinicio abrupto puede dejar archivos de 0 bytes (incidente 29).
if ! openssl pkey -in "$BASE/dms/ssl/key.pem" -noout 2>/dev/null || [ ! -s "$BASE/dms/ssl/cert.pem" ]; then
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=mail.$DOM" \
    -addext "subjectAltName=DNS:mail.$DOM" -keyout "$BASE/dms/ssl/key.pem" -out "$BASE/dms/ssl/cert.pem" 2>/dev/null
  chmod 600 "$BASE/dms/ssl/key.pem"
  cambio "certificado autofirmado de laboratorio"
fi

# DKIM: clave propia en el formato que docker-mailserver lee (KeyTable/SigningTable).
K="$BASE/dms/config/opendkim/keys/$DOM"
if ! openssl rsa -in "$K/$SEL.private" -check -noout >/dev/null 2>&1; then
  install -d -m 700 "$K"
  openssl genrsa -out "$K/$SEL.private" 2048 2>/dev/null
  chmod 600 "$K/$SEL.private"
  cambio "clave DKIM $SEL"
fi
PUB=$(openssl rsa -in "$K/$SEL.private" -pubout -outform DER 2>/dev/null | base64 -w0)
escribir "$BASE/dms/config/opendkim/KeyTable" 644 <<<"$SEL._domainkey.$DOM $DOM:$SEL:/etc/opendkim/keys/$DOM/$SEL.private" || true
escribir "$BASE/dms/config/opendkim/SigningTable" 644 <<<"*@$DOM $SEL._domainkey.$DOM" || true
escribir "$BASE/dms/config/opendkim/TrustedHosts" 644 <<<$'127.0.0.1\nlocalhost' || true

# ---------- 4. DNS: lab.litoralcafe.mx (SPF, DKIM, DMARC) e int.litoralcafe.mx ----------
txt_dkim=$(printf '"v=DKIM1; k=rsa; "'; fold -w 200 <<<"p=$PUB" | sed 's/.*/ "&"/' | tr -d '\n')
# Refresco de 300 s y reintento de 60 s (antes 7200 y 3600): en este laboratorio las sedes se apagan y
# se encienden a menudo, y con 2 h los secundarios tardaban eso en enterarse de un cambio desde que el
# primario volvia. Medido el 16-dic: ctl01 llevaba 18 h de reintentos fallidos con Coatepec apagada.
# Serial: los secundarios (ctl01 y Huatusco) solo copian la zona si el serial CRECE (RFC 1982). Antes
# estaba fijo en 1 y nunca copiaban; un hash del contenido tampoco sirve, porque solo crece la mitad de
# las veces. Aqui se conserva el serial mientras el resto de la zona no cambie (el despliegue repetido
# sigue dando cambios=0) y se pone la hora Unix cuando si cambia, que siempre es mayor que la anterior.
zona_plantilla=$(cat <<EOF
\$ORIGIN $DOM.
\$TTL 300
@        IN SOA ns1 hostmaster @SERIAL@ 300 60 1209600 300
@        IN NS  ns1
ns1      IN A   $RAIZ_IP
mail     IN A   $RAIZ_IP
@        IN MX  10 mail
@        IN TXT "v=spf1 mx -all"
_dmarc   IN TXT "v=DMARC1; p=quarantine; rua=mailto:dmarc@$DOM; adkim=s; aspf=s"
$SEL._domainkey IN TXT ( $txt_dkim )
EOF
)
zf=$BASE/coredns/$DOM.zone
# En una VM recien creada la zona no existe: sed sale con 2 y, con 'set -e', abortaria el despliegue
# justo en el caso para el que sirve esto. Se consulta solo si el archivo esta.
anterior=; cuerpo_anterior=
if [ -f "$zf" ]; then
  anterior=$(sed -n 's/^@ *IN SOA [^ ]* [^ ]* \([0-9]*\) .*/\1/p' "$zf" | head -1)
  cuerpo_anterior=$(sed 's/^\(@ *IN SOA [^ ]* [^ ]* \)[0-9]*/\1@SERIAL@/' "$zf")
fi
if [ -n "$anterior" ] && [ "$cuerpo_anterior" = "$zona_plantilla" ]; then
  serial=$anterior
else
  serial=$(date +%s)
  # Por si el reloj del servidor va atrasado: el serial nunca puede quedarse igual ni retroceder.
  [ -n "$anterior" ] && [ "$serial" -le "$anterior" ] && serial=$((anterior + 1))
fi
escribir "$zf" 644 <<<"${zona_plantilla//@SERIAL@/$serial}" || true
escribir "$BASE/coredns/int.litoralcafe.mx.zone" 644 < "$ORIGEN/int.litoralcafe.mx.zone" || true
# TRANSFERIR=1 (distribuido, mail01 de Coatepec): los secundarios (Huatusco y ctl01) copian la zona por AXFR.
# Sin la variable el Corefile queda igual que siempre.
transf=""
[ "${TRANSFERIR:-0}" = 1 ] && transf=$'\n    transfer {\n        to *\n    }'
escribir "$BASE/coredns/Corefile" 644 <<EOF || true
$DOM:53 {
    bind $RAIZ_IP
    file /etc/coredns/$DOM.zone
    reload 10s
    log$transf
}
int.litoralcafe.mx:53 {
    bind $RAIZ_IP
    file /etc/coredns/int.litoralcafe.mx.zone
    reload 10s
}
.:53 {
    bind $RAIZ_IP
    forward . 1.1.1.1
    cache 30
}
EOF

# ---------- 5. Levantar ----------
cd "$BASE"
# Sin "pull": "up -d" descarga solo las imagenes que falten (no consulta el registro si ya estan).
if [ "$cambios" -gt 0 ]; then
  "${DC[@]}" up -d --force-recreate
else
  "${DC[@]}" up -d
fi
echo "cambios=$cambios"
