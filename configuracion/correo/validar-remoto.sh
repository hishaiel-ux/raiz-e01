#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-ctl01 como root. Envia un correo de prueba y verifica DKIM.
# No muestra contrasenas: las lee de /opt/raiz/correo/cuentas.env.
set -uo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${RAIZ_IP:?}"
DOM=lab.litoralcafe.mx SEL=raiz2026 BASE=/opt/raiz/correo
fallos=0
probar() {
  local nombre=$1; shift
  # </dev/null: el script llega por stdin (bash -s) y swaks se comeria el resto si lee stdin.
  if "$@" >/dev/null 2>&1 </dev/null; then echo "OK    $nombre"; else echo "FALLA $nombre"; fallos=$((fallos+1)); fi
}
q() { dig +short @"$RAIZ_IP" "$@"; }
contenedor_ok() { [ "$(docker inspect -f '{{.State.Running}}' "raiz-correo-$1-1" 2>/dev/null)" = true ]; }

probar "contenedor dns en marcha"        contenedor_ok dns
probar "contenedor mail en marcha"       contenedor_ok mail
probar "MX de $DOM"                      bash -c "dig +short @$RAIZ_IP MX $DOM | grep -q 'mail.$DOM'"
probar "SPF publicado"                   bash -c "dig +short @$RAIZ_IP TXT $DOM | grep -q 'v=spf1 mx -all'"
probar "DMARC publicado"                 bash -c "dig +short @$RAIZ_IP TXT _dmarc.$DOM | grep -q 'v=DMARC1'"
probar "DKIM publicado ($SEL)"           bash -c "dig +short @$RAIZ_IP TXT $SEL._domainkey.$DOM | grep -q 'v=DKIM1'"
probar "zona interna (gw01)"             bash -c "[ \"\$(dig +short @$RAIZ_IP hq-xal-gw01.int.litoralcafe.mx)\" = 10.10.1.1 ]"
probar "resolucion externa"              bash -c "dig +short @$RAIZ_IP deb.debian.org | grep -q ."
probar "clave DKIM coincide con DNS"     docker exec raiz-correo-mail-1 opendkim-testkey -d "$DOM" -s "$SEL" \
                                           -k "/tmp/docker-mailserver/opendkim/keys/$DOM/$SEL.private"

# Envio autenticado rsolis -> imendoza por el puerto 587 (STARTTLS, certificado de laboratorio).
P1=$(sed -n 's/^rsolis=//p' "$BASE/cuentas.env")
marca="raiz-prueba-$(date +%s)"
probar "envio rsolis -> imendoza (587)"  swaks --silent 2 --server "$RAIZ_IP" --port 587 --tls \
                                           --auth LOGIN --auth-user "rsolis@$DOM" --auth-password "$P1" \
                                           --from "rsolis@$DOM" --to "imendoza@$DOM" --header "Subject: $marca"
unset P1
msg=""
for _ in $(seq 20); do
  msg=$(grep -rl "Subject: $marca" "$BASE/dms/mail-data/$DOM/imendoza/new" "$BASE/dms/mail-data/$DOM/imendoza/cur" 2>/dev/null | head -n1)
  [ -n "$msg" ] && break
  sleep 2
done
probar "mensaje recibido en el buzon"    test -n "$msg"
probar "cabecera DKIM-Signature d=$DOM s=$SEL" bash -c "grep -A3 '^DKIM-Signature:' '$msg' | tr -d '\n\t ' | grep -q 'd=$DOM;s=$SEL'"
# Verificacion criptografica con la clave publicada en el DNS del laboratorio.
probar "firma DKIM valida"               bash -c "docker exec -i raiz-correo-mail-1 opendkim-testmsg < '$msg'"
echo "memoria de los contenedores:"
docker stats --no-stream --format '  {{.Name}} {{.MemUsage}}'
echo "fallos=$fallos"
[ "$fallos" -eq 0 ]
