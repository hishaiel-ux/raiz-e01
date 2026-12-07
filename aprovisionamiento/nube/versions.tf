# Nube publica (U7): portal de trazabilidad en Azure. Estado local cifrado con TF_ENCRYPTION (igual que el
# laboratorio, ADR-02). Credenciales: 'az login' (o ARM_* del principal de servicio) fuera del repositorio.
terraform {
  required_version = ">= 1.7.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {
    resource_group {
      # 'tofu destroy' debe poder borrar el grupo aunque Azure haya creado recursos auxiliares dentro (C3).
      prevent_deletion_if_contains_resources = false
    }
  }
  # Cuentas de estudiante: no intentar registrar todos los proveedores de recursos.
  resource_provider_registrations = "core"
}
