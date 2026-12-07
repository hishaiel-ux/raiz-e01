variable "equipo" {
  description = "Clave del equipo (F p.7)"
  type        = string
  default     = "e01"
}

variable "responsable" {
  description = "Matricula del responsable (etiqueta obligatoria, F p.7)"
  type        = string
  validation {
    condition     = length(var.responsable) > 0
    error_message = "Define TF_VAR_responsable con tu matricula."
  }
}

variable "expira" {
  description = "Fecha AAAA-MM-DD en que los recursos deben haberse destruido (etiqueta obligatoria)"
  type        = string
  default     = "2026-12-31"
  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.expira))
    error_message = "Formato AAAA-MM-DD."
  }
}

variable "ubicacion" {
  description = "Region de Azure. Azure for Students limita las regiones por politica: ajustala si la creacion falla con RequestDisallowedByPolicy."
  type        = string
  default     = "southcentralus"
}

variable "tamano_vm" {
  description = "Tamano de la VM. B1s (1 vCPU, 1 GiB) entra en las 750 h/mes gratuitas de la suscripcion de estudiante."
  type        = string
  default     = "Standard_B1s"
}

variable "admin_cidr" {
  description = "IP publica desde la que se administra por SSH, en CIDR (p. ej. 201.1.2.3/32). Nunca 0.0.0.0/0."
  type        = string
  validation {
    condition     = can(cidrhost(var.admin_cidr, 0)) && !startswith(var.admin_cidr, "0.0.0.0")
    error_message = "Usa tu IP publica con /32; SSH abierto a Internet no esta permitido (P p.9)."
  }
}

variable "ssh_public_key" {
  description = "Llave publica para raizadmin (la misma de TF_VAR_ssh_public_key del laboratorio)"
  type        = string
}

variable "gw01_wg_pubkey" {
  description = "Llave publica WireGuard de gw01 (gw01.sh vpn la muestra; es publica)"
  type        = string
  default     = "Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs="
}

variable "correo_presupuesto" {
  description = "Correo para la alerta de presupuesto (vacio = sin alerta)"
  type        = string
  default     = ""
}

variable "presupuesto_usd" {
  description = "Tope mensual de la alerta de gasto del grupo de recursos (X6)"
  type        = number
  default     = 10
}

variable "imagen" {
  description = "Imagen Debian 13 del Marketplace de Azure (publicada por Debian)"
  type        = map(string)
  default = {
    publisher = "Debian"
    offer     = "debian-13"
    sku       = "13-gen2"
    version   = "latest"
  }
}
