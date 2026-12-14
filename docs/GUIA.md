# Guía paso a paso (tareas 1-5)

Todo esto se copia dentro de tu clon de `raiz-e01` (los archivos ya están en las carpetas correctas).
**No toques el `Makefile` de la raíz**: ese es del laboratorio de Shaiel.

## 0. Preparar el repo
```bash
git clone https://github.com/hishaiel-ux/raiz-e01.git && cd raiz-e01
git config core.hooksPath .githooks
git config user.name "Tu Nombre"; git config user.email "tu-correo-de-github"
tar -xzf ~/Descargas/raiz-aporte.tar.gz --strip-components=1     # copia los archivos al repo
cat docs/gitignore-adicional.txt >> .gitignore && rm docs/gitignore-adicional.txt
```
Una rama y un PR por tarea (`git switch -c feat/portal`, etc.). Shaiel revisa y aprueba cada PR.

## 1. Portal (rama `feat/portal`)
```bash
cd contenedores
./generar-env.sh                    # crea .env con secretos aleatorios (no se sube)
docker compose up -d --build        # portal + Postgres
cd .. && ./pruebas/humo_portal.sh   # salud + registrar lote + consultar lote
```
Abre http://localhost:8000. Pega la salida de `humo_portal.sh` en el PR.
Para probar desde un clon limpio: `git clone ... /tmp/x && cd /tmp/x/contenedores && ./generar-env.sh && docker compose up -d --build`.

## 2. Nube en Azure (rama `feat/nube`)  — la más importante
Requisitos: cuenta Azure for Students, `az` (Azure CLI), `tofu` (OpenTofu) y una llave SSH (`ssh-keygen -t ed25519`).
```bash
az login
az vm list-skus --location mexicocentral --size Standard_B1s -o table   # ¿hay B1s en tu región? Si no, cambia ubicacion/tamano_vm
cd aprovisionamiento/nube
cp terraform.tfvars.example terraform.tfvars && nano terraform.tfvars   # tu matrícula, expira, región
./nube.sh crear      # ~8-12 min; imprime https://raiz-e01-nube-xxxxx.<región>.cloudapp.azure.com
# ... abre la URL, registra un lote, guarda captura ...
./nube.sh destruir   # SIEMPRE al terminar; verifica que no queda nada
```
Evidencia automática en `docs/evidencias/nube/crear-*.log` y `destruir-*.log` (súbela al PR).
Costo: una VM B1s + IP pública ≈ pocos centavos por hora. Destruye al terminar cada prueba.
Si Let's Encrypt limita por pruebas repetidas, pon `acme_ca` de staging en tfvars (el navegador mostrará aviso de certificado).
Si Azure no ofrece la imagen Debian 13 en tu región: `az vm image list --publisher Debian --offer debian-13 --all -o table`, o usa `imagen = {publisher="Canonical", offer="ubuntu-24_04-lts", sku="server"}`.
Nota de diseño (ADR): un solo VM `nube-app01` corre portal + BD en contenedores; la ficha sugiere BD separada (`nube-db01`). Justificar por costo/tiempo.

## 3. LDAP + Keycloak + SSO (rama `feat/identidad`)
```bash
cd contenedores
sed -i 's/^OIDC_ENABLED=.*/OIDC_ENABLED=true/' .env
docker compose --profile identidad up -d --build   # LDAP, Keycloak, Grafana y el aprovisionador (corre solo)
docker compose logs -f aprovisionar                # espera "Keycloak listo: realm litoralcafe"
cat salida/credenciales.csv                        # contraseñas generadas (no se suben)
```
Prueba (el "terminada cuando"): entra a http://localhost:8000 → "Entrar con SSO" → usuario `rsolis` (te pedirá configurar TOTP: es el MFA de admin);
luego a http://localhost:3000 → "Litoral SSO" con el mismo usuario sin volver a escribir contraseña. `rsolis` queda como Admin de Grafana (grupo `ti`), los demás Viewer.
Usuarios/grupos se editan en `configuracion/directorio/usuarios.yml` y se re-aplica con `docker compose run --rm aprovisionar` (idempotente).
Cuentas `tmp-` expiradas: `docker compose run --rm aprovisionar python aprovisionar.py --expirar`.
Al cambiar `OIDC_ENABLED` recrea el portal: `docker compose up -d portal`.

## 4. Prueba de carga (rama `feat/carga`)
```bash
python3 -m venv .venv && . .venv/bin/activate && pip install -r pruebas/requirements.txt
# con el portal arriba y OIDC_ENABLED=false (si no, las escrituras piden login):
python pruebas/carga_local.py --url http://localhost:8000 --pasos 5,10,20,40,80,160 --duracion 20
```
Genera en `docs/evidencias/carga/<fecha>/`: `pasos.csv`, `latencia.png`, `rendimiento.png`, `resumen.json` (línea base y umbral).
Para un resultado válido, correla contra la URL de la nube (`--url https://...`) y, si puedes, desde otra máquina. Si corres cliente y servidor en la misma PC, dilo en el informe.

## 5. Monitoreo (rama `feat/monitoreo`)
El monitoreo real es **Gatus en hq-xal-ctl01** (`contenedores/monitoreo/`, ADR-06). Vigila el portal de la nube (`NUBE_URL`) y avisa por **correo real desde ctl01** (`10.10.1.20:587`, con SPF, DKIM y DMARC) a través de la VPN, que gw01 ya permite. Zabbix se descartó por su consumo de RAM.

Para desarrollar en tu equipo hay un Gatus local que manda las alertas a **Mailpit**, que atrapa el correo y no lo entrega. **Mailpit es solo para uso local**: la nube no activa este perfil.
```bash
cd contenedores && docker compose --profile monitoreo-local up -d
```
Gatus local: http://localhost:8082 · Mailpit: http://localhost:8025.
Prueba: `./pruebas/prueba_alerta.sh` detiene el portal, espera el correo de alerta, lo restaura y espera el de recuperación.

## Qué NO está hecho (dilo en los PR)
- Nada de esto se ejecutó contra Azure real ni contra las imágenes de Docker (ver "Estado de pruebas" abajo).
- VPN nube-laboratorio, monitoreo de las VMs del laboratorio, correo propio, respaldos a objeto en la nube, MFA en la nube.
- La alerta real desde ctl01 hacia el portal de la nube depende de la VPN nube-laboratorio.
- Contraseñas iniciales de usuarios LDAP son aleatorias; los usuarios mlopez y tmp-jlara son ejemplos ficticios.

## Estado de pruebas (honesto)
| Pieza | Probado | Sin probar |
|---|---|---|
| Portal | Con Postgres 16 real: esquema (con 2 workers), alta, consulta, validaciones, /health 200/503 | Construcción de la imagen Docker |
| Carga | Corrida real contra el portal local, CSV y gráficas | Contra la nube |
| LDAP (script) | Contra OpenLDAP real: árbol, usuarios, grupos, idempotencia, bind de usuarios | Imagen osixia |
| Keycloak/SSO, Grafana | Solo sintaxis y revisión | Todo en ejecución: es lo primero que tendrás que depurar |
| Nube | cloud-init renderizado y validado como YAML, `tofu fmt` | `tofu validate/apply` (sin acceso al registro de proveedores) |
