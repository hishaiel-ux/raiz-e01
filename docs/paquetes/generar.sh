#!/usr/bin/env bash
# shellcheck disable=SC2016
# Genera docs/paquetes/integrante-N.md: encabezado (instrucciones + pasos) + su parte de docs/reparto.md
# + copia literal de los documentos que necesita. Para quien usa una IA de chat sin acceso al repositorio.
# Uso: make contexto  (idempotente; no lee secretos: solo archivos versionados en Git)
set -euo pipefail
cd "$(dirname "$0")/../.."
D=docs/paquetes

# seccion ARCHIVO "inicio" "fin": desde la linea que empieza por inicio hasta antes de la que empieza por fin
seccion() { awk -v a="$2" -v b="$3" 'index($0,a)==1{p=1} p&&index($0,b)==1&&index($0,a)!=1{exit} p' "$1"; }

anexo() {   # copia literal de un archivo versionado
  git ls-files --error-unmatch "$1" >/dev/null 2>&1 || { echo "no versionado: $1" >&2; exit 1; }
  printf '\n\n---\n\n# ANEXO: `%s`\n\n' "$1"
  cat "$1"
}

paquete() {   # N archivos...
  local n=$1; shift
  {
    cat "$D/encabezados/integrante-$n.md"
    printf '\n\n---\n\n# Tu parte de `docs/reparto.md`\n\n'
    seccion docs/reparto.md '## Reglas comunes' '## Integrante 1'
    seccion docs/reparto.md "## Integrante $n " '## '
    for f in "$@"; do anexo "$f"; done
  } > "$D/integrante-$n.md"
  printf '%s  %6s bytes\n' "$D/integrante-$n.md" "$(wc -c < "$D/integrante-$n.md")"
}

paquete 2 README.md docs/referencia/requisitos.md docs/adr/ADR-05-nube.md docs/vpn-nube.md
{ printf '\n\n---\n\n# ANEXO: bitácora del integrante 1, §29-§30 (VPN y Keycloak)\n\n'
  seccion docs/bitacora/bitacora-01.md '## 29.' '## Resumen de incidentes'; } >> "$D/integrante-2.md"

paquete 3 README.md docs/runbook.md Makefile docs/adr/ADR-01-plataforma-virtualizacion.md \
  docs/adr/ADR-02-aprovisionamiento.md docs/adr/ADR-03-configuracion.md docs/adr/ADR-04-contenedores.md \
  docs/bitacora/bitacora-01.md .env.example
{ printf '\n\n---\n\n# ANEXO: archivos del repositorio (`git ls-files`)\n\n```\n'
  git ls-files; printf '```\n'; } >> "$D/integrante-3.md"

paquete 4 docs/referencia/requisitos.md docs/adr/ADR-0{1,2,3,4,5,6}-*.md docs/as-built.md docs/defensa.md docs/runbook.md
