# Huatusco: tu guía

Levantas `ben-hua-gw01` (router) y `ben-hua-srv01`, que guarda copias de las otras sedes (LDAP, DNS, respaldos) y tiene Grafana. Necesitas unos 3 GB de RAM libres y 10 GB de disco.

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
   cp ~/.ssh/id_ed25519.pub sedes/llaves/hua-TUNOMBRE.pub
   sudo mkdir -p /etc/vbox
   echo '* 10.10.0.0/16' | sudo tee -a /etc/vbox/networks.conf
   ```

## Paso 1: crear tus máquinas (en casa, con buen Internet)
Uno por uno. Si uno falla, para ahí.
```bash
sedes/hua/sede.sh requisitos     # revisa tu equipo: corrige lo que diga FALTA
sedes/hua/sede.sh precarga       # descarga Debian (~310 MB)
sedes/hua/sede.sh redes
sedes/hua/sede.sh crear          # crea las 2 máquinas
sedes/hua/sede.sh configurar     # configura el router; al repetirlo debe decir cambios=0
```
Si VirtualBox se queja de KVM: `sudo modprobe -r kvm_intel kvm_amd kvm` y repite.

## Paso 2: entregar tus dos archivos públicos
```bash
git switch -c sede/hua
git add sedes/llaves sedes/hua/wg.pub
git commit -m "hua: llave y wg.pub"
git push -u origin sede/hua
```
Abre en GitHub el Pull Request de esa rama y **avisa al responsable**. Aquí esperas a que te responda «hub listo».

## Paso 3: unirte y levantar los servicios (cuando el responsable diga «hub listo»)
```bash
git switch main && git pull
sedes/hua/sede.sh configurar    # ahora sube el túnel
sedes/hua/sede.sh servicios     # DNS secundario, Grafana y destino de respaldos
```
Avisa al responsable: él enciende desde su equipo la copia de LDAP y de los respaldos. Cuando termine:
```bash
sedes/hua/sede.sh validar
```

## Cada vez que hagan pruebas
```bash
sedes/hua/sede.sh encender
sedes/hua/sede.sh estado
sedes/hua/sede.sh apagar        # al terminar
```
Grafana: `sedes/hua/sede.sh ruta` (pide sudo), abre `http://10.10.33.10:3000` y pulsa «Sign in with Keycloak».

## Si algo falla
Copia el comando y **todo** lo que salió y mándalo al responsable. No borres máquinas ni cambies archivos de `sedes/`.
Nunca subas contraseñas ni tu llave privada (la que no termina en `.pub`).
