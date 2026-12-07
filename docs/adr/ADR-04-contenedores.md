# ADR-04: Contenedores

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Contenedores (U6) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
