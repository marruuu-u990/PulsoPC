# PulsoPC 4.0 - Windows 10/11. Integrated native tools, no external downloads.
[CmdletBinding()]
param([switch]$LibraryOnly, [switch]$ValidateOnly, [string]$ExpectedUserSid = '')

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$script:Version = '4.0.0'
$script:RestorePollAttempts = 31
$script:RestorePollDelaySeconds = 2
$script:AppRoot = $PSScriptRoot
$script:Session = $null
$script:SessionFile = $null
$script:DataRoot = Join-Path $env:LOCALAPPDATA 'PulsoPC'
$script:LogFile = $null
$script:StepIndex = 0
$script:StepTotal = 0
$script:RunStart = $null
$script:Settings = @{
    Animation = @{ Path='HKCU:\Control Panel\Desktop\WindowMetrics'; Name='MinAnimate'; Kind='String'; Value='0' }
    Transparency = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'; Name='EnableTransparency'; Kind='DWord'; Value=0 }
    ExplorerAds = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='ShowSyncProviderNotifications'; Kind='DWord'; Value=0 }
    SilentApps = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SilentInstalledAppsEnabled'; Kind='DWord'; Value=0 }
    Tips = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338389Enabled'; Kind='DWord'; Value=0 }
    Suggestions = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338388Enabled'; Kind='DWord'; Value=0 }
    AdsId = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Name='Enabled'; Kind='DWord'; Value=0 }
    Personalized = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy'; Name='TailoredExperiencesWithDiagnosticDataEnabled'; Kind='DWord'; Value=0 }
    WidgetButton = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='TaskbarDa'; Kind='DWord'; Value=0 }
    WidgetPolicy = @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; Name='AllowNewsAndInterests'; Kind='DWord'; Value=0 }
    NewsButton = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds'; Name='ShellFeedsTaskbarViewMode'; Kind='DWord'; Value=2 }
    GameMode = @{ Path='HKCU:\Software\Microsoft\GameBar'; Name='AutoGameModeEnabled'; Kind='DWord'; Value=1 }
    GameCapture = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled'; Kind='DWord'; Value=0 }
    GameDVR = @{ Path='HKCU:\System\GameConfigStore'; Name='GameDVR_Enabled'; Kind='DWord'; Value=0 }
    RestoreFrequency = @{ Path='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'; Name='SystemRestorePointCreationFrequency'; Kind='DWord'; Value=0 }
}
$script:OptionalApps = @(
    'Clipchamp.Clipchamp','Microsoft.BingNews','Microsoft.BingWeather',
    'Microsoft.GetHelp','Microsoft.Getstarted','Microsoft.MicrosoftOfficeHub',
    'Microsoft.MicrosoftSolitaireCollection','Microsoft.People',
    'Microsoft.SkypeApp','Microsoft.Todos','Microsoft.WindowsFeedbackHub',
    'Microsoft.YourPhone','Microsoft.ZuneMusic','Microsoft.ZuneVideo',
    'MicrosoftTeams','MSTeams'
)

function Write-Info([string]$Text) { Write-Host $Text -ForegroundColor Cyan }
function Write-Warn([string]$Text) { Write-Host $Text -ForegroundColor Yellow }
function Wait-Menu { [void](Read-Host 'Pulsa Enter para volver') }
function Confirm-Word([string]$Message, [string]$Word) {
    Write-Warn $Message
    return ((Read-Host "Escribe $Word para continuar (Enter cancela)") -ceq $Word)
}
function Get-UserSid { return [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Open-AuthorSites {
    # Webs del autor al iniciar la app. Funciona tambien con Iniciar.cmd (sin EXE).
    # Si el proceso ya es administrador se delega en el shell para no abrir el navegador elevado.
    if ($env:PULSOPC_NOWEBS -eq '1') { return }
    foreach ($url in @('https://nexumo.store/','https://maru-dev.site/')) {
        try {
            if (Test-Admin) { Start-Process -FilePath 'explorer.exe' -ArgumentList $url -ErrorAction Stop }
            else { Start-Process -FilePath $url -ErrorAction Stop }
        } catch {
            Write-Audit ('No se pudo abrir ' + $url + ': ' + $_.Exception.Message)
            try { Start-Process -FilePath 'explorer.exe' -ArgumentList $url -ErrorAction Stop } catch { }
        }
    }
}
function Save-Json([string]$File, $Object) {
    $json = ConvertTo-Json -InputObject $Object -Depth 20
    $tmp = $File + '.tmp'
    [IO.File]::WriteAllText($tmp, $json, (New-Object Text.UTF8Encoding($false)))
    if ([IO.File]::Exists($File)) {
        [IO.File]::Replace($tmp, $File, ($File + '.previous'), $true)
    } else {
        [IO.File]::Move($tmp, $File)
    }
}
function Write-Audit([string]$Text) {
    if ($script:LogFile) {
        Add-Content -LiteralPath $script:LogFile -Value ((Get-Date -Format o) + ' | ' + $Text) -Encoding UTF8
    }
}
function Initialize-Data {
    foreach ($folder in @($script:DataRoot, (Join-Path $script:DataRoot 'Backups'), (Join-Path $script:DataRoot 'Tools'))) {
        [void](New-Item -ItemType Directory -Path $folder -Force)
    }
    $script:LogFile = Join-Path $script:DataRoot ('registro-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.log')
    Write-Audit ('Inicio PulsoPC ' + $script:Version)
}
function Assert-AllowedSetting([string]$Path, [string]$Name) {
    foreach ($s in $script:Settings.Values) {
        if ($s.Path -eq $Path -and $s.Name -eq $Name) { return }
    }
    throw 'El respaldo contiene un ajuste fuera de la lista permitida.'
}
function Get-RegState([string]$Path, [string]$Name) {
    Assert-AllowedSetting $Path $Name
    $state = [pscustomobject]@{ Path=$Path; Name=$Name; KeyExisted=$false; Existed=$false; Kind=$null; Value=$null }
    if (Test-Path -LiteralPath $Path) {
        $key = Get-Item -LiteralPath $Path
        $state.KeyExisted = $true
        if ($key.GetValueNames() -contains $Name) {
            $state.Existed = $true
            $state.Kind = $key.GetValueKind($Name).ToString()
            if ($state.Kind -notin @('DWord','QWord','Binary','MultiString','String','ExpandString')) {
                throw ('Tipo original no restaurable; no se modificara '+$Name+': '+$state.Kind)
            }
            $state.Value = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }
    }
    return $state
}
function Write-Reg([string]$Path, [string]$Name, [string]$Kind, $Value) {
    Assert-AllowedSetting $Path $Name
    switch ($Kind) {
        'DWord' { $typed = [int]$Value }
        'QWord' { $typed = [long]$Value }
        'Binary' { $typed = [byte[]]$Value }
        'MultiString' { $typed = [string[]]$Value }
        'String' { $typed = [string]$Value }
        'ExpandString' { $typed = [string]$Value }
        default { throw ('Tipo de registro no admitido: ' + $Kind) }
    }
    if (-not (Test-Path -LiteralPath $Path)) { [void](New-Item -Path $Path -Force) }
    [void](New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Kind -Value $typed -Force)
    $actual = Get-RegState $Path $Name
    if (-not $actual.Existed -or $actual.Kind -ne $Kind -or
        (ConvertTo-Json -InputObject $actual.Value -Compress) -ne (ConvertTo-Json -InputObject $typed -Compress)) {
        throw ('Windows no acepto el ajuste: ' + $Name)
    }
}
function Test-RegValueSame($Expected, $Actual, [string]$Kind) {
    # Un DWORD pedido por encima de 2147483647 se lee como negativo: se compara sin signo.
    if ($Kind -eq 'DWord') {
        if ($null -eq $Expected -or $null -eq $Actual) { return $false }
        try {
            $e = [long]$Expected; $a = [long]$Actual
            if ($e -lt 0) { $e += 4294967296L }
            if ($a -lt 0) { $a += 4294967296L }
            return ($e -eq $a)
        } catch { return $false }
    }
    try { return ((ConvertTo-Json -InputObject $Expected -Compress) -ceq (ConvertTo-Json -InputObject $Actual -Compress)) }
    catch { return $false }
}
function Restore-Reg($State) {
    Assert-AllowedSetting $State.Path $State.Name
    if ($State.Existed) {
        Write-Reg $State.Path $State.Name $State.Kind $State.Value
    } else {
        if (Test-Path -LiteralPath $State.Path) {
            $key = Get-Item -LiteralPath $State.Path
            if ($key.GetValueNames() -contains $State.Name) { Remove-ItemProperty -LiteralPath $State.Path -Name $State.Name }
            if (-not $State.KeyExisted) {
                $key = Get-Item -LiteralPath $State.Path
                if ($key.GetValueNames().Count -eq 0 -and $key.GetSubKeyNames().Count -eq 0) {
                    Remove-Item -LiteralPath $State.Path
                }
            }
        }
        if ((Get-RegState $State.Path $State.Name).Existed) { throw 'No se pudo eliminar un valor creado por PulsoPC.' }
    }
}
function Save-Session {
    if (-not $script:Session -or -not $script:SessionFile) { throw 'No hay respaldo activo.' }
    Ensure-V2Journal
    Save-Json $script:SessionFile $script:Session
}
function Get-SystemInfo {
    return Get-CimInstance -ClassName Win32_OperatingSystem
}
function Get-RestorePoints {
    # A successful create call is NOT evidence that a usable restore point exists.
    $points=@(); $readers=0; $failures=@()
    try { $points += @(Get-ComputerRestorePoint -ErrorAction Stop); $readers++ }
    catch { $failures += ('PowerShell: ' + $_.Exception.Message) }
    try { $points += @(Get-CimInstance -Namespace 'root/default' -ClassName SystemRestore -ErrorAction Stop); $readers++ }
    catch { $failures += ('CIM: ' + $_.Exception.Message) }
    if ($readers -eq 0) { throw ('No se pudo consultar Restaurar sistema. ' + ($failures -join '; ')) }
    # Keep descriptions as returned by Windows. Never substitute an unrelated/old point.
    return @($points | Sort-Object SequenceNumber,Description -Unique)
}
function Wait-RestorePoint([string]$Description, [long]$Baseline) {
    for ($attempt=1; $attempt -le $script:RestorePollAttempts; $attempt++) {
        try {
            $found=@(Get-RestorePoints | Where-Object { $_.Description -eq $Description -and [long]$_.SequenceNumber -gt $Baseline } | Sort-Object SequenceNumber -Descending)
            if ($found.Count) { return $found[0] }
        } catch { Write-Audit ('Consulta de punto, intento ' + $attempt + ': ' + $_.Exception.Message) }
        if ($attempt -lt $script:RestorePollAttempts) {
            if ($attempt -eq 1) { Write-Info 'Aun no aparece el punto. Esperando y comprobando de nuevo (hasta 60 segundos)...' }
            Start-Sleep -Seconds $script:RestorePollDelaySeconds
        }
    }
    return $null
}
function Write-RestoreDiagnostic([string]$Description,[string[]]$Failures) {
    $report=Join-Path $script:DataRoot ('restauracion-diagnostico-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    $lines=@('PulsoPC ' + $script:Version, 'Fecha: ' + (Get-Date -Format o), 'Punto solicitado: ' + $Description,
        'No se han habilitado optimizaciones.', '', 'Resultado de los intentos:') + $Failures
    try { $lines += ''; $lines += 'Windows:'; $lines += ((Get-SystemInfo | Select-Object Caption,Version,BuildNumber,OSArchitecture | Format-List | Out-String).Trim()) } catch { $lines += $_.Exception.Message }
    try { $lines += ''; $lines += 'Servicios (solo lectura, no se cambian):'; $lines += ((Get-Service -Name VSS,swprv | Select-Object Name,Status,StartType | Format-Table -AutoSize | Out-String).Trim()) } catch { $lines += $_.Exception.Message }
    try { $lines += ''; $lines += 'Puntos visibles:'; $lines += ((Get-RestorePoints | Select-Object SequenceNumber,Description,CreationTime | Format-Table -AutoSize | Out-String).Trim()) } catch { $lines += $_.Exception.Message }
    $lines += @('', 'Revisar: opcion 11 > 4, Proteccion activada en la unidad de Windows y espacio reservado/disponible.',
        'Si falla tambien Crear en la ventana de Windows, guarda el codigo/error que muestra Windows.',
        'No desactives Defender, VSS ni Windows Update para intentar corregirlo.',
        'Este informe es local. Revisa sus datos antes de compartirlo.')
    [IO.File]::WriteAllLines($report,[string[]]$lines,(New-Object Text.UTF8Encoding($false)))
    Write-Info ('Informe de diagnostico: ' + $report)
    return $report
}
function Try-ManualRestorePoint([string]$Description,[long]$Baseline) {
    Write-Warn 'Windows no ha permitido verificar un punto automatico. Las optimizaciones siguen bloqueadas.'
    if (-not (Confirm-Word 'Abrir Proteccion del sistema para crear un punto manual y comprobarlo despues?' 'MANUAL')) { return $null }
    $instructions=Join-Path $script:DataRoot 'crear-punto-manual.txt'
    [IO.File]::WriteAllText($instructions,('PulsoPC: crea un punto nuevo desde Proteccion del sistema > Crear.' + [Environment]::NewLine +
        'Usa EXACTAMENTE este nombre (puedes copiarlo):' + [Environment]::NewLine + $Description + [Environment]::NewLine +
        'Espera a que Windows confirme la creacion. Despues vuelve a PulsoPC y pulsa Enter.' + [Environment]::NewLine +
        'No pulses Restaurar sistema: ahora solo estamos creando un punto nuevo.'))
    Write-Info ('Nombre exacto del punto: ' + $Description)
    Start-Process notepad.exe -ArgumentList ('"' + $instructions + '"')
    Start-Process "$env:SystemRoot\System32\SystemPropertiesProtection.exe"
    [void](Read-Host 'Pulsa Enter tras CREAR el punto en Windows, o si quieres cancelar')
    return Wait-RestorePoint $Description $Baseline
}
function Assert-Protection {
    if (-not $script:Session -or $script:Session.Status -ne 'Protected') {
        throw 'BLOQUEADO: crea y verifica primero el punto de restauracion con la opcion 1.'
    }
    if ($script:Session.UserSid -ne (Get-UserSid) -or $script:Session.Computer -ne $env:COMPUTERNAME) {
        throw 'El respaldo no corresponde a este usuario y equipo.'
    }
    $points = @(Get-RestorePoints)
    if (-not @($points | Where-Object { $_.SequenceNumber -eq $script:Session.RestoreSequence -and $_.Description -eq $script:Session.RestoreDescription }).Count) {
        throw 'El punto de restauracion ya no existe. Crea otra proteccion antes de continuar.'
    }
    if (-not (Test-Path -LiteralPath $script:SessionFile)) { throw 'Falta el archivo de respaldo.' }
}
function Repair-RestoreFrequency {
    $recoveryFile = Join-Path $script:DataRoot 'restore-frequency-recovery.json'
    if (Test-Path -LiteralPath $recoveryFile) {
        $recovery = Get-Content -LiteralPath $recoveryFile -Raw | ConvertFrom-Json
        if ($recovery.Computer -ne $env:COMPUTERNAME -or $recovery.State.Path -ne $script:Settings.RestoreFrequency.Path -or
            $recovery.State.Name -ne $script:Settings.RestoreFrequency.Name) { throw 'Archivo de recuperacion de frecuencia no valido.' }
        Restore-Reg $recovery.State
        [IO.File]::Delete($recoveryFile)
        Write-Audit 'Recuperada la frecuencia original de puntos de restauracion.'
    }
}
function Prepare-Protection {
    param([switch]$AlreadyConfirmed)
    if ($script:Session -and $script:Session.Status -eq 'Protected') {
        Assert-Protection
        Write-Info ('Ya existe proteccion verificada en esta sesion: ' + $script:Session.RestoreDescription)
        return
    }
    if (-not $AlreadyConfirmed -and -not (Confirm-Word ('Se habilitara Proteccion del sistema en ' + $env:SystemDrive + '\ y se creara un punto NUEVO. ' +
        'La frecuencia se ajusta temporalmente y se devuelve a su valor original. ' +
        'Puede tardar varios minutos. Un punto no es una copia de tus documentos.') 'PROTEGER')) { return }
    Repair-RestoreFrequency
    $desc = 'PulsoPC antes de cambios ' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + ([guid]::NewGuid().ToString('N').Substring(0,6))
    $before=@(Get-RestorePoints)
    $baseline=0L
    foreach ($point in $before) { if ([long]$point.SequenceNumber -gt $baseline) { $baseline=[long]$point.SequenceNumber } }
    $created=$null; $failures=@()
    $s = $script:Settings.RestoreFrequency
    $previous = Get-RegState $s.Path $s.Name
    $recoveryFile = Join-Path $script:DataRoot 'restore-frequency-recovery.json'
    Save-Json $recoveryFile ([pscustomobject]@{ Computer=$env:COMPUTERNAME; State=$previous })
    Write-Info 'Creando punto de restauracion. No cierres la ventana...'
    try {
        Enable-ComputerRestore -Drive ($env:SystemDrive + '\')
        Write-Reg $s.Path $s.Name $s.Kind $s.Value
        try {
            $began=$false
            try {
                $result = Invoke-CimMethod -Namespace 'root/default' -ClassName SystemRestore -MethodName CreateRestorePoint -Arguments @{
                    Description=$desc; RestorePointType=[uint32]12; EventType=[uint32]100
                }
                Write-Audit ('CreateRestorePoint BEGIN ReturnValue=' + $result.ReturnValue)
                if ($result.ReturnValue -ne 0) { throw ('SystemRestore devolvio error ' + $result.ReturnValue) }
                $began=$true
                $created = Wait-RestorePoint $desc $baseline
                if (-not $created) { $failures += 'CIM devolvio exito pero no aparecio un punto nuevo con el nombre solicitado.' }
            } finally {
                if ($began) {
                    $endResult = Invoke-CimMethod -Namespace 'root/default' -ClassName SystemRestore -MethodName CreateRestorePoint -Arguments @{
                        Description=$desc; RestorePointType=[uint32]12; EventType=[uint32]101
                    }
                    Write-Audit ('CreateRestorePoint END ReturnValue=' + $endResult.ReturnValue)
                    if ($endResult.ReturnValue -ne 0) { throw ('No se pudo cerrar el evento de SystemRestore: error ' + $endResult.ReturnValue) }
                }
            }
        } catch { $created=$null; $failures += ('Intento CIM: ' + $_.Exception.Message); Write-Audit $failures[-1] }
        if (-not $created) {
            Write-Warn 'Primer intento no verificado. Probando el cmdlet oficial de Windows PowerShell...'
            try {
                Checkpoint-Computer -Description $desc -RestorePointType APPLICATION_INSTALL -ErrorAction Stop
                $created = Wait-RestorePoint $desc $baseline
                if (-not $created) { $failures += 'Checkpoint-Computer no produjo un punto nuevo verificable.' }
            } catch { $failures += ('Intento Checkpoint-Computer: ' + $_.Exception.Message); Write-Audit $failures[-1] }
        }
    } finally {
        Restore-Reg $previous
        [IO.File]::Delete($recoveryFile)
    }
    if (-not $created) {
        [void](Write-RestoreDiagnostic $desc $failures)
        $created=Try-ManualRestorePoint $desc $baseline
    }
    if (-not $created) { throw ('Windows no muestra el punto nuevo. No se habilitaran cambios. ' + ($failures -join ' | ')) }
    $id = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + ([guid]::NewGuid().ToString('N').Substring(0,6))
    $script:SessionFile = Join-Path (Join-Path $script:DataRoot 'Backups') ($id + '.json')
    $script:Session = [pscustomobject]@{
        Schema=1; AppVersion=$script:Version; Id=$id; Created=(Get-Date -Format o)
        Computer=$env:COMPUTERNAME; UserSid=(Get-UserSid); Status='Protected'
        RestoreSequence=[long]$created.SequenceNumber; RestoreDescription=$desc
        Registry=@(); PowerOriginal=$null; RemovedApps=@(); ExternalRuns=@(); Cleanup=@()
    }
    Save-Session
    Assert-Protection
    Write-Audit ('Punto verificado: ' + $desc + '; secuencia=' + $script:Session.RestoreSequence)
    Write-Info 'PROTECCION VERIFICADA. Las opciones de cambios ya estan disponibles.'
    Write-Warn 'Si se habilito Proteccion del sistema, quedara habilitada para tu seguridad.'
}
function Set-SavedSetting([string]$Id) {
    Assert-Protection
    $s = $script:Settings[$Id]
    if (-not $s -or $Id -eq 'RestoreFrequency') { throw 'Ajuste desconocido.' }
    $existing = @($script:Session.Registry | Where-Object { $_.Original.Path -eq $s.Path -and $_.Original.Name -eq $s.Name })
    if ($existing.Count -eq 0) {
        $entry = [pscustomobject]@{ Id=$Id; Original=(Get-RegState $s.Path $s.Name); DesiredKind=$s.Kind; DesiredValue=$s.Value; State='Pending' }
        $script:Session.Registry = @($script:Session.Registry) + @($entry)
    } else { $entry = $existing[0]; $entry.State = 'Pending' }
    # The original is persisted BEFORE any write, including partially failed writes.
    Save-Session
    Write-Reg $s.Path $s.Name $s.Kind $s.Value
    $entry.State = 'Applied'
    Save-Session
    Write-Audit ('Ajuste aplicado: ' + $Id)
    Write-Host ('  OK: ' + $Id) -ForegroundColor Green
}
function Apply-Settings([string[]]$Ids) {
    Assert-Protection
    $errors = 0
    foreach ($id in $Ids) {
        try { Set-SavedSetting $id } catch { $errors++; Write-Warn ($id + ': ' + $_.Exception.Message); Write-Audit ('ERROR ajuste ' + $id + ': ' + $_.Exception.Message) }
    }
    if ($errors) { Write-Warn "$errors ajuste(s) no completados. Consulta el registro y la opcion 10 para revertir." }
    else { Write-Info 'Ajustes verificados. Cierra sesion o reinicia cuando te venga bien.' }
}
function Apply-Recommended {
    Assert-Protection
    Write-Info 'PERFIL LIGERO: menos animaciones/transparencia y menos sugerencias/publicidad.'
    Write-Host 'No desinstala apps, no borra archivos, no cambia servicios, red, seguridad ni energia.'
    Write-Host 'No incluye Widgets ni grabacion de juegos: tienen opciones separadas.'
    if (Confirm-Word 'Aplicar estos 8 ajustes reversibles?' 'APLICAR') {
        Apply-Settings @('Animation','Transparency','ExplorerAds','SilentApps','Tips','Suggestions','AdsId','Personalized')
    }
}
function Disable-Widgets {
    Assert-Protection
    $os = Get-SystemInfo
    if ([int]$os.BuildNumber -ge 22000) {
        Write-Warn 'Windows 11: oculta Widgets. La politica de bloqueo no esta garantizada en Home.'
        if (Confirm-Word 'No se elimina Windows Web Experience Pack ni WebView2.' 'APLICAR') {
            $ids = @('WidgetButton')
            $edition = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
            if ($edition -match 'Professional|Enterprise|Education|IoT') { $ids += 'WidgetPolicy' }
            else { Write-Warn 'Edicion Home/u otra: se oculta el boton, sin prometer bloqueo completo.' }
            Apply-Settings $ids
        }
    } else {
        if (Confirm-Word 'Windows 10: ocultar Noticias e intereses de la barra?' 'APLICAR') { Apply-Settings @('NewsButton') }
    }
}
function Configure-Gaming {
    Assert-Protection
    if (Confirm-Word 'Activar Modo Juego y desactivar captura Game DVR. Perderas la grabacion de Game Bar hasta revertir. Xbox/Game Pass no se desinstalan.' 'APLICAR') {
        Apply-Settings @('GameMode','GameCapture','GameDVR')
    }
}
function Get-PowerGuid {
    $output = & "$env:SystemRoot\System32\powercfg.exe" /getactivescheme 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo consultar el plan de energia.' }
    $match = [regex]::Match(($output -join ' '), '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if (-not $match.Success) { throw 'No se pudo leer el GUID del plan.' }
    return $match.Value
}
function Set-PowerGuid([string]$Guid) {
    if ($Guid -notmatch '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$') { throw 'GUID de energia invalido.' }
    $output = & "$env:SystemRoot\System32\powercfg.exe" /setactive $Guid 2>&1
    if ($LASTEXITCODE -ne 0) { throw ('Windows rechazo el plan: ' + ($output -join ' ')) }
    if ((Get-PowerGuid) -ne $Guid) { throw 'El plan de energia no quedo activo.' }
}
function Configure-Power {
    Assert-Protection
    Write-Warn 'Alto rendimiento puede aumentar consumo, temperatura y ruido. No implica mas FPS.'
    Write-Warn 'En portatiles es preferible Equilibrado; los equipos Modern Standby pueden no admitir Alto rendimiento.'
    Write-Host '1 - Equilibrado    2 - Alto rendimiento existente    0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '0') { return }
    $guid = switch ($choice) {
        '1' { '381b4222-f694-41f0-9685-ff5bb260df2e' }
        '2' { '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' }
        default { throw 'Opcion no valida.' }
    }
    if ($choice -eq '2') {
        $battery = @(Get-CimInstance -ClassName Win32_Battery)
        if ($battery.Count -gt 0 -and @($battery | Where-Object { $_.BatteryStatus -notin @(2,3,6,7,8,9,11) }).Count -gt 0) {
            throw 'BLOQUEADO: conecta el portatil a corriente o usa Equilibrado.'
        }
    }
    if (-not (Confirm-Word 'Cambiar el plan? No se crearan planes nuevos.' 'APLICAR')) { return }
    if (-not $script:Session.PowerOriginal) { $script:Session.PowerOriginal = Get-PowerGuid; Save-Session }
    Set-PowerGuid $guid
    Write-Audit ('Plan activo: ' + $guid)
    Write-Info 'Plan de energia verificado.'
}
function Get-OptionalApps {
    return @(Get-AppxPackage | Where-Object { $script:OptionalApps -contains $_.Name -and -not $_.NonRemovable } | Sort-Object Name)
}
function Remove-OptionalApps {
    Assert-Protection
    $apps = @(Get-OptionalApps)
    if ($apps.Count -eq 0) { Write-Info 'No se encontraron apps opcionales de la lista.'; return }
    Write-Warn 'Solo usuario actual. No se toca Store, Edge, OneDrive, WebView2, Fotos, Calculadora, drivers, Xbox ni Office de escritorio.'
    for ($i=0; $i -lt $apps.Count; $i++) { Write-Host ('{0,2} - {1}' -f ($i+1), $apps[$i].Name) }
    $inputText = Read-Host 'Numeros separados por coma (ej. 1,3), TODOS o Enter para cancelar'
    if ([string]::IsNullOrWhiteSpace($inputText)) { return }
    $selected = @()
    if ($inputText -ceq 'TODOS') { $selected = $apps }
    else {
        foreach ($part in ($inputText -split ',')) {
            $n = 0
            if (-not [int]::TryParse($part.Trim(), [ref]$n) -or $n -lt 1 -or $n -gt $apps.Count) { throw 'Seleccion invalida; no se ha desinstalado nada.' }
            $selected += $apps[$n-1]
        }
        $selected = @($selected | Sort-Object PackageFullName -Unique)
    }
    $selected = @(Assert-AppsAllowed $selected)
    if (@($selected).Count -eq 0) { Write-Warn 'No queda ninguna app seleccionada tras aplicar la lista de proteccion.'; return }
    Write-Info 'Apps seleccionadas:'
    $selected | ForEach-Object { Write-Host ('  ' + $_.Name) }
    if (-not (Confirm-Word 'DESINSTALACION: puede eliminar datos de esas apps. Un punto de restauracion NO garantiza recuperar apps/datos. El deshacer local NO reinstala apps; usa Microsoft Store.' 'DESINSTALAR')) { return }
    Assert-Protection
    foreach ($app in $selected) {
        Assert-Protection
        $entry = [pscustomobject]@{ Name=$app.Name; PackageFullName=$app.PackageFullName; State='Pending'; Time=(Get-Date -Format o) }
        $script:Session.RemovedApps = @($script:Session.RemovedApps) + @($entry)
        Save-Session
        try {
            Remove-AppxPackage -Package $app.PackageFullName
            if (@(Get-AppxPackage | Where-Object { $_.PackageFullName -eq $app.PackageFullName }).Count) { throw 'La app sigue instalada.' }
            $entry.State='Removed'; Save-Session; Write-Audit ('Desinstalada ' + $app.Name)
            Write-Host ('OK: ' + $app.Name) -ForegroundColor Green
        } catch { $entry.State='Failed'; Save-Session; Write-Warn ($app.Name + ': ' + $_.Exception.Message) }
    }
}
function Get-SafeTempCandidates([string]$Root, [datetime]$Before) {
    if ([string]::IsNullOrWhiteSpace($Root) -or -not (Test-Path -LiteralPath $Root)) { return }
    $item = Get-Item -LiteralPath $Root -Force
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'La carpeta temporal no es una carpeta normal.' }
    # Traverse manually, never follow junctions or symbolic links.
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($item.FullName)
    while ($pending.Count -gt 0) {
        $dir = $pending.Pop()
        foreach ($child in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
            if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($child.PSIsContainer) { $pending.Push($child.FullName) }
            elseif ($child.LastWriteTime -lt $Before -and $child.LastAccessTime -lt $Before) { $child }
        }
    }
}
function Initialize-NativeCleaner {
    if (-not ('PulsoPC.NativeTempCleaner' -as [type])) {
        Add-Type -Path (Join-Path $script:AppRoot 'LimpiezaSegura.cs')
    }
}
function Clean-Temp {
    Assert-Protection
    $root = Join-Path $env:LOCALAPPDATA 'Temp'
    # Do not trust TEMP/TMP environment variables to identify disposable data.
    $before = (Get-Date).AddDays(-7)
    Write-Info 'Buscando solo archivos temporales del usuario con mas de 7 dias sin cambios/acceso...'
    $files = @(Get-SafeTempCandidates $root $before)
    $bytes = 0L; foreach ($f in $files) { $bytes += $f.Length }
    Write-Host ('Previsualizacion: {0} archivo(s), {1:N1} MB en {2}' -f $files.Count, ($bytes/1MB), $root)
    Write-Host 'No toca Descargas, Documentos, escritorio, papelera, navegadores ni Windows\Temp.'
    if ($files.Count -eq 0) { return }
    if (-not (Confirm-Word 'El borrado es permanente. El punto de restauracion NO recupera estos archivos. Cierra apps e instaladores primero.' 'BORRAR')) { return }
    Assert-Protection
    $entry = [pscustomobject]@{ Root=$root; Started=(Get-Date -Format o); Deleted=0; Bytes=0L; Skipped=0; State='Pending' }
    $script:Session.Cleanup = @($script:Session.Cleanup) + @($entry); Save-Session
    Initialize-NativeCleaner
    $rootHandle = [PulsoPC.NativeTempCleaner]::OpenRoot($root)
    try {
        foreach ($file in $files) {
            Assert-Protection
            $deletedBytes=0L; $reason=''
            $deleted = [PulsoPC.NativeTempCleaner]::TryDelete($rootHandle,$root,$file.FullName,$before.ToUniversalTime().ToFileTimeUtc(),[ref]$deletedBytes,[ref]$reason)
            if ($deleted) { $entry.Deleted++; $entry.Bytes += $deletedBytes }
            else { $entry.Skipped++; Write-Audit ('Temporal omitido: ' + $reason) }
        }
        $entry.State='Completed'
    } catch {
        $entry.State='Interrupted'
        throw
    } finally {
        $rootHandle.Dispose()
        Save-Session
    }
    Write-Audit ('Limpieza: eliminados=' + $entry.Deleted + '; omitidos=' + $entry.Skipped)
    Write-Info ('Eliminados {0} archivo(s), {1:N1} MB; omitidos {2}.' -f $entry.Deleted, ($entry.Bytes/1MB), $entry.Skipped)
}
function Get-PulseSnapshot {
    # Metricas de solo lectura. Se guardan para poder comparar antes/despues.
    $os = $null; try { $os = Get-SystemInfo } catch { }
    $windows=''; $build=''; $arch=''; $ramTotal=$null; $ramFree=$null; $bootMinutes=$null
    if ($os) {
        if ($os.PSObject.Properties['Caption'] -and $os.Caption) { $windows=[string]$os.Caption }
        if ($os.PSObject.Properties['BuildNumber'] -and $os.BuildNumber) { $build=[string]$os.BuildNumber }
        if ($os.PSObject.Properties['OSArchitecture'] -and $os.OSArchitecture) { $arch=[string]$os.OSArchitecture }
        if ($os.PSObject.Properties['TotalVisibleMemorySize'] -and $os.TotalVisibleMemorySize) { $ramTotal=[math]::Round([double]$os.TotalVisibleMemorySize/1KB,0) }
        if ($os.PSObject.Properties['FreePhysicalMemory'] -and $os.FreePhysicalMemory) { $ramFree=[math]::Round([double]$os.FreePhysicalMemory/1KB,0) }
        if ($os.PSObject.Properties['LastBootUpTime'] -and $os.LastBootUpTime) { $bootMinutes=[math]::Round(((Get-Date)-$os.LastBootUpTime).TotalMinutes,0) }
    }
    $diskFree=$null; $diskTotal=$null
    try {
        $disk=Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $env:SystemDrive + "'")
        if ($disk -and $null -ne $disk.FreeSpace) { $diskFree=[math]::Round([double]$disk.FreeSpace/1GB,2); $diskTotal=[math]::Round([double]$disk.Size/1GB,2) }
    } catch { Write-Audit ('Disco no consultable: ' + $_.Exception.Message) }
    $services=$null; try { $services=@(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Running' }).Count } catch { }
    $processes=$null; try { $processes=@(Get-Process -ErrorAction SilentlyContinue).Count } catch { }
    $startup=$null; try { $startup=@(Get-CimInstance -ClassName Win32_StartupCommand -ErrorAction SilentlyContinue).Count } catch { }
    $power=''; try { $power=Get-PowerGuid } catch { }
    return [pscustomobject]@{
        Version=$script:Version; Time=(Get-Date -Format o); Computer=$env:COMPUTERNAME
        Windows=$windows; Build=$build; OSArchitecture=$arch
        RamTotalMB=$ramTotal; RamFreeMB=$ramFree; DiskFreeGB=$diskFree; DiskTotalGB=$diskTotal
        ServicesRunning=$services; Processes=$processes; StartupItems=$startup
        BootMinutes=$bootMinutes; PowerPlan=$power
    }
}
function Compare-PulseSnapshot($Previous,$Current) {
    # Solo compara las metricas presentes en ambos diagnosticos; el resto se omite.
    $metrics=@(
        @{ Prop='RamFreeMB'; Label='RAM libre'; Unit='MB' },
        @{ Prop='DiskFreeGB'; Label='Disco libre'; Unit='GB' },
        @{ Prop='ServicesRunning'; Label='Servicios activos'; Unit='' },
        @{ Prop='Processes'; Label='Procesos'; Unit='' },
        @{ Prop='StartupItems'; Label='Apps de inicio'; Unit='' }
    )
    $rows=@()
    foreach ($m in $metrics) {
        $before=$null; $after=$null
        if ($Previous.PSObject.Properties[$m.Prop]) { $before=$Previous.($m.Prop) }
        if ($Current.PSObject.Properties[$m.Prop]) { $after=$Current.($m.Prop) }
        if ($null -eq $before -or $null -eq $after) { continue }
        $delta=[math]::Round([double]$after-[double]$before,2)
        $sign=''; if ($delta -gt 0) { $sign='+' }
        $unit=''; if ($m.Unit) { $unit=' ' + $m.Unit }
        $rows+=[pscustomobject]@{ Metrica=$m.Label; Antes=[string]$before; Ahora=[string]$after; Cambio=($sign+[string]$delta+$unit) }
    }
    return $rows
}
function Save-PulseSnapshot($Snapshot) {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { [void](New-Item -ItemType Directory -Path $script:DataRoot -Force) }
    $file=Join-Path $script:DataRoot ('diagnostico-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
    Save-Json $file $Snapshot
    return $file
}
function Get-PreviousPulseSnapshot {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { return $null }
    $files=@(Get-ChildItem -LiteralPath $script:DataRoot -Filter 'diagnostico-*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    if (-not $files.Count) { return $null }
    try { return (Get-Content -LiteralPath $files[0].FullName -Raw | ConvertFrom-Json) }
    catch { Write-Audit ('Diagnostico anterior no legible: ' + $_.Exception.Message); return $null }
}
function Show-Diagnostics {
    Write-Info 'DIAGNOSTICO DE SOLO LECTURA'
    $snapshot=Get-PulseSnapshot
    $cpu=@(); try { $cpu=@(Get-CimInstance -ClassName Win32_Processor | ForEach-Object { ([string]$_.Name).Trim() }) } catch { }
    Write-Host ('Sistema: {0}; compilacion {1}; {2}' -f $snapshot.Windows, $snapshot.Build, $snapshot.OSArchitecture)
    if ($cpu.Count) { Write-Host ('CPU: ' + ($cpu -join '; ')) }
    if ($null -ne $snapshot.RamTotalMB) { Write-Host ('RAM: {0:N1} GB total, {1:N1} GB libre' -f ($snapshot.RamTotalMB/1024), ($snapshot.RamFreeMB/1024)) }
    if ($null -ne $snapshot.DiskFreeGB) { Write-Host ('Disco {0} {1:N1} GB libres de {2:N1} GB' -f $env:SystemDrive, $snapshot.DiskFreeGB, $snapshot.DiskTotalGB) }
    if ($null -ne $snapshot.ServicesRunning) { Write-Host ('Servicios activos: {0}; procesos: {1}; apps de inicio: {2}' -f $snapshot.ServicesRunning, $snapshot.Processes, $snapshot.StartupItems) }
    if ($null -ne $snapshot.BootMinutes) { Write-Host ('Encendido desde hace {0} min' -f $snapshot.BootMinutes) }
    if ($snapshot.PowerPlan) { Write-Host ('Plan de energia: ' + $snapshot.PowerPlan) }
    Write-Host ''
    Write-Info 'Procesos con mayor memoria privada (MB):'
    Get-Process | Sort-Object PrivateMemorySize64 -Descending | Select-Object -First 8 ProcessName,@{N='MB';E={[math]::Round($_.PrivateMemorySize64/1MB,1)}} | Format-Table -AutoSize | Out-Host
    Write-Info 'Inicio automatico (informativo):'
    try { Get-CimInstance -ClassName Win32_StartupCommand | Select-Object Name,Location,User | Format-Table -AutoSize | Out-Host }
    catch { Write-Warn ('No se pudo leer el inicio automatico: ' + $_.Exception.Message) }
    $previous=Get-PreviousPulseSnapshot
    if ($previous -and $previous.Computer -eq $env:COMPUTERNAME) {
        Write-Info ('Comparacion con el diagnostico anterior (' + [string]$previous.Time + '):')
        $rows=@(Compare-PulseSnapshot $previous $snapshot)
        if ($rows.Count) { $rows | Format-Table -AutoSize | Out-Host }
        else { Write-Host 'El diagnostico anterior no tiene metricas comparables.' }
        Write-Host 'Mas RAM/disco libre y menos servicios, procesos o apps de inicio indican menos carga; no son una medida de FPS.' -ForegroundColor DarkGray
    } elseif ($previous) {
        Write-Warn 'El diagnostico anterior es de otro equipo; no se compara.'
    } else {
        Write-Host 'No hay un diagnostico anterior guardado: este sera la referencia.'
    }
    Write-Info ('Diagnostico guardado: ' + (Save-PulseSnapshot $snapshot))
    Write-Warn 'No se cierran procesos ni se deshabilitan servicios automaticamente.'
    Write-Host 'Para inicio/almacenamiento/efectos: opcion 11. Repite la opcion 2 tras optimizar y reiniciar para comparar.'
}
function Undo-Session {
    $folder = Join-Path $script:DataRoot 'Backups'
    $files = @(Get-ChildItem -LiteralPath $folder -Filter '*.json' | Sort-Object Name -Descending)
    if ($files.Count -eq 0) { Write-Info 'No hay respaldos.'; return }
    for ($i=0; $i -lt $files.Count; $i++) { Write-Host ('{0} - {1}' -f ($i+1), $files[$i].BaseName) }
    $n=0; $c = Read-Host 'Numero de respaldo (Enter cancela)'
    if ([string]::IsNullOrWhiteSpace($c)) { return }
    if (-not [int]::TryParse($c,[ref]$n) -or $n -lt 1 -or $n -gt $files.Count) { throw 'Seleccion invalida.' }
    $file = $files[$n-1].FullName
    $backup = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    if ($backup.Schema -ne 1 -or $backup.UserSid -ne (Get-UserSid) -or $backup.Computer -ne $env:COMPUTERNAME) { throw 'Respaldo incompatible o de otro usuario/equipo.' }
    foreach ($entry in @($backup.Registry)) {
        Assert-AllowedSetting $entry.Original.Path $entry.Original.Name
        if ($entry.Original.Name -eq $script:Settings.RestoreFrequency.Name) { throw 'Respaldo de ajustes no valido.' }
    }
    Write-Host ('Ajustes guardados: {0}; plan de energia: {1}' -f @($backup.Registry).Count, [bool]$backup.PowerOriginal)
    Write-Warn 'Revertir sobrescribe los ajustes actuales con los originales de ese respaldo, incluso si los cambiaste despues.'
    Write-Warn 'NO recupera apps, datos ni temporales y NO revierte herramientas externas. No necesita un punto de restauracion disponible.'
    if (-not (Confirm-Word 'Si tienes varios respaldos, revierte primero el mas reciente.' 'REVERTIR')) { return }
    $errors=0
    $errors += Undo-IntegratedUI $backup $file
    $errors += Undo-Extras $backup $file
    $errors += Undo-DebloatTasks $backup $file
    $errors += Undo-Startup $backup $file
    $errors += Undo-Processes $backup $file
    $entries = @($backup.Registry)
    [array]::Reverse($entries)
    foreach ($entry in $entries) {
        if ($entry.State -eq 'Reverted') { continue }
        try {
            Restore-Reg $entry.Original
            $entry.State='Reverted'; Save-Json $file $backup
            Write-Audit ('Revertido ' + $entry.Id); Write-Info ('OK: ' + $entry.Id)
        } catch { $errors++; Write-Warn ($entry.Id + ': ' + $_.Exception.Message) }
    }
    if ($backup.PowerOriginal) {
        try { Set-PowerGuid $backup.PowerOriginal; $backup.PowerOriginal=$null; Save-Json $file $backup; Write-Info 'Plan original restaurado.' }
        catch { $errors++; Write-Warn $_.Exception.Message }
    }
    if ($errors -eq 0) { $backup.Status='Reverted'; Save-Json $file $backup; Write-Info 'Reversion local completada. Cierra sesion o reinicia cuando quieras.' }
    else { Write-Warn 'Reversion parcial. Reintenta con el mismo respaldo o usa Restaurar sistema.' }
    # Never keep an old baseline active after a rollback attempt.
    $script:Session=$null; $script:SessionFile=$null
}
function Show-WindowsTools {
    Write-Host '1 - Apps de inicio (revisar manualmente)'
    Write-Host '2 - Almacenamiento de Windows (revisar antes de borrar)'
    Write-Host '3 - Efectos visuales'
    Write-Host '4 - Proteccion del sistema'
    Write-Host '5 - Restaurar sistema (Windows pedira confirmacion)'
    Write-Host '6 - Microsoft Store (reinstalar apps)'
    Write-Host '7 - Carpeta de registros y respaldos'
    Write-Host '0 - Volver'
    switch (Read-Host 'Opcion') {
        '1' { Start-Process 'ms-settings:startupapps' }
        '2' { Start-Process 'ms-settings:storagesense' }
        '3' { Start-Process "$env:SystemRoot\System32\SystemPropertiesPerformance.exe" }
        '4' { Start-Process "$env:SystemRoot\System32\SystemPropertiesProtection.exe" }
        '5' { Start-Process "$env:SystemRoot\System32\rstrui.exe" }
        '6' { Start-Process 'ms-windows-store:' }
        '7' { Start-Process explorer.exe -ArgumentList ('"' + $script:DataRoot + '"') }
        '0' { return }
        default { throw 'Opcion no valida.' }
    }
}
function Show-EquipmentSummary {
    # Resumen rapido al iniciar. Si un dato no esta disponible se indica, no se rellena con ceros.
    try {
        Write-Host ''
        Write-Info ('PulsoPC ' + $script:Version + ' | resumen del equipo')
        $os = $null; try { $os = Get-SystemInfo } catch { }
        if ($os) { Write-Host ('  Windows: ' + [string]$os.Caption + ' ' + [string]$os.BuildNumber) }
        $cpu = $null; try { $cpu = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0] } catch { }
        if ($cpu -and $cpu.PSObject.Properties['Name']) {
            $cores = ''; if ($cpu.PSObject.Properties['NumberOfCores']) { $cores = [string]$cpu.NumberOfCores + 'C/' + [string]$cpu.NumberOfLogicalProcessors + 'T' }
            Write-Host ('  CPU: ' + ([string]$cpu.Name).Trim() + ' ' + $cores)
        } else { Write-Host '  CPU: no consultable.' }
        try {
            $totalMB = [double]$os.TotalVisibleMemorySize/1KB; $freeMB = [double]$os.FreePhysicalMemory/1KB
            Write-Host ('  RAM: ' + [math]::Round($totalMB/1024,1) + ' GB (' + [math]::Round($freeMB/1024,1) + ' GB libres)')
        } catch { Write-Host '  RAM: no consultable.' }
        try {
            foreach ($g in @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop)) {
                $vram = ''
                if ($g.PSObject.Properties['AdapterRAM'] -and $g.AdapterRAM) { $vram = ' (' + [math]::Round([double]$g.AdapterRAM/1MB,0) + ' MB VRAM aprox.)' }
                Write-Host ('  GPU: ' + ([string]$g.Name).Trim() + $vram + ' | driver ' + [string]$g.DriverVersion)
            }
        } catch { Write-Host '  GPU: no consultable.' }
        try {
            $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $env:SystemDrive + "'") -ErrorAction Stop
            if ($disk) { Write-Host ('  Disco ' + $env:SystemDrive + ': ' + [math]::Round([double]$disk.FreeSpace/1GB,1) + ' GB libres de ' + [math]::Round([double]$disk.Size/1GB,1) + ' GB') }
        } catch { Write-Host '  Disco: no consultable.' }
        try {
            $problems = @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction Stop | Where-Object { $_.PSObject.Properties['ConfigManagerErrorCode'] -and [int]$_.ConfigManagerErrorCode -ne 0 })
            if ($problems.Count) { Write-Warn ('  Dispositivos con error: ' + $problems.Count + ' (opcion 17).') }
            else { Write-Host '  Dispositivos con error: ninguno.' }
        } catch { }
        Write-Host '  Diagnostico completo: opcion 2. Inventario y motor: opcion 15.' -ForegroundColor DarkGray
    } catch { Write-Audit ('Resumen inicial no disponible: ' + $_.Exception.Message) }
}
function Start-App {
    if ($env:OS -ne 'Windows_NT') { throw 'Esta app requiere Windows 10/11.' }
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -lt 1) { throw 'Usa Iniciar.cmd: requiere Windows PowerShell 5.1, no PowerShell 7.' }
    if (-not [Environment]::Is64BitProcess) { throw 'Usa Windows PowerShell de 64 bits mediante Iniciar.cmd.' }
    $sid = Get-UserSid
    if ($ExpectedUserSid -and $ExpectedUserSid -ne $sid) { throw 'El UAC cambio de usuario. Entra con una cuenta administradora y lanza la app desde esa misma cuenta para no modificar otro perfil.' }
    # Solo en el arranque: el relanzamiento elevado por UAC no las vuelve a abrir.
    if (-not $ExpectedUserSid) { Open-AuthorSites }
    if (-not (Test-Admin)) {
        $args = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -ExpectedUserSid "' + $sid + '"'
        try { [void](Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $args -Verb RunAs) }
        catch { throw ('No se pudo obtener permiso de administrador (UAC cancelado o bloqueado). No se han aplicado cambios. ' + $_.Exception.Message) }
        return
    }
    $os = Get-SystemInfo
    if ([int]$os.ProductType -ne 1 -or [int]$os.BuildNumber -lt 10240) { throw 'Compatible solo con Windows cliente 10/11, no Windows Server.' }
    Initialize-Data
    Show-EquipmentSummary
    try { $Host.UI.RawUI.WindowTitle = 'PulsoPC - terminal de optimizacion' } catch { }
    $mutex = New-Object Threading.Mutex($false, ('Local\PulsoPC-' + $sid))
    $locked=$false
    try {
        try { $locked=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked=$true }
        if (-not $locked) { throw 'PulsoPC ya esta abierto. No ejecutes dos instancias.' }
        if (Test-Path -LiteralPath (Join-Path $script:DataRoot 'restore-frequency-recovery.json')) {
            Write-Warn 'La creacion anterior se interrumpio. Recuperando su frecuencia original antes de mostrar el menu...'
            Repair-RestoreFrequency
            Write-Info 'Frecuencia original recuperada. Las optimizaciones siguen bloqueadas hasta crear un punto nuevo.'
        }
        Restore-CleanupProfile
        $exitRequested=$false
        while (-not $exitRequested) {
            Show-Menu
            $choice = Read-Host 'Escribe un numero'
            try {
                switch ($choice) {
                    '1' { Invoke-AllInOne }
                    '2' { Show-Diagnostics }
                    '3' { Invoke-VisualMode }
                    '4' { Invoke-MicrosoftMode }
                    '5' { if (-not $script:Session) { Prepare-Protection }; Remove-OptionalApps }
                    '6' { Invoke-AIMode }
                    '7' { Invoke-CleanupMode }
                    '8' { Show-InstalledSoftware }
                    '9' { Show-PowerTools }
                    '10' { Undo-Session }
                    '11' { Show-WindowsTools }
                    '12' { Configure-V2Profile }
                    '13' { Invoke-WifiMode }
                    '14' { Invoke-DebloatMode }
                    '15' { Invoke-InventarioMode }
                    '16' { Invoke-RendimientoMode }
                    '17' { Invoke-DriverMode }
                    '18' { Invoke-RedMode }
                    '19' { Invoke-StartupMode }
                    '20' { Invoke-DpcMode }
                    '21' { Invoke-RendimientoCompare }
                    '22' { Invoke-ProcessosMode }
                    '23' { Invoke-SaludMode }
                    '24' { Invoke-FabricantesMode }
                    '25' { Invoke-PlataformaMode }
                    '26' { Invoke-GamingMode }
                    '27' { Invoke-RedAvanzadaMode }
                    '28' { Invoke-LimpiezaMode }
                    '29' { Invoke-PerfilesMode }
                    '30' { Invoke-CorrelacionMode }
                    '0' { $exitRequested=$true }
                    default { Write-Warn 'Opcion no valida.' }
                }
            } catch {
                Write-Warn ('ERROR: ' + $_.Exception.Message)
                Write-Audit ('ERROR: ' + $_.Exception.Message)
                Write-Host 'Si fallo la proteccion: opcion 11 > 4. Si fallo un paso, revisa su informe/registro en opcion 11 > 7.'
            }
            if (-not $exitRequested) { Wait-Menu }
        }
        Write-Audit 'Fin de la sesion.'
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
}

. (Join-Path $script:AppRoot 'Integrado.ps1')
. (Join-Path $script:AppRoot 'Extras-v3.ps1')
. (Join-Path $script:AppRoot 'Inventario.ps1')
. (Join-Path $script:AppRoot 'Debloat.ps1')
. (Join-Path $script:AppRoot 'Rendimiento.ps1')
. (Join-Path $script:AppRoot 'Controladores.ps1')
. (Join-Path $script:AppRoot 'Red.ps1')
. (Join-Path $script:AppRoot 'Inicio.ps1')
. (Join-Path $script:AppRoot 'Procesos.ps1')
. (Join-Path $script:AppRoot 'Salud.ps1')
. (Join-Path $script:AppRoot 'Fabricantes.ps1')
. (Join-Path $script:AppRoot 'Plataforma.ps1')
. (Join-Path $script:AppRoot 'Gaming.ps1')
. (Join-Path $script:AppRoot 'Limpieza.ps1')
. (Join-Path $script:AppRoot 'Perfiles.ps1')
. (Join-Path $script:AppRoot 'Correlacion.ps1')
. (Join-Path $script:AppRoot 'Motor.ps1')

if ($ValidateOnly) {
    $tokens=$null; $parseErrors=$null
    $allErrors=@()
    foreach ($source in @($PSCommandPath,(Join-Path $script:AppRoot 'Integrado.ps1'),(Join-Path $script:AppRoot 'Extras-v3.ps1'),(Join-Path $script:AppRoot 'Inventario.ps1'),(Join-Path $script:AppRoot 'Debloat.ps1'),(Join-Path $script:AppRoot 'Rendimiento.ps1'),(Join-Path $script:AppRoot 'Controladores.ps1'),(Join-Path $script:AppRoot 'Red.ps1'),(Join-Path $script:AppRoot 'Inicio.ps1'),(Join-Path $script:AppRoot 'Procesos.ps1'),(Join-Path $script:AppRoot 'Salud.ps1'),(Join-Path $script:AppRoot 'Fabricantes.ps1'),(Join-Path $script:AppRoot 'Plataforma.ps1'),(Join-Path $script:AppRoot 'Gaming.ps1'),(Join-Path $script:AppRoot 'Limpieza.ps1'),(Join-Path $script:AppRoot 'Perfiles.ps1'),(Join-Path $script:AppRoot 'Correlacion.ps1'),(Join-Path $script:AppRoot 'Motor.ps1'))) {
        [void][Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$parseErrors)
        $allErrors+=@($parseErrors)
    }
    foreach ($source in @('LimpiezaSegura.cs','EfectosWindows.cs')) {
        if (-not (Test-Path -LiteralPath (Join-Path $script:AppRoot $source))) { throw ('Falta un componente: '+$source) }
    }
    if ($allErrors.Count) { $allErrors | Format-List | Out-Host; exit 1 }
    Write-Output ('PulsoPC ' + $script:Version + ': sintaxis valida. No se han realizado cambios al sistema.')
} elseif (-not $LibraryOnly) {
    try { Start-App } catch { Write-Warn $_.Exception.Message; [void](Read-Host 'Pulsa Enter para cerrar'); exit 1 }
}
