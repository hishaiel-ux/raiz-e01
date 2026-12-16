# Guía para la defensa (35 min, P p.7)

Para preparar la defensa entre los dos integrantes: **cualquiera debe poder explicar cualquier parte del código** (P p.5). Cada respuesta remite al archivo o a la evidencia; si algo no está hecho, se dice así.

## 1. Arquitectura (5 min, público directivo)

1. **Problema:** la infraestructura vivía "en la cabeza de quien la instaló"; el auditor pide reconstruirla desde cero con código, en un tiempo acotado.
2. **Solución en tres planos:** VMs en un clúster Proxmox (laboratorio), servicios en contenedores y portal en la nube.
3. **Un punto de entrada:** `make bootstrap` → (instalar Proxmox, paso manual declarado) → `pve.sh` → `make up` → `make servicios` → `make validar`. Diagrama: `docs/diagramas/arquitectura.md`.
4. **Decisiones clave y su porqué (ADR):** diseño reducido por 15 GiB de RAM (ADR-01); OpenTofu por licencia libre y estado cifrado (ADR-02); scripts idempotentes en vez de Ansible (ADR-03); Gatus en vez de Zabbix por memoria medida (ADR-06).
5. **Lo que no está y por qué:** Windows Server 2025 (RAM), instalación manual de Proxmox. Están declarados, no ocultos.

## 2. Estado del sistema (5 min)

```bash
make estado                                   # todo en una pantalla (~6 s)
configuracion/monitoreo/monitoreo.sh tablero  # tablero: 20 comprobaciones en verde
make validar                                  # correo 13 + LDAP 13 + monitoreo 17
configuracion/almacenamiento/compartido.sh validar   # NAS: permisos por sede 11/11
```

Mostrar: tablero de Gatus, un correo con `DKIM-Signature` válida, RAID `[UU]`, el SSO en Grafana (si Keycloak ya está desplegado) y el portal en la nube (compañero).

## 3. Simulacro de desastre (15 min)

Procedimiento por componente y RTO: **`docs/runbook.md`**. Regla: nada a mano dentro de los servidores; cualquier intervención se declara en voz alta.

**En modo distribuido `make servicios` ya NO sirve como comando universal**: corre tambien `correo.sh` (el correo
vive en Coatepec) y `keycloak.sh` contra idp01, que esta detenida y fuera de HA. Usa el comando por componente.

| Si destruyen… | Se detecta en | Se recupera con | RTO medido |
|---|---|---|---|
| **contenedor DNS de ctl01 (el mas simple: ofrecelo tu)** | Gatus `hq-xal-ctl01-dns` (sondeo 30 s, umbral 2) + correo | `CONFIRMO=1 sedes/xal/enlaces.sh dns-xalapa` | **30 s** (16-dic: rojo 14:41:32, verde 14:42:32) |
| contenedor de correo (mail01, Coatepec) | tablero de Gatus (el correo de alerta no puede salir) | `CONFIRMO=1 sedes/comun/sede.sh coa servicios` | 107 s en el laboratorio de un equipo; 191 s la VM entera (§47) |
| contenedor de Gatus (en la nube) | el tablero no carga | `CONFIRMO=1 sedes/nube/monitoreo.sh desplegar` | 20 s (medido en ctl01, §26) |
| servicio LDAP | Gatus `hq-xal-ldap01-ldaps` | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` | 37 s — **pero** la conmutacion a la replica no es transparente (§46): no lo ofrezcas tu |
| datos de ctl01 | `make validar` | `CONFIRMO=1 compartido.sh restaurar` | 88 s |
| nodo con ldap01/idp01 | Gatus `vm-*` | HA automático | 167 s |
| una VM (100-102) | `make check` (`to add`) | `make up` + `make servicios` | 11 min 12 s (las tres VMs, sin servicios) |

Antes de reconstruir ctl01: `ssh-keygen -R 10.10.15.20` (cambia su llave de host).

## 4. Preguntas individuales probables (10 min)

**Para quien llevó la nube, sobre el laboratorio:**
- *¿Cómo garantizan la idempotencia sin Ansible?* Cada script escribe un archivo solo si cambia, cuenta los cambios y se repite hasta `cambios=0`; `make servicios` dos veces seguidas da 0 (bitácora §28).
- *¿Dónde están los secretos?* Fuera de Git: `~/.raiz_secrets.env` (600) para OpenTofu; contraseñas de buzones, claves DKIM, LDAP y Samba **generadas dentro de cada servidor** (permisos 600). Gitleaks en cada commit y en la CI.
- *¿Por qué el NAS no está en un contenedor?* El proyecto exige RAID sobre discos virtuales (P p.4); se identifican por número de serie, nunca por `sdX` (incidentes 3-4).
- *¿Qué pasa si cae el NAS?* Es punto único de falla: se pierden los discos de las VMs. El quórum se mantiene (2 de 3 votos), pero las VMs no arrancan (runbook §3.8).
- *¿Cómo funciona el MFA?* Keycloak exige registrar TOTP a los miembros de `ti` antes de dejarles entrar (`configuracion/identidad/remoto.sh`, §7).
- *¿Por qué LDAP rechaza binds en claro?* `olcSecurity: ssf=56`: en red exige TLS (StartTLS o LDAPS con la CA del laboratorio) y permite la administración local por `ldapi` (bitácora §27).

**Para quien llevó el laboratorio, sobre la nube (completar con el compañero):**
- *¿Cómo se destruye todo lo de la nube y dónde está la evidencia?* `<COMPLETAR: nube.sh destruir y archivo de evidencia>`
- *¿Cuánto cuesta al mes y en qué región?* `<COMPLETAR desde ADR-05>`
- *¿Cómo se conecta el portal con el laboratorio?* `<COMPLETAR: VPN>`
- *¿Cuál es la capacidad del portal según la prueba de carga?* `<COMPLETAR: umbral de T1/T2>`

**Preguntas incómodas: responder con honestidad**
- *¿Construye todo desde un entorno vacío con un comando?* Casi: Proxmox se instala a mano (VBoxManage no reconoce su ISO); el resto tiene código, y gw01 y NAS se validaron en VMs de prueba. No se probó de punta a punta por la RAM.
- *¿Dónde está Windows?* No cabe en 15 GiB: 2560 MB pedidos frente a ~1700 libres en hv02 (README §3).
- *¿Usaron IA?* Sí, declarado en `docs/declaracion-ia.md`, con lo generado, cómo se verificó y los errores encontrados.
