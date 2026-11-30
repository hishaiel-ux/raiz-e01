locals {
  pre = "raiz-${var.equipo}-nube"
  tags = {
    proyecto    = "raiz"
    equipo      = var.equipo
    sitio       = "nube"
    responsable = var.responsable
    expira      = var.expira
  }

  portal_dir = "${path.module}/../../configuracion/portal"
  nube_dir   = "${path.module}/../../contenedores/nube"

  archivos_portal = [
    for f in fileset(local.portal_dir, "**") : f
    if !strcontains(f, "__pycache__") && !endswith(f, ".pyc") && f != ".env"
  ]
}

resource "random_string" "sufijo" {
  length  = 5
  upper   = false
  special = false
}

resource "random_password" "db" {
  length  = 32
  special = false
}

resource "random_password" "secret_key" {
  length  = 48
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = "${local.pre}-rg"
  location = var.ubicacion
  tags     = local.tags
}

resource "azurerm_virtual_network" "vnet" {
  name                = "${local.pre}-vnet"
  address_space       = ["10.20.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags
}

resource "azurerm_subnet" "app" {
  name                 = "app"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.20.1.0/24"]
}

resource "azurerm_subnet" "datos" {
  name                 = "datos"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.20.2.0/24"]
}

resource "azurerm_subnet" "gestion" {
  name                 = "gestion"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.20.15.0/24"]
}

resource "azurerm_network_security_group" "app" {
  name                = "${local.pre}-nsg-app"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags

  security_rule {
    name                       = "web-http-https"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443"]
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  dynamic "security_rule" {
    for_each = var.ip_admin_cidr == "" ? [] : [1]
    content {
      name                       = "ssh-admin"
      priority                   = 110
      direction                  = "Inbound"
      access                     = "Allow"
      protocol                   = "Tcp"
      source_port_range          = "*"
      destination_port_range     = "22"
      source_address_prefix      = var.ip_admin_cidr
      destination_address_prefix = "*"
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "azurerm_public_ip" "app01" {
  name                = "${local.pre}-app01-ip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "${local.pre}-${random_string.sufijo.result}"
  tags                = local.tags
}

resource "azurerm_network_interface" "app01" {
  name                = "${local.pre}-app01-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = local.tags

  ip_configuration {
    name                          = "ipconfig"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.app01.id
  }
}

resource "azurerm_linux_virtual_machine" "app01" {
  name                            = "${local.pre}-app01"
  computer_name                   = "nube-app01"
  location                        = azurerm_resource_group.rg.location
  resource_group_name             = azurerm_resource_group.rg.name
  size                            = var.tamano_vm
  admin_username                  = "raiz"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.app01.id]
  tags                            = local.tags

  admin_ssh_key {
    username   = "raiz"
    public_key = file(pathexpand(var.ssh_public_key_path))
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = 30
  }

  source_image_reference {
    publisher = var.imagen.publisher
    offer     = var.imagen.offer
    sku       = var.imagen.sku
    version   = "latest"
  }

  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml.tftpl", {
    portal = [for f in local.archivos_portal : {
      path = f
      b64  = filebase64("${local.portal_dir}/${f}")
    }]
    compose_b64   = filebase64("${local.nube_dir}/docker-compose.yml")
    caddyfile_b64 = filebase64("${local.nube_dir}/Caddyfile")
    env_b64 = base64encode(join("\n", [
      "DB_PASSWORD=${random_password.db.result}",
      "SECRET_KEY=${random_password.secret_key.result}",
      "DOMINIO=${azurerm_public_ip.app01.fqdn}",
      "ACME_CA=${var.acme_ca}",
      "",
    ]))
  }))
}
