# RAÍZ distribuido: una sede por equipo, unidas por la nube

**Estado (13-12-2026): propuesto.** Validado en la laptop del responsable (VirtualBox 7.2.22, sede Coatepec de prueba): `precarga` (309 MB, SHA512), `redes`, `crear` (2 VMs listas en menos de 1 min), `configurar` (router en 25 s, `cambios=0` al repetir), `apagar` y `encender` (31 s), que `wg-quick` levanta con un hub ficticio y envía el primer handshake, `servicios` de Coatepec (6 min 16 s la primera vez; correo 13/13), la transferencia de zona `lab.` y el DNS secundario (copia, reintento solo y recuperación a los 4 s cuando vuelve el primario). **Sin probar:** el túnel con el hub real, Huatusco, los enlaces de Xalapa, la nube distribuida y todo Córdoba (los `.ps1` no se han ejecutado nunca). Cada integrante depura su parte en su equipo, como se acordó. El laboratorio de un solo equipo (`make reconstruir`, 64/64) sigue funcionando igual mientras no se defina `RAIZ_MODO=distribuido`.

## Idea

Cada uno de los 4 equipos (16 GB de RAM cada uno) levanta **una sede** de la ficha. Los routers de las sedes abren un túnel WireGuard **de salida** hacia la VM de Azure, que hace de **hub**. El hub tiene un nombre fijo (`raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com`) y reenvía el tráfico entre sedes.

- **No hace falta cable ni que los equipos se vean entre sí.** Cada laptop se conecta por Wi-Fi al hotspot o a cualquier otra red. Funciona aunque el hotspot aísle a los clientes y aunque cambien las IP.
- **Se puede probar desde casa.** Cada integrante arma su sede en su red y se une a las demás por Internet.
- **Ningún equipo es el centro.** Lo que necesitan todos (hub, Keycloak, portal, monitoreo) vive en la nube. Lo compartido entre sedes tiene copia en otra sede (DNS, LDAP, respaldos).

```
            Internet / hotspot 4G
   ┌──────────────┬───────────────┬───────────────┬──────────────┐
   │ Equipo 1     │ Equipo 2      │ Equipo 3      │ Equipo 4     │
   │ Xalapa (hq)  │ Coatepec      │ Huatusco      │ Córdoba (Win)│
   │ gw01 NAS hv01│ gw01 mail01   │ gw01 srv01    │ gw01 dc01    │
   └──────┬───────┴───────┬───────┴───────┬───────┴──────┬───────┘
          └──── WireGuard (UDP 51820, salida) ────────────┘
                              ▼
            Azure nube-app01 (B2als_v2, 2 vCPU / 4 GB)
   hub 10.20.15.1 · Keycloak /sso · portal + PostgreSQL · Gatus · Blob
```

## Qué corre dónde

| Sede (equipo) | /20 (F p.6) | VMs (RAM) | Servicios | Copia en |
|---|---|---|---|---|
| **Xalapa** (responsable, Linux) | 10.10.0.0/20 | gw01 512 · NAS 1536 · hv01 Proxmox 4608 → ctl01, ldap01 | router, NAS (RAID1, SMB), OpenLDAP principal, DNS (copia 3) | LDAP y DNS en Huatusco |
| **Coatepec** (Linux) | 10.10.16.0/20 | gw01 384 · mail01 1536 | correo SPF/DKIM/DMARC, **DNS principal** (zonas `lab.` e `int.`) | buzones en el respaldo, DNS en Huatusco y Xalapa |
| **Huatusco** (Linux) | 10.10.32.0/20 | gw01 384 · srv01 1536 | réplica LDAP, DNS secundario, Grafana (SSO), segunda copia de los respaldos del NAS | es la copia de las demás |
| **Córdoba** (Windows) | 10.10.48.0/20 | gw01 384 · dc01 Windows Server 2025 Core 3072 | Active Directory `ad.litoralcafe.mx` / `LITORAL`, cliente Windows del SMB (A2) | se reconstruye por código |
| **Nube** (Azure) | 10.20.0.0/16 | nube-app01 | hub WireGuard, Keycloak + PostgreSQL, portal + PostgreSQL, Gatus, respaldo a Blob | respaldo al NAS y a Blob |

En cada sede: `.1` es el router, `.10-.49` los servidores y `.254` el anfitrión (red host-only). Sin DHCP de VirtualBox.

**Cambios respecto al laboratorio de un solo equipo**
- Se retiran **hv02 e idp01**. Keycloak pasa a la nube, donde corre en una CPU real y no en TCG anidado (ahí tardaba hasta 45 min). En Xalapa se liberan 4,6 GB. El clúster mantiene el quórum con hv01 y el QDevice (2 de 3 votos). La HA ya tiene evidencia y los PDF no la exigen.
- El **correo y el DNS principal** salen de ctl01 y pasan a Coatepec, como en la ficha (`ben-coa-mail01`).
- **Gatus** pasa a la nube: desde el hub ve las cuatro sedes y detecta la caída de cualquiera.
- El **NAS** pasa de la VLAN 17 (que ahora es de Coatepec) a la VLAN 1 de Xalapa: 10.10.1.12.
- Las **sedes satélite no usan Proxmox ni OpenTofu**. Sus VMs salen de la imagen Debian 13 *generic* con cloud-init y arrancan en 1-2 minutos, sin instalador. Esto queda justificado por tiempo de arranque y portabilidad (ADR pendiente).

## Si se cae un equipo

| Cae | Se pierde | Sigue funcionando |
|---|---|---|
| Xalapa | NAS (SMB) y Proxmox | inicio de sesión (Keycloak usa la réplica LDAP de Huatusco), DNS (Coatepec y Huatusco), correo, portal, monitoreo, AD |
| Coatepec | correo; Gatus registra las caídas pero no puede mandar la alerta por correo | DNS (Huatusco y Xalapa) y todo lo demás |
| Huatusco | réplicas y Grafana | LDAP y DNS principales, todo lo demás |
| Córdoba | Active Directory | todo lo demás |
| Azure | conexión entre sedes, SSO, portal, monitoreo | cada sede sigue sola; al volver, los túneles se reconectan solos (keepalive de 25 s) |

Los routers consultan el DNS en este orden: Coatepec, Huatusco y Xalapa. Si uno falla, pasan al siguiente.

## Orden de arranque

**Una vez, en casa** (aquí se descarga todo lo pesado, así el hotspot no gasta datos):
1. Cada integrante: `git pull` **antes de `crear`** (trae la llave del responsable, que sus VMs autorizan para los enlaces), deja su propia llave en `sedes/llaves/` y sigue su guía en `integrantes/` (`precarga`, `redes`, `crear`, `configurar`). Luego entrega su llave y `sedes/<sede>/wg.pub` por Pull Request.
2. Responsable (Xalapa): `sedes/xal/migrar.sh` y `make nube-up` (crea el hub y agrega los `wg.pub` que ya estén en el repositorio). Después hace commit y push de `sedes/nube/hub.conf`. Si llega un `wg.pub` nuevo: `make nube-hub`.
3. Cada integrante: `git pull` y `configurar` (el túnel sube), luego `servicios`.
4. Responsable: `CONFIRMO=1 sedes/xal/enlaces.sh todo` (réplica LDAP, copia de respaldos, DNS de ctl01 y monitoreo).

**El día de la demo:** las VMs ya existen. Cada uno ejecuta `encender` y su sede queda lista en 1-3 minutos (Windows en unos 3). Los túneles se conectan solos y no hay nada que descargar.

## Datos móviles

En el hotspot solo pasa tráfico entre sedes (LDAP, DNS, monitoreo, correo: unos MB por hora) y el portal. Las imágenes (Debian ~310 MB, Windows ~6 GB, contenedores) se bajan en `precarga` y `servicios`, en casa.

## Supuestos (se depuran en cada equipo)

- VirtualBox ≥ 7.1 (probado: 7.2.22 en Linux). En Linux, `/etc/vbox/networks.conf` con `* 10.10.0.0/16`, y `xorriso` o `genisoimage`.
- La imagen `debian-13-generic` arranca en VirtualBox con virtio y AHCI y toma la semilla NoCloud (etiqueta `cidata`). La ruta de la imagen está en `red.conf` y puede cambiar.
- El cliente OIDC `monitoreo` es público con PKCE: Grafana no necesita secreto (configurable en `identidad/remoto.sh`).
- Keycloak acepta varias URL de LDAP separadas por espacio y pasa a la siguiente si una falla (JNDI).
- Windows: la ISO de evaluación se descarga del enlace de `sede.ps1`. Si falla, se baja a mano del Evaluation Center. Hyper-V debe estar apagado mientras se usa el laboratorio.
- El costo de Azure B2als_v2 es una estimación (≈ USD 0,04 por hora). Se confirma en la factura (E8).

## Deudas declaradas

- Las subredes de usuarios y de gestión solo existen en Xalapa (R3, R4).
- El cliente Linux del SMB es el anfitrión con el gestor de archivos (`smb://10.10.1.12/sedes`, sin instalar nada, por la ruta de `sede.sh ruta`). El cliente Windows es dc01 (`net use`).
- Falta medir los tiempos, actualizar el ADR-07 y el diagrama E2. Se hará cuando funcione.
