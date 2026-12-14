# Requisitos del Proyecto RAÍZ

**Fuentes** (la página es la del PDF):
- **P** = `ProyectoIntegradorFinal_RAIZComoCodigo_ProyectoRAIZ_Estudiante.pdf`
- **F** = `CasoRAIZ_GrupoLitoralCafe_FichaMaestra_v2.pdf`. Si contradice a una actividad, prevalece la ficha (F p.3). Sus convenciones de la sección 6 son obligatorias en el proyecto final (F p.3).

**Estado** al 29-11-2026, 22:40 (S10, S11, S12, S14, R1, R6, G6, X5, X6, A5, C3, E8, T2, H3, E3, E9 y G4 actualizados el 07-12-2026), según `docs/contexto/RAIZ_contexto_compacto_v2.md` y `docs/bitacora/bitacora-01.md` (sección indicada como §). Valores: `Hecho`, `Parcial` o `Pendiente`. Sin evidencia = `Pendiente`. "VM de prueba" significa que se validó en una copia aislada (`*-test`), no sobre la VM real.

## Condiciones de aprobación (sin ellas no se evalúa)

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| C1 | Punto de entrada único y documentado que construye desde un entorno vacío | P p.5 | **Validado en dos máquinas (AMD y laptop Intel), falta una pasada única desde vacío.** Historial: `make bootstrap` + `pve.sh` + `make up` + `make servicios` existen; gw01 y NAS validados en VM de prueba (§17, §18). **Ensayo 2 (07-12):** `make destroy → up → servicios → validar` reconstruyó las 3 VMs y todos los servicios solo con código, 65/65 (`docs/evidencias/reconstruccion-2.md`, §34). Proxmox desatendido en código (`hv.sh iso`), sin probar; sin prueba completa desde VirtualBox vacío **Laptop Intel (10/11-12, §41):** `make reconstruir` reconstruyó en otra máquina la Capa 0, Proxmox **desatendido** y el clúster (`pve.sh comprobar` faltan=0) sin pasos manuales; las VMs no quedaban estables por un fallo de VT-x anidado de VirtualBox en Intel (incidente 39). **Resuelto (11-12, §42):** en Intel las VMs corren sin KVM (perfil automático) y `make validar` dio **64/64 en la laptop** (`reconstruccion-20261211-0521.txt`). La cadena desde vacío se completó en varias pasadas (un fallo corregido en cada una); falta una pasada única desde vacío |
| C2 | Ninguna contraseña, token o llave privada en el repositorio ni en su historial | P p.5 | Hecho: Gitleaks sin hallazgos en cada commit (repetir antes de entregar) |
| C3 | Destruir con código todos los recursos de nube y entregar evidencia | P p.5 | Parcial: `make nube-destroy` guarda la evidencia en `docs/evidencias/nube-destruccion-*.log`; **sin ejecutar**: la nube se deja encendida (decisión del usuario 07-12) |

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
| S10 | Portal de trazabilidad (web + base de datos) en nube pública, URL con HTTPS | P p.3-4 | Hecho **[VALIDADO 07-12]**: portal en Azure (`northcentralus`, B2ats_v2) en https://raiz-e01-trazabilidad.northcentralus.cloudapp.azure.com; `portal.sh validar nube` 10/10 (SSO, escritura, API, CSRF, cierre de sesión), §38. La copia de ctl01 queda detenida como contingencia (`PORTAL=lab`) |
| S11 | Conexión segura nube-laboratorio (VPN u otra justificada), diagrama y reglas mínimas | P p.4 | Hecho **[VALIDADO 07-12]**: WireGuard gw01 ↔ nube con handshake; la nube alcanza Keycloak (10.10.1.11:8080) por el túnel; NSG con SSH solo desde la IP del administrador, 51820/UDP y HTTPS (§38). Diagrama: falta actualizar E2 |
| S12 | Monitoreo que registra automáticamente todos los nodos (incluidos Windows y nube), tablero en verde | P p.4 | Parcial: Gatus en verde con `nube-portal` registrado solo desde `tofu output` (§38); `portal-lab` retirado al detener la copia de ctl01; falta Windows (deuda S3) |
| S13 | Alertas por el correo propio al detener un servicio | P p.4 | Hecho: alerta a los 43 s y aviso de recuperación (§21) |
| S14 | Ubicación de referencia de servicios (`mon01`, `mail01`, `dc01`, `app01`, `db01`, etc.); se puede cambiar si se justifica | F p.9 | Parcial: justificado en **ADR-07** (monitoreo, correo y DNS en ctl01; base en la VM de la nube; con números de RAM); falta la firma |

## Redes / VLANs

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| R1 | Plan sobre `10.10.0.0/16`, un `/20` por sitio y nube en `10.20.0.0/16` | P p.6; F p.4, p.6 | Parcial: nube **desplegada** con `10.20.0.0/16` (app `10.20.1.0/24`, datos `10.20.2.0/24`, túnel `10.20.15.0/24`); en el laboratorio solo existe el `/20` de Xalapa |
| R2 | Subredes de servidores `.1`, `.17`, `.33`, `.49` | F p.6 | Parcial: gw01 con las cuatro y NAS en la 17 salen a Internet (§18); falta probar tráfico entre sedes |
| R3 | Subredes de usuarios (`.2`, `.18`, `.34`, `.50`) | F p.6 | Hecho: VLAN 2/18/34/50 con puerta `.1` en gw01, 14/14 (§29) |
| R4 | Subredes de gestión (`.15`, `.31`, `.47`, `.63`) y laboratorio IaC `10.10.240.0/20` | F p.6 | Parcial: solo `10.10.15.0/24` |
| R5 | En cada `/24`: `.1` puerta, `.10-.49` servidores fijos, `.100-.250` DHCP | F p.6 | Hecho: puertas `.1`, servidores fijos y DHCP `.100-.250` en las VLAN de usuarios (dnsmasq en gw01, §29); sin cliente de prueba |
| R6 | Nombres `<sitio>-<función><nn>.int.litoralcafe.mx`; registrar códigos nuevos en la ficha | F p.3, p.6 | Parcial: código `gw` (puerta de enlace) propuesto en **ADR-07**; falta que lo acepte el profesor en la ficha |
| R7 | Zona DNS interna `int.litoralcafe.mx` | F p.6-7 | Parcial: CoreDNS en `10.10.1.20` la sirve (§20); las VMs aún usan 1.1.1.1 |
| R8 | Nombres públicos (`mail`, `tienda`, `trazabilidad`, `sso`) o subdominio `lab.litoralcafe.mx` | F p.7 | Parcial: `mail.lab.litoralcafe.mx` solo en el DNS del laboratorio |

## Almacenamiento

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| A1 | RAID por software sobre discos virtuales; mostrar su estado | P p.4; F p.9 | Hecho: RAID1 `[UU]` en el NAS real y por script en VM de prueba (§18) |
| A2 | Recurso compartido accesible desde un cliente Linux **y** uno Windows | P p.4 | Parcial: SMB `sedes` probado desde ctl01 (Linux) (§22); falta cliente Windows |
| A3 | Cuotas o permisos por área (Calidad y Exportación: solo lectura) | P p.4; F p.7 | Hecho: ACL por sede y calidad solo lectura en evidencias, 11/11 (§22) |
| A4 | Un respaldo restaurado con éxito | P p.4 | Hecho: `/opt/raiz` de ctl01 respaldado en el NAS, SHA256 correcta y 0 diferencias al restaurar (§22) |
| A5 | Respaldo automático de la base de trazabilidad al NAS y a almacenamiento de objetos en la nube | P p.4 | Hecho **[VALIDADO 07-12]**: volcado de la base de la nube al NAS por la VPN (SHA256 correcta) y restauración en un PostgreSQL temporal (lotes=3, eventos=12); respaldo diario a Blob Storage (`portal-respaldo-objetos`, ejecución manual con `Result=success`) |

## HA y recuperación

**Ninguno de los dos PDF exige clúster, HA ni un número de failovers.** Lo exigible es recuperar y medir tiempos.

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| H1 | Hipervisor `hq-xal-hv01` (tipo 1, a elección) | F p.9 | Hecho |
| H2 | Reconstruir un componente elegido al azar solo con código y runbook, sin configuración manual | P p.7 | Parcial: runbook escrito; ensayo real del contenedor de correo en 107 s sin pasos manuales (§23); solo la instalación de Proxmox es manual (declarada) |
| H3 | RTO objetivo y medido por componente | P p.7 | Parcial: medidos HA 167 s, `make up` 11m12s, correo 107 s, DNS 23 s, Gatus 20 s, LDAP 37 s, identidad (Keycloak + Grafana) 199 s y restauración de ctl01 88 s (§23, §26, §27, §31); el resto estimado o sin medir en `docs/runbook.md`; portal en la nube 52 s (detección 19 s, 07-12) |
| H4 | Detectar la falla en el monitoreo durante el simulacro | P p.7 | Hecho para servicios con comprobación: alerta en 43 s (§21) |
| H5 | (Opcional) Nube privada, p. ej. Proxmox en clúster, con el mismo código | P p.9 | Parcial: clúster montado a mano; `pve.sh` coincide con él (§19) |
| H6 | (Opcional) Integración continua que valide el código de infraestructura | P p.9 | Parcial: `.github/workflows/validar.yml` (Gitleaks, ShellCheck, OpenTofu del laboratorio y de la nube, sintaxis de Python); pasa en local, falta verlo en GitHub (§29, §34) |

## Automatización / repositorio

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| G1 | Todo en un repositorio Git, un punto de entrada para crear y otro para destruir | P p.4-5 | Parcial: remoto privado en GitHub; `make destroy` solo cubre 100/101/102 |
| G2 | Idempotencia: ejecutar dos veces no produce cambios | P p.4-5 | Hecho para lo desplegado: `make check` = 0 y `make servicios` ×2 con `cambios=0` en todo (§28); la Capa 0 solo en VMs de prueba |
| G3 | Estructura sugerida (`README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/`) | F p.7-8 | Hecho: `README.md`, `Makefile`, `docs/`, `aprovisionamiento/`, `configuracion/`, `contenedores/`, `pruebas/` |
| G4 | Ningún cambio a la rama principal sin revisión de otro integrante; el historial es evidencia individual | P p.6 | Parcial: plantilla de PR, `CODEOWNERS` y CI (§29); regla de protección de `main` creada el 07-12 (PR con 1 aprobación y checks), pero GitHub la marca *Not enforced*: en un repositorio privado de cuenta gratuita no se aplica (hace falta GitHub Pro o una organización Team). Solicitado el Student Developer Pack (Pro); mientras tanto, límite declarado de la plataforma |
| G5 | H2: el punto de entrada levanta al menos dos sedes y el portal en nube; enlace al repo y video corto | P p.6 | Pendiente |
| G6 | Nombres `raiz-<equipo>-<sitio>-<recurso>` y etiquetas `proyecto`, `equipo`, `sitio`, `responsable`, `expira` en nube | F p.7 | Hecho **[VALIDADO 07-12]**: 13 recursos `raiz-e01-nube-*` con las cinco etiquetas (`responsable` = matrícula, `expira` = 2026-12-31) |

## Seguridad

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| X1 | Secretos fuera del repositorio con un mecanismo definido; `<SECRETO>` en documentos | P p.9; F p.7 | Hecho: archivo externo 600; las contraseñas del correo y la clave DKIM se generan en el servidor |
| X2 | Rotar cualquier credencial expuesta | P p.9 | Hecho: dos casos, `cipassword` y la contraseña de `prueba-gw` (§16) |
| X3 | MFA obligatorio en cuentas administrativas | F p.5, p.7 | Validado: TOTP obligatorio para el grupo `ti`; rsolis dio de alta TOTP y entró a Grafana con código; con solo contraseña no hay token (§30, §32) |
| X4 | Cuentas temporales `tmp-` con expiración (fin de febrero) y cuentas de servicio de solo lectura | F p.7 | Hecho en LDAP: `tmp-cosecha01` con `shadowExpire` al 28-02-2027; `keycloak` y `nas` de solo lectura (§24) |
| X5 | No exponer el laboratorio a internet salvo lo justificado | P p.9 | Parcial: justificado por escrito en **ADR-07** (el laboratorio no publica puertos; en la nube solo 80/443, UDP 51820 y SSH desde `admin_cidr`); falta la firma |
| X6 | Solo cuentas educativas propias y control del gasto en la nube | P p.4, p.9 | Parcial: cuenta Azure for Students propia; B2ats_v2 (750 h gratuitas, por confirmar en la factura), destrucción con evidencia en código; falta medir el costo real (E8) |
| X7 | Respetar licencias y citar código o plantillas de terceros | P p.9 | Parcial: licencias de imágenes y plantillas citadas en `docs/declaracion-ia.md` §3; falta la parte del compañero |

## Pruebas

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| T1 | Prueba de carga automatizada contra el portal, con línea base | P p.4; F p.9 | Hecho en el laboratorio: `make carga` (`pruebas/carga.sh`, 1-32 usuarios), línea base 92 pet/s con p95 17 ms y techo de ~117 pet/s desde 4 usuarios (§33). Falta repetirlo contra la nube (`make carga DESTINO=nube`) |
| T2 | Informe con gráficas, umbral de capacidad y relación con el monitoreo | P p.4, p.6 | Parcial: `docs/evidencias/carga-lab-20261207-0125/informe.md` con gráficas SVG, umbral (SLO p95 500 ms) y relación con Gatus (3 → 254 ms en el escalón de 32 usuarios); generador y servidor comparten ctl01 (declarado). Falta la versión de la nube. **Nube (07-12):** `docs/evidencias/carga-nube-20261207-1254/informe.md`: 1-32 usuarios, hasta 141 pet/s, p95 ≤ 269 ms, 0 % errores; ningún nivel salió del SLO (p95 ≤ 500 ms); CPU del contenedor app hasta 91 % de un núcleo |
| T3 | Ensayo de destrucción y reconstrucción con tiempos | P p.6 | Parcial: tres VMs (`make up` 11m12s); gw01 y NAS en VMs de prueba |

## Entregables y defensa

| ID | Requisito | Fuente | Estado |
|---|---|---|---|
| E1 | README para un tercero: requisitos, variables, crear, destruir y tiempos | P p.6 | Parcial: `README.md` con requisitos, variables, 7 pasos con tiempos medidos, destrucción y deudas; falta la parte de la nube |
| E2 | Diagrama lógico y de red: sedes, autenticación, respaldos, monitoreo y nube | P p.6 | Parcial: `docs/diagramas/arquitectura.md` (Mermaid) con lo desplegado; identidad y nube como planificado |
| E3 | ADR por capa (mínimo cuatro: aprovisionamiento, configuración, contenedores, nube), una página, firmados, con contexto, dos o más opciones, criterios, decisión, consecuencias y fuentes | P p.5-6 | Hecho **[firmado 07-12]**: ADR-01 a ADR-07 revisados y firmados por el responsable en el commit `ecbbdb4`, firmado con SSH (ED25519). Pendiente menor: añadir a ADR-05 el costo real cuando exista (E8) |
| E4 | Ficha as-built (plantilla U6) generada o actualizada desde el código | P p.6 | Parcial: `make as-built` genera `docs/as-built.md` (§28); falta adaptarla a la plantilla U6, que no está en el repositorio |
| E5 | Informe de rendimiento (ver T2) | P p.6 | Parcial: ver T2 (informe del laboratorio generado automáticamente) |
| E6 | Runbook por componente: detección, reconstrucción y RTO medido | P p.7 | Parcial: `docs/runbook.md` con 12 componentes; RTO medido en 9 |
| E7 | Video completo de la construcción desde vacío hasta el tablero con todos los hosts activos | P p.7 | Pendiente |
| E8 | Evidencia de costos y destrucción de la nube | P p.7 | Pendiente: nube desplegada el 07-12; falta el reporte de costos de Azure (tras 24-48 h) y la destrucción con evidencia |
| E9 | Declaración de fuentes e IA, con cómo se verificó el código generado | P p.7, p.9 | Parcial: `docs/declaracion-ia.md` revisada y firmada por el responsable del laboratorio (commit `ecbbdb4`, firmado); falta la parte del compañero si aportó código |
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
