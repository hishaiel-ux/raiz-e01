#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-idp01 como root. Registra las URL del portal en el cliente OIDC
# portal-trazabilidad (redirect y cierre de sesion) y escribe SOLO el secreto del cliente en stdout,
# para que viaje por tuberia al servidor del portal sin mostrarse. Los mensajes van a stderr.
# Entorno: URLS="https://a https://b" (bases del portal, sin barra final). Idempotente.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${URLS:?}"
B=/opt/raiz/identidad REALM=litoralcafe CLIENTE=portal-trazabilidad
# Sin -i: el script llega por stdin (bash -s) y docker exec -i se lo comeria. Solo update -f - lo usa.
# KC_OPTS_CLI: -Xint sin KVM (incidente 40); vacio = comportamiento de siempre.
KC=(docker exec -e KC_OPTS="${KC_OPTS_CLI:-}" raiz-identidad-keycloak-1 /opt/keycloak/bin/kcadm.sh)
KCI=(docker exec -i -e KC_OPTS="${KC_OPTS_CLI:-}" raiz-identidad-keycloak-1 /opt/keycloak/bin/kcadm.sh)
ADMIN_PW=$(sed -n 's/^KC_BOOTSTRAP_ADMIN_PASSWORD=//p' "$B/keycloak.env")
"${KC[@]}" config credentials --server "${KC_LOCAL:-http://localhost:8080}" --realm master --user admin --password "$ADMIN_PW" >/dev/null
unset ADMIN_PW
cid=$("${KC[@]}" get clients -r $REALM -q "clientId=$CLIENTE" --fields id | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["id"])')
actual=$("${KC[@]}" get "clients/$cid" -r $REALM)
nuevo=$(URLS="$URLS" python3 -c '
import json, os, sys
c = json.load(sys.stdin)
urls = os.environ["URLS"].split()
redir = sorted(set(c.get("redirectUris", [])) | {u + "/callback" for u in urls})
attrs = c.get("attributes", {})
salida = set(filter(None, attrs.get("post.logout.redirect.uris", "").split("##"))) | {u + "/*" for u in urls}
cambia = redir != sorted(c.get("redirectUris", [])) or "##".join(sorted(salida)) != attrs.get("post.logout.redirect.uris", "")
print(json.dumps({"redirectUris": redir, "attributes": {"post.logout.redirect.uris": "##".join(sorted(salida))}}) if cambia else "")
' <<<"$actual")
if [ -n "$nuevo" ]; then
  "${KCI[@]}" update "clients/$cid" -r $REALM -f - <<<"$nuevo" >/dev/null
  echo "CAMBIO: URL del portal registradas en $CLIENTE: $URLS" >&2
else
  echo "OK     URL del portal ya registradas en $CLIENTE" >&2
fi
"${KC[@]}" get "clients/$cid/client-secret" -r $REALM | python3 -c 'import json,sys; print(json.load(sys.stdin)["value"], end="")'
