#!/usr/bin/env bash
# Instalado en hq-xal-ctl01 como /usr/local/sbin/raiz-respaldo. Respalda /opt/raiz (correo, DNS,
# monitoreo) en el recurso SMB "respaldos" del NAS y conserva los ultimos $GUARDAR.
# Uso: raiz-respaldo respaldar | restaurar-prueba | restaurar [nombre.tar.gz]
# Credenciales en /root/raiz-respaldo.cred (formato smbclient -A, permisos 600).
set -euo pipefail
NAS=${NAS:-10.10.17.12}
RECURSO=//$NAS/respaldos
CRED=/root/raiz-respaldo.cred
ORIGEN=/opt/raiz
GUARDAR=7
smb() { smbclient "$RECURSO" -A "$CRED" -m SMB3 -c "$1"; }
PILAS="monitoreo correo"   # orden de parada; el arranque va al reves
if docker compose version >/dev/null 2>&1; then DC=(docker compose); else DC=(docker-compose); fi
ultimo_respaldo() { smb "cd ctl01; ls ctl01-raiz-*.tar.gz" | awk '{print $1}' | grep '^ctl01-raiz-' | sort | tail -n1; }

respaldar() {
  local nombre tmp
  nombre="ctl01-raiz-$(date +%Y%m%d-%H%M%S).tar.gz"
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN
  tar --warning=no-file-ignored -C / -czf "$tmp/$nombre" "${ORIGEN#/}"   # los sockets se recrean solos
  (cd "$tmp" && sha256sum "$nombre" > "$nombre.sha256")
  smb "mkdir ctl01" >/dev/null 2>&1 || true
  smb "cd ctl01; lcd $tmp; put $nombre; put $nombre.sha256" >/dev/null
  echo "respaldo $nombre ($(du -h "$tmp/$nombre" | cut -f1)) subido a $RECURSO/ctl01"
  # Retencion: borra los mas antiguos (los nombres llevan fecha y se ordenan solos).
  smb "cd ctl01; ls ctl01-raiz-*.tar.gz" | awk '{print $1}' | grep '^ctl01-raiz-' | sort | head -n -"$GUARDAR" \
    | while read -r viejo; do smb "cd ctl01; del $viejo; del $viejo.sha256" >/dev/null; echo "retencion: borrado $viejo"; done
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
  distintos=$(diff -rq --exclude=mail-data --exclude=mail-state "$tmp/restaurado${ORIGEN}" "$ORIGEN" | wc -l)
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
  for p in correo monitoreo; do [ -f "$ORIGEN/$p/compose.yaml" ] && (cd "$ORIGEN/$p" && "${DC[@]}" up -d >/dev/null 2>&1) && echo "arrancado: $p"; done
  echo "restaurado: $nombre (los correos recibidos despues de ese respaldo quedan en $antes)"
}

case ${1:-} in
  respaldar) respaldar ;;
  restaurar-prueba) restaurar_prueba ;;
  restaurar) restaurar "${2:-}" ;;
  *) echo "Uso: $0 respaldar | restaurar-prueba | restaurar [nombre.tar.gz]" >&2; exit 2 ;;
esac
