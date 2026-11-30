#!/usr/bin/env bash
# Crea o destruye el despliegue en Azure y guarda la salida como evidencia.
#   ./nube.sh crear      tofu apply + espera a que https://<fqdn>/health responda
#   ./nube.sh destruir   tofu destroy + comprueba que no queda nada
# Requisitos: tofu, az (az login), terraform.tfvars (copia de terraform.tfvars.example).
# Este script NO toca el laboratorio (no usa make/tofu del Makefile de la raíz).
set -euo pipefail
cd "$(dirname "$0")"
EVID="../../docs/evidencias/nube"; mkdir -p "$EVID"
TS=$(date +%Y%m%d-%H%M%S)
accion="${1:-}"

[ -f terraform.tfvars ] || { echo "Falta terraform.tfvars (copia terraform.tfvars.example)"; exit 1; }
command -v tofu >/dev/null || { echo "Falta tofu"; exit 1; }
command -v az   >/dev/null || { echo "Falta az (Azure CLI)"; exit 1; }
az account show >/dev/null 2>&1 || { echo "Ejecuta: az login"; exit 1; }
export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"

case "$accion" in
  crear)
    LOG="$EVID/crear-$TS.log"
    {
      echo "# crear $(date -Is)  suscripción=$(az account show --query name -o tsv)"
      SECONDS=0
      tofu init -input=false
      tofu apply -auto-approve -input=false
      URL=$(tofu output -raw url)
      echo "# apply terminó en ${SECONDS}s; esperando HTTPS en $URL/health (cloud-init instala Docker y construye)"
      for i in $(seq 1 60); do
        if curl -fsS --max-time 5 "$URL/health" 2>/dev/null; then
          echo; echo "# portal en línea tras ${SECONDS}s"; break
        fi
        [ "$i" = 60 ] && { echo "# TIMEOUT esperando el portal"; exit 1; }
        sleep 10
      done
      echo "# cabeceras HTTPS:"; curl -sI "$URL" | head -5
      echo "# certificado:"
      echo | openssl s_client -connect "$(tofu output -raw fqdn):443" -servername "$(tofu output -raw fqdn)" 2>/dev/null \
        | openssl x509 -noout -issuer -subject -dates || true
      echo "# recursos creados:"; tofu state list
      echo "# URL pública: $URL"
    } 2>&1 | tee "$LOG"
    ;;
  destruir)
    LOG="$EVID/destruir-$TS.log"
    {
      echo "# destruir $(date -Is)"
      SECONDS=0
      RG=$(tofu output -raw grupo_de_recursos 2>/dev/null || echo "raiz-e01-nube-rg")
      tofu destroy -auto-approve -input=false
      echo "# destroy terminó en ${SECONDS}s"
      echo "# recursos en el estado (debe estar vacío):"; tofu state list || true
      echo "# ¿existe el grupo $RG en Azure? (debe decir false):"; az group exists -n "$RG"
      echo "# recursos con etiqueta proyecto=raiz restantes (debe estar vacío):"
      az resource list --tag proyecto=raiz --query "[].id" -o tsv
    } 2>&1 | tee "$LOG"
    ;;
  *) echo "Uso: $0 crear|destruir"; exit 1 ;;
esac
echo "Evidencia guardada en $LOG"
