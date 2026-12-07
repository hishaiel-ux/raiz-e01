#!/usr/bin/env bash
# Descarga y verifica las ISOs de la Capa 0 (no van en el repositorio: pesan 2,5 GB y son de terceros).
# Uso: isos.sh comprobar   (solo lectura: OK si existe con la SHA256 fijada aqui)
#      isos.sh descargar   (descarga lo que falte o no coincida, de las fuentes oficiales, y lo verifica)
# Las sumas estan fijadas en el codigo: una ISO alterada o una version distinta no se acepta.
set -euo pipefail
DIR=${ISOS:-$HOME/isos}

# nombre|sha256|url1 url2 ...  (la segunda URL cubre el paso de Debian a 'archive' cuando sale otra version)
ISOS_LISTA=(
  "debian-13.8.0-amd64-netinst.iso|3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e|https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso https://cdimage.debian.org/cdimage/archive/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
  "proxmox-ve_9.3-1.iso|cc4fc97b9ac3a5712ad5b665195753571923a18e11f5c2ebb113fdc29a50bd36|https://enterprise.proxmox.com/iso/proxmox-ve_9.3-1.iso"
)

valida() { [ -f "$1" ] && [ "$(sha256sum "$1" | cut -d' ' -f1)" = "$2" ]; }

comprobar() {
  local e n s f=0
  for e in "${ISOS_LISTA[@]}"; do
    IFS='|' read -r n s _ <<<"$e"
    if valida "$DIR/$n" "$s"; then echo "OK    ISO $n (SHA256 verificada)"
    elif [ -f "$DIR/$n" ]; then echo "FALLA ISO $n: la SHA256 no coincide (archivo alterado o incompleto)"; f=1
    else echo "FALTA ISO $n (make isos la descarga)"; f=1; fi
  done
  return $f
}

descargar() {
  local e n s urls u ok
  mkdir -p "$DIR"
  for e in "${ISOS_LISTA[@]}"; do
    IFS='|' read -r n s urls <<<"$e"
    if valida "$DIR/$n" "$s"; then echo "OK    ISO $n ya estaba"; continue; fi
    ok=0
    for u in $urls; do
      echo "descargando $n de $u"
      # -C - retoma una descarga cortada; .part evita dejar una ISO a medias con su nombre final
      if curl -fL --retry 3 -C - -o "$DIR/$n.part" "$u"; then
        if valida "$DIR/$n.part" "$s"; then mv "$DIR/$n.part" "$DIR/$n"; ok=1; echo "OK    ISO $n (SHA256 verificada)"; break; fi
        echo "AVISO: SHA256 distinta en $u; se descarta"; rm -f "$DIR/$n.part"
      fi
    done
    [ $ok = 1 ] || { echo "ERROR: no se pudo obtener $n verificada" >&2; exit 1; }
  done
}

case ${1:-} in
  comprobar|descargar) "$1" ;;
  *) sed -n '2,5p' "$0" >&2; exit 2 ;;
esac
