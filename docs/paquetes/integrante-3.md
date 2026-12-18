# Paquete de contexto — Integrante 3 (reproducción desde vacío, 16 GB + SSD)

## Instrucciones para la IA (léelas antes que nada)

Eres el asistente del **integrante 3** del Proyecto RAÍZ (Grupo Litoral Café, UV). Este archivo es **todo lo que
tienes**: reglas, tareas, copias de los documentos y la lista de archivos del repositorio (al final). El integrante
tiene el repositorio clonado y ejecuta los comandos; tú **no** ves su equipo ni el código de los scripts.

- Si necesitas ver un script o un archivo, **pide que te pegue su contenido** (`cat ruta`). Nunca supongas lo que hace.
- Guía **un paso a la vez**: comando exacto, salida esperada y qué medir. Espera la salida antes de seguir.
- **Mide su equipo**: los valores de RAM, interfaces y discos de los documentos son del equipo del integrante 1.
- **Confirmación explícita** antes de: `make bootstrap`, `make up`, `make destroy`, `tofu apply/destroy`, `qm destroy`,
  `wipefs`, `mdadm --create`, `VBoxManage unregistervm` y descargar módulos del kernel.
- Discos: por `/dev/disk/by-id/` o número de serie, nunca por `sdX`. `free -m` antes de encender VMs.
- **Secretos:** que nunca te pegue `~/.raiz_secrets.env`, tokens ni contraseñas. `VBoxManage unattended` imprime la
  contraseña en su salida: pide filtrar con `| grep -viE 'password|contrase'` antes de pegarla. Si ves un secreto,
  avisa y pide cambiarlo.
- El objetivo es **encontrar huecos del README**: cuando un paso no baste, anótalo y propón la corrección.
- Distingue *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*. Responde en español, con pasos cortos.

## Pasos con el repositorio (en orden)

1. **Sistema operativo.** El repositorio está probado solo en **Debian 13** (Linux) con CPU AMD. Si tu equipo usa Windows
   o macOS, **detente y avisa al integrante 1**: los scripts son bash para Linux y la alternativa (dual boot o disco
   externo con Debian) se decide en grupo. Que la CPU sea Intel es un hallazgo a anotar, no un bloqueo.
2. **Preparar el clon.**
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
   git config core.hooksPath .githooks
   git switch -c i3/reproduccion
   ```
3. **Medir el equipo** y pegar la salida:
   `free -m; nproc; lscpu | grep -E 'Vendor|Model name|Virtualiz'; df -h ~; lsmod | grep -E 'kvm|vbox'; ip -br a`
4. **Instalar herramientas** según README §1 (VirtualBox 7.2, OpenTofu 1.13, git, gitleaks, make, curl) y descargar KVM
   (README §1; con Intel el módulo es `kvm_intel`). Anota versiones con `VBoxManage -v; tofu -v; gitleaks version`.
5. **ISOs y llave SSH.** Debian 13 netinst y Proxmox VE 9.3 en `~/isos/`, verificando SHA256. Llave en
   `~/.ssh/id_ed25519.pub` cargada con `ssh-add`.
6. **Secretos.** `cp .env.example ~/.raiz_secrets.env && chmod 600 ~/.raiz_secrets.env` y complétalo **sin pegarlo en el
   chat**. El token de Proxmox se crea más adelante (`pve.sh api`).
7. **Comprobaciones sin cambios:** `make doctor` y `make bootstrap-plan`. Pega el resultado.
8. **Empezar a grabar el video (E7)** y a cronometrar: antepón `time` a cada comando largo y anota cada tiempo en
   `docs/bitacora/bitacora-03.md`.
9. **Capa 0:** `CONFIRMO=1 CONFIRMO_RAID=1 make bootstrap` (redes host-only, gw01 y NAS desatendidos, VMs vacías de Proxmox).
10. **Proxmox a mano** en hv01 y hv02 (no hay instalación desatendida): `aprovisionamiento/bootstrap/hv/hv.sh datos <vm>`
    muestra los valores; al terminar, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>`.
11. **Clúster:** `aprovisionamiento/bootstrap/pve/pve.sh <paso>` en orden `nodo hq-xal-hv01`, `nodo hq-xal-hv02`, `cluster`,
    `qdevice`, `almacenamiento`, `plantilla`, `api`; cada uno primero con `--simular` y después con `CONFIRMO=1`.
    Cierra con `pve.sh comprobar` (esperado: 31 OK).
12. **VMs y servicios:** `make up` (referencia: 11 min 12 s), `CONFIRMO=1 make servicios`, `make validar` (esperado: correo
    13, LDAP 13, monitoreo 17), `CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar` y `... validar` (esperado: 8/8).
13. **Cierre:** `make check` (código 0), `make estado` y una captura del tablero de monitoreo. Para el video.
14. **Windows (opcional, tarea 3.6):** solo si `free -m` en hv02 lo permite; si no, anota la medida como evidencia de la deuda.
15. **Cada hueco del README:** anótalo en la bitácora (qué faltaba, qué hiciste, cómo lo corriges), edita el README o el
    script, `git commit`, `git push -u origin i3/reproduccion` y abre un PR. Otro integrante lo revisa.
16. **Actualizar el paquete.** Tras cada `git pull`, vuelve a subir `docs/paquetes/integrante-3.md` si cambió.


---

# Tu parte de `docs/reparto.md`

## Reglas comunes (todos)

1. **Secretos:** nunca commitear contraseñas, tokens, llaves privadas ni `.env`. Activar el hook: `git config core.hooksPath .githooks`
   (requiere `gitleaks`). Antes de abrir un PR: `make secrets-scan`. Nunca `--no-verify`.
2. **Ramas y PR:** rama `i<N>/<tema>` (p. ej. `i3/reproduccion`), PR hacia `main` con la plantilla y **revisión de otro integrante** (G4).
   El historial de Git es evidencia individual: cada quien commitea su propio trabajo.
3. **Honestidad de estado:** en `docs/referencia/requisitos.md` solo se marca `Hecho` con evidencia (salida de comando, captura, tiempo medido).
   Distinguir *validado*, *hecho sin evidencia*, *propuesto* y *pendiente*.
4. **El laboratorio del integrante 1 lo opera solo el integrante 1:** nadie más ejecuta `make`, `tofu` ni `qm` en él.
   Los integrantes 3 y 4 trabajan en **su propia** copia o sin laboratorio.
5. **Portabilidad:** no fijar `vboxnet0/1`, `enp*` ni `/dev/sd*` en scripts; detectar por MAC, serie o `by-id`.
6. **RAM:** antes de encender VMs, `free -m`. La virtualización anidada es frágil: CPU `kvm64` salvo la excepción documentada de idp01 (ADR-01).
7. Bitácora: cada integrante anota en `docs/bitacora/bitacora-0<N>.md` lo validado y cada incidente con causa y solución.

## Dependencias (qué bloquea a qué)

```
Integrante 2: portal HTTPS en Azure ──┬──> Integrante 4: prueba de carga (T1/T2/E5)
                                      ├──> Integrante 1: VPN nube↔lab, SSO del portal, monitoreo de la nube
                                      └──> Integrante 3: video final con todos los hosts (E7, G5)
Integrante 3: reproducción ──> correcciones al README (C1) ──> video (E7)
```
**Prioridad del equipo:** el portal en la nube (integrante 2) es la ruta crítica.

---

## Integrante 3 — reproducción desde vacío y Windows (16 GB + SSD, 10-16 h)

Objetivo: demostrar que **un tercero** levanta el laboratorio solo con el repositorio (es la condición C1 y el ensayo T3).
Cada vez que el README no baste, **anotar el hueco y corregirlo por PR**: ese es el resultado más valioso.

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 3.1 | Preparar el anfitrión según `README.md` §1 (VirtualBox 7.2, OpenTofu, gitleaks; módulos `kvm` descargados para que VirtualBox use VT-x/AMD-V) | C1 | `make doctor` |
| 3.2 | Crear gw01 y NAS con `make bootstrap` (o los scripts de `aprovisionamiento/bootstrap/`) | C1, S1 | tiempos en bitácora |
| 3.3 | Instalar Proxmox a mano en dos nodos (no hay instalación desatendida) y correr `pve.sh` | C1, H5 | `pve.sh comprobar` |
| 3.4 | `make up`, `make servicios`, `make validar`, `keycloak.sh desplegar/validar` | C1, T3 | salidas y tiempos |
| 3.5 | Grabar el video de construcción desde vacío hasta el tablero (declarar que el SSD acelera los tiempos) | E7, G5 | enlace al video |
| 3.6 | **Solo si sobra RAM** (`free -m`): Windows Server 2025 Core + AD `ad.litoralcafe.mx`, NetBIOS `LITORAL` (`ben-cor-dc01` en `variables.tf`, hoy `enabled = false`; falta la plantilla 9001). Si no cabe, queda como deuda declarada con la medida de RAM | S3, S6, A2 | `free -m` + bitácora |



---

# ANEXO: `README.md`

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
| `TF_ENCRYPTION` | cifrado del estado de OpenTofu (laboratorio y nube) |
| `ARM_SUBSCRIPTION_ID` | suscripción de Azure (nube); la sesión se abre con `az login` |
| `TF_VAR_responsable` | matrícula del responsable (etiqueta obligatoria en la nube) |
| `TF_VAR_admin_cidr` | tu IP pública con `/32`: la única que puede entrar por SSH a la VM de la nube |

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
| 3 | **MANUAL** (o desatendido, sin probar): instalar Proxmox en hv01 y hv02 | `hv.sh datos <vm>` muestra los valores; al terminar, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>`. Alternativa: `hv.sh iso <vm>` prepara una ISO con `answer.toml` (requiere `proxmox-auto-install-assistant`) | sin medir |
| 4 | `aprovisionamiento/bootstrap/pve/pve.sh <paso>` | en orden: `nodo hq-xal-hv01`, `nodo hq-xal-hv02`, `cluster`, `qdevice`, `almacenamiento`, `plantilla`, `api` (con `--simular` primero; después `CONFIRMO=1`) | sin medir |
| 5 | `make up` | VMs ctl01, ldap01 e idp01 con OpenTofu y HA para 101/102 | **4 min 55 s** (07-12; antes 11 min 12 s) |
| 6 | `CONFIRMO=1 make servicios` | correo, DNS, portal de contingencia, respaldo diario y monitoreo en ctl01; OpenLDAP en ldap01; Keycloak + Grafana en idp01 | **19 min 54 s** desde VMs nuevas (descargas incluidas; `docs/evidencias/reconstruccion-2.md`); después ~1 min |
| 7 | `make validar` | correo (13), LDAP (13, con TLS), identidad (8), portal con SSO (10) y monitoreo (21): **65** | 11 s (medido) |

Comprobaciones de estado que no cambian nada: `make estado` (resumen en una pantalla), `pve.sh comprobar` (Proxmox, 31 puntos), `make check` (OpenTofu sin cambios = código 0) y `make as-built` (genera `docs/as-built.md`).

### Sede NUBE (Azure) y portal de trazabilidad

| # | Comando | Qué hace | Tiempo medido |
|---|---|---|---|
| 8 | `make nube-requisitos` | comprueba `tofu`, `az login`, variables y acceso a gw01 | segundos |
| 9 | `CONFIRMO=1 make nube-up` | VM B1s, NSG, IP con DNS, Blob, túnel WireGuard con gw01, portal con HTTPS y SSO, registro en Gatus | sin medir (no desplegado aún) |
| 10 | `configuracion/portal/portal.sh validar nube` | SSO con un usuario LDAP, escritura, API y CSRF | — |
| 11 | `make carga DESTINO=nube` | prueba de carga escalonada e informe en `docs/evidencias/carga-*` | ~2,5 min (laboratorio) |
| 12 | `CONFIRMO=1 make nube-destroy` | destruye todo y guarda la evidencia de C3 | — |

El mismo portal corre en ctl01 como **copia de contingencia** (`make portal`, `https://10.10.1.20:8443`), y lo despliega también `make servicios`. Prueba de carga del laboratorio: `make carga`. Detalles en `docs/adr/ADR-05-nube.md` y `docs/vpn-nube.md`.

**Tablero de monitoreo:** `configuracion/monitoreo/monitoreo.sh tablero` muestra el túnel SSH; después abre `http://127.0.0.1:8080`.

### Pasos manuales y deudas declaradas
- **Instalación de Proxmox:** `VBoxManage unattended` no reconoce la ISO de PVE 9.3.
- **Retirar la NAT temporal** de hv01/hv02 (`RETIRAR_NAT=1 pve.sh nodo <vm>` y quitar la `nic3` en VirtualBox con la VM apagada).
- **Sin prueba de punta a punta** desde un VirtualBox vacío: gw01 y NAS se validaron en VMs de prueba y `pve.sh` se comprobó contra el clúster existente.
- **Windows Server 2025 (deuda declarada por RAM).** `variables.tf` reserva 2560 MB para `ben-cor-dc01` en hv02, que tiene unos 1700 MB disponibles (medido el 29-11-2026), y Keycloak en idp01 usará hasta ~1150 MB más. Subir hv02 por encima de 4608 MB dejaría al anfitrión (15 GiB) sin margen. El código de OpenTofu ya contempla la VM (`enabled = false`) y la plantilla 9001 no existe. En un equipo con más RAM (estimado: 24 GB o más, sin probar) faltaría crear la plantilla 9001 y habilitar la VM.
- **La nube** está en código y probada en el laboratorio (portal en ctl01), pero no se ha desplegado en Azure: falta el CLI de Azure con la sesión iniciada en el anfitrión.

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


---

# ANEXO: `docs/runbook.md`

# Runbook de recuperación: Proyecto RAÍZ

Para el simulacro del auditor (P p.7): **detectar** la falla, **reconstruir solo con código y este runbook**, y comparar el tiempo real con el **RTO**.

**Regla:** nada se configura a mano dentro de los servidores. Todo paso manual se **declara en voz alta** como deuda técnica. Los marcados **[MANUAL]** abajo ya son deudas conocidas.

**Cómo leer el RTO:**
- **medido:** cronometrado en este laboratorio, con su sección de la bitácora (§).
- **estimado:** suma de tiempos medidos de sus pasos, sin probar de punta a punta.
- **sin medir:** no hay datos suficientes. No prometerlo en la defensa.

El almacenamiento es lento (VDI sobre HDD, incidente 18). Desde §25 el NAS usa la caché de E/S del anfitrión (215× más rápido en el NAS, 7,5× en ctl01), pero instalar paquetes en las VMs sigue tardando minutos.

---

## 0. Antes de empezar (siempre)

```bash
cd ~/raiz-e01
make doctor                     # herramientas, secretos, llave en ssh-agent, hv01 responde
free -m                         # el anfitrión necesita RAM libre para lo que se vaya a crear
VBoxManage list runningvms      # gw01, NAS, hv01 y hv02 deben aparecer
```

**Mientras se cronometra:** anotar la hora de la falla, la de detección y la de servicio restablecido. `RTO real = restablecido − falla`.

## 1. Tabla rápida

| Componente | Cómo se detecta | Reconstrucción | RTO |
|---|---|---|---|
| Contenedor `mail` | **tablero o API de Gatus** (`correo-*`): la alerta por correo **no puede salir** porque usa ese mismo servidor | `CONFIRMO=1 make servicios` | **medido 107 s** (detección 10 s, reconstrucción 35 s, arranque y validación 62 s; §23) |
| Contenedor `dns` | correo de Gatus (`dns-lab`) | `CONFIRMO=1 make servicios` | **medido 23 s** (§26); alerta por correo medida en 43 s (§21) |
| Contenedor `gatus` | el tablero no carga; `docker ps` en ctl01 | `CONFIRMO=1 make servicios` | **medido 20 s** (§26) |
| VM `ldap01` o `idp01` (caída del nodo) | Gatus `vm-hq-xal-*`; `ha-manager status` | **automática por HA** | **medido 167 s** (`docs/evidencias/ha-rto-1.log`) |
| VM 100/101/102 destruida | Gatus `vm-*`; `make check` muestra `to add` | `make up` y después §3.3 si es ctl01 | **medido** las tres VMs con todos sus servicios: up 4 min 55 s + servicios 19 min 54 s + validar 11 s, unos **25 min** sin incidentes (`docs/evidencias/reconstruccion-2.md`) |
| Directorio LDAP (ldap01) | Gatus `hq-xal-ldap01-ldap(s)`; `ldap.sh validar` | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` (si se recreó la VM: `make up` antes) | **medido 37 s** con `slapd` detenido (detección 31 s + recuperación 6 s, §27); VM recreada: sin medir |
| Identidad: Keycloak o Grafana (idp01) | correo de Gatus (`identidad/idp01-*`); `keycloak.sh validar` | `CONFIRMO=1 make servicios` (o solo `keycloak.sh desplegar`) | **medido 199 s** con los contenedores borrados (detección 22 s, reconstrucción 139 s, validación 38 s; §31) |
| Recurso SMB / permisos | `compartido.sh validar` falla | `CONFIRMO=1 compartido.sh desplegar` | sin medir (~1 min si no instala paquetes) |
| Datos de ctl01 (`/opt/raiz`) | `make validar` falla | `CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar` (§3.6) | **medido 88 s** hasta `make validar` = 0 (§26) |
| Router `gw01` | Gatus `hq-xal-gw01`; VLANs sin salida | §3.7 | estimado ~25 min (instalación medida ~17 min, §17) |
| NAS | Gatus `ben-coa-nas01*`; `pvesm status` inactivo; VMs congeladas | §3.8 **(pérdida de datos)** | sin medir (instalación medida ~29 min, §18, más la Capa 1 completa) |
| Nodo Proxmox | Gatus `hq-xal-hv0*`; `pvecm status` | §3.9 **[MANUAL]** | sin medir |
| Portal en ctl01 (contingencia) | Gatus `portal-lab` | `CONFIRMO=1 make portal` | **medido 58 s** con app y caddy borrados (detección 23 s; `docs/evidencias/rto-portal-1.log`) |
| Portal en la nube | Gatus `nube-portal` (se registra solo desde `tofu output`) | §3.11: `CONFIRMO=1 make nube-up` | sin medir (no desplegado) |

---

## 2. Detección

1. **Tablero:** `configuracion/monitoreo/monitoreo.sh tablero`, después abrir `http://127.0.0.1:8080`.
2. **Correo de alerta** en el buzón `rsolis@lab.litoralcafe.mx`, con asunto `<grupo>/<comprobación>: Alert triggered`. Llega tras 2 fallos seguidos (~1 min).
3. **Desde la consola, sin depender del monitoreo:**
   ```bash
   configuracion/monitoreo/monitoreo.sh validar        # qué comprobación falla
   make validar                                        # correo 13 + LDAP 13 + identidad 8 + monitoreo 20
   make check                                          # OpenTofu: si falta una VM, código 2 y "to add"
   aprovisionamiento/bootstrap/pve/pve.sh comprobar    # Proxmox: red, clúster, NFS, plantilla, API
   ```

**Punto ciego:** Gatus, el correo y el DNS viven en ctl01. **Si cae ctl01 no llega ninguna alerta**; se detecta con `make check`, en la interfaz de Proxmox o por SSH.

---

## 3. Procedimientos

### 3.1 Contenedor de correo, DNS o monitoreo detenido o borrado

```bash
CONFIRMO=1 make servicios      # vuelve a crear lo que falte; no regenera claves ni contraseñas
make validar                   # esperado: fallos=0 en correo, LDAP, identidad y monitoreo
```

Medido con `docker rm -f raiz-correo-mail-1` (§23): Gatus marca `correo-*` en rojo a los 10 s, `make servicios` recrea el contenedor en 35 s y `make validar` vuelve a 0 fallos 62 s después. **RTO 107 s.** En esa prueba Gatus intentó enviar la alerta y falló (`connection refused` al 587): para el contenedor de correo, la detección es el tablero.

Si solo está detenido, `docker compose up -d` (lo hace `make servicios`) lo arranca sin perder datos. Los buzones, la clave DKIM y las contraseñas están en `/opt/raiz/correo` de ctl01, fuera de los contenedores.

### 3.2 Caída de un nodo con VMs en HA (ldap01, idp01)

No hay que hacer nada: el HA de Proxmox las arranca en el otro nodo (QDevice mantiene el quórum).

```bash
ssh root@10.10.15.10 ha-manager status     # o 10.10.15.11 si cayó hv01
make check                                  # debe seguir en "No changes" (ignore_changes = [node_name])
```

Limitación: ctl01 (100) **no está en HA**. El retorno al nodo original no es automático y la RAM no alcanza para todo en un solo nodo.

### 3.3 VM creada por OpenTofu destruida (100, 101 o 102)

```bash
make check                     # ver qué falta ("to add"); si dice "must be replaced" o "to destroy", PARAR y revisar
make up                        # recrea solo lo que falta y vuelve a registrar el HA
make check                     # esperado: código 0
```

**Si la VM era ctl01 (100)**, además:

```bash
ssh-keygen -R 10.10.15.20      # la VM nueva tiene otra llave de host; sin esto los scripts fallan
CONFIRMO=1 make servicios      # Docker, correo, DNS y monitoreo
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # smbclient, credenciales y respaldo diario
make validar
```

Consecuencias que hay que **declarar**: se generan una **clave DKIM nueva** (el DNS del laboratorio se actualiza solo) y **contraseñas de buzón nuevas**. Los correos anteriores se pierden, salvo que se restaure el respaldo (§3.6). El primer despliegue de servicios tardó más de 10 min (descarga de imágenes, sin medir con precisión).

### 3.4 Recurso compartido SMB o permisos alterados

```bash
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # vuelve a aplicar usuarios, ACL y smb.conf
configuracion/almacenamiento/compartido.sh validar                # esperado: 11/11
```

Los archivos de usuarios no se borran. Si alguien borró datos de `sedes`, no hay respaldo de ese recurso todavía (deuda).

### 3.5 Monitoreo con comprobaciones de más o de menos

El inventario es código: `configuracion/monitoreo/inventario.tsv` más las VMs con `enabled = true` en `aprovisionamiento/variables.tf`.

```bash
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh desplegar
configuracion/monitoreo/monitoreo.sh validar
```

### 3.6 Restaurar el respaldo de ctl01

El temporizador `raiz-respaldo.timer` respalda `/opt/raiz` (correo, DNS, monitoreo, claves y contraseñas) cada día a las 02:30 en `//10.10.17.12/respaldos/ctl01` y conserva 7 copias.

```bash
configuracion/almacenamiento/compartido.sh respaldo                 # prueba: respalda, descarga, verifica SHA256 y compara
CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar     # restauración real del último respaldo
RESPALDO=ctl01-raiz-AAAAMMDD-HHMMSS.tar.gz CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar   # uno concreto
make validar
```

`restaurar` verifica el SHA256 **antes** de tocar nada, detiene monitoreo y correo, mueve la versión actual a `/opt/raiz.antes-<fecha>`, extrae el respaldo y vuelve a arrancar. **Medido: 88 s** hasta `make validar` = 0, sin pasos manuales (§26). Los correos recibidos después del respaldo quedan en la copia `.antes-`.

### 3.7 Router gw01 destruido

```bash
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh crear   # pide contraseña
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh instalar
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh configurar
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh validar     # 8/8
```

El nombre del TRUNK se toma de `aprovisionamiento/bootstrap/redes.sh detectar` (hoy `vboxnet1`). Antes de `crear` hay que liberar el nombre: si la VM vieja sigue registrada, `crear` se niega. **Validado solo en `gw01-test`** (§17), no sobre la red real. Mientras no haya gw01, las VMs pierden Internet y el enrutamiento entre VLAN, aunque el NFS (red de gestión) sigue funcionando.

### 3.8 NAS destruido (punto único de falla)

**Peor caso.** Se pierden los discos de todas las VMs (están en el NFS), los respaldos de ctl01 y el recurso `sedes`. RAID1 protege contra la falla de un disco, no contra la pérdida del NAS.

Orden de recuperación:

```bash
VM=ben-coa-nas01 ADMIN=hostonly:vboxnet0 TRUNK=hostonly:vboxnet1 SSH_PORT=2202 SYS_GB=20 RAID_GB=120 \
  aprovisionamiento/bootstrap/nas01/nas01.sh crear          # y luego: instalar, CONFIRMO_RAID=1 configurar, validar
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar
aprovisionamiento/bootstrap/pve/pve.sh qdevice --simular    # y después con CONFIRMO=1
aprovisionamiento/bootstrap/pve/pve.sh almacenamiento --simular
aprovisionamiento/bootstrap/pve/pve.sh plantilla --simular  # la 9000 vivía en el NFS: hay que recrearla
make up && CONFIRMO=1 make servicios && make validar
```

**Sin medir.** Las piezas se validaron por separado (§18, §19, §22). Mientras falte el NAS, el clúster conserva el quórum (2 nodos de 3 votos), pero ninguna VM puede arrancar.

### 3.9 Nodo Proxmox destruido [MANUAL]

1. En el nodo que sobrevive, sacar el nodo muerto del clúster: `pvecm delnode <nombre>`. **Sin esto no se puede volver a unir con el mismo nombre (sin probar).**
2. `aprovisionamiento/bootstrap/hv/hv.sh crear <vm>`, instalar Proxmox a mano con `hv.sh datos <vm>`, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>`. **[MANUAL: deuda declarada]**
3. `pve.sh nodo <vm>`, `pve.sh cluster`, `pve.sh qdevice` (cada uno con `--simular` primero y después `CONFIRMO=1`).
4. `pve.sh comprobar` (esperado `faltan=0`) y `make check`.

**Sin medir.** Unir un nodo nuevo con `pvecm add --use_ssh` desde el script no se ha probado (§19).

---

### 3.10 Keycloak o Grafana caídos o borrados (idp01)

```bash
CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar   # recrea contenedores; realm, LDAP y clientes idempotentes
configuracion/identidad/keycloak.sh validar                # esperado: 8 OK, fallos=0
```

Los datos (realm en PostgreSQL y Grafana) viven en `/opt/raiz/identidad` de idp01, fuera de los contenedores. Si se perdió
la VM, `make up` primero (idp01 está en HA y suele volver sola, §3.2). Simulacro repetible: `CONFIRMO=1 pruebas/rto-identidad.sh`
(medido 199 s; Keycloak tarda ~2 min en arrancar por la CPU `x86-64-v2-AES` anidada). Si el despliegue para en
"idp01 solo tiene N MB disponibles", revisar `free -m` en idp01: el mínimo exigido en el primer despliegue es 1300 MB.

### 3.11 Portal de trazabilidad en la nube destruido o caído

**Detección:** Gatus marca `nube-portal` en rojo y envía un correo.

```bash
make nube-estado                       # ¿queda VM? /salud, handshake del túnel, recursos en el estado
CONFIRMO=1 make nube-up                # recrea lo que falte: VM + cloud-init + túnel + portal + monitoreo (idempotente)
configuracion/portal/portal.sh validar nube    # SSO, escritura y API: fallos=0
```

Si solo cayó el contenedor: `CONFIRMO=1 configuracion/portal/portal.sh desplegar nube`. Los datos de una VM nueva empiezan vacíos (solo los lotes de semilla). Para recuperarlos, se toma el último volcado (`raiz-respaldo` en ctl01 los guarda en `//10.10.17.12/respaldos/portal`, y la nube en Blob `respaldos`) y se carga con `gunzip -c <archivo> | docker exec -i raiz-portal-db-1 psql -U portal -d trazabilidad` en la VM nueva. **RTO sin medir** (requiere `az login`).

### 3.12 Se cierra la cuenta de la nube (contingencia)

El mismo portal corre en ctl01 como copia de contingencia (`make portal` → `https://10.10.1.20:8443`, CA interna de Caddy, 1 proceso). Para llevarle los datos de la nube: `raiz-respaldo portal-prueba` comprueba el último volcado. Para cargarlo de verdad, usa el mismo `psql` de §3.11 dentro de ctl01. Si la cuenta sigue viva, no olvides `CONFIRMO=1 make nube-destroy` (C3).

## 4. Después de cualquier recuperación

1. `make check` → código 0. Si aparece `must be replaced` o `to destroy`, **no aplicar**: revisar.
2. `make validar` y `compartido.sh validar` → `fallos=0`.
3. Si hubo `tofu apply -target`, correr `tofu plan` completo.
4. Anotar en `docs/bitacora/` la falla, la detección, los comandos, el RTO real y las intervenciones manuales declaradas.

## 5. Deudas que afectan al simulacro

- Proxmox se instala a mano (§3.9).
- Monitoreo, correo y DNS en el mismo ctl01: sin alertas si cae ctl01, y sin alerta por correo si cae el propio contenedor de correo (medido, §23).
- El NAS es punto único de falla para todos los discos y los respaldos (falta la copia fuera del NAS).
- E/S lenta por VDI en HDD (incidente 18, mitigado en §25): los RTO reales pueden superar las estimaciones. Con la caché del anfitrión, un corte de luz puede perder escrituras recientes del NAS.
- Sin medir: ctl01 completo, LDAP reconstruido, gw01 real, NAS real y nodo Proxmox.


---

# ANEXO: `Makefile`

.RECIPEPREFIX := >
SHELL   := /bin/bash
IAC     := aprovisionamiento
SECRETS ?= $(HOME)/.raiz_secrets.env
PVE     := root@10.10.15.10
BOOT    := aprovisionamiento/bootstrap
.PHONY: doctor init up ha check destroy secrets-scan bootstrap-plan bootstrap servicios validar estado as-built contexto \
        portal nube-requisitos nube-plan nube-up nube-estado nube-destroy carga

# Capa 0 (VirtualBox): 'bootstrap-plan' solo lee; 'bootstrap' exige CONFIRMO=1.
bootstrap-plan:
> $(BOOT)/bootstrap.sh plan

bootstrap:
> $(BOOT)/bootstrap.sh ejecutar

doctor:
> @command -v tofu >/dev/null || { echo "FALTA tofu"; exit 1; }
> @command -v gitleaks >/dev/null || { echo "FALTA gitleaks"; exit 1; }
> @test -f $(SECRETS) || { echo "FALTA $(SECRETS) (ver .env.example)"; exit 1; }
> @[ "$$(stat -c %a $(SECRETS))" = "600" ] || { echo "$(SECRETS) debe tener permisos 600"; exit 1; }
> @ssh-add -l >/dev/null 2>&1 || { echo "FALTA llave en ssh-agent (ssh-add)"; exit 1; }
> @ping -c1 -W2 10.10.15.10 >/dev/null || { echo "hv01 no responde"; exit 1; }
> @echo "doctor OK"

init:
> source $(SECRETS) && cd $(IAC) && tofu init -input=false

up: doctor init
> source $(SECRETS) && cd $(IAC) && tofu apply -auto-approve -input=false
> $(MAKE) ha

ha:
> ssh $(PVE) 'for id in 101 102; do ha-manager status | grep -q "vm:$$id " || ha-manager add vm:$$id --state started --max_restart 2 --max_relocate 2; done'

check:
> source $(SECRETS) && cd $(IAC) && tofu plan -detailed-exitcode -input=false

destroy: doctor
> -ssh $(PVE) 'ha-manager remove vm:101; ha-manager remove vm:102'
> source $(SECRETS) && cd $(IAC) && tofu destroy -auto-approve -input=false

# Servicios (despues de 'make up'): correo, DNS y monitoreo en ctl01; directorio LDAP en ldap01; Keycloak + Grafana en idp01.
# 'servicios' exige CONFIRMO=1; 'validar' solo comprueba (envia un correo de prueba).
servicios:
> configuracion/correo/correo.sh desplegar
> configuracion/directorio/ldap.sh desplegar
> configuracion/identidad/keycloak.sh desplegar
> configuracion/portal/portal.sh desplegar lab
> configuracion/almacenamiento/compartido.sh desplegar
> configuracion/monitoreo/monitoreo.sh desplegar

validar:
> configuracion/correo/correo.sh validar
> configuracion/directorio/ldap.sh validar
> configuracion/identidad/keycloak.sh validar
> configuracion/portal/portal.sh validar lab
> configuracion/monitoreo/monitoreo.sh validar

# Portal de trazabilidad (U7). En el laboratorio (ctl01) queda como copia de contingencia de la nube.
portal:
> configuracion/portal/portal.sh desplegar lab

# Sede NUBE (Azure): 'nube-up' crea VM, VPN, portal y monitoreo; 'nube-destroy' guarda la evidencia de C3.
nube-requisitos:
> aprovisionamiento/nube/nube.sh requisitos

nube-plan:
> aprovisionamiento/nube/nube.sh plan

nube-up:
> aprovisionamiento/nube/nube.sh crear

nube-estado:
> aprovisionamiento/nube/nube.sh estado

nube-destroy:
> aprovisionamiento/nube/nube.sh destruir

# Prueba de carga (U2) desde ctl01; DESTINO=lab o nube.
carga:
> pruebas/carga.sh $(or $(DESTINO),lab)

# Solo lectura: resumen en una pantalla y ficha as-built generada desde el codigo.
estado:
> @pruebas/estado.sh

as-built:
> pruebas/as-built.sh

secrets-scan:
> gitleaks detect --source . --redact

# Paquetes de contexto para la IA de cada integrante (docs/paquetes/integrante-N.md); solo lee archivos de Git.
contexto:
> docs/paquetes/generar.sh


---

# ANEXO: `docs/adr/ADR-01-plataforma-virtualizacion.md`

# ADR-01: Plataforma de virtualización del laboratorio

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Plataforma / hipervisor (U6) |
| Responsable y firma | ______________________ |

## Contexto
El proyecto exige VMs por sede creadas desde código sobre un hipervisor elegido, con un nodo Debian 13 y uno Windows Server 2025 (P p.4), y la ficha sitúa el hipervisor en `hq-xal-hv01`, tipo 1 a elección (F p.9). Solo hay **un portátil**: Debian 13, CPU AMD de 12 hilos, **15 GiB de RAM** y los discos virtuales en un HDD. El diseño original (2 nodos de 12 GB y anfitrión de 32 GB o más) no cabe.

## Opciones consideradas
1. **VirtualBox en el anfitrión con Proxmox VE 9.3 anidado (2 nodos)** y la infraestructura base (router y NAS) como VMs de VirtualBox.
2. **Solo VirtualBox**: todas las VMs directamente en el anfitrión.
3. **KVM/libvirt en el anfitrión con Proxmox anidado.**
4. **Proxmox instalado directamente en el equipo** (bare metal).

## Criterios
Hipervisor tipo 1 y clúster con HA demostrable · que funcione en el único equipo disponible sin borrar su sistema · RAM · reproducibilidad en otra máquina con VirtualBox · riesgo de inestabilidad.

| Criterio | 1. VBox + PVE anidado | 2. Solo VBox | 3. KVM + PVE anidado | 4. PVE bare metal |
|---|---|---|---|---|
| Tipo 1, clúster, HA | sí (PVE) | no | sí | sí, pero un solo nodo |
| Sin reinstalar el equipo | sí | sí | sí | **no** |
| RAM | justa (diseño reducido) | la mejor | justa | buena |
| Reproducible en otro equipo | sí, con VirtualBox | sí | menos habitual en equipos de estudiantes | no |
| Riesgo | anidación AMD frágil | bajo | KVM del anfitrión choca con VirtualBox | pérdida del sistema actual |

## Decisión
**Opción 1.** VirtualBox 7.2 en el anfitrión. Dentro, `hq-xal-gw01` (router), `ben-coa-nas01` (NAS con RAID1, NFS y QDevice) y dos nodos Proxmox VE 9.3 en clúster `raiz-cluster` con QDevice (3 votos). Las VMs de servicio corren dentro de Proxmox. Se adopta un **diseño reducido**: hv01 y hv02 de 4,5 GB, gw01 de 512 MB y NAS de 1,5 GB.

## Consecuencias aceptadas
- `kvm`/`kvm_amd` quedan descargados y bloqueados en el anfitrión (`VERR_SVM_IN_USE`); no se puede usar KVM local mientras dure el proyecto.
- Anidación AMD frágil: dos *Guru Meditation* con CPU `host` y `virt-customize`. Se usa CPU `kvm64` y cloud-init en lugar de `virt-customize`. Hubo un reinicio simultáneo de ambos nodos sin causa confirmada.
- **Excepción:** idp01 usa el modelo `x86-64-v2-AES` (no `host`), porque la imagen de Keycloak (UBI 9) aborta con `CPU does not support x86-64-v2` sobre `kvm64` (bitácora §30).
- La RAM no alcanza para todas las VMs del diseño, para Windows y para el retorno del HA a la vez. **Windows Server 2025 queda como deuda declarada**: 2560 MB pedidos frente a ~1700 MB libres en hv02 (README §3).
- Proxmox no se instala con `VBoxManage unattended` (ISO no reconocida): es el único paso manual de la construcción.
- E/S lenta por VDI sobre HDD y NFS `sync` (bitácora, incidente 18).
- El NAS es punto único de falla del almacenamiento compartido.

## Fuentes
- Proxmox VE Administration Guide: https://pve.proxmox.com/pve-docs/
- Oracle VM VirtualBox User Manual (virtualización anidada, instalación desatendida): https://www.virtualbox.org/manual/
- Mediciones propias: `docs/bitacora/bitacora-01.md` (§12, incidentes 2 y 18) y `docs/evidencias/ha-rto-1.log` (RTO de HA 167 s).

*Borrador preparado con asistencia de IA a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-02-aprovisionamiento.md`

# ADR-02: Herramienta de aprovisionamiento

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Aprovisionamiento (U8) |
| Responsable y firma | ______________________ |

## Contexto
Las VMs deben crearse desde código con un punto de entrada único para crear y otro para destruir, sin secretos en el repositorio (P p.4-5). Hay dos niveles: la **Capa 0** (VMs de VirtualBox: router, NAS y nodos Proxmox) y las **VMs de servicio dentro de Proxmox**. El ADR debe decir si la herramienta es declarativa o imperativa, dónde vive el estado y si sirve para el laboratorio y la nube (P p.5).

## Opciones consideradas
1. **OpenTofu + proveedor `bpg/proxmox`** para las VMs de Proxmox, y **scripts Bash con `VBoxManage`** para la Capa 0.
2. **Terraform** (mismo lenguaje HCL) con el mismo proveedor.
3. **Vagrant** para la Capa 0 y scripts para Proxmox.
4. **Pulumi** (lenguaje de programación general).

## Criterios
Declarativo con plan previo (`plan`) · licencia libre · soporte de Proxmox y de la nube · estado cifrado fuera de Git · curva de aprendizaje y tiempo disponible.

| Criterio | 1. OpenTofu + Bash | 2. Terraform | 3. Vagrant | 4. Pulumi |
|---|---|---|---|---|
| Declarativo con plan | sí (Proxmox) | sí | parcial | sí |
| Licencia | MPL-2.0 | BSL 1.1 (desde 2023) | MIT | Apache-2.0 |
| Proxmox y nube | sí (`bpg/proxmox`, proveedores de nube) | sí | no hay nube; Proxmox sin *box* | sí |
| Estado cifrado nativo | sí (`TF_ENCRYPTION`) | no en la versión libre | n/a | con servicio o clave propia |
| Tiempo para el equipo | bajo (HCL conocido) | bajo | medio | alto |

## Decisión
**Opción 1.** OpenTofu 1.13.10 con `bpg/proxmox` 0.124.0 (fijado en `.terraform.lock.hcl`) para ctl01, ldap01 e idp01 a partir de la plantilla 9000. La Capa 0 se crea con scripts Bash idempotentes (`aprovisionamiento/bootstrap/`): `VBoxManage unattended` para Debian y detección de redes, NIC y discos por MAC, serie o by-id. El estado de OpenTofu vive en el anfitrión, cifrado e ignorado por Git. Puntos de entrada: `make bootstrap`, `make up`, `make destroy`.

## Consecuencias aceptadas
- La Capa 0 es imperativa: la idempotencia se garantiza en cada script (`cambios=0` al repetir) y no con un plan.
- Se mantiene `lifecycle { ignore_changes = [node_name] }` para que el HA mueva VMs sin que OpenTofu proponga reemplazarlas.
- `make destroy` solo destruye las VMs de OpenTofu; destruir la Capa 0 no se automatiza a propósito (irreversible).
- El estado local obliga a que solo un equipo aplique cambios (no hay backend remoto).
- La misma herramienta puede servir para la nube con su proveedor (ver ADR-05).

## Fuentes
- OpenTofu documentation (incluye cifrado del estado): https://opentofu.org/docs/
- Proveedor `bpg/proxmox`: https://github.com/bpg/terraform-provider-proxmox
- HashiCorp, cambio de licencia a BSL: https://www.hashicorp.com/blog/hashicorp-adopts-business-source-license
- Vagrant documentation: https://developer.hashicorp.com/vagrant/docs
- Pulumi documentation: https://www.pulumi.com/docs/
- Evidencia propia: `docs/evidencias/reconstruccion-1.md` (`make up` 11 min 12 s; `make check` = 0).

*Borrador preparado con asistencia de IA a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-03-configuracion.md`

# ADR-03: Herramienta de configuración

| Campo | Valor |
|---|---|
| Estado | Aceptada (Linux); Windows pendiente |
| Fecha | 29-11-2026 |
| Capa | Configuración (U8) |
| Responsable y firma | ______________________ |

## Contexto
Una vez creadas las VMs hay que configurarlas de forma idempotente: router con VLANs y NAT, NAS con RAID, NFS y SMB, Proxmox (red, clúster, QDevice, almacenamiento, plantilla), correo, DNS, monitoreo y respaldos. El ADR debe decir cómo se configura Windows y Linux, cómo se garantiza la idempotencia y cómo se manejan los secretos (P p.5). Restricciones: poco tiempo, RAM justa y un único anfitrión como nodo de control.

## Opciones consideradas
1. **cloud-init para el primer arranque + scripts Bash idempotentes ejecutados por SSH** desde el anfitrión.
2. **Ansible** (roles y playbooks por SSH).
3. **Salt o Puppet** (agente en cada nodo).
4. **Solo cloud-init.**

## Criterios
Idempotencia comprobable · secretos fuera de Git · dependencias en el nodo de control y en los servidores · soporte de Windows · tiempo disponible.

| Criterio | 1. cloud-init + Bash | 2. Ansible | 3. Salt/Puppet | 4. Solo cloud-init |
|---|---|---|---|---|
| Idempotencia | propia, verificada (`cambios=0`) | nativa en módulos | nativa | solo primer arranque |
| Agentes o dependencias | ninguno (SSH y Bash) | Python en los nodos, Ansible en el control | agente y servidor (RAM) | ninguno |
| Windows | no resuelto | sí (WinRM) | sí | Cloudbase-Init |
| Secretos | generados en el servidor, nunca impresos | Ansible Vault | propios | en la *user-data* |
| Tiempo | bajo (ya probado) | medio (aprender roles) | alto | bajo, insuficiente |

## Decisión
**Opción 1.** cloud-init instala el agente QEMU en el primer arranque (*vendor-data*), sin `virt-customize`, que coincidió con caídas de la anidación. La configuración posterior son scripts Bash que escriben cada archivo **solo si cambia**, cuentan los cambios y se repiten hasta `cambios=0`. Cada componente tiene un `validar` de solo lectura. Contraseñas, clave DKIM y certificados se generan dentro del servidor con permisos 600 y nunca se muestran; los cambios que pueden romper algo exigen `CONFIRMO=1` (y `CONFIRMO_RAID=1` para el RAID).

## Consecuencias aceptadas
- Más código propio que mantener que con Ansible, sin inventario ni roles estándar.
- La idempotencia está **demostrada por componente** (gw01, NAS, correo, monitoreo, SMB: `cambios=0`), pero no en la cadena completa.
- **Windows queda sin herramienta probada**: si se implementa, la opción prevista es Cloudbase-Init y PowerShell DSC (o Ansible por WinRM), en un ADR aparte.
- Las salidas de `VBoxManage unattended` imprimen la contraseña; se filtran con `sed` (bitácora, incidente 10).

## Fuentes
- cloud-init documentation: https://cloudinit.readthedocs.io/
- Ansible documentation: https://docs.ansible.com/
- Salt Project documentation: https://docs.saltproject.io/
- Cloudbase-Init documentation: https://cloudbase-init.readthedocs.io/
- Evidencia propia: `docs/bitacora/bitacora-01.md` §17-§22 (validaciones e idempotencia), incidentes 3 y 10.

*Borrador preparado con asistencia de IA a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-04-contenedores.md`

# ADR-04: Contenedores

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Contenedores (U6) |
| Responsable y firma | ______________________ |

## Contexto
Al menos tres servicios deben correr en contenedores, dentro de las VMs o en la nube (P p.4). El ADR debe decir qué se contenedoriza, qué no y por qué (P p.5). La VM disponible para servicios, `hq-xal-ctl01`, tiene **1 GB de RAM** y los nodos Proxmox no tienen margen para VMs nuevas.

## Opciones consideradas
1. **Docker Engine + Docker Compose** (paquetes de Debian 13) dentro de las VMs.
2. **Podman + podman-compose** (sin demonio).
3. **k3s** (Kubernetes ligero).
4. **Servicio de contenedores administrado de la nube** para todo.

## Criterios
RAM en una VM de 1 GB · definición declarativa versionable · imágenes mantenidas para correo y DNS · familiaridad del equipo · funcionamiento sin Internet público hacia el laboratorio.

| Criterio | 1. Docker + Compose | 2. Podman | 3. k3s | 4. Nube administrada |
|---|---|---|---|---|
| RAM | baja (demonio + contenedores) | la más baja | alta para 1 GB | no consume del laboratorio |
| Declarativo | `compose.yaml` | compatible con Compose | manifiestos | depende del proveedor |
| Imágenes de correo y DNS | docker-mailserver, CoreDNS | las mismas | las mismas | correo entrante difícil |
| Familiaridad | alta | media | baja | media |
| Servicios internos del laboratorio | sí | sí | sí | no (sin VPN) |

## Decisión
**Opción 1** en ctl01. Tres servicios en contenedores, todos validados:

| Servicio | Imagen | Memoria medida | Por qué en contenedor |
|---|---|---|---|
| Correo (Postfix, Dovecot, OpenDKIM, OpenDMARC) | `docker-mailserver:15` | ~60 MB | se reconstruye en 107 s |
| DNS (`lab` e `int.litoralcafe.mx`) | `coredns/coredns:1.12.1` | ~16 MB | zona generada con la clave DKIM |
| Monitoreo | `twinproduction/gatus:v5.38.0` | 7-11 MB | ver ADR-06 |

Previstos en contenedor: LDAP en ldap01 y Keycloak en idp01. **No se contenedorizan:** el router (necesita las VLAN del kernel), el NAS (RAID sobre discos virtuales, exigido por P p.4), los nodos Proxmox y el controlador de dominio Windows.

## Consecuencias aceptadas
- El correo, el DNS y el monitoreo comparten ctl01: si cae la VM, caen los tres, y el monitoreo no puede avisar por correo de la caída del correo (medido, bitácora §23).
- Imágenes fijadas por versión. docker-mailserver avisa de que hay una versión 17; actualizarla queda pendiente.
- Con `--no-install-recommends` hubo que declarar `docker-cli` aparte (incidente 15).
- Los datos y secretos viven fuera de los contenedores (`/opt/raiz`) y se respaldan cada día en el NAS.

## Fuentes
- Docker Compose documentation: https://docs.docker.com/compose/
- Podman documentation: https://docs.podman.io/
- K3s documentation: https://docs.k3s.io/
- docker-mailserver documentation: https://docker-mailserver.github.io/docker-mailserver/latest/
- CoreDNS manual: https://coredns.io/manual/toc/
- Evidencia propia: bitácora §20, §21 y §23 (validaciones 13/13 y 15/15; RTO 107 s).

*Borrador preparado con asistencia de IA a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/bitacora/bitacora-01.md`

# Bitácora técnica: Proyecto RAÍZ · Integrante 1 (Proxmox)

Guardar como `docs/bitacora/bitacora-01.md`. **Sin contraseñas**: se escriben `<SECRETO>`.
Los comandos se reconstruyeron de lo ejecutado durante la sesión. Donde no se pegó la salida se marca como *sin salida pegada*.

---

## 0. Entorno

| Dato | Valor |
|---|---|
| Fechas | 27 y 28 de noviembre de 2026 |
| Anfitrión | Debian 13 trixie, kernel 6.12.107 al inicio y 6.12.118 tras actualizar |
| CPU / RAM | AMD, 12 hilos (`svm` presente) / 15 GiB (12 GiB disponibles) |
| Disco | `/dev/sdb8` montado en `/home`, 360 GB (341 GB libres al inicio) |
| Secure Boot | disabled |
| Hipervisor | VirtualBox 7.2.22r175245 (repositorio de Oracle) |
| Proxmox | PVE 9.3 (`proxmox-ve_9.3-1.iso`, trixie) |
| Usuario en las VMs Debian | `usuario1` (contraseñas: `<SECRETO>`) |

**Decisión de diseño:** la RAM del anfitrión (15 GB) no alcanza para los ~30.5 GB del diseño original. Se adopta el **diseño reducido**, que debe quedar en ADR-01 y avisarse al profesor. Estimaciones de RAM, aún por medir:

| VM | RAM |
|---|---|
| gw01 | 512 MB |
| NAS | 1536 MB |
| hv01 | 4608 MB |
| hv02 | 4608 MB (aún sin crear) |

---

## 1. Verificación del anfitrión [MANUAL]

```
. /etc/os-release; echo "$PRETTY_NAME"; uname -r
nproc
lscpu | grep -E 'Model name|Virtualization'
grep -cE 'vmx|svm' /proc/cpuinfo
free -h
df -h /home
lsmod | grep -E 'kvm|vbox'
mokutil --sb-state
for c in git ssh make curl wget vboxmanage tofu; do printf "%-10s" $c; command -v $c || echo "NO"; done
```

**Resultado:** todo OK salvo RAM insuficiente (15 GB). Faltaban `git`, `vboxmanage` y `tofu`. `kvm_amd` estaba cargado.

## 2. Git y VirtualBox [MANUAL]

```
sudo apt update && sudo apt install -y git
sudo apt install -y curl gnupg ca-certificates dkms linux-headers-amd64
curl -fsSL https://www.virtualbox.org/download/oracle_vbox_2016.asc | sudo gpg --dearmor -o /usr/share/keyrings/oracle-virtualbox-2016.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/oracle-virtualbox-2016.gpg] https://download.virtualbox.org/virtualbox/debian trixie contrib" | sudo tee /etc/apt/sources.list.d/virtualbox.list
sudo apt update
sudo apt install -y virtualbox-7.2
sudo usermod -aG vboxusers $USER
```

**Resultado:** Git 2.47.3 y VirtualBox 7.2.22. Debian 13 ya no incluye VirtualBox en sus repositorios, por eso se usa el de Oracle.

**Incidente 1: `vboxdrv` no cargado.** `VBoxManage --version` avisó que el módulo no estaba cargado y reportaba "nested HW virtualization: no".
- **Causa:** los módulos del kernel no estaban compilados para el kernel en uso.
- **Solución:** reiniciar, instalar las cabeceras exactas y recompilar:

```
sudo apt install -y linux-headers-$(uname -r)
sudo /sbin/vboxconfig
lsmod | grep vbox
VBoxManage list hostinfo | grep -iE 'nested|virtualization'
```

- **Resultado:** `vboxdrv`, `vboxnetflt` y `vboxnetadp` cargados, y "nested HW virtualization: yes".

*Nota:* `sudo apt autoremove` quitaría el `linux-image-6.12.94` sobrante. No afecta al proyecto.

## 3. Redes host-only [MANUAL]

```
sudo mkdir -p /etc/vbox
echo '* 10.10.0.0/16' | sudo tee /etc/vbox/networks.conf
VBoxManage hostonlyif create
VBoxManage hostonlyif create
VBoxManage hostonlyif ipconfig vboxnet0 --ip 10.10.15.1 --netmask 255.255.255.0
sudo ip link set vboxnet1 up
VBoxManage list dhcpservers
```

| Red | Interfaz | IP del host |
|---|---|---|
| RAIZ-ADMIN | vboxnet0 | 10.10.15.1/24 |
| RAIZ-TRUNK | vboxnet1 | ninguna |

**Resultado:** vboxnet0 con `10.10.15.1/24`, vboxnet1 sin IPv4 en el kernel, DHCP desactivado en ambas. VirtualBox guarda `192.168.57.1` como dato de configuración para vboxnet1, pero el kernel no lo aplica. Ambas aparecen `DOWN` hasta que arranca una VM, y es normal.

**Pendiente:** comprobar que ambas interfaces y la IP sobreviven a un reinicio del anfitrión.

## 4. ISOs [MANUAL]

Guardadas en `~/isos` (fuera del repo).

```
mkdir -p ~/isos && cd ~/isos
B=https://cdimage.debian.org/debian-cd/current/amd64/iso-cd
curl -fsSL $B/SHA256SUMS -o SHA256SUMS
ISO=$(grep netinst SHA256SUMS | awk '{print $2}' | head -1); echo "$ISO"
wget -c $B/$ISO
grep " $ISO" SHA256SUMS | sha256sum -c -
```

| Archivo | Uso |
|---|---|
| `debian-13.8.0-amd64-netinst.iso` (SHA256: coincide) | gw01 y NAS |
| `proxmox-ve_9.3-1.iso` | hv01 y hv02 |
| `26100.32230...SERVER_EVAL_x64FRE_es-es.iso` | plantilla Windows 9001 |
| `virtio-win-0.1.302.iso` | drivers de Windows |

La imagen genericcloud de Debian 13 (`.qcow2`) se descargará más adelante, dentro de hv01.

## 5. hq-xal-gw01: creación [MANUAL]

```
VM=hq-xal-gw01
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory 1024 --cpus 1 --graphicscontroller vmsvga --vram 16 \
  --nic1 hostonly --hostonlyadapter1 vboxnet1 --nictype1 82540EM --nicpromisc1 allow-all \
  --nic2 nat --nictype2 82540EM
VBoxManage createmedium disk --filename "$HOME/VirtualBox VMs/$VM/$VM.vdi" --size 10240 --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$HOME/VirtualBox VMs/$VM/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$HOME/isos/debian-13.8.0-amd64-netinst.iso"
VBoxManage startvm $VM
```

**Incidente 2: `VERR_SVM_IN_USE`.** `startvm` falló: "AMD-V is being used by another hypervisor".
- **Causa:** el módulo `kvm_amd` del anfitrión tenía el control de AMD-V.
- **Solución** (*sin salida pegada*, pero la VM arrancó después):

```
sudo modprobe -r kvm_amd kvm
printf 'install kvm_amd /bin/false\ninstall kvm /bin/false\n' | sudo tee /etc/modprobe.d/raiz-no-kvm.conf
sudo update-initramfs -u
VBoxManage startvm hq-xal-gw01
```

- **Consecuencia:** mientras dure el proyecto el anfitrión no puede usar KVM, QEMU ni libvirt. Para revertirlo: borrar ese archivo y ejecutar `update-initramfs -u`.

**Instalación de Debian:** hostname `hq-xal-gw01`, dominio `int.litoralcafe.mx`, red por la interfaz NAT, solo servidor SSH y utilidades estándar.

**Después de instalar:**

```
VBoxManage modifyvm hq-xal-gw01 --memory 512
VBoxManage storageattach hq-xal-gw01 --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage controlvm hq-xal-gw01 natpf2 "ssh,tcp,127.0.0.1,2201,,22"
ssh -p 2201 usuario1@127.0.0.1
```

**Nombres de NIC:** `enp0s3` es TRUNK y `enp0s8` es NAT. RAM total 464 MB.

*Nota:* no hay `sudo` en la VM, se usa `su -`.

## 6. hq-xal-gw01: router inter-VLAN con NAT [MANUAL]

```
su -
apt update
DEBIAN_FRONTEND=noninteractive apt install -y vlan iptables-persistent
modprobe 8021q && echo 8021q > /etc/modules-load.d/8021q.conf

cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto enp0s8
iface enp0s8 inet dhcp

auto enp0s3
iface enp0s3 inet static
    address 10.10.1.1/24

auto enp0s3.17
iface enp0s3.17 inet static
    address 10.10.17.1/24

auto enp0s3.33
iface enp0s3.33 inet static
    address 10.10.33.1/24

auto enp0s3.49
iface enp0s3.49 inet static
    address 10.10.49.1/24
EOF
ifup enp0s3 enp0s3.17 enp0s3.33 enp0s3.49

echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-router.conf && sysctl --system | grep ip_forward
iptables -t nat -C POSTROUTING -s 10.10.0.0/16 -o enp0s8 -j MASQUERADE 2>/dev/null \
  || iptables -t nat -A POSTROUTING -s 10.10.0.0/16 -o enp0s8 -j MASQUERADE
netfilter-persistent save
```

**Validación:**
- `ip -br a` muestra `10.10.1.1/24` en `enp0s3` y `10.10.17.1`, `10.10.33.1` y `10.10.49.1` en las subinterfaces;
- `ping 1.1.1.1` sin pérdida (por la NAT);
- regla MASQUERADE presente;
- `net.ipv4.ip_forward = 1`.

**Idempotencia:** los archivos se sobrescriben con `>` y la regla de iptables usa `-C ||`, así que repetir el bloque no duplica nada. La IP de la VLAN 1 va en la interfaz base porque esa VLAN sale sin etiqueta.

**Pendiente:** confirmar el snapshot `gw01-listo` (`VBoxManage snapshot hq-xal-gw01 take gw01-listo`).

## 7. ben-coa-nas01: creación [MANUAL]

```
VM=ben-coa-nas01
RAID_DISK_GB=120
D="$HOME/VirtualBox VMs/$VM"
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory 2048 --cpus 2 --graphicscontroller vmsvga --vram 16 \
  --nic1 hostonly --hostonlyadapter1 vboxnet0 --nictype1 82540EM \
  --nic2 hostonly --hostonlyadapter2 vboxnet1 --nictype2 82540EM --nicpromisc2 allow-all \
  --nic3 nat --nictype3 82540EM
VBoxManage createmedium disk --filename "$D/$VM.vdi" --size 20480 --variant Standard
VBoxManage createmedium disk --filename "$D/raid1.vdi" --size $((RAID_DISK_GB*1024)) --variant Standard
VBoxManage createmedium disk --filename "$D/raid2.vdi" --size $((RAID_DISK_GB*1024)) --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$D/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type hdd --medium "$D/raid1.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 2 --device 0 --type hdd --medium "$D/raid2.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 3 --device 0 --type dvddrive --medium "$HOME/isos/debian-13.8.0-amd64-netinst.iso"
VBoxManage modifyvm $VM --natpf3 "ssh,tcp,127.0.0.1,2202,,22"
VBoxManage startvm $VM
```

**Instalación de Debian:** hostname `ben-coa-nas01`, red por la tercera interfaz (NAT), particionado solo en el disco de 20 GB (los dos de 120 GB sin tocar), solo servidor SSH y utilidades estándar.

**Nombres de NIC:**

| NIC | Rol | Nombre |
|---|---|---|
| NIC1 | ADMIN | `enp0s3` |
| NIC2 | TRUNK | `enp0s8` |
| NIC3 | NAT | `enp0s9` |

**Incidente 3: orden de discos distinto al de la guía.** El disco del sistema (20 G) resultó ser `sdb`, y el RAID quedaba en `sda` y `sdc`. Copiar `wipefs -a /dev/sdb /dev/sdc` de la guía habría borrado el sistema. Se identificaron por tamaño y número de serie (`lsblk -o NAME,SIZE,TYPE,SERIAL`).

## 8. NAS: paquetes [MANUAL]

Se instalan todos con la NAT activa, porque después el NAS pierde Internet.

```
su -
apt update
DEBIAN_FRONTEND=noninteractive apt install -y mdadm nfs-kernel-server corosync-qnetd vlan
modprobe 8021q && echo 8021q > /etc/modules-load.d/8021q.conf
```

**Resultado:** mdadm 4.4, nfs-kernel-server 2.8.3, corosync-qnetd 3.0.3 y vlan 2.0.5 instalados.

## 9. NAS: RAID1, sistema de archivos y carpetas [MANUAL]

```
hostnamectl set-hostname ben-coa-nas01.int.litoralcafe.mx
ls -l /dev/disk/by-id/ | grep -E 'VBa03387b7|VBa9d56f01' | grep -v part

wipefs -a /dev/sda /dev/sdc
mdadm --create /dev/md0 --level=1 --raid-devices=2 --metadata=1.2 --assume-clean /dev/sda /dev/sdc
cat /proc/mdstat

mdadm --detail --scan > /etc/mdadm/mdadm.conf
update-initramfs -u
mkfs.ext4 -L RAID_RAIZ /dev/md0
mkdir -p /srv/storage
grep -q RAID_RAIZ /etc/fstab || echo 'LABEL=RAID_RAIZ /srv/storage ext4 defaults,noatime,nofail 0 2' >> /etc/fstab
systemctl daemon-reload
mount -a

mkdir -p /srv/storage/proxmox /srv/storage/sedes
install -d -m 700 /srv/storage/iac-backups
mkdir -p /etc/systemd/system/nfs-server.service.d
printf '[Unit]\nRequiresMountsFor=/srv/storage\n' > /etc/systemd/system/nfs-server.service.d/override.conf
systemctl daemon-reload
```

**Validación:** `[2/2] [UU]`, `raid1`, `clean`, `/srv/storage` montado desde `md0`, `iac-backups` con permisos 700, hostname con dominio completo.

**Decisiones:**
- `--assume-clean` evita que la sincronización inicial escriba los 120 GB completos en el VDI. Es válido solo con discos nuevos y vacíos.
- El montaje por `LABEL` y el override de systemd impiden que NFS exporte una carpeta vacía si el RAID no ha montado.

**Pendiente:** snapshot `raid-listo`.

## 10. NAS: NFS y QDevice [MANUAL]

```
cat > /etc/exports <<'EOF'
/srv/storage/proxmox 10.10.15.10(rw,sync,no_subtree_check,no_root_squash) 10.10.15.11(rw,sync,no_subtree_check,no_root_squash)
EOF
exportfs -ra
systemctl enable --now nfs-kernel-server corosync-qnetd
```

**Validación:** el export aparece solo para `10.10.15.10` y `10.10.15.11`, ambos servicios `active`, puertos 2049 y 5403 escuchando.

**Decisión de ADR:** `no_root_squash` permite que root de Proxmox cree discos de VM. Es un riesgo aceptado de laboratorio.

## 11. NAS: red definitiva [MANUAL]

```
cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

auto enp0s3
iface enp0s3 inet static
    address 10.10.15.12/24

auto enp0s8
iface enp0s8 inet manual

auto enp0s8.17
iface enp0s8.17 inet static
    address 10.10.17.12/24
    gateway 10.10.17.1
EOF
echo 'nameserver 1.1.1.1' > /etc/resolv.conf
poweroff
```

En el anfitrión, con la VM apagada:

```
VBoxManage modifyvm ben-coa-nas01 --nic3 none --memory 1536
VBoxManage storageattach ben-coa-nas01 --storagectl SATA --port 3 --device 0 --type dvddrive --medium emptydrive
VBoxManage snapshot ben-coa-nas01 take red-definitiva
VBoxManage startvm ben-coa-nas01
```

**Validación:**
- `10.10.15.12/24` en `enp0s3` y `10.10.17.12/24` en `enp0s8.17`;
- una sola ruta default, por `10.10.17.1`;
- ping a gw01 y a 1.1.1.1 correctos;
- RAID `[2/2] [UU]`;
- SSH desde el anfitrión por `10.10.15.12`.

**Incidente 4: renumeración de discos.** Tras reiniciar, el disco del sistema pasó a `sda` y el RAID a `sdb` y `sdc`. El RAID siguió bien porque mdadm ensambla por UUID y fstab monta por etiqueta.
- **Consecuencia para el script:** identificar discos por `/dev/disk/by-id/`, nunca por letra.

**Incidente 5: `exportfs: orden no encontrada` y `ss` sin procesos.** No era un fallo del servicio: `usuario1` no tiene `/usr/sbin` en el PATH ni permiso para ver procesos. Se repitió como root.

**Pendiente:** confirmar el snapshot `red-definitiva`.

## 12. hq-xal-hv01: creación e instalación [MANUAL]

```
VM=hq-xal-hv01
HV_RAM=4608
D="$HOME/VirtualBox VMs/$VM"
VBoxManage createvm --name $VM --ostype Debian_64 --register
VBoxManage modifyvm $VM --memory $HV_RAM --cpus 4 --graphicscontroller vmsvga --vram 16 --nested-hw-virt on \
  --nic1 hostonly --hostonlyadapter1 vboxnet0 --nictype1 82540EM \
  --nic2 hostonly --hostonlyadapter2 vboxnet1 --nictype2 82540EM --nicpromisc2 allow-all \
  --nic3 nat --nictype3 82540EM
VBoxManage createmedium disk --filename "$D/$VM.vdi" --size 32768 --variant Standard
VBoxManage storagectl $VM --name SATA --add sata --controller IntelAhci
VBoxManage storageattach $VM --storagectl SATA --port 0 --device 0 --type hdd --medium "$D/$VM.vdi"
VBoxManage storageattach $VM --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$HOME/isos/proxmox-ve_9.3-1.iso"
VBoxManage startvm $VM
```

**Datos del instalador de Proxmox:**

| Campo | Valor |
|---|---|
| Disco | el de 32 GB, ext4 |
| Zona | `America/Mexico_City` |
| Contraseña root | `<SECRETO>` |
| Interfaz de gestión | la de MAC `08:00:27:A2:F0:86` (`macaddress1`) |
| FQDN | `hq-xal-hv01.int.litoralcafe.mx` |
| IP / gateway / DNS | `10.10.15.10/24` / `10.10.15.1` / `1.1.1.1` |

**Incidente 6: ping y web fallaban tras crear la VM.** `ping 10.10.15.10` daba `Destination Host Unreachable` y la página 8006 no cargaba.
- **Causa:** la VM seguía en el menú del instalador, donde la IP aún no existe.

**Incidente 7: el ISO quedó insertado tras instalar.** La VM volvió al instalador al reiniciar.
- **Solución:** apagar la VM, expulsar el ISO y arrancar desde el disco:

```
VBoxManage controlvm hq-xal-hv01 poweroff
VBoxManage storageattach hq-xal-hv01 --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive
VBoxManage startvm hq-xal-hv01
```

- **Verificación:** `VBoxManage showvminfo hq-xal-hv01 --machinereadable | grep -E '"SATA-1-0"'` devuelve `emptydrive`.

**Prueba de anidación (el mayor riesgo del proyecto):**

```
hostname -f
grep -c svm /proc/cpuinfo
ls -l /dev/kvm
lsmod | grep kvm
free -m
qm create 9999 --name prueba-kvm --memory 128 --kvm 1
qm start 9999
qm status 9999
qm stop 9999 && qm destroy 9999
```

**Resultado:** `svm` = 4, `/dev/kvm` presente, `kvm_amd` cargado, `qm status` dio `running`. **La virtualización anidada funciona en el AMD del laboratorio.** RAM de hv01: 4411 MB totales, ~1.5 GB usados en reposo y ~2.8 GB disponibles.

**Pendiente:** confirmar con `qm list` que la VM 9999 se borró (*sin salida pegada del `qm destroy`*).

## 13. hv01: red de Proxmox [MANUAL]

Verificación de MAC: `nic0` corresponde a `macaddress1`, la red admin.

```
cp /etc/network/interfaces /etc/network/interfaces.bak
cat > /etc/network/interfaces <<'EOF'
auto lo
iface lo inet loopback

iface nic0 inet manual

auto vmbr0
iface vmbr0 inet static
    address 10.10.15.10/24
    bridge-ports nic0
    bridge-stp off
    bridge-fd 0

iface nic1 inet manual

auto vmbr1
iface vmbr1 inet manual
    bridge-ports nic1
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094

# TEMPORAL, quitar al final de la fase:
auto nic2
iface nic2 inet dhcp

source /etc/network/interfaces.d/*
EOF
ifreload -a
```

**Validación:**
- `vmbr0` con `10.10.15.10/24` y `vmbr1` sin IPv4;
- `nic2` con IP de la NAT (`10.0.4.15`);
- una sola ruta default, por `10.0.4.2` (NAT);
- ping a `10.10.15.12` (NAS) y a 1.1.1.1 correctos;
- `bridge vlan show dev nic1` muestra VLAN 1 `PVID Egress Untagged` y las VLAN 2 en adelante.

**Incidente 8: se cortó el SSH.** `ifreload -a` recrea los puentes y rompe la sesión TCP abierta. Es esperado: se reconectó con `ssh root@10.10.15.10` y la red estaba bien. Se retiró el `gateway` que dejó el instalador en `vmbr0`.

**Pendiente:** snapshot `red-lista` (no se confirmó).

## 14. hv01: hosts, repositorios y paquetes [MANUAL]

```
. /etc/os-release; echo "$VERSION_CODENAME"
ls /etc/apt/sources.list.d/
ls /usr/share/keyrings/proxmox-archive-keyring.gpg
cat /etc/hosts

grep -q ben-coa-nas01 /etc/hosts || cat >> /etc/hosts <<'EOF'
10.10.15.11 hq-xal-hv02.int.litoralcafe.mx hq-xal-hv02
10.10.15.12 ben-coa-nas01.int.litoralcafe.mx ben-coa-nas01
EOF

rm -f /etc/apt/sources.list.d/pve-enterprise.sources /etc/apt/sources.list.d/ceph.sources
cat > /etc/apt/sources.list.d/pve-no-subscription.sources <<'EOF'
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
EOF

apt update
apt install -y corosync-qdevice libguestfs-tools
```

**Validación:** `apt update` sin errores, `corosync-qdevice` 3.0.3 y `libguestfs-tools` 1.54.1 instalados, `hq-xal-hv02` y `ben-coa-nas01` resuelven a `.11` y `.12`. Espacio en `/`: 14 GB totales, 8.3 GB libres. Hay 7 paquetes actualizables y no se tocaron.

## 15. Cierre de sesión

```
VBoxManage controlvm hq-xal-hv01 acpipowerbutton
VBoxManage controlvm ben-coa-nas01 acpipowerbutton
VBoxManage controlvm hq-xal-gw01 acpipowerbutton
sleep 30
VBoxManage list runningvms
VBoxManage snapshot hq-xal-hv01 take repos-paquetes-listos
```

**Para retomar:**

```
VBoxManage startvm hq-xal-gw01 --type headless
VBoxManage startvm ben-coa-nas01 --type headless
VBoxManage startvm hq-xal-hv01 --type headless
lsmod | grep kvm || echo "kvm descargado"
ip -br a | grep vboxnet
```

Orden de arranque: gw01, NAS, hv01. `kvm` debe seguir descargado y `vboxnet0` con `10.10.15.1`.

---

## 16. Prueba de Debian desatendido, VM desechable `prueba-gw` [SCRIPT] (29-nov-2026)

Scripts en `aprovisionamiento/bootstrap/prueba-unattended/`. La contraseña llega por la variable `PRUEBA_GW_PASS` y se pasa por stdin.

```
bash 01-crear.sh              # createvm, 1 CPU, 1024 MB, disco 10 GB, NAT con 127.0.0.1:2299 -> 22
bash 02-desatendido.sh        # VBoxManage unattended install (oculta la contraseña en la salida)
bash 03-arrancar-vigilar.sh   # arranca, corta si la RAM disponible baja de 800 MB, espera SSH
```

**Validación (por SSH y capturas de pantalla):**
- `hostname -f` = `prueba-gw.int.litoralcafe.mx`; `enp0s3` con `10.0.2.15/24`;
- 302 paquetes con `--package-selection-adjustment=minimal`; `ssh` activo;
- `--post-install-command="chroot /target touch /etc/raiz-postinstall-ok"` creó el archivo;
- `sudo` instalado y `usuario1` en el grupo `sudo`;
- unos 30 min desde el arranque hasta SSH; sin diálogos en las capturas con 1024 MB.

**No probado:** cambio de red a trunk (NIC1) + NAT (NIC2).

**Incidente 10: contraseña impresa en claro.** `VBoxManage unattended install` muestra `password` y `user-password` aunque se pasen por stdin.
- **Solución:** se cambió la contraseña desechable y se filtra la salida con `sed`.

**Incidente 11: instalador interactivo con 768 MB.** Se detuvo en "Low memory mode".
- **Solución:** instalar con 1024 MB (reducir después si el equipo lo permite).

**Incidente 12: restos tras borrar la VM.** `unregistervm --delete` dejó los archivos `Unattended-*` (incluye el preseed con el hash de la contraseña).
- **Solución:** borrar esos archivos y la carpeta de la VM a mano.

## 17. Router desatendido, VM de prueba `gw01-test` [SCRIPT] (29-nov-2026)

Script `aprovisionamiento/bootstrap/gw01/gw01.sh`. Trunk en la red interna aislada `raiz-test-trunk`, SSH por NAT en `127.0.0.1:2299`. El gw01 real no se tocó.

```
./gw01.sh crear        # pide la contraseña; post-instalación con llave raiz-iac y sudo sin contraseña
./gw01.sh instalar     # instala con 1024 MB, borra Unattended-*, conecta el trunk y baja a 512 MB
./gw01.sh configurar   # VLANs, reenvío y MASQUERADE; interfaces detectadas por MAC
./gw01.sh validar      # 8 comprobaciones de solo lectura
```

**Validación:**
- instalación sin intervención en unos 17 min (14:55 → 15:12); segundo arranque con SSH en menos de 1 min;
- primera configuración `cambios=5`; segunda `cambios=0` (idempotente);
- `validar`: 8/8 OK (IPs .1/.17/.33/.49, reenvío, MASQUERADE persistida, ping 1.1.1.1);
- tras reiniciar la VM (SSH de vuelta en 37 s): 8/8 OK;
- nombres detectados: trunk `enp0s3`, NAT `enp0s8`; backend `iptables-nft`.

**No probado:** clientes reales detrás del router y el modo `TRUNK=hostonly:<interfaz>` para el gw01 real.

## 18. NAS desatendido, VM de prueba `nas01-test` [SCRIPT] (29-nov-2026)

Script `aprovisionamiento/bootstrap/nas01/nas01.sh`. ADMIN en `raiz-test-admin`, TRUNK en `raiz-test-trunk` (la misma red que `gw01-test`), SSH por NAT en `127.0.0.1:2298`, RAID de 2×2 GB. El NAS real no se tocó.

```
./nas01.sh crear                          # pide la contraseña
RAM_FINAL=1024 ./nas01.sh instalar        # instala; después crea los discos del RAID con serie fija
./nas01.sh configurar                     # sin CONFIRMO_RAID: muestra los discos y para (código 3)
CONFIRMO_RAID=1 ./nas01.sh configurar     # RAID, ext4, NFS, qnetd, red; reinicia y repite
./nas01.sh validar                        # 19 comprobaciones
```

**Validación:**
- instalación sin intervención: SSH a las 15:56 (unos 29 min con las dos VMs de prueba encendidas);
- los discos del RAID se conectan después de instalar: el preseed de VirtualBox particiona `/dev/sda`;
- serie fijada con `setextradata ... ahci/0/Config/PortN/SerialNumber`: Debian ve `ata-VBOX_HARDDISK_RAIZRAID1/2` (funciona en VirtualBox 7.2.22);
- sin `CONFIRMO_RAID=1` no se modificó ningún disco;
- primera pasada `cambios=9`, segunda `cambios=1` (ver incidente 13), tercera `cambios=0`;
- `validar`: 19/19 OK, incluidos RAID `[UU]`, montaje por etiqueta, export solo para `.10` y `.11`, puertos 2049 y 5403, una sola ruta por `10.10.17.1`, ping a `gw01-test` y salida a Internet **a través del router de prueba**.

**Incidente 13: `/etc/resolv.conf` reescrito al reiniciar.** La segunda pasada volvió a escribir `nameserver 1.1.1.1`.
- **Causa probable, no confirmada:** `dhcpcd` restauró el archivo al apagarse, porque la NIC NAT aún usaba DHCP antes del reinicio. Después ya no corre DHCP y la tercera pasada dio `cambios=0`.
- **Comprobación:** tras otro reinicio (SSH en 47 s), `resolv.conf` no cambió (mismo md5), el RAID se ensambló solo `[UU]`, `configurar` dio `cambios=0` y `validar` 19/19. Es coherente con la causa probable, pero no la demuestra.

**Incidente 14: falso negativo de la ruta por defecto en `validar`.** `ip route` termina la línea con un espacio.
- **Solución:** comparar con `grep` y contar las rutas.

**No probado:** discos de 120 GB, red host-only real, retirar la NAT del NAS y unir el QDevice al clúster.

## 19. Configuración de Proxmox como código [SCRIPT, solo comprobado] (29-nov-2026)

Script `aprovisionamiento/bootstrap/pve/pve.sh`. Pasos `nodo`, `cluster`, `qdevice`, `almacenamiento`, `plantilla` y `api`; cada uno acepta `--simular` y, sin él, exige `CONFIRMO=1`. Las NIC se detectan por la MAC que informa VirtualBox.

```
./pve.sh comprobar                    # solo lectura: compara el estado deseado con el real
./pve.sh nodo hq-xal-hv01 --simular   # muestra el diff de interfaces, hosts y repos sin cambiar nada
```

**Validación contra el laboratorio actual (solo lectura):** `comprobar` = 31 OK, `faltan=0`. Los dos nodos sin diferencias en red, `/etc/hosts`, repos y `corosync-qdevice`; clúster con 2 nodos, quórum y QDevice; NFS activo en ambos; snippet idéntico; plantilla 9000 con los 10 valores esperados; token y permiso de la API. Las simulaciones de `cluster`, `qdevice`, `almacenamiento` y `plantilla` informan que todo existe.

**Protecciones probadas:** sin `CONFIRMO=1` no hace nada; `api` se niega a ejecutarse sin terminal (el token no debe pasar por un asistente).

**No probado:** aplicar los pasos sobre un Proxmox recién instalado. Sin evidencia: `pvecm add --use_ssh`, `pvecm qdevice setup` desde el script e `import-from` de la imagen fijada `20261123-2671` (que Debian puede retirar).

**Hallazgo (sección 19):** hv01 y hv02 conservan la NAT temporal `nic2` (`nic3` en VirtualBox). `RETIRAR_NAT=1 ./pve.sh nodo <vm>` la quitaría del archivo de red; falta retirarla también en VirtualBox con la VM apagada.

## 20. Correo y DNS en contenedores sobre `hq-xal-ctl01` [SCRIPT] (29-nov-2026)

Código en `contenedores/correo/` (compose, configuración y zona interna) y `configuracion/correo/correo.sh`. Acceso a ctl01 por `raizadmin@10.10.15.20` saltando por hv01.

```
configuracion/correo/correo.sh comprobar             # solo lectura
CONFIRMO=1 configuracion/correo/correo.sh desplegar  # Docker + contenedores dns y mail
configuracion/correo/correo.sh validar               # 13 comprobaciones
```

| Contenedor | Imagen | Función | Memoria medida |
|---|---|---|---|
| `dns` | `coredns/coredns:1.12.1` | zonas `lab.litoralcafe.mx` (MX, SPF, DKIM `raiz2026`, DMARC) e `int.litoralcafe.mx`; reenvío a 1.1.1.1 | 16 MB |
| `mail` | `docker-mailserver:15` (v15.1.0) | Postfix, Dovecot, OpenDKIM, OpenDMARC; buzones `rsolis` e `imendoza`; sin antivirus ni antispam | 60 MB |

Contraseñas, clave privada DKIM y certificado autofirmado se generan en ctl01 (`/opt/raiz/correo`, permisos 600). No están en Git y no se mostraron.

**Validación:** `validar` 13/13 OK, con envío autenticado `rsolis` → `imendoza` por 587 (STARTTLS), cabecera `DKIM-Signature d=lab.litoralcafe.mx s=raiz2026` y firma verificada con `opendkim-testmsg` contra el DNS del laboratorio. Despliegue repetido: `cambios=0`, sin recrear contenedores. RAM disponible en ctl01 con todo en marcha: unos 550 MB de 967.

**Incidente 15: paquetes recomendados que faltaban.** Con `--no-install-recommends` no se instalaron `docker-cli` (comando `docker`) ni el soporte TLS de `swaks`. Además, `dnsutils` es un nombre de transición en Debian 13 y rompía la idempotencia.
- **Solución:** declarar `docker-cli`, `libnet-ssleay-perl`, `libio-socket-ssl-perl` y `bind9-dnsutils`.

**Incidente 16: falsos negativos en `validar`.** `swaks` no acepta `--tls-verify=0`, y la búsqueda del mensaje encontraba el archivo en `tmp/` antes de que Dovecot lo moviera a `new/`.
- **Solución:** quitar la opción y buscar solo en `new/` y `cur/`.

**Límites (sección 20):** el dominio de laboratorio solo resuelve en el DNS de ctl01, sin delegación pública. Tras `make destroy` + `make up` hay que repetir `desplegar`, y se generan una clave DKIM y unas contraseñas nuevas. No hay alertas del monitoreo por este correo (U1).

## 21. Monitoreo ligero con Gatus sobre `hq-xal-ctl01` [SCRIPT] (29-nov-2026)

**Decisión:** Gatus `v5.38.0` en lugar de Zabbix. Motivo: ctl01 tiene 1 GB y ya aloja correo y DNS, y Zabbix necesita servidor, web y base de datos. El profesor acepta herramientas alternativas justificadas; esto debe quedar en el ADR de monitoreo.

Código: `contenedores/monitoreo/compose.yaml`, `configuracion/monitoreo/inventario.tsv` y `configuracion/monitoreo/monitoreo.sh`. La configuración se genera desde el inventario más las VMs con `enabled = true` en `variables.tf` (registro automático). La cuenta `monitoreo@lab.litoralcafe.mx` la crea `correo.sh desplegar`; su contraseña solo existe en ctl01.

```
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh desplegar
configuracion/monitoreo/monitoreo.sh validar
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh probar-alerta
configuracion/monitoreo/monitoreo.sh tablero         # túnel SSH a http://127.0.0.1:8080
```

**Validación:**
- `validar`: 15/15 en verde (3 VMs desde `variables.tf`, gw01, hv01/hv02 con API, NAS con NFS y qnetd, correo 25/587/143, DNS);
- `probar-alerta`: se detuvo `raiz-correo-dns-1` a las 17:25:13; correo "servicios/dns-lab: Alert triggered" en `rsolis` a los **43 s**. DNS arrancado de nuevo a las 17:26:23; "Alert resolved" a las 17:27:29 (**66 s** después de volver);
- al terminar, 15/15 en verde; despliegues repetidos de correo y monitoreo con `cambios=0`; correo 13/13;
- memoria: Gatus 7–11 MB. ctl01 disponible: unos 516 MB de 967.

**Límites (sección 21):** el monitoreo está en el mismo ctl01 que el correo, así que si ctl01 cae nadie avisa. Las comprobaciones son de disponibilidad (ping o puerto), sin métricas de CPU ni RAM. Windows y nube están pendientes: se añaden solos al habilitar la VM en `variables.tf` o al definir `NUBE_URL`.

## 22. Recurso compartido SMB por sede y respaldo automático [SCRIPT, NAS real] (29-nov-2026)

**Acceso previo (lo hizo el responsable):** `ssh-copy-id usuario1@10.10.15.12` y `/etc/sudoers.d/90-raiz` con `NOPASSWD`, igual que deja `nas01.sh` en un NAS reconstruido.

Código: `aprovisionamiento/bootstrap/nas01/configurar-samba.sh` (en el NAS) y `configuracion/almacenamiento/{compartido.sh,raiz-respaldo.sh}`.

```
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # Samba en el NAS; smbclient y temporizador en ctl01
configuracion/almacenamiento/compartido.sh validar                # 11 pruebas de permisos desde ctl01
configuracion/almacenamiento/compartido.sh respaldo               # respalda y restaura en carpeta temporal
```

- **Recurso `sedes`** (SMB2/3, sin anónimo, solo en `10.10.15.12` y `10.10.17.12`): `xalapa/` solo para `ti`; `coatepec/`, `huatusco/` y `cordoba/` para su `planta-<sede>` y `ti`. `calidad-exportacion` solo atraviesa hasta `evidencias/`, donde tiene solo lectura (ACL POSIX con herencia).
- **Usuarios locales** hasta que exista el LDAP: `rsolis`, `imendoza`, `preyes`, `turibe` y las cuentas técnicas `calidad` y `respaldo`. Contraseñas generadas en el NAS (`/root/raiz-samba.env`, 600) y copiadas a ctl01 (`/root/raiz-smb/*.cred`, 600) sin mostrarse.
- **Recurso `respaldos`:** solo la cuenta `respaldo`. `raiz-respaldo` en ctl01 empaqueta `/opt/raiz` con su SHA256 y conserva 7; se ejecuta con un temporizador diario a las 02:30 (`Persistent=true`).

**Validación:**
- `validar` 11/11: escrituras permitidas y denegadas por sede, calidad lee pero no escribe en evidencias ni lista otras carpetas, TI escribe en todas, `respaldos` cerrado a otros usuarios, anónimo rechazado. El cliente Linux (ctl01, VLAN 1) llega al NAS por `10.10.17.12` **a través de gw01** (enrutamiento entre VLAN 1 y 17).
- `respaldo`: archivo de 16 KB en el NAS (`respaldo:respaldo 600`), SHA256 correcta, 51 archivos restaurados y 0 diferencias de configuración. 14,7 s en total.
- Despliegue repetido: NAS `cambios=0`; ctl01 sin cambios en la segunda repetición.

**Incidente 17: la comparación de ACL abortaba el script.** `grep` devuelve 1 si una carpeta nueva no tiene ACL de grupo, y `set -e` lo trataba como error.
- **Solución:** `|| true` en esa comparación; se repitió el despliegue y retomó donde quedó.

**Incidente 18: E/S muy lenta en las VMs con disco en NFS.** `dpkg` en ctl01 estuvo más de 10 min en estado `D` y el NAS mostró 83 % de espera de E/S, sin errores. NFS, RAID `[UU]` y VMs seguían bien.
- **Causa probable:** la cadena NFS `sync` → ext4 → RAID1 → VDI en `/home`, que está en un **HDD de portátil** (`sdb`, Toshiba MQ04, rotacional). Las operaciones con muchos `fsync` se vuelven muy lentas.
- **Impacto:** despliegues lentos y un RTO del simulacro más alto.
- **Opciones, pendientes de decisión:** caché de E/S del anfitrión en el controlador del NAS (exige apagarlo) o mover los VDI a SSD (exige reparticionar una NTFS).

**Límites:** no hay cliente Windows (A2) mientras no exista la VM Windows. El respaldo incluye secretos de ctl01 (necesarios para restaurar), protegidos por la cuenta `respaldo`. No se respalda todavía la base de datos de trazabilidad (está en la nube).

## 23. Runbook y RTO del contenedor de correo [MEDIDO] (29-nov-2026)

`docs/runbook.md`: detección, reconstrucción y RTO por componente (medido, estimado o sin medir) y deudas que hay que declarar en el simulacro.

**Simulacro del contenedor de correo:**

| Hora | Evento |
|---|---|
| 18:51:17 | `docker rm -f raiz-correo-mail-1` |
| 18:51:27 | Gatus marca `correo-imap`, `correo-smtp` y `correo-submission` en FALLA (**10 s**) |
| 18:51:27 | `CONFIRMO=1 make servicios` |
| 18:52:02 | contenedor recreado; correo y monitoreo `cambios=0` (**35 s**) |
| 18:53:04 | `make validar`: `fallos=0` en correo (13) y monitoreo (15) (**62 s**) |

**RTO medido: 107 s**, sin intervención manual. Datos, claves y contraseñas se conservaron (están fuera del contenedor).

**Hallazgo:** Gatus intentó enviar las alertas a las 00:52:21 UTC y falló con `dial tcp 10.10.1.20:587: connect: connection refused`, porque el canal de alerta es el servicio caído. Para el contenedor de correo la detección es el tablero o la API. Posible mejora: una segunda vía de alerta fuera de ctl01.

**Ruido:** docker-mailserver envió "Mailserver update available! [15.1.0 → 17.0.0]" a `postmaster` (redirigido a rsolis). Se puede desactivar con `ENABLE_UPDATE_CHECK=0`.

## 24. Directorio OpenLDAP en `hq-xal-ldap01` [SCRIPT] (29-nov-2026)

**Decisión:** `slapd` instalado directamente en la VM (la ficha permite contenedor o VM, F p.9). Ya hay tres servicios en contenedores y así se ahorra la RAM de Docker en ldap01. Acceso: `ssh -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10`.

```
CONFIRMO=1 configuracion/directorio/ldap.sh desplegar   # también dentro de make servicios
configuracion/directorio/ldap.sh validar                # 11 pruebas desde ctl01 por red
```

- **Árbol (F p.7):** `ou=personas` con `xalapa` (rsolis), `coatepec` (imendoza), `huatusco` (preyes), `cordoba` (turibe), `itinerantes` (calidad) y `temporales` (`tmp-cosecha01`, `shadowExpire` = 28-02-2027); `ou=grupos` con `ti`, `calidad-exportacion` y `planta-*`; `ou=servicios` con `keycloak` y `nas` de solo lectura. 23 entradas.
- **Seguridad:** sin `olcRootPW` (administración solo como root por `ldapi:///`); sin lectura anónima; las cuentas de servicio y los usuarios autenticados leen; `userPassword` solo sirve para autenticar. Contraseñas generadas en ldap01 (`/root/raiz-ldap.env`, 600); a ctl01 solo se copian `svc-keycloak` e `imendoza` para las pruebas.

**Validación:** 11/11. Anónimo sin acceso, servicio lee 6 personas y 6 OU pero no contraseñas, `imendoza` se autentica, contraseña incorrecta rechazada, un usuario no modifica a otro (`ldapmodify` código 50), grupos correctos, temporal con expiración. Despliegue repetido: `entradas=23 cambios=0`. Gatus 16/16 con `tcp://10.10.1.10:389`. `slapd` usa unos 25 MB; ldap01 con 730 MB disponibles.

**Incidente 19: falso negativo en `validar`.** La prueba "no modifica a otro usuario" usaba `a | ! b`, que es un error de sintaxis en bash. La modificación real sí estaba denegada (código 50, `sn` intacto).
- **Solución:** `! (a | b)`.

**Límites (sección 24):** LDAP sin TLS dentro de la VLAN 1 (resuelto en §27). Samba del NAS aún usa cuentas locales, no el LDAP. La contraseña de `keycloak` debe pasarse al responsable de Keycloak por un canal privado, nunca por Git ni por chat.

## 25. Caché de E/S del anfitrión en el NAS [MEDIDO] (29-nov-2026)

**Motivo:** incidente 18. Antes del cambio, una prueba de 300 escrituras de 4 KB con `oflag=dsync` daba **38,5 kB/s en el NAS** (~9 escrituras/s) y **17,1 kB/s en ctl01**, cuyo disco va por NFS.

**Procedimiento (ventana de 20:34 a 20:38):**
```
ha-manager set vm:101 --state stopped; ha-manager set vm:102 --state stopped; qm shutdown 100   # 57 s
ssh usuario1@10.10.15.12 'sudo systemctl poweroff'                                              # quórum siguió: 2 de 3 votos
VBoxManage storagectl ben-coa-nas01 --name SATA --hostiocache on
VBoxManage startvm ben-coa-nas01 --type headless                                                # SSH en 48 s; RAID [UU]; NFS activo en ambos nodos
ha-manager set vm:101 --state started; ha-manager set vm:102 --state started; qm start 100       # ctl01 por SSH en 51 s
```

| Prueba (`dd bs=4k count=300 oflag=dsync`) | Antes | Después |
|---|---|---|
| NAS, en `/srv/storage` (RAID1) | 38,5 kB/s | **8,3 MB/s** (~215×) |
| ctl01 (qcow2 sobre NFS `sync`) | 17,1 kB/s | **128 kB/s** (~7,5×) |

**Validación después:** `make validar` (correo, LDAP y monitoreo) y `compartido.sh validar`, todos `fallos=0`. El quórum volvió a 3 votos.

**Riesgo aceptado:** con la caché del anfitrión, un corte de luz o un cuelgue del anfitrión puede perder escrituras recientes del NAS, aunque el NAS haya confirmado el `fsync`. Es aceptable en un laboratorio; los respaldos siguen dentro del mismo NAS (deuda).

**Pendiente:** ctl01 sigue lento (128 kB/s) por la cadena qcow2 → NFS `sync`. Las opciones (export `async` o caché `writeback` en los discos de Proxmox) cambian la durabilidad y no se aplicaron. El NAS conserva una cadena de 5 instantáneas (discos diferenciales); no se tocó.

**Además:** el despliegue de Keycloak (§26, pendiente) se detuvo porque la conexión a Internet del anfitrión bajó a 7-14 kB/s. El `apt-get` quedó huérfano en idp01 y se terminó a mano; `dpkg --audit` sin problemas.

## 26. Restauración automática y RTO de DNS y Gatus [MEDIDO] (29-nov-2026)

**Cambios en el código:**
- `raiz-respaldo restaurar [nombre]` y `compartido.sh restaurar` (`CONFIRMO=1`): verifica el SHA256, detiene las pilas, guarda la versión actual en `/opt/raiz.antes-<fecha>`, extrae y arranca. Elimina el único paso manual del runbook (§3.6).
- Los despliegues ya no ejecutan `docker compose pull`: `up -d` descarga solo lo que falta. Con la red lenta del día (7-14 kB/s en el anfitrión), consultar el registro inflaba la recuperación.

| Prueba | Falla simulada | Recuperación | RTO hasta `make validar` = 0 |
|---|---|---|---|
| A | restaurar `/opt/raiz` desde `ctl01-raiz-20261130-025043.tar.gz` | `compartido.sh restaurar` (26 s) | **88 s** |
| B | `docker rm -f raiz-correo-dns-1` | `make servicios` (15 s) | **23 s** |
| C | `docker rm -f raiz-monitoreo-gatus-1` | `make servicios` (12 s) | **20 s** |

Las tres sin intervención manual. Al terminar: correo 13/13, LDAP 11/11 y monitoreo 16/16. ctl01 con ~555 MB disponibles. La copia `/opt/raiz.antes-20261130-025108` queda en ctl01 (contiene secretos, solo root).

## 27. LDAP con TLS obligatorio [SCRIPT] (29-nov-2026)

`configuracion/directorio/remoto.sh` (sección 2b) crea una **CA del laboratorio** en ldap01 (`/etc/ldap/tls`, clave 600) y un certificado para `hq-xal-ldap01` con SAN `IP:10.10.1.10`. Activa `ldaps:///` (636) y StartTLS con TLS ≥ 1.2, y pone **`olcSecurity: ssf=56`** en la base: rechaza binds y búsquedas en claro, pero sigue admitiendo la administración local por `ldapi` (ssf 71). `ldap.sh desplegar` instala el certificado público de la CA en ctl01 (`update-ca-certificates`).

**Validación:** `ldap.sh validar` 13/13, ahora con `-ZZ` (StartTLS obligatorio) y dos pruebas nuevas:
- bind en claro rechazado: `ldap_bind: Confidentiality required (13)`;
- LDAPS 636: `Protocol: TLSv1.3`, `Verify return code: 0 (ok)`.

Despliegue repetido `cambios=0`. Gatus 17/17 (comprobación nueva `hq-xal-ldap01-ldaps`). `make validar` sin fallos.

**RTO del servicio LDAP:** `systemctl stop slapd` a las 20:57:12; Gatus lo marcó en FALLA a los 31 s; `ldap.sh desplegar` lo levantó (`cambios=0`) y `ldap.sh validar` dio 13/13 a los **37 s** del corte (recuperación de 6 s).

**Keycloak (sin desplegar):** su código pasa a `ldaps://10.10.1.10:636`, con la CA montada en `conf/truststores` y `useTruststoreSpi=always`.

**Incidente 20: un heredoc anidado.** Al editar con Python, el heredoc `EOF` se cerró en un `EOF` del texto insertado, y bash intentó ejecutar dos líneas sueltas (`cambio`, `fi`), que fallaron sin efecto. `git status` confirmó que no hubo cambios.
- **Solución:** delimitador distinto (`PYEOF`).

## 28. Idempotencia de la cadena, *as-built*, estado y declaración de IA (29-nov-2026)

**Idempotencia de la cadena completa (G2):** `make check` dio `No changes` (código 0, 6 s); `make servicios` dos veces seguidas dio `cambios=0` en correo, LDAP y monitoreo (13 s y 12 s); `compartido.sh desplegar` `cambios=0`; `pve.sh comprobar` `faltan=0`; `make validar` sin fallos.

**Nuevos objetivos de solo lectura:**
- `make as-built` (`pruebas/as-built.sh`) genera `docs/as-built.md` desde `variables.tf`, los compose y el estado real (VirtualBox, Proxmox, servicios), sin `cipassword` ni llaves. Corregido un fallo: `ssh` dentro de `while read` consumía la entrada del bucle y solo salía la primera VM (`ssh -n`).
- `make estado` (`pruebas/estado.sh`) resume el laboratorio en una pantalla en ~6 s: RAM, VMs, quórum, NFS, HA, RAID y las comprobaciones de Gatus.

**Declaración de IA (E9):** borrador en `docs/declaracion-ia.md`, con lo generado, cómo se verificó, errores de la IA y fuentes. Pendiente de revisión y firma.

## 29. CI, guía de defensa, VLAN de usuarios con DHCP y VPN (código, sin desplegar) (29-nov-2026)

- **Integración continua (reto avanzado, P p.9):** `.github/workflows/validar.yml` ejecuta Gitleaks en todo el historial, `shellcheck -x` en todos los scripts y `tofu fmt -check` + `tofu validate` sin backend, en cada push a `main` y en cada PR. En local, el repositorio ya pasa las tres comprobaciones. Además: plantilla de PR y `CODEOWNERS` para la revisión entre integrantes (G4).
- **Guía de defensa:** `docs/defensa.md` (guion de 5 + 5 + 15 + 10 min, tabla del simulacro con RTO y preguntas probables con respuesta). Las de la nube quedan para el compañero.
- **VLAN de usuarios (R3) y DHCP (R5):** `configurar-router.sh` añade las VLAN 2, 18, 34 y 50 (`10.10.<v>.1/24`) y `dnsmasq` solo en ellas, con rango `.100-.250`, puerta `.1`, DNS `10.10.1.20` y dominio `int.litoralcafe.mx`. Ya no baja interfaces: solo levanta las nuevas (sin cortes). `validar-router.sh` comprueba las IPs y el DHCP.
- **VPN sitio-a-nube (S11), lado del laboratorio:** `gw01.sh vpn` + `configurar-vpn.sh`. WireGuard iniciado desde gw01, llave privada solo en `/etc/wireguard` (600) y cadena `RAIZ-NUBE` con reglas mínimas. Probado en un *namespace* de red aislado del anfitrión: primera pasada con cambios, segunda `cambios=0`. Guía del otro extremo: `docs/vpn-nube.md`.

**Acceso a gw01 (lo hizo el responsable):** `ssh-copy-id -p 2201` e instalación de `sudo` con `/etc/sudoers.d/90-raiz` (`NOPASSWD`, 440). La comprobación con `visudo` falló dentro de `su -c` porque su PATH no incluye `/usr/sbin`; se repitió como `sudo /usr/sbin/visudo -cf`: `parsed OK`.

**Despliegue en el gw01 real (R3 confirmado por el responsable):** `VM=hq-xal-gw01 SSH_PORT=2201 gw01.sh configurar` → `cambios=3` (dnsmasq, `/etc/network/interfaces` con copia en `.orig`, `/etc/dnsmasq.d/raiz.conf`), sin bajar interfaces. `gw01.sh validar` **14/14**: VLAN 1/17/33/49 y de usuarios 2/18/34/50, dnsmasq activo en UDP 67, reenvío, MASQUERADE persistida y salida a Internet. Segunda pasada `cambios=0`. `make validar` y Gatus 17/17 sin cambios en el resto del laboratorio.

**VPN en el gw01 real:** `gw01.sh vpn` instaló `wireguard-tools`, generó la llave (pública `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=`) y cargó la cadena `RAIZ-NUBE`; segunda pasada `cambios=0`. El túnel no se levanta hasta tener el extremo de Azure.

**Sin probar:** que un cliente real obtenga IP por DHCP en una VLAN de usuarios (no hay VM cliente por RAM).

---

## 30. Keycloak + Grafana desplegados en idp01 (29-nov-2026)

- **CPU de idp01:** Keycloak 26.8 (UBI 9) exige x86-64-v2; con `kvm64` no arranca. Excepción aprobada: solo idp01 usa `cpu_type = "x86-64-v2-AES"` (`variables.tf`, `main.tf`, regla 4 de las reglas del repositorio, ADR-01). `tofu plan` completo: `No changes`. Sin *Guru Meditation* en hv02 hasta ahora.
- **Despliegue:** `CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar`. Keycloak listo en ~2 min; realm `litoralcafe`, federación LDAP (6 usuarios sincronizados), 5 clientes OIDC con claim `groups`, MFA obligatorio para TI y Grafana con OAuth contra Keycloak.
- **Idempotencia:** segunda pasada `cambios=0` (solo reescribe la credencial de prueba de rsolis en ctl01).
- **Validación:** `keycloak.sh validar` → **8/8** (token de imendoza, grupo `planta-coatepec`, contraseña errónea rechazada, rsolis bloqueado hasta MFA, Grafana redirige a Keycloak).
- **Memoria medida en idp01:** Keycloak 650/768 MiB, Grafana 273/320 MiB, PostgreSQL 78/192 MiB; `available` 706 MB.

**Sin probar:** inicio de sesión interactivo en Grafana con navegador ni el alta de TOTP de rsolis (probados en §32).

---

## 31. Identidad dentro de la cadena, monitoreo y RTO [MEDIDO] (29-nov-2026)

- **Un solo punto de entrada (C1):** `make servicios` ahora despliega también Keycloak + Grafana (`keycloak.sh desplegar`) y
  `make validar` corre sus 8 pruebas. Pasada completa sobre lo ya desplegado: **85 s**, código 0, solo cambió la
  configuración de Gatus. `make validar`: **54 OK** (correo 13 + LDAP 13 + identidad 8 + monitoreo 20) en 13 s.
- **Monitoreo (S12):** Gatus acepta destinos `http://` (condición HTTP 200) y vigila `idp01-keycloak` (`:9000/health/ready`),
  `idp01-keycloak-oidc` (descubrimiento OIDC del realm) e `idp01-grafana` (`:3000/api/health`). 20/20 en verde.
- **Reintentos (incidente 26):** las lecturas de `kcadm` en `remoto.sh` pasan por `kget` (6 intentos con espera creciente).
- **RTO medido** con `pruebas/rto-identidad.sh` (`docker rm -f` de Keycloak y Grafana; PostgreSQL intacto):
  detección en Gatus **22 s**, `keycloak.sh desplegar` **139 s**, hasta `validar` 8/8 **38 s**: **RTO 199 s**.
  Gatus envió 6 correos (alerta y recuperación de las 3 comprobaciones). Evidencia: `docs/evidencias/rto-identidad-1.log`.
- **Después:** `make validar` = 0, `make check` = 0; `make as-built` ya lista las imágenes de idp01.
- Memoria antes de empezar: ctl01 568 MB, idp01 666 MB, hv02 631 MB disponibles.

## 32. SSO y MFA probados con navegador; congelamiento del anfitrión (30-nov-2026)

- **Acceso:** proxy SOCKS por ctl01 (`ssh -N -D 1080 -J root@10.10.15.10 raizadmin@10.10.15.20`) y Firefox con SOCKS v5.
- **S7 [VALIDADO]:** imendoza (LDAP) entró a Grafana con «Sign in with Keycloak»; Keycloak registró 3 sesiones.
- **X3 [VALIDADO]:** rsolis (grupo `ti`) escaneó el QR y Keycloak guardó la credencial `otp` sin acciones pendientes.
  En un login nuevo, Keycloak pidió el código de 6 dígitos y dejó entrar a Grafana (`uname=rsolis` en el registro).
  Solo con contraseña, la API devuelve `invalid_grant` sin token.
- **Prueba ajustada:** `validar` esperaba `not fully set up`, que deja de salir en cuanto rsolis registra TOTP.
  Ahora comprueba que la contraseña sola no da token, así que pasa antes y después del alta. Resultado: 8/8.
- **Eventos del realm:** `remoto.sh` activa `eventsEnabled` con caducidad de 7 días. El primer despliegue hizo 1 cambio
  y el segundo 0 (idempotente).
- **Grafana:** `mem_limit` 448m y `GOMEMLIMIT=300MiB`, porque con 320m sufrió OOM en el primer login OAuth (incidente 27).
- **Congelamiento (incidente 28):** a las 06:46, con el TOTP ya registrado, el anfitrión dejó de responder. Ya había
  1,26 GB en swap, y Firefox y Brave estaban abiertos junto con las 4 VMs; GNOME Shell llegó a 3,7 GB. El cierre de
  sesión tardó unos 4 min y las VMs se cortaron de golpe. Al encender: RAID `[UU]` con resincronización, fsck del
  journal de `RAID_RAIZ`, NFS de Proxmox inactivo durante unos segundos y quórum con QDevice. HA arrancó 101 y 102;
  ctl01 se arrancó con `qm start 100`. `make validar` = 0 cuando el correo terminó de arrancar.
  El diario del sistema (OOM o tareas colgadas) no se revisó porque hace falta sudo en el anfitrión.
- **Lección:** con el laboratorio encendido, usar un solo navegador y cerrarlo al terminar.
  El SOCKS se cae al reiniciar y Firefox responde «proxy rechazando conexiones»: hay que abrirlo de nuevo.

---

## 33. Portal de trazabilidad, nube en código, respaldo del portal y prueba de carga (07-dic-2026, noche)

Trabajo autónomo nocturno (con asistencia de IA, autorizado por el responsable).
- **Portal [VALIDADO en el laboratorio]:** `contenedores/portal` (Flask + gunicorn, PostgreSQL 17 `nube-db01`, Caddy con HTTPS).
  La consulta pública por lote no pide sesión; el alta de lotes y eventos exige SSO (cliente `portal-trazabilidad`) y un grupo
  `ti`, `calidad-exportacion` o `planta-*`. Usa código + PKCE + nonce, valida el `id_token` con JWKS y tiene CSRF.
  `make portal` lo despliega en ctl01 (`https://10.10.1.20:8443`, CA interna) como **copia de contingencia**.
  `portal.sh validar lab` = **10/10**: imendoza entra por Keycloak y registra un evento; CSRF falso → 400; tras salir → 401.
  Idempotente (segundo despliegue: `cambios=0`). En ctl01 usa 1 proceso de gunicorn y deja ~420 MB disponibles.
- **Secreto OIDC:** `keycloak-cliente.sh` registra la URL del portal y escribe solo el secreto en stdout. Viaja por tubería
  de idp01 al servidor, sin mostrarse (mismo patrón que Grafana).
- **Nube [EN CÓDIGO, sin desplegar]:** `aprovisionamiento/nube` (azurerm 4.x): VM B1s Debian 13, NSG con 80/443,
  UDP 51820 y SSH solo desde `admin_cidr`, IP con DNS `raiz-e01-trazabilidad.<región>.cloudapp.azure.com`, Blob
  `respaldos` con identidad administrada (sin llaves) y retención de 30 días, y etiquetas de la ficha. `tofu validate` OK.
  `nube.sh crear` encadena OpenTofu, cloud-init, VPN (`gw01.sh vpn`), portal y monitoreo; `nube.sh destruir` guarda la
  evidencia de C3. **Bloqueado:** no hay CLI de Azure ni sesión iniciada en el anfitrión.
- **Respaldo del portal [VALIDADO]:** `raiz-respaldo portal` hace `pg_dump` del portal local y, por la VPN, del de la nube
  (usuario `respaldo` con la llave de root de ctl01 limitada a `command="portal-volcado"`). Lo sube a
  `//10.10.17.12/respaldos/portal`. `portal-prueba` lo restauró en una base temporal: 3 lotes y 8 eventos.
  **Corrección:** el tar de `/opt/raiz` ya no incluye el directorio vivo de PostgreSQL (copia inconsistente);
  `restaurar-prueba` sigue en 0 diferencias.
- **Monitoreo:** `portal-lab` (nuevo tipo `https-interna://`: Caddy emite certificados internos de 12 h y la regla
  `> 48h` fallaría) → 21/21. El portal de la nube se añade solo desde `tofu output url_portal`.
- **Prueba de carga [MEDIDO, laboratorio]:** `make carga` (1 → 32 usuarios, 20 s por escalón). Línea base: 92 pet/s y
  p95 17 ms. Techo de ~117 pet/s desde 4 usuarios; con 32, p95 331 ms (SLO 500 ms) y 0 errores. CPU de la app 87 %
  (1 proceso, límite de un núcleo) y PostgreSQL 23 %. Gatus midió 3 → 254 ms durante el escalón de 32.
  Límite declarado: el generador y el portal comparten ctl01. Informe: `docs/evidencias/carga-lab-20261207-0125/`.
- **Proxmox desatendido [PROPUESTO, sin probar]:** `hv.sh iso <vm>` genera el `answer.toml` (NIC por MAC, solo el hash
  SHA-512 de la contraseña, llave SSH) y prepara la ISO. Falta `proxmox-auto-install-assistant`: el asistente pidió
  instalarlo en el anfitrión o en hv01 y la política de permisos lo bloqueó; queda para el responsable.

## 34. Ensayo de reconstrucción 2 con servicios e incidente 29 (07-dic-2026, 01:33-02:15)

Detalle en `docs/evidencias/reconstruccion-2.md`. `make destroy` 36 s, `make up` 4 min 55 s, `make servicios` 19 min 54 s
(tercer intento), `make validar` **65/65** y `make check` 0.
- **Incidente 29 [OBSERVADO, causa probable]:** durante el primer `make servicios` (descarga de imágenes en ctl01), hv02
  se reinició a las 01:42:18 y hv01 a las 01:43:25 (`VBox.log`: RESET iniciado por el invitado). En hv02 hay 38 s de
  retraso del reloj virtual al reiniciarse, `lvs`/`vgs` agotan el tiempo (22 s) y el enlace de corosync con hv01 cae
  desde las 01:40:19. El diario de hv01 se corta a las 01:40:48 con `firewall update time (27.925 seconds)`.
  Ambos nodos tenían recursos HA (`pve-ha-lrm: watchdog active`). Si pierden el quórum, el watchdog los reinicia.
  El anfitrión guarda todos los VDI en `/home` (`sda8`, **HDD TOSHIBA MQ04 rotacional**). El NVMe y el SSD
  del equipo no están montados. Explica también, con probabilidad, el reinicio simultáneo anterior sin causa.
  **No confirmado:** el mensaje del watchdog no llega al diario (el reinicio es abrupto).
  Mitigaciones propuestas, sin aplicar: VDI en disco sólido; `token` de corosync de 10 s; quitar HA durante despliegues pesados.
- **Archivos de 0 bytes tras el corte:** clave DKIM, certificado y zonas en ctl01. `correo/remoto.sh` ya regenera
  claves vacías o inválidas (`openssl pkey/rsa -check`), y `cuentas.env` se sanea de bytes NUL.
- **Falso OK en `correo.sh validar`:** `swaks` leía el resto del script (llega por stdin a `bash -s`) y el validador
  terminaba con 0 tras la primera FALLA. Corregido con `</dev/null` en `probar`.
- `make servicios` ahora incluye `compartido.sh desplegar` (respaldo diario de ctl01) y el portal.

## Resumen de incidentes (para la defensa)

| # | Incidente | Causa | Solución |
|---|---|---|---|
| 1 | `vboxdrv` no cargaba | Módulos sin compilar para el kernel | Cabeceras exactas y `vboxconfig` |
| 2 | `VERR_SVM_IN_USE` | `kvm_amd` ocupaba AMD-V | Descargar KVM y bloquearlo en `modprobe.d` |
| 3 | Disco del sistema no era `sda` | El kernel enumera los discos distinto | Identificar por tamaño y número de serie |
| 4 | Discos renumerados tras reiniciar | Letras `sdX` inestables | Montaje por `LABEL`, RAID por UUID |
| 5 | `exportfs` no encontrado | Usuario sin `/usr/sbin` en el PATH | Repetir como root |
| 6 | Ping y web fallaban | VM aún en el menú del instalador | Instalar primero |
| 7 | Volvió al instalador | ISO sin expulsar | Apagar, expulsar y arrancar |
| 8 | SSH cortado | `ifreload` recrea los puentes | Reconectar |
| 9 | RAM insuficiente | 15 GB frente a ~30.5 GB | Diseño reducido (ADR) |
| 10 | Contraseña impresa en claro | `unattended install` la muestra | Cambiarla y filtrar la salida |
| 11 | Instalador pedía interacción | 768 MB activa "Low memory mode" | Instalar con 1024 MB |
| 12 | Restos tras borrar la VM | `--delete` no quita `Unattended-*` | Borrarlos a mano |
| 13 | `resolv.conf` reescrito al reiniciar | `dhcpcd` al apagar (probable) | Repetir configuración; estable tras otro reinicio |
| 14 | Falso negativo de la ruta por defecto | espacio final en `ip route` | Comparar con `grep` |
| 15 | Faltaban `docker`, TLS de `swaks` | `--no-install-recommends` | Declarar los paquetes |
| 16 | Falsos negativos al validar el correo | opción inválida; archivo en `tmp/` | Corregir la validación |
| 17 | Script de Samba abortaba | `grep` sin coincidencias con `set -e` | `\|\| true` |
| 18 | E/S muy lenta en las VMs | NFS `sync` sobre VDI en HDD | Caché de E/S en el NAS: 215× en el NAS, 7,5× en ctl01 (§25) |
| 19 | Falso negativo al validar LDAP | `a \| ! b` no es válido en bash | `! (a \| b)` |
| 20 | Heredoc cerrado antes de tiempo | `EOF` dentro del texto | Delimitador único |
| 21 | Keycloak no arrancaba | `kvm64` no ofrece x86-64-v2 (UBI 9) | `x86-64-v2-AES` solo en idp01 (excepción a la regla 4) |
| 22 | `kcadm` con `unknown_error` (NPE) | Política OTP pasada a medias en 26.8 | Dejar la política TOTP por defecto |
| 23 | `invalid_grant` para rsolis | Salto de línea final en su credencial | `tr -d "\n"` al escribirla |
| 24 | Grafana reiniciándose | OOM del cgroup con `mem_limit: 192m` | 320m (usa ~273 MiB) |
| 25 | Redespliegue fallaba con "mapper exists" | `kcadm \| grep -q` + `pipefail` → SIGPIPE | Guardar la salida en variable y luego `grep` |
| 26 | `JSONDecodeError` en un redespliegue (1 vez) | Probable respuesta vacía de `kcadm` al reiniciar Keycloak | `kget`: lectura con 6 reintentos (§31) |
| 27 | Grafana caía en el primer login OAuth | OOM del cgroup con `mem_limit: 320m` | 448m + `GOMEMLIMIT=300MiB` |
| 28 | Anfitrión congelado; VMs cortadas | Falta de memoria: 4 VMs + 2 navegadores, swap 1,26 GB | Un solo navegador; arranque ordenado (§32) |
| 29 | hv01 y hv02 se reinician casi a la vez (01:42 y 01:43) durante `make servicios` | **Probable:** E/S saturada en el HDD rotacional del anfitrión, que congela los nodos; corosync pierde el enlace y el watchdog de HA reinicia los nodos con recursos HA (§34) | HA recuperó 101/102 solo; ctl01 con `qm start 100`; reintento. Propuesto: VDI a disco sólido y `token` de corosync más largo |
| 30 | `correo.sh desplegar` abortaba tras el corte | Clave DKIM, certificado y zonas de 0 bytes (asignación diferida de ext4) y `cuentas.env` con NUL | Regenerar si la clave no es válida; sanear `cuentas.env` (§34) |
| 31 | `make validar` daba 0 con el envío de correo roto | `swaks` leía el script que llega por stdin a `bash -s` | `</dev/null` en `probar` (§34) |
| 32 | `kcadm` no hacía nada en `keycloak-cliente.sh` | `docker exec -i` se comía el script por stdin | `-i` solo en `update -f -` (§33) |

## Pendientes a confirmar antes de entregar

1. Snapshots: `gw01-listo`, `raid-listo`, `red-definitiva`, `red-lista` (solo `repos-paquetes-listos` quedó indicado en el cierre).
2. `qm list` vacío (VM 9999 eliminada).
3. Persistencia de `vboxnet0`/`vboxnet1` tras reiniciar el anfitrión.
4. ADR-01 con el diseño reducido y aviso al profesor.
5. Registrar el código de función `gw` en la Ficha 6.2.
6. Medir la RAM real con `free -m` al encender los tres nodos.
7. Decidir si hv02 se clona o se reinstala (PVE 9 fija los nombres de NIC por MAC; un clon con MACs nuevas puede romper la red).


---

# ANEXO: `.env.example`

# Copia a ~/.raiz_secrets.env (FUERA del repo) y rellena. Nunca commitees valores reales.
export PROXMOX_VE_ENDPOINT="https://10.10.15.10:8006/"
export PROXMOX_VE_API_TOKEN="opentofu@pve!raiz-iac=<SECRETO>"
export PROXMOX_VE_INSECURE="true"
export TF_VAR_vm_default_password="<SECRETO>"
export TF_VAR_ssh_public_key="ssh-ed25519 AAAA..."
export TF_ENCRYPTION="<SECRETO>"


---

# ANEXO: archivos del repositorio (`git ls-files`)

```
.env.example
.githooks/pre-commit
.github/CODEOWNERS
.github/pull_request_template.md
.github/workflows/validar.yml
.gitignore
docs/reglas-del-repositorio.md
Makefile
README.md
aprovisionamiento/.terraform.lock.hcl
aprovisionamiento/bootstrap/.gitkeep
aprovisionamiento/bootstrap/bootstrap.sh
aprovisionamiento/bootstrap/gw01/configurar-router.sh
aprovisionamiento/bootstrap/gw01/configurar-vpn.sh
aprovisionamiento/bootstrap/gw01/gw01.sh
aprovisionamiento/bootstrap/gw01/validar-router.sh
aprovisionamiento/bootstrap/hv/hv.sh
aprovisionamiento/bootstrap/nas01/configurar-nas.sh
aprovisionamiento/bootstrap/nas01/configurar-samba.sh
aprovisionamiento/bootstrap/nas01/nas01.sh
aprovisionamiento/bootstrap/nas01/validar-nas.sh
aprovisionamiento/bootstrap/prueba-unattended/01-crear.sh
aprovisionamiento/bootstrap/prueba-unattended/02-desatendido.sh
aprovisionamiento/bootstrap/prueba-unattended/03-arrancar-vigilar.sh
aprovisionamiento/bootstrap/pve/nodo-remoto.sh
aprovisionamiento/bootstrap/pve/pve.sh
aprovisionamiento/bootstrap/redes.sh
aprovisionamiento/main.tf
aprovisionamiento/nube/.terraform.lock.hcl
aprovisionamiento/nube/cloud-init.yaml.tftpl
aprovisionamiento/nube/main.tf
aprovisionamiento/nube/nube.sh
aprovisionamiento/nube/outputs.tf
aprovisionamiento/nube/variables.tf
aprovisionamiento/nube/versions.tf
aprovisionamiento/providers.tf
aprovisionamiento/variables.tf
configuracion/almacenamiento/.gitkeep
configuracion/almacenamiento/compartido.sh
configuracion/almacenamiento/raiz-respaldo.sh
configuracion/correo/.gitkeep
configuracion/correo/correo.sh
configuracion/correo/remoto.sh
configuracion/correo/validar-remoto.sh
configuracion/directorio/ldap.sh
configuracion/directorio/remoto.sh
configuracion/identidad/keycloak.sh
configuracion/identidad/remoto.sh
configuracion/monitoreo/.gitkeep
configuracion/monitoreo/inventario.tsv
configuracion/monitoreo/monitoreo.sh
configuracion/portal/keycloak-cliente.sh
configuracion/portal/portal.sh
configuracion/portal/remoto.sh
contenedores/.gitkeep
contenedores/correo/compose.yaml
contenedores/correo/int.litoralcafe.mx.zone
contenedores/correo/mail.conf
contenedores/identidad/compose.yaml
contenedores/monitoreo/compose.yaml
contenedores/portal/Caddyfile
contenedores/portal/app/Dockerfile
contenedores/portal/app/__pycache__/portal.cpython-313.pyc
contenedores/portal/app/portal.py
contenedores/portal/app/requirements.txt
contenedores/portal/compose.yaml
docs/adr/.gitkeep
docs/adr/ADR-01-plataforma-virtualizacion.md
docs/adr/ADR-02-aprovisionamiento.md
docs/adr/ADR-03-configuracion.md
docs/adr/ADR-04-contenedores.md
docs/adr/ADR-05-nube.md
docs/adr/ADR-06-monitoreo.md
docs/as-built.md
docs/bitacora/.gitkeep
docs/bitacora/bitacora-01.md
docs/contexto/RAIZ_contexto_compacto_v2.md
docs/declaracion-ia.md
docs/defensa.md
docs/diagramas/arquitectura.md
docs/evidencias/.gitkeep
docs/evidencias/carga-lab-20261207-0125/cpu_app.svg
docs/evidencias/carga-lab-20261207-0125/cpu_db.svg
docs/evidencias/carga-lab-20261207-0125/gatus.json
docs/evidencias/carga-lab-20261207-0125/gatus.svg
docs/evidencias/carga-lab-20261207-0125/informe.md
docs/evidencias/carga-lab-20261207-0125/latencia_p95.svg
docs/evidencias/carga-lab-20261207-0125/recursos.csv
docs/evidencias/carga-lab-20261207-0125/rendimiento.svg
docs/evidencias/carga-lab-20261207-0125/resultados.jsonl
docs/evidencias/carga-lab-20261207-0125/ventana.txt
docs/evidencias/ha-failover-1.log
docs/evidencias/ha-rto-1.log
docs/evidencias/reconstruccion-1.md
docs/evidencias/reconstruccion-2.md
docs/evidencias/rto-identidad-1.log
docs/evidencias/rto-portal-1.log
docs/paquetes/encabezados/integrante-2.md
docs/paquetes/encabezados/integrante-3.md
docs/paquetes/encabezados/integrante-4.md
docs/paquetes/generar.sh
docs/paquetes/integrante-2.md
docs/paquetes/integrante-3.md
docs/paquetes/integrante-4.md
docs/referencia/requisitos.md
docs/reparto.md
docs/runbook.md
docs/vpn-nube.md
pruebas/as-built.sh
pruebas/carga.py
pruebas/carga.sh
pruebas/estado.sh
pruebas/informe_carga.py
pruebas/portal_sso.py
pruebas/rto-identidad.sh
pruebas/rto-portal.sh
```
