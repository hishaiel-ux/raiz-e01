# Declaración de uso de fuentes e inteligencia artificial (BORRADOR)

> Requisito: entregable 9 (P p.7) y compromisos éticos (P p.9). El uso de IA no declarado anula el criterio afectado (P p.8).
> **Este borrador lo preparó la propia IA a partir del historial del repositorio. Lo revisa, corrige y firma el integrante responsable.** Cada integrante declara su propio uso; esta parte cubre el laboratorio (hipervisor, Capa 0 y servicios).

| Campo | Valor |
|---|---|
| Integrante | Horus Shaiel Hernandez Iriarte - S24013078 (laboratorio: hipervisor, IaC y servicios) |
| Herramientas de IA | Claude (Anthropic) en conversación web para el montaje inicial (27-28/11/2026); **Claude Code** (CLI, modelos Sonnet 5.5 y Opus 5.5) en el anfitrión del laboratorio (29/11/2026) |
| Modo de uso | La IA propuso y escribió código y documentación; ejecutó comandos **en el laboratorio del integrante con su autorización**; el integrante decidió alcance y herramientas, tecleó las contraseñas y confirmó las acciones destructivas o de riesgo |
| Datos compartidos con la IA | Salidas de comandos del laboratorio y los PDF del curso. **No** se compartieron contraseñas, tokens ni llaves privadas (una contraseña desechable apareció una vez en una salida y se cambió; incidente 10) |

## 1. Qué se generó con asistencia de IA y cómo se verificó

| Parte | Ruta | Verificación |
|---|---|---|
| OpenTofu de las VMs y Makefile inicial | `aprovisionamiento/*.tf`, `Makefile` | `tofu plan` = `No changes` (código 0); ensayo `make up`/`destroy` (`docs/evidencias/reconstruccion-1.md`) |
| Bootstrap del router | `aprovisionamiento/bootstrap/gw01/` | VM de prueba aislada: 8/8, idempotente, tras reinicio (bitácora §17) |
| Bootstrap del NAS (RAID1, NFS, qnetd) | `aprovisionamiento/bootstrap/nas01/` | VM de prueba: 19/19, idempotente, tras reinicio; RAID solo tras confirmación (§18) |
| Redes, VMs de Proxmox y orquestador | `aprovisionamiento/bootstrap/{redes.sh,hv/,bootstrap.sh}` | Solo modos de lectura (`detectar`, `plan`); **sin prueba de punta a punta** |
| Configuración de Proxmox | `aprovisionamiento/bootstrap/pve/` | `pve.sh comprobar` contra el clúster real: 31 OK (§19); **sin aplicar sobre nodos nuevos** |
| Correo y DNS en contenedores | `configuracion/correo/`, `contenedores/correo/` | `correo.sh validar` 13/13 con firma DKIM verificada criptográficamente (§20) |
| Monitoreo (Gatus) | `configuracion/monitoreo/`, `contenedores/monitoreo/` | 17/17; alerta por correo medida (43 s) (§21) |
| Samba por sede y respaldos | `configuracion/almacenamiento/`, `nas01/configurar-samba.sh` | Matriz de permisos 11/11; restauración real medida (88 s) (§22, §26) |
| Directorio OpenLDAP con TLS | `configuracion/directorio/` | 13/13, incluido el rechazo de binds en claro (§24, §27) |
| Identidad (Keycloak, Grafana) | `configuracion/identidad/`, `contenedores/identidad/` | **No desplegado ni probado** |
| Ficha *as-built* | `pruebas/as-built.sh` → `docs/as-built.md` | Generada del código y del estado real; revisada sin secretos |
| Documentación | `README.md`, `docs/runbook.md`, `docs/adr/`, `docs/diagramas/`, `docs/referencia/requisitos.md`, `docs/bitacora/` (§16 en adelante) | Cada dato técnico remite a una sección de la bitácora o a una salida medida; los RTO están marcados como medido, estimado o sin medir |

**Verificación general:** `shellcheck` en todos los scripts, Gitleaks en cada commit (hook local) y en el historial completo, scripts `validar` de solo lectura para cada servicio, y pruebas repetidas para comprobar la idempotencia (`cambios=0`, `make check` = 0).

## 2. Errores de la IA detectados y corregidos

Se registran por transparencia (bitácora, tabla de incidentes):
- Pidió pegar una salida que mostraba una contraseña en claro; se cambió la contraseña y se filtró la salida (incidente 10).
- Varios **falsos negativos en sus propias validaciones** (incidentes 14, 16 y 19) y un heredoc mal delimitado (20). En todos se comprobó a mano que el sistema estaba bien antes de corregir la prueba.
- Paquetes omitidos por `--no-install-recommends` (15) y un fallo de ACL en el primer despliegue de Samba (17).

## 3. Fuentes consultadas y componentes de terceros reutilizados

- Documentación oficial citada en cada ADR (`docs/adr/`): Proxmox VE, VirtualBox, OpenTofu, `bpg/proxmox`, cloud-init, Docker Compose, docker-mailserver, CoreDNS, Gatus, Keycloak, OpenLDAP.
- Imágenes y paquetes de terceros, sin modificar: `docker-mailserver` (MIT), `coredns/coredns` (Apache-2.0), `twinproduction/gatus` (Apache-2.0), `quay.io/keycloak/keycloak` (Apache-2.0), `postgres` (PostgreSQL License), `grafana/grafana` (AGPL-3.0), paquetes de Debian 13, imagen *genericcloud* de Debian, Proxmox VE (AGPL-3.0).
- Plantillas de instalación desatendida de VirtualBox (`/usr/share/virtualbox/UnattendedTemplates`), usadas tal cual.

## 4. Firma

Declaro que revisé el contenido generado con IA antes de integrarlo y que las verificaciones descritas se ejecutaron en el laboratorio.

Firma: Horus Shaiel Hernandez Iriarte - S24013078   Fecha: 07-12-2026
