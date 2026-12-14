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
  default     = "2026-12-17"
  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.expira))
    error_message = "Formato AAAA-MM-DD."
  }
}

variable "ubicacion" {
  description = "Region de Azure. Azure for Students limita las regiones por politica: ajustala si la creacion falla con RequestDisallowedByAzure (07-12-2026: permitidas northcentralus, belgiumcentral, swedencentral, brazilsouth, norwayeast)."
  type        = string
  default     = "northcentralus"
}

variable "tamano_vm" {
  description = "Tamano de la VM. B2als_v2 (2 vCPU AMD, 4 GiB): hub WireGuard de las 4 sedes + Keycloak + portal + Gatus (sedes/LEEME.md). Sale del plan gratuito (B2ats_v2, 1 GiB, si entra en las 750 h): unos USD 0.04/h, ~USD 5 hasta el miercoles 16-12; verificar con 'az vm list-skus' y la factura (E8)."
  type        = string
  default     = "Standard_B2als_v2"
}

variable "gw01_redes" {
  description = "Redes que el hub enruta hacia gw01 (Xalapa). 10.10.0.0/16 = laboratorio en un solo equipo; 10.10.0.0/20 = arquitectura distribuida (las otras sedes las agrega sedes/nube/hub.sh)"
  type        = string
  default     = "10.10.0.0/16"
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
  description = "Llave publica WireGuard de gw01 (es publica). nube.sh la lee del gw01 de este equipo; el valor fijo es el del equipo original"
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
