# PulsoPC - Optimizacion Fortnite 100%. Todo reversible con copia previa.
# Copia el registro y la configuracion de Fortnite y genera un Deshacer-Fortnite.cmd.
[CmdletBinding()]
param([switch]$Simular)

$ErrorActionPreference = 'Stop'
$script:Version = '1.0'
$script:DataRoot = Join-Path $env:LOCALAPPDATA 'PulsoPC'
$script:Simular = [bool]$Simular
$script:LogFile = $null
$script:Backup = $null
$script:JournalFile = $null
$script:Journal = @()
$script:Done = New-Object System.Collections.Generic.List[string]
$script:Fail = New-Object System.Collections.Generic.List[string]
$script:PowerOriginal = $null
$script:PowerNew = $null
$script:PowerActivatedOnly = $false
$script:DefenderAdded = @()
$script:ConfigCopies = @()
$script:Fortnite = $null
$script:FortniteConfig = $null
$script:ScreenW = 1920
$script:ScreenH = 1080
$script:RebootNeeded = $false

$script:BackupKeys = @(
    'HKCU:\System\GameConfigStore'
    'HKCU:\Software\Microsoft\GameBar'
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
    'HKCU:\Control Panel\Mouse'
    'HKCU:\Control Panel\Keyboard'
    'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'
    'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
    'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
    'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'
    'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
    'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\FortniteClient-Win64-Shipping.exe'
    'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched'
    'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
)

function Write-Ok([string]$Text) { Write-Host ('   OK   ' + $Text) -ForegroundColor Green }
function Write-Bad([string]$Text) { Write-Host ('   !    ' + $Text) -ForegroundColor Red }
function Write-Note([string]$Text) { Write-Host ('   -    ' + $Text) -ForegroundColor Yellow }
function Write-Step([string]$Text) { Write-Host ''; Write-Host ('>> ' + $Text) -ForegroundColor Cyan }
function Write-Log([string]$Text) {
    if ($script:LogFile) { Add-Content -LiteralPath $script:LogFile -Value ((Get-Date -Format o) + ' | ' + $Text) -Encoding UTF8 }
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Elevated {
    Write-Host ''
    Write-Host 'Se necesitan permisos de administrador. Acepta el aviso de Windows.' -ForegroundColor Yellow
    $argLine = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    if ($script:Simular) { $argLine = $argLine + ' -Simular' }
    try {
        Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $argLine -Verb RunAs | Out-Null
    } catch {
        Write-Host ('No se pudo pedir elevacion: ' + $_.Exception.Message) -ForegroundColor Red
        [void](Read-Host 'Pulsa Enter para salir')
    }
    exit 0
}

# ---------- Copia de seguridad ----------
function Save-Journal {
    if (-not $script:JournalFile) { return }
    $json = ConvertTo-Json -InputObject @($script:Journal) -Depth 6
    [IO.File]::WriteAllText($script:JournalFile, $json, (New-Object Text.UTF8Encoding($false)))
}

function Save-Original([string]$Path, [string]$Name) {
    foreach ($e in $script:Journal) {
        if ($e.Path -eq $Path -and $e.Name -eq $Name) { return }
    }
    $state = [pscustomobject]@{ Path=$Path; Name=$Name; KeyExisted=$false; Existed=$false; Kind=$null; Value=$null }
    if (Test-Path -LiteralPath $Path) {
        $key = Get-Item -LiteralPath $Path
        $state.KeyExisted = $true
        if ($key.GetValueNames() -contains $Name) {
            $state.Existed = $true
            $state.Kind = $key.GetValueKind($Name).ToString()
            $state.Value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    }
    $script:Journal = @($script:Journal) + @($state)
    Save-Journal
}

function New-Backup {
    Write-Step 'Copia de seguridad (esto va primero)'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $folder = Join-Path $script:DataRoot ('Copias\Fortnite-' + $stamp)
    [void](New-Item -ItemType Directory -Path (Join-Path $folder 'registro') -Force)
    [void](New-Item -ItemType Directory -Path (Join-Path $folder 'config') -Force)
    $script:Backup = $folder
    $script:JournalFile = Join-Path $folder 'journal.json'
    [IO.File]::WriteAllText($script:JournalFile, '[]', (New-Object Text.UTF8Encoding($false)))

    $exported = 0
    foreach ($key in $script:BackupKeys) {
        if (-not (Test-Path -LiteralPath $key)) { continue }
        $native = $key.Replace('HKCU:\', 'HKCU\').Replace('HKLM:\', 'HKLM\')
        $name = ($key -replace '^(HKCU|HKLM):\\', '') -replace '[\\/:*?"<>| ]', '_'
        $file = Join-Path (Join-Path $folder 'registro') ($name + '.reg')
        & reg.exe export $native $file /y 2>&1 | Out-Null
        if (Test-Path -LiteralPath $file) { $exported++ }
    }
    Write-Ok ('Registro exportado: ' + $exported + ' claves .reg')

    if ($script:FortniteConfig -and (Test-Path -LiteralPath $script:FortniteConfig)) {
        $dest = Join-Path (Join-Path $folder 'config') 'GameUserSettings.ini'
        Copy-Item -LiteralPath $script:FortniteConfig -Destination $dest -Force
        $script:ConfigCopies = @([pscustomobject]@{ Name='GameUserSettings.ini'; Dest=$script:FortniteConfig })
        Write-Ok 'GameUserSettings.ini copiado'
    }

    try {
        Checkpoint-Computer -Description ('PulsoPC Fortnite ' + $stamp) -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
        Write-Ok 'Punto de restauracion creado'
        Write-Log 'Punto de restauracion creado'
    } catch {
        Write-Note ('Sin punto de restauracion: ' + $_.Exception.Message)
        Write-Log ('Punto de restauracion no creado: ' + $_.Exception.Message)
    }
    Write-Log ('Carpeta de copia: ' + $folder)
}

function Write-Undo {
    if ($script:Simular -or -not $script:Backup) { return }

    $powerLines = @()
    if ($script:PowerOriginal -and ($script:PowerNew -or $script:PowerActivatedOnly)) {
        $powerLines += ("& `$powercfg -setactive '" + $script:PowerOriginal + "'")
        if ($script:PowerNew) { $powerLines += ("& `$powercfg -delete '" + $script:PowerNew + "'") }
    }
    $cfgLines = @()
    foreach ($c in @($script:ConfigCopies)) {
        $cfgLines += ("Copy-Item -LiteralPath (Join-Path `$here 'config\" + $c.Name + "') -Destination '" + $c.Dest + "' -Force")
    }
    $defLines = @()
    foreach ($p in @($script:DefenderAdded)) {
        $defLines += ("Remove-MpPreference -ExclusionPath '" + $p + "' -ErrorAction SilentlyContinue")
    }

    $template = @'
# Deshacer la optimizacion de Fortnite hecha por PulsoPC.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
$journal = Join-Path $here 'journal.json'
if (-not (Test-Path -LiteralPath $journal)) { throw 'Falta journal.json en esta carpeta.' }
$entries = @(Get-Content -LiteralPath $journal -Raw | ConvertFrom-Json)
foreach ($e in $entries) {
    if ($e.Existed) {
        if (-not (Test-Path -LiteralPath $e.Path)) { [void](New-Item -Path $e.Path -Force) }
        $kind = [string]$e.Kind
        if (-not $kind) { $kind = 'String' }
        $value = $e.Value
        if ($kind -eq 'Binary') { $value = [byte[]]@($value) }
        [void](New-ItemProperty -LiteralPath $e.Path -Name $e.Name -PropertyType $kind -Value $value -Force)
    } else {
        if (Test-Path -LiteralPath $e.Path) {
            $key = Get-Item -LiteralPath $e.Path
            if ($key.GetValueNames() -contains $e.Name) { Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name }
            if (-not $e.KeyExisted) {
                $key = Get-Item -LiteralPath $e.Path
                if ($key.GetValueNames().Count -eq 0 -and $key.GetSubKeyNames().Count -eq 0) { Remove-Item -LiteralPath $e.Path -Force }
            }
        }
    }
}
__CONFIG__
__POWER__
__DEFENDER__
Write-Host ''
Write-Host 'Restaurado el registro, la configuracion de Fortnite y la energia.' -ForegroundColor Green
Write-Host 'Reinicia el PC para que Windows vuelva a aplicar todo.' -ForegroundColor Yellow
'@

    $body = $template.Replace('__CONFIG__', ($cfgLines -join "`r`n")).Replace('__POWER__', ($powerLines -join "`r`n")).Replace('__DEFENDER__', ($defLines -join "`r`n"))
    $ps1 = Join-Path $script:Backup 'Deshacer-Fortnite.ps1'
    [IO.File]::WriteAllText($ps1, $body, (New-Object Text.UTF8Encoding($false)))

    $cmd = @'
@echo off
setlocal
title Deshacer optimizacion Fortnite
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
net session >nul 2>&1
if errorlevel 1 (
    "%PS%" -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Deshacer-Fortnite.ps1"
echo.
pause
'@
    [IO.File]::WriteAllText((Join-Path $script:Backup 'Deshacer-Fortnite.cmd'), ($cmd -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($false)))
    Write-Log ('Deshacer generado en ' + $script:Backup)
}

# ---------- Escritura verificada del registro ----------
function Set-Tweak([string]$Path, [string]$Name, $Value, [string]$Label, [string]$Kind = 'DWord') {
    if ($script:Simular) { Write-Note ('[simulado] ' + $Label); return }
    try {
        Save-Original $Path $Name
        if (-not (Test-Path -LiteralPath $Path)) { [void](New-Item -Path $Path -Force) }
        if ($Kind -eq 'DWord') { $typed = [int]$Value } else { $typed = [string]$Value }
        [void](New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Kind -Value $typed -Force)
        $now = (Get-ItemProperty -LiteralPath $Path -Name $Name).$Name
        if ($Kind -eq 'DWord') { $ok = ([int]$now -eq [int]$Value) } else { $ok = ([string]$now -ceq [string]$Value) }
        if (-not $ok) { throw ('Windows devolvio: ' + [string]$now) }
        Write-Ok $Label
        $script:Done.Add($Label) | Out-Null
        Write-Log ('OK ' + $Label)
    } catch {
        Write-Bad ($Label + ': ' + $_.Exception.Message)
        $script:Fail.Add($Label + ': ' + $_.Exception.Message) | Out-Null
        Write-Log ('FALLO ' + $Label + ': ' + $_.Exception.Message)
    }
}

# ---------- Deteccion ----------
function Find-Fortnite {
    $roots = @()
    if (${env:ProgramFiles}) { $roots += (Join-Path ${env:ProgramFiles} 'Epic Games\Fortnite') }
    if (${env:ProgramFiles(x86)}) { $roots += (Join-Path ${env:ProgramFiles(x86)} 'Epic Games\Fortnite') }
    foreach ($drive in @('D:', 'E:', 'F:')) { $roots += ($drive + '\Epic Games\Fortnite'); $roots += ($drive + '\Fortnite') }
    foreach ($root in $roots) {
        $exe = Join-Path $root 'FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
        if (Test-Path -LiteralPath $exe) { return [pscustomobject]@{ Root=$root; Exe=$exe } }
    }
    return $null
}

function Get-ScreenSize {
    try {
        $vc = Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop | Where-Object { $_.CurrentHorizontalResolution } | Select-Object -First 1
        if ($vc) { $script:ScreenW = [int]$vc.CurrentHorizontalResolution; $script:ScreenH = [int]$vc.CurrentVerticalResolution }
    } catch { Write-Log ('Resolucion no detectada: ' + $_.Exception.Message) }
}

# ---------- Energia ----------
function Invoke-PowerTweaks {
    Write-Step 'Energia: plan propio "PulsoPC Fortnite" y sin ahorros'
    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
    $guid = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
    $active = ([regex]::Match((& $powercfg /getactivescheme 2>&1 | Out-String), $guid)).Value
    if (-not $active) { Write-Bad 'No se pudo leer el plan de energia activo.'; return }
    $script:PowerOriginal = $active

    if ($script:Simular) {
        Write-Note '[simulado] Duplicar "Alto rendimiento" como "PulsoPC Fortnite" y activarlo'
        Write-Note '[simulado] CPU minimo 100%, USB sin suspension, PCIe sin ahorro, disco siempre activo'
        return
    }

    $out = (& $powercfg /duplicatescheme '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' 2>&1 | Out-String)
    $new = ([regex]::Match($out, $guid)).Value
    if ($new) {
        & $powercfg /changename $new 'PulsoPC Fortnite' 'Optimizacion Fortnite (reversible)' | Out-Null
        & $powercfg /setactive $new | Out-Null
        $script:PowerNew = $new
        Write-Ok ('Plan "PulsoPC Fortnite" creado y activo (' + $new + ')')
        Write-Log ('Plan nuevo: ' + $new + ' | original: ' + $active)
    } else {
        & $powercfg /setactive '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' | Out-Null
        $script:PowerActivatedOnly = $true
        Write-Note 'No se pudo duplicar el plan: se activo Alto rendimiento. Al deshacer se restaura el tuyo.'
    }

    $targets = @(
        @{ Sub='54533251-82be-4824-96c1-47b60b740d00'; Setting='893dee8e-2bef-41e0-89c6-b55d0929964c'; Value=100; Label='CPU con estado minimo al 100%' }
        @{ Sub='2a737441-1930-4402-8d77-b2bebba308a3'; Setting='48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; Value=0; Label='USB sin ahorro de energia' }
        @{ Sub='501a4d13-42af-4429-9fd1-a8218c268e20'; Setting='ee12f906-d277-404b-b6da-e5fa1a576df5'; Value=0; Label='PCI Express sin ahorro de energia' }
        @{ Sub='0012ee47-9041-4b5d-9b77-535fba8b1442'; Setting='6738e2c4-e8a5-4a42-b16a-e040e769756e'; Value=0; Label='Disco siempre activo' }
    )
    foreach ($t in $targets) {
        & $powercfg -setacvalueindex SCHEME_CURRENT $t.Sub $t.Setting $t.Value | Out-Null
        & $powercfg -setdcvalueindex SCHEME_CURRENT $t.Sub $t.Setting $t.Value | Out-Null
        if ($LASTEXITCODE -eq 0) { Write-Ok $t.Label } else { Write-Note ($t.Label + ': el equipo no expone este ajuste') }
    }
    & $powercfg -setactive SCHEME_CURRENT | Out-Null
}

# ---------- Registro: juego, GPU y raton ----------
function Invoke-GameTweaks {
    Write-Step 'Windows: GPU, Modo Juego y captura'
    $hagsBefore = 0
    try { $hagsBefore = [int](Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -ErrorAction Stop).HwSchMode } catch { $hagsBefore = 0 }
    Set-Tweak 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'HwSchMode' 2 'HAGS: planificacion de GPU por hardware (requiere reinicio)'
    if ($hagsBefore -ne 2) { $script:RebootNeeded = $true }

    Set-Tweak 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0 'Game DVR desactivado'
    Set-Tweak 'HKCU:\System\GameConfigStore' 'GameDVR_FSEBehaviorMode' 2 'Sin optimizaciones de pantalla completa'
    Set-Tweak 'HKCU:\System\GameConfigStore' 'GameDVR_HonorUserFSEBehaviorMode' 1 'Se respeta el modo de pantalla completa'
    Set-Tweak 'HKCU:\System\GameConfigStore' 'GameDVR_DXGIHonorFSEWindowsCompatible' 1 'DXGI sin rodeos de FSE'
    Set-Tweak 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0 'Captura en segundo plano desactivada'
    Set-Tweak 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'HistoricalCaptureEnabled' 0 'Captura historica desactivada'
    Set-Tweak 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AudioCaptureEnabled' 0 'Captura de audio desactivada'
    Set-Tweak 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1 'Modo Juego activado'
    Set-Tweak 'HKCU:\Software\Microsoft\GameBar' 'AllowAutoGameMode' 1 'Modo Juego permitido'
    Set-Tweak 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0 'Barra de juegos en modo clasico'
    Set-Tweak 'HKCU:\Software\Microsoft\GameBar' 'ShowStartupPanel' 0 'Sin panel de la barra al abrir juegos'

    Set-Tweak 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' 'Win32PrioritySeparation' 38 'Reparto de CPU a favor del juego en primer plano'
    Set-Tweak 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling' 'PowerThrottlingOff' 1 'Windows no limita la frecuencia del juego'

    $ifeo = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\FortniteClient-Win64-Shipping.exe\PerfOptions'
    Set-Tweak $ifeo 'CpuPriorityClass' 3 'Fortnite con prioridad de CPU alta'
    Set-Tweak $ifeo 'IoPriority' 3 'Fortnite con prioridad de disco alta'
    Set-Tweak $ifeo 'PagePriority' 5 'Fortnite con prioridad de memoria alta'

    if ($script:Fortnite) {
        Set-Tweak 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' $script:Fortnite.Exe 'GpuPreference=2;' 'Fortnite forzado a la GPU dedicada' 'String'
        Set-Tweak 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers' $script:Fortnite.Exe '~ DISABLEDXMAXIMIZEDWINDOWEDMODE' 'Optimizaciones de pantalla completa desactivadas para Fortnite' 'String'
    } else {
        Write-Note 'No se encontro la instalacion de Fortnite: GPU dedicada y fullscreen se aplican en la proxima ejecucion.'
    }

    Write-Step 'Raton y teclado para apuntar sin aceleracion'
    Set-Tweak 'HKCU:\Control Panel\Mouse' 'MouseSpeed' '0' 'Aceleracion del raton desactivada' 'String'
    Set-Tweak 'HKCU:\Control Panel\Mouse' 'MouseThreshold1' '0' 'Umbral 1 del raton a cero' 'String'
    Set-Tweak 'HKCU:\Control Panel\Mouse' 'MouseThreshold2' '0' 'Umbral 2 del raton a cero' 'String'
    Set-Tweak 'HKCU:\Control Panel\Keyboard' 'KeyboardDelay' '0' 'Retardo de teclado minimo' 'String'
    Set-Tweak 'HKCU:\Control Panel\Keyboard' 'KeyboardSpeed' '31' 'Repeticion de teclado al maximo' 'String'
}

function Invoke-NetworkTweaks {
    Write-Step 'Red y multimedia: latencia y cola de paquetes'
    Set-Tweak 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' 'SystemResponsiveness' 10 'MMCSS deja el 90% de la CPU a los juegos'
    Set-Tweak 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' 'NetworkThrottlingIndex' 10 'Sin limite de paquetes de red por segundo'
    $games = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
    Set-Tweak $games 'GPU Priority' 8 'Prioridad de GPU para juegos al maximo'
    Set-Tweak $games 'Priority' 6 'Prioridad de CPU para juegos'
    Set-Tweak $games 'Scheduling Category' 'High' 'Categoria de planificacion alta' 'String'
    Set-Tweak $games 'SFIO Priority' 'High' 'Prioridad de disco alta para juegos' 'String'
    Set-Tweak 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched' 'NonBestEffortLimit' 0 'Windows no reserva ancho de banda'

    $base = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
    # Solo la interfaz que sale a Internet: fuera adaptadores virtuales, VPN y loopback.
    $real = @()
    foreach ($r in @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)) {
        $ad = Get-NetAdapter -InterfaceIndex $r.InterfaceIndex -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ad -and $ad.InterfaceGuid) { $real += ([string]$ad.InterfaceGuid).Trim('{', '}') }
    }
    if ($real.Count -eq 0) {
        Write-Note 'No se detecto la interfaz con salida a Internet: no se toca la red.'
        return
    }
    $applied = 0
    foreach ($sub in @(Get-ChildItem -LiteralPath $base -ErrorAction SilentlyContinue)) {
        if ($real -notcontains ($sub.PSChildName.Trim('{', '}'))) { continue }
        $props = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction SilentlyContinue
        $ip = ''
        if ($props -and $props.PSObject.Properties['DhcpIPAddress']) { $ip = [string]$props.DhcpIPAddress }
        if (-not $ip -and $props -and $props.PSObject.Properties['IPAddress']) { $ip = [string](@($props.IPAddress)[0]) }
        if (-not $ip -or $ip -eq '0.0.0.0') { continue }
        $tag = $ip
        Set-Tweak $sub.PSPath 'TcpAckFrequency' 1 ('Nagle desactivado en la interfaz ' + $tag)
        Set-Tweak $sub.PSPath 'TCPNoDelay' 1 ('TCP sin retardo en la interfaz ' + $tag)
        $applied++
    }
    if ($applied -eq 0) { Write-Note 'No se detectaron interfaces con IP: el ajuste de red se omite.' }

    if (-not $script:Simular) {
        & "$env:SystemRoot\System32\ipconfig.exe" /flushdns 2>&1 | Out-Null
        Write-Ok 'Cache DNS vaciada'
    }
}

# ---------- Configuracion de Fortnite ----------
function Set-IniValue([string[]]$Lines, [string]$Section, [string]$Key, [string]$Value) {
    $list = New-Object System.Collections.Generic.List[string]
    foreach ($l in $Lines) { $list.Add($l) }
    $header = -1
    for ($i = 0; $i -lt $list.Count; $i++) {
        if ($list[$i].Trim() -ieq $Section) { $header = $i; break }
    }
    if ($header -lt 0) {
        $list.Add('')
        $list.Add($Section)
        $list.Add($Key + '=' + $Value)
        return $list.ToArray()
    }
    $end = $list.Count
    for ($i = $header + 1; $i -lt $list.Count; $i++) {
        if ($list[$i].TrimStart().StartsWith('[')) { $end = $i; break }
    }
    $first = -1
    for ($i = $header + 1; $i -lt $end; $i++) {
        $t = $list[$i].Trim()
        if ($t.Length -eq 0) { continue }
        $eq = $t.IndexOf('=')
        if ($eq -lt 1) { continue }
        if ($t.Substring(0, $eq).Trim() -ieq $Key) { $first = $i; break }
    }
    if ($first -ge 0) {
        $list[$first] = $Key + '=' + $Value
    } else {
        $list.Insert($end, $Key + '=' + $Value)
        $first = $end
    }
    for ($i = $list.Count - 1; $i -gt $first; $i--) {
        $t = $list[$i].Trim()
        $eq = $t.IndexOf('=')
        if ($eq -lt 1) { continue }
        if ($t.Substring(0, $eq).Trim() -ieq $Key) { $list.RemoveAt($i) }
    }
    return $list.ToArray()
}

function Invoke-FortniteConfig {
    Write-Step 'Configuracion del juego (GameUserSettings.ini)'
    if (-not $script:FortniteConfig) {
        Write-Note 'No existe GameUserSettings.ini: abre Fortnite una vez y vuelve a ejecutar.'
        return
    }
    if (@(Get-Process -Name 'FortniteClient-Win64-Shipping','FortniteClient-Win64-Shipping_EAC','FortniteLauncher' -ErrorAction SilentlyContinue).Count) {
        Write-Note 'Fortnite esta abierto: cierralo y ejecuta otra vez para tocar su configuracion.'
        return
    }
    if ($script:Simular) {
        Write-Note ('[simulado] VSync off, pantalla completa, sin resolucion dinamica, ' + $script:ScreenW + 'x' + $script:ScreenH)
        return
    }
    try {
        $raw = [IO.File]::ReadAllText($script:FortniteConfig)
        $nl = "`r`n"
        if ($raw -notmatch "`r`n") { $nl = "`n" }
        $lines = $raw -split "`r?`n"
        $section = '[/Script/FortniteGame.FortGameUserSettings]'
        if ($raw -notmatch [regex]::Escape($section)) {
            if ($raw -match [regex]::Escape('[/Script/Engine.GameUserSettings]')) { $section = '[/Script/Engine.GameUserSettings]' }
        }
        $w = [string]$script:ScreenW
        $h = [string]$script:ScreenH
        $pairs = [ordered]@{
            'FullscreenMode' = '0'
            'LastConfirmedFullscreenMode' = '0'
            'PreferredFullscreenMode' = '0'
            'ResolutionSizeX' = $w
            'ResolutionSizeY' = $h
            'LastUserConfirmedResolutionSizeX' = $w
            'LastUserConfirmedResolutionSizeY' = $h
            'DesiredScreenWidth' = $w
            'DesiredScreenHeight' = $h
            'LastUserConfirmedDesiredScreenWidth' = $w
            'LastUserConfirmedDesiredScreenHeight' = $h
            'bUseVSync' = 'False'
            'FrameRateLimit' = '0.000000'
            'bUseDynamicResolution' = 'False'
            'sg.ResolutionQuality' = '100.000000'
        }
        foreach ($k in $pairs.Keys) { $lines = Set-IniValue $lines $section $k $pairs[$k] }
        [IO.File]::WriteAllText($script:FortniteConfig, ($lines -join $nl), (New-Object Text.UTF8Encoding($false)))
        Write-Ok ('Fortnite: VSync off, pantalla completa, ' + $w + 'x' + $h + ', sin resolucion dinamica, escala 100%')
        Write-Log ('INI actualizado: ' + $script:FortniteConfig)
    } catch {
        Write-Bad ('No se pudo escribir la configuracion: ' + $_.Exception.Message)
        $script:Fail.Add('GameUserSettings.ini: ' + $_.Exception.Message) | Out-Null
    }
}

# ---------- Defender y limpieza ----------
function Invoke-DefenderExclusions {
    Write-Step 'Defender: no analizar los archivos del juego'
    $paths = @()
    if ($script:Fortnite) { $paths += $script:Fortnite.Root }
    $local = Join-Path $env:LOCALAPPDATA 'FortniteGame'
    if (Test-Path -LiteralPath $local) { $paths += $local }
    if ($paths.Count -eq 0) { Write-Note 'No hay carpetas de Fortnite que excluir.'; return }
    foreach ($p in $paths) {
        if ($script:Simular) { Write-Note ('[simulado] Excluir ' + $p); continue }
        try {
            Add-MpPreference -ExclusionPath $p -ErrorAction Stop
            $script:DefenderAdded = @($script:DefenderAdded) + @($p)
            Write-Ok ('Excluida: ' + $p)
            Write-Log ('Defender excluye: ' + $p)
        } catch {
            Write-Note ('No se pudo excluir ' + $p + ': ' + $_.Exception.Message)
        }
    }
}

function Invoke-Cleanup {
    Write-Step 'Limpieza de restos de Fortnite (solo logs y errores)'
    $targets = @(
        @{ Path = (Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Logs'); Days = 1 }
        @{ Path = (Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Crashes'); Days = 7 }
        @{ Path = (Join-Path $env:LOCALAPPDATA 'EpicGamesLauncher\Saved\Logs'); Days = 7 }
    )
    $total = 0L
    $files = 0
    foreach ($t in $targets) {
        if (-not (Test-Path -LiteralPath $t.Path)) { continue }
        if ($script:Simular) { Write-Note ('[simulado] Revisar ' + $t.Path); continue }
        $limit = (Get-Date).AddDays(-1 * $t.Days)
        foreach ($f in @(Get-ChildItem -LiteralPath $t.Path -File -ErrorAction SilentlyContinue)) {
            if ($f.LastWriteTime -gt $limit) { continue }
            try { $size = $f.Length; Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop; $total += $size; $files++ } catch { }
        }
    }
    if ($script:Simular) { return }
    Write-Ok ('Eliminados ' + $files + ' archivos antiguos (' + [math]::Round($total / 1MB, 1) + ' MB). No se toca nada del juego ni partidas.')
    Write-Log ('Limpieza: ' + $files + ' archivos, ' + $total + ' bytes')
}

function Save-Report {
    if ($script:Simular -or -not $script:Backup) { return }
    $file = Join-Path $script:DataRoot ('informe-fortnite-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    $lines = @()
    $lines += 'PulsoPC - Optimizacion Fortnite'
    $lines += ('Fecha: ' + (Get-Date -Format o))
    $lines += ('Copia y deshacer: ' + $script:Backup)
    $lines += ''
    $lines += ('Aplicado (' + $script:Done.Count + '):')
    foreach ($d in $script:Done) { $lines += ('  OK  ' + $d) }
    if ($script:Fail.Count) {
        $lines += ''
        $lines += ('No aplicado (' + $script:Fail.Count + '):')
        foreach ($f in $script:Fail) { $lines += ('  !   ' + $f) }
    }
    $lines += ''
    $lines += 'Notas: HAGS y el plan de energia necesitan reinicio. La aceleracion del raton se aplica al cerrar sesion.'
    $lines += 'El deshacer restaura registro, configuracion, energia y exclusiones; los archivos borrados no vuelven.'
    [IO.File]::WriteAllLines($file, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
    Write-Host ''
    Write-Host ('Informe: ' + $file) -ForegroundColor Cyan
}

# ---------- Inicio ----------
Write-Host ''
Write-Host '========================================================' -ForegroundColor Cyan
Write-Host '        PULSOPC | OPTIMIZACION FORTNITE 100%' -ForegroundColor Cyan
Write-Host '========================================================' -ForegroundColor Cyan

if ($script:Simular) {
    Write-Host 'MODO SIMULACION: se muestra el plan y no se cambia nada.' -ForegroundColor Yellow
} elseif (-not (Test-Admin)) {
    Invoke-Elevated
}

[void](New-Item -ItemType Directory -Path $script:DataRoot -Force)
if (-not $script:Simular) {
    $script:LogFile = Join-Path $script:DataRoot ('fortnite-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    Write-Log ('Inicio optimizacion Fortnite ' + $script:Version)
}

Get-ScreenSize
$script:Fortnite = Find-Fortnite
$configDir = Join-Path $env:LOCALAPPDATA 'FortniteGame\Saved\Config\WindowsClient'
$configFile = Join-Path $configDir 'GameUserSettings.ini'
if (Test-Path -LiteralPath $configFile) { $script:FortniteConfig = $configFile }

Write-Host ''
if ($script:Fortnite) {
    Write-Host ('Fortnite detectado: ' + $script:Fortnite.Root) -ForegroundColor Gray
    Write-Host ('Ejecutable: ' + $script:Fortnite.Exe) -ForegroundColor Gray
} else {
    Write-Host 'Fortnite no detectado en las rutas habituales: se optimiza Windows igual.' -ForegroundColor Yellow
}
if ($script:FortniteConfig) {
    Write-Host ('Configuracion: ' + $script:FortniteConfig) -ForegroundColor Gray
} else {
    Write-Host 'Aun no hay GameUserSettings.ini (abre Fortnite una vez para crearlo).' -ForegroundColor Yellow
}
Write-Host ('Resolucion detectada: ' + $script:ScreenW + 'x' + $script:ScreenH) -ForegroundColor Gray

Write-Host ''
Write-Host 'Esto es lo que se va a aplicar:' -ForegroundColor Cyan
Write-Host '  1. Copia de seguridad: claves .reg, GameUserSettings.ini, punto de restauracion y deshacer.'
Write-Host '  2. Plan "PulsoPC Fortnite": CPU al 100%, sin ahorro en USB, PCIe ni disco.'
Write-Host '  3. HAGS, Modo Juego, Game DVR y captura en segundo plano desactivados.'
Write-Host '  4. Fortnite: prioridad alta de CPU, disco y memoria; GPU dedicada; fullscreen sin optimizaciones.'
Write-Host '  5. Raton sin aceleracion y teclado al minimo de retardo.'
Write-Host '  6. MMCSS al 90% para el juego, red sin limite de paquetes y sin Nagle.'
Write-Host '  7. GameUserSettings.ini: VSync off, pantalla completa, resolucion nativa, sin resolucion dinamica.'
Write-Host '  8. Defender no analiza las carpetas de Fortnite; se limpian solo logs y errores antiguos.'
Write-Host ''
Write-Host 'No se desactiva Defender, Windows Update, UAC ni la seguridad del sistema.' -ForegroundColor DarkGray

if (-not $script:Simular) {
    Write-Host ''
    Write-Host 'Primero se hace la copia; si algo no te gusta, el deshacer esta en esa carpeta.' -ForegroundColor Yellow
    $answer = Read-Host 'Escribe FORTNITE para aplicarlo (Enter cancela)'
    if ($answer -cne 'FORTNITE') {
        Write-Host 'Cancelado. No se cambio nada.' -ForegroundColor Yellow
        exit 0
    }
    New-Backup
    Write-Undo
}

Invoke-PowerTweaks
Invoke-GameTweaks
Invoke-NetworkTweaks
Invoke-FortniteConfig
Invoke-DefenderExclusions
Invoke-Cleanup

if (-not $script:Simular) {
    Write-Undo
    Save-Report
}

Write-Host ''
Write-Host '========================================================' -ForegroundColor Cyan
if ($script:Simular) {
    Write-Host 'Simulacion terminada. No se cambio nada.' -ForegroundColor Yellow
} else {
    Write-Host ('Listo. Aplicados ' + $script:Done.Count + ' ajustes; fallos: ' + $script:Fail.Count + '.') -ForegroundColor Green
    if ($script:RebootNeeded) { Write-Host 'Reinicia el PC: HAGS solo se activa al arrancar.' -ForegroundColor Yellow }
    Write-Host ('Copia y deshacer: ' + $script:Backup) -ForegroundColor Gray
    Write-Host 'Cierra sesion o reinicia para el raton y el plan de energia.' -ForegroundColor Gray
    Write-Host ''
    Write-Host 'Dentro de Fortnite revisa: Reflex activado, VSync off, Motion Blur off,' -ForegroundColor Cyan
    Write-Host 'Performance Mode o DX12 segun tu GPU, y el limite de FPS a tu monitor.' -ForegroundColor Cyan
}
Write-Host '========================================================' -ForegroundColor Cyan

if (-not $script:Simular) { [void](Read-Host 'Pulsa Enter para cerrar') }
