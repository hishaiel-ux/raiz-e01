# Ficha técnica *as-built*: Proyecto RAÍZ

Generada por `pruebas/as-built.sh` el 07-12-2026 02:18 a partir del código del repositorio (commit `5e0b803`) y del estado real del laboratorio. **No editar a mano:** vuelve a ejecutar el script.

## 1. Anfitrión

| Dato | Valor |
|---|---|
| Sistema | Debian GNU/Linux 13 (trixie), kernel 6.12.118+deb13-amd64 |
| CPU / RAM | 12 hilos / 15397 MB |
| VirtualBox | 7.2.22r175245 |
| OpenTofu | v1.13.10 |
| Disco de las VMs | /dev/sda8, 248G libres de 360G |

## 2. Capa 0: VMs de VirtualBox (código: `aprovisionamiento/bootstrap/`)

| VM | Rol | vCPU | RAM (MB) | Anidación | Estado | Creación |
|---|---|---|---|---|---|---|
| hq-xal-gw01 | router | 1 | 512 | off | running | `gw01/gw01.sh` |
| ben-coa-nas01 | NAS (RAID1, NFS, SMB, qnetd) | 2 | 1536 | off | running | `nas01/nas01.sh` |
| hq-xal-hv01 | nodo Proxmox | 4 | 4608 | on | running | `hv/hv.sh + instalación manual` |
| hq-xal-hv02 | nodo Proxmox | 4 | 4608 | on | running | `hv/hv.sh + instalación manual` |

## 3. Proxmox

| Dato | Valor |
|---|---|
| Versión | 9.3.1 |
| Clúster | raiz-cluster, 3 votos, Quorate Qdevice  |
| Almacenamiento compartido | nfs-proxmox-shared (nfs, active) |
| HA | 2 recursos: vm:101 en hq-xal-hv01 (started); vm:102 en hq-xal-hv02 (started) |
| Plantilla 9000 | cores: 2 memory: 2048 name: tpl-debian13-cloud  |

## 4. VMs de servicio (código: `aprovisionamiento/variables.tf`, OpenTofu)

| VM | VMID | Nodo actual | vCPU | RAM (MB) | VLAN / IP | Habilitada | Estado |
|---|---|---|---|---|---|---|---|
| hq-xal-ctl01 | 100 | hq-xal-hv01 | 2 | 1024 | 1 / 10.10.1.20/24 | true | running |
| hq-xal-ldap01 | 101 | hq-xal-hv01 | 2 | 1024 | 1 / 10.10.1.10/24 | true | running |
| hq-xal-idp01 | 102 | hq-xal-hv02 | 2 | 2048 | 1 / 10.10.1.11/24 | true | running |
| hq-xal-mon01 | 103 | — | 2 | 2048 | 1 / 10.10.1.12/24 | false | no creada |
| ben-coa-mail01 | 201 | — | 2 | 1536 | 17 / 10.10.17.10/24 | false | no creada |
| ben-hua-srv01 | 301 | — | 2 | 1024 | 33 / 10.10.33.10/24 | false | no creada |
| ben-cor-dc01 | 401 | — | 2 | 2560 | 49 / 10.10.49.10/24 | false | no creada |
| ben-cor-mail01 | 402 | — | 2 | 2560 | 49 / 10.10.49.11/24 | false | no creada |

## 5. Servicios

| Servicio | Host | Componente y versión | Código | Validación |
|---|---|---|---|---|
| Correo (SPF, DKIM `raiz2026`, DMARC) | ctl01 | `ghcr.io/docker-mailserver/docker-mailserver:15` | `configuracion/correo/`, `contenedores/correo/` | `correo.sh validar` |
| DNS (`lab` e `int.litoralcafe.mx`) | ctl01 | `coredns/coredns:1.12.1` | idem | idem |
| Monitoreo (21 comprobaciones) | ctl01 | `twinproduction/gatus:v5.38.0` | `configuracion/monitoreo/` | `monitoreo.sh validar` |
| Directorio LDAP (TLS obligatorio) | ldap01 | slapd 2.6.10+dfsg-1 | `configuracion/directorio/` | `ldap.sh validar` |
| Recurso compartido SMB por sede | NAS | samba 2:4.22.11+dfsg-0+deb13u1 | `configuracion/almacenamiento/` | `compartido.sh validar` |
| Respaldo diario de ctl01 | ctl01 → NAS | `raiz-respaldo.timer`: Tue 2026-12-08 02:38:13 UTC | idem | `compartido.sh respaldo` |
| RAID1 | NAS | md0 : active raid1 sdc[1] sdb[0] 125762560 blocks super 1.2 [2/2] [UU]  | `nas01/configurar-nas.sh` | `nas01.sh validar` |
| Identidad (Keycloak, realm `litoralcafe`) | idp01 | `quay.io/keycloak/keycloak:26.8.2` + `postgres:17-alpine` | `configuracion/identidad/`, `contenedores/identidad/` | `keycloak.sh validar` |
| Grafana (OIDC contra Keycloak) | idp01 | `grafana/grafana:13.3.2` | idem | idem |
| Portal de trazabilidad (contingencia, SSO) | ctl01 :8443 | `caddy:2.10-alpine` + `raiz/portal:1` + `postgres:17-alpine` | `configuracion/portal/`, `contenedores/portal/` | `portal.sh validar lab` |
| Portal en la nube (Azure) | nube-app01 | no desplegado | `aprovisionamiento/nube/` | `portal.sh validar nube` |

## 6. Redes

| Red | Interfaz del anfitrión | Rango | Puerta |
|---|---|---|---|
| ADMIN (gestión) | vboxnet0 | 10.10.15.0/24 | sin puerta |
| TRUNK (VLAN 1, 17, 33, 49) | vboxnet1 | 10.10.1/17/33/49.0/24 | gw01 .1 |

## 7. Deudas declaradas

Instalación manual de Proxmox (ISO desatendida en código, sin probar) · nube sin desplegar (falta `az login`) · VDI en HDD rotacional (incidente 29) · Windows Server 2025 no desplegado (RAM) · NAT temporal en hv01/hv02 · monitoreo y correo en el mismo ctl01 · NAS punto único de falla. Detalle: `docs/referencia/requisitos.md` y `docs/runbook.md`.
