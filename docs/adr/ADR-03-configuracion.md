# ADR-03: Herramienta de configuración

| Campo | Valor |
|---|---|
| Estado | Aceptada (Linux); Windows pendiente |
| Fecha | 29-11-2026 |
| Capa | Configuración (U8) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

## Contexto
Una vez creadas las VMs hay que configurarlas de forma idempotente: router con VLANs y NAT, NAS con RAID, NFS y SMB, Proxmox (red, clúster, QDevice, almacenamiento, plantilla), correo, DNS, monitoreo y respaldos. El ADR debe decir cómo se configura Windows y Linux, cómo se garantiza la idempotencia y cómo se manejan los secretos (P p.5). Restricciones: poco tiempo, RAM justa y un único anfitrión como nodo de control.

## Opciones consideradas
1. **cloud-init para el primer arranque + scripts Bash idempotentes ejecutados por SSH** desde el anfitrión.
2. **Ansible** (roles y playbooks por SSH).
3. **Salt o Puppet** (agente en cada nodo).
4. **Solo cloud-init.**

## Criterios
Idempotencia comprobable · secretos fuera de Git · dependencias en el nodo de control y en los servidores · soporte de Windows · tiempo disponible.

| Criterio | 1. cloud-init + Bash | 2. Ansible | 3. Salt/Puppet | 4. Solo cloud-init |
|---|---|---|---|---|
| Idempotencia | propia, verificada (`cambios=0`) | nativa en módulos | nativa | solo primer arranque |
| Agentes o dependencias | ninguno (SSH y Bash) | Python en los nodos, Ansible en el control | agente y servidor (RAM) | ninguno |
| Windows | no resuelto | sí (WinRM) | sí | Cloudbase-Init |
| Secretos | generados en el servidor, nunca impresos | Ansible Vault | propios | en la *user-data* |
| Tiempo | bajo (ya probado) | medio (aprender roles) | alto | bajo, insuficiente |

## Decisión
**Opción 1.** cloud-init instala el agente QEMU en el primer arranque (*vendor-data*), sin `virt-customize`, que coincidió con caídas de la anidación. La configuración posterior son scripts Bash que escriben cada archivo **solo si cambia**, cuentan los cambios y se repiten hasta `cambios=0`. Cada componente tiene un `validar` de solo lectura. Contraseñas, clave DKIM y certificados se generan dentro del servidor con permisos 600 y nunca se muestran; los cambios que pueden romper algo exigen `CONFIRMO=1` (y `CONFIRMO_RAID=1` para el RAID).

## Consecuencias aceptadas
- Más código propio que mantener que con Ansible, sin inventario ni roles estándar.
- La idempotencia está **demostrada por componente** (gw01, NAS, correo, monitoreo, SMB: `cambios=0`), pero no en la cadena completa.
- **Windows queda sin herramienta probada**: si se implementa, la opción prevista es Cloudbase-Init y PowerShell DSC (o Ansible por WinRM), en un ADR aparte.
- Las salidas de `VBoxManage unattended` imprimen la contraseña; se filtran con `sed` (bitácora, incidente 10).

## Fuentes
- cloud-init documentation: https://cloudinit.readthedocs.io/
- Ansible documentation: https://docs.ansible.com/
- Salt Project documentation: https://docs.saltproject.io/
- Cloudbase-Init documentation: https://cloudbase-init.readthedocs.io/
- Evidencia propia: `docs/bitacora/bitacora-01.md` §17-§22 (validaciones e idempotencia), incidentes 3 y 10.

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
