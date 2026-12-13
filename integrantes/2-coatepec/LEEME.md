# Coatepec: tu guía

Levantas `ben-coa-gw01` (router) y `ben-coa-mail01` (correo y DNS principal). Necesitas unos 3 GB de RAM libres y 10 GB de disco.

## Antes de empezar (una vez)
1. Pide al responsable que te dé acceso al repositorio en GitHub.
2. Instala Git, VirtualBox (7.1 o más nuevo) y las herramientas:
   ```bash
   sudo apt install -y git xorriso curl openssh-client
   ```
3. Descarga el proyecto. **Todos los comandos se escriben dentro de esta carpeta:**
   ```bash
   git clone https://github.com/hishaiel-ux/raiz-e01.git
   cd raiz-e01
   git config user.name "Tu Nombre"
   git config user.email "tu-correo-de-github"
   ```
4. Crea tu llave SSH (si ya tienes `~/.ssh/id_ed25519.pub`, salta la primera línea) y permite la red:
   ```bash
   ssh-keygen -t ed25519
   cp ~/.ssh/id_ed25519.pub sedes/llaves/coa-TUNOMBRE.pub
   sudo mkdir -p /etc/vbox
   echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf
   ```

## Paso 1: crear tus máquinas (en casa, con buen Internet)
Uno por uno. Si uno falla, para ahí.
```bash
sedes/coa/sede.sh requisitos     # revisa tu equipo: corrige lo que diga FALTA
sedes/coa/sede.sh precarga       # descarga Debian (~310 MB)
sedes/coa/sede.sh redes
sedes/coa/sede.sh crear          # crea las 2 máquinas
sedes/coa/sede.sh configurar     # configura el router; al repetirlo debe decir cambios=0
```
Si VirtualBox se queja de KVM: `sudo modprobe -r kvm_intel kvm_amd kvm` y repite.

## Paso 2: entregar tus dos archivos públicos
```bash
git switch -c sede/coa
git add sedes/llaves sedes/coa/wg.pub
git commit -m "coa: llave y wg.pub"
git push -u origin sede/coa
```
Abre en GitHub el Pull Request de esa rama y **avisa al responsable**. Aquí esperas a que te responda «hub listo».

## Paso 3: unirte y levantar el correo (cuando el responsable diga «hub listo»)
```bash
git switch main && git pull
sedes/coa/sede.sh configurar    # ahora sube el túnel
sedes/coa/sede.sh servicios     # correo y DNS (~6 min la primera vez)
sedes/coa/sede.sh validar       # alcance a las otras sedes y 13 pruebas de correo
```

## Cada vez que hagan pruebas
```bash
sedes/coa/sede.sh encender
sedes/coa/sede.sh estado
sedes/coa/sede.sh apagar        # al terminar
```
Para entrar a una máquina: `sedes/coa/sede.sh ssh mail01`. Para ver su arranque: `sedes/coa/sede.sh consola mail01`.
Para ver las otras sedes desde tu navegador o archivos: `sedes/coa/sede.sh ruta` (pide sudo). La carpeta compartida está en `smb://10.10.1.12/sedes`.

## Si algo falla
Copia el comando y **todo** lo que salió y mándalo al responsable. No borres máquinas ni cambies archivos de `sedes/`.
Nunca subas contraseñas ni tu llave privada (la que no termina en `.pub`).
