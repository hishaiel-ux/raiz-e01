# Proyecto RAÍZ — Integrante 1 (hipervisor e IaC)

Laboratorio de Grupo Litoral Café (caso de la UV, Administración Avanzada de Servicios): infraestructura reconstruible desde código.
Anfitrión Debian 13 + VirtualBox 7.2 (AMD, 15 GiB RAM), con Proxmox 9.3 anidado en dos nodos.
Responde siempre en español, con pasos cortos y concretos.

## Lee primero (no los importes en bloque; ábrelos cuando haga falta)
- `docs/referencia/requisitos.md`: lo que exigen los PDF del proyecto, con página y estado. Consúltalo antes de priorizar.
- `docs/contexto/RAIZ_contexto_compacto_v2.md`: historial técnico (estado, IPs, incidentes). Es historial, NO el estado actual.
- `docs/bitacora/bitacora-01.md`: comandos que ya funcionaron.
- `docs/evidencias/`: RTO de HA y ensayo de reconstrucción.

## Reglas duras
1. **Secretos.** Nunca leer, imprimir ni commitear `~/.raiz_secrets.env`, tokens, contraseñas, llaves privadas ni `cipassword`.
   Para ver una VM: `qm config <id> | grep -v cipassword`. Si una salida trae un secreto, avisa y pide rotarlo.
2. **Confirmación explícita del usuario antes de:** `make up`, `make destroy`, `tofu apply/destroy`, `qm destroy`, `wipefs`,
   `mdadm --create`, `VBoxManage unregistervm`, apagar o reiniciar gw01, NAS, hv01 o hv02, cambiar `/etc/network/interfaces`
   en cualquier VM, y tocar módulos KVM del anfitrión.
3. **Discos del NAS**: identificar por `/dev/disk/by-id/` o número de serie, jamás por letra `sdX` (ya cambió entre reinicios).
   `--assume-clean` solo en discos nuevos y vacíos confirmados.
4. **Anidación AMD (frágil).** No usar CPU `host`, ni `virt-customize` dentro de hv01/hv02. Mantener `kvm64` y cloud-init vendor-data.
   hv01 ya sufrió *Guru Meditation* (`VERR_SVM_UNKNOWN_EXIT`) dos veces, más un reinicio simultáneo de ambos nodos sin causa confirmada.
5. **OpenTofu.** Tras cualquier `-target`, correr `tofu plan` completo. Mantener `lifecycle { ignore_changes = [node_name] }`.
   `make check` debe devolver código 0. Si un plan dice `must be replaced` o `to destroy`, detenerse y consultar.
6. **Git.** Nunca `--no-verify`. Hook local de gitleaks: `git config core.hooksPath .githooks`. Correr `make secrets-scan` antes de empujar.
7. **Honestidad de estado.** Distinguir *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*.
   No afirmar que `make up` reconstruye todo: hoy solo recrea ctl01, ldap01 e idp01 sobre Proxmox ya montado.
8. **Portabilidad.** No fijar `vboxnet0/1`, `enp*` ni `/dev/sd*` en scripts: detectar por MAC, serie o by-id.
9. **RAM.** Antes de arrancar VMs: `free -m`. No habilitar más VMs en `variables.tf` sin revisar el presupuesto de memoria.
   Medido: hv01 con ctl01+ldap01 quedó en ~933 MB disponibles. Revisa hv02 con `free -m` antes de añadir carga.

## Entorno
- Anfitrión: Debian 13, kernel 6.12.x, `kvm`/`kvm_amd` descargados y bloqueados (`/etc/modprobe.d/raiz-no-kvm.conf`).
- Herramientas: VirtualBox 7.2.22, OpenTofu 1.13.10 (`bpg/proxmox` 0.124.0), Git 2.47.3, gitleaks 8.16.0.
- Redes VirtualBox: `vboxnet0` = ADMIN (host 10.10.15.1/24), `vboxnet1` = TRUNK (sin IP en host). Se crean al encender la primera VM; `vboxnet1` puede quedar `DOWN` tras reiniciar (`sudo ip link set vboxnet1 up`).
- VLANs: 1 (sin etiqueta) 10.10.1.0/24, 17 10.10.17.0/24, 33 10.10.33.0/24, 49 10.10.49.0/24; gateway .1 en gw01; gestión 10.10.15.0/24.

| Equipo | IP | Acceso |
|---|---|---|
| gw01 | 10.10.1.1 / .17.1 / .33.1 / .49.1 | `ssh -p 2201 usuario1@127.0.0.1` (reenvío NAT); sin sudo, usar `su -` |
| NAS | 10.10.15.12 y 10.10.17.12 | `ssh usuario1@10.10.15.12`; sudo disponible; root bloqueado (solo llave desde hv01) |
| hv01 | 10.10.15.10 | `ssh root@10.10.15.10`, UI https://10.10.15.10:8006 |
| hv02 | 10.10.15.11 | `ssh root@10.10.15.11` |
| ctl01 (100) | 10.10.1.20 (+10.10.15.20, no alcanzable desde el host) | sin HA |
| ldap01 (101) | 10.10.1.10 | HA |
| idp01 (102) | 10.10.1.11 | HA |

Clúster `raiz-cluster` (2 nodos + QDevice en el NAS, 3 votos). Almacenamiento compartido `nfs-proxmox-shared`. Plantilla Debian 9000.

## Comandos de inventario (solo lectura; úsalos antes de actuar)
- Anfitrión: `VBoxManage list runningvms`, `free -m`, `ip -br a | grep vboxnet`, `lsmod | grep -E 'kvm|vbox'`.
- Proxmox: `pvecm status`, `pvesm status`, `ha-manager status`, `qm list` (en cada nodo).
- NAS: `cat /proc/mdstat`, `findmnt /srv/storage`, `sudo exportfs -v`.
- IaC: `make doctor`, `make check`, `make bootstrap-plan`, `aprovisionamiento/bootstrap/pve/pve.sh comprobar`.
- Servicios en ctl01: `make validar` (correo 13 + monitoreo 15). Acceso: `ssh -J root@10.10.15.10 raizadmin@10.10.15.20`.

## Estado (corte 29-nov-2026, 18:00; detalle en `docs/referencia/requisitos.md` y bitácora §16-§21)
**Validado:** anfitrión, redes, gw01, NAS (RAID1/NFS/qnetd), clúster con QDevice, NFS compartido, plantilla 9000,
`make up/check/destroy` para 100/101/102 (up 11m12s, destroy 10.1 s medido, `make check` = 0), HA con RTO 167 s (1 medición; los PDF no exigen HA).
Bootstrap desatendido de gw01 y NAS en VMs de prueba (`*-test`, ya borradas): 8/8 y 19/19, idempotentes y tras reinicio.
`pve.sh comprobar` = 31 OK contra el clúster real. En ctl01 (contenedores): correo con SPF/DKIM/DMARC (`lab.litoralcafe.mx`, 13/13),
CoreDNS (`lab` e `int.litoralcafe.mx`) y Gatus (15/15; alerta por correo a los 43 s). Remoto Git privado en GitHub. README escrito.
**Hecho sin evidencia de punta a punta:** `make bootstrap` completo desde VirtualBox vacío, pasos de `pve.sh` sobre un Proxmox nuevo, `redes.sh crear`, `hv.sh crear`.
**Pendiente:** Windows Server 2025, LDAP/Keycloak (contenedores en ldap01/idp01), nube y C3 (compañero, Azure),
recurso compartido Linux+Windows con permisos y respaldo restaurado, runbook con RTO, ADR, diagrama, retirar la NAT temporal de hv01/hv02 (`nic3`),
reproducción en otra máquina.
Incidente sin resolver: hv01 y hv02 se reiniciaron a la vez; sin OOM, sin panic y sin suspensión del anfitrión en su diario.

## Prioridad actual
- El objetivo es práctico: que funcione y se reproduzca en otra máquina con VirtualBox. La documentación (ADR, runbook) solo cuando el usuario la pida; el README ya existe porque C1 exige un punto de entrada documentado.
- Tiempo limitado (menos de 10 horas útiles al empezar; ~5 usadas el 29-nov). Evita tareas largas que no pesen en la reproducibilidad.
- RAM muy justa: ctl01 ~516 MB libres con correo, DNS y Gatus; hv01 ~886 MB; hv02 ~1.7 GB. Herramientas ligeras justificadas por RAM son aceptables (ADR).
- Proxmox no se puede instalar con `VBoxManage unattended` (la ISO no es reconocida): sigue manual hasta validar otro método.
- Windows es el trabajo más caro y riesgoso por la RAM: déjalo para el final, como deuda técnica declarada si hace falta.
- Hay otra persona disponible: trabaja en el repositorio y en su propio equipo y cuenta de nube (portal, Azure, LDAP/Keycloak). Nadie más ejecuta `make`, `tofu` ni `qm` en el laboratorio.

## Cómo trabajar
- Un paso por vez. Muestra el comando, di qué hace y qué salida esperas, y compara con lo obtenido antes de seguir.
- Si el laboratorio no coincide con este resumen, confía en lo que midas ahora.
- Salidas largas (planes de OpenTofu, logs): recórtalas con `tail` o `grep` para ahorrar contexto.
- Mantén `docs/bitacora/` al día cuando un paso se valide, y anota cada incidente con causa y solución.
