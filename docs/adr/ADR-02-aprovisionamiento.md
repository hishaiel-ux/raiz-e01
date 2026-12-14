# ADR-02: Herramienta de aprovisionamiento

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Aprovisionamiento (U8) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

## Contexto
Las VMs deben crearse desde código con un punto de entrada único para crear y otro para destruir, sin secretos en el repositorio (P p.4-5). Hay dos niveles: la **Capa 0** (VMs de VirtualBox: router, NAS y nodos Proxmox) y las **VMs de servicio dentro de Proxmox**. El ADR debe decir si la herramienta es declarativa o imperativa, dónde vive el estado y si sirve para el laboratorio y la nube (P p.5).

## Opciones consideradas
1. **OpenTofu + proveedor `bpg/proxmox`** para las VMs de Proxmox, y **scripts Bash con `VBoxManage`** para la Capa 0.
2. **Terraform** (mismo lenguaje HCL) con el mismo proveedor.
3. **Vagrant** para la Capa 0 y scripts para Proxmox.
4. **Pulumi** (lenguaje de programación general).

## Criterios
Declarativo con plan previo (`plan`) · licencia libre · soporte de Proxmox y de la nube · estado cifrado fuera de Git · curva de aprendizaje y tiempo disponible.

| Criterio | 1. OpenTofu + Bash | 2. Terraform | 3. Vagrant | 4. Pulumi |
|---|---|---|---|---|
| Declarativo con plan | sí (Proxmox) | sí | parcial | sí |
| Licencia | MPL-2.0 | BSL 1.1 (desde 2023) | MIT | Apache-2.0 |
| Proxmox y nube | sí (`bpg/proxmox`, proveedores de nube) | sí | no hay nube; Proxmox sin *box* | sí |
| Estado cifrado nativo | sí (`TF_ENCRYPTION`) | no en la versión libre | n/a | con servicio o clave propia |
| Tiempo para el equipo | bajo (HCL conocido) | bajo | medio | alto |

## Decisión
**Opción 1.** OpenTofu 1.13.10 con `bpg/proxmox` 0.124.0 (fijado en `.terraform.lock.hcl`) para ctl01, ldap01 e idp01 a partir de la plantilla 9000. La Capa 0 se crea con scripts Bash idempotentes (`aprovisionamiento/bootstrap/`): `VBoxManage unattended` para Debian y detección de redes, NIC y discos por MAC, serie o by-id. El estado de OpenTofu vive en el anfitrión, cifrado e ignorado por Git. Puntos de entrada: `make bootstrap`, `make up`, `make destroy`.

## Consecuencias aceptadas
- La Capa 0 es imperativa: la idempotencia se garantiza en cada script (`cambios=0` al repetir) y no con un plan.
- Se mantiene `lifecycle { ignore_changes = [node_name] }` para que el HA mueva VMs sin que OpenTofu proponga reemplazarlas.
- `make destroy` solo destruye las VMs de OpenTofu; destruir la Capa 0 no se automatiza a propósito (irreversible).
- El estado local obliga a que solo un equipo aplique cambios (no hay backend remoto).
- La misma herramienta puede servir para la nube con su proveedor (ver ADR-05).

## Fuentes
- OpenTofu documentation (incluye cifrado del estado): https://opentofu.org/docs/
- Proveedor `bpg/proxmox`: https://github.com/bpg/terraform-provider-proxmox
- HashiCorp, cambio de licencia a BSL: https://www.hashicorp.com/blog/hashicorp-adopts-business-source-license
- Vagrant documentation: https://developer.hashicorp.com/vagrant/docs
- Pulumi documentation: https://www.pulumi.com/docs/
- Evidencia propia: `docs/evidencias/reconstruccion-1.md` (`make up` 11 min 12 s; `make check` = 0).

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
