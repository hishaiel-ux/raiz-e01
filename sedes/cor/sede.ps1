<#
Sede Cordoba (BEN-COR) en un anfitrion WINDOWS con VirtualBox: router Debian (ben-cor-gw01) y Windows Server 2025
con Active Directory ad.litoralcafe.mx / LITORAL (ben-cor-dc01). Equivale a sedes/comun/sede.sh de las sedes Linux.

Uso (PowerShell, desde la raiz del repositorio):
  powershell -ExecutionPolicy Bypass -File sedes\cor\sede.ps1 <accion> [-WinIso C:\ruta\server2025.iso] [-Indice 1]
Acciones:
  requisitos     solo lectura: VirtualBox, ssh.exe, Hyper-V, RAM, disco, llaves, hub.conf
  precarga       imagen Debian 13 (verificada con SHA512) y la ISO de evaluacion de Windows Server 2025 (hazlo en casa)
  redes          red host-only 10.10.49.254/24 sin DHCP
  crear-gw       crea y enciende el router desde la imagen + cloud-init (disco semilla hecho con IMAPI2 de Windows)
  configurar     router: NAT, cortafuegos, DNS y tunel al hub; escribe sedes\cor\wg.pub (haz commit y push)
  crear-dc       instala Windows Server 2025 desatendido (VBoxManage unattended + Guest Additions); 20-40 min
  configurar-dc  IP fija, Active Directory, DNS y cuentas de la ficha (por guestcontrol, sin red); reinicia una vez
  validar        pruebas del router y del DC
  estado         VMs, tunel y alcance
  encender | apagar | ruta (rutas del anfitrion hacia el laboratorio; consola de administrador)
  todo           requisitos precarga redes crear-gw configurar crear-dc configurar-dc estado
Supuestos (ver sedes\cor\LEEME.md): VirtualBox >= 7.1 con Guest Additions ISO, OpenSSH de Windows (ssh.exe/scp.exe),
llave en %USERPROFILE%\.ssh\id_ed25519.pub y Hyper-V apagado mientras se usa el laboratorio.
#>
param(
  [Parameter(Position = 0)][string]$Accion = 'ayuda',
  [string]$WinIso = '',
  [int]$Indice = 1          # 1 = Standard Evaluation (Server Core); 2 = con escritorio (mas RAM y disco)
)
# 'Continue' a proposito: en Windows PowerShell 5.1, con 'Stop', cualquier linea que un programa escriba en stderr
# (VBoxManage muestra el progreso por ahi) se vuelve un error fatal. Los fallos se revisan con $LASTEXITCODE.
$ErrorActionPreference = 'Continue'
Set-StrictMode -Version 2

$Aqui  = $PSScriptRoot
$Sedes = Split-Path $Aqui -Parent
$Raiz  = Split-Path $Sedes -Parent

function Leer-Conf([string]$Ruta) {
  $h = @{}
  if (-not (Test-Path $Ruta)) { return $h }
  foreach ($l in Get-Content $Ruta) {
    if ($l -match '^\s*([A-Za-z_][A-Za-z0-9_]*)=([^#]*)') { $h[$Matches[1]] = $Matches[2].Trim() }
  }
  return $h
}
$RedConf  = Leer-Conf "$Sedes\red.conf"
$Conf = Leer-Conf "$Aqui\sede.conf"
$Hub  = Leer-Conf "$Sedes\nube\hub.conf"

$RED     = $Conf.RED
$HostIp  = "$RED.254"
$GwIp    = "$RED.1"
$DcIp    = "$RED.10"
$GW      = "$($Conf.PREFIJO)-gw01"
$DC      = "$($Conf.PREFIJO)-dc01"
$WgIp    = $RedConf["WG_$($Conf.SEDE)"]
$Sitio   = $RedConf["SITIO_$($Conf.SEDE)"]
$Img     = Join-Path $env:USERPROFILE 'raiz-imagenes'
$Cfg     = Join-Path $env:USERPROFILE '.config\raiz'
$KH      = Join-Path $env:USERPROFILE '.ssh\known_hosts_raiz_sedes'
$BaseVdi = Join-Path $Img "$($RedConf.DEBIAN_IMG).vdi"
$AdminPw = Join-Path $Cfg 'cor-dc01-admin.txt'
# ISO de evaluacion (en-US). Si el enlace deja de funcionar: descargala del Evaluation Center y pasa -WinIso.
$WinUrl  = 'https://go.microsoft.com/fwlink/?linkid=2293312&clcid=0x409&culture=en-us&country=us'
if (-not $WinIso) { $WinIso = Join-Path $Img 'WindowsServer2025-eval.iso' }

$VBox = @("$env:VBOX_MSI_INSTALL_PATH\VBoxManage.exe", "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe") |
  Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1

function Morir([string]$m) { Write-Host "ERROR: $m" -ForegroundColor Red; exit 1 }
function Paso([string]$m) { Write-Host ""; Write-Host "== $m" }
function VB {
  if (-not $VBox) { Morir 'no encuentro VBoxManage.exe (instala VirtualBox)' }
  $salida = & $VBox @args 2>&1
  if ($LASTEXITCODE -ne 0) { Morir "VBoxManage $($args -join ' ') fallo:`n$($salida | Out-String)" }
  return $salida
}
function VB-Silencioso { if ($VBox) { & $VBox @args 2>&1 | Out-Null; return ($LASTEXITCODE -eq 0) }; return $false }
function Escribir-Texto([string]$Ruta, [string]$Texto) {     # UTF-8 sin BOM y saltos LF (lo lee Linux)
  [IO.File]::WriteAllText($Ruta, ($Texto -replace "`r`n", "`n"), (New-Object Text.UTF8Encoding $false))
}
function Proteger([string]$Ruta) { icacls $Ruta /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null }

function Existe([string]$Vm) { VB-Silencioso showvminfo $Vm }
function Info([string]$Vm, [string]$Clave) {
  $l = (& $VBox showvminfo $Vm --machinereadable 2>$null) | Where-Object { $_ -like "$Clave=*" } | Select-Object -First 1
  if ($l) { return ($l -replace "^$Clave=", '').Trim('"') } else { return '' }
}
function Estado([string]$Vm) { if (Existe $Vm) { Info $Vm 'VMState' } else { 'no existe' } }
function Mac([string]$Vm, [int]$N) { ((Info $Vm "macaddress$N").ToLower() -replace '(..)(?!$)', '$1:') }
function Carpeta-VMs { ((VB list systemproperties) | Where-Object { $_ -like 'Default machine folder:*' }) -replace '^Default machine folder:\s*', '' }
function Mac-Nueva { '080027' + ('{0:X6}' -f (Get-Random -Maximum 0xFFFFFF)) }
function Con-Puntos([string]$m) { ($m.ToLower() -replace '(..)(?!$)', '$1:') }

# ---------- SSH (OpenSSH de Windows) ----------
# "~/": ssh lo expande solo. Con la ruta completa, un usuario con espacios (C:\Users\Juan Perez) la romperia: ssh
# separa UserKnownHostsFile por espacios. $KH (ruta completa) queda para ssh-keygen -R -f.
$SshO = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=8', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'UserKnownHostsFile=~/.ssh/known_hosts_raiz_sedes')
function En-Ip([string]$Ip, [string]$Cmd) {
  $s = & ssh.exe @SshO "raizadmin@$Ip" $Cmd 2>&1
  if ($LASTEXITCODE -ne 0) { throw "ssh $Ip fallo: $($s | Out-String)" }
  return $s
}
function Script-En([string]$Ip, [string]$Local, [string]$Entorno) {
  # Copia el script con saltos LF (Git en Windows puede haberlo dejado en CRLF) y lo ejecuta como root.
  $tmp = Join-Path $env:TEMP ("raiz-" + [IO.Path]::GetFileName($Local))
  Escribir-Texto $tmp ([IO.File]::ReadAllText($Local))
  & scp.exe @SshO -q $tmp "raizadmin@${Ip}:/tmp/raiz-script.sh"
  if ($LASTEXITCODE -ne 0) { Morir "scp a $Ip fallo" }
  Remove-Item $tmp
  & ssh.exe @SshO "raizadmin@$Ip" "sudo -n env $Entorno bash /tmp/raiz-script.sh; r=`$?; rm -f /tmp/raiz-script.sh; exit `$r"
  if ($LASTEXITCODE -ne 0) { Morir "el script $([IO.Path]::GetFileName($Local)) fallo en $Ip" }
}
function Esperar-Ssh([string]$Ip, [int]$Min, [string]$Vm) {
  $fin = (Get-Date).AddMinutes($Min)
  while ((Get-Date) -lt $fin) {
    if ((Estado $Vm) -ne 'running') { Morir "$Vm no esta encendida" }
    & ssh.exe @SshO "raizadmin@$Ip" true 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Host "$(Get-Date -Format T) esperando SSH en $Ip..."
    Start-Sleep 10
  }
  Morir "sin SSH en $Ip tras $Min min (consola: $(Split-Path (Info $Vm 'CfgFile'))\consola.log)"
}

function Llaves {
  $f = @(Get-ChildItem "$Sedes\llaves\*.pub" -ErrorAction SilentlyContinue | ForEach-Object FullName)
  $f += @("$env:USERPROFILE\.ssh\id_ed25519.pub", "$env:USERPROFILE\.ssh\id_rsa.pub")
  $f | Where-Object { Test-Path $_ } | ForEach-Object { (Get-Content $_ -TotalCount 1).Trim() } |
    Where-Object { $_ -match '^(ssh-(ed25519|rsa)|ecdsa-sha2-\S+) [A-Za-z0-9+/=]+' } | Sort-Object -Unique
}

# ---------- Disco semilla de cloud-init (ISO 9660 + Joliet, etiqueta cidata) con IMAPI2 de Windows ----------
if (-not ('RaizIso' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.IO; using System.Runtime.InteropServices.ComTypes;
public static class RaizIso {
  public static void Guardar(string ruta, object flujo, int bloque, int bloques) {
    IStream s = (IStream)flujo; byte[] b = new byte[bloque];
    using (FileStream o = File.Create(ruta)) { for (int i = 0; i < bloques; i++) { s.Read(b, bloque, IntPtr.Zero); o.Write(b, 0, bloque); } }
  }
}
'@
}
function Nueva-Semilla([string]$Dir, [string]$Iso) {
  $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
  $fsi.FileSystemsToCreate = 3          # ISO9660 + Joliet (Linux lee los nombres largos por Joliet)
  $fsi.VolumeName = 'cidata'
  $fsi.Root.AddTree($Dir, $false)
  $r = $fsi.CreateResultImage()
  [RaizIso]::Guardar($Iso, $r.ImageStream, $r.BlockSize, $r.TotalBlocks)
}

function Red-HostOnly {
  $nombre = $null
  foreach ($l in (VB list hostonlyifs)) {
    if ($l -match '^Name:\s+(.+)$') { $nombre = $Matches[1].Trim() }
    if ($l -match '^IPAddress:\s+(\S+)' -and $Matches[1] -eq $HostIp) { return $nombre }
  }
  return $null
}

# ================= acciones =================
function Requisitos {
  $f = 0
  if ($VBox) { Write-Host "OK    VirtualBox $(& $VBox --version)" } else { Write-Host 'FALTA VirtualBox'; $f = 1 }
  foreach ($c in 'ssh.exe', 'scp.exe') { if (Get-Command $c -ErrorAction SilentlyContinue) { Write-Host "OK    $c" } else { Write-Host "FALTA $c (Configuracion > Aplicaciones > Caracteristicas opcionales > Cliente OpenSSH)"; $f = 1 } }
  if ((Get-CimInstance Win32_ComputerSystem).HypervisorPresent) {
    Write-Host 'AVISO Hyper-V/WSL2/Docker Desktop activos: VirtualBox ira muy lento (tortuga). Para el laboratorio, en consola de administrador:'
    Write-Host '      bcdedit /set hypervisorlaunchtype off   (y reinicia; para volver: bcdedit /set hypervisorlaunchtype auto)'
  } else { Write-Host 'OK    sin hipervisor de Windows activo' }
  $libre = [int]((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1024)
  $pide = [int]$Conf.DC_RAM + 384
  if ($libre -ge $pide + 1024) { Write-Host "OK    RAM: $libre MB libres, la sede pide $pide MB" } else { Write-Host "AVISO RAM: $libre MB libres y la sede pide $pide MB (+1 GB)" }
  $unidad = (Split-Path (Carpeta-VMs) -Qualifier)
  $gb = [math]::Round((Get-PSDrive ($unidad.TrimEnd(':'))).Free / 1GB)
  Write-Host "INFO  disco libre en ${unidad}: $gb GB (se usan ~20 GB: Server Core ~12, router ~2, ISO 6 que puedes borrar al terminar)"
  if (@(Llaves).Count -gt 0) { Write-Host "OK    $(@(Llaves).Count) llave(s) SSH" } else { Write-Host 'FALTA llave SSH: ssh-keygen -t ed25519'; $f = 1 }
  if (Test-Path $BaseVdi) { Write-Host "OK    imagen base $BaseVdi" } else { Write-Host 'AVISO falta la imagen base: sede.ps1 precarga' }
  if (Test-Path $WinIso) { Write-Host "OK    ISO de Windows $WinIso" } else { Write-Host 'AVISO falta la ISO de Windows Server 2025: sede.ps1 precarga (o -WinIso)' }
  if ($Hub.HUB_PUBKEY) { Write-Host "OK    hub $($Hub.HUB_ENDPOINT)" } else { Write-Host 'AVISO falta sedes\nube\hub.conf (lo publica el responsable de la nube)' }
  if ($f) { Morir 'faltan requisitos' }
}

function Descargar([string]$Url, [string]$Destino) {
  # curl.exe viene con Windows 10/11: reanuda (-C -) si el Wi-Fi se corta. Si no esta, Invoke-WebRequest.
  if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
    & curl.exe -fL --retry 3 -C - -o $Destino $Url
    if ($LASTEXITCODE -ne 0) { Morir "descarga fallida: $Url" }
  } else { Invoke-WebRequest $Url -OutFile $Destino }
}

function Precarga {
  New-Item -ItemType Directory -Force $Img | Out-Null
  $ProgressPreference = 'SilentlyContinue'      # Invoke-WebRequest es 10x mas lento con la barra de progreso
  if (-not (Test-Path $BaseVdi)) {
    $raw = Join-Path $Img "$($RedConf.DEBIAN_IMG).raw"
    Paso "imagen Debian ($($RedConf.DEBIAN_URL)/$($RedConf.DEBIAN_IMG).raw, ~3 GB; en Windows se usa .raw porque tar.exe no siempre abre .xz)"
    Descargar "$($RedConf.DEBIAN_URL)/$($RedConf.DEBIAN_IMG).raw" $raw
    # Debian sirve SHA512SUMS sin Content-Type: Invoke-WebRequest devuelve bytes, no texto.
    $web = Invoke-WebRequest "$($RedConf.DEBIAN_URL)/SHA512SUMS" -UseBasicParsing
    $txt = if ($web.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($web.Content) } else { [string]$web.Content }
    $sumas = $txt -split "\r?\n"
    $esperada = ($sumas | Where-Object { $_ -match "\s$([regex]::Escape($RedConf.DEBIAN_IMG)).raw$" }) -replace '\s.*$', ''
    if (-not $esperada) { Morir 'SHA512SUMS no lista la imagen' }
    if ((Get-FileHash $raw -Algorithm SHA512).Hash.ToLower() -ne $esperada.ToLower()) { Remove-Item $raw; Morir 'SHA512 no coincide: archivo borrado' }
    Write-Host 'OK    SHA512 verificada'
    VB convertfromraw $raw $BaseVdi --format VDI | Out-Null
    Remove-Item $raw
    Write-Host "OK    disco base $BaseVdi"
  } else { Write-Host "OK    ya existe $BaseVdi" }
  if (-not (Test-Path $WinIso)) {
    Paso 'ISO de evaluacion de Windows Server 2025 (~6 GB, 180 dias de uso)'
    Descargar $WinUrl $WinIso
  }
  Write-Host "OK    ISO de Windows $WinIso"
  VB unattended detect --iso=$WinIso --machine-readable | Where-Object { $_ -match 'ImageIndex|OSType|Languages|Version' } | ForEach-Object { "      $_" }
}

function Redes {
  $n = Red-HostOnly
  if (-not $n) {
    $s = VB hostonlyif create
    $n = ([regex]::Match(($s | Out-String), "Interface '([^']+)'")).Groups[1].Value
    if (-not $n) { Morir 'no pude crear la red host-only' }
    VB hostonlyif ipconfig $n --ip $HostIp --netmask 255.255.255.0 | Out-Null
    Write-Host "CAMBIO red host-only '$n' = $HostIp/24"
  } else { Write-Host "OK    red host-only '$n' = $HostIp/24" }
  if ((VB list dhcpservers | Out-String) -match [regex]::Escape("HostInterfaceNetworking-$n")) {
    VB dhcpserver remove --interface=$n | Out-Null; Write-Host 'CAMBIO DHCP de VirtualBox quitado'
  }
}

function Crear-Gw {
  if (Existe $GW) { Write-Host "OK    $GW ya existe ($(Estado $GW))"; return }
  if (-not (Test-Path $BaseVdi)) { Morir 'falta la imagen base: sede.ps1 precarga' }
  $hostif = Red-HostOnly; if (-not $hostif) { Morir 'falta la red: sede.ps1 redes' }
  $car = Carpeta-VMs; $dir = Join-Path $car $GW
  Paso "creando $GW (384 MB, 1 CPU)"
  VB createvm --name $GW --ostype Debian_64 --basefolder $car --register | Out-Null
  VB clonemedium disk $BaseVdi "$dir\$GW.vdi" --format VDI | Out-Null
  VB modifymedium disk "$dir\$GW.vdi" --resize 8192 | Out-Null
  $lan = Mac-Nueva; $nat = Mac-Nueva
  VB modifyvm $GW --memory 384 --cpus 1 --ioapic on --rtc-use-utc on --graphicscontroller vmsvga --vram 16 --audio-enabled off `
    --boot1 disk --boot2 none --boot3 none --boot4 none --uart1 0x3F8 4 --uart-mode1 file "$dir\consola.log" `
    --nic1 hostonly --hostonlyadapter1 $hostif --nictype1 virtio --macaddress1 $lan `
    --nic2 nat --nictype2 virtio --macaddress2 $nat | Out-Null
  VB storagectl $GW --name SATA --add sata --controller IntelAhci --portcount 2 --hostiocache on | Out-Null
  VB storageattach $GW --storagectl SATA --port 0 --device 0 --type hdd --medium "$dir\$GW.vdi" --nonrotational on | Out-Null
  # Semilla: usuario raizadmin con las llaves del equipo, IP fija en la LAN y DHCP en la NAT
  $d = Join-Path $env:TEMP "raiz-semilla-$GW"; Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue; New-Item -ItemType Directory $d | Out-Null
  Escribir-Texto "$d\meta-data" "instance-id: $GW-$(Get-Date -Format yyyyMMddHHmmss)`nlocal-hostname: $GW`n"
  Escribir-Texto "$d\network-config" @"
version: 2
ethernets:
  lan:
    match: {macaddress: "$(Con-Puntos $lan)"}
    addresses: [$GwIp/24]
  nat:
    match: {macaddress: "$(Con-Puntos $nat)"}
    dhcp4: true
"@
  $u = "#cloud-config`nhostname: $GW`nfqdn: $GW.int.litoralcafe.mx`nmanage_etc_hosts: true`ntimezone: America/Mexico_City`nssh_pwauth: false`ndisable_root: true`npackage_update: false`nusers:`n  - name: raizadmin`n    groups: [sudo]`n    shell: /bin/bash`n    sudo: `"ALL=(ALL) NOPASSWD:ALL`"`n    lock_passwd: true`n    ssh_authorized_keys:`n"
  foreach ($k in Llaves) { $u += "      - `"$k`"`n" }
  Escribir-Texto "$d\user-data" $u
  Nueva-Semilla $d "$dir\semilla.iso"
  Remove-Item -Recurse -Force $d
  VB storageattach $GW --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$dir\semilla.iso" | Out-Null
  & ssh-keygen.exe -R $GwIp -f $KH 2>$null | Out-Null
  VB startvm $GW --type headless | Out-Null
  Write-Host "CAMBIO $GW creada y encendida"
  Esperar-Ssh $GwIp 10 $GW
  En-Ip $GwIp 'cloud-init status --wait >/dev/null 2>&1; s=$?; [ $s -eq 0 ] || [ $s -eq 2 ]' | Out-Null
  # El invitado bloquea la bandeja: --forceunmount. Solo se borra el ISO si se expulso (puesto y borrado, la VM no arranca).
  if (VB-Silencioso storageattach $GW --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive --forceunmount) {
    VB-Silencioso closemedium dvd "$dir\semilla.iso" | Out-Null; Remove-Item "$dir\semilla.iso" -ErrorAction SilentlyContinue
  } else { Write-Host "AVISO no pude expulsar la semilla de $GW (queda puesta; no estorba)" }
  Write-Host "OK    $GW lista en $GwIp"
}

function Configurar {
  Paso "router $GW"
  $respaldo = Join-Path $Cfg 'cor-gw01-wg.key'
  if (Test-Path $respaldo) {
    & scp.exe @SshO -q $respaldo "raizadmin@${GwIp}:/tmp/raiz-wg.key"
  }
  $e = "RED=$RED SITIO=$Sitio WG_IP=$WgIp LAN_MAC=$(Mac $GW 1) NAT_MAC=$(Mac $GW 2) DNS_INTERNOS=$($RedConf.DNS_INTERNOS) " +
       "DNS_AD=$($RedConf.DNS_AD) DNS_EXTERNOS=$($RedConf.DNS_EXTERNOS) WG_MTU=$($RedConf.WG_MTU) HUB_ENDPOINT=$($Hub.HUB_ENDPOINT) HUB_PUBKEY=$($Hub.HUB_PUBKEY)"
  Script-En $GwIp "$Sedes\comun\configurar-gw.sh" $e
  if (-not (Test-Path $respaldo)) {
    New-Item -ItemType Directory -Force $Cfg | Out-Null
    $k = (En-Ip $GwIp 'sudo -n cat /etc/wireguard/raiz.key' | Out-String).Trim()
    Escribir-Texto $respaldo "$k`n"; Proteger $respaldo
    Write-Host "CAMBIO respaldo de la llave WireGuard en $respaldo (solo tu usuario; no va a Git)"
  }
  $pub = (En-Ip $GwIp "sudo -n sh -c 'wg pubkey < /etc/wireguard/raiz.key'" | Out-String).Trim()
  $f = "$Aqui\wg.pub"
  if (-not (Test-Path $f) -or (Get-Content $f -Raw).Trim() -ne $pub) {
    Escribir-Texto $f "$pub`n"
    Write-Host 'CAMBIO sedes\cor\wg.pub: haz commit y push para que el hub te agregue (git add sedes/cor/wg.pub)'
  } else { Write-Host 'OK    sedes\cor\wg.pub al dia' }
}

function Contrasena-Admin {
  if (Test-Path $AdminPw) { return }
  New-Item -ItemType Directory -Force $Cfg | Out-Null
  $c = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'.ToCharArray()
  $p = (-join (1..16 | ForEach-Object { $c | Get-Random })) + 'a7K!'   # cumple la complejidad de Windows
  Escribir-Texto $AdminPw $p; Proteger $AdminPw
  Write-Host "CAMBIO contrasena de Administrator en $AdminPw (solo tu usuario; no se muestra)"
}

function GC-Run([string[]]$Argumentos, [int]$TimeoutMin = 30) {
  # guestcontrol no necesita red: entra por las Guest Additions. Credencial desde archivo, nunca en la linea.
  & $VBox guestcontrol $DC run --username Administrator --passwordfile $AdminPw --wait-stdout --wait-stderr `
    --timeout ($TimeoutMin * 60000) --exe 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -- `
    powershell.exe -NoProfile -ExecutionPolicy Bypass @Argumentos 2>&1 | ForEach-Object { Write-Host $_ }
  return $LASTEXITCODE
}
function Esperar-Invitado([int]$Min) {
  $fin = (Get-Date).AddMinutes($Min)
  while ((Get-Date) -lt $fin) {
    & $VBox guestcontrol $DC run --username Administrator --passwordfile $AdminPw --wait-stdout --timeout 30000 `
      --exe 'C:\Windows\System32\cmd.exe' -- cmd.exe /c ver 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Host "$(Get-Date -Format T) esperando a Windows (instalacion o reinicio)..."
    Start-Sleep 30
  }
  Morir "Windows no responde a guestcontrol tras $Min min (abre la VM en VirtualBox para ver la pantalla)"
}

function Crear-Dc {
  if (Existe $DC) { Write-Host "OK    $DC ya existe ($(Estado $DC))"; return }
  if (-not (Test-Path $WinIso)) { Morir "falta la ISO $WinIso (precarga o -WinIso)" }
  $hostif = Red-HostOnly; if (-not $hostif) { Morir 'falta la red: sede.ps1 redes' }
  Contrasena-Admin
  $car = Carpeta-VMs; $dir = Join-Path $car $DC
  Paso "creando $DC (Windows Server 2025, indice $Indice, $($Conf.DC_RAM) MB)"
  VB createvm --name $DC --ostype Windows2025_64 --basefolder $car --register | Out-Null
  VB modifyvm $DC --memory $Conf.DC_RAM --cpus $Conf.DC_CPUS --ioapic on --graphicscontroller vboxsvga --vram 64 `
    --audio-enabled off --clipboard-mode disabled --nic1 hostonly --hostonlyadapter1 $hostif --nictype1 82540EM | Out-Null
  VB createmedium disk --filename "$dir\$DC.vdi" --size ([int]$Conf.DC_DISCO_GB * 1024) | Out-Null
  VB storagectl $DC --name SATA --add sata --controller IntelAhci --portcount 3 --hostiocache on | Out-Null
  VB storageattach $DC --storagectl SATA --port 0 --device 0 --type hdd --medium "$dir\$DC.vdi" --nonrotational on | Out-Null
  VB storageattach $DC --storagectl SATA --port 1 --device 0 --type dvddrive --medium emptydrive | Out-Null
  # Administrator con la contrasena del archivo; Guest Additions para configurar sin red (guestcontrol).
  VB unattended install $DC --iso=$WinIso --image-index=$Indice --user=Administrator --user-password-file=$AdminPw --admin-password-file=$AdminPw `
    --full-user-name=Administrator --hostname="$DC.ad.litoralcafe.mx" --install-additions --country=MX --start-vm=headless | Out-Null
  Write-Host "CAMBIO $DC instalandose (20-40 min). Se espera a que responda..."
  Esperar-Invitado 90
  Write-Host "OK    $DC instalada"
}

function Configurar-Dc {
  if ((Estado $DC) -ne 'running') { Morir "$DC no esta encendida" }
  Esperar-Invitado 15
  $guion = Join-Path $env:TEMP 'raiz-dc01.ps1'
  Copy-Item "$Aqui\dc01.ps1" $guion -Force
  & $VBox guestcontrol $DC mkdir --username Administrator --passwordfile $AdminPw --parents 'C:\raiz' | Out-Null
  & $VBox guestcontrol $DC copyto --username Administrator --passwordfile $AdminPw --target-directory 'C:\raiz\' $guion | Out-Null
  if ($LASTEXITCODE -ne 0) { Morir 'no pude copiar dc01.ps1 al invitado' }
  $comun = @('-File', 'C:\raiz\raiz-dc01.ps1', '-Mac', ((Info $DC 'macaddress1')), '-Ip', $DcIp, '-Gw', $GwIp)
  Paso "$DC base (IP, zona horaria, ICMP)"
  if ((GC-Run ($comun + @('-Paso', 'base'))) -ne 0) { Morir 'fallo el paso base' }
  Paso "$DC bosque ad.litoralcafe.mx / LITORAL"
  $s = GC-Run ($comun + @('-Paso', 'bosque')) 45
  if ($s -ne 0) { Morir 'fallo la promocion a controlador de dominio' }
  # Si el paso bosque promovio, Windows necesita reiniciar; guestcontrol pierde la sesion: se reinicia desde VirtualBox.
  $rol = & $VBox guestcontrol $DC run --username Administrator --passwordfile $AdminPw --wait-stdout --exe 'C:\Windows\System32\cmd.exe' -- cmd.exe /c 'type C:\raiz\reiniciar.txt 2>nul'
  if (($rol | Out-String) -match 'si') {
    Write-Host 'reiniciando para terminar la promocion...'
    VB controlvm $DC acpipowerbutton | Out-Null
    $fin = (Get-Date).AddMinutes(10); while ((Estado $DC) -eq 'running' -and (Get-Date) -lt $fin) { Start-Sleep 10 }
    if ((Estado $DC) -eq 'running') { VB controlvm $DC poweroff | Out-Null; Start-Sleep 5 }
    VB startvm $DC --type headless | Out-Null
    Esperar-Invitado 30
  }
  Paso "$DC post (DNS, unidades por sede, cuentas de la ficha)"
  if ((GC-Run ($comun + @('-Paso', 'post'))) -ne 0) { Morir 'fallo el paso post' }
}

function Validar {
  Alcance
  if ((Estado $DC) -eq 'running') {
    Paso "pruebas de $DC"
    $null = GC-Run @('-File', 'C:\raiz\raiz-dc01.ps1', '-Paso', 'validar', '-Mac', (Info $DC 'macaddress1'), '-Ip', $DcIp, '-Gw', $GwIp)
  }
}

function Alcance {
  if ((Estado $GW) -ne 'running') { Write-Host "--    $GW apagada"; return }
  # Solo comillas simples: Windows PowerShell 5.1 no escapa las comillas dobles internas al pasar argumentos a
  # ssh.exe, y el comando llegaria roto. ('' dentro de una cadena simple de PowerShell es una comilla simple.)
  $c = 'hs=$(sudo -n wg show wg0 latest-handshakes 2>/dev/null | awk ''{print $2}''); ' +
       'if [ ${hs:-0} -gt 0 ]; then printf ''OK    tunel: handshake hace %s s\n'' $(( $(date +%s) - hs )); else echo FALLA tunel sin handshake; fi; ' +
       'for d in HUBIP:hub 10.10.1.1:xalapa 10.10.17.1:coatepec 10.10.33.1:huatusco DCIP:dc01; do ' +
       'if ping -c1 -W3 ${d%%:*} >/dev/null 2>&1; then printf ''OK    alcanza %s\n'' ${d#*:}; else printf -- ''--    no alcanza %s\n'' ${d#*:}; fi; done'
  $c = $c.Replace('HUBIP', $RedConf.HUB_IP).Replace('DCIP', $DcIp)
  En-Ip $GwIp $c
}

function Estado-Sede {
  Paso "VMs de $($Conf.NOMBRE)"
  foreach ($v in @(@($GW, $GwIp), @($DC, $DcIp))) { '  {0,-16} {1,-10} {2}' -f $v[0], (Estado $v[0]), $v[1] }
  Paso 'alcance desde el router'
  try { Alcance } catch { Write-Host "--    $_" }
}

function Encender {
  Redes
  foreach ($v in $GW, $DC) { if ((Existe $v) -and (Estado $v) -ne 'running') { VB startvm $v --type headless | Out-Null; Write-Host "encendida $v"; Start-Sleep 5 } }
  Esperar-Ssh $GwIp 5 $GW
  Estado-Sede
}
function Apagar {
  foreach ($v in $DC, $GW) { if ((Estado $v) -eq 'running') { VB controlvm $v acpipowerbutton | Out-Null; Write-Host "apagando $v"; Start-Sleep 20 } }
}
function Ruta {
  $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  if (-not $admin) { Morir "abre PowerShell como administrador para 'ruta'" }
  foreach ($r in @(@('10.10.0.0', '255.255.0.0'), @('10.20.0.0', '255.255.0.0'))) {
    route.exe -p add $r[0] mask $r[1] $GwIp | Out-Null
    Write-Host "OK    ruta $($r[0])/16 via $GwIp (persistente)"
  }
}

switch ($Accion) {
  'requisitos'    { Requisitos }
  'precarga'      { Precarga }
  'redes'         { Redes }
  'crear-gw'      { Crear-Gw }
  'configurar'    { Configurar }
  'crear-dc'      { Crear-Dc }
  'configurar-dc' { Configurar-Dc }
  'validar'       { Validar }
  'estado'        { Estado-Sede }
  'encender'      { Encender }
  'apagar'        { Apagar }
  'ruta'          { Ruta }
  'todo'          { $t0 = Get-Date; Requisitos; Precarga; Redes; Crear-Gw; Configurar; Crear-Dc; Configurar-Dc; Estado-Sede
                    Write-Host "sede $($Conf.NOMBRE) completa en $([int]((Get-Date) - $t0).TotalMinutes) min" }
  default         { Get-Help $PSCommandPath -Full | Out-String | Write-Host }
}
