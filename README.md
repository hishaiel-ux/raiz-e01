# RAÍZ como Código: Grupo Litoral Café

> **¿Eres del equipo y vas a armar tu sede?** Ve directo a [`integrantes/`](integrantes/LEEME.md).

Infraestructura de laboratorio del caso RAÍZ (UV, Administración Avanzada de Servicios) reconstruible desde este repositorio: red y router, NAS con RAID1, clúster Proxmox, VMs Debian, y correo, DNS y monitoreo en contenedores.

**Estado honesto:** ver `docs/referencia/requisitos.md`, que lista cada requisito con su fuente y estado. Lo que no está automatizado se declara abajo como **paso manual** o **deuda**.

## 1. Requisitos del anfitrión

| Recurso | Valor probado | Notas |
|---|---|---|
| Sistema | Debian 13 (kernel 6.12) | otro Linux puede funcionar, sin probar |
| CPU | AMD con AMD-V, 12 hilos (KVM anidado) · Intel 12ª gen con VT-x (laptop, 10-12-2026) | En **Intel** el KVM anidado sobre VirtualBox corrompe el estado de la CPU (incidente 39): `make bootstrap` lo detecta y crea `~/.config/raiz/equipo.env` con `SIN_KVM=1`, así las VMs de Proxmox corren **sin KVM** (emulación TCG: más lentas, estables) y con CPU `x86-64-v2-AES` |
| RAM | 15 GiB | la Capa 0 pide 11 264 MB para las VMs (gw01 512, NAS 1536, hv01 4608, hv02 4608) |
| Disco libre | **≥ 50 GB** en la carpeta de VMs (estimado: ~40-45 GB de uso inicial) | discos dinámicos: los de las VMs de Proxmox son `qcow2` y ocupan ~10 GB reales en el NAS (medido el 07-12). En un equipo con poco espacio: `NAS_SYS_GB=10 NAS_RAID_GB=40 CONFIRMO=1 CONFIRMO_RAID=1 make bootstrap` (RAID de 40 GB, 4× lo usado). **Usa un SSD**: con los VDI en HDD los nodos se congelaron y HA los reinició (incidentes 18, 29 y 33); en SSD, 18× más escrituras síncronas (bitácora §36). Carpeta: `VBoxManage setproperty machinefolder <ruta>` |
| VirtualBox | 7.2.22 | con virtualización anidada |
| OpenTofu | 1.13.10 | proveedor `bpg/proxmox` 0.124.0 (fijado en `.terraform.lock.hcl`) |
| Otros | `git`, `gitleaks`, `ssh`, `make`, `curl`, `jq` | |
| Herramientas fijadas | OpenTofu 1.13.10, gitleaks 8.16.0, `proxmox-auto-install-assistant` 9.2.9 | `make herramientas` las descarga de la fuente oficial, verifica la SHA256 fijada en `aprovisionamiento/bootstrap/herramientas.sh` e instala (pide sudo) |
| Azure CLI (solo nube) | 2.94.0 | `curl -sL https://aka.ms/InstallAzureCLIDeb \| sudo bash` y `az login --use-device-code` |

**KVM debe estar descargado en el anfitrión**, porque si no VirtualBox no obtiene AMD-V o VT-x (`VERR_SVM_IN_USE` / `VERR_VMX_IN_VMX_ROOT_MODE`). El laboratorio se construyó en AMD; en Intel la anidación es `--nested-hw-virt on` igual, pero **no se ha probado**:

```bash
sudo modprobe -r kvm_amd kvm_intel kvm 2>/dev/null   # AMD o Intel
printf 'install kvm_amd /bin/false\ninstall kvm_intel /bin/false\ninstall kvm /bin/false\n' | sudo tee /etc/modprobe.d/raiz-no-kvm.conf
sudo update-initramfs -u
echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf     # rango host-only (opcional: make bootstrap lo pregunta y lo agrega)
```

**ISOs:** no hace falta bajarlas a mano. `make bootstrap` (o `make isos`) descarga `debian-13.8.0-amd64-netinst.iso` y `proxmox-ve_9.3-1.iso` de las fuentes oficiales a `~/isos/` (2,5 GB) y **rechaza cualquier archivo cuya SHA256 no coincida con la fijada en `aprovisionamiento/bootstrap/isos.sh`**. No van en el repositorio porque pesan 2,5 GB y son software de terceros.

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
| `TF_ENCRYPTION` | cifrado del estado de OpenTofu (laboratorio y nube) |
| `ARM_SUBSCRIPTION_ID` | suscripción de Azure (nube); la sesión se abre con `az login` |
| `TF_VAR_responsable` | matrícula del responsable (etiqueta obligatoria en la nube) |
| `TF_VAR_admin_cidr` | tu IP pública con `/32`: la única que puede entrar por SSH a la VM de la nube (actualízala si cambias de red) |

Contraseñas que se piden en el momento (no se guardan): `usuario1` y root de gw01 y NAS (`gw01.sh crear`, `nas01.sh crear`). Las contraseñas de los buzones y la clave DKIM se generan dentro de ctl01 (`/opt/raiz/correo`, permisos 600).

Después de clonar, activa el escaneo de secretos en cada commit:

```bash
git config core.hooksPath .githooks
```

## 3. Construir desde cero

**Un solo comando** (pregunta solo al inicio: sudo y una contraseña para gw01, NAS y root de Proxmox; después corre sin atención y retoma si se corta):

```bash
CONFIRMO=1 CONFIRMO_RAID=1 make reconstruir          # equipo con poco disco: NAS_SYS_GB=10 NAS_RAID_GB=40 ...
```

Encadena `make herramientas`, `make bootstrap` (ISOs, redes, gw01, NAS, **Proxmox desatendido** en hv01/hv02, `pve.sh` completo, `~/.raiz_secrets.env` generado y token de la API guardado sin mostrarse), `make up`, `make check`, `make servicios` y `make validar`, y deja los tiempos en `docs/evidencias/reconstruccion-<fecha>.txt`. Sin estado de la nube, el portal se valida en ctl01 (`PORTAL=lab`). La tabla siguiente son los mismos pasos por separado.

| # | Comando | Qué hace | Tiempo medido |
|---|---|---|---|
| 1 | `make bootstrap-plan` | solo lectura: requisitos, redes y VMs que se crearían | segundos |
| 2 | `CONFIRMO=1 CONFIRMO_RAID=1 make bootstrap` | redes host-only, gw01 y NAS desatendidos, VMs de Proxmox vacías | gw01 ~17 min, NAS ~29 min (en VMs de prueba) |
| 3 | Proxmox en hv01 y hv02: **desatendido** dentro de `make bootstrap` (`hv.sh instalar`; validado en la laptop Intel el 10-12-2026). A mano sigue disponible: | `hv.sh datos <vm>` muestra los valores; al terminar, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>`. Alternativa: `hv.sh iso <vm>` prepara una ISO con `answer.toml` (requiere `proxmox-auto-install-assistant` en el anfitrión, o `ASISTENTE=root@<nodo>`; preparación validada en hv01, instalación sin probar) | sin medir |
| 4 | `aprovisionamiento/bootstrap/pve/pve.sh <paso>` | en orden: `nodo hq-xal-hv01`, `nodo hq-xal-hv02`, `cluster`, `qdevice`, `almacenamiento`, `plantilla`, `api` (con `--simular` primero; después `CONFIRMO=1`) | sin medir |
| 5 | `make up` | VMs ctl01, ldap01 e idp01 con OpenTofu y HA para 101/102 | **4 min 55 s** (07-12; antes 11 min 12 s) |
| 6 | `CONFIRMO=1 make servicios` | correo, DNS, respaldo diario y monitoreo en ctl01 (portal de contingencia solo con `PORTAL=lab`); OpenLDAP en ldap01; Keycloak + Grafana en idp01 | **19 min 54 s** desde VMs nuevas (descargas incluidas; `docs/evidencias/reconstruccion-2.md`); después ~1 min |
| 7 | `make validar` | correo (13), LDAP (13, con TLS), identidad (8), portal con SSO (10, en `$(PORTAL)`) y monitoreo (21): **65** | 11 s (medido) |

Comprobaciones de estado que no cambian nada: `make estado` (resumen en una pantalla), `pve.sh comprobar` (Proxmox, 31 puntos), `make check` (OpenTofu sin cambios = código 0) y `make as-built` (genera `docs/as-built.md`).

### Sede NUBE (Azure) y portal de trazabilidad

| # | Comando | Qué hace | Tiempo medido |
|---|---|---|---|
| 8 | `make nube-requisitos` | comprueba `tofu`, `az login`, variables y acceso a gw01 | segundos |
| 9 | `CONFIRMO=1 make nube-up` | VM B2ats_v2 (northcentralus), NSG, IP con DNS, Blob, túnel WireGuard con gw01, portal con HTTPS y SSO, registro en Gatus | ~5 min por partes: `apply` + cloud-init 3 min 46 s; portal y monitoreo 65 s (07-12; de punta a punta sin repetir) |
| 10 | `configuracion/portal/portal.sh validar nube` (incluido en `make validar`) | SSO con un usuario LDAP, escritura, API y CSRF: **10/10** | segundos |
| 11 | `make carga` (`DESTINO` = `$(PORTAL)`) | prueba de carga escalonada e informe en `docs/evidencias/carga-*` | ~2,5 min; nube: 141 pet/s con 32 usuarios, p95 269 ms, 0 % errores |
| 12 | `CONFIRMO=1 make nube-destroy` | destruye todo y guarda la evidencia de C3 | — |

El portal vive en la nube (`PORTAL ?= nube` en el `Makefile`). La copia de contingencia en ctl01 está **detenida** para ahorrar RAM: `make portal` la recrea (`https://10.10.1.20:8443`) y `portal.sh detener lab` la vuelve a parar; con `PORTAL=lab`, `make servicios` y `make validar` usan esa copia (descomenta `portal-lab` en `configuracion/monitoreo/inventario.tsv` para vigilarla).

**Azure for Students** solo permite crear recursos en `northcentralus`, `belgiumcentral`, `swedencentral`, `brazilsouth` y `norwayeast` (política de la suscripción, consultada el 07-12-2026), y `Standard_B1s` no se ofrece en `northcentralus`: por eso `ubicacion` y `tamano_vm` son variables. Detalles en `docs/adr/ADR-05-nube.md` y `docs/vpn-nube.md`.

**Tablero de monitoreo:** `configuracion/monitoreo/monitoreo.sh tablero` muestra el túnel SSH; después abre `http://127.0.0.1:8080`.

### Pasos manuales y deudas declaradas
- **Instalación de Proxmox:** `VBoxManage unattended` no reconoce la ISO de PVE 9.3.
- **Retirar la NAT temporal** de hv01/hv02 (`RETIRAR_NAT=1 pve.sh nodo <vm>` y quitar la `nic3` en VirtualBox con la VM apagada).
- **Sin prueba de punta a punta** desde un VirtualBox vacío: gw01 y NAS se validaron en VMs de prueba y `pve.sh` se comprobó contra el clúster existente.
- **Windows Server 2025 (deuda declarada por RAM).** `variables.tf` reserva 2560 MB para `ben-cor-dc01` en hv02, que tiene unos 1700 MB disponibles (medido el 29-11-2026), y Keycloak en idp01 usará hasta ~1150 MB más. Subir hv02 por encima de 4608 MB dejaría al anfitrión (15 GiB) sin margen. El código de OpenTofu ya contempla la VM (`enabled = false`) y la plantilla 9001 no existe. En un equipo con más RAM (estimado: 24 GB o más, sin probar) faltaría crear la plantilla 9001 y habilitar la VM.
- **La nube** está desplegada y validada (07-12-2026) y se deja encendida; falta medir el costo real y destruirla con evidencia al final (`make nube-destroy`).

## 4. Destruir

| Comando | Alcance | Tiempo medido |
|---|---|---|
| `make destroy` | quita HA y destruye las VMs 100, 101 y 102 (no toca la plantilla 9000 ni la Capa 0) | **10,1 s** a 36 s |
| `CONFIRMO=1 make nube-destroy` | destruye todos los recursos de Azure y guarda la evidencia (C3) | sin medir |
| `VM=<nombre>-test gw01.sh borrar` / `nas01.sh borrar` | borra **solo** VMs de prueba terminadas en `-test` | segundos |

Destruir la Capa 0 (gw01, NAS, hv01, hv02) no está automatizado a propósito: `VBoxManage unregistervm --delete` es irreversible y borra los discos del RAID.

## 5. Estructura

```
Makefile                         punto de entrada (bootstrap, up, servicios, validar, destroy)
aprovisionamiento/               OpenTofu (VMs en Proxmox)
aprovisionamiento/bootstrap/     Capa 0: redes.sh, gw01/, nas01/, hv/, pve/, bootstrap.sh
aprovisionamiento/nube/          OpenTofu de Azure (sede NUBE) y nube.sh
configuracion/correo/            despliegue y validación del correo y el DNS
configuracion/directorio/        OpenLDAP (ldap01)
configuracion/identidad/         Keycloak y Grafana (idp01)
configuracion/portal/            despliegue del portal (lab o nube) y registro en Keycloak
configuracion/almacenamiento/    Samba en el NAS y respaldo de ctl01 y del portal
configuracion/monitoreo/         inventario y despliegue de Gatus
contenedores/                    compose y configuración de los contenedores (correo, identidad, monitoreo, portal)
pruebas/                         prueba de carga, prueba del portal con SSO, estado y as-built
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
