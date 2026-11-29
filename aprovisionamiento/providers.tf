terraform {
  required_version = ">= 1.7.0"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.83.0, < 1.0.0"
    }
  }
}

provider "proxmox" {
  ssh {
    agent    = true
    username = "root"
    node {
      name    = "hq-xal-hv01"
      address = "10.10.15.10"
    }
    node {
      name    = "hq-xal-hv02"
      address = "10.10.15.11"
    }
  }
}
