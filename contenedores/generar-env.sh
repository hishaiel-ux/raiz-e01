#!/usr/bin/env bash
# Crea contenedores/.env con secretos aleatorios. No sobrescribe uno existente.
set -euo pipefail
cd "$(dirname "$0")"
[ -e .env ] && { echo ".env ya existe; no se toca."; exit 0; }
r() { openssl rand -hex 16; }
cat > .env <<EOT
DB_NAME=trazabilidad
DB_USER=portal
DB_PASSWORD=$(r)
SECRET_KEY=$(r)
PORTAL_PORT=8000
OIDC_ENABLED=false
LDAP_ADMIN_PASSWORD=$(r)
LDAP_BIND_PASSWORD=$(r)
LDAP_CONFIG_PASSWORD=$(r)
KEYCLOAK_ADMIN_PASSWORD=$(r)
OIDC_PORTAL_SECRET=$(r)
OIDC_GRAFANA_SECRET=$(r)
GRAFANA_ADMIN_PASSWORD=$(r)
USUARIOS_PASSWORD=
ZBX_DB_PASSWORD=$(r)
ZBX_ADMIN_PASSWORD=$(r)
EOT
chmod 600 .env
echo ".env creado (permisos 600). No lo subas a Git."
