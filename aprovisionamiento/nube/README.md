# Nube (Azure) como código

`./nube.sh crear` y `./nube.sh destruir` (ver `docs/GUIA.md`, paso 2).
Crea: grupo de recursos, VNet `10.20.0.0/16` (subredes app `10.20.1.0/24`, datos `10.20.2.0/24`, gestión `10.20.15.0/24`),
NSG (80/443 abiertos; 22 solo desde `ip_admin_cidr`), IP pública con DNS `*.cloudapp.azure.com`, VM Debian 13 `raiz-e01-nube-app01`.
cloud-init instala Docker y levanta `contenedores/nube/` (Postgres + portal + Caddy con HTTPS Let's Encrypt automático).
Nombres `raiz-e01-nube-<recurso>` y etiquetas `proyecto, equipo, sitio, responsable, expira` en todos los recursos.
El estado (`terraform.tfstate`) es local, contiene secretos y **no se sube a Git**.
