# Guion del ensayo de reconstrucción y de los videos (E7, G5, T3, C3)

Preparado el 07-12-2026. Los tiempos son **medidos** salvo donde dice *estimado*.

## Qué se va a demostrar y qué no

El PDF pide un video **sin cortes** (acelerado si hace falta) *"desde un entorno vacío hasta el tablero de monitoreo con todos los hosts activos"* (P p.7, E7). Este guion lo cubre así:

| Capa | Qué se graba | Desde vacío | Riesgo para el laboratorio |
|---|---|---|---|
| 0a. Router y NAS | `gw01-test` y `nas01-test`, desatendidos desde la ISO, en una red aislada | **sí** | ninguno (VMs de prueba) |
| 0b. Proxmox | instalación **manual** (se declara); se muestra `pve.sh comprobar` | no | ninguno |
| 1. Servidores y servicios | `make destroy` → `make up` → `make servicios` sobre el clúster real | **sí** (VMs nuevas) | medio: se pierden buzones, TOTP y datos de ctl01 (hay respaldo) |
| 2. Nube | `make nube-destroy` → `make nube-up` | **sí** | bajo: los datos del portal vuelven a la semilla (hay volcados en el NAS y en Blob) |
| 3. Cierre | `make validar` + tablero de Gatus en verde | — | ninguno |

**No se reconstruyen gw01, NAS, hv01 ni hv02 reales**: el NAS sostiene el almacenamiento compartido del clúster y Proxmox se instala a mano. En el video se dice explícitamente (honestidad de estado, regla 7). La Capa 2 genera además la **evidencia de destrucción de la nube (C3)**.

## Antes de grabar (checklist, ~10 min)

- [ ] **Un solo navegador** abierto (incidente 28) y nada pesado en el anfitrión. `free -m`: al menos **3 GB disponibles** con el laboratorio encendido (la Capa 0a añade 2 GB: gw01-test 512 MB + nas01-test 1536 MB).
- [ ] `df -h /srv/raiz-vms`: al menos **15 GB libres** (nas01-test usa discos dinámicos de 10 + 2×2 GB).
- [ ] Laboratorio encendido y sano: `make validar` → `fallos=0` en los 5 validadores; `make check` → 0.
- [ ] Respaldo previo: `ssh -J root@10.10.15.10 raizadmin@10.10.15.20 'sudo raiz-respaldo respaldar'`.
- [ ] La nube encendida (`make nube-estado`) y `az account show` con sesión válida. Si cambiaste de red, actualiza `TF_VAR_admin_cidr` en `~/.raiz_secrets.env` (tu IP pública con `/32`).
- [ ] `ssh-add -l` muestra tu llave (lo exige `make doctor`).
- [ ] Grabación de la terminal con poca RAM: **`asciinema rec ensayo.cast`** (`sudo apt install asciinema`); se acelera al exportar. Para el navegador (tablero, portal, Keycloak), un grabador de pantalla ligero solo en esos tramos (p. ej. *SimpleScreenRecorder*). OBS sirve, pero consume más.
- [ ] Al inicio, en la terminal: `date; git log --oneline -1; free -m` (deja constancia de fecha, versión del código y memoria).

## Capa 0a: router y NAS desde la ISO (VMs de prueba), ~50 min (*estimado*: gw01 ~17 min y NAS ~29 min medidos en HDD; en SSD debería ser menos)

```bash
cd ~/raiz-e01
G=aprovisionamiento/bootstrap/gw01/gw01.sh
N=aprovisionamiento/bootstrap/nas01/nas01.sh
$G crear && $G instalar && $G configurar && $G validar      # gw01-test: router de 4 VLAN con NAT
$N crear && $N instalar && $N configurar && $N validar      # nas01-test: RAID1, NFS, qnetd, SMB; sale a Internet por gw01-test
```
Qué decir: *"Router y NAS se instalan sin intervención desde la ISO de Debian, en una red aislada para no tocar los reales. El validador del NAS comprueba el RAID, NFS y la salida a Internet a través del router de prueba."*
Esperado: `validar` de gw01-test todo OK; nas01-test **19/19 OK** (bitácora §17-§18). Al terminar, bórralas (piden escribir el nombre): `$G borrar; $N borrar`.

## Capa 0b: Proxmox (declarado como manual), ~2 min

```bash
aprovisionamiento/bootstrap/hv/hv.sh datos hq-xal-hv01     # valores de la instalación manual
aprovisionamiento/bootstrap/pve/pve.sh comprobar            # faltan=0: el clúster coincide con el código
```
Qué decir: *"La instalación de Proxmox es el único paso manual: `VBoxManage unattended` no reconoce la ISO de PVE 9.3. La ISO con respuestas (`hv.sh iso`) está preparada, pero sin probar de punta a punta. A partir de aquí, clúster, QDevice, almacenamiento, plantilla y API son `pve.sh`, y `comprobar` demuestra que el clúster real coincide con el código."*

## Capa 1: servidores y servicios desde VMs nuevas, ~25-30 min

```bash
make destroy                      # 36 s medidos; pide confirmación
make up                           # 4 min 55 s medidos: ctl01, ldap01, idp01 + HA
for ip in 10.10.15.20 10.10.1.20 10.10.1.10 10.10.1.11; do ssh-keygen -R $ip; done   # VMs nuevas, llaves de host nuevas
make check                        # código 0: el clúster coincide con el código
CONFIRMO=1 make servicios         # ~20 min con descargas: correo, DNS, LDAP, Keycloak, Grafana, respaldo, monitoreo
                                  #   y re-registra el portal de la nube en el Keycloak nuevo
make validar                      # 65 OK, fallos=0
```
Qué decir: *"Se destruyen los tres servidores y se recrean con OpenTofu; Ansible no hace falta: cada servicio se despliega con su script idempotente. `make validar` prueba correo con SPF/DKIM/DMARC, LDAP con TLS, SSO y MFA, el portal y el monitoreo."*
Consecuencias (dilas): los buzones y la clave DKIM son nuevos; **rsolis vuelve a registrar su TOTP** en el primer inicio de sesión.

## Capa 2: la nube destruida y recreada con código, ~10 min (*estimado*)

```bash
CONFIRMO=1 make nube-destroy      # destruye los 13 recursos y guarda docs/evidencias/nube-destruccion-<fecha>.log (C3)
az resource list -g raiz-e01-nube-rg -o table 2>&1 | head -3   # el grupo ya no existe
CONFIRMO=1 make nube-up           # apply + cloud-init + túnel WireGuard + portal + Gatus (~5 min por partes)
make nube-estado                  # /salud ok, handshake del túnel
```
Qué decir: *"La sede nube se destruye y se vuelve a crear solo con código. La evidencia de destrucción queda en el repositorio. El portal valida el inicio de sesión contra el Keycloak del laboratorio a través del túnel, sin publicarlo en Internet."*
Si la IP pública cambia, no pasa nada: el código la toma de `tofu output`. Si la IP es la misma y SSH rechaza la llave de host: `ssh-keygen -R <ip> -f ~/.ssh/known_hosts_raiz_nube`.

## Capa 3: cierre en verde, ~3 min

```bash
make validar                                  # 65 OK, incluido el portal en la nube
configuracion/monitoreo/monitoreo.sh tablero  # ejecuta el túnel que muestra y abre http://127.0.0.1:8080
```
En el navegador: tablero de Gatus **todo en verde** (21 comprobaciones, incluido `nube-portal`); abre el portal público, consulta un lote sin sesión y entra con imendoza por SSO.
Último comando: `date` (duración total visible).

## Video corto (G5, 3-5 min)

Del mismo material, editado:
1. Portada: equipo, enlace al repositorio y `README.md` en pantalla.
2. `make up` y `make servicios` acelerados, con el tiempo en pantalla.
3. `make nube-up` acelerado.
4. `make validar` (65 OK) y el tablero en verde.
5. El portal en la nube con inicio de sesión por SSO.

## Si algo falla durante la grabación

| Síntoma | Qué hacer |
|---|---|
| Un nodo se reinicia (incidente 29) | No cortes: HA recupera 101/102; `qm start 100` en hv01; repite el paso. Es evidencia válida de HA. |
| `make servicios` falla por una descarga (`ghcr.io`, Docker Hub) | Repite el comando: es idempotente y retoma. |
| `make validar` falla en identidad o portal recién arrancados | Keycloak tarda ~3 min en arrancar: espera y repite. |
| `make nube-up` falla con 403 | Revisa la región (`az policy assignment list`); el código usa `northcentralus`. |
| Memoria baja en el anfitrión | Cierra el navegador hasta la Capa 3. |

## Tiempo total

Unas **1 h 30 min - 2 h** de grabación (*estimado*); acelerado, el video queda en 15-20 min. Tras grabar: anota los tiempos reales en `docs/evidencias/reconstruccion-3.md` y en la bitácora.
