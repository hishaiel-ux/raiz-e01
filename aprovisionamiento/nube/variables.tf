variable "responsable" {
  description = "Matrícula del responsable (etiqueta obligatoria)."
  type        = string
}

variable "expira" {
  description = "Fecha de expiración AAAA-MM-DD (etiqueta obligatoria)."
  type        = string
  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.expira))
    error_message = "Usa el formato AAAA-MM-DD."
  }
}

variable "equipo" {
  type    = string
  default = "e01"
}

variable "ubicacion" {
  description = "Región de Azure. Azure for Students limita las regiones: ver `az account list-locations`."
  type        = string
  default     = "mexicocentral"
}

variable "tamano_vm" {
  type    = string
  default = "Standard_B1s"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "ip_admin_cidr" {
  description = "Tu IP pública en CIDR (ej. 201.1.2.3/32) para abrir SSH. Vacío = SSH cerrado."
  type        = string
  default     = ""
}

variable "acme_ca" {
  description = "CA de ACME. Usa la de staging para pruebas repetidas (evita límites de Let's Encrypt)."
  type        = string
  default     = "https://acme-v02.api.letsencrypt.org/directory"
}

variable "imagen" {
  type = object({ publisher = string, offer = string, sku = string })
  default = {
    publisher = "Debian"
    offer     = "debian-13"
    sku       = "13-gen2"
  }
}
