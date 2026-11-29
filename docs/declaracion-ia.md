# Declaración de uso de IA (parte de <TU NOMBRE>)

Herramienta: Claude (Anthropic), usado para generar el primer borrador del código de las tareas 1-5.

| Parte | Qué generó la IA | Cómo lo verifiqué |
|---|---|---|
| Portal (`configuracion/portal/`) | App Flask, esquema SQL, Dockerfile | Levanté el stack, ejecuté `pruebas/humo_portal.sh`, probé entradas inválidas y la caída de la BD (/health = 503) |
| Nube (`aprovisionamiento/nube/`) | OpenTofu, cloud-init, script | <completa: apply/destroy reales, evidencia en docs/evidencias/nube/> |
| Identidad (`configuracion/directorio/`) | Script LDAP/Keycloak | <completa: login real del usuario en portal y Grafana> |
| Carga (`pruebas/carga.py`) | Generador de carga y gráficas | <completa: corrida y revisión de gráficas> |
| Zabbix (`configuracion/monitoreo/`) | Script de API | <completa: prueba_alerta.sh con correo recibido> |

Terceros: imágenes oficiales de Docker Hub (postgres, osixia/openldap, Keycloak, Grafana, Zabbix, Mailpit, Caddy);
bibliotecas Flask, psycopg, Authlib, ldap3, httpx, matplotlib (licencias permisivas).
