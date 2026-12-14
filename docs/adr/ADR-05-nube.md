# ADR-05: Proveedor y forma del despliegue en la nube pública

| Campo | Valor |
|---|---|
| Estado | **Propuesta implementada en código** (`aprovisionamiento/nube`, `tofu validate` OK). Falta desplegarla en la suscripción real, medir el costo y firmar |
| Fecha | 07-12-2026 (borrador inicial del 29-11-2026) |
| Capa | Nube pública (U7) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

## Contexto
El portal de trazabilidad de lotes (web y base de datos) debe estar en una nube pública, con URL HTTPS, conectado de forma segura con el laboratorio y con respaldo de la base al NAS y a almacenamiento de objetos (P p.4). Todos los recursos de nube se destruyen con el propio código al cierre y se entrega evidencia (C3, P p.5). La ficha fija nombres `raiz-<equipo>-<sitio>-<recurso>` y cinco etiquetas obligatorias (F p.7). El laboratorio está detrás de dos NAT (VirtualBox y el router de casa) y no tiene IP pública. El presupuesto es una cuenta educativa con crédito limitado.

## Opciones consideradas
1. **Azure for Students, una VM B2ats_v2 (B1s no se ofrece en la región permitida) con contenedores** (Caddy + portal + PostgreSQL) y Blob Storage.
2. **Azure for Students, PaaS:** App Service o Container Apps y PostgreSQL Flexible Server administrado.
3. **AWS Academy:** sesiones de laboratorio temporales con credenciales que caducan.

## Criterios (P p.5)
| Criterio | 1. VM B2ats_v2 + contenedores | 2. PaaS administrado | 3. AWS Academy |
|---|---|---|---|
| Costo | La B1s y la B2ats_v2 Linux tienen 750 h gratis dentro de Azure for Students; el resto (IP pública Standard, disco de 30 GB y Blob) va contra el crédito de 100 USD. **Por medir** con `nube.sh estado` y el portal de costos | Base administrada y plan de App Service fuera de la capa gratuita: consumo continuo del crédito | Crédito del curso; las sesiones caducan y obligan a recrear |
| VPN sitio-a-nube | WireGuard en la propia VM: gw01 inicia el túnel desde detrás de NAT (UDP 51820) | Requiere VPN Gateway (costo por hora alto) o una VM extra | Similar a 2 |
| Mismo código que el laboratorio | El mismo compose y `portal.sh` despliegan la copia de contingencia en ctl01 | Configuración distinta en cada lado | Credenciales temporales: difícil de automatizar |
| Soporte en OpenTofu | `hashicorp/azurerm` 4.x | Igual | `hashicorp/aws` |
| Dependencia del proveedor | Baja: Debian, Docker y WireGuard, portables a cualquier VM | Alta: servicios propios de Azure | Media |
| Riesgo | Una sola VM: si cae, cae el portal (se mitiga con la copia en ctl01 y el RTO por código) | Menor (servicio administrado) | Expiración de sesión durante la defensa |

## Decisión
**Opción 1.** Una VM `raiz-e01-nube-app01` (Debian 13, B2ats_v2) en `northcentralus`: la política de la suscripción de estudiante solo permite northcentralus, belgiumcentral, swedencentral, brazilsouth y norwayeast (`southcentralus` dio `RequestDisallowedByAzure`), y en northcentralus no se ofrece B1s. Ambas son variables (`ubicacion`, `tamano_vm`). Sobre ella:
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

*Redactado con asistencia de IA (Claude); revisado y firmado por: Horus Shaiel Hernandez Iriarte.*
