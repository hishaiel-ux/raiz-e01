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
| C1 | Punto de entrada único y documentado que construye desde un entorno vacío | P p.5 | Parcial: `make bootstrap` + `pve.sh` + `make up` + `make servicios` existen; gw01 y NAS validados en VM de prueba (§17, §18); Proxmox se instala a mano (declarado); sin prueba completa desde VirtualBox vacío |
| C2 | Ninguna contraseña, token o llave privada en el repositorio ni en su historial | P p.5 | Hecho: Gitleaks sin hallazgos en cada commit (repetir antes de entregar) |
| C3 | Destruir con código todos los recursos de nube y entregar evidencia | P p.5 | Pendiente (nube a cargo del compañero) |

## Servicios

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| S1 | VMs de las sedes creadas desde código | P p.4 | Parcial: tres VMs de Xalapa con OpenTofu; gw01 y NAS por script (§17, §18) |
| S2 | Al menos un nodo Debian 13 | P p.4; F p.5 | Hecho |
| S3 | Al menos un nodo Windows Server 2025 en Córdoba | P p.4; F p.4-5 | Pendiente: **deuda declarada por RAM** (2560 MB pedidos frente a ~1700 MB libres en hv02; README §3) |
| S4 | Al menos tres servicios en contenedores | P p.4 | Hecho: correo, DNS y monitoreo en ctl01 (§20, §21) |
| S5 | Directorio LDAP/AD con unidades organizativas por sede (árbol, `uid`, grupos y cuentas temporales de la ficha) | P p.4; F p.7 | Hecho: OpenLDAP en ldap01 con el árbol de la ficha y TLS obligatorio, 13/13 (§24, §27) |
| S6 | Active Directory `ad.litoralcafe.mx`, NetBIOS `LITORAL` | F p.7, p.9 | Pendiente |
| S7 | Proveedor de identidad con SSO al portal y al menos otro servicio; usuario creado por código entra en dos servicios | P p.4 | Parcial: Keycloak 26.8 en idp01 federado con LDAP; Grafana entra por OIDC (redirección validada) y imendoza (LDAP) obtiene token (§30). Falta el portal en la nube y probar el login interactivo |
| S8 | Realm `litoralcafe`, un cliente OIDC por aplicación | F p.7 | Hecho: realm `litoralcafe` con clientes `portal-trazabilidad`, `tienda`, `webmail`, `monitoreo` y `validacion`, claim `groups` (§30) |
| S9 | Correo con SPF, DKIM y DMARC por código; envío y recepción con DKIM válido | P p.4; F p.7 | Hecho en `lab.litoralcafe.mx`, selector `raiz2026`: 13/13 (§20) |
| S10 | Portal de trazabilidad (web + base de datos) en nube pública, URL con HTTPS | P p.3-4 | Pendiente (compañero) |
| S11 | Conexión segura nube-laboratorio (VPN u otra justificada), diagrama y reglas mínimas | P p.4 | Parcial: lado del laboratorio desplegado en gw01 (llave y reglas mínimas `RAIZ-NUBE`, §29) y guía en `docs/vpn-nube.md`; falta el extremo en Azure |
| S12 | Monitoreo que registra automáticamente todos los nodos (incluidos Windows y nube), tablero en verde | P p.4 | Parcial: Gatus, 20/20 en verde (incluye LDAP, LDAPS, Keycloak y Grafana, §31), VMs registradas desde `variables.tf` (§21); faltan Windows y nube |
| S13 | Alertas por el correo propio al detener un servicio | P p.4 | Hecho: alerta a los 43 s y aviso de recuperación (§21) |
| S14 | Ubicación de referencia de servicios (`mon01`, `mail01`, `dc01`, `app01`, `db01`, etc.); se puede cambiar si se justifica | F p.9 | Parcial: correo, DNS y monitoreo en ctl01 por RAM (justificar en ADR) |

## Redes / VLANs

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| R1 | Plan sobre `10.10.0.0/16`, un `/20` por sitio y nube en `10.20.0.0/16` | P p.6; F p.4, p.6 | Parcial: sin la parte de nube |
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
| A5 | Respaldo automático de la base de trazabilidad al NAS y a almacenamiento de objetos en la nube | P p.4 | Parcial: mecanismo diario al NAS listo (§22); falta la base (nube) y la copia a almacenamiento de objetos |

## HA y recuperación

**Ninguno de los dos PDF exige clúster, HA ni un número de failovers.** Lo exigible es recuperar y medir tiempos.

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| H1 | Hipervisor `hq-xal-hv01` (tipo 1, a elección) | F p.9 | Hecho |
| H2 | Reconstruir un componente elegido al azar solo con código y runbook, sin configuración manual | P p.7 | Parcial: runbook escrito; ensayo real del contenedor de correo en 107 s sin pasos manuales (§23); solo la instalación de Proxmox es manual (declarada) |
| H3 | RTO objetivo y medido por componente | P p.7 | Parcial: medidos HA 167 s, `make up` 11m12s, correo 107 s, DNS 23 s, Gatus 20 s, LDAP 37 s, identidad (Keycloak + Grafana) 199 s y restauración de ctl01 88 s (§23, §26, §27, §31); el resto estimado o sin medir en `docs/runbook.md` |
| H4 | Detectar la falla en el monitoreo durante el simulacro | P p.7 | Hecho para servicios con comprobación: alerta en 43 s (§21) |
| H5 | (Opcional) Nube privada, p. ej. Proxmox en clúster, con el mismo código | P p.9 | Parcial: clúster montado a mano; `pve.sh` coincide con él (§19) |
| H6 | (Opcional) Integración continua que valide el código de infraestructura | P p.9 | Parcial: `.github/workflows/validar.yml` (Gitleaks, ShellCheck, OpenTofu); pasa en local, falta verlo en GitHub (§29) |

## Automatización / repositorio

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| G1 | Todo en un repositorio Git, un punto de entrada para crear y otro para destruir | P p.4-5 | Parcial: remoto privado en GitHub; `make destroy` solo cubre 100/101/102 |
| G2 | Idempotencia: ejecutar dos veces no produce cambios | P p.4-5 | Hecho para lo desplegado: `make check` = 0 y `make servicios` ×2 con `cambios=0` en todo (§28); la Capa 0 solo en VMs de prueba |
| G3 | Estructura sugerida (`README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/`) | F p.7-8 | Hecho: `README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/` |
| G4 | Ningún cambio a la rama principal sin revisión de otro integrante; el historial es evidencia individual | P p.6 | Parcial: plantilla de PR, `CODEOWNERS` y CI (§29); falta activar la protección de rama en GitHub |
| G5 | H2: el punto de entrada levanta al menos dos sedes y el portal en nube; enlace al repo y video corto | P p.6 | Pendiente |
| G6 | Nombres `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` en nube | F p.7 | Pendiente |

## Seguridad

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| X1 | Secretos fuera del repositorio con un mecanismo definido; `<SECRETO>` en documentos | P p.9; F p.7 | Hecho: archivo externo 600; las contraseñas del correo y la clave DKIM se generan en el servidor |
| X2 | Rotar cualquier credencial expuesta | P p.9 | Hecho: dos casos, `cipassword` y la contraseña de `prueba-gw` (§16) |
| X3 | MFA obligatorio en cuentas administrativas | F p.5, p.7 | Parcial: TOTP obligatorio para el grupo `ti`; rsolis queda bloqueado hasta configurarlo (§30). Falta probar el alta de TOTP |
| X4 | Cuentas temporales `tmp-` con expiración (fin de febrero) y cuentas de servicio de solo lectura | F p.7 | Hecho en LDAP: `tmp-cosecha01` con `shadowExpire` al 28-02-2027; `keycloak` y `nas` de solo lectura (§24) |
| X5 | No exponer el laboratorio a internet salvo lo justificado | P p.9 | Parcial: correo, DNS y tablero escuchan solo en `10.10.1.20`; falta justificarlo por escrito |
| X6 | Solo cuentas educativas propias y control del gasto en la nube | P p.4, p.9 | Pendiente (probablemente Azure for Students) |
| X7 | Respetar licencias y citar código o plantillas de terceros | P p.9 | Parcial: licencias de imágenes y plantillas citadas en `docs/declaracion-ia.md` §3; falta la parte del compañero |

## Pruebas

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| T1 | Prueba de carga automatizada contra el portal, con línea base | P p.4; F p.9 | Pendiente |
| T2 | Informe con gráficas, umbral de capacidad y relación con el monitoreo | P p.4, p.6 | Pendiente |
| T3 | Ensayo de destrucción y reconstrucción con tiempos | P p.6 | Parcial: tres VMs (`make up` 11m12s); gw01 y NAS en VMs de prueba |

## Entregables y defensa

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| E1 | README para un tercero: requisitos, variables, crear, destruir y tiempos | P p.6 | Parcial: `README.md` con requisitos, variables, 7 pasos con tiempos medidos, destrucción y deudas; falta la parte de la nube |
| E2 | Diagrama lógico y de red: sedes, autenticación, respaldos, monitoreo y nube | P p.6 | Parcial: `docs/diagramas/arquitectura.md` (Mermaid) con lo desplegado; identidad y nube como planificado |
| E3 | ADR por capa (mínimo cuatro: aprovisionamiento, configuración, contenedores, nube), una página, firmados, con contexto, dos o más opciones, criterios, decisión, consecuencias y fuentes | P p.5-6 | Parcial: `docs/adr/` ADR-01 a ADR-06; falta firmar, y ADR-05 (nube) es un borrador para el compañero |
| E4 | Ficha as-built (plantilla U6) generada o actualizada desde el código | P p.6 | Parcial: `make as-built` genera `docs/as-built.md` (§28); falta adaptarla a la plantilla U6, que no está en el repositorio |
| E5 | Informe de rendimiento (ver T2) | P p.6 | Pendiente |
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

# ADR-05: Proveedor de nube pública (BORRADOR, a completar)

| Campo | Valor |
|---|---|
| Estado | **Propuesta: la completa y firma el responsable de la nube** |
| Fecha | 29-11-2026 |
| Capa | Nube pública (U7) |
| Responsable y firma | ______________________ |

> Las celdas marcadas `<COMPLETAR>` necesitan datos reales (costos, región, límites de la cuenta). No se rellenan con suposiciones.

## Contexto
El portal de trazabilidad de lotes (aplicación web con base de datos) debe desplegarse en una nube pública con URL HTTPS, conectado de forma segura con el laboratorio, y con respaldo de la base al NAS y a almacenamiento de objetos (P p.4). Todos los recursos de nube deben destruirse con el propio código al cierre y entregar evidencia (condición de aprobación 3, P p.5). La ficha fija nombres `raiz-e01-nube-<recurso>` y etiquetas obligatorias (F p.7). El equipo cuenta, probablemente, con la **prueba de Azure for Students**: créditos y plazo limitados.

## Opciones consideradas
1. **Azure for Students** (por ejemplo, contenedor o App Service más base de datos administrada).
2. **AWS Academy.**
3. **Otro proveedor con créditos educativos** `<COMPLETAR si se evaluó>`.

## Criterios (P p.5)
Costo mensual estimado · región y latencia hacia México · riesgo de dependencia del proveedor · límites de la cuenta de estudiante · soporte en OpenTofu (para usar la misma herramienta que el laboratorio, ADR-02).

| Criterio | 1. Azure for Students | 2. AWS Academy |
|---|---|---|
| Costo mensual estimado | `<COMPLETAR>` | `<COMPLETAR>` |
| Región elegida y latencia | `<COMPLETAR>` | `<COMPLETAR>` |
| Límites de la cuenta | `<COMPLETAR>` (regiones y tamaños permitidos) | `<COMPLETAR>` (sesiones de laboratorio temporales) |
| Soporte en OpenTofu | proveedor `azurerm` | proveedor `aws` |
| Dependencia del proveedor | `<COMPLETAR>` | `<COMPLETAR>` |

## Decisión
`<COMPLETAR>`. La propuesta de partida es Azure for Students, con el portal en contenedor, una base de datos administrada del nivel más bajo y recursos creados y destruidos con OpenTofu.

## Consecuencias que hay que asumir (sea cual sea el proveedor)
- Destruir con código al terminar cada prueba, no solo al final, para no gastar los créditos. Guardar la salida del `destroy` como evidencia.
- Las credenciales de la nube van fuera del repositorio (variables de entorno o gestor del proveedor), nunca en Git.
- La conexión con el laboratorio (VPN u otra justificada) no puede abrir puertos administrativos del laboratorio a Internet (P p.9).
- El monitoreo del laboratorio la registra al definir `NUBE_URL` (ADR-06).

## Fuentes
- Azure for Students: https://azure.microsoft.com/free/students/
- AWS Academy: https://aws.amazon.com/training/awsacademy/
- Proveedor `azurerm` para OpenTofu/Terraform: https://github.com/hashicorp/terraform-provider-azurerm
- `<COMPLETAR>`: calculadora de precios consultada y fecha.

*Plantilla preparada con asistencia de IA (Claude); contenido técnico a cargo de: ______.*


---

# ANEXO: `docs/vpn-nube.md`

# VPN sitio-a-nube (S11): WireGuard entre gw01 y la VM de Azure

**Por qué WireGuard y por qué así:** el laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. Por eso **gw01 inicia el túnel** hacia la IP pública de la VM de Azure y lo mantiene abierto con `PersistentKeepalive = 25`. Azure solo necesita abrir UDP 51820.

| Extremo | Dirección en el túnel | Redes que alcanza | Configurado por |
|---|---|---|---|
| gw01 (laboratorio) | 10.20.15.2/24 | `10.20.0.0/16` (nube) | `aprovisionamiento/bootstrap/gw01/configurar-vpn.sh` |
| VM de Azure | 10.20.15.1/24 | `10.10.0.0/16` (laboratorio) | cloud-init del compañero (abajo) |

**Reglas mínimas (P p.4).** En gw01, todo lo que entra por `wg-nube` pasa por la cadena `RAIZ-NUBE`, que solo permite:
- Keycloak `10.10.1.11:8080`, para el SSO del portal;
- SMB de respaldos del NAS `10.10.17.12:445`, para el respaldo de la base de trazabilidad (A5);
- correo `10.10.1.20:587`;
- ICMP.

El resto se descarta, incluido el acceso a gw01 por SSH desde la nube. Del laboratorio hacia la nube no hay restricción.

## Pasos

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

**Estado:** lado del laboratorio **desplegado** en gw01 (llave y reglas; bitácora §29). Llave pública de gw01: `Ko6lt65aCAXNoTZYnLJt2mzc8R7L8wV0fdCFHk4MGjs=`. **Falta el extremo de Azure.** Cuando la VM de Azure se destruya (condición C3), el túnel queda sin handshake, y no pasa nada más.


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

- **CPU de idp01:** Keycloak 26.8 (UBI 9) exige x86-64-v2; con `kvm64` no arranca. Excepción aprobada: solo idp01 usa `cpu_type = "x86-64-v2-AES"` (`variables.tf`, `main.tf`, regla 4 de `CLAUDE.md`, ADR-01). `tofu plan` completo: `No changes`. Sin *Guru Meditation* en hv02 hasta ahora.
- **Despliegue:** `CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar`. Keycloak listo en ~2 min; realm `litoralcafe`, federación LDAP (6 usuarios sincronizados), 5 clientes OIDC con claim `groups`, MFA obligatorio para TI y Grafana con OAuth contra Keycloak.
- **Idempotencia:** segunda pasada `cambios=0` (solo reescribe la credencial de prueba de rsolis en ctl01).
- **Validación:** `keycloak.sh validar` → **8/8** (token de imendoza, grupo `planta-coatepec`, contraseña errónea rechazada, rsolis bloqueado hasta MFA, Grafana redirige a Keycloak).
- **Memoria medida en idp01:** Keycloak 650/768 MiB, Grafana 273/320 MiB, PostgreSQL 78/192 MiB; `available` 706 MB.

**Sin probar:** inicio de sesión interactivo en Grafana con navegador ni el alta de TOTP de rsolis.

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

---

