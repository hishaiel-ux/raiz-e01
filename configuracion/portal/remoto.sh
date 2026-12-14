#!/usr/bin/env bash
# Se ejecuta DENTRO del servidor del portal como root (VM de la nube o, para probar, ctl01).
# Entorno: ORIGEN (copia de contenedores/portal), PORTAL_SITIO, PORTAL_URL, PUERTO_HTTPS, PUERTO_HTTP, PORTAL_PROCESOS,
#          KC_URL, VOLCADO_LLAVE (llave publica de quien puede pedir volcados de la base; opcional).
# Por stdin, el secreto del cliente OIDC (puede venir vacio: el portal arranca sin inicio de sesion).
# Idempotente. Ningun secreto se muestra.
set -euo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
: "${ORIGEN:?}" "${PORTAL_SITIO:?}" "${PORTAL_URL:?}" "${KC_URL:?}"
B=/opt/raiz/portal
cambios=0
cambio() { echo "CAMBIO: $*"; cambios=$((cambios+1)); }
morir() { echo "ERROR: $*" >&2; exit 1; }
OIDC_SECRETO=$(cat)

# ---------- 1. Paquetes ----------
faltan=()
for p in docker.io docker-cli docker-compose openssl curl; do
  dpkg-query -W -f='${db:Status-Abbrev}' "$p" 2>/dev/null | grep -q '^ii' || faltan+=("$p")
done
if [ ${#faltan[@]} -gt 0 ]; then
  apt-get update -q
  DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends "${faltan[@]}"
  cambio "paquetes: ${faltan[*]}"
fi
systemctl enable -q --now docker
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi

# ---------- 2. Archivos ----------
install -d -m 755 "$B" "$B/app" "$B/caddy"
install -d -m 700 "$B/postgres"
reconstruir=0 recrear=0
for f in compose.yaml Caddyfile app/Dockerfile app/requirements.txt app/portal.py; do
  if ! cmp -s "$ORIGEN/$f" "$B/$f"; then
    install -m 644 "$ORIGEN/$f" "$B/$f"; cambio "$f"
    case $f in app/*) reconstruir=1 ;; Caddyfile) recrear=1 ;; esac
  fi
done
host=${PORTAL_URL#https://}; host=${host%%:*}
printf 'PORTAL_SITIO=%s\nPORTAL_HOST=%s\nPUERTO_HTTPS=%s\nPUERTO_HTTP=%s\nKC_UPSTREAM=%s\n' "$PORTAL_SITIO" "$host" "${PUERTO_HTTPS:-443}" "${PUERTO_HTTP:-80}" "${KC_UPSTREAM:-127.0.0.1:9}" > "$B/.env.nuevo"
[ -z "${KC_UPSTREAM:-}" ] || printf 'KC_HOST_INTERNO=%s\n' "$host" >> "$B/.env.nuevo"
if cmp -s "$B/.env.nuevo" "$B/.env"; then rm "$B/.env.nuevo"; else mv "$B/.env.nuevo" "$B/.env"; cambio ".env ($PORTAL_SITIO)"; fi

# ---------- 3. Secretos (generados aqui; nunca salen del servidor) ----------
umask 077
gen() { openssl rand -base64 24 | tr -d '/+='; }
if [ ! -f "$B/db.env" ]; then
  printf 'POSTGRES_DB=trazabilidad\nPOSTGRES_USER=portal\nPOSTGRES_PASSWORD=%s\n' "$(gen)" > "$B/db.env"; cambio "db.env"
fi
pdb=$(sed -n 's/^POSTGRES_PASSWORD=//p' "$B/db.env")
clave=$(sed -n 's/^SECRET_KEY=//p' "$B/app.env" 2>/dev/null || true)
[ -n "$clave" ] || clave=$(gen)$(gen)
[ -n "$OIDC_SECRETO" ] || OIDC_SECRETO=$(sed -n 's/^OIDC_CLIENT_SECRET=//p' "$B/app.env" 2>/dev/null || true)
printf 'DATABASE_URL=postgresql://portal:%s@db:5432/trazabilidad\nSECRET_KEY=%s\nKC_URL=%s\nPORTAL_URL=%s\nOIDC_CLIENT_SECRET=%s\nWEB_CONCURRENCY=%s\n' \
  "$pdb" "$clave" "$KC_URL" "$PORTAL_URL" "$OIDC_SECRETO" "${PORTAL_PROCESOS:-2}" > "$B/app.env.nuevo"
unset pdb clave OIDC_SECRETO
if cmp -s "$B/app.env.nuevo" "$B/app.env"; then rm "$B/app.env.nuevo"
else mv "$B/app.env.nuevo" "$B/app.env"; cambio "app.env (secretos no se muestran)"; recrear=1; fi
umask 022

# ---------- 4. Volcado de la base (lo piden el respaldo al NAS y el de objetos) ----------
cat > /usr/local/sbin/portal-volcado.nuevo <<'VOL'
#!/bin/sh
# Escribe en stdout un volcado comprimido de la base de trazabilidad.
set -e
# Sin pipefail en sh: si la base no corre, pg_dump falla pero gzip saldria con 0 y un volcado vacio.
[ "$(docker inspect -f '{{.State.Running}}' raiz-portal-db-1 2>/dev/null)" = true ] || { echo "portal-volcado: base detenida" >&2; exit 1; }
docker exec raiz-portal-db-1 pg_dump -U portal -d trazabilidad --clean --if-exists | gzip -9
VOL
if cmp -s /usr/local/sbin/portal-volcado.nuevo /usr/local/sbin/portal-volcado; then rm /usr/local/sbin/portal-volcado.nuevo
else install -m 755 /usr/local/sbin/portal-volcado.nuevo /usr/local/sbin/portal-volcado; rm /usr/local/sbin/portal-volcado.nuevo; cambio "portal-volcado"; fi
if [ -n "${VOLCADO_LLAVE:-}" ]; then
  # Usuario sin shell util: su llave solo puede ejecutar el volcado (respaldo por "pull" desde ctl01).
  id respaldo >/dev/null 2>&1 || { useradd -m -s /bin/sh respaldo; cambio "usuario respaldo"; }
  usermod -aG docker respaldo
  install -d -m 700 -o respaldo -g respaldo /home/respaldo/.ssh
  linea="command=\"/usr/local/sbin/portal-volcado\",no-port-forwarding,no-pty,no-agent-forwarding,no-X11-forwarding $VOLCADO_LLAVE"
  if ! grep -qxF "$linea" /home/respaldo/.ssh/authorized_keys 2>/dev/null; then
    echo "$linea" > /home/respaldo/.ssh/authorized_keys
    chown respaldo:respaldo /home/respaldo/.ssh/authorized_keys; chmod 600 /home/respaldo/.ssh/authorized_keys
    cambio "llave de respaldo (solo portal-volcado)"
  fi
fi

# ---------- 5. Contenedores ----------
cd "$B"
[ "$reconstruir" = 1 ] && "${DC[@]}" build -q app
if [ "$recrear" = 1 ] || [ "$reconstruir" = 1 ]; then "${DC[@]}" up -d --force-recreate app caddy
else "${DC[@]}" up -d; fi
"${DC[@]}" up -d
for _ in $(seq 60); do
  docker exec raiz-portal-app-1 python -c "import urllib.request;urllib.request.urlopen('http://127.0.0.1:8000/salud')" >/dev/null 2>&1 && break
  sleep 3
done
docker exec raiz-portal-app-1 python -c "import urllib.request;print(urllib.request.urlopen('http://127.0.0.1:8000/salud').read().decode())" \
  || morir "el portal no responde en /salud"
echo "cambios=$cambios"
