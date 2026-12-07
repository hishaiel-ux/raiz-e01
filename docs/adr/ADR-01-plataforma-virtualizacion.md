# ADR-01: Plataforma de virtualización del laboratorio

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Plataforma / hipervisor (U6) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

## Contexto
El proyecto exige VMs por sede creadas desde código sobre un hipervisor elegido, con un nodo Debian 13 y uno Windows Server 2025 (P p.4), y la ficha sitúa el hipervisor en `hq-xal-hv01`, tipo 1 a elección (F p.9). Solo hay **un portátil**: Debian 13, CPU AMD de 12 hilos, **15 GiB de RAM** y los discos virtuales en un HDD. El diseño original (2 nodos de 12 GB y anfitrión de 32 GB o más) no cabe.

## Opciones consideradas
1. **VirtualBox en el anfitrión con Proxmox VE 9.3 anidado (2 nodos)** y la infraestructura base (router y NAS) como VMs de VirtualBox.
2. **Solo VirtualBox**: todas las VMs directamente en el anfitrión.
3. **KVM/libvirt en el anfitrión con Proxmox anidado.**
4. **Proxmox instalado directamente en el equipo** (bare metal).

## Criterios
Hipervisor tipo 1 y clúster con HA demostrable · que funcione en el único equipo disponible sin borrar su sistema · RAM · reproducibilidad en otra máquina con VirtualBox · riesgo de inestabilidad.

| Criterio | 1. VBox + PVE anidado | 2. Solo VBox | 3. KVM + PVE anidado | 4. PVE bare metal |
|---|---|---|---|---|
| Tipo 1, clúster, HA | sí (PVE) | no | sí | sí, pero un solo nodo |
| Sin reinstalar el equipo | sí | sí | sí | **no** |
| RAM | justa (diseño reducido) | la mejor | justa | buena |
| Reproducible en otro equipo | sí, con VirtualBox | sí | menos habitual en equipos de estudiantes | no |
| Riesgo | anidación AMD frágil | bajo | KVM del anfitrión choca con VirtualBox | pérdida del sistema actual |

## Decisión
**Opción 1.** VirtualBox 7.2 en el anfitrión. Dentro, `hq-xal-gw01` (router), `ben-coa-nas01` (NAS con RAID1, NFS y QDevice) y dos nodos Proxmox VE 9.3 en clúster `raiz-cluster` con QDevice (3 votos). Las VMs de servicio corren dentro de Proxmox. Se adopta un **diseño reducido**: hv01 y hv02 de 4,5 GB, gw01 de 512 MB y NAS de 1,5 GB.

## Consecuencias aceptadas
- `kvm`/`kvm_amd` quedan descargados y bloqueados en el anfitrión (`VERR_SVM_IN_USE`); no se puede usar KVM local mientras dure el proyecto.
- Anidación AMD frágil: dos *Guru Meditation* con CPU `host` y `virt-customize`. Se usa CPU `kvm64` y cloud-init en lugar de `virt-customize`. Hubo un reinicio simultáneo de ambos nodos sin causa confirmada.
- **Excepción:** idp01 usa el modelo `x86-64-v2-AES` (no `host`), porque la imagen de Keycloak (UBI 9) aborta con `CPU does not support x86-64-v2` sobre `kvm64` (bitácora §30).
- La RAM no alcanza para todas las VMs del diseño, para Windows y para el retorno del HA a la vez. **Windows Server 2025 queda como deuda declarada**: 2560 MB pedidos frente a ~1700 MB libres en hv02 (README §3).
- Proxmox no se instala con `VBoxManage unattended` (ISO no reconocida): es el único paso manual de la construcción.
- E/S lenta por VDI sobre HDD y NFS `sync` (bitácora, incidente 18).
- El NAS es punto único de falla del almacenamiento compartido.

## Fuentes
- Proxmox VE Administration Guide: https://pve.proxmox.com/pve-docs/
- Oracle VM VirtualBox User Manual (virtualización anidada, instalación desatendida): https://www.virtualbox.org/manual/
- Mediciones propias: `docs/bitacora/bitacora-01.md` (§12, incidentes 2 y 18) y `docs/evidencias/ha-rto-1.log` (RTO de HA 167 s).

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
