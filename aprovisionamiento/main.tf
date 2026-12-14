locals {
  tpl    = { linux = 9000, windows = 9001 }
  active = { for k, v in var.vms : k => v if v.enabled && !contains(var.deshabilitar, k) }
}

resource "proxmox_virtual_environment_vm" "vm" {
  for_each  = local.active
  name      = "${each.key}.int.litoralcafe.mx"
  node_name = each.value.node
  vm_id     = each.value.vm_id
  tags      = ["proyecto-raiz", each.value.os, "iac"]

  stop_on_destroy = true
  on_boot         = false

  lifecycle {
    ignore_changes = [node_name]
  }

  clone {
    vm_id        = local.tpl[each.value.os]
    node_name    = "hq-xal-hv01"
    datastore_id = "nfs-proxmox-shared"
    full         = true
  }

  cpu {
    cores = each.value.cores
    type  = coalesce(each.value.cpu_type, var.cpu_type_defecto)
  }

  memory {
    dedicated = each.value.mem
  }

  agent {
    enabled = true
    timeout = "3m"
  }

  scsi_hardware = "virtio-scsi-single"

  dynamic "disk" {
    for_each = each.value.disk_gb > 0 ? [1] : []
    content {
      datastore_id = "nfs-proxmox-shared"
      interface    = "scsi0"
      size         = each.value.disk_gb
      discard      = "on"
      iothread     = true
    }
  }

  network_device {
    bridge  = "vmbr1"
    vlan_id = each.value.vlan == 1 ? null : each.value.vlan
    model   = "virtio"
  }

  dynamic "network_device" {
    for_each = each.value.admin_ip != null ? [1] : []
    content {
      bridge = "vmbr0"
      model  = "virtio"
    }
  }

  initialization {
    datastore_id        = "nfs-proxmox-shared"
    vendor_data_file_id = "nfs-proxmox-shared:snippets/vendor-qga.yaml"

    ip_config {
      ipv4 {
        address = each.value.ip
        gateway = each.value.gw
      }
    }

    dynamic "ip_config" {
      for_each = each.value.admin_ip != null ? [1] : []
      content {
        ipv4 {
          address = each.value.admin_ip
        }
      }
    }

    dns {
      domain  = "int.litoralcafe.mx"
      servers = ["1.1.1.1"]
    }

    user_account {
      username = each.value.os == "windows" ? "Administrator" : "raizadmin"
      password = var.vm_default_password
      keys     = each.value.os == "windows" ? null : [var.ssh_public_key]
    }
  }
}
