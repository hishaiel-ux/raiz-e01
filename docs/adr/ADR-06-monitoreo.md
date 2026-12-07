# ADR-06: Plataforma de monitoreo

| Campo | Valor |
|---|---|
| Estado | Aceptada |
| Fecha | 29-11-2026 |
| Capa | Monitoreo (U1); servicio en contenedor (ADR-04) |
| Responsable y firma | Horus Shaiel Hernandez Iriarte - S24013078 |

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

*Borrador preparado con asistencia de IA (Claude) a partir de la bitácora; revisado por: Horus Shaiel Hernandez Iriarte.*
