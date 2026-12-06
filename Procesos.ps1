# PulsoPC 4.0 - Procesos y servicios avanzados.
# Analiza procesos, servicios, svchost, terceros, tareas, residentes de arranque y apps UWP en segundo plano.
# Clasifica cada elemento y solo permite desactivar PRESCINDIBLE, con original guardado y reversion.
# Nunca termina procesos a la fuerza ni desactiva seguridad, red, audio, sesion, RPC o Windows Update.

$script:EssentialServices = @(
    'RpcSs','RpcEptMapper','DcomLaunch','BrokerInfrastructure','SystemEventsBroker','PlugPlay','Power',
    'ProfSvc','SamSs','LSM','EventLog','Schedule','Themes','UserManager','AudioSrv','Audiosrv','AudioEndpointBuilder',
    'CryptSvc','gpsvc','WinDefend','mpssvc','wuauserv','Dhcp','Dnscache','NlaSvc','netprofm','nsi','LanmanWorkstation',
    'Winmgmt','Wcmsvc','StateRepository','camsvc','TextInputManagementService','TrustedInstaller','msiserver',
    'SecurityHealthService','SENS','BFE','FrameServer','SessionEnv','TermService','umrdp','WpnService','CDPSvc'
)

# Reglas de servicios conocidos. El orden importa: el primero que coincide decide.
$script:ServiceRules = @(
    @{ Class='PRESCINDIBLE'; Names=@('DiagTrack','dmwappushservice'); Reason='Telemetria y diagnostico de uso de Windows.'; Consequences='Windows deja de enviar datos de uso; las actualizaciones siguen funcionando.' }
    @{ Class='PRESCINDIBLE'; Names=@('WerSvc'); Reason='Informes de errores a Microsoft; no repara nada por si mismo.'; Consequences='Se pierde el informe automatico; los errores siguen en el Visor de eventos.' }
    @{ Class='PRESCINDIBLE'; Names=@('MapsBroker','RetailDemo','WalletService','RemoteRegistry'); Reason='Mapas sin conexion, modo demostracion, cartera y registro remoto.'; Consequences='Esas funciones dejan de estar disponibles hasta revertir.' }
    @{ Class='PRESCINDIBLE'; Names=@('XblAuthManager','XblGameSave','XboxGipSvc','XboxNetApiSvc'); Reason='Servicios de Xbox que solo se usan con juegos de Xbox/Game Pass.'; Consequences='Si juegas a titulos de Xbox o usas Game Pass, dejaran de funcionar hasta revertir.' }
    @{ Class='RECOMENDADO'; Names=@('WSearch'); Reason='Indice de busqueda de Windows: acelera la busqueda de archivos y correo.'; Consequences='La busqueda del menu Inicio y del Explorador se vuelve mas lenta.' }
    @{ Class='RECOMENDADO'; Names=@('SysMain'); Reason='Prefetch y supervision de memoria; en HDD aporta, en SSD el beneficio es discutido.'; Consequences='El primer arranque de programas puede tardar mas; no se pierden datos.' }
    @{ Class='RECOMENDADO'; Names=@('wuauserv','BITS','UsoSvc','WaaSMedicSvc'); Reason='Actualizaciones de Windows y transferencias en segundo plano.'; Consequences='Windows dejaria de actualizarse: no se recomienda.' }
    @{ Class='OPCIONAL'; Names=@('Spooler','Fax','TabletInputService','WMPNetworkSvc','icssvc','SharedAccess'); Reason='Cola de impresion, fax, teclado tactil, multimedia en red y conexion compartida.'; Consequences='Deja de funcionar esa impresora, el tactil o la conexion compartida.' }
)

$script:ProcessRules = @(
    @{ Class='ESENCIAL'; Pattern='^(System|Idle|Registry|Memory Compression|smss|csrss|wininit|winlogon|services|lsass|svchost|fontdrvhost|dwm|explorer|sihost|taskhostw|RuntimeBroker|ShellExperienceHost|StartMenuExperienceHost|SearchHost|MsMpEng|NisSrv|SecurityHealthService|SecurityHealthSystray|ctfmon|TextInputHost)$'; Reason='Componente del propio Windows o de su seguridad.'; Consequences='Podria perderse estabilidad, seguridad o el escritorio.' }
    @{ Class='PRESCINDIBLE'; Pattern='(?i)(jusched|java.*update|sunjavaupdate|adobe ?arm|adobegc|googleupdate|edgeupdate|msedgeupdate|microsoftedgeupdate|ccleaner|wildtangent|ask\.com|bingwallpaper|hp.*participation|realplayer|driverbooster|driver ?easy)'; Reason='Actualizador o promocion de un programa que no necesita estar residente.'; Consequences='Ninguna funcional: se actualiza al abrir el programa.' }
    @{ Class='RECOMENDADO'; Pattern='(?i)(nvidia|nvcontainer|nvdisplay|amdrsserv|amdow|radeonsoftware|igfx|intel.*graphics|rtkauduservice|realtek|synaptics|syntp|logi|razer|corsair|armourycrate|myasus|lenovo ?vantage|dell|hp ?support|onedrive|defender|malwarebytes|eset|kaspersky|bitdefender|avast|avg)'; Reason='Seguridad, audio, entrada, drivers o sincronizacion del fabricante.'; Consequences='Perderias actualizaciones, sincronizacion o control del hardware.' }
    @{ Class='OPCIONAL'; Pattern='(?i)(steam|epicgames|galaxyclient|battle\.net|discord|spotify|teams|slack|zoom|dropbox|googledrive|origin|ubisoft|ea ?app|telegram|whatsapp|obs|medal|overwolf)'; Reason='Aplicacion de uso voluntario.'; Consequences='Se abre a mano cuando la necesites; no pierdes datos.' }
)

function Get-ProcessClassification([string]$Name, [string]$Company, [string]$Path) {
    # Clasificacion por nombre y fabricante. Lo que no se reconoce queda DESCONOCIDO y no se toca.
    $text = ([string]$Name).Trim()
    foreach ($rule in $script:ProcessRules) {
        if ($text -match $rule.Pattern) {
            return [pscustomobject]@{ Class=$rule.Class; Reason=$rule.Reason; Consequences=$rule.Consequences }
        }
    }
    return [pscustomobject]@{ Class='DESCONOCIDO'; Reason='PulsoPC no reconoce este proceso; puede ser necesario.'; Consequences='No se puede garantizar que sea prescindible: no se toca.' }
}

function Get-ServiceClassification([string]$Name) {
    if ($script:EssentialServices -contains $Name) {
        return [pscustomobject]@{ Class='ESENCIAL'; Reason='Servicio base de Windows (seguridad, red, sesion, RPC o actualizaciones).'; Consequences='Desactivarlo puede romper el inicio de sesion, la red o la seguridad.' }
    }
    foreach ($rule in $script:ServiceRules) {
        if ($rule.Names -contains $Name) {
            return [pscustomobject]@{ Class=$rule.Class; Reason=$rule.Reason; Consequences=$rule.Consequences }
        }
    }
    return [pscustomobject]@{ Class='DESCONOCIDO'; Reason='Servicio no reconocido; puede pertenecer a un programa instalado.'; Consequences='No se puede garantizar que sea prescindible: no se desactiva.' }
}

function Get-ServiceTuningPlan([string]$StorageType, [double]$RamGB, [bool]$IsLaptop) {
    # Plan razonado para los servicios que la version anterior desactivaba en bloque.
    # Ningun servicio de seguridad, red, audio, sesion, RPC, drivers o Windows Update entra aqui.
    $names = @('DiagTrack','dmwappushservice','WSearch','SysMain','WerSvc','MapsBroker','RetailDemo','RemoteRegistry','WalletService')
    $rows = @()
    foreach ($name in $names) {
        $cls = Get-ServiceClassification $name
        $decision = 'APLICAR'
        $reason = $cls.Reason
        if ($cls.Class -eq 'ESENCIAL') { $decision = 'BLOQUEADO POR SEGURIDAD'; $reason = $cls.Reason }
        elseif ($cls.Class -eq 'DESCONOCIDO') { $decision = 'OMITIR'; $reason = 'Servicio no reconocido: se deja como esta.' }
        elseif ($name -eq 'WSearch') {
            if ($StorageType -match 'HDD') { $decision = 'OMITIR'; $reason = 'Disco mecanico detectado: el indice evita lecturas aleatorias, que es donde el HDD pierde rendimiento. No se propone desactivarlo.' }
            else { $decision = 'MANUAL'; $reason = 'En SSD el beneficio de desactivarlo no esta demostrado y depende de si usas la busqueda. Decides tu; se guarda el original.' }
        } elseif ($name -eq 'SysMain') {
            if ($StorageType -match 'HDD') { $decision = 'OMITIR'; $reason = 'Con HDD, SysMain (prefetch) reduce el tiempo de carga de programas. No se propone desactivarlo.' }
            elseif ($RamGB -gt 0 -and $RamGB -lt 8) { $decision = 'OMITIR'; $reason = ('Con ' + $RamGB + ' GB de RAM la supervision de memoria ayuda a no paginar en exceso. No se propone desactivarlo.') }
            else { $decision = 'MANUAL'; $reason = 'En SSD y con RAM suficiente el efecto es pequeno y no hay beneficio medible garantizado. Decides tu; se guarda el original.' }
        }
        if ($IsLaptop -and $name -in @('WSearch','SysMain')) {
            $reason += ' Portatil: desactivar servicios puede aumentar el consumo en reposo; mide antes y despues.'
        }
        $rows += [pscustomobject]@{ Service=$name; Class=$cls.Class; Decision=$decision; Reason=$reason; Consequences=$cls.Consequences }
    }
    return @($rows)
}

function Get-ServiceUsageEvidence([string]$Name) {
    # Consumo real del proceso del servicio, si Windows lo expone. Sin dato no se inventa.
    $row = [pscustomobject]@{ Service=$Name; CpuPercent=$null; RamMB=$null; Status='no disponible' }
    try {
        $proc = @(Get-Process -Name $Name -ErrorAction Stop)
        if (-not $proc.Count) { $row.Status = 'no esta en ejecucion'; return $row }
        $first = $proc[0].TotalProcessorTime.TotalMilliseconds
        $logical = [int][Environment]::ProcessorCount
        Start-Sleep -Milliseconds 300
        $proc[0].Refresh()
        $delta = $proc[0].TotalProcessorTime.TotalMilliseconds - $first
        if ($delta -ge 0 -and $logical -gt 0) { $row.CpuPercent = [math]::Round(($delta / 300 / $logical) * 100, 2) }
        $row.RamMB = [math]::Round($proc[0].WorkingSet64/1MB,1)
        $row.Status = 'medido'
    } catch { $row.Status = 'no disponible' }
    return $row
}

function Get-SvchostGroups {
    # Agrupa los servicios alojados en cada svchost para que el usuario vea que hay dentro.
    $groups = @()
    try {
        $byPid = @{}
        foreach ($s in @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)) {
            $pidValue = $null
            if ($s.PSObject.Properties['ProcessId'] -and $s.ProcessId) { $pidValue = [int]$s.ProcessId }
            if (-not $pidValue) { continue }
            if (-not $byPid.ContainsKey($pidValue)) { $byPid[$pidValue] = @() }
            $byPid[$pidValue] += [string]$s.Name
        }
        foreach ($key in @($byPid.Keys)) {
            $groups += [pscustomobject]@{ ProcessId=[int]$key; Services=@($byPid[$key] | Sort-Object); Count=@($byPid[$key]).Count }
        }
        $groups = @($groups | Sort-Object Count -Descending)
    } catch { Write-Audit ('svchost no consultable: ' + $_.Exception.Message) }
    return @($groups)
}

function Get-ServiceCatalogue {
    $rows = @()
    try {
        foreach ($s in @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)) {
            $name = [string]$s.Name
            $cls = Get-ServiceClassification $name
            $startMode = ''
            if ($s.PSObject.Properties['StartMode']) { $startMode = [string]$s.StartMode }
            $path = ''
            if ($s.PSObject.Properties['PathName'] -and $s.PathName) { $path = [string]$s.PathName }
            $state = ''
            if ($s.PSObject.Properties['State']) { $state = [string]$s.State }
            $rows += [pscustomobject]@{
                Name=$name; DisplayName=$(if ($s.PSObject.Properties['DisplayName']) { [string]$s.DisplayName } else { '' })
                Class=$cls.Class; Reason=$cls.Reason; Consequences=$cls.Consequences
                StartMode=$startMode; State=$state; Path=$path
                ThirdParty=([bool]($path -and $path -notmatch '(?i)\\Windows\\(System32|SysWOW64|servicing|WinSxS)\\|^\\SystemRoot\\'))
            }
        }
    } catch { Write-Audit ('Servicios no consultables: ' + $_.Exception.Message) }
    return @($rows)
}

function Get-AdvancedProcessList {
    $rows = @()
    try {
        $first = @{}
        $logical = [int][Environment]::ProcessorCount
        foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
            try { $first[$p.Id] = $p.TotalProcessorTime.TotalMilliseconds } catch { }
        }
        Start-Sleep -Milliseconds 700
        foreach ($p in @(Get-Process -ErrorAction SilentlyContinue)) {
            try {
                $cpu = $null
                if ($first.ContainsKey($p.Id)) {
                    $delta = $p.TotalProcessorTime.TotalMilliseconds - $first[$p.Id]
                    if ($delta -ge 0 -and $logical -gt 0) { $cpu = [math]::Round(($delta / 700 / $logical) * 100, 2) }
                }
                $path = ''
                try { if ($p.PSObject.Properties['Path']) { $path = [string]$p.Path } } catch { $path = '' }
                $company = ''
                try { if ($path -and $p.PSObject.Properties['Company']) { $company = [string]$p.Company } } catch { $company = '' }
                $cls = Get-ProcessClassification $p.ProcessName $company $path
                $rows += [pscustomobject]@{
                    Name=$p.ProcessName; Id=$p.Id; CpuPercent=$cpu
                    RamMB=[math]::Round($p.WorkingSet64/1MB,1)
                    Company=$company; Path=$path; Class=$cls.Class; Reason=$cls.Reason; Consequences=$cls.Consequences
                    DiskActivity='no disponible'; NetworkActivity='no disponible'
                }
            } catch { }
        }
        $rows = @($rows | Sort-Object RamMB -Descending)
    } catch { Write-Audit ('Procesos no consultables: ' + $_.Exception.Message) }
    return @($rows)
}

function Get-SignatureStatus([string]$Path) {
    # Firma digital del ejecutable, solo si la ruta es local y existe.
    if (-not $Path) { return 'sin ruta' }
    $exe = $Path.Trim()
    if ($exe.StartsWith('"')) { $exe = $exe.Substring(1).Split('"')[0] }
    elseif ($exe -match '^(.+?\.exe)') { $exe = $matches[1] }
    else { $exe = ($exe -split ' ')[0] }
    $exe = $exe -replace '^\\SystemRoot\\', ($env:SystemRoot + '\')
    try {
        if (-not (Test-Path -LiteralPath $exe)) { return 'no verificable (ruta no accesible)' }
        $sig = Get-AuthenticodeSignature -LiteralPath $exe -ErrorAction Stop
        if ($sig -and $sig.Status -eq 'Valid') {
            $subject = ''
            if ($sig.PSObject.Properties['SignerCertificate'] -and $sig.SignerCertificate) { $subject = [string]$sig.SignerCertificate.Subject }
            return ('firmada: ' + $subject)
        }
        return ('no valida (' + [string]$sig.Status + ')')
    } catch { return 'no verificable' }
}

function Get-ScheduledTaskReport {
    $rows = @()
    try {
        foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
            $taskPath = ''
            if ($t.PSObject.Properties['TaskPath']) { $taskPath = [string]$t.TaskPath }
            $taskName = ''
            if ($t.PSObject.Properties['TaskName']) { $taskName = [string]$t.TaskName }
            $state = ''
            if ($t.PSObject.Properties['State']) { $state = [string]$t.State }
            if ($state -eq 'Disabled') { continue }
            $triggers = @()
            foreach ($tr in @($t.Triggers)) { if ($tr -and $tr.CimClass) { $triggers += [string]$tr.CimClass.CimClassName } }
            $rows += [pscustomobject]@{
                Path=$taskPath; Name=$taskName; State=$state
                Triggers=@($triggers); RunsAtLogon=([bool](@($triggers) -match 'LogonTrigger|BootTrigger'))
                ThirdParty=(-not ($taskPath -match '^\\Microsoft\\'))
            }
        }
    } catch { Write-Audit ('Tareas programadas no consultables: ' + $_.Exception.Message) }
    return @($rows)
}

function Get-UwpBackgroundList {
    # Apps UWP con permiso de ejecucion en segundo plano (solo lectura del estado por usuario).
    $rows = @()
    $root = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
    try {
        if (-not (Test-Path -LiteralPath $root)) { return @() }
        foreach ($child in @(Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue)) {
            $props = Get-ItemProperty -LiteralPath $child.PSPath -ErrorAction SilentlyContinue
            $disabled = $null
            if ($props -and $props.PSObject.Properties['Disabled']) { $disabled = [int]$props.Disabled }
            $rows += [pscustomobject]@{ Package=$child.PSChildName; Disabled=$disabled }
        }
    } catch { Write-Audit ('Apps UWP en segundo plano no consultables: ' + $_.Exception.Message) }
    return @($rows)
}

function Enable-ProcessJournal {
    if (-not $script:Session) { return }
    if (-not $script:Session.PSObject.Properties['Services']) {
        Add-Member -InputObject $script:Session -NotePropertyName Services -NotePropertyValue @()
    }
}

function Disable-ServiceItem($ServiceRow) {
    Assert-Protection
    $name = [string]$ServiceRow.Name
    $cls = Get-ServiceClassification $name
    if ($cls.Class -ne 'PRESCINDIBLE') { throw ('Solo se desactivan servicios PRESCINDIBLE; ' + $name + ' es ' + $cls.Class + '.') }
    $svc = Get-Service -Name $name -ErrorAction Stop
    Enable-ProcessJournal
    if (-not @($script:Session.Services | Where-Object { $_.Name -eq $name }).Count) {
        $entry = [pscustomobject]@{
            Name=$name; OriginalStart=[string]$svc.StartType; WasRunning=($svc.Status -eq 'Running')
            Reason=$cls.Reason; State='Pending'; Time=(Get-Date -Format o)
        }
        $script:Session.Services = @($script:Session.Services) + @($entry); Save-Session
    }
    if ($svc.Status -eq 'Running') { Stop-Service -Name $name -Force -ErrorAction SilentlyContinue }
    Set-Service -Name $name -StartupType Disabled -ErrorAction Stop
    $now = [string](Get-Service -Name $name -ErrorAction Stop).StartType
    if ($now -ne 'Disabled') { throw ('Windows no dejo el servicio ' + $name + ' en Deshabilitado (quedo en ' + $now + ').') }
    foreach ($e in @($script:Session.Services | Where-Object { $_.Name -eq $name })) { $e.State='Applied' }
    Save-Session
    Write-Audit ('Servicio desactivado: ' + $name)
    return ('deshabilitado: ' + $name)
}

function Undo-Processes($Backup, [string]$File) {
    $errors = 0
    if (-not $Backup.PSObject.Properties['Services']) { return 0 }
    foreach ($s in @($Backup.Services)) {
        if ($s.State -eq 'Reverted') { continue }
        try {
            $mode = 'Manual'
            if ([string]$s.OriginalStart -eq 'Automatic') { $mode = 'Automatic' }
            elseif ([string]$s.OriginalStart -eq 'Disabled') { $mode = 'Disabled' }
            Set-Service -Name $s.Name -StartupType $mode -ErrorAction Stop
            if ($s.WasRunning) { Start-Service -Name $s.Name -ErrorAction SilentlyContinue }
            $s.State='Reverted'; Save-Json $File $Backup
            Write-Info ('OK: servicio restaurado ' + $s.Name)
        } catch { $errors++; Write-Warn ('Servicio ' + $s.Name + ': ' + $_.Exception.Message) }
    }
    return $errors
}

function Show-ProcessAnalysis {
    Write-Info 'PROCESOS, SERVICIOS, TAREAS Y SEGUNDO PLANO (solo lectura)'
    $procs = @(Get-AdvancedProcessList)
    $svcs = @(Get-ServiceCatalogue)
    $tasks = @(Get-ScheduledTaskReport)
    $uwp = @(Get-UwpBackgroundList)
    $groups = @(Get-SvchostGroups)
    Write-Host ('Procesos: ' + $procs.Count + ' | servicios: ' + $svcs.Count + ' | tareas activas: ' + $tasks.Count + ' | apps UWP con acceso en segundo plano: ' + $uwp.Count)
    Write-Host ''
    Write-Info 'Procesos con mas memoria (clasificados):'
    $procs | Select-Object -First 15 Name,Id,CpuPercent,RamMB,Class,Company | Format-Table -AutoSize | Out-Host
    Write-Host ''
    Write-Info 'Servicios de terceros en automatico:'
    $third = @($svcs | Where-Object { $_.ThirdParty -and $_.StartMode -eq 'Auto' })
    if ($third.Count) { $third | Select-Object Name,DisplayName,Class,State | Format-Table -AutoSize | Out-Host }
    else { Write-Host 'Ninguno detectado.' }
    Write-Host ''
    Write-Info 'Servicios alojados en svchost (los grupos mas grandes):'
    if ($groups.Count) {
        foreach ($g in @($groups | Select-Object -First 8)) {
            Write-Host ('  PID {0} ({1} servicios): {2}' -f $g.ProcessId, $g.Count, (($g.Services | Select-Object -First 8) -join ', '))
        }
    } else { Write-Host '  No consultable.' }
    Write-Host ''
    Write-Host 'Consumo de disco y red por proceso: Windows no lo expone de forma fiable por proceso sin ETW.' -ForegroundColor DarkGray
    Write-Host 'Se informa como no disponible en vez de inventarlo.' -ForegroundColor DarkGray
    Write-Warn 'No se termina ningun proceso a la fuerza. Los procesos DESCONOCIDO no se tocan.'
    return [pscustomobject]@{ Processes=$procs; Services=$svcs; Tasks=$tasks; Uwp=$uwp; Svchost=$groups }
}

function Invoke-ProcessosMode {
    $report = Show-ProcessAnalysis
    $plan = @(Get-ServiceTuningPlan -StorageType '' -RamGB 0 -IsLaptop $false)
    Write-Host ''
    Write-Info 'PLAN DE SERVICIOS SEGUN HARDWARE Y USO'
    $inv = $null
    try { $inv = Get-Inventario } catch { $inv = $null }
    $storage = ''
    if ($inv -and @($inv.Storage.Disks).Count) {
        foreach ($d in @($inv.Storage.Disks)) { if ($d.BusType -match 'NVMe') { $storage = 'NVMe' } elseif ($d.MediaType -match 'SSD') { if (-not $storage) { $storage = 'SSD' } } elseif ($d.MediaType -match 'HDD') { $storage = 'HDD'; break } }
    }
    $ramGB = 0
    if ($inv -and $inv.Ram.TotalMB) { $ramGB = [math]::Round([double]$inv.Ram.TotalMB/1024,1) }
    $laptop = $false
    if ($inv) { $laptop = [bool]$inv.System.IsLaptop }
    $plan = @(Get-ServiceTuningPlan -StorageType $storage -RamGB $ramGB -IsLaptop $laptop)
    foreach ($row in $plan) {
        $color = 'DarkGray'
        if ($row.Decision -eq 'APLICAR') { $color = 'Green' }
        elseif ($row.Decision -eq 'MANUAL') { $color = 'Yellow' }
        elseif ($row.Decision -eq 'BLOQUEADO POR SEGURIDAD') { $color = 'Red' }
        Write-Host ('  [{0}] {1} ({2}): {3}' -f $row.Decision, $row.Service, $row.Class, $row.Reason) -ForegroundColor $color
        if ($row.Decision -eq 'APLICAR') { Write-Host ('      Si se desactiva: ' + $row.Consequences) -ForegroundColor DarkGray }
    }
    $apply = @($plan | Where-Object { $_.Decision -eq 'APLICAR' })
    if (-not $apply.Count) { Write-Host 'No hay servicios prescindibles que desactivar.'; return $report }
    if (-not (Confirm-Word 'Desactivar los servicios marcados APLICAR? Se guarda su modo original y se revierte desde el menu 10.' 'REVISAR')) { return $report }
    for ($i=0; $i -lt $apply.Count; $i++) { Write-Host ('{0,2} - {1} ({2})' -f ($i+1), $apply[$i].Service, $apply[$i].Reason) }
    $answer = Read-Host 'Numeros separados por coma, TODOS o Enter para cancelar'
    if ([string]::IsNullOrWhiteSpace($answer)) { return $report }
    $selected = @()
    if ($answer -ceq 'TODOS') { $selected = $apply }
    else {
        foreach ($part in ($answer -split ',')) {
            $n = 0
            if (-not [int]::TryParse($part.Trim(), [ref]$n) -or $n -lt 1 -or $n -gt $apply.Count) { throw 'Seleccion invalida; no se ha desactivado nada.' }
            $selected += $apply[$n-1]
        }
    }
    if (-not (Confirm-Word 'Desactivar los servicios seleccionados? Cada uno guarda su modo original.' 'DESACTIVAR')) { return $report }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    $done = @(); $failed = @()
    foreach ($row in @($selected | Sort-Object Service -Unique)) {
        try { $done += (Disable-ServiceItem $row) } catch { $failed += ($row.Service + ': ' + $_.Exception.Message) }
    }
    if ($done.Count) { Write-Info ('Desactivados: ' + ($done -join '; ')) }
    if ($failed.Count) { Write-Warn ('No desactivados: ' + ($failed -join '; ')) }
    return $report
}
