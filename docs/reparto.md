# Reparto del trabajo restante (corte 29-nov-2026, 22:40)

Estado detallado de cada requisito: `docs/referencia/requisitos.md` (ID, página del PDF y estado).
Las horas son **estimaciones**, no medidas. Total restante: **~35-50 horas-persona**.

| # | Integrante | Equipo | Bloque | Horas aprox. |
|---|---|---|---|---|
| 1 | Integrante 1 (responsable del laboratorio) | Anfitrión del laboratorio, 15 GiB | Hipervisor, IaC, integración laboratorio↔nube | 8-11 |
| 2 | Integrante 2 | Equipo propio + cuenta Azure | Nube: portal, base de datos, respaldo, destrucción | 12-16 |
| 3 | Integrante 3 | 16 GB de RAM + SSD | Reproducción desde vacío, video, Windows/AD | 10-16 |
| 4 | Integrante 4 | 12 GB de RAM | Pruebas de carga, informe, documentación y defensa | 7-10 |

## Reglas comunes (todos)

1. **Secretos:** nunca commitear contraseñas, tokens, llaves privadas ni `.env`. Activar el hook: `git config core.hooksPath .githooks`
   (requiere `gitleaks`). Antes de abrir un PR: `make secrets-scan`. Nunca `--no-verify`.
2. **Ramas y PR:** rama `i<N>/<tema>` (p. ej. `i3/reproduccion`), PR hacia `main` con la plantilla y **revisión de otro integrante** (G4).
   El historial de Git es evidencia individual: cada quien commitea su propio trabajo.
3. **Honestidad de estado:** en `docs/referencia/requisitos.md` solo se marca `Hecho` con evidencia (salida de comando, captura, tiempo medido).
   Distinguir *validado*, *hecho sin evidencia*, *propuesto* y *pendiente*.
4. **El laboratorio del integrante 1 lo opera solo el integrante 1:** nadie más ejecuta `make`, `tofu` ni `qm` en él.
   Los integrantes 3 y 4 trabajan en **su propia** copia o sin laboratorio.
5. **Portabilidad:** no fijar `vboxnet0/1`, `enp*` ni `/dev/sd*` en scripts; detectar por MAC, serie o `by-id`.
6. **RAM:** antes de encender VMs, `free -m`. La virtualización anidada es frágil: CPU `kvm64` salvo la excepción documentada de idp01 (ADR-01).
7. Bitácora: cada integrante anota en `docs/bitacora/bitacora-0<N>.md` lo validado y cada incidente con causa y solución.

## Dependencias (qué bloquea a qué)

```
Integrante 2: portal HTTPS en Azure ──┬──> Integrante 4: prueba de carga (T1/T2/E5)
                                      ├──> Integrante 1: VPN nube↔lab, SSO del portal, monitoreo de la nube
                                      └──> Integrante 3: video final con todos los hosts (E7, G5)
Integrante 3: reproducción ──> correcciones al README (C1) ──> video (E7)
```
**Prioridad del equipo:** el portal en la nube (integrante 2) es la ruta crítica.

---

## Integrante 1 — laboratorio e integración (8-11 h)

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 1.1 | Login interactivo en Grafana con un usuario LDAP y alta de TOTP de rsolis | S7, X3 | captura + bitácora |
| 1.2 | VMs usan CoreDNS (`10.10.1.20`) en vez de 1.1.1.1; probar tráfico entre sedes | R7, R2 | `dig`/`ping` en bitácora |
| 1.3 | Retirar el NAT temporal (`nic3`) de hv01/hv02 | X5 | `VBoxManage showvminfo` |
| 1.4 | VPN con el integrante 2 (lado nube) usando `docs/vpn-nube.md`; probar ping lab↔nube | S11 | `wg show` + ping |
| 1.5 | Registrar el portal (y Windows, si llega) en Gatus; tablero en verde | S12 | captura del tablero |
| 1.6 | Activar protección de rama en GitHub y ver la CI en verde | G4, H6 | captura de GitHub |
| 1.7 | Revisar PRs de 3 y 4; integrar correcciones del README | G4, C1 | PR aprobados |

## Integrante 2 — nube en Azure (12-16 h)

Ya trabaja en esto. **Novedad:** Keycloak ya está desplegado en el laboratorio (realm `litoralcafe`, cliente OIDC `portal-trazabilidad`);
no hay que montar otro IdP, solo conectar el portal a ese cliente (a través de la VPN).

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 2.1 | Confirmar cuenta (Azure for Students), límite de gasto y alertas de presupuesto | X6 | captura del presupuesto |
| 2.2 | Red `10.20.0.0/16` y recursos con nombre `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` | R1, G6 | `tofu plan` / portal Azure |
| 2.3 | Portal de trazabilidad (web + base de datos) con URL HTTPS, todo con OpenTofu | S10 | URL + `curl -I` |
| 2.4 | Lado nube de la VPN WireGuard (llave pública de gw01 en `docs/bitacora/bitacora-01.md` §29) con el integrante 1 | S11 | `wg show` |
| 2.5 | SSO del portal contra Keycloak (`portal-trazabilidad`) con el integrante 1 | S7 | login con un usuario LDAP |
| 2.6 | Respaldo automático de la base al NAS (vía VPN) y a almacenamiento de objetos | A5 | listado del bucket/contenedor |
| 2.7 | Destruir todo con código y entregar evidencia de destrucción y costos | C3, E8 | salida de `tofu destroy` + factura |
| 2.8 | Completar ADR-05 (nube), su parte del README, declaración de IA y licencias | E3, E1, E9, X7 | PR |

## Integrante 3 — reproducción desde vacío y Windows (16 GB + SSD, 10-16 h)

Objetivo: demostrar que **un tercero** levanta el laboratorio solo con el repositorio (es la condición C1 y el ensayo T3).
Cada vez que el README no baste, **anotar el hueco y corregirlo por PR**: ese es el resultado más valioso.

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 3.1 | Preparar el anfitrión según `README.md` §1 (VirtualBox 7.2, OpenTofu, gitleaks; módulos `kvm` descargados para que VirtualBox use VT-x/AMD-V) | C1 | `make doctor` |
| 3.2 | Crear gw01 y NAS con `make bootstrap` (o los scripts de `aprovisionamiento/bootstrap/`) | C1, S1 | tiempos en bitácora |
| 3.3 | Instalar Proxmox a mano en dos nodos (no hay instalación desatendida) y correr `pve.sh` | C1, H5 | `pve.sh comprobar` |
| 3.4 | `make up`, `make servicios`, `make validar`, `keycloak.sh desplegar/validar` | C1, T3 | salidas y tiempos |
| 3.5 | Grabar el video de construcción desde vacío hasta el tablero (declarar que el SSD acelera los tiempos) | E7, G5 | enlace al video |
| 3.6 | **Solo si sobra RAM** (`free -m`): Windows Server 2025 Core + AD `ad.litoralcafe.mx`, NetBIOS `LITORAL` (`ben-cor-dc01` en `variables.tf`, hoy `enabled = false`; falta la plantilla 9001). Si no cabe, queda como deuda declarada con la medida de RAM | S3, S6, A2 | `free -m` + bitácora |

## Integrante 4 — pruebas, informe y defensa (12 GB, 7-10 h)

No necesita montar el laboratorio.

| Paso | Tarea | Requisitos | Evidencia esperada |
|---|---|---|---|
| 4.1 | Preparar la prueba de carga automatizada (k6, ligero) en `pruebas/carga/`; mientras no exista el portal, ensayarla contra un servicio local de prueba | T1 | script en el repo |
| 4.2 | Correrla contra el portal del integrante 2: línea base, escalones y umbral de capacidad | T1, T2 | resultados en CSV/JSON |
| 4.3 | Informe de rendimiento con gráficas y relación con el monitoreo | T2, E5 | `docs/informe-rendimiento.md` |
| 4.4 | Adaptar `docs/as-built.md` a la plantilla U6 (pedir la plantilla al profesor si no está en el repo) | E4 | PR |
| 4.5 | Revisar los ADR 01-06 (una página, 2+ opciones, criterios, consecuencias, fuentes) y preparar su firma | E3 | PR con observaciones |
| 4.6 | Completar `docs/defensa.md` (incluida la nube) y organizar un ensayo cronometrado de 35 min | E11, E12 | guion final |
| 4.7 | Revisar PRs de los demás (G4) | G4 | PR aprobados |

## Al final (todos)

- Declaración de fuentes e IA individual (E9) y coevaluación confidencial (E10).
- Cada quien debe poder explicar cualquier parte del código (E12): leer los ADR y `docs/runbook.md`.

---

## Paquetes de contexto (para quien usa una IA de chat, sin herramienta en terminal)

Cada integrante sube **un solo archivo** a un chat nuevo: `docs/paquetes/integrante-<N>.md`. Trae las instrucciones para
la IA, los **pasos ordenados con el repositorio**, su parte de este reparto y copias literales de los documentos que
necesita. Primer mensaje sugerido: *«Lee el archivo adjunto completo y empieza por el paso 1 de "Pasos con el
repositorio"»*.

- Los paquetes se generan con `make contexto` (`docs/paquetes/generar.sh`) a partir de los archivos de Git; el texto
  propio de cada uno está en `docs/paquetes/encabezados/`. **No editar los paquetes a mano.**
- Quien cambie un documento incluido o un encabezado ejecuta `make contexto` y commitea los paquetes en el mismo commit.
- Tras cada `git pull`, si su paquete cambió, el integrante lo sube de nuevo a un chat nuevo.

## Prompts para el asistente de IA de cada integrante (con el repositorio abierto en la herramienta)

Solo para herramientas que leen la carpeta clonada (p. ej. una herramienta de IA en terminal). Con un chat, usar el paquete de arriba.

### Integrante 2
```
Soy el integrante 2 del Proyecto RAÍZ (repositorio actual). Lee primero docs/reparto.md (sección "Integrante 2"
y "Reglas comunes"), docs/referencia/requisitos.md, docs/adr/ADR-05-nube.md y docs/vpn-nube.md. Ignora en las reglas del repositorio
las IPs y el anfitrión: describen el laboratorio del integrante 1, que yo no opero; sí aplica su sección "Reglas duras".
Guíame paso a paso por las tareas 2.1 a 2.8, una a la vez: dime qué voy a hacer, el comando, qué salida esperar y
cómo guardar la evidencia. Todo en la nube con OpenTofu, con etiquetas y nombres de G6, cuidando el crédito del trial.
Nunca muestres ni commitees secretos; confirma conmigo antes de crear o destruir recursos que cuesten dinero.
Al terminar cada tarea, actualiza su fila en docs/referencia/requisitos.md solo si hay evidencia y prepara un commit
en la rama i2/<tema>. Responde en español, con pasos cortos.
```

### Integrante 3
```
Soy el integrante 3 del Proyecto RAÍZ (repositorio actual). Mi equipo tiene 16 GB de RAM y SSD. Lee primero
docs/reparto.md (sección "Integrante 3" y "Reglas comunes"), README.md, docs/runbook.md y docs/adr/ADR-01-plataforma-virtualizacion.md.
docs/reglas-del-repositorio.md describe el laboratorio del integrante 1: aplica sus "Reglas duras", pero mide mi equipo en vez de
asumir sus valores (IPs de host, nombres de interfaces, discos, RAM). Mi objetivo es reproducir el laboratorio
desde vacío siguiendo solo el README (tareas 3.1 a 3.6). Guíame un paso a la vez: comando, salida esperada y cómo
medir el tiempo. Antes de cualquier acción destructiva (borrar VMs, discos, wipefs, mdadm --create, tofu destroy)
pide mi confirmación; identifica discos por /dev/disk/by-id, nunca por sdX. Haz `free -m` antes de encender VMs.
Cuando el README no baste, anota el hueco en docs/bitacora/bitacora-03.md y propone la corrección en la rama
i3/reproduccion. Responde en español, con pasos cortos.
```

### Integrante 4
```
Soy el integrante 4 del Proyecto RAÍZ (repositorio actual). Mi equipo tiene 12 GB de RAM y no montaré el
laboratorio. Lee primero docs/reparto.md (sección "Integrante 4" y "Reglas comunes"), docs/referencia/requisitos.md
(filas T1, T2, E3, E4, E5, E11, E12), docs/defensa.md, docs/as-built.md y los ADR de docs/adr/.
Aplica las "Reglas duras" de docs/reglas-del-repositorio.md; sus IPs describen el laboratorio del integrante 1, que yo no opero.
Guíame paso a paso por las tareas 4.1 a 4.7: empieza por la prueba de carga con k6 en pruebas/carga/ (ensayándola
en local mientras el portal no exista), luego el informe con gráficas y después la documentación. Un paso a la vez,
con el comando y la salida esperada. No inventes resultados: toda cifra del informe sale de una medición guardada
en el repositorio. Trabaja en ramas i4/<tema> y no commitees secretos. Responde en español, con pasos cortos.
```

### Integrante 1
```
Lee docs/reglas-del-repositorio.md y docs/reparto.md (sección "Integrante 1"). Guíame por las tareas 1.1 a 1.7 en orden, respetando
las reglas duras y la confirmación antes de las acciones de la regla 2.
```
