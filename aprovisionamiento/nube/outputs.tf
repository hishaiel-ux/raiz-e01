output "url" {
  value = "https://${azurerm_public_ip.app01.fqdn}"
}

output "fqdn" {
  value = azurerm_public_ip.app01.fqdn
}

output "ip_publica" {
  value = azurerm_public_ip.app01.ip_address
}

output "grupo_de_recursos" {
  value = azurerm_resource_group.rg.name
}

output "ssh" {
  value = var.ip_admin_cidr == "" ? "SSH cerrado (define ip_admin_cidr)" : "ssh raiz@${azurerm_public_ip.app01.fqdn}"
}
