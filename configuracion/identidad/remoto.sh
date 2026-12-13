#!/usr/bin/env bash
# Se ejecuta DENTRO de hq-xal-idp01 como root. Keycloak + PostgreSQL + Grafana y el realm
# litoralcafe (F p.7): federacion LDAP de solo lectura, grupos, un cliente OIDC por aplicacion
# y MFA (TOTP) obligatorio para las cuentas administrativas (grupo ti).
# Entorno: ORIGEN (archivos del repo), RAIZ_IP; por stdin, la contrasena de la cuenta LDAP "keycloak".
# Idempotente. Ningun secreto se muestra.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${RAIZ_IP:?}"
B=/opt/raiz/identidad
REALM=litoralcafe
# ldap01 rechaza binds en claro (olcSecurity ssf=56). Distribuido: varias URL separadas por espacio (ldap01 y la
# replica de Huatusco); Keycloak pasa a la siguiente si una no responde.
LDAP_URL=${LDAP_URL:-ldaps://10.10.1.10:636}
# Distribuido (Keycloak en la nube detras de Caddy): KC_RUTA=/sso y KC_PUBLICO=https://<fqdn>/sso.
KC_LOCAL=http://localhost:8080${KC_RUTA:-}
GRAFANA_URL=${GRAFANA_URL:-http://$RAIZ_IP:3000}
BASE="dc=litoralcafe,dc=mx"
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
LDAP_BIND_PW=$(cat)                  # llega por stdin desde ldap01, sin pasar por pantalla
[ -n "$LDAP_BIND_PW" ] || morir "falta la contrasena de la cuenta LDAP keycloak"

# ---------- 1. Docker ----------
faltan=()
for p in docker.io docker-cli docker-compose openssl curl python3; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
systemctl enable -q --now docker
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi

# ---------- 2. Archivos y secretos ----------
install -d -m 755 "$B"
install -d -m 700 "$B/postgres"
install -d -m 755 "$B/grafana"; chown 472:0 "$B/grafana"     # usuario de la imagen de Grafana
cmp -s "$ORIGEN/compose.yaml" "$B/compose.yaml" || { install -m 644 "$ORIGEN/compose.yaml" "$B/compose.yaml"; cambio "compose.yaml"; }
cmp -s "$ORIGEN/ldap-ca.pem" "$B/ldap-ca.pem" || { install -m 644 "$ORIGEN/ldap-ca.pem" "$B/ldap-ca.pem"; cambio "CA del laboratorio para LDAPS"; }
printf 'RAIZ_IP=%s\nKC_PUBLICO=%s\n' "$RAIZ_IP" "${KC_PUBLICO:-}" > "$B/.env"
umask 077
gen() { openssl rand -base64 24 | tr -d '/+='; }
if [ ! -f "$B/db.env" ]; then
  printf 'POSTGRES_DB=keycloak\nPOSTGRES_USER=keycloak\nPOSTGRES_PASSWORD=%s\n' "$(gen)" > "$B/db.env"; cambio "db.env"
fi
if [ ! -f "$B/keycloak.env" ]; then
  pdb=$(sed -n 's/^POSTGRES_PASSWORD=//p' "$B/db.env")
  printf 'KC_DB_USERNAME=keycloak\nKC_DB_PASSWORD=%s\nKC_BOOTSTRAP_ADMIN_USERNAME=admin\nKC_BOOTSTRAP_ADMIN_PASSWORD=%s\n' "$pdb" "$(gen)" > "$B/keycloak.env"
  unset pdb; cambio "keycloak.env (administrador inicial, no se muestra)"
fi
[ -f "$B/grafana.env" ] || { printf 'GF_SECURITY_ADMIN_PASSWORD=%s\nGF_AUTH_GENERIC_OAUTH_CLIENT_SECRET=pendiente\n' "$(gen)" > "$B/grafana.env"; cambio "grafana.env"; }
umask 022

# ---------- 3. Levantar Keycloak y esperar ----------
cd "$B"
# Sin "pull": "up -d" descarga solo las imagenes que falten (no consulta el registro si ya estan).
"${DC[@]}" up -d db keycloak
echo "esperando a Keycloak (el primer arranque compila; puede tardar varios minutos)..."
# ESPERA_MIN: 10 con KVM; keycloak.sh pasa 45 en equipos sin KVM (emulacion TCG, laptop Intel: incidente 39).
ESPERA_MIN=${ESPERA_MIN:-10}
for _ in $(seq $(( ESPERA_MIN * 12 ))); do
  curl -fsS "http://$RAIZ_IP:9000/health/ready" 2>/dev/null | grep -q '"UP"' && break
  sleep 5
done
curl -fsS "http://$RAIZ_IP:9000/health/ready" | grep -q '"UP"' || morir "Keycloak no quedo listo en $ESPERA_MIN min"

# KC_OPTS_CLI: opciones de la JVM de kcadm. Sin KVM (emulacion TCG) el JIT del cliente muere con SIGSEGV
# (laptop Intel, incidente 40): keycloak.sh pasa -Xint. Vacio = comportamiento de siempre.
KC=(docker exec -i -e KC_OPTS="${KC_OPTS_CLI:-}" raiz-identidad-keycloak-1 /opt/keycloak/bin/kcadm.sh)
ADMIN_PW=$(sed -n 's/^KC_BOOTSTRAP_ADMIN_PASSWORD=//p' "$B/keycloak.env")
"${KC[@]}" config credentials --server "$KC_LOCAL" --realm master --user admin --password "$ADMIN_PW" >/dev/null
unset ADMIN_PW
j() { python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
# Lectura con reintentos: justo tras un reinicio kcadm puede devolver vacio y romper el JSON (incidente 26).
kget() {
  local o i
  for i in 1 2 3 4 5 6; do
    if o=$("${KC[@]}" get "$@" 2>/dev/null) && [ -n "$o" ]; then printf '%s\n' "$o"; return 0; fi
    sleep $((i * 3))
  done
  morir "kcadm get $1 sin respuesta valida tras 6 intentos"
}

# ---------- 4. Realm ----------
if ! "${KC[@]}" get "realms/$REALM" >/dev/null 2>&1; then
  "${KC[@]}" create realms -s realm=$REALM -s enabled=true -s "displayName=Grupo Litoral Cafe" \
    -s sslRequired=external        # OTP por defecto: TOTP, 6 digitos, 30 s (pasar solo parte de la politica causa NPE en 26.8)
  cambio "realm $REALM"
fi
# Eventos de login y de alta de OTP (evidencia de S7/X3); caducan a los 7 dias para no llenar PostgreSQL.
if [ "$(kget "realms/$REALM" | j 'print(d.get("eventsEnabled", False), d.get("eventsExpiration"))')" != "True 604800" ]; then
  "${KC[@]}" update "realms/$REALM" -s eventsEnabled=true -s eventsExpiration=604800
  cambio "eventos del realm $REALM (7 dias)"
fi

# ---------- 5. Federacion LDAP (solo lectura) y grupos ----------
LDAP_ID=$(kget components -r $REALM -q name=ldap-raiz | j 'print(d[0]["id"] if d else "")')
if [ -z "$LDAP_ID" ]; then
  PARENT=$(kget "realms/$REALM" | j 'print(d["id"])')
  "${KC[@]}" create components -r $REALM -s name=ldap-raiz -s providerId=ldap \
    -s providerType=org.keycloak.storage.UserStorageProvider -s "parentId=$PARENT" \
    -s 'config.enabled=["true"]' -s 'config.vendor=["other"]' -s 'config.editMode=["READ_ONLY"]' \
    -s "config.connectionUrl=[\"$LDAP_URL\"]" -s "config.usersDn=[\"ou=personas,$BASE\"]" \
    -s "config.bindDn=[\"cn=keycloak,ou=servicios,$BASE\"]" -s 'config.authType=["simple"]' \
    -s "config.bindCredential=[\"$LDAP_BIND_PW\"]" \
    -s 'config.usernameLDAPAttribute=["uid"]' -s 'config.rdnLDAPAttribute=["uid"]' \
    -s 'config.uuidLDAPAttribute=["entryUUID"]' -s 'config.userObjectClasses=["inetOrgPerson"]' \
    -s 'config.searchScope=["2"]' -s 'config.importEnabled=["true"]' -s 'config.syncRegistrations=["false"]' \
    -s 'config.pagination=["false"]' -s 'config.trustEmail=["true"]' -s 'config.useTruststoreSpi=["always"]' >/dev/null
  LDAP_ID=$(kget components -r $REALM -q name=ldap-raiz | j 'print(d[0]["id"])')
  cambio "federacion LDAP ($LDAP_URL, solo lectura)"
fi
unset LDAP_BIND_PW
if [ -z "$(kget components -r $REALM -q name=grupos-ldap | j 'print(d[0]["id"] if d else "")')" ]; then
  "${KC[@]}" create components -r $REALM -s name=grupos-ldap -s providerId=group-ldap-mapper \
    -s providerType=org.keycloak.storage.ldap.mappers.LDAPStorageMapper -s "parentId=$LDAP_ID" \
    -s "config.\"groups.dn\"=[\"ou=grupos,$BASE\"]" -s 'config."group.name.ldap.attribute"=["cn"]' \
    -s 'config."group.object.classes"=["groupOfNames"]' -s 'config."membership.ldap.attribute"=["member"]' \
    -s 'config."membership.attribute.type"=["DN"]' -s 'config."membership.user.ldap.attribute"=["uid"]' \
    -s 'config.mode=["READ_ONLY"]' -s 'config."user.roles.retrieve.strategy"=["LOAD_GROUPS_BY_MEMBER_ATTRIBUTE"]' \
    -s 'config."preserve.group.inheritance"=["false"]' -s 'config."drop.non.existing.groups.during.sync"=["false"]' >/dev/null
  cambio "mapeo de grupos LDAP (ou=grupos)"
fi
"${KC[@]}" create "user-storage/$LDAP_ID/sync?action=triggerFullSync" -r $REALM >/dev/null 2>&1 || true
GM=$(kget components -r $REALM -q name=grupos-ldap | j 'print(d[0]["id"])')
"${KC[@]}" create "user-storage/$LDAP_ID/mappers/$GM/sync?direction=fedToKeycloak" -r $REALM >/dev/null 2>&1 || true

# ---------- 6. Clientes OIDC (uno por aplicacion, F p.7) ----------
cliente() {   # id redirect publico(true/false) directo(true/false)
  local id=$1 redir=$2 pub=$3 dir=$4 cid
  cid=$(kget clients -r $REALM -q "clientId=$id" | j 'print(d[0]["id"] if d else "")')
  if [ -z "$cid" ]; then
    "${KC[@]}" create clients -r $REALM -s "clientId=$id" -s enabled=true -s protocol=openid-connect \
      -s "publicClient=$pub" -s standardFlowEnabled=true -s "directAccessGrantsEnabled=$dir" \
      -s "redirectUris=[\"$redir\"]" -s 'webOrigins=["+"]' >/dev/null
    cid=$(kget clients -r $REALM -q "clientId=$id" | j 'print(d[0]["id"])')
    cambio "cliente OIDC $id"
  fi
  local mappers; mappers=$(kget "clients/$cid/protocol-mappers/models" -r $REALM)   # sin tuberia: grep -q + pipefail da SIGPIPE
  if ! grep -q '"name" : "grupos"' <<<"$mappers"; then
    "${KC[@]}" create "clients/$cid/protocol-mappers/models" -r $REALM -s name=grupos -s protocol=openid-connect \
      -s protocolMapper=oidc-group-membership-mapper -s 'config."claim.name"=groups' -s 'config."full.path"=false' \
      -s 'config."id.token.claim"=true' -s 'config."access.token.claim"=true' -s 'config."userinfo.token.claim"=true' >/dev/null
    cambio "claim groups en $id"
  fi
  echo "$cid"
}
cliente portal-trazabilidad "https://trazabilidad.lab.litoralcafe.mx/*" false false >/dev/null
cliente tienda "https://tienda.lab.litoralcafe.mx/*" false false >/dev/null
cliente webmail "https://mail.lab.litoralcafe.mx/*" false false >/dev/null
# MON_PUBLICO=1 (distribuido): cliente publico con PKCE; Grafana (en otra sede) no necesita secreto.
MON=$(cliente monitoreo "$GRAFANA_URL/login/generic_oauth" "${MON_PUBLICO:-false}" false | tail -n1)
# Cliente publico solo para la validacion automatica (password grant); no da acceso a ninguna aplicacion.
cliente validacion "http://localhost/*" true true >/dev/null

# ---------- 7. MFA obligatorio para cuentas administrativas (grupo ti) ----------
TI=$(kget groups -r $REALM -q search=ti | j 'print(next((g["id"] for g in d if g["name"]=="ti"),""))')
[ -n "$TI" ] || morir "el grupo ti no se sincronizo desde LDAP"
for uid in $(kget "groups/$TI/members" -r $REALM | j 'print(" ".join(u["id"] for u in d))'); do
  u=$(kget "users/$uid" -r $REALM)
  tiene_otp=$(kget "users/$uid/credentials" -r $REALM | j 'print(any(c["type"]=="otp" for c in d))')
  pide=$(j 'print("CONFIGURE_TOTP" in d.get("requiredActions",[]))' <<<"$u")
  if [ "$tiene_otp" = False ] && [ "$pide" = False ]; then
    "${KC[@]}" update "users/$uid" -r $REALM -s 'requiredActions=["CONFIGURE_TOTP"]'
    cambio "MFA obligatorio (TOTP) para $(j 'print(d["username"])' <<<"$u")"
  fi
done

# ---------- 8. Grafana con el secreto del cliente monitoreo ----------
if [ "${SIN_GRAFANA:-0}" = 1 ]; then   # distribuido: Grafana vive en ben-hua-srv01 (configuracion/grafana)
  echo "usuarios_sincronizados=$(kget users -r $REALM -q max=100 | j 'print(len(d))') cambios=$cambios"; exit 0
fi
SEC=$(kget "clients/$MON/client-secret" -r $REALM | j 'print(d["value"])')
umask 077
sed "s|^GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET=.*|GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET=$SEC|" "$B/grafana.env" > "$B/grafana.env.nuevo"
unset SEC
umask 022
if cmp -s "$B/grafana.env.nuevo" "$B/grafana.env"; then rm -f "$B/grafana.env.nuevo"
else mv "$B/grafana.env.nuevo" "$B/grafana.env"; cambio "secreto OIDC de Grafana (no se muestra)"; fi
if [ "$cambios" -gt 0 ]; then "${DC[@]}" up -d --force-recreate grafana; else "${DC[@]}" up -d grafana; fi
echo "usuarios_sincronizados=$(kget users -r $REALM -q max=100 | j 'print(len(d))') cambios=$cambios"
