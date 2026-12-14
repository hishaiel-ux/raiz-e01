#!/usr/bin/env bash
# Herramientas del anfitrion que no vienen en Debian, con version y SHA256 fijadas en el codigo.
# Uso: herramientas.sh comprobar   (solo lectura)
#      herramientas.sh instalar    (descarga lo que falte de la fuente oficial, verifica y instala; pide sudo)
# VirtualBox no se instala aqui (repositorio de Oracle y modulo del kernel): ver README §1.
set -euo pipefail

# nombre|version|sha256|url
LISTA=(
  "tofu|1.13.10|7388eba23a42216eb43baf9dcfdb9c2029ecfe644f5395b13e76beb6546980fd|https://github.com/opentofu/opentofu/releases/download/v1.13.10/tofu_1.13.10_amd64.deb"
  "gitleaks|8.16.0|f8d4fabedaeaabd2a3e7e7b96394b8ddeff0be32941a1719aedee08fc8678601|https://github.com/gitleaks/gitleaks/releases/download/v8.16.0/gitleaks_8.16.0_linux_x64.tar.gz"
  "proxmox-auto-install-assistant|9.2.9|ceb1a220ec03d5287f2826fffaa963543bec830fbccaa2eafd0a5d4304de5b75|http://download.proxmox.com/debian/pve/dists/trixie/pve-no-subscription/binary-amd64/proxmox-auto-install-assistant_9.2.9_amd64.deb"
)
# Por que cada una: tofu (make up), gitleaks (hook de commits y make secrets-scan),
# proxmox-auto-install-assistant (hv.sh iso: Proxmox desatendido; el .deb solo depende de bibliotecas de Debian 13).

comprobar() {
  local e n v f=0
  for e in "${LISTA[@]}"; do
    IFS='|' read -r n v _ <<<"$e"
    if command -v "$n" >/dev/null; then echo "OK    $n"
    else echo "FALTA $n $v (make herramientas)"; f=1; fi
  done
  return $f
}

instalar() {
  local e n v s u tmp a
  tmp=$(mktemp -d)
  # shellcheck disable=SC2064  # la ruta se fija ahora: al salir, 'tmp' (local) ya no existe
  trap "rm -rf '$tmp'" EXIT
  chmod 755 "$tmp"   # apt descarga como _apt: necesita leer el .deb
  for e in "${LISTA[@]}"; do
    IFS='|' read -r n v s u <<<"$e"
    if command -v "$n" >/dev/null; then echo "OK    $n ya estaba"; continue; fi
    a="$tmp/$(basename "$u")"
    echo "descargando $n $v"
    curl -fL --retry 3 --retry-delay 5 -o "$a" "$u"
    [ "$(sha256sum "$a" | cut -d' ' -f1)" = "$s" ] || { echo "ERROR: SHA256 distinta para $n; no se instala" >&2; exit 1; }
    chmod 644 "$a"
    case $a in
      *.deb)    sudo apt-get install -y "$a" ;;
      *.tar.gz) tar -xzf "$a" -C "$tmp" "$n" && sudo install -m 755 "$tmp/$n" /usr/local/bin/"$n" ;;
    esac
    echo "OK    $n $v (SHA256 verificada)"
  done
}

case ${1:-} in
  comprobar|instalar) "$1" ;;
  *) sed -n '2,5p' "$0" >&2; exit 2 ;;
esac
