<#
Se ejecuta DENTRO de ben-cor-dc01 (Windows Server 2025) como Administrator, por VBoxManage guestcontrol desde
sedes\cor\sede.ps1. Idempotente: cada paso revisa antes de cambiar. No muestra contrasenas.
  -Paso base     IP fija por MAC, zona horaria, eco ICMP permitido (Gatus) y DNS temporal = router
  -Paso bosque   rol AD DS y bosque ad.litoralcafe.mx / NetBIOS LITORAL (F p.7, p.9); deja C:\raiz\reiniciar.txt
  -Paso post     DNS (reenviador = router de la sede, que conoce int./lab.litoralcafe.mx), unidades por sede,
                 grupos y cuentas de la ficha (mismos uid que el LDAP), cuenta temporal con caducidad
  -Paso validar  pruebas (solo lectura)
#>
param(
  [Parameter(Mandatory = $true)][ValidateSet('base', 'bosque', 'post', 'validar')][string]$Paso,
  [Parameter(Mandatory = $true)][string]$Mac,
  [string]$Ip = '10.10.49.10',
  [string]$Gw = '10.10.49.1',
  [string]$Nas = '10.10.1.12'
)
$ErrorActionPreference = 'Stop'
$Dominio = 'ad.litoralcafe.mx'
$Base = 'DC=ad,DC=litoralcafe,DC=mx'
$script:cambios = 0
function Cambio([string]$m) { Write-Output "CAMBIO: $m"; $script:cambios++ }
function Ok([string]$m) { Write-Output "OK    $m" }
function Nueva-Clave {   # aleatoria y con la complejidad que exige Windows
  $c = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'.ToCharArray()
  return (-join (1..16 | ForEach-Object { $c | Get-Random })) + 'b4M#'
}
function Guardar([string]$Archivo, [string]$Linea) {   # el archivo queda solo para Administradores
  Add-Content -Path $Archivo -Value $Linea
  icacls $Archivo /inheritance:r /grant:r 'BUILTIN\Administrators:(F)' | Out-Null
}
New-Item -ItemType Directory -Force 'C:\raiz' | Out-Null
$nic = Get-NetAdapter | Where-Object { ($_.MacAddress -replace '-', '') -eq $Mac.ToUpper() }
if (-not $nic) { throw "ninguna NIC con MAC $Mac" }

switch ($Paso) {
  'base' {
    $tiene = Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object IPAddress -eq $Ip
    if (-not $tiene) {
      Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
      Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
      Remove-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -Confirm:$false -ErrorAction SilentlyContinue
      New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress $Ip -PrefixLength 24 -DefaultGateway $Gw | Out-Null
      Cambio "IP $Ip/24 via $Gw en $($nic.Name)"
    } else { Ok "IP $Ip" }
    if ((Get-CimInstance Win32_ComputerSystem).DomainRole -lt 4) {
      Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses $Gw
    }
    if ((Get-TimeZone).Id -ne 'Central Standard Time (Mexico)') { Set-TimeZone -Id 'Central Standard Time (Mexico)'; Cambio 'zona horaria de Mexico' }
    if (-not (Get-NetFirewallRule -Name 'RAIZ-ICMP' -ErrorAction SilentlyContinue)) {
      New-NetFirewallRule -Name 'RAIZ-ICMP' -DisplayName 'RAIZ: eco ICMP (monitoreo Gatus)' -Protocol ICMPv4 -IcmpType 8 -Action Allow -Profile Any | Out-Null
      Cambio 'regla de cortafuegos RAIZ-ICMP'
    }
  }
  'bosque' {
    if ((Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4) { Ok "ya es controlador de $Dominio"; break }
    if (-not (Get-WindowsFeature AD-Domain-Services).Installed) {
      Install-WindowsFeature AD-Domain-Services -IncludeManagementTools | Out-Null; Cambio 'rol AD DS'
    }
    $f = 'C:\raiz\dsrm.txt'
    if (Test-Path $f) { $dsrm = Get-Content $f -TotalCount 1 } else { $dsrm = Nueva-Clave; Guardar $f $dsrm }
    Import-Module ADDSDeployment
    Install-ADDSForest -DomainName $Dominio -DomainNetbiosName 'LITORAL' -InstallDns -Force -NoRebootOnCompletion `
      -SafeModeAdministratorPassword (ConvertTo-SecureString $dsrm -AsPlainText -Force) -WarningAction SilentlyContinue | Out-Null
    Remove-Variable dsrm
    Set-Content 'C:\raiz\reiniciar.txt' 'si'
    Cambio "bosque $Dominio (LITORAL); contrasena DSRM en C:\raiz\dsrm.txt, solo Administradores"
  }
  'post' {
    Remove-Item 'C:\raiz\reiniciar.txt' -ErrorAction SilentlyContinue
    # El modulo ActiveDirectory crea la unidad AD: al importarse, y eso ya necesita AD Web Services: si todavia
    # no arranco, el propio Import-Module falla (InitializeDefaultDrives). Se omite la unidad y se espera abajo.
    $env:ADPS_LoadDefaultDrive = 0
    $fin = (Get-Date).AddMinutes(10)
    while ((Get-Service ADWS -ErrorAction SilentlyContinue).Status -ne 'Running') {
      if ((Get-Date) -gt $fin) { throw 'AD Web Services no arranco tras 10 min' }
      Write-Output 'esperando el servicio ADWS...'; Start-Sleep 15
    }
    Import-Module ActiveDirectory, DnsServer
    # Tras el reinicio de la promocion, AD Web Services tarda unos minutos: sin esto los Get-AD* fallan en silencio.
    $fin = (Get-Date).AddMinutes(10)
    while ($true) {
      try { Get-ADDomain -ErrorAction Stop | Out-Null; break } catch {
        if ((Get-Date) -gt $fin) { throw "Active Directory no responde tras 10 min: $_" }
        Write-Output 'esperando a AD Web Services...'; Start-Sleep 15
      }
    }
    $dns = (Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses
    if (($dns -join ',') -ne "127.0.0.1,$Gw") { Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses '127.0.0.1', $Gw; Cambio 'DNS del DC: 127.0.0.1 y el router' }
    # El router de la sede reenvia int./lab.litoralcafe.mx a los DNS internos (con conmutacion) y el resto a Internet.
    # Servicios del DC para las otras sedes y el monitoreo (Gatus en la nube), sin depender del perfil de red de Windows
    if (-not (Get-NetFirewallRule -Name 'RAIZ-AD-TCP' -ErrorAction SilentlyContinue)) {
      New-NetFirewallRule -Name 'RAIZ-AD-TCP' -DisplayName 'RAIZ: AD y DNS desde el laboratorio (TCP)' -Protocol TCP -LocalPort 53, 88, 389, 445, 464, 636 `
        -RemoteAddress 10.0.0.0/8 -Action Allow -Profile Any | Out-Null
      New-NetFirewallRule -Name 'RAIZ-AD-UDP' -DisplayName 'RAIZ: AD y DNS desde el laboratorio (UDP)' -Protocol UDP -LocalPort 53, 88, 389, 464 `
        -RemoteAddress 10.0.0.0/8 -Action Allow -Profile Any | Out-Null
      Cambio 'reglas de cortafuegos RAIZ-AD (solo 10.0.0.0/8)'
    }
    $fw = @((Get-DnsServerForwarder).IPAddress | ForEach-Object { $_.IPAddressToString })
    if (($fw -join ',') -ne $Gw) { Set-DnsServerForwarder -IPAddress $Gw; Cambio "reenviador DNS $Gw" }
    # Unidades por sede (como el arbol LDAP, F p.7)
    $ouRaiz = "OU=Sedes,$Base"
    if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ouRaiz'" -ErrorAction SilentlyContinue)) { New-ADOrganizationalUnit -Name 'Sedes' -Path $Base; Cambio 'OU Sedes' }
    foreach ($s in 'Xalapa', 'Coatepec', 'Huatusco', 'Cordoba', 'Itinerantes', 'Temporales') {
      if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq 'OU=$s,$ouRaiz'" -ErrorAction SilentlyContinue)) { New-ADOrganizationalUnit -Name $s -Path $ouRaiz; Cambio "OU $s" }
    }
    $ouGr = "OU=Grupos,$Base"
    if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$ouGr'" -ErrorAction SilentlyContinue)) { New-ADOrganizationalUnit -Name 'Grupos' -Path $Base; Cambio 'OU Grupos' }
    foreach ($g in 'ti', 'calidad-exportacion', 'planta-coatepec', 'planta-huatusco', 'planta-cordoba') {
      if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) { New-ADGroup -Name $g -GroupScope Global -Path $ouGr; Cambio "grupo $g" }
    }
    # uid:ou:nombre:apellido:grupo (los mismos de configuracion/directorio/remoto.sh)
    $personas = 'rsolis:Xalapa:Renata:Solis:ti', 'imendoza:Coatepec:Ivan:Mendoza:planta-coatepec', 'preyes:Huatusco:Paola:Reyes:planta-huatusco',
                'turibe:Cordoba:Tomas:Uribe:planta-cordoba', 'calidad:Itinerantes:Auditor:Calidad:calidad-exportacion',
                'tmp-cosecha01:Temporales:Temporal:Cosecha:planta-coatepec'
    $cuentas = 'C:\raiz\cuentas.txt'
    foreach ($p in $personas) {
      $u, $ou, $nom, $ape, $g = $p -split ':'
      if (-not (Get-ADUser -Filter "SamAccountName -eq '$u'" -ErrorAction SilentlyContinue)) {
        $pw = Nueva-Clave
        Guardar $cuentas "$u=$pw"
        $extra = @{}
        if ($ou -eq 'Temporales') { $extra.AccountExpirationDate = [datetime]'2027-03-01' }   # vence al terminar febrero (F p.7)
        New-ADUser -Name "$nom $ape" -GivenName $nom -Surname $ape -SamAccountName $u -UserPrincipalName "$u@$Dominio" `
          -Path "OU=$ou,$ouRaiz" -AccountPassword (ConvertTo-SecureString $pw -AsPlainText -Force) -Enabled $true @extra
        Remove-Variable pw
        Cambio "usuario $u (contrasena en $cuentas, solo Administradores)"
      }
      if (-not (Get-ADGroupMember $g | Where-Object SamAccountName -eq $u)) { Add-ADGroupMember $g -Members $u; Cambio "$u en $g" }
    }
    if (-not (Get-ADGroupMember 'Domain Admins' | Where-Object SamAccountName -eq 'rsolis')) { Add-ADGroupMember 'Domain Admins' -Members 'rsolis'; Cambio 'rsolis (TI) administra el dominio' }
  }
  'validar' {
    $f = 0
    function P([string]$d, [scriptblock]$b) { try { if (& $b) { Write-Output "OK    $d" } else { Write-Output "FALLA $d"; $script:f++ } } catch { Write-Output "FALLA $d ($_)"; $script:f++ } }
    P "controlador de dominio de $Dominio" { (Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4 }
    P 'NetBIOS LITORAL' { (Get-ADDomain).NetBIOSName -eq 'LITORAL' }
    P 'DNS del dominio responde' { (Resolve-DnsName $Dominio -Server 127.0.0.1 -ErrorAction Stop).Count -gt 0 }
    P 'resuelve la zona interna (por el router)' { (Resolve-DnsName 'mail.lab.litoralcafe.mx' -Server 127.0.0.1 -ErrorAction Stop).Count -gt 0 }
    P 'unidades por sede' { @(Get-ADOrganizationalUnit -SearchBase "OU=Sedes,$Base" -SearchScope OneLevel -Filter *).Count -eq 6 }
    P '6 personas de la ficha' { @(Get-ADUser -SearchBase "OU=Sedes,$Base" -Filter *).Count -eq 6 }
    P 'cuenta temporal con caducidad' { (Get-ADUser 'tmp-cosecha01' -Properties AccountExpirationDate).AccountExpirationDate -ne $null }
    P 'alcanza el SMB del NAS (Xalapa)' { (Test-NetConnection $Nas -Port 445 -WarningAction SilentlyContinue).TcpTestSucceeded }
    P 'sale a Internet por el router' { (Test-NetConnection 1.1.1.1 -Port 443 -WarningAction SilentlyContinue).TcpTestSucceeded }
    Write-Output "fallos=$f"
    if ($f) { exit 1 }
  }
}
Write-Output "cambios=$script:cambios"
