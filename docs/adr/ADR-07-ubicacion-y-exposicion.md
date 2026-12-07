# ADR-07: Ubicación de los servicios, exposición a Internet y código de función `gw`

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 07-12-2026 |
| Capa | Transversal: red (U6), servicios (U1, U3, U5, U7) y nombres (F 6.2) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

## Contexto
La ficha fija una ubicación de referencia por servicio y permite otra distribución si se justifica (F p.9, 7.1). También pide no exponer el laboratorio a Internet salvo lo justificado (X5) y registrar los códigos de función nuevos (F 6.2). El laboratorio corre en **un solo anfitrión de 15 GiB**: gw01 (512 MB), NAS (1536 MB) y dos nodos Proxmox de 4608 MB cada uno. Con todo encendido, el anfitrión queda con ~6,8 GB disponibles (medido el 07-12, `free -m`). Dentro de los nodos ya no queda margen: hv01 ~650 MB y hv02 ~1,7 GB libres (medido el 29-11).

## Opciones consideradas
1. **Referencia de la ficha:** una VM por servicio (`mon01`, `ben-coa-mail01`, `ldap01`, `idp01`, `ctl01`, `nube-app01` + `nube-db01`).
2. **Consolidar en contenedores** lo ligero (correo, DNS y monitoreo en ctl01); mantener aparte lo que pide aislamiento o HA (LDAP, identidad, NAS); portal y base en una sola VM de la nube.
3. **Subir RAM a los nodos** para seguir la referencia.

## Criterios
Cabe en 15 GiB · reconstruible con el mismo código · HA donde importa (LDAP e identidad) · costo de la nube dentro del crédito de estudiante · superficie expuesta mínima.

| Criterio | 1. Referencia | 2. Consolidar | 3. Más RAM |
|---|---|---|---|
| RAM de las VMs Linux | 8704 MB declarados en `variables.tf` (ctl01, ldap01, idp01, mon01, mail01, srv01) sobre 9216 MB de nodos: no queda nada para Proxmox | 4096 MB (ctl01, ldap01, idp01), en uso y validado | no hay más RAM física |
| Reconstrucción | igual | igual (`make up` + `make servicios`) | — |
| HA | igual | LDAP e identidad con HA; ctl01 sin HA | — |
| Nube | 2 VMs o PostgreSQL administrado: fuera de lo gratuito | 1 VM B2ats_v2 (750 h gratuitas) | — |

## Decisión
**Opción 2.** Diferencias con la referencia:

| Servicio | Referencia | Aquí | Por qué |
|---|---|---|---|
| Monitoreo | `hq-xal-mon01` | contenedor Gatus en `hq-xal-ctl01` | 7-11 MB frente a 2048 MB de una VM (ADR-06) |
| Correo Linux | `ben-coa-mail01` | contenedor en `hq-xal-ctl01` (VLAN 1) | 1536 MB que no existen; el correo sirve a todas las sedes por gw01 (ADR-04) |
| DNS interno | (no listado) | CoreDNS en `hq-xal-ctl01` | 24 MB medidos |
| Base de trazabilidad | `nube-db01` | contenedor PostgreSQL 17 en `nube-app01` | una sola VM gratuita; respaldo diario a Blob y al NAS (ADR-05, A5 validado) |
| Correo Windows y AD | `ben-cor-mail01`, `ben-cor-dc01` | no desplegados | deuda declarada por RAM (README §3) |

**Exposición a Internet (X5).** El laboratorio no publica ningún puerto. Las redes de VirtualBox son *host-only* y la única salida es la NAT de gw01. Su reenvío SSH (`127.0.0.1:2201`) solo escucha en el anfitrión. Correo, DNS y Gatus escuchan solo en `10.10.1.20`. Keycloak y LDAP solo son alcanzables desde las redes internas del laboratorio (gw01 enruta entre VLAN) y desde el túnel. En la nube solo se publica lo indispensable (NSG):
- 80 y 443 para el portal, que el importador consulta sin sesión;
- UDP 51820 para el túnel WireGuard;
- SSH solo desde `admin_cidr` (/32).

El SSO del portal pasa por el túnel, sin publicar Keycloak (ADR-05, `docs/vpn-nube.md`).

**Código de función nuevo (F 6.2):** `gw`, *puerta de enlace y enrutamiento entre VLAN*, ejemplo `hq-xal-gw01`. La tabla de la ficha no tiene un código para el router de la sede; `srv` (propósito general) ocultaría su función.

## Consecuencias aceptadas
- ctl01 concentra correo, DNS y monitoreo sin HA: si cae, caen los tres, y el monitoreo no puede avisar por correo (bitácora §23). Mitigación: reconstrucción medida (correo 107 s, DNS 23 s, Gatus 20 s; runbook).
- El correo de Coatepec vive en Xalapa: si se cae el enlace entre sedes, Coatepec se queda sin correo. Aquí no aplica, porque las sedes comparten anfitrión.
- La base de la nube no es un servicio administrado: depende de los dos volcados diarios.
- Con 24 GB o más (estimado, sin probar) se volvería a la referencia: basta con `enabled = true` en `variables.tf` y mover los contenedores.

## Fuentes
- Ficha Maestra v2.0: 6.2 (códigos de función), 7.1 (arquitectura de referencia), p. 7 (nube).
- Evidencia propia: `aprovisionamiento/variables.tf`, bitácora §21, §23, §36, §38 y §39; ADR-04, ADR-05 y ADR-06.

*Borrador preparado con asistencia de IA (Claude) a partir del código y la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
