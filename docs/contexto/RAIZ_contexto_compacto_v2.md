# RAÍZ — Contexto técnico compacto para continuidad con IA

**Fuente:** conversación exportada del asistente de IA, PDF de 260 páginas. **Corte:** 29-11-2026, 11:18 a. m.  
**Uso:** memoria operativa para continuar el laboratorio. No sustituye una verificación del estado actual.

## 1. Estado ejecutivo

RAÍZ modela la infraestructura de Grupo Litoral Café (sedes Xalapa, Coatepec, Huatusco y Córdoba). El laboratorio real está montado sobre Debian 13 + VirtualBox 7.2, con dos Proxmox anidados, router Debian, NAS RAID1/NFS/QDevice y un clúster de dos nodos. Se creó una plantilla Debian cloud-init y OpenTofu pudo desplegar tres VMs Linux. Se probó HA una vez: `ldap01` se recuperó en hv02 en **167 s** tras apagar hv01.

**Completado con evidencia en la conversación:**
- Host Debian 13 Trixie, VirtualBox 7.2.22 y nested virtualization AMD funcional después de retirar KVM del host.
- Redes host-only ADMIN/TRUNK y router `hq-xal-gw01` con VLAN 1 sin etiqueta, 17, 33, 49, routing y NAT.
- NAS `ben-coa-nas01` con RAID1 `/dev/md0` `[UU]`, ext4 `RAID_RAIZ`, NFS y `corosync-qnetd`.
- `hq-xal-hv01` y `hq-xal-hv02` con Proxmox VE 9.3; clúster `raiz-cluster`, QDevice y NFS compartido operativo.
- Plantilla Debian 13 cloud-init VMID 9000 y clon de prueba 9901 con IP funcional/QGA.
- OpenTofu 1.13.10 + `bpg/proxmox` 0.124.0: creó `ctl01` (100), `ldap01` (101) e `idp01` (102).
- HA configurada manualmente para VM 101 y 102; quorum sobrevivió caída de hv01.
- Repo Git local `~/raiz-e01`, Gitleaks, hook local, Makefile, plan sin cambios y prueba de `make up` tras destroy.

**No completado:** reconstrucción integral desde VirtualBox vacío; bootstrap de redes/VMs base, gw01, NAS y Proxmox; plantilla Windows 9001 y VMs Windows; tres servicios en contenedores; ocho VMs/servicios finales; validación completa entre VLAN 17/33/49; tres pruebas HA (solo hay una); reproducción en otro equipo y remoto Git confirmado.

**Alcance real de `make up`:** recrea las tres VMs OpenTofu (100/101/102) y registra HA 101/102, pero necesita que ya existan VirtualBox, las VMs base, Proxmox, clúster, QDevice, NFS y plantilla 9000. No levanta RAÍZ desde cero. No afirmar lo contrario.

## 2. Requisitos e interpretación del proyecto

- El objetivo citado en el chat: infraestructura reconstruible desde un entorno vacío mediante un punto de entrada, README para alguien ajeno al equipo (requisitos, variables, creación, destrucción y tiempos), secretos fuera del repo y simulacro de reconstrucción tras destruir un componente.
- El supuesto práctico adoptado fue **Debian + VirtualBox declarados como plataforma anfitriona**, con requisitos y dependencias documentados. No se confirmó con el profesor si el repositorio también debe instalar VirtualBox. No se prometió compatibilidad con cualquier SO/PC.
- “Entorno vacío” no equivale a hardware sin requisitos ni a credenciales gratis: hacen falta CPU con VT-x/AMD-V, RAM, disco, permisos, herramientas/ISOs y credenciales/licencias propias.
- Los contenedores no reemplazan VMs/hipervisor. Se requiere Windows Server 2025 en Córdoba y el NAS debe ejecutar RAID sobre discos virtuales. El requisito de contenedores es al menos tres servicios, dentro de VMs Linux o nube.
- Candidatos propuestos, no desplegados: Keycloak/IDP, OpenLDAP y Zabbix; portal de trazabilidad en nube como contenedor/PaaS.
- Diseño original: 2 nodos Proxmox con 12 GB c/u y host con ≥32 GB. El host real solo tiene 15 GiB, así que se aceptó un **diseño reducido**, que debe documentarse como desviación. Windows y failover completo no caben en la memoria disponible actual.

## 3. Host y herramientas

- OS: Debian 13 Trixie; kernel observado inicialmente `6.12.107+deb13-amd64`; headers posteriores `6.12.118+deb13-amd64`.
- CPU AMD, 12 hilos; `svm` disponible. RAM física: 15 GiB. `/home` en `/dev/sdb8`, 360 GB; 341 GB libres al inicio, ~330 GB tras ISOs. Secure Boot desactivado.
- Git 2.47.3, VirtualBox 7.2.22r175245, OpenTofu 1.13.10, Gitleaks 8.16.0-1+b12.
- Host tenía inicialmente `kvm_amd` y `kvm` cargados, que tomaban AMD-V. `VERR_SVM_IN_USE` se solucionó descargando KVM y bloqueándolo mediante `/etc/modprobe.d/raiz-no-kvm.conf` + regeneración de initramfs. Consecuencia: KVM/QEMU/libvirt del anfitrión queda inutilizable mientras se mantenga el bloqueo.
- `vboxdrv` inicialmente no cargó; se corrigió instalando headers y ejecutando `sudo /sbin/vboxconfig`. Módulos finales: `vboxdrv`, `vboxnetflt`, `vboxnetadp`. `VBoxManage list hostinfo` llegó a reportar nested HW virtualization `yes`.
- Asignación reducida observada: hv01 y hv02 4608 MiB cada uno; gw01 512 MB (1 GB durante instalación); NAS 1536 MB (2 GB durante instalación). No hay margen para reproducir el diseño inicial de 8 VMs + Windows y failover bidireccional.
- Disco: recomendación inicial ≥200 GB libres. Estimación en el chat: ~165–190 GB con `mdadm --assume-clean`, ~225 GB si sincronización RAID inicial escribe ambos VDI de 120 GB; son estimaciones, no mediciones. `/home` tenía espacio suficiente en las salidas guardadas. Los VDI dinámicos no necesariamente reducen su tamaño físico al borrar datos.

## 4. Topología y direccionamiento

**VirtualBox:**
- `vboxnet0` = RAIZ-ADMIN, host `10.10.15.1/24`, sin DHCP.
- `vboxnet1` = RAIZ-TRUNK, sin IP en host, sin DHCP; adaptador Intel PRO/1000/82540EM y promiscuo `allow-all`.
- Se creó `/etc/vbox/networks.conf` con `* 10.10.0.0/16` para permitir ese rango host-only.
- NAT VirtualBox se usó temporalmente para instalación/descargas y luego se debía retirar de NAS/Proxmox.

**VLANs / subredes:**
- Xalapa/VLAN 1 sin etiqueta: `10.10.1.0/24`, gateway `10.10.1.1`.
- Coatepec/VLAN 17: `10.10.17.0/24`, gateway `10.10.17.1`.
- Huatusco/VLAN 33: `10.10.33.0/24`, gateway `10.10.33.1`.
- Córdoba/VLAN 49: `10.10.49.0/24`, gateway `10.10.49.1`.
- Gestión: `10.10.15.0/24`.

**IPs/roles principales:**

| Equipo | IP | Nota |
|---|---|---|
| Host ADMIN | 10.10.15.1 | `vboxnet0` |
| hv01 | 10.10.15.10 | `hq-xal-hv01.int.litoralcafe.mx` |
| hv02 | 10.10.15.11 | `hq-xal-hv02.int.litoralcafe.mx` |
| NAS ADMIN | 10.10.15.12 | `ben-coa-nas01.int.litoralcafe.mx` |
| NAS VLAN17 | 10.10.17.12 | ruta default vía 10.10.17.1 |
| gw01 VLAN1 | 10.10.1.1 | gateway sin etiqueta |
| gw01 VLAN17/33/49 | 10.10.17.1 / .33.1 / .49.1 | subinterfaces 802.1Q |
| ctl01 | 10.10.1.20 | VLAN1; NIC secundaria ADMIN 10.10.15.20, no accesible desde host en prueba |
| ldap01 | 10.10.1.10 | VMID 101 |
| idp01 | 10.10.1.11 | VMID 102 |
| clon prueba | 10.10.1.99 | VMID 9901, posteriormente eliminado según chat |

En Proxmox, `vmbr0` corresponde a ADMIN y lleva IP de gestión; `vmbr1` corresponde a TRUNK, VLAN-aware (`2-4094`) y sin IP. Se quitó el gateway de `vmbr0`; los nodos conservaron NAT temporal durante bootstrap. VLAN 1 circula sin etiqueta y VLAN 17/33/49 etiquetadas.

**No fijar nombres de interfaz/dispositivo a ciegas.** En gw01 se observó `enp0s3`=TRUNK y `enp0s8`=NAT. En NAS `enp0s3`=ADMIN, `enp0s8`=TRUNK y `enp0s9`=NAT temporal. En otro equipo pueden variar. Descubrir por MAC/serial/ID; no asumir `vboxnet0/1`, `enp*` ni `/dev/sdX` universales.

## 5. Componentes construidos

### 5.1 Router `hq-xal-gw01`

Debian 13, 1 vCPU, VDI 10 GB, RAM 512 MB final; se instaló con 1 GB. NIC1 TRUNK (`vboxnet1`, promiscuo), NIC2 NAT. Hostname `hq-xal-gw01`, dominio `int.litoralcafe.mx`. Paquetes `vlan` e `iptables-persistent`; `net.ipv4.ip_forward=1`; MASQUERADE `-s 10.10.0.0/16 -o enp0s8`. IPs `enp0s3=10.10.1.1/24`, `.17=10.10.17.1/24`, `.33=10.10.33.1/24`, `.49=10.10.49.1/24`; NAT por DHCP. Validado: cuatro IPs, ping `1.1.1.1` sin pérdida, regla NAT visible. SSH desde host por reenvío `127.0.0.1:2201`→22.

### 5.2 NAS `ben-coa-nas01`

Debian 13; 2 vCPU; sistema VDI 20 GB + 2 VDI de 120 GB; 1536 MB final. NIC ADMIN, TRUNK y NAT temporal; NAT retirada tras provisionamiento. Paquetes: mdadm 4.4, nfs-kernel-server 2.8.3, corosync-qnetd 3.0.3, vlan 2.0.5.

- RAID1 `/dev/md0`, metadata 1.2, dos discos nuevos de 120 GB y `--assume-clean`; ext4 etiqueta `RAID_RAIZ`, montaje persistente `/srv/storage`; estado `clean`, `[2/2] [UU]`.
- Directorios `/srv/storage/proxmox`, `/srv/storage/sedes`, `/srv/storage/iac-backups` (700).
- NFS exporta `/srv/storage/proxmox` solo a `10.10.15.10` y `.11`, `rw,sync,no_subtree_check,no_root_squash`. `no_root_squash` se usa porque Proxmox root necesita crear objetos; queda restringido por IP, pero es un riesgo que documentar.
- Override systemd `RequiresMountsFor=/srv/storage` para no exportar carpeta vacía si RAID no montó. NFS TCP 2049; qnetd TCP 5403.
- Red final: `10.10.15.12/24` ADMIN, `10.10.17.12/24` en VLAN17 y gateway `10.10.17.1`; sin NAT.
- Root password se bloqueó después del setup de QDevice (`passwd -l root`); la clave pública de hv01 quedó en `/root/.ssh/authorized_keys` para acceso QDevice. Bloquear contraseña no elimina ese acceso por llave.
- **Riesgo de discos:** `/dev/sdX` cambió entre reinicios. No ejecutar `wipefs`/`mdadm --create` por letras supuestas. Usar seriales y `/dev/disk/by-id/`. `--assume-clean` solo en miembros nuevos/vacíos confirmados.

### 5.3 Proxmox y clúster

- VMs VirtualBox hv01/hv02: 4 vCPU, 4608 MiB RAM, disco 32 GB, nested virtualization ON, NIC ADMIN + TRUNK promiscuo + NAT temporal.
- PVE 9.3-1. IPs/FQDN arriba. Nested KVM probado en ambas: `/dev/kvm` presente, `grep -c svm /proc/cpuinfo` dio 4 y VM de prueba KVM arrancó.
- Repos Trixie/PVE 9 no-subscription, `/etc/hosts` completo; paquetes `corosync-qdevice`, `libguestfs-tools`.
- Cluster `raiz-cluster`: `pvecm create` en hv01 y `pvecm add` en hv02.
- QDevice en NAS `10.10.15.12`, instalado con `pvecm qdevice setup`; estado reportado: expected votes 3, total 3, quorum 2, `Quorate Qdevice`. Antes de QDevice eran dos votos/quorum 2.
- NFS storage `nfs-proxmox-shared`, server `10.10.15.12`, export `/srv/storage/proxmox`, contenido `images,iso,vztmpl,backup,snippets`, NFSv4.2. `pvesm status` active en ambos. Se escribió/leyó/borró archivo de prueba desde ambos nodos: storage realmente compartido.
- NAS es SPOF: si falla NAS/RAID, ambos nodos pierden shared storage; RAID1 protege contra fallo de un disco, no caída del NAS, corrupción ni borrado.
- El instalador PVE volvió a arrancar desde ISO hasta expulsarla con `emptydrive`; no era fallo de red.

### 5.4 Plantilla Debian 9000

Imagen `debian-13-genericcloud-amd64-20261123-2671.qcow2`; SHA512 verificado OK. `virt-customize` para instalar QGA se colgó en hv01 y coincidió con caída Guru Meditation; se abandonó por riesgo en nested virtualization. Se importó imagen limpia a NFS y se instaló `qemu-guest-agent` en primer arranque con `snippets/vendor-qga.yaml` (cloud-config `packages: qemu-guest-agent`, luego `systemctl enable --now`). Template: VMID 9000 `tpl-debian13-cloud`, 2 vCPU/2048 MB, VirtIO SCSI, cloud-init, agent enabled, vendor snippet; convertido con `qm template 9000`.

Clon temporal 9901: 1 GB, IP `10.10.1.99/24`, gateway `.1`, DNS 1.1.1.1. Ping desde gw01 3/3; QGA tardó y luego `qm agent 9901 ping` respondió OK. Se registra como eliminado después de validar. El agente se instala en clones con cloud-init y puede tardar minutos; el timeout inicial no implica fallo.

## 6. OpenTofu, Git y Makefile

- Host: OpenTofu 1.13.10; provider `bpg/proxmox` 0.124.0; lockfile `.terraform.lock.hcl` debe versionarse; `tofu init` y `tofu validate` OK. Estado cifrado vía `TF_ENCRYPTION`.
- API: usuario `opentofu@pve`, token `raiz-iac`, rol Administrator en `/`, `privsep=0` (amplio para laboratorio); API `https://10.10.15.10:8006/`. SSH ed25519 al root de hv01 probado.
- Secretos en `~/.raiz_secrets.env` con permisos 600, fuera del repo: endpoint, token, contraseña VM, llave pública y cifrado. Nunca pedir/pegar el archivo, token, contraseñas o clave privada. `PROXMOX_VE_INSECURE=true` se usa por certificado autofirmado, solo laboratorio.
- Un hash `cipassword` se expuso accidentalmente en chat; se rotó `TF_VAR_vm_default_password` y se aplicó cambio in-place a ldap01. No mostrar `qm config` con `cipassword`; filtrar con `grep -v cipassword`.
- Repo local `~/raiz-e01`; directorios para `aprovisionamiento/bootstrap`, `configuracion/{directorio,correo,almacenamiento,monitoreo,portal}`, `contenedores`, `docs/{adr,bitacora,evidencias}`, `pruebas`. `.gitignore`, `.env.example`, bitácora inicial y `.gitkeep` creados. Bitácora no está necesariamente al día.
- VMs de variables: 100 `ctl01` 1 GB (enabled); 101 `ldap01` 1 GB (enabled); 102 `idp01` 2 GB (enabled); 103 `mon01` 2 GB (disabled); 201 mail Linux Coatepec 1.5 GB (disabled); 301 server Huatusco 1 GB (disabled); 401 Windows DC Córdoba 2.5 GB (disabled); 402 Windows mail Córdoba 2.5 GB (disabled). Solo 100/101/102 se desplegaron. 9000 Debian template; 9001 Windows template no existe.
- Las VMs Linux clonan template 9000 desde NFS, VirtIO SCSI, `vmbr1` con VLAN según sede, cloud-init con IP/usuario/password/SSH/DNS y snippet QGA.
- Cambios críticos IaC: CPU `host` causó Guru Meditation, se sustituyó por `kvm64`; `on_boot=false` evita autoarranque; QGA timeout bajó de 10m a 3m por lentitud; `lifecycle.ignore_changes=[node_name]` evita que OpenTofu reemplace ldap01 después de que HA la mueve de nodo.
- Plan: primero `3 to add`; apply creó las tres VMs. `ctl01`, `ldap01`, `idp01` respondieron a ping desde gw01; QGA acabó OK. Después de corregir `ignore_changes`, `make check` devolvió `No changes` y código 0. `-target` se usó solo para recuperación; después hacer plan completo.

**Makefile existente:**
- `doctor`: verifica tofu/gitleaks, secrets file + permisos, ssh-agent/llave, ping a hv01. No comprueba RAM/disco/KVM/ISOs/nested ni crea dependencias.
- `init`: carga secrets y `tofu init`.
- `up`: doctor → init → `tofu apply -auto-approve` → `make ha`.
- `ha`: registra manualmente VM 101/102 con `ha-manager` (IDs fijos; `max_restart=2`, `max_relocate=2`).
- `check`: `tofu plan -detailed-exitcode`.
- `destroy`: elimina recursos HA 101/102 y `tofu destroy` (solo VMs IaC, no template 9000/base infra).
- `secrets-scan`: Gitleaks.

Gitleaks 8.16.0 y hook `.githooks/pre-commit` probados con clave privada ficticia (bloqueó commit); `gitleaks detect` dio `no leaks found`. `git config core.hooksPath .githooks` es local, se debe activar tras clonar. Hook puede omitirse con `--no-verify`.

Commits visibles: `0e23240` gitignore; `9ae877d` estructura/.env/bitácora; `8364164` hook Gitleaks; `1b4e82a` IaC VMs; `2409bcc` CPU kvm64/on_boot/agent; `eb70fdf` evidencia HA 1; `0785202` ignore node_name; `e1d9f8a` Makefile. Repo remoto GitHub/GitLab no confirmado.

**Prueba de reconstrucción parcial:** `make up` reportado 11m12s (apply 11m02s), tres VMs creadas, HA re-registrada; `make check` = `No changes`, código 0. `make destroy` se reportó 10 s, pero el texto original no muestra claramente el tiempo `real`; verificar antes de citar como evidencia firme. El scope es solo 100/101/102.

## 7. Incidentes y decisiones que no se deben perder

1. **KVM vs VirtualBox:** `VERR_SVM_IN_USE`; descargados/bloqueados `kvm_amd`/`kvm`. No usar KVM/libvirt local mientras esté el bloqueo.
2. **Módulos VirtualBox:** `vboxdrv` ausente; corregido con headers + `/sbin/vboxconfig`.
3. **Guru Meditation nested AMD:** `virt-customize` y primer arranque de VM con CPU `host` coincidieron con `VERR_SVM_UNKNOWN_EXIT`/`VCPU Guru Meditation -4060`. No se demostró una sola causa, pero se abandonó `virt-customize` en hv01, se usó cloud-init vendor-data y se cambió CPU a `kvm64`, con mejor estabilidad observada.
4. **Reinicio de ambos nodos posterior:** hv01/hv02 se reiniciaron con ~1 min de diferencia; logs mostraron suspensión/resume/reset y timeouts `pvestatd`, pero no OOM, kernel panic, Oops ni causa confirmada. Incidente sin resolver; no atribuirlo sin evidencia.
5. **QGA lento:** primer arranque/apt puede tardar varios minutos; `QEMU guest agent not running`/timeout no siempre significa VM fallida. Confirmar estado/ping/agente por separado.
6. **Discos NAS:** las letras `/dev/sdX` cambiaron. Nunca automatizar por letras ni borrar sin identificar serial/by-id.
7. **Proxmox installer:** VM reinició ISO mientras seguía montada; expulsarla tras instalación.
8. **ctl01 ADMIN:** hv01 alcanzaba `10.10.15.20`, host no (ARP FAILED); problema no resuelto, se aceptó no bloqueante porque VM accesible por VLAN1.
9. **HA/OpenTofu:** HA movió ldap01 a hv02; plan quería reemplazarla por `node_name`. Se evitó destroy y se añadió `ignore_changes=[node_name]`.
10. **Secreto filtrado:** hash de `cipassword` apareció en salida; contraseña rotada. No exponer salidas completas con hashes/secrets.
11. **`-target`:** uso excepcional; siempre seguir con `tofu plan` completo.

## 8. HA: evidencia disponible

- Recursos HA: `vm:101` y `vm:102`, `max_restart=2`, `max_relocate=2`; 100 no está en HA.
- Se apagó hv01 con `VBoxManage controlvm ... poweroff`, mientras ping continuo desde gw01 vigilaba `10.10.1.10` (ldap01).
- Primer DOWN registrado 05:46:03; primer UP 05:48:50: **RTO 167 s**.
- Secuencia aproximada: hv01 considerado desconocido ~20 s; fencing ~70–130 s; VM 101 inició en hv02 ~142 s; primer ping ~167 s.
- Durante caída quorum siguió `Quorate Qdevice` con hv02 + NAS. VM 101 arrancó desde NFS compartido; QGA respondió. Ambas VMs HA quedaron `started` en hv02 después del evento.
- Solo existe una medición de tres solicitadas. El failback no ocurrió automáticamente; ambas VMs quedaron en hv02 cuando hv01 volvió. La RAM del hv02 con ambas fue ~1837 MB disponibles en una medición. Failover inverso/total no garantizado.

## 9. Automatización y portabilidad

Automatizable en principio: redes/VMs VirtualBox con `VBoxManage`; Debian unattended si se demuestra; configuración gw01/NAS por SSH; bridges/repos/cluster/QDevice/NFS/template después de instalar PVE; VMs internas con OpenTofu. Proxmox unattended no se pudo hacer con VBox unattended. Windows/Cloudbase-Init es la parte más costosa.

- `VBoxManage unattended detect` reconoció Debian 13.8: `OSTypeId=Debian13_64`, `IsInstallSupported=on` (aunque emitió un error de información extendida antes). Proxmox 9.3: `IsInstallSupported=off`.
- Al final del PDF **solo se propuso**, sin resultado, probar VM desechable `prueba-gw`: Debian unattended, 1 vCPU/1 GB/10 GB, NIC NAT inicial, SSH host port 2299; luego NIC1 host-only trunk + NIC2 NAT y comprobar SSH, hostname, `enp0s3`/`enp0s8`, paquetes 250–400. Se advierte que `--package-selection-adjustment` y `--post-install-command` no se verificaron en VirtualBox 7.2. Usar contraseña desechable y borrar la VM. Este es el punto exacto donde termina la conversación.
- Portabilidad pendiente: no fijar nombres `vboxnet*`, `enp*`, `/dev/sd*`, rutas ISO o carpeta VirtualBox; detectar MAC/serial/by-id y parametrizar. Diferenciar `kvm_amd` vs `kvm_intel`; validar nested virtualization en otro equipo. `make doctor` debe ampliar controles de RAM, disco, BIOS/virtualización, KVM, VirtualBox, ISOs y versiones.
- Caso ideal de entrega: anfitrión/plataforma declarados, `.env.example`, secretos externos, `doctor`, un único `up` y `destroy` reproducibles desde VirtualBox sin VMs. Esto aún no existe. Un segundo usuario/máquina puede clonar y ejecutar `doctor`, pero requiere RAM disponible suficiente; con menos puede probar solo bootstrap de gw01.

## 10. Pendientes priorizados

**Antes de modificar o destruir:** tomar inventario actual de VirtualBox/Proxmox (`list vms`, running VMs, snapshots, `pvecm status/nodes`, `pvesm status`, `ha-manager status`, `qm list` en ambos nodos), NAS (`cat /proc/mdstat`, mount `/srv/storage`, `exportfs -v`) y rutas/interfaces. Confirmar estado actual de VMs, NAT temporal, root/password, RAID y backups. No asumir que el laboratorio sigue igual que el 29-11-2026.

1. **Cerrar prueba unattended Debian `prueba-gw`** con contraseña temporal; verificar que el instalador no pide interacción, SSH, interfaces y paquetes; limpiar VM al concluir. No escribir bootstrap de gw/NAS hasta conocer el resultado.
2. **Repetir failover hv01 dos veces** (son necesarias 3 mediciones totales), guardar logs/RTO y comprobar `tofu plan` después de cada movimiento. No prometer failover inverso por límite RAM.
3. **Bootstrap Capa 0:** scripts idempotentes para redes/VMs VirtualBox, gw01 y NAS; identificar discos por by-id y abortar si no son dos discos nuevos de 120 GB. Automatizar configuración de red/NFS/QDevice/cluster/template donde sea viable. La instalación PVE sigue manual hasta validar método unattended.
4. **Completar servicios/requisitos:** Windows Server 2025 template 9001 y al menos DC `ben-cor-dc01`; tres servicios contenedorizados; servicios U1–U7 y VMs restantes conforme a especificación real. Revisar presupuesto RAM antes de habilitarlos.
5. **Mejorar reproducibilidad:** `doctor` real y `make up` que encadene bootstrap + OpenTofu desde entorno anfitrión declarado; `destroy` con alcance claro, seguro y documentado. Probar en segunda máquina y parametrizar hardware/rutas.
6. **Documentación/entrega:** README de requisitos/variables/tiempos/up/destroy; ADR-01 plataforma/virtualización y ADR-02 topología/almacenamiento/HA; inventario `docs/inventario_base.yml`; bitácora actualizada; diagramas IP/VLAN; runbook, as-built, evidencias, declaración IA y secretos escaneados. Carpetas/bitácora existen parcialmente; no está confirmado que todo esté actualizado. El usuario había pedido priorizar laboratorio y dejar documentación final para cuando la solicite.

## 11. Referencia rápida

- **Versiones:** Debian 13 Trixie; VirtualBox 7.2.22r175245; PVE 9.3-1/API 9.3.1; Git 2.47.3; OpenTofu 1.13.10; provider `bpg/proxmox` 0.124.0; Gitleaks 8.16.0-1+b12; mdadm 4.4; nfs-kernel-server 2.8.3; corosync-qnetd 3.0.3.
- **VMID:** 100 ctl01; 101 ldap01; 102 idp01; 103 mon01 planeada; 201 mail Linux Coatepec; 301 srv Linux Huatusco; 401 Windows DC; 402 Windows mail; 9000 Debian template; 9001 Windows template no creada; 9901 clon prueba eliminado; 9999 KVM test temporal.
- **Puertos:** PVE API/UI 8006; SSH gw01 host 2201→22; NAS temporal 2202; unattended test propuesto 2299; NFS 2049; qnetd 5403.
- **Rutas/archivos:** repo `~/raiz-e01`; secretos `~/.raiz_secrets.env` (NO compartir, chmod 600); `/etc/vbox/networks.conf`; `/etc/modprobe.d/raiz-no-kvm.conf`; NAS `/etc/mdadm/mdadm.conf`, `/etc/fstab`, `/etc/exports`, override systemd NFS; NFS snippet `snippets/vendor-qga.yaml`.
- **HA:** cluster `raiz-cluster`; QDevice NAS `10.10.15.12`; expected votes 3, quorum 2; HA IDs 101/102; RTO medido 167 s una vez.

## 12. Reglas para la IA que continúe

1. Tratarlo como historial, no como estado actual. Primero pedir salidas actuales antes de operaciones destructivas.
2. Distinguir siempre **validado**, **hecho sin evidencia**, **propuesto** y **pendiente**.
3. No afirmar que `make up` reconstruye todo; solo se probó para VMs 100/101/102 sobre Proxmox ya operativo.
4. No usar CPU `host` ni `virt-customize` dentro de hv01 sin prueba controlada; la configuración más estable observada fue `kvm64` + cloud-init vendor-data.
5. No asumir nombres de NIC, discos, host-only o rutas; descubrir por MAC/serial/by-id.
6. `--assume-clean` solo en discos nuevos y vacíos. Nunca `wipefs`/crear RAID sin identificar discos.
7. Proteger `~/.raiz_secrets.env`, tokens, contraseñas, claves y `cipassword`.
8. Tras `tofu apply -target`, ejecutar plan completo. Tras HA/failover, verificar que plan no proponga reemplazo; conservar `ignore_changes=[node_name]`.
9. No declarar Windows, tres contenedores, U1–U7, VLANs inter-sede, tres failovers ni reproducibilidad desde otra máquina como terminados.
10. Siguiente paso inmediato: prueba desechable Debian unattended `prueba-gw`, aún sin resultado al cierre de la fuente.
Revisión del resumen
Está bien en general y no contiene secretos. Corregiría cuatro cosas:

make destroy ya está medido: 10.1 s (real 0m10.122s). Quita la nota de "por verificar".
En el incidente de los reinicios de hv01/hv02, añade que el diario del anfitrión no muestra suspensión entre las 05:15 y las 05:30.
En el último journalctl de hv01, el arranque anterior termina con timeouts de guest-ping de la VM 100 y un pvestatd: got timeout a las 05:19. El reinicio llegó a las 05:24, así que parece un cuelgue y no un apagado normal. Tampoco hay OOM ni panic. Añádelo como dato sin conclusión.
Añade las decisiones posteriores a las 11:18: hay otra persona disponible, el foco es práctico, la documentación queda diferida, quedan menos de 10 horas útiles y contrataste una herramienta de IA en terminal.

**Fin del contexto compacto.**
