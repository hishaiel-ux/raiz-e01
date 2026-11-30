# ADR-05: Proveedor de nube pública (BORRADOR, a completar)

| Campo | Valor |
|---|---|
| Estado | **Propuesta: la completa y firma el responsable de la nube** |
| Fecha | 29-11-2026 |
| Capa | Nube pública (U7) |
| Responsable y firma | ______________________ |

> Las celdas marcadas `<COMPLETAR>` necesitan datos reales (costos, región, límites de la cuenta). No se rellenan con suposiciones.

## Contexto
El portal de trazabilidad de lotes (aplicación web con base de datos) debe desplegarse en una nube pública con URL HTTPS, conectado de forma segura con el laboratorio, y con respaldo de la base al NAS y a almacenamiento de objetos (P p.4). Todos los recursos de nube deben destruirse con el propio código al cierre y entregar evidencia (condición de aprobación 3, P p.5). La ficha fija nombres `raiz-e01-nube-<recurso>` y etiquetas obligatorias (F p.7). El equipo cuenta, probablemente, con la **prueba de Azure for Students**: créditos y plazo limitados.

## Opciones consideradas
1. **Azure for Students** (por ejemplo, contenedor o App Service más base de datos administrada).
2. **AWS Academy.**
3. **Otro proveedor con créditos educativos** `<COMPLETAR si se evaluó>`.

## Criterios (P p.5)
Costo mensual estimado · región y latencia hacia México · riesgo de dependencia del proveedor · límites de la cuenta de estudiante · soporte en OpenTofu (para usar la misma herramienta que el laboratorio, ADR-02).

| Criterio | 1. Azure for Students | 2. AWS Academy |
|---|---|---|
| Costo mensual estimado | `<COMPLETAR>` | `<COMPLETAR>` |
| Región elegida y latencia | `<COMPLETAR>` | `<COMPLETAR>` |
| Límites de la cuenta | `<COMPLETAR>` (regiones y tamaños permitidos) | `<COMPLETAR>` (sesiones de laboratorio temporales) |
| Soporte en OpenTofu | proveedor `azurerm` | proveedor `aws` |
| Dependencia del proveedor | `<COMPLETAR>` | `<COMPLETAR>` |

## Decisión
`<COMPLETAR>`. La propuesta de partida es Azure for Students, con el portal en contenedor, una base de datos administrada del nivel más bajo y recursos creados y destruidos con OpenTofu.

## Consecuencias que hay que asumir (sea cual sea el proveedor)
- Destruir con código al terminar cada prueba, no solo al final, para no gastar los créditos. Guardar la salida del `destroy` como evidencia.
- Las credenciales de la nube van fuera del repositorio (variables de entorno o gestor del proveedor), nunca en Git.
- La conexión con el laboratorio (VPN u otra justificada) no puede abrir puertos administrativos del laboratorio a Internet (P p.9).
- El monitoreo del laboratorio la registra al definir `NUBE_URL` (ADR-06).

## Fuentes
- Azure for Students: https://azure.microsoft.com/free/students/
- AWS Academy: https://aws.amazon.com/training/awsacademy/
- Proveedor `azurerm` para OpenTofu/Terraform: https://github.com/hashicorp/terraform-provider-azurerm
- `<COMPLETAR>`: calculadora de precios consultada y fecha.

*Plantilla preparada con asistencia de IA (Claude); contenido técnico a cargo de: ______.*
