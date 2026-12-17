# shellcheck shell=bash
# Esperar a que cloud-init termine DENTRO de una invitada antes de instalar nada en ella.
#
# Por que: una invitada recien creada por 'make up' abre SSH mucho antes de estar lista; por dentro
# cloud-init sigue instalando paquetes. Quien entra entonces se encuentra el candado de apt tomado y
# muere con "Could not get lock /var/lib/dpkg/lock-frontend ... held by process N (apt-get)".
# Paso en el ensayo del 17-dic-2026 y estaba anotado como defecto abierto desde el 16.
#
# Uso:  . "$RAIZ/configuracion/esperar-cloudinit.sh"
#       esperar_cloudinit en ctl01 || morir "cloud-init de ctl01 sigue corriendo"
#
# $1 = nombre de la funcion que ejecuta ordenes en la invitada (en, en_ldap, en_cliente...)
# $2 = etiqueta para los mensajes
# ESPERA_CLOUDINIT = segundos de paciencia (900 por defecto)
esperar_cloudinit() {
  local ejecutar=$1 etiqueta=${2:-la invitada} limite=${ESPERA_CLOUDINIT:-900}
  local salida
  # 'cloud-init status --wait' bloquea hasta que termina. Devuelve 2 cuando acabo con avisos
  # recuperables, que NO es un fallo: por eso se mira el texto y no el codigo de salida.
  salida=$("$ejecutar" "command -v cloud-init >/dev/null 2>&1 || { echo 'status: done'; exit 0; }
           timeout $limite sudo -n cloud-init status --wait >/dev/null 2>&1
           cloud-init status 2>/dev/null" 2>/dev/null)
  case $salida in
    *'status: done'*) return 0 ;;
    *) echo "ERROR cloud-init de $etiqueta no ha terminado tras ${limite}s (${salida:-sin respuesta});" \
            "apt sigue ocupado y el despliegue fallaria" >&2; return 1 ;;
  esac
}
