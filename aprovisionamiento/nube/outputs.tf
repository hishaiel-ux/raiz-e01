output "ip_publica" {
  value = azurerm_public_ip.app.ip_address
}

output "fqdn" {
  description = "Nombre DNS publico del portal (certificado de Let's Encrypt emitido por Caddy)"
  value       = azurerm_public_ip.app.fqdn
}

output "url_portal" {
  value = "https://${azurerm_public_ip.app.fqdn}"
}

output "cuenta_respaldos" {
  value = azurerm_storage_account.respaldos.name
}

output "wg_endpoint" {
  description = "Para gw01.sh vpn: NUBE_ENDPOINT"
  value       = "${azurerm_public_ip.app.ip_address}:51820"
}
