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
| Contenedor `dns` (modo de un equipo) | correo de Gatus (`dns-lab`) | `CONFIRMO=1 make servicios` | **medido 23 s** (§26); alerta por correo medida en 43 s (§21) |
| Contenedor `dns` de ctl01 (**modo distribuido**, DNS secundario por AXFR) | Gatus `hq-xal-ctl01-dns`: sondeo cada 30 s, umbral 2 fallos | `CONFIRMO=1 sedes/xal/enlaces.sh dns-xalapa` | **medido 30 s** (§49): `docker rm -f raiz-dns-dns-1` a las 14:41, 3 sondeos en rojo, verde de nuevo a las 14:42:32 |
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
| Portal en ctl01 (contingencia, detenido desde el 07-12) | Gatus `portal-lab` (comentado en `inventario.tsv`) | `CONFIRMO=1 make portal` | **medido 58 s** con app y caddy borrados (detección 23 s; `docs/evidencias/rto-portal-1.log`) |
| Portal en la nube | Gatus `nube-portal` (se registra solo desde `tofu output`) | §3.11: `CONFIRMO=1 configuracion/portal/portal.sh desplegar nube` (contenedores); `CONFIRMO=1 make nube-up` (VM entera) | **medido 52 s** con app y caddy borrados (detección 19 s; `docs/evidencias/rto-portal-nube-1.log`); VM entera: ~5 min por partes, sin medir de punta a punta |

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

**En modo distribuido (`RAIZ_MODO=distribuido`) no uses `make servicios`**: intenta desplegar el correo en ctl01
(ahora vive en mail01 de Coatepec) y Keycloak en idp01, que está detenida y fuera de HA. El comando por pieza:

| Pieza | Comando |
|---|---|
| DNS secundario de ctl01 | `CONFIRMO=1 sedes/xal/enlaces.sh dns-xalapa` |
| Correo y DNS primario (Coatepec) | `CONFIRMO=1 sedes/comun/sede.sh coa servicios` |
| Gatus (nube) | `CONFIRMO=1 sedes/nube/monitoreo.sh desplegar` |
| Keycloak y portal (nube) | `make nube-up` |
| Directorio LDAP (ldap01) | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` |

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

El mismo portal puede correr en ctl01 como copia de contingencia (`make portal` → `https://10.10.1.20:8443`, CA interna de Caddy, 1 proceso); desde el 07-12 está detenida para ahorrar RAM y se usa con `PORTAL=lab`. Para llevarle los datos de la nube: `raiz-respaldo portal-prueba` comprueba el último volcado. Para cargarlo de verdad, usa el mismo `psql` de §3.11 dentro de ctl01. Si la cuenta sigue viva, no olvides `CONFIRMO=1 make nube-destroy` (C3).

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
