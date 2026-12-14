# Nube (Azure): hub de las sedes

Lo administra el responsable de Xalapa (cuenta Azure for Students). Ver `integrantes/1-xalapa/LEEME.md`.

| Archivo | Qué es |
|---|---|
| `hub.conf` | **público**: FQDN, puerto y llave pública del hub, URL de Keycloak. Lo genera `hub.sh`, va a Git y lo leen los routers de las sedes. |
| `hub.sh` | llave estable del hub, `hub.conf` y pares WireGuard a partir de `sedes/<sede>/wg.pub` |
| `identidad.sh` | Keycloak + PostgreSQL en la VM (`contenedores/identidad/compose.nube.yaml`), federado con ldap01 y la réplica de Huatusco |
| `monitoreo.sh` | Gatus en la VM con `inventario.tsv`; alertas por el correo de Coatepec |

Tablero de Gatus: `http://10.20.1.10:8081` desde cualquier sede con `ruta`, o `sedes/nube/monitoreo.sh tablero`.
Keycloak: `https://<fqdn>/sso` para el inicio de sesión. La consola de administración no se publica (`/sso/admin` responde 403). Para abrirla: `ssh -N -L 8080:10.20.1.10:8080 raizadmin@<ip_publica>` y luego `http://localhost:8080/sso/admin` (el navegador solo la abre en HTTPS o en `localhost`). La contraseña de `admin` está en la VM, en `/opt/raiz/identidad/keycloak.env`.
Costo: B2als_v2 sale del plan gratuito (≈ USD 0,04 por hora, estimación). Se enciende hasta el miércoles 16-12 (`expira` = 2026-12-17) y se destruye con `make nube-destroy`, que deja evidencia (C3).
