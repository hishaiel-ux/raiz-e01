# Huatusco (BEN-HUA): la copia de las demás sedes

**Tu equipo:** Linux, VirtualBox. **Tus VMs:** `ben-hua-gw01` (router, 384 MB) y `ben-hua-srv01` (1536 MB). **Red:** 10.10.33.0/24; el anfitrión es .254.
srv01 tiene: **DNS secundario** (copia de Coatepec), **Grafana** (SSO con el Keycloak de la nube), **réplica LDAP** de solo lectura y **segunda copia de los respaldos** del NAS. Si cae Xalapa o Coatepec, srv01 los cubre (`sedes/LEEME.md`).

## Una vez (en casa)
```bash
git pull
cp ~/.ssh/id_ed25519.pub sedes/llaves/hua-<tu-nombre>.pub
echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf     # si 'requisitos' lo pide
sudo apt install -y xorriso
sedes/hua/sede.sh requisitos
sedes/hua/sede.sh precarga
sedes/hua/sede.sh redes
sedes/hua/sede.sh crear
sedes/hua/sede.sh configurar     # escribe sedes/hua/wg.pub
git add sedes/llaves sedes/hua/wg.pub && git commit -m "hua: llave y wg.pub" && git push
```
Cuando exista `sedes/nube/hub.conf`:
```bash
git pull && sedes/hua/sede.sh configurar    # el túnel sube
sedes/hua/sede.sh servicios      # DNS secundario, Grafana y destino de respaldos
```
El DNS secundario copia `lab.litoralcafe.mx` de mail01 (Coatepec) por transferencia de zona y reintenta solo si Coatepec aún no está. No necesitas entrar a Coatepec ni que tu llave esté allá.
La **réplica LDAP** y la **copia de respaldos** las enciende el responsable de Xalapa (`sedes/xal/enlaces.sh`), porque necesitan ldap01 y el NAS. Después: `sedes/hua/sede.sh validar`.

## Día de la demo
`sedes/hua/sede.sh encender`. Grafana: `http://10.10.33.10:3000` (tras `ruta`), botón «Sign in with Keycloak».

## Supuestos
- CoreDNS (`secondary`) reintenta la primera transferencia hasta que el primario responde y conserva la zona si luego el primario se cae. Si srv01 se reinicia mientras Coatepec está caído, `lab.` no responde hasta que Coatepec vuelva (`int.` sí, porque sale del repositorio).
- Grafana acepta un cliente OIDC público (PKCE) sin secreto. Si exige secreto, hay que poner `MON_PUBLICO=false` en `sedes/nube/identidad.sh` y copiar el secreto a `/opt/raiz/grafana/grafana.env` (`GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET`).
- `rrsync` viene en el paquete `rsync` de Debian 13 (`/usr/bin/rrsync`).
