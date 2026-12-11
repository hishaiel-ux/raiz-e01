#!/usr/bin/env bash
# Descarga y verifica las ISOs de la Capa 0 (no van en el repositorio: pesan 2,5 GB y son de terceros).
# Uso: isos.sh comprobar   (solo lectura: OK si existe con la SHA256 fijada aqui)
#      isos.sh descargar   (descarga lo que falte o no coincida, de las fuentes oficiales, y lo verifica)
# Las sumas estan fijadas en el codigo: una ISO alterada o una version distinta no se acepta.
set -euo pipefail
DIR=${ISOS:-$HOME/isos}

# nombre|sha256|url1 url2 ...  Debian: primero mirrors oficiales de debian-cd cercanos a America (cdimage
# redirige a Suecia y desde Mexico corta las conexiones largas), luego cdimage y al final 'archive' para
# cuando salga otra version. La SHA256 fijada vale igual para cualquier mirror.
ISOS_LISTA=(
  "debian-13.8.0-amd64-netinst.iso|3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e|https://mirrors.edge.kernel.org/debian-cd/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso https://mirrors.ocf.berkeley.edu/debian-cd/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso https://cdimage.debian.org/cdimage/release/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso https://cdimage.debian.org/cdimage/archive/13.8.0/amd64/iso-cd/debian-13.8.0-amd64-netinst.iso"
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
  local e n s urls u ok intento rc
  mkdir -p "$DIR"
  for e in "${ISOS_LISTA[@]}"; do
    IFS='|' read -r n s urls <<<"$e"
    if valida "$DIR/$n" "$s"; then echo "OK    ISO $n ya estaba"; continue; fi
    ok=0
    # Un .part ya completo (corte justo al final) se acepta sin volver a descargar.
    if valida "$DIR/$n.part" "$s"; then mv "$DIR/$n.part" "$DIR/$n"; echo "OK    ISO $n (SHA256 verificada)"; continue; fi
    for u in $urls; do
      # Hasta 5 intentos por URL: un corte de TLS (curl 56) o una descarga colgada (<10 KB/s en 60 s, curl 28)
      # no los cubre --retry, asi que se reintenta aqui. Ver la lista de mirrors arriba.
      # -C - retoma desde lo ya bajado; .part evita dejar una ISO a medias con su nombre final.
      for intento in 1 2 3 4 5; do
        echo "descargando $n de $u (intento $intento/5)"
        rc=0
        curl -fL --retry 3 --retry-delay 5 --speed-limit 10240 --speed-time 60 -C - -o "$DIR/$n.part" "$u" || rc=$?
        if [ $rc = 0 ]; then
          if valida "$DIR/$n.part" "$s"; then mv "$DIR/$n.part" "$DIR/$n"; ok=1; echo "OK    ISO $n (SHA256 verificada)"; fi
          [ $ok = 1 ] || { echo "AVISO: SHA256 distinta en $u; se descarta"; rm -f "$DIR/$n.part"; }
          break
        fi
        # 22 = error HTTP (p. ej. 404): no existe en esta URL, se pasa a la siguiente.
        [ $rc = 22 ] && break
        sleep 5
      done
      [ $ok = 1 ] && break
    done
    [ $ok = 1 ] || { echo "ERROR: no se pudo obtener $n verificada" >&2; exit 1; }
  done
}

case ${1:-} in
  comprobar|descargar) "$1" ;;
  *) sed -n '2,5p' "$0" >&2; exit 2 ;;
esac
