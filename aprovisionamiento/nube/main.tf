# Recursos de la sede NUBE (F p.4-7): nombres raiz-<equipo>-nube-<recurso> y etiquetas obligatorias.
# Red 10.20.0.0/16: 10.20.1.0/24 aplicacion, 10.20.2.0/24 datos, 10.20.15.0/24 tunel con el laboratorio.
locals {
  p = "raiz-${var.equipo}-nube"
  etiquetas = {
    proyecto    = "raiz"
    equipo      = var.equipo
    sitio       = "nube"
    responsable = var.responsable
    expira      = var.expira
  }
  dns = "raiz-${var.equipo}-trazabilidad"
}

data "azurerm_subscription" "actual" {}

resource "azurerm_resource_group" "rg" {
  name     = "${local.p}-rg"
  location = var.ubicacion
  tags     = local.etiquetas
}

resource "azurerm_virtual_network" "vnet" {
  name                = "${local.p}-vnet"
  address_space       = ["10.20.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.etiquetas
}

resource "azurerm_subnet" "app" {
  name                 = "${local.p}-app"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_subnet" "datos" {
  name                 = "${local.p}-datos"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.20.2.0/24"]
  # Reservada para una base administrada si se migra (ADR-05); hoy PostgreSQL corre en contenedor.
  service_endpoints = ["Microsoft.Storage"]
}

# Reglas minimas (P p.4): HTTPS y HTTP (redireccion y reto ACME) a todos; WireGuard a todos (lo inicia gw01
# desde detras de NAT, sin IP fija); SSH solo desde la IP de administracion. Todo lo demas se rechaza.
resource "azurerm_network_security_group" "nsg" {
  name                = "${local.p}-nsg"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.etiquetas

  security_rule {
    name                       = "https"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "wireguard-laboratorio"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*"
    destination_port_range     = "51820"
    source_address_prefix      = "Internet"
    destination_address_prefix = "*"
  }
  security_rule {
    name                       = "ssh-administracion"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.admin_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

resource "azurerm_public_ip" "app" {
  name                = "${local.p}-app01-ip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = local.dns
  tags                = local.etiquetas
}

resource "azurerm_network_interface" "app" {
  name                = "${local.p}-app01-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.etiquetas
  ip_configuration {
    name                          = "principal"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Static"
    private_ip_address            = "10.20.1.10"
    public_ip_address_id          = azurerm_public_ip.app.id
  }
}

# nube-app01: Caddy + portal; nube-db01: PostgreSQL en contenedor en la misma VM (costo; ADR-05).
resource "azurerm_linux_virtual_machine" "app" {
  name                            = "${local.p}-app01"
  computer_name                   = "nube-app01"
  location                        = azurerm_resource_group.rg.location
  resource_group_name             = azurerm_resource_group.rg.name
  size                            = var.tamano_vm
  admin_username                  = "raizadmin"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app.id]
  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    gw01_publica = var.gw01_wg_pubkey
    gw01_redes   = var.gw01_redes
    cuenta       = azurerm_storage_account.respaldos.name
    contenedor   = azurerm_storage_container.respaldos.name
  }))
  tags = local.etiquetas

  admin_ssh_key {
    username   = "raizadmin"
    public_key = var.ssh_public_key
  }
  os_disk {
    name                 = "${local.p}-app01-disco"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = 30
  }
  source_image_reference {
    publisher = var.imagen.publisher
    offer     = var.imagen.offer
    sku       = var.imagen.sku
    version   = var.imagen.version
  }
  identity {
    type = "SystemAssigned"
  }
  boot_diagnostics {} # consola serie desde el portal de Azure, sin cuenta de almacenamiento extra
}

# Almacenamiento de objetos para el respaldo diario de la base (A5). Sin acceso publico ni llaves:
# la VM sube con su identidad administrada.
resource "azurerm_storage_account" "respaldos" {
  name                            = "raiz${var.equipo}nube${substr(md5(data.azurerm_subscription.actual.id), 0, 6)}"
  location                        = azurerm_resource_group.rg.location
  resource_group_name             = azurerm_resource_group.rg.name
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = true
  tags                            = local.etiquetas
}

resource "azurerm_storage_container" "respaldos" {
  name                  = "respaldos"
  storage_account_id    = azurerm_storage_account.respaldos.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "retencion" {
  storage_account_id = azurerm_storage_account.respaldos.id
  rule {
    name    = "borrar-30-dias"
    enabled = true
    filters {
      prefix_match = ["respaldos/"]
      blob_types   = ["blockBlob"]
    }
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = 30
      }
    }
  }
}

resource "azurerm_role_assignment" "vm_respaldos" {
  scope                = azurerm_storage_container.respaldos.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_linux_virtual_machine.app.identity[0].principal_id
}

resource "azurerm_consumption_budget_resource_group" "gasto" {
  count             = var.correo_presupuesto == "" ? 0 : 1
  name              = "${local.p}-presupuesto"
  resource_group_id = azurerm_resource_group.rg.id
  amount            = var.presupuesto_usd
  time_grain        = "Monthly"
  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp())
  }
  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThan"
    contact_emails = [var.correo_presupuesto]
  }
  lifecycle {
    ignore_changes = [time_period]
  }
}
