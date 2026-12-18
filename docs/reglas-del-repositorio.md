# Proyecto RAÍZ — Reglas del repositorio (Integrante 1: hipervisor e IaC)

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
   **Excepción aprobada (29-nov-2026):** solo idp01 usa `x86-64-v2-AES` (`cpu_type` en `variables.tf`), porque Keycloak (UBI 9) exige x86-64-v2. Si aparece un *Guru Meditation* en hv02, volver a `kvm64`.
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
- Redes VirtualBox: ADMIN (host 10.10.15.1/24) y TRUNK (sin IP). **Los nombres `vboxnetN` cambian**: hoy ADMIN es `vboxnet2` (16-dic). Detéctala por su IP, nunca por nombre (regla 8). Se crean al encender la primera VM y alguna puede quedar `DOWN` tras reiniciar (`sudo ip link set <red> up`).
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
- Servicios: `make validar` (correo 13 + LDAP 13 + monitoreo 17). Acceso: `ssh -J root@10.10.15.10 raizadmin@10.10.15.20`.

## Estado (corte 29-nov-2026, 21:00; detalle en `docs/referencia/requisitos.md`, `docs/runbook.md` y bitácora §16-§27)
**Validado:** anfitrión, redes, gw01, NAS (RAID1/NFS/qnetd/SMB), clúster con QDevice, NFS compartido, plantilla 9000,
`make up/check/destroy` para 100/101/102 (up 11m12s, destroy 10.1 s, `make check` = 0), HA RTO 167 s (1 medición; los PDF no exigen HA).
Bootstrap desatendido de gw01 y NAS en VMs de prueba (borradas). `pve.sh comprobar` = 31 OK.
ctl01 (Docker): correo SPF/DKIM/DMARC (13/13), CoreDNS, Gatus (20/20 con Keycloak y Grafana, alerta por correo 43 s), respaldo diario al NAS y `restaurar` automático.
ldap01: OpenLDAP con el árbol de la ficha y TLS obligatorio (13/13). NAS: SMB por sede con ACL (11/11). Caché de E/S del anfitrión en el NAS (215×).
RTO medidos: correo 107 s, DNS 23 s, Gatus 20 s, LDAP 37 s, identidad 199 s, restauración 88 s. README, runbook, ADR 01-06 y diagramas escritos.
idp01: Keycloak 26.8 + Grafana con OIDC/LDAP y MFA para TI (`keycloak.sh validar` 8/8, idempotente; SSO y TOTP probados con navegador, bitácora §30 y §32).
**Hecho sin evidencia:** `make bootstrap` completo desde vacío, `pve.sh` sobre Proxmox nuevo.
**Pendiente:** nube y C3 (compañero, Azure), Windows (deuda declarada por RAM), retirar NAT temporal de hv01/hv02 (`nic3`), firmar ADR, reproducción en otra máquina.
Incidente sin resolver: hv01 y hv02 se reiniciaron a la vez; sin OOM, sin panic y sin suspensión del anfitrión en su diario.
**Modo distribuido, en marcha (corte 15-dic-2026, 18:00; detalle en bitácora §43-§45):** arquitectura en `sedes/`
(leer `sedes/LEEME.md`): una sede por equipo (Xalapa = este equipo; Coatepec y Huatusco en Linux; Córdoba en Windows
con dc01), unidas por WireGuard con la VM de Azure como hub. Se activa con `RAIZ_MODO=distribuido` en
`~/.config/raiz/equipo.env` (`sedes/xal/migrar.sh`); sin esa variable todo sigue como el laboratorio de un solo equipo.
- *Validado con evidencia:* Xalapa migrada (NAS en 10.10.1.12, hv02 apagado, idp01 detenida y fuera de HA, ldap01 en
  hv01); la nube recreada con `make nube-up` (Keycloak, portal y Gatus, `/salud` 200) y el portal restaurado;
  las **cuatro** sedes con par en el hub (`make nube-hub`); `enlaces.sh todo` de Xalapa; Coatepec con correo 13/13;
  Córdoba con AD `ad.litoralcafe.mx` / `LITORAL`, verificado desde la nube por LDAP, DNS y los 6 puertos (§45).
- *Validado el 16-dic con las cuatro sedes arriba (§46):* `identidad.sh validar` 8/8 (token de `imendoza` desde el
  LDAP de Xalapa, MFA de `rsolis`, Grafana de Huatusco contra Keycloak); Gatus 20/20; alerta por correo de extremo a
  extremo (Gatus en Azure → Postfix de Coatepec → buzón, `status=sent`).
- *Limitación conocida (§46):* la conmutación de LDAP a la réplica de Huatusco **no es transparente**: con ldap01
  caída solo 57 % de las autenticaciones tuvieron éxito. Decidido documentarla y no tocar la identidad antes de la
  entrega.
- *Ensayo H2 (§47):* Daniel destruyó y reconstruyó mail01 de Coatepec solo con código: `servicios` 191 s,
  `validar` 13/13, repetición idempotente, y contraseñas y clave DKIM conservadas. Destapó 5 defectos (3 de ellos
  introducidos ese mismo día al arreglar el primero); todos corregidos menos uno: `validar` no comprueba los
  servidores DNS secundarios, así que da 13/13 aunque sirvan una clave DKIM vieja.
- *Ensayo H2 en Xalapa (§48, 16-dic):* ctl01 destruida con `tofu destroy -target` y reconstruida solo con código
  (`make up` 236 s, Gatus la detectó en 48 s y resolvió a los 13 min; DNS, portal y cliente de respaldo
  redesplegados; `make check` = No changes, matriz SMB 0 fallos, monitoreo 16/20 con los 4 de Córdoba por equipo
  apagado). Destapó 5 defectos: la IaC llevaba dos días sin poder planificar (idp01 en el estado con hv02 apagado,
  resuelto con `tofu state rm`, que además evita el `apply` que habría borrado su disco) y `portal.sh desplegar lab`
  no funcionaba desde la migración porque apuntaba a idp01. Corregidos ésos y la IP vieja del NAS en el respaldo
  manual. También destapó que el volcado diario del portal **no tenía vuelta**: `restaurar` conserva la base viva y
  `portal-prueba` solo usa un contenedor desechable. Añadida la acción `compartido.sh portal-restaurar`
  (CONFIRMO=1, VOLCADO=...), probada devolviendo el volcado previo al borrado (`lotes=3 eventos=9`).
  **Abiertos:** el respaldo del portal de la nube no se hace (`sin acceso a respaldo@10.20.15.1`) y reconstruir
  la VM sigue sin recuperar los datos (son dos pasos: runbook). *Cerrado el 17-dic:* los scripts de servicios ya
  esperan a cloud-init (`configuracion/esperar-cloudinit.sh`), tras chocar con el candado de dpkg en el ensayo.
- *Pendiente:* SSO y MFA por navegador (hasta ahora por API), las 6 cuentas de Córdoba (necesitan *bind*
  autenticado), `validar` de Huatusco y de Córdoba, apagado y encendido completo de las sedes, y recreación de la
  nube en frío. El `tofu apply` que destruiría idp01 ya no está pendiente: `tofu state rm` lo resolvió sin borrar
  el disco.
- *Defectos abiertos de `sedes/cor`:* la instalación desatendida de Windows se detiene en la selección de disco, y
  tras promover el DC el reinicio previsto no se ejecuta (`guestcontrol` pierde la sesión). Ambos en la bitácora §45.

## Prioridad actual
- El objetivo es práctico: que funcione y se reproduzca en otra máquina con VirtualBox. La documentación (ADR, runbook) solo cuando el usuario la pida; el README ya existe porque C1 exige un punto de entrada documentado.
- Tiempo limitado (menos de 10 horas útiles al empezar; ~5 usadas el 29-nov). Evita tareas largas que no pesen en la reproducibilidad.
- RAM muy justa: ctl01 ~555 MB libres; ldap01 ~730 MB; idp01 ~706 MB con Keycloak+Grafana+PostgreSQL; hv01 ~650 MB; hv02 ~1.7 GB. Herramientas ligeras justificadas por RAM son aceptables (ADR).
- El usuario pidió menos confirmaciones: trabajar por bloques y reportar; confirmar solo la regla 2 y los push.
- Proxmox no se puede instalar con `VBoxManage unattended` (la ISO no es reconocida): sigue manual hasta validar otro método.
- Windows es el trabajo más caro y riesgoso por la RAM: déjalo para el final, como deuda técnica declarada si hace falta.
- Hay otra persona disponible: trabaja en el repositorio y en su propio equipo y cuenta de nube (portal, Azure, LDAP/Keycloak). Nadie más ejecuta `make`, `tofu` ni `qm` en el laboratorio.

## Cómo trabajar
- Trabaja por bloques (escribir, desplegar, validar, documentar, commit local) y reporta al final; muestra lo esencial de cada salida y compáralo con lo esperado.
- Si el laboratorio no coincide con este resumen, confía en lo que midas ahora.
- Salidas largas (planes de OpenTofu, logs): recórtalas con `tail` o `grep` para ahorrar contexto.
- Mantén `docs/bitacora/` al día cuando un paso se valide, y anota cada incidente con causa y solución.
