variable "cpu_type_defecto" {
  description = "CPU de las VMs que no fijan cpu_type. kvm64 por estabilidad de la anidacion AMD (ADR-01, regla 4). Solo para probar otro equipo: TF_VAR_cpu_type_defecto=x86-64-v2-AES (laptop Intel, incidente 39)."
  type        = string
  default     = "kvm64"
}

variable "ssh_public_key" {
  type = string
}

variable "vm_default_password" {
  type      = string
  sensitive = true
}

variable "manage_ha" {
  type        = bool
  default     = false
  description = "Gestionar recursos HA desde OpenTofu (pendiente de verificar en PVE 9)"
}

variable "vms" {
  type = map(object({
    vm_id    = number
    node     = string
    os       = string
    cores    = number
    mem      = number
    disk_gb  = number
    vlan     = number
    ip       = string
    gw       = string
    ha       = bool
    enabled  = bool
    admin_ip = optional(string)
    cpu_type = optional(string) # sin valor: var.cpu_type_defecto
  }))
  default = {
    "hq-xal-ctl01"   = { vm_id = 100, node = "hq-xal-hv01", os = "linux", cores = 2, mem = 1024, disk_gb = 20, vlan = 1, ip = "10.10.1.20/24", gw = "10.10.1.1", ha = false, enabled = true, admin_ip = "10.10.15.20/24" }
    "hq-xal-ldap01"  = { vm_id = 101, node = "hq-xal-hv01", os = "linux", cores = 2, mem = 1024, disk_gb = 20, vlan = 1, ip = "10.10.1.10/24", gw = "10.10.1.1", ha = true, enabled = true }
    "hq-xal-idp01"   = { vm_id = 102, node = "hq-xal-hv02", os = "linux", cores = 2, mem = 2048, disk_gb = 20, vlan = 1, ip = "10.10.1.11/24", gw = "10.10.1.1", ha = true, enabled = true, cpu_type = "x86-64-v2-AES" } # Keycloak (UBI 9) exige x86-64-v2
    "hq-xal-mon01"   = { vm_id = 103, node = "hq-xal-hv02", os = "linux", cores = 2, mem = 2048, disk_gb = 25, vlan = 1, ip = "10.10.1.12/24", gw = "10.10.1.1", ha = false, enabled = false }
    "ben-coa-mail01" = { vm_id = 201, node = "hq-xal-hv01", os = "linux", cores = 2, mem = 1536, disk_gb = 25, vlan = 17, ip = "10.10.17.10/24", gw = "10.10.17.1", ha = true, enabled = false }
    "ben-hua-srv01"  = { vm_id = 301, node = "hq-xal-hv02", os = "linux", cores = 2, mem = 1024, disk_gb = 20, vlan = 33, ip = "10.10.33.10/24", gw = "10.10.33.1", ha = false, enabled = false }
    "ben-cor-dc01"   = { vm_id = 401, node = "hq-xal-hv02", os = "windows", cores = 2, mem = 2560, disk_gb = 0, vlan = 49, ip = "10.10.49.10/24", gw = "10.10.49.1", ha = true, enabled = false }
    "ben-cor-mail01" = { vm_id = 402, node = "hq-xal-hv01", os = "windows", cores = 2, mem = 2560, disk_gb = 0, vlan = 49, ip = "10.10.49.11/24", gw = "10.10.49.1", ha = false, enabled = false }
  }
}

variable "deshabilitar" {
  description = "VMs que este equipo no crea aunque esten enabled (arquitectura distribuida: [\"hq-xal-idp01\"], Keycloak pasa a la nube). Se define en ~/.config/raiz/equipo.env como TF_VAR_deshabilitar."
  type        = list(string)
  default     = []
}
