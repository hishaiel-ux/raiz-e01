# Córdoba: tu guía (Windows)

**Tu equipo:** Windows, VirtualBox. **Tus VMs:** `ben-cor-gw01` (router Debian, 384 MB) y `ben-cor-dc01` (Windows Server 2025 **Core**, 3 GB, AD `ad.litoralcafe.mx` / NetBIOS `LITORAL`). **Red:** 10.10.49.0/24; el anfitrión es .254.
Cubre S3 (nodo Windows en Córdoba), S6 (AD), A2 (cliente Windows del SMB del NAS) y S12 (Gatus lo vigila). Una sola VM Windows, porque basta para los requisitos y ahorra RAM y disco.

## Antes de empezar (una vez)
0. Pide al responsable acceso al repositorio en GitHub. Instala Git y VirtualBox, y en PowerShell:
   `git clone https://github.com/hishaiel-ux/raiz-e01.git`, `cd raiz-e01`, `git config user.name "Tu Nombre"` y `git config user.email "tu-correo-de-github"`. **Todos los comandos se escriben dentro de esa carpeta.**
   Necesitas unos 4 GB de RAM libres y 40 GB de disco (estimación).
1. **Hyper-V apagado** mientras usas el laboratorio. Docker Desktop y WSL2 lo encienden, y con él VirtualBox va muy lento. En PowerShell **como administrador**:
   `bcdedit /set hypervisorlaunchtype off` y reinicia. Para volver a usar Docker o WSL: `bcdedit /set hypervisorlaunchtype auto` y reinicia.
   Si sigue lento: Seguridad de Windows → Aislamiento del núcleo → Integridad de memoria: desactivada.
2. VirtualBox ≥ 7.1 (`Windows2025_64` no existe en 7.0). Cliente OpenSSH (viene con Windows 10/11).
3. Llave SSH: `ssh-keygen -t ed25519` y `copy $env:USERPROFILE\.ssh\id_ed25519.pub sedes\llaves\cor-<tu-nombre>.pub`.
4. Git con saltos LF: el repo trae `.gitattributes`. Si clonaste antes de que existiera, vuelve a clonar en otra carpeta (`sede.ps1` además convierte a LF cada script que copia a la VM).

## Una vez (en casa: la ISO pesa ~6 GB)
```powershell
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 requisitos
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 precarga      # Debian .raw (~3 GB, se borra al convertir) + ISO de Windows
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 redes
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 crear-gw
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 configurar    # escribe sedes\cor\wg.pub
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 crear-dc      # 20-40 min, desatendido
powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 configurar-dc # AD y cuentas; reinicia una vez
```
**Después de `configurar`**, entrega tus dos archivos públicos, abre el Pull Request en GitHub y avisa al responsable:
```powershell
git switch -c sede/cor
git add sedes/llaves sedes/cor/wg.pub
git commit -m "cor: llave y wg.pub"
git push -u origin sede/cor
```
Si ya tienes la ISO: `-WinIso C:\ruta\archivo.iso`. Para Server con escritorio (más RAM y ~10 GB más de disco): `-Indice 2`.
Cuando el responsable diga «hub listo»: `git switch main`, `git pull` y otra vez `configurar` (el túnel sube). Después: `validar`.

## Día de la demo
`sede.ps1 encender`, luego `sede.ps1 estado`. Para ver las otras sedes desde Windows (navegador, `\\10.10.1.12\sedes`): `sede.ps1 ruta` en PowerShell de administrador (persistente).

## Prueba A2 (cliente Windows del SMB)
En la consola de dc01 (VirtualBox → Mostrar), con un usuario del NAS:
`net use Z: \\10.10.1.12\sedes /user:rsolis *`, y luego `dir Z:\`. La contraseña la da el responsable de Xalapa (está en el NAS, `/root/raiz-samba.env`).

## Dónde quedan los secretos (fuera de Git)
- Administrator de dc01: `%USERPROFILE%\.config\raiz\cor-dc01-admin.txt` (solo tu usuario).
- DSRM y contraseñas de las cuentas de AD: dentro de dc01, en `C:\raiz\dsrm.txt` y `C:\raiz\cuentas.txt` (solo Administradores).
- Llave WireGuard del router: `%USERPROFILE%\.config\raiz\cor-gw01-wg.key`.

## Supuestos (sin probar: depúralos en tu equipo)
- **`sede.ps1` y `dc01.ps1` no se han ejecutado nunca**, ni siquiera se comprobó su sintaxis con PowerShell. Los primeros errores serán de detalle (comillas, nombres de opciones de VBoxManage).
- El enlace de la ISO de evaluación (`$WinUrl`) puede cambiar. Índice 1 = Standard Evaluation (Server Core); `precarga` muestra los índices de tu ISO.
- `VBoxManage unattended` con `--user=Administrator` pone la contraseña al Administrator integrado y `--install-additions` deja `guestcontrol` funcionando.
- El disco semilla se crea con IMAPI2 (COM de Windows, ISO 9660 + Joliet, etiqueta `cidata`), y cloud-init de Debian lo lee.

## Si algo falla
Tu parte **nunca se ha ejecutado**, así que es normal que salgan errores. Copia el comando y todo lo que salió y mándalo al responsable. Nunca subas contraseñas ni tu llave privada.
