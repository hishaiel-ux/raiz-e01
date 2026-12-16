#!/usr/bin/env bash
# Instalado en hq-xal-ctl01 como /usr/local/sbin/raiz-respaldo. Respalda /opt/raiz (correo, DNS,
# monitoreo) en el recurso SMB "respaldos" del NAS y conserva los ultimos $GUARDAR.
# Uso: raiz-respaldo respaldar | restaurar-prueba | restaurar [nombre.tar.gz] | portal | portal-prueba
#      raiz-respaldo portal-restaurar [nombre.sql.gz]   devuelve un volcado a la base viva del portal
#   portal: volcado (pg_dump) de la base de trazabilidad (A5) del portal local (ctl01) y del de la nube,
#           que se pide por la VPN a respaldo@10.20.15.1 (llave limitada a portal-volcado). Va en 'respaldar'.
#   portal-prueba: descarga el ultimo volcado y lo restaura en una base temporal para contar los lotes.
# Credenciales en /root/raiz-respaldo.cred (formato smbclient -A, permisos 600).
set -euo pipefail
NAS=${NAS:-10.10.17.12}
RECURSO=//$NAS/respaldos
CRED=/root/raiz-respaldo.cred
ORIGEN=/opt/raiz
GUARDAR=7
smb() { smbclient "$RECURSO" -A "$CRED" -m SMB3 -c "$1"; }
PILAS="portal monitoreo correo"   # orden de parada; el arranque va al reves
NUBE_VOLCADO=${NUBE_VOLCADO:-respaldo@10.20.15.1}
# Los datos vivos de PostgreSQL no se copian con tar (inconsistentes): la base va por pg_dump (portal).
EXCLUIR=(--exclude=opt/raiz/portal/postgres --exclude=opt/raiz/portal/caddy)
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi
ultimo_respaldo() { smb "cd ctl01; ls ctl01-raiz-*.tar.gz" | awk '{print $1}' | grep '^ctl01-raiz-' | sort | tail -n1; }

respaldar() {
  local nombre tmp
  nombre="ctl01-raiz-$(date +%Y%m%d-%H%M%S).tar.gz"
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  tar --warning=no-file-ignored "${EXCLUIR[@]}" -C / -czf "$tmp/$nombre" "${ORIGEN#/}"   # los sockets se recrean solos
  (cd "$tmp" && sha256sum "$nombre" > "$nombre.sha256")
  smb "mkdir ctl01" >/dev/null 2>&1 || true
  smb "cd ctl01; lcd $tmp; put $nombre; put $nombre.sha256" >/dev/null
  echo "respaldo $nombre ($(du -h "$tmp/$nombre" | cut -f1)) subido a $RECURSO/ctl01"
  # Retencion: borra los mas antiguos (los nombres llevan fecha y se ordenan solos).
  smb "cd ctl01; ls ctl01-raiz-*.tar.gz" | awk '{print $1}' | grep '^ctl01-raiz-' | sort | head -n -"$GUARDAR" \
    | while read -r viejo; do smb "cd ctl01; del $viejo; del $viejo.sha256" >/dev/null; echo "retencion: borrado $viejo"; done
  portal || echo "AVISO: el volcado del portal fallo (el respaldo de /opt/raiz si se hizo)"
}

portal() {   # volcados de la base de trazabilidad: local (lab) y nube (por la VPN), si existen
  local tmp origen nombre hecho=0
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  smb "mkdir portal" >/dev/null 2>&1 || true
  for origen in lab nube; do
    nombre="portal-$origen-$(date +%Y%m%d-%H%M%S).sql.gz"
    if [ $origen = lab ]; then
      [ -x /usr/local/sbin/portal-volcado ] || continue
      [ "$(docker inspect -f '{{.State.Running}}' raiz-portal-db-1 2>/dev/null)" = true ] || { echo "lab: portal de ctl01 detenido (vive en la nube): se omite"; continue; }
      /usr/local/sbin/portal-volcado > "$tmp/$nombre" || { echo "AVISO: sin volcado local"; continue; }
    else
      ssh -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new "$NUBE_VOLCADO" > "$tmp/$nombre" 2>/dev/null \
        || { echo "nube: sin acceso a $NUBE_VOLCADO (VPN caida o nube destruida): se omite"; continue; }
    fi
    gzip -t "$tmp/$nombre" || { echo "AVISO: volcado $origen corrupto"; continue; }
    (cd "$tmp" && sha256sum "$nombre" > "$nombre.sha256")
    smb "cd portal; lcd $tmp; put $nombre; put $nombre.sha256" >/dev/null
    echo "volcado $nombre ($(du -h "$tmp/$nombre" | cut -f1)) subido a $RECURSO/portal"
    smb "cd portal; ls portal-$origen-*.sql.gz" | awk '{print $1}' | grep "^portal-$origen-" | sort | head -n -"$GUARDAR" \
      | while read -r viejo; do smb "cd portal; del $viejo; del $viejo.sha256" >/dev/null; echo "retencion: borrado $viejo"; done
    hecho=$((hecho+1))
  done
  [ "$hecho" -gt 0 ]
}

portal_prueba() {   # restaura el ultimo volcado en un PostgreSQL temporal (sin red, desechable) y cuenta filas
  local ultimo tmp lotes eventos c=raiz-prueba-restauracion
  ultimo=$(smb "cd portal; ls portal-*.sql.gz" | awk '{print $1}' | grep '^portal-' | sort -t- -k3 | tail -n1)
  [ -n "$ultimo" ] || { echo "no hay volcados del portal"; exit 1; }
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"; docker rm -f '"$c"' >/dev/null 2>&1' RETURN
  smb "cd portal; lcd $tmp; get $ultimo; get $ultimo.sha256" >/dev/null
  (cd "$tmp" && sha256sum -c --quiet "$ultimo.sha256") && echo "suma SHA256 correcta: $ultimo"
  # No depende del portal de ctl01 (puede estar detenido si el portal vive en la nube).
  docker rm -f $c >/dev/null 2>&1 || true
  docker run -d --rm --name $c --network none --memory 128m -e POSTGRES_HOST_AUTH_METHOD=trust \
    -e POSTGRES_USER=portal -e POSTGRES_DB=prueba_restauracion postgres:17-alpine >/dev/null
  # TCP: el servidor temporal de la inicializacion solo escucha por socket
  for _ in $(seq 30); do docker exec $c pg_isready -q -h 127.0.0.1 -U portal -d prueba_restauracion 2>/dev/null && break; sleep 1; done
  gunzip -c "$tmp/$ultimo" | docker exec -i $c psql -q -v ON_ERROR_STOP=1 -U portal -d prueba_restauracion >/dev/null
  lotes=$(docker exec $c psql -tA -U portal -d prueba_restauracion -c "SELECT count(*) FROM lotes")
  eventos=$(docker exec $c psql -tA -U portal -d prueba_restauracion -c "SELECT count(*) FROM eventos")
  echo "restaurado en base temporal: lotes=$lotes eventos=$eventos"
  [ "$lotes" -gt 0 ]
}

restaurar_prueba() {   # descarga el ultimo, verifica su suma y compara con los archivos actuales
  local ultimo tmp distintos
  ultimo=$(ultimo_respaldo)
  [ -n "$ultimo" ] || { echo "no hay respaldos"; exit 1; }
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  smb "cd ctl01; lcd $tmp; get $ultimo; get $ultimo.sha256" >/dev/null
  (cd "$tmp" && sha256sum -c --quiet "$ultimo.sha256") && echo "suma SHA256 correcta: $ultimo"
  install -d "$tmp/restaurado"
  tar -C "$tmp/restaurado" -xzf "$tmp/$ultimo"
  echo "archivos restaurados: $(find "$tmp/restaurado" -type f | wc -l)"
  # La configuracion no cambia entre respaldos; los buzones si (por eso se excluyen de la comparacion).
  distintos=$(diff -rq --exclude=mail-data --exclude=mail-state --exclude=postgres --exclude=caddy "$tmp/restaurado${ORIGEN}" "$ORIGEN" | wc -l)
  echo "diferencias en configuracion respecto a $ORIGEN: $distintos"
  [ "$distintos" -eq 0 ]
}

restaurar() {   # sustituye /opt/raiz por un respaldo; la version actual queda en /opt/raiz.antes-<fecha>
  local nombre=${1:-} tmp p antes
  [ -n "$nombre" ] || nombre=$(ultimo_respaldo)
  [ -n "$nombre" ] || { echo "no hay respaldos"; exit 1; }
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  smb "cd ctl01; lcd $tmp; get $nombre; get $nombre.sha256" >/dev/null
  (cd "$tmp" && sha256sum -c --quiet "$nombre.sha256") || { echo "SHA256 incorrecta: no se restaura"; exit 1; }
  echo "suma SHA256 correcta: $nombre"
  for p in $PILAS; do [ -f "$ORIGEN/$p/compose.yaml" ] && (cd "$ORIGEN/$p" && "${DC[@]}" down >/dev/null 2>&1) && echo "detenido: $p"; done
  antes="$ORIGEN.antes-$(date +%Y%m%d-%H%M%S)"
  [ -d "$ORIGEN" ] && mv "$ORIGEN" "$antes" && echo "copia de seguridad local: $antes"
  tar -C / -xzf "$tmp/$nombre"
  # Los datos vivos del portal no van en el tar: se devuelven los actuales (su respaldo es el volcado).
  for p in postgres caddy; do [ -d "$antes/portal/$p" ] && mv "$antes/portal/$p" "$ORIGEN/portal/$p"; done
  for p in correo monitoreo portal; do [ -f "$ORIGEN/$p/compose.yaml" ] && (cd "$ORIGEN/$p" && "${DC[@]}" up -d >/dev/null 2>&1) && echo "arrancado: $p"; done
  echo "restaurado: $nombre (los correos recibidos despues de ese respaldo quedan en $antes)"
}

portal_restaurar() {   # devuelve un volcado a la base VIVA del portal de ctl01 (lo que 'restaurar' no hace)
  local nombre=${1:-} tmp lotes eventos
  [ -n "$nombre" ] || nombre=$(smb "cd portal; ls portal-lab-*.sql.gz" | awk '{print $1}' | grep '^portal-lab-' | sort | tail -n1)
  [ -n "$nombre" ] || { echo "no hay volcados del portal"; exit 1; }
  [ "$(docker inspect -f '{{.State.Running}}' raiz-portal-db-1 2>/dev/null)" = true ] \
    || { echo "la base del portal no corre en ctl01: nada que restaurar"; exit 1; }
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  smb "cd portal; lcd $tmp; get $nombre; get $nombre.sha256" >/dev/null
  (cd "$tmp" && sha256sum -c --quiet "$nombre.sha256") || { echo "SHA256 incorrecta: no se restaura"; exit 1; }
  echo "suma SHA256 correcta: $nombre"
  # La aplicacion se detiene para que no escriba mientras se sustituyen las tablas; la base sigue arriba.
  docker stop raiz-portal-app-1 >/dev/null 2>&1 && echo "detenido: raiz-portal-app-1"
  # El volcado se genera con 'pg_dump --clean --if-exists': borra y recrea sus propias tablas.
  gunzip -c "$tmp/$nombre" | docker exec -i raiz-portal-db-1 psql -q -v ON_ERROR_STOP=1 -U portal -d trazabilidad >/dev/null
  docker start raiz-portal-app-1 >/dev/null 2>&1 && echo "arrancado: raiz-portal-app-1"
  lotes=$(docker exec raiz-portal-db-1 psql -tA -U portal -d trazabilidad -c "SELECT count(*) FROM lotes")
  eventos=$(docker exec raiz-portal-db-1 psql -tA -U portal -d trazabilidad -c "SELECT count(*) FROM eventos")
  echo "restaurado $nombre en la base viva: lotes=$lotes eventos=$eventos"
  [ "$lotes" -gt 0 ]
}

case ${1:-} in
  respaldar) respaldar ;;
  restaurar-prueba) restaurar_prueba ;;
  restaurar) restaurar "${2:-}" ;;
  portal-restaurar) portal_restaurar "${2:-}" ;;
  portal) portal ;;
  portal-prueba) portal_prueba ;;
  *) echo "Uso: $0 respaldar | restaurar-prueba | restaurar [nombre.tar.gz] | portal | portal-prueba | portal-restaurar [nombre.sql.gz]" >&2; exit 2 ;;
esac
