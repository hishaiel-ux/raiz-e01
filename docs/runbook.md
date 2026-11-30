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
| Contenedor `dns` | correo de Gatus (`dns-lab`) | `CONFIRMO=1 make servicios` | estimado ~2 min (detección por correo medida: 43 s, §21) |
| Contenedor `gatus` | el tablero no carga; `docker ps` en ctl01 | `CONFIRMO=1 make servicios` | estimado ~1 min |
| VM `ldap01` o `idp01` (caída del nodo) | Gatus `vm-hq-xal-*`; `ha-manager status` | **automática por HA** | **medido 167 s** (`docs/evidencias/ha-rto-1.log`) |
| VM 100/101/102 destruida | Gatus `vm-*`; `make check` muestra `to add` | `make up` y después §3.3 si es ctl01 | **medido 11 min 12 s** para las tres (`docs/evidencias/reconstruccion-1.md`); ctl01 + servicios: sin medir |
| Directorio LDAP (ldap01) | Gatus `hq-xal-ldap01-ldap`; `ldap.sh validar` | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` (si se recreó la VM: `make up` antes) | sin medir; la instalación tardó unos minutos por la E/S |
| Recurso SMB / permisos | `compartido.sh validar` falla | `CONFIRMO=1 compartido.sh desplegar` | sin medir (~1 min si no instala paquetes) |
| Datos de ctl01 (`/opt/raiz`) | `make validar` falla | §3.6 restaurar respaldo | **medido 14,7 s** respaldar + restaurar (§22) |
| Router `gw01` | Gatus `hq-xal-gw01`; VLANs sin salida | §3.7 | estimado ~25 min (instalación medida ~17 min, §17) |
| NAS | Gatus `ben-coa-nas01*`; `pvesm status` inactivo; VMs congeladas | §3.8 **(pérdida de datos)** | sin medir (instalación medida ~29 min, §18, más la Capa 1 completa) |
| Nodo Proxmox | Gatus `hq-xal-hv0*`; `pvecm status` | §3.9 **[MANUAL]** | sin medir |
| Portal en la nube | Gatus `nube-portal` (al definir `NUBE_URL`) | código del compañero | pendiente |

---

## 2. Detección

1. **Tablero:** `configuracion/monitoreo/monitoreo.sh tablero`, después abrir `http://127.0.0.1:8080`.
2. **Correo de alerta** en el buzón `rsolis@lab.litoralcafe.mx`, con asunto `<grupo>/<comprobación>: Alert triggered`. Llega tras 2 fallos seguidos (~1 min).
3. **Desde la consola, sin depender del monitoreo:**
   ```bash
   configuracion/monitoreo/monitoreo.sh validar        # qué comprobación falla
   make validar                                        # correo 13 + monitoreo 15
   make check                                          # OpenTofu: si falta una VM, código 2 y "to add"
   aprovisionamiento/bootstrap/pve/pve.sh comprobar    # Proxmox: red, clúster, NFS, plantilla, API
   ```

**Punto ciego:** Gatus, el correo y el DNS viven en ctl01. **Si cae ctl01 no llega ninguna alerta**; se detecta con `make check`, en la interfaz de Proxmox o por SSH.

---

## 3. Procedimientos

### 3.1 Contenedor de correo, DNS o monitoreo detenido o borrado

```bash
CONFIRMO=1 make servicios      # vuelve a crear lo que falte; no regenera claves ni contraseñas
make validar                   # esperado: fallos=0 en correo, LDAP y monitoreo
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

El temporizador `raiz-respaldo.timer` respalda `/opt/raiz` cada día a las 02:30 en `//10.10.17.12/respaldos/ctl01` y conserva 7 copias.

```bash
configuracion/almacenamiento/compartido.sh respaldo    # prueba: respalda, descarga, verifica SHA256 y compara
```

Restauración real de la última copia (en ctl01, con los servicios detenidos):

```bash
ssh -J root@10.10.15.10 raizadmin@10.10.15.20
sudo -i
cd /opt/raiz/correo && docker compose down; cd /opt/raiz/monitoreo && docker compose down
U=$(smbclient //10.10.17.12/respaldos -A /root/raiz-respaldo.cred -m SMB3 -c 'cd ctl01; ls ctl01-raiz-*.tar.gz' | awk '{print $1}' | grep ^ctl01 | sort | tail -1)
cd /tmp && smbclient //10.10.17.12/respaldos -A /root/raiz-respaldo.cred -m SMB3 -c "cd ctl01; get $U; get $U.sha256"
sha256sum -c "$U.sha256" && tar -C / -xzf "$U"
exit; exit
CONFIRMO=1 make servicios && make validar
```

**Sin medir** como procedimiento completo. Es el único paso que se ejecuta dentro del servidor y debe declararse; para automatizarlo faltaría un `raiz-respaldo restaurar`.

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

## 4. Después de cualquier recuperación

1. `make check` → código 0. Si aparece `must be replaced` o `to destroy`, **no aplicar**: revisar.
2. `make validar` y `compartido.sh validar` → `fallos=0`.
3. Si hubo `tofu apply -target`, correr `tofu plan` completo.
4. Anotar en `docs/bitacora/` la falla, la detección, los comandos, el RTO real y las intervenciones manuales declaradas.

## 5. Deudas que afectan al simulacro

- Proxmox se instala a mano (§3.9).
- Monitoreo, correo y DNS en el mismo ctl01: sin alertas si cae ctl01, y sin alerta por correo si cae el propio contenedor de correo (medido, §23).
- El NAS es punto único de falla para todos los discos y los respaldos (falta la copia fuera del NAS).
- La restauración de `/opt/raiz` incluye pasos dentro del servidor (§3.6).
- E/S lenta por VDI en HDD (incidente 18, mitigado en §25): los RTO reales pueden superar las estimaciones. Con la caché del anfitrión, un corte de luz puede perder escrituras recientes del NAS.
- Sin medir: ctl01 completo, gw01 real, NAS real y nodo Proxmox.
