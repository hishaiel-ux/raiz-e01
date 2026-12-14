#!/usr/bin/env bash
# Crea o completa ~/.raiz_secrets.env (FUERA del repositorio, permisos 600) sin mostrar ningun valor.
# Uso: secretos.sh completar   (solo agrega lo que falta o sigue con el marcador de .env.example; nunca cambia un valor real)
#      secretos.sh comprobar   (solo lectura: dice que variables faltan, sin imprimir valores)
# Genera: contrasena de raizadmin y frase de cifrado del estado de OpenTofu (aleatorias). El token de la API
# lo escribe 'pve.sh api' con GUARDAR=<archivo>. Las variables de la nube (ARM_*, TF_VAR_admin_cidr...) no se tocan.
set -euo pipefail
F=${SECRETS:-$HOME/.raiz_secrets.env}
LLAVE_PUB=${LLAVE_PUB:-$HOME/.ssh/id_ed25519.pub}
VARS="PROXMOX_VE_ENDPOINT PROXMOX_VE_INSECURE TF_VAR_vm_default_password TF_VAR_ssh_public_key TF_ENCRYPTION PROXMOX_VE_API_TOKEN"

morir() { echo "ERROR: $*" >&2; exit 1; }
# Falta si no hay linea 'export VAR=' o si conserva un marcador de la plantilla.
falta() { ! grep -q "^export $1=" "$F" 2>/dev/null || grep -q "^export $1=.*\(<SECRETO>\|AAAA\.\.\.\)" "$F"; }
poner() {   # $1 = variable, $2 = linea completa 'export VAR=...'
  local t; t=$(mktemp "$F.XXXX")
  { grep -v "^export $1=" "$F" || true; printf '%s\n' "$2"; } > "$t"
  chmod 600 "$t"; mv "$t" "$F"
  echo "CAMBIO $1 (valor no mostrado)"
}

# TF_VAR_ssh_public_key debe ser una llave que ESTE equipo puede usar (ssh-agent o LLAVE_PUB): si el archivo se
# copio de otro equipo, las VMs reciben una llave ajena y todo SSH posterior falla (laptop, 10-12).
llave_propia() {
  local var mias
  var=$( ( set +u; # shellcheck disable=SC1090
           . "$F"; printf '%s\n' "${TF_VAR_ssh_public_key:-}" ) | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')
  mias=$( { ssh-add -L 2>/dev/null || true; cat "$LLAVE_PUB" 2>/dev/null || true; } | ssh-keygen -lf - 2>/dev/null | awk '{print $2}')
  [ -n "$var" ] && grep -qxF "$var" <<<"$mias"
}

comprobar() {
  local v f=0
  [ -f "$F" ] || { echo "FALTA $F"; return 1; }
  [ "$(stat -c %a "$F")" = 600 ] || { echo "FALLA permisos de $F (deben ser 600)"; f=1; }
  for v in $VARS; do if falta "$v"; then echo "FALTA $v"; f=1; else echo "OK    $v"; fi; done
  if ! falta TF_VAR_ssh_public_key && ! llave_propia; then echo "FALLA TF_VAR_ssh_public_key no es una llave de este equipo"; f=1; fi
  return $f
}

completar() {
  umask 077
  [ -f "$F" ] || { echo "# Secretos del laboratorio RAIZ. Generado por secretos.sh; NO va al repositorio." > "$F"; echo "CREADO $F"; }
  chmod 600 "$F"
  falta PROXMOX_VE_ENDPOINT && poner PROXMOX_VE_ENDPOINT 'export PROXMOX_VE_ENDPOINT="https://10.10.15.10:8006/"'
  falta PROXMOX_VE_INSECURE && poner PROXMOX_VE_INSECURE 'export PROXMOX_VE_INSECURE="true"'
  if falta TF_VAR_vm_default_password; then
    poner TF_VAR_vm_default_password "export TF_VAR_vm_default_password=\"$(openssl rand -base64 18 | tr -d '/+=')\""
  fi
  if falta TF_VAR_ssh_public_key; then
    [ -f "$LLAVE_PUB" ] || morir "no esta la llave publica $LLAVE_PUB"
    poner TF_VAR_ssh_public_key "export TF_VAR_ssh_public_key=\"$(head -n1 "$LLAVE_PUB")\""
  fi
  # Cifrado del estado (pbkdf2 + AES-GCM). Solo se genera si falta: cambiarlo dejaria ilegible un estado existente.
  if falta TF_ENCRYPTION; then
    local p; p=$(openssl rand -hex 24)
    poner TF_ENCRYPTION "export TF_ENCRYPTION=\$'key_provider \"pbkdf2\" \"raiz\" {\\n  passphrase = \"$p\"\\n}\\nmethod \"aes_gcm\" \"raiz\" {\\n  keys = key_provider.pbkdf2.raiz\\n}\\nstate {\\n  method = method.aes_gcm.raiz\\n}\\nplan {\\n  method = method.aes_gcm.raiz\\n}'"
  fi
  # shellcheck disable=SC1090
  ( set +u; . "$F" ) || morir "$F no se puede cargar con bash"
  llave_propia || morir "TF_VAR_ssh_public_key de $F no es una llave de este equipo (¿archivo copiado de otro?).
       Las VMs la recibirian y no se podria entrar. Corrigela sin mostrarla:
       sed -i \"s|^export TF_VAR_ssh_public_key=.*|export TF_VAR_ssh_public_key=\\\"\$(cat $LLAVE_PUB)\\\"|\" $F"
  echo "OK    $F completo salvo lo que diga 'comprobar' (el token de la API lo agrega pve.sh api)"
}

case ${1:-} in
  comprobar|completar) "$1" ;;
  *) sed -n '2,6p' "$0" >&2; exit 2 ;;
esac
