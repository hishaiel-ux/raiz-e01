# Ensayo de destrucción y reconstrucción 2 (07-dic-2026, 01:33-02:15 CST)

Alcance: las VMs de OpenTofu (ctl01, ldap01, idp01) **y todos sus servicios**: correo y DNS, OpenLDAP, Keycloak y Grafana, portal de trazabilidad, respaldo y monitoreo. Se hizo sobre el Proxmox ya montado (Capa 0 sin tocar). Lo ejecutó el asistente de IA con autorización del responsable.

| Paso | Comando | Resultado | Tiempo |
|---|---|---|---|
| 0 | `raiz-respaldo respaldar` (ctl01) | respaldo de `/opt/raiz` (44 K) y volcado del portal en el NAS | segundos |
| 1 | `make destroy` | `Destroy complete! Resources: 3 destroyed.`; HA retirado | **36 s** |
| 2 | `make up` | `Apply complete! Resources: 3 added`; HA vm:101 → hv01, vm:102 → hv02 | **4 min 55 s** (antes 11 min 12 s) |
| 3 | `ssh-keygen -R` de 10.10.15.20, 10.10.1.20, .10 y .11 | VMs nuevas con llaves de host nuevas (runbook §3.3) | — |
| 4 | `make check` | `No changes`, código 0 | — |
| 5a | `CONFIRMO=1 make servicios` (1.er intento) | **falló**: `ghcr.io` sin respuesta, y a las 01:42-01:43 **hv02 y hv01 se reiniciaron** (incidente 29) | 3 min 22 s |
| 5b | reintento | **falló**: archivos de 0 bytes en ctl01 tras el reinicio abrupto (clave DKIM, certificado, zonas) | 5 s |
| 5c | reintento tras corregir `correo/remoto.sh` (regenera claves vacías o inválidas) | código 0 | **19 min 54 s** (descarga de imágenes y primera compilación de Keycloak) |
| 6 | `make validar` | **falso OK**: el envío falló, pero el validador del correo devolvió 0 (`swaks` se comía el script por stdin) | 22 s |
| 7 | corrección del validador (`</dev/null`) y de `cuentas.env` con bytes NUL; `correo.sh desplegar` | correo 13/13 | ~2 min |
| 8 | `make validar` | **65 OK, fallos=0**: correo 13, LDAP 13, identidad 8, portal 10, monitoreo 21 | 11 s |
| 9 | `make check` | código 0 | — |

## Lo que mostró el ensayo
- La cadena `make destroy → make up → make servicios → make validar` reconstruye los tres servidores y todos sus servicios **solo con código**. Las intervenciones manuales fueron dos: borrar las llaves de host (documentado) y los arreglos de código de abajo, que quedan versionados.
- Se encontraron y corrigieron **tres defectos** que no habrían salido en un despliegue normal:
  1. el correo no se recuperaba de archivos vacíos tras un corte;
  2. `cuentas.env` con bytes NUL rompía la contraseña de rsolis;
  3. el validador del correo podía dar código 0 con un fallo, porque `swaks` leía stdin.
- `make servicios` no incluía el respaldo diario de ctl01 (`compartido.sh desplegar`): se añadió antes del ensayo.
- **Incidente 29:** reinicio de ambos nodos con E/S saturada (VDI en un HDD rotacional del anfitrión) y watchdog de HA (bitácora §34). Es el riesgo principal para la defensa.

## Consecuencias declaradas
- Los buzones y la clave DKIM son nuevos. No se restauró el respaldo previo, porque la restauración ya está probada (§22, 88 s) y devolvería un secreto OIDC del portal anterior a la reconstrucción.
- rsolis debe volver a registrar su TOTP: Keycloak se reconstruyó y le pide `CONFIGURE_TOTP`.
- Los datos del portal en ctl01 vuelven a los 3 lotes de semilla.

## Tiempo de reconstrucción de la capa de servicios
Sin incidentes: unos 25 min (up 5 min + servicios ~20 min con descargas + validar). Con el incidente 29 y los arreglos: 42 min de principio a fin.
