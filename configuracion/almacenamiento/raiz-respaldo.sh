#!/usr/bin/env bash
# Instalado en hq-xal-ctl01 como /usr/local/sbin/raiz-respaldo. Respalda /opt/raiz (correo, DNS,
# monitoreo) en el recurso SMB "respaldos" del NAS y conserva los ultimos $GUARDAR.
# Uso: raiz-respaldo respaldar | restaurar-prueba
# Credenciales en /root/raiz-respaldo.cred (formato smbclient -A, permisos 600).
set -euo pipefail
NAS=${NAS:-10.10.17.12}
RECURSO=//$NAS/respaldos
CRED=/root/raiz-respaldo.cred
ORIGEN=/opt/raiz
GUARDAR=7
smb() { smbclient "$RECURSO" -A "$CRED" -m SMB3 -c "$1"; }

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
  ultimo=$(smb "cd ctl01; ls ctl01-raiz-*.tar.gz" | awk '{print $1}' | grep '^ctl01-raiz-' | sort | tail -n1)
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

case ${1:-} in
  respaldar) respaldar ;;
  restaurar-prueba) restaurar_prueba ;;
  *) echo "Uso: $0 respaldar | restaurar-prueba" >&2; exit 2 ;;
esac
