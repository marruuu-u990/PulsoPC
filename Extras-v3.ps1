# PulsoPC 3.0 - Extras: WiFi/red, servicios, almacenamiento, apps protegidas.
# Todo se guarda en $script:Session.Extras para poder revertirlo con el menu 10.

$script:ProtectedApps = @(
    @{ Name='Medal'; Pattern='Medal' },
    @{ Name='WhatsApp'; Pattern='WhatsApp' },
    @{ Name='Discord'; Pattern='Discord' },
    @{ Name='Steam'; Pattern='Steam' },
    @{ Name='Epic Games'; Pattern='Epic Games' },
    @{ Name='Riot / VALORANT'; Pattern='VALORANT|Riot Games|Riot Client' },
    @{ Name='Rockstar / GTA V'; Pattern='Rockstar|Grand Theft Auto' },
    @{ Name='FiveM / RedM / RAGE'; Pattern='FiveM|RedM|RAGE Multiplayer|CitizenFX' },
    @{ Name='Roblox'; Pattern='Roblox' },
    @{ Name='Ollama'; Pattern='Ollama' },
    @{ Name='Chrome'; Pattern='Chrome|Chromium' },
    @{ Name='Edge'; Pattern='Microsoft Edge' },
    @{ Name='Navegadores y launchers'; Pattern='Battly|Epic Online|Battle\.net|Ubisoft|EA app|Origin' },
    @{ Name='Herramientas de desarrollo'; Pattern='Visual Studio|VS Code|Git|Node\.js|Python|Java|JDK|MariaDB|MySQL|XAMPP|HeidiSQL|MongoDB|Docker|WSL' },
    @{ Name='Audio y perifericos'; Pattern='Logitech|LGHUB|Razer|Voicemod|Realtek|AudioRelay|NVIDIA' },
    @{ Name='Grabadores y overlays'; Pattern='Aside|OBS|Overwolf|Medal\.tv' }
)

function Get-ProtectedAppMatch([string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Name)) { return $null }
    foreach ($entry in $script:ProtectedApps) {
        if ($Name -match [regex]::Escape($entry.Pattern) -or $Name -match $entry.Pattern) { return $entry.Name }
    }
    return $null
}

# Devuelve solo las apps permitidas. Las protegidas se avisan y requieren confirmacion explicita.
function Assert-AppsAllowed($Apps) {
    $allowed = @()
    $blocked = @()
    foreach ($app in @($Apps)) {
        $label = if ($app.PSObject.Properties['DisplayName'] -and $app.DisplayName) { [string]$app.DisplayName } else { [string]$app.Name }
        $hit = Get-ProtectedAppMatch $label
        if ($hit) { $blocked += [pscustomobject]@{ App=$app; Label=$label; Group=$hit } }
        else { $allowed += $app }
    }
    if ($blocked.Count -eq 0) { return $allowed }
    Write-Warn 'LISTA DE PROTECCION: estas apps/programas NO se pueden desinstalar por defecto:'
    foreach ($b in $blocked) { Write-Host ('  protegida [' + $b.Group + ']: ' + $b.Label) -ForegroundColor DarkYellow }
    Write-Host 'Se han excluido automaticamente. Para forzarlo hay que escribir LIBERAR.'
    if (Confirm-Word 'Quieres LIBERAR las protegidas y permitir su desinstalacion en esta ejecucion?' 'LIBERAR') {
        Write-Warn 'Liberadas solo en esta ejecucion. Un punto de restauracion NO reinstala apps.'
        return @($allowed + @($blocked | ForEach-Object { $_.App }))
    }
    return $allowed
}

function Initialize-Extras {
    if (-not $script:Session) { throw 'BLOQUEADO: crea y verifica primero el punto de restauracion.' }
    if (-not $script:Session.PSObject.Properties['Extras']) {
        Add-Member -InputObject $script:Session -NotePropertyName Extras -NotePropertyValue ([pscustomobject]@{
            Schema=1; Adapter=$null; Props=@(); Dns=@(); Metric=@(); Netbios=@(); Pnp=@()
            Power=@(); Registry=@(); Services=@(); Ethernet=@(); Storage=@()
        })
    }
    return $script:Session.Extras
}

# ---------- Registro generico con respaldo ----------
function Get-ExtraRegState([string]$Path,[string]$Name) {
    $state = [pscustomobject]@{ Path=$Path; Name=$Name; KeyExisted=$false; Existed=$false; Kind=$null; Value=$null }
    if (Test-Path -LiteralPath $Path) {
        $key = Get-Item -LiteralPath $Path
        $state.KeyExisted = $true
        if ($key.GetValueNames() -contains $Name) {
            $state.Existed = $true
            $state.Kind = $key.GetValueKind($Name).ToString()
            if ($state.Kind -in @('DWord','QWord','Binary','MultiString','String','ExpandString')) {
                $state.Value = $key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            } else { $state.Kind = $null }
        }
    }
    return $state
}

function Set-ExtraReg([string]$Path,[string]$Name,[string]$Kind,$Value) {
    Assert-Protection
    $x = Initialize-Extras
    $known = @($x.Registry | Where-Object { $_.Path -eq $Path -and $_.Name -eq $Name })
    if ($known.Count -eq 0) {
        $entry = [pscustomobject]@{ Path=$Path; Name=$Name; Original=(Get-ExtraRegState $Path $Name); State='Pending' }
        $x.Registry = @($x.Registry) + @($entry); Save-Session
    }
    if (-not (Test-Path -LiteralPath $Path)) { [void](New-Item -Path $Path -Force) }
    [void](New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Kind -Value $Value -Force)
    $now = Get-ExtraRegState $Path $Name
    if (-not $now.Existed) { throw ('Windows no acepto el ajuste: ' + $Name) }
    # Presente no es aplicado: se compara el valor leido, no solo que la clave exista.
    if (-not (Test-RegValueSame $Value $now.Value $now.Kind)) {
        throw ('Windows no aplico el valor pedido en ' + $Name + ' (leido: ' + (ConvertTo-Json -InputObject $now.Value -Compress) + ')')
    }
    foreach ($e in @($x.Registry | Where-Object { $_.Path -eq $Path -and $_.Name -eq $Name })) { $e.State='Applied' }
    Save-Session
    Write-Host ('  OK: ' + $Name) -ForegroundColor Green
}

# Igual que Set-ExtraReg pero nunca aborta la secuencia: devuelve el motivo o $null.
function Set-ExtraRegSafe([string]$Path,[string]$Name,[string]$Kind,$Value) {
    try { Set-ExtraReg $Path $Name $Kind $Value; return $null }
    catch { Write-Audit ('Ajuste de red no aplicado: ' + $Name + '; ' + $_.Exception.Message); return ($Name + ': ' + $_.Exception.Message) }
}

function Restore-ExtraReg($Entry) {
    if ($Entry.Original.Existed -and -not $Entry.Original.Kind) {
        throw ('No se puede restaurar ' + $Entry.Name + ': su tipo original no es restaurable.')
    }
    if ($Entry.Original.Existed) {
        if (-not (Test-Path -LiteralPath $Entry.Path)) { [void](New-Item -Path $Entry.Path -Force) }
        [void](New-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -PropertyType $Entry.Original.Kind -Value $Entry.Original.Value -Force)
    } else {
        if (Test-Path -LiteralPath $Entry.Path) {
            $key = Get-Item -LiteralPath $Entry.Path
            if ($key.GetValueNames() -contains $Entry.Name) { Remove-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name }
            if (-not $Entry.Original.KeyExisted) {
                $key = Get-Item -LiteralPath $Entry.Path
                if ($key.GetValueNames().Count -eq 0 -and $key.GetSubKeyNames().Count -eq 0) { Remove-Item -LiteralPath $Entry.Path }
            }
        }
    }
    # El deshacer tambien comprueba el resultado; si no volvio el original, se informa como error.
    $after = Get-ExtraRegState $Entry.Path $Entry.Name
    if ($Entry.Original.Existed) {
        if (-not $after.Existed -or -not (Test-RegValueSame $Entry.Original.Value $after.Value ([string]$Entry.Original.Kind))) {
            throw ('No se pudo restaurar el valor original de ' + $Entry.Name + '.')
        }
    } elseif ($after.Existed) {
        throw ('No se pudo eliminar ' + $Entry.Name + '.')
    }
}

# ---------- WiFi ----------
function Get-WifiAdapter {
    $list = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match 'Wireless|WiFi|Wi-Fi|WLAN|802\.11' })
    if ($list.Count -eq 0) { return $null }
    $up = @($list | Where-Object { $_.Status -eq 'Up' })
    if ($up.Count) { return $up[0] }
    return $list[0]
}

function Get-WifiDesiredProps {
    return @(
        @{ Keyword='WifiProtocol_5g'; Value='IEEE 802.11a/n/ac/ax'; Text='5 GHz en modo maximo' },
        @{ Keyword='WifiProtocol_2g'; Value='IEEE 802.11b/g/n/ax'; Text='2.4 GHz en modo maximo' },
        @{ Keyword='ForcedUsbMode'; Value='USB 3.0'; Text='USB 3.0 forzado (mas ancho de banda)' },
        @{ Keyword='QoS'; Value='Support QoS'; Text='WMM/QoS activo (necesario para AC/AX)' }
    )
}

function Invoke-WifiAdapter {
    Assert-Protection
    $x = Initialize-Extras
    $adapter = Get-WifiAdapter
    if (-not $adapter) { return 'NOT-APPLICABLE: no se detecto ningun adaptador WiFi.' }
    $x.Adapter = [pscustomobject]@{ Name=$adapter.Name; Description=$adapter.InterfaceDescription }
    Save-Session
    $applied = 0; $skipped = @()
    foreach ($d in (Get-WifiDesiredProps)) {
        Assert-Protection
        $current = @(Get-NetAdapterAdvancedProperty -Name $adapter.Name -RegistryKeyword $d.Keyword -ErrorAction SilentlyContinue)
        if ($current.Count -eq 0) { $skipped += ($d.Keyword + ': el driver no expone esa opcion'); continue }
        $already = @($x.Props | Where-Object { $_.Keyword -eq $d.Keyword })
        if ($already.Count -eq 0) {
            $x.Props = @($x.Props) + @([pscustomobject]@{ Keyword=$d.Keyword; Original=$current[0].RegistryValue; State='Pending' }); Save-Session
        }
        try {
            Set-NetAdapterAdvancedProperty -Name $adapter.Name -RegistryKeyword $d.Keyword -RegistryValue $d.Value -NoRestart -ErrorAction Stop
            $applied++
            Write-Host ('  OK: ' + $d.Text) -ForegroundColor Green
        } catch { $skipped += ($d.Keyword + ': ' + $_.Exception.Message) }
    }
    foreach ($e in @($x.Props)) { $e.State='Applied' }
    Save-Session
    $detail = ('Adaptador ' + $adapter.Name + ': ' + $applied + ' opciones aplicadas.')
    if ($skipped.Count) { $detail += ' No aplicadas: ' + ($skipped -join '; ') }
    return $detail
}

function Get-PowerCfgIndex([string]$Sub,[string]$Setting) {
    $out = @(& "$env:SystemRoot\System32\powercfg.exe" -query SCHEME_CURRENT $Sub $Setting 2>&1)
    $hex = @()
    foreach ($line in $out) {
        $m = [regex]::Match([string]$line,'0x([0-9a-fA-F]{8})')
        if ($m.Success) { $hex += [Convert]::ToInt32($m.Groups[1].Value,16) }
    }
    if ($hex.Count -eq 0) { return $null }
    return $hex[-1]
}

function Set-PowerCfgIndex([string]$Sub,[string]$Setting,[int]$Value) {
    & "$env:SystemRoot\System32\powercfg.exe" -setacvalueindex SCHEME_CURRENT $Sub $Setting $Value | Out-Null
    & "$env:SystemRoot\System32\powercfg.exe" -setdcvalueindex SCHEME_CURRENT $Sub $Setting $Value | Out-Null
    & "$env:SystemRoot\System32\powercfg.exe" -setactive SCHEME_CURRENT | Out-Null
    $now = Get-PowerCfgIndex $Sub $Setting
    if ($null -eq $now) { throw 'No se pudo leer el valor de energia.' }
    return $now
}

function Invoke-WifiPower {
    Assert-Protection
    $x = Initialize-Extras
    $targets = @(
        @{ Sub='19cbb8fa-5279-450e-9fac-8a3d5fedd0c1'; Setting='12bbebe6-58d6-4636-95bb-3217ef867c1a'; Value=0; Text='Ahorro de energia del WiFi desactivado' },
        @{ Sub='2a737441-1930-4402-8d77-b2bebba308a3'; Setting='48e6b7a6-50f5-4782-a5d4-53bb8f07e226'; Value=0; Text='Suspension selectiva USB desactivada' }
    )
    $done = @()
    foreach ($t in $targets) {
        $before = Get-PowerCfgIndex $t.Sub $t.Setting
        if ($null -eq $before) { $done += ($t.Text + ': no disponible en este equipo'); continue }
        if (-not @($x.Power | Where-Object { $_.Sub -eq $t.Sub -and $_.Setting -eq $t.Setting }).Count) {
            $x.Power = @($x.Power) + @([pscustomobject]@{ Sub=$t.Sub; Setting=$t.Setting; Original=$before; State='Pending' }); Save-Session
        }
        $now = Set-PowerCfgIndex $t.Sub $t.Setting $t.Value
        if ($now -ne $t.Value) { $done += ($t.Text + ': Windows no acepto el valor') }
        else { $done += ($t.Text); }
        foreach ($e in @($x.Power | Where-Object { $_.Sub -eq $t.Sub -and $_.Setting -eq $t.Setting })) { $e.State='Applied' }
        Save-Session
    }
    # El adaptador no debe poder apagarse para ahorrar energia.
    $dev = @(Get-PnpDevice -Class Net -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'Wireless|WiFi|Wi-Fi|803' })
    if ($dev.Count -and $x.Adapter) {
        $dev = @($dev | Where-Object { $_.FriendlyName -eq $x.Adapter.Description -or $_.FriendlyName -match ([regex]::Escape(($x.Adapter.Description -split ' ')[0])) })
    }
    if ($dev.Count) {
        $key = 'HKLM:\SYSTEM\CurrentControlSet\Enum\' + $dev[0].InstanceId
        $r = Set-ExtraRegSafe $key 'PnPCapabilities' 'DWord' 24
        if ($r) { $done += ('tarjeta WiFi: ' + $r) } else { $done += 'Windows no puede apagar la tarjeta WiFi' }
    }
    return ($done -join '; ')
}

function Get-FastDnsPair {
    $candidates = @(
        @{ Name='Cloudflare'; Primary='1.1.1.1'; Secondary='1.0.0.1' },
        @{ Name='Quad9'; Primary='9.9.9.9'; Secondary='149.112.112.112' },
        @{ Name='Google'; Primary='8.8.8.8'; Secondary='8.8.4.4' }
    )
    $domains = @('cloudflare.com','google.com','microsoft.com','steamcommunity.com')
    $best = $null
    foreach ($c in $candidates) {
        $times = @()
        foreach ($d in $domains) {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $r = @(Resolve-DnsName -Name $d -Server $c.Primary -Type A -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue)
            $sw.Stop()
            if ($r.Count) { $times += $sw.ElapsedMilliseconds }
        }
        if ($times.Count -lt 2) { continue }
        $avg = ($times | Measure-Object -Average).Average
        if (-not $best -or $avg -lt $best.Avg) { $best = [pscustomobject]@{ Name=$c.Name; Primary=$c.Primary; Secondary=$c.Secondary; Avg=[math]::Round($avg,1) } }
    }
    return $best
}

function Invoke-WifiDns {
    Assert-Protection
    $x = Initialize-Extras
    if (-not $x.Adapter) { return 'SKIPPED: no hay adaptador WiFi registrado.' }
    $name = $x.Adapter.Name
    $current = @((Get-DnsClientServerAddress -InterfaceAlias $name -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
    # 4.0: no se cambia un DNS que ya funciona. Primero se mide el actual y se compara.
    $currentTest = Measure-DnsResolution
    $currentMs = $null
    if ($currentTest -and $currentTest.Available) { $currentMs = $currentTest.Ms }
    $best = Get-FastDnsPair
    $bestMs = $null; $bestName = ''
    if ($best) { $bestMs = $best.Avg; $bestName = $best.Name }
    $decision = Get-DnsDecision $current $currentMs $bestMs $bestName
    if ($decision.Decision -ne 'APLICAR') {
        return ($decision.Decision + ': ' + $decision.Reason + ' DNS actual: ' + $decision.Current + '.')
    }
    if (-not @($x.Dns | Where-Object { $_.Interface -eq $name }).Count) {
        $x.Dns = @($x.Dns) + @([pscustomobject]@{ Interface=$name; Original=@($current); State='Pending' }); Save-Session
    }
    try {
        Set-DnsClientServerAddress -InterfaceAlias $name -ServerAddresses @($best.Primary,$best.Secondary) -ErrorAction Stop
        $after = @((Get-DnsClientServerAddress -InterfaceAlias $name -AddressFamily IPv4).ServerAddresses)
        if (-not ($after -contains $best.Primary)) { throw 'Windows no acepto el DNS indicado.' }
    } catch {
        return ('SKIPPED: no se pudo fijar el DNS (' + $_.Exception.Message + '). Se mantiene el actual.')
    }
    foreach ($e in @($x.Dns | Where-Object { $_.Interface -eq $name })) { $e.State='Applied' }
    Save-Session
    & ipconfig.exe /flushdns | Out-Null
    $prev = if ($current.Count) { $current -join ',' } else { 'automatico/DHCP' }
    return ('DNS ' + $best.Name + ' (' + $best.Primary + ', ' + $best.Secondary + '), media medida ' + $best.Avg + ' ms. Antes: ' + $prev + '. Cache DNS vaciada.')
}

function Invoke-WifiStack {
    Assert-Protection
    $x = Initialize-Extras
    if (-not $x.Adapter) { return 'SKIPPED: no hay adaptador WiFi registrado.' }
    # 4.0: no se aplican ajustes TCP globales por suponer una mejora. Se mide y se decide.
    $gateway = $null
    try {
        $route = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object RouteMetric)[0]
        if ($route) { $gateway = [string]$route.NextHop }
    } catch { Write-Audit ('Puerta de enlace no consultable: ' + $_.Exception.Message) }
    $quality = Measure-RedQuality $gateway 6
    $decision = Get-TcpTweakDecision $x.Adapter.Description $quality 'omitir'
    $evidence = ''
    if ($quality -and $quality.Available) {
        $evidence = ' (media ' + $quality.AvgMs + ' ms; jitter ' + $quality.JitterMs + ' ms; perdida ' + $quality.LossPercent + '%)'
    }
    if ($decision.Decision -eq 'OMITIR') {
        return ('OMITIR' + $evidence + ': ' + $decision.Reason + ' No se cambia la metrica del adaptador ni la prioridad de red.')
    }
    return ($decision.Decision + $evidence + ': ' + $decision.Reason)
}

function Invoke-TcpManualTweak {
    # Ajuste concreto y explicito para una interfaz. Nunca forma parte de un plan automatico.
    Assert-Protection
    $x = Initialize-Extras
    $target = $null
    if ($x.Adapter) { $target = @(Get-NetAdapter -Name $x.Adapter.Name -ErrorAction SilentlyContinue)[0] }
    if (-not $target) { $target = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })[0] }
    if (-not $target) { return 'NOT-APPLICABLE: no hay un adaptador activo para ajustar.' }
    Write-Warn 'Ajuste avanzado: Nagle off y ACK inmediato SOLO en esta interfaz. No hay evidencia de mejora general y aumenta el trafico de ACK.'
    if (-not (Confirm-Word ('Aplicar Nagle/ACK a ' + $target.Name + '? Se guarda el original y se revierte desde el menu 10.') 'TCP')) { return 'OMITIR: el usuario cancelo.' }
    $guid = $target.InterfaceGuid
    if (-not $guid) { throw 'No se pudo leer el GUID de la interfaz.' }
    $ifKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid
    $r1 = Set-ExtraRegSafe $ifKey 'TcpAckFrequency' 'DWord' 1
    $r2 = Set-ExtraRegSafe $ifKey 'TCPNoDelay' 'DWord' 1
    $errors = @(@($r1,$r2) | Where-Object { $_ })
    if ($errors.Count) { return ('SKIPPED: ' + ($errors -join '; ')) }
    return ('Nagle off y ACK inmediato aplicados en ' + $target.Name + '. Reversible desde el menu 10.')
}
# PulsoPC nunca desactiva tarjetas de red. Esta funcion solo reactiva las que
# desactivo la version 3.0 anterior, para devolver el cable a quien lo perdio.
function Restore-Ethernet {
    Assert-Protection
    $x = Initialize-Extras
    $pending = @($x.Ethernet | Where-Object { $_.State -ne 'Reverted' })
    if ($pending.Count -eq 0) { return 'NOT-APPLICABLE: ninguna tarjeta de cable fue desactivada por PulsoPC.' }
    $done = @()
    foreach ($eth in $pending) {
        Assert-Protection
        try {
            Enable-NetAdapter -Name $eth.Name -Confirm:$false -ErrorAction Stop
            $eth.State = 'Reverted'; Save-Session
            $done += ($eth.Name + ' reactivada')
        } catch { $done += ($eth.Name + ': ' + $_.Exception.Message) }
    }
    $done += 'PulsoPC no desactiva ninguna tarjeta de red.'
    return ($done -join '; ')
}

# ---------- Servicios ----------
function Get-ExtraServices {
    return @('DiagTrack','dmwappushservice','WSearch','SysMain','WerSvc','MapsBroker','RetailDemo','RemoteRegistry','WalletService')
}

function Invoke-ServicesTuning {
    Assert-Protection
    $x = Initialize-Extras
    $storage = ''; $ramGB = 0; $laptop = $false
    try {
        $inv = Get-Inventario
        foreach ($d in @($inv.Storage.Disks)) {
            if ($d.BusType -match 'NVMe') { $storage = 'NVMe' }
            elseif ($d.MediaType -match 'SSD') { if (-not $storage) { $storage = 'SSD' } }
            elseif ($d.MediaType -match 'HDD') { $storage = 'HDD'; break }
        }
        if ($inv.Ram.TotalMB) { $ramGB = [math]::Round([double]$inv.Ram.TotalMB/1024,1) }
        $laptop = [bool]$inv.System.IsLaptop
    } catch { Write-Audit ('Hardware para servicios no consultable: ' + $_.Exception.Message) }
    # 4.0: el plan depende del disco, la RAM y el tipo de equipo. SysMain y WSearch quedan fuera del automatico.
    $plan = @(Get-ServiceTuningPlan -StorageType $storage -RamGB $ramGB -IsLaptop $laptop)
    $done = @(); $failed = @(); $skipped = @()
    foreach ($row in $plan) {
        Assert-Protection
        if ($row.Decision -ne 'APLICAR') { $skipped += ($row.Service + ' [' + $row.Decision + ']'); continue }
        $name = $row.Service
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        if (-not @($x.Services | Where-Object { $_.Name -eq $name }).Count) {
            $x.Services = @($x.Services) + @([pscustomobject]@{ Name=$name; OriginalStart=[string]$svc.StartType; WasRunning=($svc.Status -eq 'Running'); Reason=$row.Reason; State='Pending' }); Save-Session
        }
        try {
            if ($svc.Status -eq 'Running') { Stop-Service -Name $name -Force -ErrorAction SilentlyContinue }
            Set-Service -Name $name -StartupType Disabled -ErrorAction Stop
            $now = [string](Get-Service -Name $name -ErrorAction Stop).StartType
            if ($now -ne 'Disabled') { throw 'Windows no aplico el modo Deshabilitado.' }
            foreach ($e in @($x.Services | Where-Object { $_.Name -eq $name })) { $e.State='Applied' }
            Save-Session
            $done += $name
        } catch { $failed += ($name + ': ' + $_.Exception.Message) }
    }
    $detail = 'Deshabilitados por decision de hardware: ' + $(if ($done.Count) { $done -join ', ' } else { 'ninguno' }) + '.'
    if ($skipped.Count) { $detail += ' No tocados: ' + ($skipped -join ', ') + '.' }
    if ($failed.Count) { $detail += ' Fallos: ' + ($failed -join '; ') + '.' }
    $detail += ' SysMain y Windows Search solo se desactivan si tu lo eliges en la opcion 22. Defender, Update, UAC y drivers siguen intactos.'
    if (-not $done.Count -and -not $failed.Count) { return ('SKIPPED: ' + $detail) }
    return $detail
}
function Get-FiveMTargets {
    $base = Join-Path $env:LOCALAPPDATA 'FiveM\FiveM.app'
    if (-not (Test-Path -LiteralPath $base)) { return @() }
    return @(
        @{ Name='FiveM: cache de recursos de servidores'; Path=(Join-Path $base 'data\server-cache-priv') },
        @{ Name='FiveM: cache de servidores'; Path=(Join-Path $base 'data\server-cache') },
        @{ Name='FiveM: cache general'; Path=(Join-Path $base 'data\cache') },
        @{ Name='FiveM: crashes'; Path=(Join-Path $base 'crashes') },
        @{ Name='FiveM: logs'; Path=(Join-Path $base 'logs') }
    ) | Where-Object { Test-Path -LiteralPath $_.Path }
}

function Get-FiveMPreview {
    $rows = @()
    foreach ($t in @(Get-FiveMTargets)) {
        $bytes = 0L; $count = 0
        try {
            foreach ($f in @(Get-ChildItem -LiteralPath $t.Path -Recurse -File -Force -ErrorAction SilentlyContinue)) { $bytes += $f.Length; $count++ }
        } catch { }
        $rows += [pscustomobject]@{ Name=$t.Name; Path=$t.Path; Files=$count; Bytes=$bytes }
    }
    return $rows
}

function Invoke-FiveMCleanup {
    Assert-Protection
    if (@(Get-Process -Name 'FiveM','FiveM_b*','GTA5' -ErrorAction SilentlyContinue).Count) {
        return 'SKIPPED: FiveM/GTA V esta abierto. Cierralo y vuelve a intentarlo; no se cierran procesos a la fuerza.'
    }
    $targets = @(Get-FiveMTargets)
    if ($targets.Count -eq 0) { return 'NOT-APPLICABLE: no hay carpeta de FiveM en este usuario.' }
    $freed = 0L; $cleared = 0
    foreach ($t in $targets) {
        Assert-Protection
        try {
            $bytes = 0L
            foreach ($f in @(Get-ChildItem -LiteralPath $t.Path -Recurse -File -Force -ErrorAction SilentlyContinue)) { $bytes += $f.Length }
            Get-ChildItem -LiteralPath $t.Path -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            $freed += $bytes; $cleared++
            Write-Host ('  ' + $t.Name + ': ' + [math]::Round($bytes/1MB,1) + ' MB') -ForegroundColor Green
        } catch { Write-Audit ('FiveM cache omitida: ' + $t.Path + '; ' + $_.Exception.Message) }
    }
    $x = Initialize-Extras
    $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='FiveM'; Bytes=$freed; State='Applied'; Time=(Get-Date -Format o) }); Save-Session
    return ('FiveM: ' + $cleared + ' carpeta(s) de cache vaciadas, ' + [math]::Round($freed/1MB,1) + ' MB. Se vuelve a descargar al entrar al servidor (la primera carga tarda mas).')
}

function Get-PageFileEntry {
    if ($env:SystemDrive -notmatch '^[A-Za-z]:$') { throw 'Unidad del sistema no valida para el archivo de paginacion.' }
    return ($env:SystemDrive + '\pagefile.sys 8192 8192')
}

function Get-FreeSpaceMB([string]$Drive) {
    try {
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $Drive + "'")
        if ($disk -and $null -ne $disk.FreeSpace) { return [math]::Round([double]$disk.FreeSpace/1MB,0) }
    } catch { Write-Audit ('Espacio libre no consultable: ' + $_.Exception.Message) }
    return $null
}

function Invoke-StorageTuning {
    Assert-Protection
    $x = Initialize-Extras
    $done = @()
    $failed = @()

    # 4.0: no se fija un pagefile universal. Se decide con RAM, espacio libre y configuracion actual.
    $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    $ramGB = 0
    try { $os = Get-SystemInfo; if ($os.TotalVisibleMemorySize) { $ramGB = [math]::Round([double]$os.TotalVisibleMemorySize/1MB,1) } } catch { }
    $freeMB = Get-FreeSpaceMB $env:SystemDrive
    $freeGB = -1
    if ($null -ne $freeMB) { $freeGB = [math]::Round([double]$freeMB/1024,1) }
    $current = @()
    try { $current = @((Get-ItemProperty -LiteralPath $mm -Name PagingFiles -ErrorAction SilentlyContinue).PagingFiles | Where-Object { $_ }) } catch { $current = @() }
    $pf = Get-PagefileDecision $ramGB $freeGB $current
    $done += ('pagefile sin cambios: ' + $pf.Reason)

    # Almacenamiento reservado de Windows: ajuste documentado y reversible.
    try {
        $before = @(& "$env:SystemRoot\System32\Dism.exe" /Online /Get-ReservedStorageState 2>&1)
        $wasEnabled = ([string]($before -join ' ')) -match 'habilitad|enabled'
        if (-not @($x.Storage | Where-Object { $_.Kind -eq 'Reserved' }).Count) {
            $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='Reserved'; Original=[bool]$wasEnabled; State='Pending' }); Save-Session
        }
        $out = @(& "$env:SystemRoot\System32\Dism.exe" /Online /Set-ReservedStorageState /State:Disabled 2>&1)
        if (($out -join ' ') -match 'correctamente|completed successfully|The operation completed') { $done += 'almacenamiento reservado desactivado' }
        else { $done += 'almacenamiento reservado sin cambios' }
        foreach ($e in @($x.Storage | Where-Object { $_.Kind -in @('PageFile','Reserved') })) { $e.State='Applied' }
        Save-Session
    } catch { $failed += ('almacenamiento reservado: ' + $_.Exception.Message) }

    # 4.0: la papelera NO se vacia automaticamente. Es una accion aparte con vista previa (opcion 28).
    $done += 'papelera sin cambios (se vacia a proposito desde la opcion 28, con vista previa)'

    if (-not $done.Count -and $failed.Count) { return ('SKIPPED: no se pudo aplicar (' + ($failed -join '; ') + ').') }
    $detail = $done -join '; '
    if ($failed.Count) { $detail += '. No aplicados: ' + ($failed -join '; ') }
    return $detail
}
# ---------- Reversion ----------
function Undo-Extras($Backup, [string]$File) {
    $errors = 0
    if (-not $Backup.PSObject.Properties['Extras']) { return 0 }
    $x = $Backup.Extras

    foreach ($entry in @($x.Registry)) {
        if ($entry.State -eq 'Reverted') { continue }
        try { Restore-ExtraReg $entry; $entry.State='Reverted'; Save-Json $File $Backup; Write-Info ('OK: ' + $entry.Name) }
        catch { $errors++; Write-Warn ($entry.Name + ': ' + $_.Exception.Message) }
    }
    foreach ($p in @($x.Props)) {
        if ($p.State -eq 'Reverted' -or -not $x.Adapter) { continue }
        try {
            Set-NetAdapterAdvancedProperty -Name $x.Adapter.Name -RegistryKeyword $p.Keyword -RegistryValue $p.Original -NoRestart -ErrorAction Stop
            $p.State='Reverted'; Save-Json $File $Backup
        } catch { $errors++; Write-Warn ('WiFi ' + $p.Keyword + ': ' + $_.Exception.Message) }
    }
    foreach ($d in @($x.Dns)) {
        if ($d.State -eq 'Reverted') { continue }
        try {
            if (@($d.Original).Count) { Set-DnsClientServerAddress -InterfaceAlias $d.Interface -ServerAddresses @($d.Original) -ErrorAction Stop }
            else { Set-DnsClientServerAddress -InterfaceAlias $d.Interface -ResetServerAddresses -ErrorAction Stop }
            $d.State='Reverted'; Save-Json $File $Backup
        } catch { $errors++; Write-Warn ('DNS ' + $d.Interface + ': ' + $_.Exception.Message) }
    }
    foreach ($m in @($x.Metric)) {
        if ($m.State -eq 'Reverted') { continue }
        try { Set-NetIPInterface -InterfaceAlias $m.Interface -AddressFamily IPv4 -InterfaceMetric ([int]$m.Original) -ErrorAction Stop; $m.State='Reverted'; Save-Json $File $Backup }
        catch { $errors++; Write-Warn ('Metrica: ' + $_.Exception.Message) }
    }
    foreach ($p in @($x.Power)) {
        if ($p.State -eq 'Reverted') { continue }
        try { [void](Set-PowerCfgIndex $p.Sub $p.Setting ([int]$p.Original)); $p.State='Reverted'; Save-Json $File $Backup }
        catch { $errors++; Write-Warn ('Energia del adaptador: ' + $_.Exception.Message) }
    }
    foreach ($e in @($x.Ethernet)) {
        if ($e.State -eq 'Reverted') { continue }
        try { Enable-NetAdapter -Name $e.Name -Confirm:$false -ErrorAction Stop; $e.State='Reverted'; Save-Json $File $Backup }
        catch { $errors++; Write-Warn ('Ethernet ' + $e.Name + ': ' + $_.Exception.Message) }
    }
    foreach ($s in @($x.Services)) {
        if ($s.State -eq 'Reverted') { continue }
        try {
            $mode = switch ([string]$s.OriginalStart) { 'Auto' {'Automatic'} 'Manual' {'Manual'} 'Disabled' {'Disabled'} default {'Manual'} }
            Set-Service -Name $s.Name -StartupType $mode -ErrorAction Stop
            if ($s.WasRunning) { Start-Service -Name $s.Name -ErrorAction SilentlyContinue }
            $s.State='Reverted'; Save-Json $File $Backup
        } catch { $errors++; Write-Warn ('Servicio ' + $s.Name + ': ' + $_.Exception.Message) }
    }
    foreach ($st in @($x.Storage)) {
        if ($st.State -eq 'Reverted') { continue }
        try {
            if ($st.Kind -eq 'PageFile' -and $st.Original) {
                $vals = @([string]$st.Original -split ';' | Where-Object { $_ })
                if ($vals.Count) {
                    [void](New-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'PagingFiles' -PropertyType MultiString -Value $vals -Force)
                }
            }
            if ($st.Kind -eq 'Reserved' -and $st.Original -eq $true) {
                & "$env:SystemRoot\System32\Dism.exe" /Online /Set-ReservedStorageState /State:Enabled | Out-Null
            }
            if ($st.Kind -eq 'Trim' -and [int]$st.Original -eq 1) {
                & "$env:SystemRoot\System32\fsutil.exe" behavior set DisableDeleteNotify 1 | Out-Null
            }
            $st.State='Reverted'; Save-Json $File $Backup
        } catch { $errors++; Write-Warn ('Almacenamiento: ' + $_.Exception.Message) }
    }
    Write-Warn 'La papelera y las caches borradas no se recuperan con el deshacer.'
    return $errors
}

# ---------- Modo WiFi suelto (menu 13) ----------
function Invoke-WifiMode {
    if (-not (Confirm-Word 'Se optimizara el WiFi: adaptador, energia, DNS medido, latencia y metrica. No se tocan las tarjetas de cable. Guarda los originales para deshacer.' 'APLICAR')) { return }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    Invoke-PlanStep 'WiFi: adaptador al maximo' { Invoke-WifiAdapter }
    Invoke-PlanStep 'WiFi: energia sin ahorro' { Invoke-WifiPower }
    Invoke-PlanStep 'WiFi: DNS mas rapido (medido)' { Invoke-WifiDns }
    Invoke-PlanStep 'WiFi: latencia y prioridad de red' { Invoke-WifiStack }
    Invoke-PlanStep 'Cable Ethernet restaurado' { Restore-Ethernet }
    [void](Save-IntegratedReport)
}
