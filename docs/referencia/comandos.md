# Comandos del proyecto RAÍZ

Lista completa, sacada del `Makefile` y de las cabeceras de cada script (16-dic-2026).
Todo se ejecuta **desde el anfitrión**, en la raíz del repositorio, salvo donde se diga.

Convenciones:

- **Solo lectura** = no cambia nada; se puede correr sin miedo, también en vivo.
- **CONFIRMO=1** = el script se niega a correr sin esa variable, porque modifica o detiene algo.
- En modo distribuido el Makefile lee `~/.config/raiz/equipo.env` (`RAIZ_MODO=distribuido`).

---

## 1. Capa 0: VirtualBox y Proxmox (antes de que exista nada)

| Comando | Para qué |
|---|---|
| `make herramientas` | Instala tofu, gitleaks y proxmox-auto-install-assistant con versión y SHA256 fijadas. Pide sudo. |
| `make isos` | Descarga las ISO de Debian 13 y Proxmox de las fuentes oficiales y verifica su SHA256. |
| `make bootstrap-plan` | **Solo lectura.** Dice qué crearía el bootstrap: VMs, redes, discos. |
| `CONFIRMO=1 CONFIRMO_RAID=1 make bootstrap` | Crea gw01, el NAS (con su RAID1) y hv01/hv02, e instala Proxmox desatendido con `answer.toml`. Salta lo que ya existe. |
| `CONFIRMO=1 CONFIRMO_RAID=1 make reconstruir` | **Todo de una vez**, desde VirtualBox vacío hasta `make validar`: capa 0 + Proxmox → up → check → servicios → validar. Pregunta solo al principio. Guarda tiempos en `docs/evidencias/reconstruccion-<fecha>.txt`. |
| `aprovisionamiento/bootstrap/pve/pve.sh comprobar` | **Solo lectura.** 31 comprobaciones del clúster Proxmox (red, almacenamiento, QDevice, plantilla). |

Variables útiles de `reconstruir`: `NAS_SYS_GB` / `NAS_RAID_GB` (equipos con poco disco),
`PORTAL=lab|nube`, `PARALELO=1` (VMs creadas de una en una; evita congelar hv01).

## 2. Máquinas virtuales con OpenTofu (ctl01, ldap01, idp01)

| Comando | Para qué |
|---|---|
| `make doctor` | **Solo lectura.** Comprueba que están tofu, gitleaks, el archivo de secretos con permiso 600, una llave en el ssh-agent y que hv01 responde. |
| `make init` | `tofu init` en `aprovisionamiento/`. Lo llama `make up`; rara vez a mano. |
| `make check` | **Solo lectura.** `tofu plan`. Debe devolver código 0 («No changes»). Es la prueba de que el código y el laboratorio coinciden. |
| `make up` | Crea o recrea las VMs (`tofu apply`), registra sus llaves de host y las mete en HA. **Regla 2: pide confirmación.** |
| `make destroy` | Borra las VMs del estado de OpenTofu. **Regla 2: pide confirmación.** |
| `make ha` | Añade a HA las VMs que correspondan (en distribuido, solo ldap01). Lo encadena `make up`. |
| `aprovisionamiento/llaves-host.sh` | Registra en `~/.ssh/known_hosts` las llaves de las VMs recién creadas. Idempotente; lo llama `make up`. |

## 3. Servicios de Xalapa

| Comando | Para qué |
|---|---|
| `CONFIRMO=1 make servicios` | Despliega todo lo de Xalapa: correo, DNS y monitoreo en ctl01, LDAP en ldap01, Keycloak + Grafana en idp01. |
| `make validar` | Validación completa: correo 13 + LDAP 13 + monitoreo 17. Envía un correo de prueba. |

### Correo y DNS — `configuracion/correo/correo.sh`

| Acción | Para qué |
|---|---|
| `comprobar` | **Solo lectura:** RAM, disco, Docker y contenedores de ctl01. |
| `desplegar` | Instala Docker si falta y levanta los contenedores. CONFIRMO=1. |
| `validar` | MX, SPF, DKIM, DMARC, envío entre buzones y firma DKIM. |

### Directorio LDAP — `configuracion/directorio/ldap.sh`

| Acción | Para qué |
|---|---|
| `desplegar` | Instala slapd en ldap01 y carga el árbol de la ficha. CONFIRMO=1. También copia a ctl01 las credenciales de `svc-keycloak` e `imendoza`. |
| `validar` | 13 pruebas desde ctl01 como cliente de red (TLS obligatorio, ACL). Solo lectura. |

La fuente de verdad de las contraseñas es `/root/raiz-ldap.env` **dentro de ldap01**.

### Identidad — `configuracion/identidad/keycloak.sh` (idp01, laboratorio de un solo equipo)

| Acción | Para qué |
|---|---|
| `desplegar` | Keycloak federado con LDAP y Grafana con SSO. CONFIRMO=1. |
| `validar` | 8 pruebas desde ctl01. |
| `navegador` | Imprime las instrucciones para probar el SSO desde tu navegador. |

En modo distribuido esto se sustituye por `sedes/nube/identidad.sh` (ver §5).

### Monitoreo — `configuracion/monitoreo/monitoreo.sh`

| Acción | Para qué |
|---|---|
| `generar` | **Solo lectura, sin conexión:** muestra la configuración de Gatus generada desde `inventario.tsv`. |
| `desplegar` | La instala y levanta el contenedor. CONFIRMO=1. |
| `validar` | Estado de las 20 comprobaciones. |
| `probar-alerta` | Detiene el contenedor de DNS, espera el correo de alerta y el de recuperación, y lo vuelve a arrancar. CONFIRMO=1. |
| `tablero` | Imprime el comando del túnel SSH para ver el tablero. |

### Almacenamiento y respaldo — `configuracion/almacenamiento/compartido.sh`

| Acción | Para qué |
|---|---|
| `desplegar` | Samba por sede en el NAS + cliente en ctl01 (smbclient, respaldo diario a las 02:30). CONFIRMO=1. |
| `validar` | Matriz de permisos SMB desde ctl01. Solo lectura. |
| `respaldo` | Respalda **ahora** y restaura en una carpeta temporal para comprobar que el respaldo sirve. |
| `restaurar` | Restaura de verdad `/opt/raiz` de ctl01 desde el último respaldo. CONFIRMO=1. **Conserva la base viva del portal.** |
| `portal-restaurar` | Devuelve el volcado del portal a su base viva. `CONFIRMO=1 VOLCADO=<archivo>` (sin VOLCADO toma el último). |

Los dos últimos son **dos pasos distintos**: `restaurar` devuelve la configuración, `portal-restaurar` devuelve los datos.

### Portal de trazabilidad — `configuracion/portal/portal.sh`

| Acción | Para qué |
|---|---|
| `desplegar lab\|nube` | Levanta el portal. CONFIRMO=1. `SI_EXISTE=1` lo omite si la nube no está desplegada. |
| `detener lab` | Para la copia de contingencia de ctl01 y libera su RAM. Los datos quedan intactos. |
| `validar lab\|nube` | Prueba de extremo a extremo desde ctl01: SSO, escritura y API. |
| `make portal` | Atajo de `desplegar` con el destino de `PORTAL` (por defecto `nube`). |

## 4. Nube (Azure)

| Comando | Para qué |
|---|---|
| `make nube-requisitos` | **Solo lectura:** herramientas, sesión de Azure y variables. |
| `make nube-plan` | **Solo lectura:** `tofu plan` de la nube. |
| `make nube-up` | `tofu apply` → espera cloud-init → VPN con gw01 → portal → monitoreo. CONFIRMO=1. **Regla 2.** |
| `make nube-estado` | **Solo lectura:** IP, URL, handshake del túnel, `/salud` y costo estimado. |
| `make nube-destroy` | `tofu destroy` y evidencia de C3 en `docs/evidencias/nube-destruccion-<fecha>.log`. CONFIRMO=1. **Regla 2.** |
| `aprovisionamiento/nube/nube.sh vpn` | Rehace solo el túnel con gw01. Repetible; no tiene atajo en el Makefile. |

Variables necesarias (en `~/.raiz_secrets.env`, nunca en Git): `TF_VAR_responsable`,
`TF_VAR_admin_cidr` (tu IP pública /32), `TF_VAR_ssh_public_key`, `TF_ENCRYPTION`,
`ARM_SUBSCRIPTION_ID` y `az login`.

## 5. Arquitectura distribuida (cuatro sedes + hub)

| Comando | Para qué |
|---|---|
| `make nube-hub` | Agrega al hub de WireGuard las sedes que tengan su `wg.pub` en el repositorio. |
| `make nube-hub-estado` | **Solo lectura:** handshake de cada sede con el hub. |
| `make sedes-al-dia` | Trae del repositorio los `wg.pub` nuevos y reaplica los pares del hub solo si alguno cambió. |
| `make sede SEDE=coa ACCION=estado` | Motor de las sedes Linux (Coatepec, Huatusco). Ver acciones abajo. |

### `sedes/comun/sede.sh <sede> <acción>` (o `sedes/<sede>/sede.sh <acción>`)

| Acción | Para qué |
|---|---|
| `requisitos` | **Solo lectura:** herramientas, red host-only, RAM, disco, llaves, `hub.conf`. |
| `precarga` | Descarga y verifica la imagen Debian 13 y la convierte en disco base. *Hazlo en casa, no con el hotspot.* |
| `redes` | Crea la red host-only de la sede (anfitrión = `.254`, sin DHCP de VirtualBox). |
| `crear [vm]` | Crea y enciende las VMs que falten desde la imagen base + cloud-init. Minutos, no instalador. |
| `configurar` | Router de la sede: NAT, cortafuegos, DNS y túnel al hub. Deja la llave pública en `sedes/<sede>/wg.pub`. |
| `servicios` | Despliega los servicios de la sede. |
| `validar` | Pruebas de la sede y alcance a las demás. |
| `estado` | **Solo lectura:** VMs, túnel y alcance. |
| `encender` / `apagar` | Arranca o para las VMs de la sede. |
| `ruta` | Deja al anfitrión de la sede alcanzar las otras sedes por el túnel. |
| `ssh <vm>` / `consola <vm>` | Sesión interactiva o cola del log de consola. |
| `borrar <vm>` | Borra una VM de la sede. |
| `todo` | Encadena requisitos → precarga → redes → crear → configurar → servicios → estado, y mide el tiempo. |

Córdoba es Windows: `sedes\cor\sede.ps1`.

### Xalapa, migración y enlaces

| Comando | Para qué |
|---|---|
| `sedes/xal/migrar.sh plan` | **Solo lectura:** qué cambiaría al pasar a modo distribuido y en qué orden. |
| `sedes/xal/migrar.sh perfil` | Escribe `RAIZ_MODO=distribuido` en `~/.config/raiz/equipo.env`. CONFIRMO=1. |
| `… idp01` | Saca idp01 de HA y la detiene; Keycloak pasa a la nube. |
| `… nas` | Mueve la IP de clientes del NAS de 10.10.17.12 a 10.10.1.12. |
| `… gw01` | gw01 deja las VLAN de las otras sedes. |
| `… ctl01` | Detiene correo y Gatus en ctl01 y la deja como DNS secundario de Coatepec. |
| `… hv02` | Apaga hv02 (`CONFIRMO_HV02=1`): libera 4,6 GB. El clúster sigue con quorum. |

`sedes/xal/enlaces.sh` — los enlaces que dependen de Xalapa (idempotentes, repetibles):

| Acción | Para qué |
|---|---|
| `ldap-replica` | Réplica LDAP de solo lectura en Huatusco (syncrepl sobre LDAPS). |
| `respaldo-replica` | Segunda copia diaria de los respaldos del NAS en Huatusco (regla 3-2-1). |
| `dns-xalapa` | ctl01 como DNS secundario por AXFR de mail01. |
| `monitoreo` | Gatus en la nube con la cuenta de correo de Coatepec. |
| `todo` | Los cuatro en ese orden. CONFIRMO=1. |

### Servicios que viven en la nube

| Comando | Para qué |
|---|---|
| `sedes/nube/hub.sh` | Llave estable del hub, `hub.conf` y pares de todas las sedes. Idempotente. |
| `sedes/nube/hub.sh estado` | **Solo lectura:** handshake por sede. |
| `sedes/nube/identidad.sh desplegar` | Keycloak + PostgreSQL en la nube, publicado en `/sso`, federado con ldap01 y su réplica. CONFIRMO=1. |
| `sedes/nube/identidad.sh validar` | Las mismas 8 pruebas de `keycloak.sh`, con las URL de la nube. |
| `sedes/nube/monitoreo.sh generar\|desplegar\|validar\|tablero` | Gatus en la nube con el inventario de las cuatro sedes. |

## 6. Pruebas y evidencias

| Comando | Para qué |
|---|---|
| `pruebas/demostracion.sh [rapido]` | **Solo lectura.** Comprobación previa a la defensa: dice en una pantalla si el laboratorio está listo. Correr 10-15 min antes. `rapido` omite `make check`. |
| `make estado` | **Solo lectura:** resumen del laboratorio en una pantalla, para el video. |
| `make as-built` | Genera la ficha as-built desde el código. |
| `make carga DESTINO=lab\|nube` | Prueba de carga del portal desde ctl01 (U2). Deja `docs/evidencias/carga-<destino>-<fecha>/` con resultados, gráficas SVG e informe. Variables: `NIVELES`, `SEGUNDOS`. |
| `CONFIRMO=1 pruebas/rto-portal.sh [lab\|nube]` | Mide el RTO del portal: borra los contenedores web, espera la detección de Gatus, redespliega y valida. La base no se toca. |
| `CONFIRMO=1 pruebas/rto-identidad.sh` | Lo mismo para Keycloak + Grafana. Corte de 3-4 min. |

## 7. Higiene del repositorio

| Comando | Para qué |
|---|---|
| `make secrets-scan` | `gitleaks` sobre todo el repositorio. **Obligatorio antes de cada push** (regla 6). |
| `make contexto` | Genera los paquetes de contexto de cada integrante en `docs/paquetes/`. Solo lee archivos ya en Git. |

## 8. Scripts que NO se llaman a mano

Se ejecutan dentro de una VM, por tubería desde otro script:

- `configuracion/almacenamiento/raiz-respaldo.sh` — el agente de respaldo que vive en ctl01.
- `configuracion/almacenamiento/replica-respaldos.sh` — prepara el destino de la segunda copia en Huatusco.
- `configuracion/directorio/proveedor-replica.sh` y `replica.sh` — montan el syncrepl.
- `configuracion/dns/secundario.sh` — CoreDNS secundario con AXFR.
- `configuracion/*/remoto.sh` y `correo/validar-remoto.sh` — la mitad remota de cada script de servicio.
- `sedes/xal/nas-red.sh` — cambia la IP del NAS en caliente, desde dentro del NAS.
- `sedes/comun/lib.sh`, `configurar-gw.sh` — funciones comunes de las sedes.

## 9. Inventario de solo lectura (antes de actuar)

```bash
# Anfitrión
VBoxManage list runningvms ; free -m ; ip -br a | grep vboxnet ; lsmod | grep -E 'kvm|vbox'
# Proxmox (en hv01)
pvecm status ; pvesm status ; ha-manager status ; qm list
# NAS
cat /proc/mdstat ; findmnt /srv/storage ; sudo exportfs -v
```

Accesos:

```bash
ssh -p 2201 usuario1@127.0.0.1                      # gw01 (sin sudo: usar su -)
ssh usuario1@10.10.15.12                            # NAS
ssh root@10.10.15.10                                # hv01   (UI https://10.10.15.10:8006)
ssh -J root@10.10.15.10 raizadmin@10.10.15.20       # ctl01
ssh -J root@10.10.15.10,raizadmin@10.10.15.20 raizadmin@10.10.1.10   # ldap01
```
