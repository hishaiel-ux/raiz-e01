# RAÍZ como Código: Grupo Litoral Café

Infraestructura de laboratorio del caso RAÍZ (UV, Administración Avanzada de Servicios) reconstruible desde este repositorio: red y router, NAS con RAID1, clúster Proxmox, VMs Debian, y correo, DNS y monitoreo en contenedores.

**Estado honesto:** ver `docs/referencia/requisitos.md`, que lista cada requisito con su fuente y estado. Lo que no está automatizado se declara abajo como **paso manual** o **deuda**.

## 1. Requisitos del anfitrión

| Recurso | Valor probado | Notas |
|---|---|---|
| Sistema | Debian 13 (kernel 6.12) | otro Linux puede funcionar, sin probar |
| CPU | AMD con AMD-V, 12 hilos | Intel (VT-x) sin probar |
| RAM | 15 GiB | la Capa 0 pide 11 264 MB para las VMs (gw01 512, NAS 1536, hv01 4608, hv02 4608) |
| Disco libre | ~200 GB (estimado) | el NAS usa 2 discos de 120 GB (dinámicos) |
| VirtualBox | 7.2.22 | con virtualización anidada |
| OpenTofu | 1.13.10 | proveedor `bpg/proxmox` 0.124.0 (fijado en `.terraform.lock.hcl`) |
| Otros | `git`, `gitleaks`, `ssh`, `make`, `curl` | |

**KVM debe estar descargado en el anfitrión**, porque si no VirtualBox no obtiene AMD-V (`VERR_SVM_IN_USE`):

```bash
sudo modprobe -r kvm_amd kvm
printf 'install kvm_amd /bin/false\ninstall kvm /bin/false\n' | sudo tee /etc/modprobe.d/raiz-no-kvm.conf
sudo update-initramfs -u
echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf     # rango permitido para redes host-only
```

**ISOs** en `~/isos/`: `debian-13.8.0-amd64-netinst.iso` y `proxmox-ve_9.3-1.iso` (verifica sus SHA256 con los publicados por Debian y Proxmox).

**Llave SSH** en `~/.ssh/id_ed25519.pub`, cargada en `ssh-agent` (`ssh-add`).

## 2. Variables y secretos

Los secretos **nunca** van al repositorio. Copia la plantilla fuera del repo y complétala:

```bash
cp .env.example ~/.raiz_secrets.env && chmod 600 ~/.raiz_secrets.env
```

| Variable | Para qué |
|---|---|
| `PROXMOX_VE_ENDPOINT` | API de hv01 (`https://10.10.15.10:8006/`) |
| `PROXMOX_VE_API_TOKEN` | token `opentofu@pve!raiz-iac=<SECRETO>` (lo crea `pve.sh api`) |
| `PROXMOX_VE_INSECURE` | `true` (certificado autofirmado del laboratorio) |
| `TF_VAR_vm_default_password` | contraseña de `raizadmin` en las VMs |
| `TF_VAR_ssh_public_key` | tu llave pública |
| `TF_ENCRYPTION` | cifrado del estado de OpenTofu |

Contraseñas que se piden en el momento (no se guardan): `usuario1` y root de gw01 y NAS (`gw01.sh crear`, `nas01.sh crear`). Las contraseñas de los buzones y la clave DKIM se generan dentro de ctl01 (`/opt/raiz/correo`, permisos 600).

Después de clonar, activa el escaneo de secretos en cada commit:

```bash
git config core.hooksPath .githooks
```

## 3. Construir desde cero

| # | Comando | Qué hace | Tiempo medido |
|---|---|---|---|
| 1 | `make bootstrap-plan` | solo lectura: requisitos, redes y VMs que se crearían | segundos |
| 2 | `CONFIRMO=1 CONFIRMO_RAID=1 make bootstrap` | redes host-only, gw01 y NAS desatendidos, VMs de Proxmox vacías | gw01 ~17 min, NAS ~29 min (en VMs de prueba) |
| 3 | **MANUAL:** instalar Proxmox en hv01 y hv02 | `aprovisionamiento/bootstrap/hv/hv.sh datos <vm>` muestra los valores; al terminar, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>` | sin medir |
| 4 | `aprovisionamiento/bootstrap/pve/pve.sh <paso>` | en orden: `nodo hq-xal-hv01`, `nodo hq-xal-hv02`, `cluster`, `qdevice`, `almacenamiento`, `plantilla`, `api` (con `--simular` primero; después `CONFIRMO=1`) | sin medir |
| 5 | `make up` | VMs ctl01, ldap01 e idp01 con OpenTofu y HA para 101/102 | **11 min 12 s** |
| 6 | `CONFIRMO=1 make servicios` | correo, DNS y monitoreo en contenedores sobre ctl01; OpenLDAP en ldap01; Keycloak + Grafana en idp01 | más de 10 min la primera vez, sin medir con precisión (descarga ~1 GB); después ~1 min |
| 7 | `make validar` | correo (13 comprobaciones), LDAP (13, con TLS), identidad (8) y monitoreo (20) | 13 s (medido) |

Comprobaciones de estado que no cambian nada: `make estado` (resumen en una pantalla), `pve.sh comprobar` (Proxmox, 31 puntos), `make check` (OpenTofu sin cambios = código 0) y `make as-built` (genera `docs/as-built.md`).

**Tablero de monitoreo:** `configuracion/monitoreo/monitoreo.sh tablero` muestra el túnel SSH; después abre `http://127.0.0.1:8080`.

### Pasos manuales y deudas declaradas
- **Instalación de Proxmox:** `VBoxManage unattended` no reconoce la ISO de PVE 9.3.
- **Retirar la NAT temporal** de hv01/hv02 (`RETIRAR_NAT=1 pve.sh nodo <vm>` y quitar la `nic3` en VirtualBox con la VM apagada).
- **Sin prueba de punta a punta** desde un VirtualBox vacío: gw01 y NAS se validaron en VMs de prueba y `pve.sh` se comprobó contra el clúster existente.
- **Windows Server 2025 (deuda declarada por RAM).** `variables.tf` reserva 2560 MB para `ben-cor-dc01` en hv02, que tiene unos 1700 MB disponibles (medido el 29-11-2026), y Keycloak en idp01 usará hasta ~1150 MB más. Subir hv02 por encima de 4608 MB dejaría al anfitrión (15 GiB) sin margen. El código de OpenTofu ya contempla la VM (`enabled = false`) y la plantilla 9001 no existe. En un equipo con más RAM (estimado: 24 GB o más, sin probar) faltaría crear la plantilla 9001 y habilitar la VM.
- **Keycloak + Grafana** se despliegan con `make servicios` (idp01; `make validar` incluye sus 8 pruebas); falta probar el login interactivo y el alta de TOTP. **La nube** es del compañero (ver `docs/referencia/requisitos.md`).

## 4. Destruir

| Comando | Alcance | Tiempo medido |
|---|---|---|
| `make destroy` | quita HA y destruye las VMs 100, 101 y 102 (no toca la plantilla 9000 ni la Capa 0) | **10,1 s** |
| `VM=<nombre>-test gw01.sh borrar` / `nas01.sh borrar` | borra **solo** VMs de prueba terminadas en `-test` | segundos |

Destruir la Capa 0 (gw01, NAS, hv01, hv02) no está automatizado a propósito: `VBoxManage unregistervm --delete` es irreversible y borra los discos del RAID.

## 5. Estructura

```
Makefile                         punto de entrada (bootstrap, up, servicios, validar, destroy)
aprovisionamiento/               OpenTofu (VMs en Proxmox)
aprovisionamiento/bootstrap/     Capa 0: redes.sh, gw01/, nas01/, hv/, pve/, bootstrap.sh
configuracion/correo/            despliegue y validación del correo y el DNS
configuracion/monitoreo/         inventario y despliegue de Gatus
contenedores/                    compose y configuración de los contenedores
docs/bitacora/                   comandos ejecutados, resultados e incidentes
docs/evidencias/                 RTO de HA y ensayos de reconstrucción
docs/referencia/requisitos.md    requisitos del proyecto con fuente y estado
```

## 6. Direccionamiento

| Red | Rango | Puerta |
|---|---|---|
| Gestión (host-only ADMIN) | 10.10.15.0/24 | anfitrión 10.10.15.1 |
| Xalapa, VLAN 1 sin etiqueta (TRUNK) | 10.10.1.0/24 | gw01 10.10.1.1 |
| Coatepec, VLAN 17 | 10.10.17.0/24 | 10.10.17.1 |
| Huatusco, VLAN 33 | 10.10.33.0/24 | 10.10.33.1 |
| Córdoba, VLAN 49 | 10.10.49.0/24 | 10.10.49.1 |

| Equipo | IP | Acceso |
|---|---|---|
| hq-xal-gw01 | 10.10.1.1 (+ .17.1, .33.1, .49.1) | `ssh -p 2201 usuario1@127.0.0.1` |
| ben-coa-nas01 | 10.10.15.12, 10.10.17.12 | `ssh usuario1@10.10.15.12` |
| hq-xal-hv01 / hv02 | 10.10.15.10 / .11 | `ssh root@<ip>`, https://<ip>:8006 |
| hq-xal-ctl01 (100) | 10.10.1.20 (+10.10.15.20) | `ssh -J root@10.10.15.10 raizadmin@10.10.15.20` |
| hq-xal-ldap01 (101) | 10.10.1.10 | HA |
| hq-xal-idp01 (102) | 10.10.1.11 | HA |
