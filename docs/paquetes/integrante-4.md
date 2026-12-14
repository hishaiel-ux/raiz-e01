# Paquete de contexto — Integrante 4 (pruebas de carga, informe y defensa, 12 GB)

## Instrucciones para la IA (léelas antes que nada)

Eres el asistente del **integrante 4** del Proyecto RAÍZ (Grupo Litoral Café, UV). Este archivo es **todo lo que
tienes**: reglas, tareas y copias de los documentos que vas a revisar (al final). El integrante tiene el repositorio
clonado; no monta el laboratorio.

- Si te falta un archivo o un dato, **pídelo**. Nunca inventes contenidos ni resultados.
- **Toda cifra del informe sale de una medición guardada en el repositorio** (archivo de resultados de k6). Sin
  medición, se escribe "pendiente".
- Guía **un paso a la vez**, con el comando exacto y la salida esperada.
- **Secretos:** nunca pidas contraseñas ni tokens. No hagas pruebas de carga contra servicios que no son del proyecto.
- Distingue *validado con evidencia*, *hecho sin evidencia*, *propuesto* y *pendiente*. Responde en español, con pasos cortos.

## Pasos con el repositorio (en orden)

1. **Preparar el clon.**
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
   git config core.hooksPath .githooks          # requiere gitleaks
   git switch -c i4/carga
   ```
2. **Instalar k6** (https://grafana.com/docs/k6/latest/set-up/install-k6/) y comprobar con `k6 version`.
3. **Tarea 4.1 — script de carga** en `pruebas/carga/portal.js`. La URL entra por variable (`BASE_URL`), nunca fija.
   Escenarios: línea base (1-5 usuarios), escalones crecientes y umbrales (`p(95)` de latencia y tasa de error).
4. **Ensayo local** mientras no exista el portal: un servidor de prueba en tu equipo (p. ej. `python3 -m http.server 8000`)
   y `k6 run -e BASE_URL=http://127.0.0.1:8000 pruebas/carga/portal.js`. Sirve para validar el script, **no** como resultado.
5. **Tarea 4.2 — medición real** cuando el integrante 2 te pase la URL del portal: acuerda la hora con él (cuesta
   crédito de Azure) y guarda la salida con `--summary-export pruebas/carga/resultados/<fecha>-<escenario>.json`.
6. **Tarea 4.3 — informe** en `docs/informe-rendimiento.md`: gráficas generadas desde esos archivos (guarda el script de
   las gráficas en `pruebas/carga/`), umbral de capacidad y relación con el monitoreo (Gatus/Grafana).
7. **Tarea 4.4 — as-built U6.** Adapta `docs/as-built.md` (copiado abajo) a la plantilla U6. Si no tienes la plantilla,
   pídela al profesor o al grupo. Nota: `docs/as-built.md` se genera con `make as-built`; propón el cambio al generador
   (`pruebas/as-built.sh`) y pide al integrante 1 que lo ejecute.
8. **Tarea 4.5 — ADR.** Revisa ADR-01 a ADR-06 (copiados abajo) con este criterio: una página, contexto, dos o más
   opciones, criterios, decisión, consecuencias y fuentes. Deja tus observaciones en un PR.
9. **Tarea 4.6 — defensa.** Completa `docs/defensa.md` (incluida la parte de la nube con el integrante 2) y organiza un
   ensayo cronometrado de 35 minutos.
10. **Tarea 4.7 — revisión.** Revisa los PR de los demás en GitHub (G4): que no haya secretos, que la evidencia respalde lo
    que se marca como hecho y que el texto se entienda.
11. **Bitácora y commits.** Anota en `docs/bitacora/bitacora-04.md`. Por tarea: `git commit`, `git push -u origin i4/<tema>`
    y PR hacia `main`.
12. **Actualizar el paquete.** Tras cada `git pull`, vuelve a subir `docs/paquetes/integrante-4.md` si cambió.


---

# Tu parte de `docs/reparto.md`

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



---

# ANEXO: `docs/referencia/requisitos.md`

# Requisitos del Proyecto RAÍZ

**Fuentes** (la página es la del PDF):
- **P** = `ProyectoIntegradorFinal_RAIZComoCodigo_ProyectoRAIZ_Estudiante.pdf`
- **F** = `CasoRAIZ_GrupoLitoralCafe_FichaMaestra_v2.pdf`. Si contradice a una actividad, prevalece la ficha (F p.3). Sus convenciones de la sección 6 son obligatorias en el proyecto final (F p.3).

**Estado** al 29-11-2026, 22:40, según `docs/contexto/RAIZ_contexto_compacto_v2.md` y `docs/bitacora/bitacora-01.md` (sección indicada como §). Valores: `Hecho`, `Parcial` o `Pendiente`. Sin evidencia = `Pendiente`. "VM de prueba" significa que se validó en una copia aislada (`*-test`), no sobre la VM real.

## Condiciones de aprobación (sin ellas no se evalúa)

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| C1 | Punto de entrada único y documentado que construye desde un entorno vacío | P p.5 | Parcial: `make bootstrap` + `pve.sh` + `make up` + `make servicios` existen; gw01 y NAS validados en VM de prueba (§17, §18). **Ensayo 2 (07-12):** `make destroy → up → servicios → validar` reconstruyó las 3 VMs y todos los servicios solo con código, 65/65 (`docs/evidencias/reconstruccion-2.md`, §34). Proxmox desatendido en código (`hv.sh iso`), sin probar; sin prueba completa desde VirtualBox vacío |
| C2 | Ninguna contraseña, token o llave privada en el repositorio ni en su historial | P p.5 | Hecho: Gitleaks sin hallazgos en cada commit (repetir antes de entregar) |
| C3 | Destruir con código todos los recursos de nube y entregar evidencia | P p.5 | Parcial: `make nube-destroy` (`nube.sh destruir`) destruye con OpenTofu y guarda la evidencia en `docs/evidencias/nube-destruccion-*.log`; **sin ejecutar** (la nube no se ha desplegado: falta `az login`) (§34) |

## Servicios

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| S1 | VMs de las sedes creadas desde código | P p.4 | Parcial: tres VMs de Xalapa con OpenTofu; gw01 y NAS por script (§17, §18) |
| S2 | Al menos un nodo Debian 13 | P p.4; F p.5 | Hecho |
| S3 | Al menos un nodo Windows Server 2025 en Córdoba | P p.4; F p.4-5 | Pendiente: **deuda declarada por RAM** (2560 MB pedidos frente a ~1700 MB libres en hv02; README §3) |
| S4 | Al menos tres servicios en contenedores | P p.4 | Hecho: correo, DNS y monitoreo en ctl01 (§20, §21) |
| S5 | Directorio LDAP/AD con unidades organizativas por sede (árbol, `uid`, grupos y cuentas temporales de la ficha) | P p.4; F p.7 | Hecho: OpenLDAP en ldap01 con el árbol de la ficha y TLS obligatorio, 13/13 (§24, §27) |
| S6 | Active Directory `ad.litoralcafe.mx`, NetBIOS `LITORAL` | F p.7, p.9 | Pendiente |
| S7 | Proveedor de identidad con SSO al portal y al menos otro servicio; usuario creado por código entra en dos servicios | P p.4 | Parcial: Keycloak 26.8 en idp01 federado con LDAP; Grafana por OIDC con navegador (§30, §32). **Portal [VALIDADO en el laboratorio]:** imendoza (LDAP) entra por SSO al portal de ctl01 y registra un evento, con prueba automática 10/10 (`portal.sh validar lab`, §33). Falta repetirlo en la nube |
| S8 | Realm `litoralcafe`, un cliente OIDC por aplicación | F p.7 | Hecho: realm `litoralcafe` con clientes `portal-trazabilidad`, `tienda`, `webmail`, `monitoreo` y `validacion`, claim `groups` (§30) |
| S9 | Correo con SPF, DKIM y DMARC por código; envío y recepción con DKIM válido | P p.4; F p.7 | Hecho en `lab.litoralcafe.mx`, selector `raiz2026`: 13/13 (§20) |
| S10 | Portal de trazabilidad (web + base de datos) en nube pública, URL con HTTPS | P p.3-4 | Parcial: portal (Flask + PostgreSQL 17 + Caddy HTTPS) en `contenedores/portal`, **validado en ctl01** (10/10, §33). OpenTofu de Azure listo (`aprovisionamiento/nube`, `tofu validate` OK); **falta desplegar** con `make nube-up` (requiere `az login`) |
| S11 | Conexión segura nube-laboratorio (VPN u otra justificada), diagrama y reglas mínimas | P p.4 | Parcial: lado del laboratorio desplegado en gw01 (§29); extremo de Azure **en código** (cloud-init con WireGuard, NSG con UDP 51820 y SSH solo desde `admin_cidr`) y automatizado en `nube.sh vpn`; sin desplegar |
| S12 | Monitoreo que registra automáticamente todos los nodos (incluidos Windows y nube), tablero en verde | P p.4 | Parcial: Gatus 21/21 en verde, incluido `portal-lab` (§33); el portal de la nube se registra solo desde `tofu output` (sin desplegar); falta Windows |
| S13 | Alertas por el correo propio al detener un servicio | P p.4 | Hecho: alerta a los 43 s y aviso de recuperación (§21) |
| S14 | Ubicación de referencia de servicios (`mon01`, `mail01`, `dc01`, `app01`, `db01`, etc.); se puede cambiar si se justifica | F p.9 | Parcial: correo, DNS y monitoreo en ctl01 por RAM (justificar en ADR) |

## Redes / VLANs

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| R1 | Plan sobre `10.10.0.0/16`, un `/20` por sitio y nube en `10.20.0.0/16` | P p.6; F p.4, p.6 | Parcial: nube en código con `10.20.0.0/16` (app `10.20.1.0/24`, datos `10.20.2.0/24`, túnel `10.20.15.0/24`); sin desplegar |
| R2 | Subredes de servidores `.1`, `.17`, `.33`, `.49` | F p.6 | Parcial: gw01 con las cuatro y NAS en la 17 salen a Internet (§18); falta probar tráfico entre sedes |
| R3 | Subredes de usuarios (`.2`, `.18`, `.34`, `.50`) | F p.6 | Hecho: VLAN 2/18/34/50 con puerta `.1` en gw01, 14/14 (§29) |
| R4 | Subredes de gestión (`.15`, `.31`, `.47`, `.63`) y laboratorio IaC `10.10.240.0/20` | F p.6 | Parcial: solo `10.10.15.0/24` |
| R5 | En cada `/24`: `.1` puerta, `.10-.49` servidores fijos, `.100-.250` DHCP | F p.6 | Hecho: puertas `.1`, servidores fijos y DHCP `.100-.250` en las VLAN de usuarios (dnsmasq en gw01, §29); sin cliente de prueba |
| R6 | Nombres `<sitio>-<función><nn>.int.litoralcafe.mx`; registrar códigos nuevos en la ficha | F p.3, p.6 | Parcial: `gw` no está en la tabla de funciones |
| R7 | Zona DNS interna `int.litoralcafe.mx` | F p.6-7 | Parcial: CoreDNS en `10.10.1.20` la sirve (§20); las VMs aún usan 1.1.1.1 |
| R8 | Nombres públicos (`mail`, `tienda`, `trazabilidad`, `sso`) o subdominio `lab.litoralcafe.mx` | F p.7 | Parcial: `mail.lab.litoralcafe.mx` solo en el DNS del laboratorio |

## Almacenamiento

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| A1 | RAID por software sobre discos virtuales; mostrar su estado | P p.4; F p.9 | Hecho: RAID1 `[UU]` en el NAS real y por script en VM de prueba (§18) |
| A2 | Recurso compartido accesible desde un cliente Linux **y** uno Windows | P p.4 | Parcial: SMB `sedes` probado desde ctl01 (Linux) (§22); falta cliente Windows |
| A3 | Cuotas o permisos por área (Calidad y Exportación: solo lectura) | P p.4; F p.7 | Hecho: ACL por sede y calidad solo lectura en evidencias, 11/11 (§22) |
| A4 | Un respaldo restaurado con éxito | P p.4 | Hecho: `/opt/raiz` de ctl01 respaldado en el NAS, SHA256 correcta y 0 diferencias al restaurar (§22) |
| A5 | Respaldo automático de la base de trazabilidad al NAS y a almacenamiento de objetos en la nube | P p.4 | Parcial: **[VALIDADO]** volcado `pg_dump` de la base del portal al NAS (`raiz-respaldo portal`) y restauración en una base temporal (3 lotes, 8 eventos, §33). Copia a Blob Storage con identidad administrada **en código** (`portal-respaldo-objetos.timer`), sin desplegar |

## HA y recuperación

**Ninguno de los dos PDF exige clúster, HA ni un número de failovers.** Lo exigible es recuperar y medir tiempos.

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| H1 | Hipervisor `hq-xal-hv01` (tipo 1, a elección) | F p.9 | Hecho |
| H2 | Reconstruir un componente elegido al azar solo con código y runbook, sin configuración manual | P p.7 | Parcial: runbook escrito; ensayo real del contenedor de correo en 107 s sin pasos manuales (§23); solo la instalación de Proxmox es manual (declarada) |
| H3 | RTO objetivo y medido por componente | P p.7 | Parcial: medidos HA 167 s, `make up` 11m12s, correo 107 s, DNS 23 s, Gatus 20 s, LDAP 37 s, identidad (Keycloak + Grafana) 199 s y restauración de ctl01 88 s (§23, §26, §27, §31); el resto estimado o sin medir en `docs/runbook.md` |
| H4 | Detectar la falla en el monitoreo durante el simulacro | P p.7 | Hecho para servicios con comprobación: alerta en 43 s (§21) |
| H5 | (Opcional) Nube privada, p. ej. Proxmox en clúster, con el mismo código | P p.9 | Parcial: clúster montado a mano; `pve.sh` coincide con él (§19) |
| H6 | (Opcional) Integración continua que valide el código de infraestructura | P p.9 | Parcial: `.github/workflows/validar.yml` (Gitleaks, ShellCheck, OpenTofu del laboratorio y de la nube, sintaxis de Python); pasa en local, falta verlo en GitHub (§29, §34) |

## Automatización / repositorio

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| G1 | Todo en un repositorio Git, un punto de entrada para crear y otro para destruir | P p.4-5 | Parcial: remoto privado en GitHub; `make destroy` solo cubre 100/101/102 |
| G2 | Idempotencia: ejecutar dos veces no produce cambios | P p.4-5 | Hecho para lo desplegado: `make check` = 0 y `make servicios` ×2 con `cambios=0` en todo (§28); la Capa 0 solo en VMs de prueba |
| G3 | Estructura sugerida (`README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/`) | F p.7-8 | Hecho: `README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/` |
| G4 | Ningún cambio a la rama principal sin revisión de otro integrante; el historial es evidencia individual | P p.6 | Parcial: plantilla de PR, `CODEOWNERS` y CI (§29); falta activar la protección de rama en GitHub |
| G5 | H2: el punto de entrada levanta al menos dos sedes y el portal en nube; enlace al repo y video corto | P p.6 | Pendiente |
| G6 | Nombres `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` en nube | F p.7 | Parcial: todos los recursos de Azure llevan nombre `raiz-e01-nube-*` y las cinco etiquetas en código (`main.tf`, `local.etiquetas`); `responsable` es obligatoria (`TF_VAR_responsable`); sin desplegar |

## Seguridad

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| X1 | Secretos fuera del repositorio con un mecanismo definido; `<SECRETO>` en documentos | P p.9; F p.7 | Hecho: archivo externo 600; las contraseñas del correo y la clave DKIM se generan en el servidor |
| X2 | Rotar cualquier credencial expuesta | P p.9 | Hecho: dos casos, `cipassword` y la contraseña de `prueba-gw` (§16) |
| X3 | MFA obligatorio en cuentas administrativas | F p.5, p.7 | Validado: TOTP obligatorio para el grupo `ti`; rsolis dio de alta TOTP y entró a Grafana con código; con solo contraseña no hay token (§30, §32) |
| X4 | Cuentas temporales `tmp-` con expiración (fin de febrero) y cuentas de servicio de solo lectura | F p.7 | Hecho en LDAP: `tmp-cosecha01` con `shadowExpire` al 28-02-2027; `keycloak` y `nas` de solo lectura (§24) |
| X5 | No exponer el laboratorio a internet salvo lo justificado | P p.9 | Parcial: correo, DNS y tablero escuchan solo en `10.10.1.20`; falta justificarlo por escrito |
| X6 | Solo cuentas educativas propias y control del gasto en la nube | P p.4, p.9 | Parcial: B1s dentro de las 750 h gratuitas, alerta de presupuesto opcional (`correo_presupuesto`) y destrucción con evidencia en código (ADR-05); cuenta sin confirmar |
| X7 | Respetar licencias y citar código o plantillas de terceros | P p.9 | Parcial: licencias de imágenes y plantillas citadas en `docs/declaracion-ia.md` §3; falta la parte del compañero |

## Pruebas

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| T1 | Prueba de carga automatizada contra el portal, con línea base | P p.4; F p.9 | Hecho en el laboratorio: `make carga` (`pruebas/carga.sh`, 1-32 usuarios), línea base 92 pet/s con p95 17 ms y techo de ~117 pet/s desde 4 usuarios (§33). Falta repetirlo contra la nube (`make carga DESTINO=nube`) |
| T2 | Informe con gráficas, umbral de capacidad y relación con el monitoreo | P p.4, p.6 | Parcial: `docs/evidencias/carga-lab-20261207-0125/informe.md` con gráficas SVG, umbral (SLO p95 500 ms) y relación con Gatus (3 → 254 ms en el escalón de 32 usuarios); generador y servidor comparten ctl01 (declarado). Falta la versión de la nube |
| T3 | Ensayo de destrucción y reconstrucción con tiempos | P p.6 | Parcial: tres VMs (`make up` 11m12s); gw01 y NAS en VMs de prueba |

## Entregables y defensa

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| E1 | README para un tercero: requisitos, variables, crear, destruir y tiempos | P p.6 | Parcial: `README.md` con requisitos, variables, 7 pasos con tiempos medidos, destrucción y deudas; falta la parte de la nube |
| E2 | Diagrama lógico y de red: sedes, autenticación, respaldos, monitoreo y nube | P p.6 | Parcial: `docs/diagramas/arquitectura.md` (Mermaid) con lo desplegado; identidad y nube como planificado |
| E3 | ADR por capa (mínimo cuatro: aprovisionamiento, configuración, contenedores, nube), una página, firmados, con contexto, dos o más opciones, criterios, decisión, consecuencias y fuentes | P p.5-6 | Parcial: `docs/adr/` ADR-01 a ADR-06; ADR-05 (nube) completo como propuesta implementada en código (07-12); faltan las firmas y medir el costo real |
| E4 | Ficha as-built (plantilla U6) generada o actualizada desde el código | P p.6 | Parcial: `make as-built` genera `docs/as-built.md` (§28); falta adaptarla a la plantilla U6, que no está en el repositorio |
| E5 | Informe de rendimiento (ver T2) | P p.6 | Parcial: ver T2 (informe del laboratorio generado automáticamente) |
| E6 | Runbook por componente: detección, reconstrucción y RTO medido | P p.7 | Parcial: `docs/runbook.md` con 12 componentes; RTO medido en 9 |
| E7 | Video completo de la construcción desde vacío hasta el tablero con todos los hosts activos | P p.7 | Pendiente |
| E8 | Evidencia de costos y destrucción de la nube | P p.7 | Pendiente |
| E9 | Declaración de fuentes e IA, con cómo se verificó el código generado | P p.7, p.9 | Parcial: borrador del laboratorio en `docs/declaracion-ia.md`; falta revisarla, firmarla y la del compañero |
| E10 | Coevaluación individual y confidencial | P p.7 | Pendiente |
| E11 | H1: diagrama, ADR y repositorio inicial (15 min) | P p.6 | Parcial: repositorio, diagrama y ADR existen; falta la presentación |
| E12 | Defensa de 35 min; cualquiera explica cualquier parte del código | P p.5, p.7 | Parcial: guía en `docs/defensa.md`; falta la parte de la nube y ensayarla |

**Rúbrica** (P p.7-8): diseño 20 %, automatización 20 %, integración U1-U7 20 %, rendimiento y simulacro 15 %, documentación 10 %, defensa 15 %. Un secreto expuesto, nube sin destruir o IA no declarada anulan el criterio afectado (P p.8).

## Requisitos de los PDF que no aparecían en el contexto inicial

- **Identidad:** unidades por sede, árbol LDAP y reglas de `uid`; cuentas temporales y de servicio; nombre de dominio y NetBIOS de AD (el controlador sí aparece); SSO en dos servicios; realm y clientes OIDC; MFA (S5-S8, X3, X4).
- **Correo:** SPF, DKIM, DMARC y selector `raiz2026`; nombres DNS públicos (S9, R8). *Atendido en §20.*
- **Almacenamiento:** cliente Linux y Windows, cuotas o permisos por área, restauración y respaldo de la base al NAS y a la nube (A2-A5).
- **Nube:** HTTPS, VPN, reglas de red, nombres y etiquetas, costos, destrucción con evidencia (S11, G6, C3, E8).
- **Monitoreo y rendimiento:** registro automático, tablero, alertas por correo, prueba de carga e informe (S12, S13, H4, T1, T2). *Monitoreo atendido en §21.*
- **Redes:** subredes de usuarios y gestión de otras sedes, red de laboratorio IaC, rangos DHCP (R3-R5).
- **Proceso y entrega:** revisión entre integrantes, roles por sede, hitos H1-H3, video, coevaluación, mínimo de cuatro ADR con su estructura, reglas de la defensa, rúbrica (G4, G5, E3, E7, E10-E12).
- **Seguridad y ética:** no exponer el laboratorio, cuentas educativas, citar terceros (X5-X7).

## Observaciones

- El índice de P (p.2) anuncia la sección 12, «Guía para el docente», en una página 10; el PDF tiene 9 páginas.
- La tabla de roles (P p.5-6) reparte el trabajo entre 4 integrantes. En la práctica el trabajo lo llevan dos personas: el responsable del laboratorio y un compañero (nube y contenedores de identidad).
- Decisiones justificadas por RAM que deben ir a los ADR: Gatus en lugar de Zabbix; correo, DNS y monitoreo en ctl01 en lugar de `mon01` y `mail01`.


---

# ANEXO: `docs/adr/ADR-01-plataforma-virtualizacion.md`

# ADR-01: Plataforma de virtualización del laboratorio

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Plataforma / hipervisor (U6) |
| Responsable y firma | ______________________ |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-02-aprovisionamiento.md`

# ADR-02: Herramienta de aprovisionamiento

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Aprovisionamiento (U8) |
| Responsable y firma | ______________________ |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-03-configuracion.md`

# ADR-03: Herramienta de configuración

| Campo | Valor |
|---|---|
| Estado | Aceptada (Linux); Windows pendiente |
| Fecha | 29-11-2026 |
| Capa | Configuración (U8) |
| Responsable y firma | ______________________ |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-04-contenedores.md`

# ADR-04: Contenedores

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Contenedores (U6) |
| Responsable y firma | ______________________ |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/adr/ADR-05-nube.md`

# ADR-05: Proveedor y forma del despliegue en la nube pública

| Campo | Valor |
|---|---|
| Estado | **Propuesta implementada en código** (`aprovisionamiento/nube`, `tofu validate` OK). Falta desplegarla en la suscripción real, medir el costo y firmar |
| Fecha | 07-12-2026 (borrador inicial del 29-11-2026) |
| Capa | Nube pública (U7) |
| Responsable y firma | ______________________ |

## Contexto
El portal de trazabilidad de lotes (web y base de datos) debe estar en una nube pública, con URL HTTPS, conectado de forma segura con el laboratorio y con respaldo de la base al NAS y a almacenamiento de objetos (P p.4). Todos los recursos de nube se destruyen con el propio código al cierre y se entrega evidencia (C3, P p.5). La ficha fija nombres `raiz-<equipo>-<sitio>-<recurso>` y cinco etiquetas obligatorias (F p.7). El laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. El presupuesto es una cuenta educativa con crédito limitado.

## Opciones consideradas
1. **Azure for Students, una VM B1s con contenedores** (Caddy + portal + PostgreSQL) y Blob Storage.
2. **Azure for Students, PaaS:** App Service o Container Apps y PostgreSQL Flexible Server administrado.
3. **AWS Academy:** sesiones de laboratorio temporales con credenciales que caducan.

## Criterios (P p.5)
| Criterio | 1. VM B1s + contenedores | 2. PaaS administrado | 3. AWS Academy |
|---|---|---|---|
| Costo | La B1s Linux tiene 750 h gratis dentro de Azure for Students; el resto (IP pública Standard, disco de 30 GB y Blob) va contra el crédito de 100 USD. **Por medir** con `nube.sh estado` y el portal de costos | Base administrada y plan de App Service fuera de la capa gratuita: consumo continuo del crédito | Crédito del curso; las sesiones caducan y obligan a recrear |
| VPN sitio-a-nube | WireGuard en la propia VM: gw01 inicia el túnel desde detrás de NAT (UDP 51820) | Requiere VPN Gateway (costo por hora alto) o una VM extra | Similar a 2 |
| Mismo código que el laboratorio | El mismo compose y `portal.sh` despliegan la copia de contingencia en ctl01 | Configuración distinta en cada lado | Credenciales temporales: difícil de automatizar |
| Soporte en OpenTofu | `hashicorp/azurerm` 4.x | Igual | `hashicorp/aws` |
| Dependencia del proveedor | Baja: Debian, Docker y WireGuard, portables a cualquier VM | Alta: servicios propios de Azure | Media |
| Riesgo | Una sola VM: si cae, cae el portal (se mitiga con la copia en ctl01 y el RTO por código) | Menor (servicio administrado) | Expiración de sesión durante la defensa |

## Decisión
**Opción 1.** Una VM `raiz-e01-nube-app01` (Debian 13, B1s) en `southcentralus`, una variable que se cambia si la política de la suscripción de estudiante no permite esa región. Sobre ella:
- `nube-app01`: portal en contenedor detrás de Caddy, con certificado de Let's Encrypt para `raiz-e01-trazabilidad.<región>.cloudapp.azure.com`;
- `nube-db01`: PostgreSQL 17 en contenedor;
- WireGuard `10.20.15.1` ↔ gw01 `10.20.15.2`.

Hay una cuenta de almacenamiento con el contenedor `respaldos`, retención de 30 días y acceso solo con la identidad administrada de la VM, sin llaves. El NSG tiene tres reglas: 80 y 443 a Internet, UDP 51820 a Internet y SSH solo desde `admin_cidr`.

El **SSO** usa el Keycloak del laboratorio, que **no se publica en Internet**. El portal valida el `id_token` a través del túnel, y el formulario de login solo es alcanzable desde la red del laboratorio o la VPN. La consulta pública de lotes, la que usa el importador, no necesita sesión.

## Consecuencias
- Un solo comando crea todo (`make nube-up`: OpenTofu, cloud-init, túnel, portal y monitoreo) y otro lo destruye y guarda la evidencia (`make nube-destroy` → `docs/evidencias/nube-destruccion-*.log`).
- PostgreSQL en contenedor no es un servicio administrado: el respaldo depende del volcado diario a Blob (`portal-respaldo-objetos.timer`) y del volcado por la VPN al NAS (`raiz-respaldo portal`, desde ctl01, con una llave limitada a `portal-volcado`).
- La copia de contingencia del portal en ctl01 (`make portal`) responde al escenario "nos cierran la cuenta de la nube" (P p.2).
- Si la VM se destruye en el simulacro, el RTO incluye la emisión del certificado y la descarga de imágenes: **por medir**.
- Las credenciales de Azure (`az login` o `ARM_*`) y `TF_ENCRYPTION` van fuera del repositorio.

## Fuentes
- Azure for Students (100 USD de crédito y servicios gratuitos, incluida la B1s Linux de 750 h): https://azure.microsoft.com/free/students/ y https://azureforeducation.microsoft.com/Student (consultado el 07-12-2026). Las páginas difieren en si las 750 h son permanentes o duran 12 meses: verificarlo en la suscripción.
- Aviso de Microsoft Learn: cambiar de tamaño antes de agotar las 750 h empieza a cobrar: https://learn.microsoft.com/en-us/answers/questions/1024119/azure-student-subscription-question
- Proveedor `azurerm`: https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs
- Caddy, HTTPS automático: https://caddyserver.com/docs/automatic-https

*Redactado con asistencia de IA (Claude); revisado y firmado por: ______.*


---

# ANEXO: `docs/adr/ADR-06-monitoreo.md`

# ADR-06: Plataforma de monitoreo

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Monitoreo (U1); servicio en contenedor (ADR-04) |
| Responsable y firma | ______________________ |

## Contexto
Se pide una plataforma de monitoreo ("Zabbix u otra") que registre automáticamente todos los nodos, incluidos Windows y la nube, con un tablero en verde y alertas por el correo propio al detener un servicio (P p.4). La ficha sugiere `hq-xal-mon01`, de 2 GB (F p.9), pero hv02 solo tiene unos 1,7 GB libres y hv01 menos de 900 MB. La única VM con margen es ctl01 (1 GB, ~550 MB libres con correo y DNS).

## Opciones consideradas
1. **Gatus** (binario Go en contenedor, configuración YAML).
2. **Zabbix** (servidor, base de datos y frontend web; agentes opcionales).
3. **Uptime Kuma** (aplicación Node.js con interfaz web).
4. **Prometheus + Alertmanager** (+ Grafana para tableros).

## Criterios
Cabe en ~500 MB junto al correo · configuración como código, generable desde el inventario · alertas por correo SMTP propio · tablero · métricas de recursos (deseable).

| Criterio | 1. Gatus | 2. Zabbix | 3. Uptime Kuma | 4. Prometheus |
|---|---|---|---|---|
| Memoria | **7-11 MB medidos** | servidor + BD + web; no cabe (estimado, sin medir) | baja-media (sin medir) | media, más con Grafana |
| Configuración como código | YAML completo | plantillas y API | sobre todo por la interfaz | YAML |
| Alerta por correo | sí | sí | sí | con Alertmanager |
| Tablero | sí | sí | sí | con Grafana |
| Métricas de CPU/RAM | **no** | sí (agentes) | no | sí (exporters) |

## Decisión
**Gatus `v5.38.0`** en ctl01. Su configuración se **genera** desde `configuracion/monitoreo/inventario.tsv` más todas las VMs con `enabled = true` en `aprovisionamiento/variables.tf`: una VM habilitada en OpenTofu queda monitorizada en el siguiente despliegue (registro automático). La nube se añade con `NUBE_URL`. Las alertas salen por SMTP autenticado a `rsolis@lab.litoralcafe.mx` tras 2 fallos, con aviso de recuperación. El profesor acepta herramientas alternativas justificadas; la justificación aquí es la RAM medida.

## Consecuencias aceptadas
- Solo disponibilidad (ping, puerto, DNS, HTTPS): **sin métricas de CPU y RAM**, que la U2 querría para correlacionar con la prueba de carga. Si se necesita, se añadiría un exporter ligero.
- Comparte ctl01 con el correo: no avisa si cae ctl01, ni por correo si cae el propio correo (medido, bitácora §23). Falta una segunda vía de alerta fuera de ctl01.
- Windows se registrará solo al habilitar su VM en `variables.tf`; hoy no existe.
- Evidencia: 15/15 en verde y alerta recibida 43 s después de detener el DNS (bitácora §21).

## Fuentes
- Gatus: https://github.com/TwiN/gatus
- Requisitos de Zabbix: https://www.zabbix.com/documentation/current/en/manual/installation/requirements
- Uptime Kuma: https://github.com/louislam/uptime-kuma
- Prometheus documentation: https://prometheus.io/docs/
- Evidencia propia: bitácora §21 y §23.

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: ______.*


---

# ANEXO: `docs/as-built.md`

# Ficha técnica *as-built*: Proyecto RAÍZ

Generada por `pruebas/as-built.sh` el 07-12-2026 02:17 a partir del código del repositorio (commit `5e0b803`) y del estado real del laboratorio. **No editar a mano:** vuelve a ejecutar el script.

## 1. Anfitrión

| Dato | Valor |
|---|---|
| Sistema | Debian GNU/Linux 13 (trixie), kernel 6.12.118+deb13-amd64 |
| CPU / RAM | 12 hilos / 15397 MB |
| VirtualBox | 7.2.22r175245 |
| OpenTofu | v1.13.10 |
| Disco de las VMs | /dev/sda8, 248G libres de 360G |

## 2. Capa 0: VMs de VirtualBox (código: `aprovisionamiento/bootstrap/`)

| VM | Rol | vCPU | RAM (MB) | Anidación | Estado | Creación |
|---|---|---|---|---|---|---|
| hq-xal-gw01 | router | 1 | 512 | off | running | `gw01/gw01.sh` |
| ben-coa-nas01 | NAS (RAID1, NFS, SMB, qnetd) | 2 | 1536 | off | running | `nas01/nas01.sh` |
| hq-xal-hv01 | nodo Proxmox | 4 | 4608 | on | running | `hv/hv.sh + instalación manual` |
| hq-xal-hv02 | nodo Proxmox | 4 | 4608 | on | running | `hv/hv.sh + instalación manual` |

## 3. Proxmox

| Dato | Valor |
|---|---|
| Versión | 9.3.1 |
| Clúster | raiz-cluster, 3 votos, Quorate Qdevice  |
| Almacenamiento compartido | nfs-proxmox-shared (nfs, active) |
| HA | 2 recursos: vm:101 en hq-xal-hv01 (started); vm:102 en hq-xal-hv02 (started) |
| Plantilla 9000 | cores: 2 memory: 2048 name: tpl-debian13-cloud  |

## 4. VMs de servicio (código: `aprovisionamiento/variables.tf`, OpenTofu)

| VM | VMID | Nodo actual | vCPU | RAM (MB) | VLAN / IP | Habilitada | Estado |
|---|---|---|---|---|---|---|---|
| hq-xal-ctl01 | 100 | hq-xal-hv01 | 2 | 1024 | 1 / 10.10.1.20/24 | true | running |
| hq-xal-ldap01 | 101 | hq-xal-hv01 | 2 | 1024 | 1 / 10.10.1.10/24 | true | running |
| hq-xal-idp01 | 102 | hq-xal-hv02 | 2 | 2048 | 1 / 10.10.1.11/24 | true | running |
| hq-xal-mon01 | 103 | — | 2 | 2048 | 1 / 10.10.1.12/24 | false | no creada |
| ben-coa-mail01 | 201 | — | 2 | 1536 | 17 / 10.10.17.10/24 | false | no creada |
| ben-hua-srv01 | 301 | — | 2 | 1024 | 33 / 10.10.33.10/24 | false | no creada |
| ben-cor-dc01 | 401 | — | 2 | 2560 | 49 / 10.10.49.10/24 | false | no creada |
| ben-cor-mail01 | 402 | — | 2 | 2560 | 49 / 10.10.49.11/24 | false | no creada |

## 5. Servicios

| Servicio | Host | Componente y versión | Código | Validación |
|---|---|---|---|---|
| Correo (SPF, DKIM `raiz2026`, DMARC) | ctl01 | `ghcr.io/docker-mailserver/docker-mailserver:15` | `configuracion/correo/`, `contenedores/correo/` | `correo.sh validar` |
| DNS (`lab` e `int.litoralcafe.mx`) | ctl01 | `coredns/coredns:1.12.1` | idem | idem |
| Monitoreo (21 comprobaciones) | ctl01 | `twinproduction/gatus:v5.38.0` | `configuracion/monitoreo/` | `monitoreo.sh validar` |
| Directorio LDAP (TLS obligatorio) | ldap01 | slapd 2.6.10+dfsg-1 | `configuracion/directorio/` | `ldap.sh validar` |
| Recurso compartido SMB por sede | NAS | samba 2:4.22.11+dfsg-0+deb13u1 | `configuracion/almacenamiento/` | `compartido.sh validar` |
| Respaldo diario de ctl01 | ctl01 → NAS | `raiz-respaldo.timer`: Tue 2026-12-08 02:38:13 UTC | idem | `compartido.sh respaldo` |
| RAID1 | NAS | md0 : active raid1 sdc[1] sdb[0] 125762560 blocks super 1.2 [2/2] [UU]  | `nas01/configurar-nas.sh` | `nas01.sh validar` |
| Identidad (Keycloak, realm `litoralcafe`) | idp01 | `quay.io/keycloak/keycloak:26.8.2` + `postgres:17-alpine` | `configuracion/identidad/`, `contenedores/identidad/` | `keycloak.sh validar` |
| Grafana (OIDC contra Keycloak) | idp01 | `grafana/grafana:13.3.2` | idem | idem |

## 6. Redes

| Red | Interfaz del anfitrión | Rango | Puerta |
|---|---|---|---|
| ADMIN (gestión) | vboxnet0 | 10.10.15.0/24 | sin puerta |
| TRUNK (VLAN 1, 17, 33, 49) | vboxnet1 | 10.10.1/17/33/49.0/24 | gw01 .1 |

## 7. Deudas declaradas

Instalación manual de Proxmox · Windows Server 2025 no desplegado (RAM) · NAT temporal en hv01/hv02 · monitoreo y correo en el mismo ctl01 · NAS punto único de falla. Detalle: `docs/referencia/requisitos.md` y `docs/runbook.md`.


---

# ANEXO: `docs/defensa.md`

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

| Si destruyen… | Se detecta en | Se recupera con | RTO medido |
|---|---|---|---|
| contenedor de correo | tablero de Gatus (el correo de alerta no puede salir) | `CONFIRMO=1 make servicios` | 107 s |
| contenedor DNS | correo de alerta + tablero | `CONFIRMO=1 make servicios` | 23 s |
| contenedor de Gatus | el tablero no carga | `CONFIRMO=1 make servicios` | 20 s |
| servicio LDAP | Gatus `hq-xal-ldap01-ldap` | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` | 37 s |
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


---

# ANEXO: `docs/runbook.md`

# Runbook de recuperación: Proyecto RAÍZ

Para el simulacro del auditor (P p.7): **detectar** la falla, **reconstruir solo con código y este runbook**, y comparar el tiempo real con el **RTO**.

**Regla:** nada se configura a mano dentro de los servidores. Todo paso manual se **declara en voz alta** como deuda técnica. Los marcados **[MANUAL]** abajo ya son deudas conocidas.

**Cómo leer el RTO:**
- **medido:** cronometrado en este laboratorio, con su sección de la bitácora (§).
- **estimado:** suma de tiempos medidos de sus pasos, sin probar de punta a punta.
- **sin medir:** no hay datos suficientes. No prometerlo en la defensa.

El almacenamiento es lento (VDI sobre HDD, incidente 18). Desde §25 el NAS usa la caché de E/S del anfitrión (215× más rápido en el NAS, 7,5× en ctl01), pero instalar paquetes en las VMs sigue tardando minutos.

---

## 0. Antes de empezar (siempre)

```bash
cd ~/raiz-e01
make doctor                     # herramientas, secretos, llave en ssh-agent, hv01 responde
free -m                         # el anfitrión necesita RAM libre para lo que se vaya a crear
VBoxManage list runningvms      # gw01, NAS, hv01 y hv02 deben aparecer
```

**Mientras se cronometra:** anotar la hora de la falla, la de detección y la de servicio restablecido. `RTO real = restablecido − falla`.

## 1. Tabla rápida

| Componente | Cómo se detecta | Reconstrucción | RTO |
|---|---|---|---|
| Contenedor `mail` | **tablero o API de Gatus** (`correo-*`): la alerta por correo **no puede salir** porque usa ese mismo servidor | `CONFIRMO=1 make servicios` | **medido 107 s** (detección 10 s, reconstrucción 35 s, arranque y validación 62 s; §23) |
| Contenedor `dns` | correo de Gatus (`dns-lab`) | `CONFIRMO=1 make servicios` | **medido 23 s** (§26); alerta por correo medida en 43 s (§21) |
| Contenedor `gatus` | el tablero no carga; `docker ps` en ctl01 | `CONFIRMO=1 make servicios` | **medido 20 s** (§26) |
| VM `ldap01` o `idp01` (caída del nodo) | Gatus `vm-hq-xal-*`; `ha-manager status` | **automática por HA** | **medido 167 s** (`docs/evidencias/ha-rto-1.log`) |
| VM 100/101/102 destruida | Gatus `vm-*`; `make check` muestra `to add` | `make up` y después §3.3 si es ctl01 | **medido** las tres VMs con todos sus servicios: up 4 min 55 s + servicios 19 min 54 s + validar 11 s, unos **25 min** sin incidentes (`docs/evidencias/reconstruccion-2.md`) |
| Directorio LDAP (ldap01) | Gatus `hq-xal-ldap01-ldap(s)`; `ldap.sh validar` | `CONFIRMO=1 configuracion/directorio/ldap.sh desplegar` (si se recreó la VM: `make up` antes) | **medido 37 s** con `slapd` detenido (detección 31 s + recuperación 6 s, §27); VM recreada: sin medir |
| Identidad: Keycloak o Grafana (idp01) | correo de Gatus (`identidad/idp01-*`); `keycloak.sh validar` | `CONFIRMO=1 make servicios` (o solo `keycloak.sh desplegar`) | **medido 199 s** con los contenedores borrados (detección 22 s, reconstrucción 139 s, validación 38 s; §31) |
| Recurso SMB / permisos | `compartido.sh validar` falla | `CONFIRMO=1 compartido.sh desplegar` | sin medir (~1 min si no instala paquetes) |
| Datos de ctl01 (`/opt/raiz`) | `make validar` falla | `CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar` (§3.6) | **medido 88 s** hasta `make validar` = 0 (§26) |
| Router `gw01` | Gatus `hq-xal-gw01`; VLANs sin salida | §3.7 | estimado ~25 min (instalación medida ~17 min, §17) |
| NAS | Gatus `ben-coa-nas01*`; `pvesm status` inactivo; VMs congeladas | §3.8 **(pérdida de datos)** | sin medir (instalación medida ~29 min, §18, más la Capa 1 completa) |
| Nodo Proxmox | Gatus `hq-xal-hv0*`; `pvecm status` | §3.9 **[MANUAL]** | sin medir |
| Portal en ctl01 (contingencia) | Gatus `portal-lab` | `CONFIRMO=1 make portal` | **medido 58 s** con app y caddy borrados (detección 23 s; `docs/evidencias/rto-portal-1.log`) |
| Portal en la nube | Gatus `nube-portal` (se registra solo desde `tofu output`) | §3.11: `CONFIRMO=1 make nube-up` | sin medir (no desplegado) |

---

## 2. Detección

1. **Tablero:** `configuracion/monitoreo/monitoreo.sh tablero`, después abrir `http://127.0.0.1:8080`.
2. **Correo de alerta** en el buzón `rsolis@lab.litoralcafe.mx`, con asunto `<grupo>/<comprobación>: Alert triggered`. Llega tras 2 fallos seguidos (~1 min).
3. **Desde la consola, sin depender del monitoreo:**
   ```bash
   configuracion/monitoreo/monitoreo.sh validar        # qué comprobación falla
   make validar                                        # correo 13 + LDAP 13 + identidad 8 + monitoreo 20
   make check                                          # OpenTofu: si falta una VM, código 2 y "to add"
   aprovisionamiento/bootstrap/pve/pve.sh comprobar    # Proxmox: red, clúster, NFS, plantilla, API
   ```

**Punto ciego:** Gatus, el correo y el DNS viven en ctl01. **Si cae ctl01 no llega ninguna alerta**; se detecta con `make check`, en la interfaz de Proxmox o por SSH.

---

## 3. Procedimientos

### 3.1 Contenedor de correo, DNS o monitoreo detenido o borrado

```bash
CONFIRMO=1 make servicios      # vuelve a crear lo que falte; no regenera claves ni contraseñas
make validar                   # esperado: fallos=0 en correo, LDAP, identidad y monitoreo
```

Medido con `docker rm -f raiz-correo-mail-1` (§23): Gatus marca `correo-*` en rojo a los 10 s, `make servicios` recrea el contenedor en 35 s y `make validar` vuelve a 0 fallos 62 s después. **RTO 107 s.** En esa prueba Gatus intentó enviar la alerta y falló (`connection refused` al 587): para el contenedor de correo, la detección es el tablero.

Si solo está detenido, `docker compose up -d` (lo hace `make servicios`) lo arranca sin perder datos. Los buzones, la clave DKIM y las contraseñas están en `/opt/raiz/correo` de ctl01, fuera de los contenedores.

### 3.2 Caída de un nodo con VMs en HA (ldap01, idp01)

No hay que hacer nada: el HA de Proxmox las arranca en el otro nodo (QDevice mantiene el quórum).

```bash
ssh root@10.10.15.10 ha-manager status     # o 10.10.15.11 si cayó hv01
make check                                  # debe seguir en "No changes" (ignore_changes = [node_name])
```

Limitación: ctl01 (100) **no está en HA**. El retorno al nodo original no es automático y la RAM no alcanza para todo en un solo nodo.

### 3.3 VM creada por OpenTofu destruida (100, 101 o 102)

```bash
make check                     # ver qué falta ("to add"); si dice "must be replaced" o "to destroy", PARAR y revisar
make up                        # recrea solo lo que falta y vuelve a registrar el HA
make check                     # esperado: código 0
```

**Si la VM era ctl01 (100)**, además:

```bash
ssh-keygen -R 10.10.15.20      # la VM nueva tiene otra llave de host; sin esto los scripts fallan
CONFIRMO=1 make servicios      # Docker, correo, DNS y monitoreo
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # smbclient, credenciales y respaldo diario
make validar
```

Consecuencias que hay que **declarar**: se generan una **clave DKIM nueva** (el DNS del laboratorio se actualiza solo) y **contraseñas de buzón nuevas**. Los correos anteriores se pierden, salvo que se restaure el respaldo (§3.6). El primer despliegue de servicios tardó más de 10 min (descarga de imágenes, sin medir con precisión).

### 3.4 Recurso compartido SMB o permisos alterados

```bash
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar   # vuelve a aplicar usuarios, ACL y smb.conf
configuracion/almacenamiento/compartido.sh validar                # esperado: 11/11
```

Los archivos de usuarios no se borran. Si alguien borró datos de `sedes`, no hay respaldo de ese recurso todavía (deuda).

### 3.5 Monitoreo con comprobaciones de más o de menos

El inventario es código: `configuracion/monitoreo/inventario.tsv` más las VMs con `enabled = true` en `aprovisionamiento/variables.tf`.

```bash
CONFIRMO=1 configuracion/monitoreo/monitoreo.sh desplegar
configuracion/monitoreo/monitoreo.sh validar
```

### 3.6 Restaurar el respaldo de ctl01

El temporizador `raiz-respaldo.timer` respalda `/opt/raiz` (correo, DNS, monitoreo, claves y contraseñas) cada día a las 02:30 en `//10.10.17.12/respaldos/ctl01` y conserva 7 copias.

```bash
configuracion/almacenamiento/compartido.sh respaldo                 # prueba: respalda, descarga, verifica SHA256 y compara
CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar     # restauración real del último respaldo
RESPALDO=ctl01-raiz-AAAAMMDD-HHMMSS.tar.gz CONFIRMO=1 configuracion/almacenamiento/compartido.sh restaurar   # uno concreto
make validar
```

`restaurar` verifica el SHA256 **antes** de tocar nada, detiene monitoreo y correo, mueve la versión actual a `/opt/raiz.antes-<fecha>`, extrae el respaldo y vuelve a arrancar. **Medido: 88 s** hasta `make validar` = 0, sin pasos manuales (§26). Los correos recibidos después del respaldo quedan en la copia `.antes-`.

### 3.7 Router gw01 destruido

```bash
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh crear   # pide contraseña
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh instalar
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh configurar
VM=hq-xal-gw01 TRUNK=hostonly:vboxnet1 SSH_PORT=2201 aprovisionamiento/bootstrap/gw01/gw01.sh validar     # 8/8
```

El nombre del TRUNK se toma de `aprovisionamiento/bootstrap/redes.sh detectar` (hoy `vboxnet1`). Antes de `crear` hay que liberar el nombre: si la VM vieja sigue registrada, `crear` se niega. **Validado solo en `gw01-test`** (§17), no sobre la red real. Mientras no haya gw01, las VMs pierden Internet y el enrutamiento entre VLAN, aunque el NFS (red de gestión) sigue funcionando.

### 3.8 NAS destruido (punto único de falla)

**Peor caso.** Se pierden los discos de todas las VMs (están en el NFS), los respaldos de ctl01 y el recurso `sedes`. RAID1 protege contra la falla de un disco, no contra la pérdida del NAS.

Orden de recuperación:

```bash
VM=ben-coa-nas01 ADMIN=hostonly:vboxnet0 TRUNK=hostonly:vboxnet1 SSH_PORT=2202 SYS_GB=20 RAID_GB=120 \
  aprovisionamiento/bootstrap/nas01/nas01.sh crear          # y luego: instalar, CONFIRMO_RAID=1 configurar, validar
CONFIRMO=1 configuracion/almacenamiento/compartido.sh desplegar
aprovisionamiento/bootstrap/pve/pve.sh qdevice --simular    # y después con CONFIRMO=1
aprovisionamiento/bootstrap/pve/pve.sh almacenamiento --simular
aprovisionamiento/bootstrap/pve/pve.sh plantilla --simular  # la 9000 vivía en el NFS: hay que recrearla
make up && CONFIRMO=1 make servicios && make validar
```

**Sin medir.** Las piezas se validaron por separado (§18, §19, §22). Mientras falte el NAS, el clúster conserva el quórum (2 nodos de 3 votos), pero ninguna VM puede arrancar.

### 3.9 Nodo Proxmox destruido [MANUAL]

1. En el nodo que sobrevive, sacar el nodo muerto del clúster: `pvecm delnode <nombre>`. **Sin esto no se puede volver a unir con el mismo nombre (sin probar).**
2. `aprovisionamiento/bootstrap/hv/hv.sh crear <vm>`, instalar Proxmox a mano con `hv.sh datos <vm>`, `hv.sh expulsar <vm>` y `ssh-copy-id root@<ip>`. **[MANUAL: deuda declarada]**
3. `pve.sh nodo <vm>`, `pve.sh cluster`, `pve.sh qdevice` (cada uno con `--simular` primero y después `CONFIRMO=1`).
4. `pve.sh comprobar` (esperado `faltan=0`) y `make check`.

**Sin medir.** Unir un nodo nuevo con `pvecm add --use_ssh` desde el script no se ha probado (§19).

---

### 3.10 Keycloak o Grafana caídos o borrados (idp01)

```bash
CONFIRMO=1 configuracion/identidad/keycloak.sh desplegar   # recrea contenedores; realm, LDAP y clientes idempotentes
configuracion/identidad/keycloak.sh validar                # esperado: 8 OK, fallos=0
```

Los datos (realm en PostgreSQL y Grafana) viven en `/opt/raiz/identidad` de idp01, fuera de los contenedores. Si se perdió
la VM, `make up` primero (idp01 está en HA y suele volver sola, §3.2). Simulacro repetible: `CONFIRMO=1 pruebas/rto-identidad.sh`
(medido 199 s; Keycloak tarda ~2 min en arrancar por la CPU `x86-64-v2-AES` anidada). Si el despliegue para en
"idp01 solo tiene N MB disponibles", revisar `free -m` en idp01: el mínimo exigido en el primer despliegue es 1300 MB.

### 3.11 Portal de trazabilidad en la nube destruido o caído

**Detección:** Gatus marca `nube-portal` en rojo y envía un correo.

```bash
make nube-estado                       # ¿queda VM? /salud, handshake del túnel, recursos en el estado
CONFIRMO=1 make nube-up                # recrea lo que falte: VM + cloud-init + túnel + portal + monitoreo (idempotente)
configuracion/portal/portal.sh validar nube    # SSO, escritura y API: fallos=0
```

Si solo cayó el contenedor: `CONFIRMO=1 configuracion/portal/portal.sh desplegar nube`. Los datos de una VM nueva empiezan vacíos (solo los lotes de semilla). Para recuperarlos, se toma el último volcado (`raiz-respaldo` en ctl01 los guarda en `//10.10.17.12/respaldos/portal`, y la nube en Blob `respaldos`) y se carga con `gunzip -c <archivo> | docker exec -i raiz-portal-db-1 psql -U portal -d trazabilidad` en la VM nueva. **RTO sin medir** (requiere `az login`).

### 3.12 Se cierra la cuenta de la nube (contingencia)

El mismo portal corre en ctl01 como copia de contingencia (`make portal` → `https://10.10.1.20:8443`, CA interna de Caddy, 1 proceso). Para llevarle los datos de la nube: `raiz-respaldo portal-prueba` comprueba el último volcado. Para cargarlo de verdad, usa el mismo `psql` de §3.11 dentro de ctl01. Si la cuenta sigue viva, no olvides `CONFIRMO=1 make nube-destroy` (C3).

## 4. Después de cualquier recuperación

1. `make check` → código 0. Si aparece `must be replaced` o `to destroy`, **no aplicar**: revisar.
2. `make validar` y `compartido.sh validar` → `fallos=0`.
3. Si hubo `tofu apply -target`, correr `tofu plan` completo.
4. Anotar en `docs/bitacora/` la falla, la detección, los comandos, el RTO real y las intervenciones manuales declaradas.

## 5. Deudas que afectan al simulacro

- Proxmox se instala a mano (§3.9).
- Monitoreo, correo y DNS en el mismo ctl01: sin alertas si cae ctl01, y sin alerta por correo si cae el propio contenedor de correo (medido, §23).
- El NAS es punto único de falla para todos los discos y los respaldos (falta la copia fuera del NAS).
- E/S lenta por VDI en HDD (incidente 18, mitigado en §25): los RTO reales pueden superar las estimaciones. Con la caché del anfitrión, un corte de luz puede perder escrituras recientes del NAS.
- Sin medir: ctl01 completo, LDAP reconstruido, gw01 real, NAS real y nodo Proxmox.
