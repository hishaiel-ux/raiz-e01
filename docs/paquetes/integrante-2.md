# Paquete de contexto — Integrante 2 (nube en Azure)

## Instrucciones para la IA (léelas antes que nada)

Eres el asistente del **integrante 2** del Proyecto RAÍZ (Grupo Litoral Café, UV). Este archivo es **todo lo que
tienes** del repositorio: reglas, tareas y copias de los documentos que necesitas (al final). No tienes acceso al
repositorio ni a sus scripts.

- Si te falta un archivo o un dato, **pídeselo** al integrante. Nunca inventes su contenido, IPs, nombres ni resultados.
- Guía **un paso a la vez**: qué se hará, el comando exacto, qué salida esperar y cómo guardar la evidencia. Espera la
  salida antes de seguir y compárala con lo esperado.
- **Secretos:** nunca pidas que te pegue contraseñas, llaves privadas, tokens ni el *secret* de un cliente OIDC. Si
  aparece uno en una salida, avisa y pide rotarlo.
- **Dinero:** confirma con el integrante antes de crear o destruir recursos que cuesten. Prefiere los tamaños más
  pequeños y declara la decisión en el ADR-05.
- Distingue siempre *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*.
- El laboratorio (VirtualBox/Proxmox) lo opera **solo el integrante 1**; lo que requiera tocarlo se le pide a él.
- Responde en español, con pasos cortos.

## Datos del laboratorio que vas a usar

| Dato | Valor |
|---|---|
| Red de la nube (obligatoria) | `10.20.0.0/16` (R1) |
| Túnel WireGuard | Azure `10.20.15.1/24`, gw01 `10.20.15.2/24`, UDP 51820 de entrada en Azure |
| Llave pública de gw01 | `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=` |
| Keycloak (por la VPN) | `http://10.10.1.11:8080`, realm `litoralcafe`, issuer `http://10.10.1.11:8080/realms/litoralcafe` |
| Cliente OIDC del portal | `portal-trazabilidad` (confidencial). Su *secret* te lo da el integrante 1 por un canal privado, **no por Git ni por este chat** |
| Respaldo al NAS (por la VPN) | SMB `10.10.17.12:445` |
| Correo saliente (por la VPN) | `10.10.1.20:587` |
| Nombres | `raiz-<equipo>-<sitio>-<recurso>`; etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` (G6) |

## Pasos con el repositorio (en orden)

1. **Preparar el clon.** En tu equipo:
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
   git config core.hooksPath .githooks          # escaneo de secretos en cada commit (requiere gitleaks)
   git switch -c i2/nube
   ```
   Si no tienes `gitleaks`, instálalo antes del primer commit (https://github.com/gitleaks/gitleaks).
2. **Ubicar tu código.** Todo lo de la nube va en `aprovisionamiento/nube/` (OpenTofu con el proveedor `azurerm`) y lo
   del portal en `configuracion/portal/`. Nada de credenciales en esos archivos: usa variables `TF_VAR_*` en un
   archivo fuera del repositorio.
3. **Tarea 2.1 — cuenta y gasto.** Confirma la suscripción (Azure for Students), crea una alerta de presupuesto y guarda
   la captura en `docs/evidencias/nube/`.
4. **Tarea 2.2 — red y etiquetas.** VNet `10.20.0.0/16` con nombres y etiquetas de G6. `tofu fmt`, `tofu validate`,
   `tofu plan`; aplica solo tras revisarlo. Guarda el resumen del plan (sin secretos) en la bitácora.
5. **Tarea 2.3 — portal.** Web + base de datos con URL HTTPS, todo desde `tofu apply`. Evidencia: `curl -I https://...`.
6. **Tarea 2.4 — VPN.** Sigue la guía `docs/vpn-nube.md` (copiada abajo). Pásale al integrante 1 tu IP pública y tu
   llave **pública**; él configura gw01. Evidencia: `wg show` con handshake reciente.
7. **Tarea 2.5 — SSO.** Conecta el portal al cliente `portal-trazabilidad` de Keycloak. Evidencia: login con un usuario
   LDAP (p. ej. imendoza; la contraseña te la da el integrante 1 en privado).
8. **Tarea 2.6 — respaldo.** Respaldo automático de la base al NAS (por la VPN) y a almacenamiento de objetos.
9. **Tarea 2.7 — destrucción.** `tofu destroy` completo, captura del portal de Azure vacío y evidencia de costos (C3, E8).
   Antes de destruir, avisa al grupo: la prueba de carga (integrante 4) y el video (integrante 3) necesitan el portal.
10. **Tarea 2.8 — documentación.** Completa ADR-05 (copiado abajo), tu sección del README y tu declaración de IA.
11. **Bitácora y commits.** Anota cada paso validado y cada incidente (causa y solución) en `docs/bitacora/bitacora-02.md`.
    Por cada tarea: `git add`, `git commit` (el hook revisa secretos), `git push -u origin i2/nube` y abre un PR hacia
    `main` con la plantilla. Otro integrante lo revisa (G4).
12. **Actualizar el paquete.** Después de cada `git pull`, descarga de nuevo `docs/paquetes/integrante-2.md` y súbelo a un
    chat nuevo si cambió.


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

## Integrante 2 — nube en Azure (12-16 h)

Ya trabaja en esto. **Novedad:** Keycloak ya está desplegado en el laboratorio (realm `litoralcafe`, cliente OIDC `portal-trazabilidad`);
no hay que montar otro IdP, solo conectar el portal a ese cliente (a través de la VPN).

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 2.1 | Confirmar cuenta (Azure for Students), límite de gasto y alertas de presupuesto | X6 | captura del presupuesto |
| 2.2 | Red `10.20.0.0/16` y recursos con nombre `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` | R1, G6 | `tofu plan` / portal Azure |
| 2.3 | Portal de trazabilidad (web + base de datos) con URL HTTPS, todo con OpenTofu | S10 | URL + `curl -I` |
| 2.4 | Lado nube de la VPN WireGuard (llave pública de gw01 en `docs/bitacora/bitacora-01.md` §29) con el integrante 1 | S11 | `wg show` |
| 2.5 | SSO del portal contra Keycloak (`portal-trazabilidad`) con el integrante 1 | S7 | login con un usuario LDAP |
| 2.6 | Respaldo automático de la base al NAS (vía VPN) y a almacenamiento de objetos | A5 | listado del bucket/contenedor |
| 2.7 | Destruir todo con código y entregar evidencia de destrucción y costos | C3, E8 | salida de `tofu destroy` + factura |
| 2.8 | Completar ADR-05 (nube), su parte del README, declaración de IA y licencias | E3, E1, E9, X7 | PR |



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

# ANEXO: `docs/referencia/requisitos.md`

# Requisitos del Proyecto RAÍZ

**Fuentes** (la página es la del PDF):
- **P** = `ProyectoIntegradorFinal_RAIZComoCodigo_ProyectoRAIZ_Estudiante.pdf`
- **F** = `CasoRAIZ_GrupoLitoralCafe_FichaMaestra_v2.pdf`. Si contradice a una actividad, prevalece la ficha (F p.3). Sus convenciones de la sección 6 son obligatorias en el proyecto final (F p.3).

**Estado** al 29-11-2026, 22:40, según `docs/contexto/RAIZ_contexto_compacto_v2.md` y `docs/bitacora/bitacora-01.md` (sección indicada como §). Valores: `Hecho`, `Parcial` o `Pendiente`. Sin evidencia = `Pendiente`. "VM de prueba" significa que se validó en una copia aislada (`*-test`), no sobre la VM real.

## Condiciones de aprobación (sin ellas no se evalúa)

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| C1 | Punto de entrada único y documentado que construye desde un entorno vacío | P p.5 | Parcial: `make bootstrap` + `pve.sh` + `make up` + `make servicios` existen; gw01 y NAS validados en VM de prueba (§17, §18). **Ensayo 2 (07-12):** `make destroy → up → servicios → validar` reconstruyó las 3 VMs y todos los servicios solo con código, 65/65 (`docs/evidencias/reconstruccion-2.md`, §34). Proxmox desatendido en código (`hv.sh iso`), sin probar; sin prueba completa desde VirtualBox vacío |
| C2 | Ninguna contraseña, token o llave privada en el repositorio ni en su historial | P p.5 | Hecho: Gitleaks sin hallazgos en cada commit (repetir antes de entregar) |
| C3 | Destruir con código todos los recursos de nube y entregar evidencia | P p.5 | Parcial: `make nube-destroy` (`nube.sh destruir`) destruye con OpenTofu y guarda la evidencia en `docs/evidencias/nube-destruccion-*.log`; **sin ejecutar** (la nube no se ha desplegado: falta `az login`) (§34) |

## Servicios

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| S1 | VMs de las sedes creadas desde código | P p.4 | Parcial: tres VMs de Xalapa con OpenTofu; gw01 y NAS por script (§17, §18) |
| S2 | Al menos un nodo Debian 13 | P p.4; F p.5 | Hecho |
| S3 | Al menos un nodo Windows Server 2025 en Córdoba | P p.4; F p.4-5 | Pendiente: **deuda declarada por RAM** (2560 MB pedidos frente a ~1700 MB libres en hv02; README §3) |
| S4 | Al menos tres servicios en contenedores | P p.4 | Hecho: correo, DNS y monitoreo en ctl01 (§20, §21) |
| S5 | Directorio LDAP/AD con unidades organizativas por sede (árbol, `uid`, grupos y cuentas temporales de la ficha) | P p.4; F p.7 | Hecho: OpenLDAP en ldap01 con el árbol de la ficha y TLS obligatorio, 13/13 (§24, §27) |
| S6 | Active Directory `ad.litoralcafe.mx`, NetBIOS `LITORAL` | F p.7, p.9 | Pendiente |
| S7 | Proveedor de identidad con SSO al portal y al menos otro servicio; usuario creado por código entra en dos servicios | P p.4 | Parcial: Keycloak 26.8 en idp01 federado con LDAP; Grafana por OIDC con navegador (§30, §32). **Portal [VALIDADO en el laboratorio]:** imendoza (LDAP) entra por SSO al portal de ctl01 y registra un evento, con prueba automática 10/10 (`portal.sh validar lab`, §33). Falta repetirlo en la nube |
| S8 | Realm `litoralcafe`, un cliente OIDC por aplicación | F p.7 | Hecho: realm `litoralcafe` con clientes `portal-trazabilidad`, `tienda`, `webmail`, `monitoreo` y `validacion`, claim `groups` (§30) |
| S9 | Correo con SPF, DKIM y DMARC por código; envío y recepción con DKIM válido | P p.4; F p.7 | Hecho en `lab.litoralcafe.mx`, selector `raiz2026`: 13/13 (§20) |
| S10 | Portal de trazabilidad (web + base de datos) en nube pública, URL con HTTPS | P p.3-4 | Parcial: portal (Flask + PostgreSQL 17 + Caddy HTTPS) en `contenedores/portal`, **validado en ctl01** (10/10, §33). OpenTofu de Azure listo (`aprovisionamiento/nube`, `tofu validate` OK); **falta desplegar** con `make nube-up` (requiere `az login`) |
| S11 | Conexión segura nube-laboratorio (VPN u otra justificada), diagrama y reglas mínimas | P p.4 | Parcial: lado del laboratorio desplegado en gw01 (§29); extremo de Azure **en código** (cloud-init con WireGuard, NSG con UDP 51820 y SSH solo desde `admin_cidr`) y automatizado en `nube.sh vpn`; sin desplegar |
| S12 | Monitoreo que registra automáticamente todos los nodos (incluidos Windows y nube), tablero en verde | P p.4 | Parcial: Gatus 21/21 en verde, incluido `portal-lab` (§33); el portal de la nube se registra solo desde `tofu output` (sin desplegar); falta Windows |
| S13 | Alertas por el correo propio al detener un servicio | P p.4 | Hecho: alerta a los 43 s y aviso de recuperación (§21) |
| S14 | Ubicación de referencia de servicios (`mon01`, `mail01`, `dc01`, `app01`, `db01`, etc.); se puede cambiar si se justifica | F p.9 | Parcial: correo, DNS y monitoreo en ctl01 por RAM (justificar en ADR) |

## Redes / VLANs

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| R1 | Plan sobre `10.10.0.0/16`, un `/20` por sitio y nube en `10.20.0.0/16` | P p.6; F p.4, p.6 | Parcial: nube en código con `10.20.0.0/16` (app `10.20.1.0/24`, datos `10.20.2.0/24`, túnel `10.20.15.0/24`); sin desplegar |
| R2 | Subredes de servidores `.1`, `.17`, `.33`, `.49` | F p.6 | Parcial: gw01 con las cuatro y NAS en la 17 salen a Internet (§18); falta probar tráfico entre sedes |
| R3 | Subredes de usuarios (`.2`, `.18`, `.34`, `.50`) | F p.6 | Hecho: VLAN 2/18/34/50 con puerta `.1` en gw01, 14/14 (§29) |
| R4 | Subredes de gestión (`.15`, `.31`, `.47`, `.63`) y laboratorio IaC `10.10.240.0/20` | F p.6 | Parcial: solo `10.10.15.0/24` |
| R5 | En cada `/24`: `.1` puerta, `.10-.49` servidores fijos, `.100-.250` DHCP | F p.6 | Hecho: puertas `.1`, servidores fijos y DHCP `.100-.250` en las VLAN de usuarios (dnsmasq en gw01, §29); sin cliente de prueba |
| R6 | Nombres `<sitio>-<función><nn>.int.litoralcafe.mx`; registrar códigos nuevos en la ficha | F p.3, p.6 | Parcial: `gw` no está en la tabla de funciones |
| R7 | Zona DNS interna `int.litoralcafe.mx` | F p.6-7 | Parcial: CoreDNS en `10.10.1.20` la sirve (§20); las VMs aún usan 1.1.1.1 |
| R8 | Nombres públicos (`mail`, `tienda`, `trazabilidad`, `sso`) o subdominio `lab.litoralcafe.mx` | F p.7 | Parcial: `mail.lab.litoralcafe.mx` solo en el DNS del laboratorio |

## Almacenamiento

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| A1 | RAID por software sobre discos virtuales; mostrar su estado | P p.4; F p.9 | Hecho: RAID1 `[UU]` en el NAS real y por script en VM de prueba (§18) |
| A2 | Recurso compartido accesible desde un cliente Linux **y** uno Windows | P p.4 | Parcial: SMB `sedes` probado desde ctl01 (Linux) (§22); falta cliente Windows |
| A3 | Cuotas o permisos por área (Calidad y Exportación: solo lectura) | P p.4; F p.7 | Hecho: ACL por sede y calidad solo lectura en evidencias, 11/11 (§22) |
| A4 | Un respaldo restaurado con éxito | P p.4 | Hecho: `/opt/raiz` de ctl01 respaldado en el NAS, SHA256 correcta y 0 diferencias al restaurar (§22) |
| A5 | Respaldo automático de la base de trazabilidad al NAS y a almacenamiento de objetos en la nube | P p.4 | Parcial: **[VALIDADO]** volcado `pg_dump` de la base del portal al NAS (`raiz-respaldo portal`) y restauración en una base temporal (3 lotes, 8 eventos, §33). Copia a Blob Storage con identidad administrada **en código** (`portal-respaldo-objetos.timer`), sin desplegar |

## HA y recuperación

**Ninguno de los dos PDF exige clúster, HA ni un número de failovers.** Lo exigible es recuperar y medir tiempos.

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| H1 | Hipervisor `hq-xal-hv01` (tipo 1, a elección) | F p.9 | Hecho |
| H2 | Reconstruir un componente elegido al azar solo con código y runbook, sin configuración manual | P p.7 | Parcial: runbook escrito; ensayo real del contenedor de correo en 107 s sin pasos manuales (§23); solo la instalación de Proxmox es manual (declarada) |
| H3 | RTO objetivo y medido por componente | P p.7 | Parcial: medidos HA 167 s, `make up` 11m12s, correo 107 s, DNS 23 s, Gatus 20 s, LDAP 37 s, identidad (Keycloak + Grafana) 199 s y restauración de ctl01 88 s (§23, §26, §27, §31); el resto estimado o sin medir en `docs/runbook.md` |
| H4 | Detectar la falla en el monitoreo durante el simulacro | P p.7 | Hecho para servicios con comprobación: alerta en 43 s (§21) |
| H5 | (Opcional) Nube privada, p. ej. Proxmox en clúster, con el mismo código | P p.9 | Parcial: clúster montado a mano; `pve.sh` coincide con él (§19) |
| H6 | (Opcional) Integración continua que valide el código de infraestructura | P p.9 | Parcial: `.github/workflows/validar.yml` (Gitleaks, ShellCheck, OpenTofu del laboratorio y de la nube, sintaxis de Python); pasa en local, falta verlo en GitHub (§29, §34) |

## Automatización / repositorio

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| G1 | Todo en un repositorio Git, un punto de entrada para crear y otro para destruir | P p.4-5 | Parcial: remoto privado en GitHub; `make destroy` solo cubre 100/101/102 |
| G2 | Idempotencia: ejecutar dos veces no produce cambios | P p.4-5 | Hecho para lo desplegado: `make check` = 0 y `make servicios` ×2 con `cambios=0` en todo (§28); la Capa 0 solo en VMs de prueba |
| G3 | Estructura sugerida (`README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/`) | F p.7-8 | Hecho: `README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/` |
| G4 | Ningún cambio a la rama principal sin revisión de otro integrante; el historial es evidencia individual | P p.6 | Parcial: plantilla de PR, `CODEOWNERS` y CI (§29); falta activar la protección de rama en GitHub |
| G5 | H2: el punto de entrada levanta al menos dos sedes y el portal en nube; enlace al repo y video corto | P p.6 | Pendiente |
| G6 | Nombres `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` en nube | F p.7 | Parcial: todos los recursos de Azure llevan nombre `raiz-e01-nube-*` y las cinco etiquetas en código (`main.tf`, `local.etiquetas`); `responsable` es obligatoria (`TF_VAR_responsable`); sin desplegar |

## Seguridad

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| X1 | Secretos fuera del repositorio con un mecanismo definido; `<SECRETO>` en documentos | P p.9; F p.7 | Hecho: archivo externo 600; las contraseñas del correo y la clave DKIM se generan en el servidor |
| X2 | Rotar cualquier credencial expuesta | P p.9 | Hecho: dos casos, `cipassword` y la contraseña de `prueba-gw` (§16) |
| X3 | MFA obligatorio en cuentas administrativas | F p.5, p.7 | Validado: TOTP obligatorio para el grupo `ti`; rsolis dio de alta TOTP y entró a Grafana con código; con solo contraseña no hay token (§30, §32) |
| X4 | Cuentas temporales `tmp-` con expiración (fin de febrero) y cuentas de servicio de solo lectura | F p.7 | Hecho en LDAP: `tmp-cosecha01` con `shadowExpire` al 28-02-2027; `keycloak` y `nas` de solo lectura (§24) |
| X5 | No exponer el laboratorio a internet salvo lo justificado | P p.9 | Parcial: correo, DNS y tablero escuchan solo en `10.10.1.20`; falta justificarlo por escrito |
| X6 | Solo cuentas educativas propias y control del gasto en la nube | P p.4, p.9 | Parcial: B1s dentro de las 750 h gratuitas, alerta de presupuesto opcional (`correo_presupuesto`) y destrucción con evidencia en código (ADR-05); cuenta sin confirmar |
| X7 | Respetar licencias y citar código o plantillas de terceros | P p.9 | Parcial: licencias de imágenes y plantillas citadas en `docs/declaracion-ia.md` §3; falta la parte del compañero |

## Pruebas

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| T1 | Prueba de carga automatizada contra el portal, con línea base | P p.4; F p.9 | Hecho en el laboratorio: `make carga` (`pruebas/carga.sh`, 1-32 usuarios), línea base 92 pet/s con p95 17 ms y techo de ~117 pet/s desde 4 usuarios (§33). Falta repetirlo contra la nube (`make carga DESTINO=nube`) |
| T2 | Informe con gráficas, umbral de capacidad y relación con el monitoreo | P p.4, p.6 | Parcial: `docs/evidencias/carga-lab-20261207-0125/informe.md` con gráficas SVG, umbral (SLO p95 500 ms) y relación con Gatus (3 → 254 ms en el escalón de 32 usuarios); generador y servidor comparten ctl01 (declarado). Falta la versión de la nube |
| T3 | Ensayo de destrucción y reconstrucción con tiempos | P p.6 | Parcial: tres VMs (`make up` 11m12s); gw01 y NAS en VMs de prueba |

## Entregables y defensa

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| E1 | README para un tercero: requisitos, variables, crear, destruir y tiempos | P p.6 | Parcial: `README.md` con requisitos, variables, 7 pasos con tiempos medidos, destrucción y deudas; falta la parte de la nube |
| E2 | Diagrama lógico y de red: sedes, autenticación, respaldos, monitoreo y nube | P p.6 | Parcial: `docs/diagramas/arquitectura.md` (Mermaid) con lo desplegado; identidad y nube como planificado |
| E3 | ADR por capa (mínimo cuatro: aprovisionamiento, configuración, contenedores, nube), una página, firmados, con contexto, dos o más opciones, criterios, decisión, consecuencias y fuentes | P p.5-6 | Parcial: `docs/adr/` ADR-01 a ADR-06; ADR-05 (nube) completo como propuesta implementada en código (07-12); faltan las firmas y medir el costo real |
| E4 | Ficha as-built (plantilla U6) generada o actualizada desde el código | P p.6 | Parcial: `make as-built` genera `docs/as-built.md` (§28); falta adaptarla a la plantilla U6, que no está en el repositorio |
| E5 | Informe de rendimiento (ver T2) | P p.6 | Parcial: ver T2 (informe del laboratorio generado automáticamente) |
| E6 | Runbook por componente: detección, reconstrucción y RTO medido | P p.7 | Parcial: `docs/runbook.md` con 12 componentes; RTO medido en 9 |
| E7 | Video completo de la construcción desde vacío hasta el tablero con todos los hosts activos | P p.7 | Pendiente |
| E8 | Evidencia de costos y destrucción de la nube | P p.7 | Pendiente |
| E9 | Declaración de fuentes e IA, con cómo se verificó el código generado | P p.7, p.9 | Parcial: borrador del laboratorio en `docs/declaracion-ia.md`; falta revisarla, firmarla y la del compañero |
| E10 | Coevaluación individual y confidencial | P p.7 | Pendiente |
| E11 | H1: diagrama, ADR y repositorio inicial (15 min) | P p.6 | Parcial: repositorio, diagrama y ADR existen; falta la presentación |
| E12 | Defensa de 35 min; cualquiera explica cualquier parte del código | P p.5, p.7 | Parcial: guía en `docs/defensa.md`; falta la parte de la nube y ensayarla |

**Rúbrica** (P p.7-8): diseño 20 %, automatización 20 %, integración U1-U7 20 %, rendimiento y simulacro 15 %, documentación 10 %, defensa 15 %. Un secreto expuesto, nube sin destruir o IA no declarada anulan el criterio afectado (P p.8).

## Requisitos de los PDF que no aparecían en el contexto inicial

- **Identidad:** unidades por sede, árbol LDAP y reglas de `uid`; cuentas temporales y de servicio; nombre de dominio y NetBIOS de AD (el controlador sí aparece); SSO en dos servicios; realm y clientes OIDC; MFA (S5-S8, X3, X4).
- **Correo:** SPF, DKIM, DMARC y selector `raiz2026`; nombres DNS públicos (S9, R8). *Atendido en §20.*
- **Almacenamiento:** cliente Linux y Windows, cuotas o permisos por área, restauración y respaldo de la base al NAS y a la nube (A2-A5).
- **Nube:** HTTPS, VPN, reglas de red, nombres y etiquetas, costos, destrucción con evidencia (S11, G6, C3, E8).
- **Monitoreo y rendimiento:** registro automático, tablero, alertas por correo, prueba de carga e informe (S12, S13, H4, T1, T2). *Monitoreo atendido en §21.*
- **Redes:** subredes de usuarios y gestión de otras sedes, red de laboratorio IaC, rangos DHCP (R3-R5).
- **Proceso y entrega:** revisión entre integrantes, roles por sede, hitos H1-H3, video, coevaluación, mínimo de cuatro ADR con su estructura, reglas de la defensa, rúbrica (G4, G5, E3, E7, E10-E12).
- **Seguridad y ética:** no exponer el laboratorio, cuentas educativas, citar terceros (X5-X7).

## Observaciones

- El índice de P (p.2) anuncia la sección 12, «Guía para el docente», en una página 10; el PDF tiene 9 páginas.
- La tabla de roles (P p.5-6) reparte el trabajo entre 4 integrantes. En la práctica el trabajo lo llevan dos personas: el responsable del laboratorio y un compañero (nube y contenedores de identidad).
- Decisiones justificadas por RAM que deben ir a los ADR: Gatus en lugar de Zabbix; correo, DNS y monitoreo en ctl01 en lugar de `mon01` y `mail01`.


---

# ANEXO: `docs/adr/ADR-05-nube.md`

# ADR-05: Proveedor y forma del despliegue en la nube pública

| Campo | Valor |
|---|---|
| Estado | **Propuesta implementada en código** (`aprovisionamiento/nube`, `tofu validate` OK). Falta desplegarla en la suscripción real, medir el costo y firmar |
| Fecha | 07-12-2026 (borrador inicial del 29-11-2026) |
| Capa | Nube pública (U7) |
| Responsable y firma | ______________________ |

## Contexto
El portal de trazabilidad de lotes (web y base de datos) debe estar en una nube pública, con URL HTTPS, conectado de forma segura con el laboratorio y con respaldo de la base al NAS y a almacenamiento de objetos (P p.4). Todos los recursos de nube se destruyen con el propio código al cierre y se entrega evidencia (C3, P p.5). La ficha fija nombres `raiz-<equipo>-<sitio>-<recurso>` y cinco etiquetas obligatorias (F p.7). El laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. El presupuesto es una cuenta educativa con crédito limitado.

## Opciones consideradas
1. **Azure for Students, una VM B1s con contenedores** (Caddy + portal + PostgreSQL) y Blob Storage.
2. **Azure for Students, PaaS:** App Service o Container Apps y PostgreSQL Flexible Server administrado.
3. **AWS Academy:** sesiones de laboratorio temporales con credenciales que caducan.

## Criterios (P p.5)
| Criterio | 1. VM B1s + contenedores | 2. PaaS administrado | 3. AWS Academy |
|---|---|---|---|
| Costo | La B1s Linux tiene 750 h gratis dentro de Azure for Students; el resto (IP pública Standard, disco de 30 GB y Blob) va contra el crédito de 100 USD. **Por medir** con `nube.sh estado` y el portal de costos | Base administrada y plan de App Service fuera de la capa gratuita: consumo continuo del crédito | Crédito del curso; las sesiones caducan y obligan a recrear |
| VPN sitio-a-nube | WireGuard en la propia VM: gw01 inicia el túnel desde detrás de NAT (UDP 51820) | Requiere VPN Gateway (costo por hora alto) o una VM extra | Similar a 2 |
| Mismo código que el laboratorio | El mismo compose y `portal.sh` despliegan la copia de contingencia en ctl01 | Configuración distinta en cada lado | Credenciales temporales: difícil de automatizar |
| Soporte en OpenTofu | `hashicorp/azurerm` 4.x | Igual | `hashicorp/aws` |
| Dependencia del proveedor | Baja: Debian, Docker y WireGuard, portables a cualquier VM | Alta: servicios propios de Azure | Media |
| Riesgo | Una sola VM: si cae, cae el portal (se mitiga con la copia en ctl01 y el RTO por código) | Menor (servicio administrado) | Expiración de sesión durante la defensa |

## Decisión
**Opción 1.** Una VM `raiz-e01-nube-app01` (Debian 13, B1s) en `southcentralus`, una variable que se cambia si la política de la suscripción de estudiante no permite esa región. Sobre ella:
- `nube-app01`: portal en contenedor detrás de Caddy, con certificado de Let's Encrypt para `raiz-e01-trazabilidad.<región>.cloudapp.azure.com`;
- `nube-db01`: PostgreSQL 17 en contenedor;
- WireGuard `10.20.15.1` ↔ gw01 `10.20.15.2`.

Hay una cuenta de almacenamiento con el contenedor `respaldos`, retención de 30 días y acceso solo con la identidad administrada de la VM, sin llaves. El NSG tiene tres reglas: 80 y 443 a Internet, UDP 51820 a Internet y SSH solo desde `admin_cidr`.

El **SSO** usa el Keycloak del laboratorio, que **no se publica en Internet**. El portal valida el `id_token` a través del túnel, y el formulario de login solo es alcanzable desde la red del laboratorio o la VPN. La consulta pública de lotes, la que usa el importador, no necesita sesión.

## Consecuencias
- Un solo comando crea todo (`make nube-up`: OpenTofu, cloud-init, túnel, portal y monitoreo) y otro lo destruye y guarda la evidencia (`make nube-destroy` → `docs/evidencias/nube-destruccion-*.log`).
- PostgreSQL en contenedor no es un servicio administrado: el respaldo depende del volcado diario a Blob (`portal-respaldo-objetos.timer`) y del volcado por la VPN al NAS (`raiz-respaldo portal`, desde ctl01, con una llave limitada a `portal-volcado`).
- La copia de contingencia del portal en ctl01 (`make portal`) responde al escenario "nos cierran la cuenta de la nube" (P p.2).
- Si la VM se destruye en el simulacro, el RTO incluye la emisión del certificado y la descarga de imágenes: **por medir**.
- Las credenciales de Azure (`az login` o `ARM_*`) y `TF_ENCRYPTION` van fuera del repositorio.

## Fuentes
- Azure for Students (100 USD de crédito y servicios gratuitos, incluida la B1s Linux de 750 h): https://azure.microsoft.com/free/students/ y https://azureforeducation.microsoft.com/Student (consultado el 07-12-2026). Las páginas difieren en si las 750 h son permanentes o duran 12 meses: verificarlo en la suscripción.
- Aviso de Microsoft Learn: cambiar de tamaño antes de agotar las 750 h empieza a cobrar: https://learn.microsoft.com/en-us/answers/questions/1024119/azure-student-subscription-question
- Proveedor `azurerm`: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
- Caddy, HTTPS automático: https://caddyserver.com/docs/automatic-https

*Redactado con asistencia de IA; revisado y firmado por: ______.*


---

# ANEXO: `docs/vpn-nube.md`

# VPN sitio-a-nube (S11): WireGuard entre gw01 y la VM de Azure

**Por qué WireGuard y por qué así:** el laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. Por eso **gw01 inicia el túnel** hacia la IP pública de la VM de Azure y lo mantiene abierto con `PersistentKeepalive = 25`. Azure solo necesita abrir UDP 51820.

| Extremo | Dirección en el túnel | Redes que alcanza | Configurado por |
|---|---|---|---|
| gw01 (laboratorio) | 10.20.15.2/24 | `10.20.0.0/16` (nube) | `aprovisionamiento/bootstrap/gw01/configurar-vpn.sh` |
| VM de Azure | 10.20.15.1/24 | `10.10.0.0/16` (laboratorio) | `aprovisionamiento/nube/cloud-init.yaml.tftpl` |

**Reglas mínimas (P p.4).** En gw01, todo lo que entra por `wg-nube` pasa por la cadena `RAIZ-NUBE`, que solo permite:
- Keycloak `10.10.1.11:8080`, para el SSO del portal;
- SMB de respaldos del NAS `10.10.17.12:445`, para el respaldo de la base de trazabilidad (A5);
- correo `10.10.1.20:587`;
- ICMP.

El resto se descarta, incluido el acceso a gw01 por SSH desde la nube. Del laboratorio hacia la nube no hay restricción.

## Pasos

**Automatizado:** `CONFIRMO=1 make nube-up` hace los pasos 1 a 4 (`aprovisionamiento/nube/nube.sh crear`): OpenTofu crea la VM con el `wg-lab.conf` de abajo, `nube.sh vpn` lee la llave pública de la nube y ejecuta `gw01.sh vpn`, y la comprobación final pide `http://10.10.1.11:8080` desde la nube. `nube.sh vpn` se puede repetir sin efectos. A continuación, los pasos a mano por si hay que depurar.


1. **Laboratorio.** Prepara la llave y muestra la llave pública de gw01 (la privada no sale de `/etc/wireguard`, permisos 600):
   ```bash
   VM=hq-xal-gw01 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh vpn
   ```
2. **Nube** (en el cloud-init o el OpenTofu del compañero), en la VM de Azure:
   ```ini
   # /etc/wireguard/wg-lab.conf   (la llave privada se genera en la VM y no va a Git)
   [Interface]
   Address = 10.20.15.1/24
   ListenPort = 51820
   PostUp = wg set %i private-key /etc/wireguard/nube.key

   [Peer]
   PublicKey = <llave_publica_gw01 del paso 1>
   AllowedIPs = 10.20.15.2/32, 10.10.0.0/16
   ```
   Además: grupo de seguridad de red con **UDP 51820 de entrada**, `net.ipv4.ip_forward=1` si el portal corre en contenedores, y `systemctl enable --now wg-quick@wg-lab`.
3. **Laboratorio, de nuevo,** con los datos de la nube:
   ```bash
   VM=hq-xal-gw01 SSH_PORT=2201 NUBE_ENDPOINT=<ip_publica>:51820 NUBE_PUBKEY=<llave_publica_nube> \
     aprovisionamiento/bootstrap/gw01/gw01.sh vpn
   ```
4. **Comprobar:** `wg show` en ambos extremos (handshake reciente); desde la VM de Azure, `curl http://10.10.1.11:8080/realms/litoralcafe` debe responder, y `ssh 10.10.1.1` **no**.

**Estado:** lado del laboratorio **desplegado** en gw01 (llave y reglas; bitácora §29). Llave pública de gw01: `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=`. **El extremo de Azure ya está en código** (cloud-init y NSG con UDP 51820); falta desplegarlo con `make nube-up` (requiere `az login`). Cuando la VM de Azure se destruya (condición C3), el túnel queda sin handshake, y no pasa nada más.


---

# ANEXO: bitácora del integrante 1, §29-§30 (VPN y Keycloak)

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

