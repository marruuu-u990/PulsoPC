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
        @{ Keyword='RegROAMSensitiveLevel'; Value=127; Text='Roaming desactivado (no salta de punto de acceso)' },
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
        Set-ExtraReg $key 'PnPCapabilities' 'DWord' 24
        $done += 'Windows no puede apagar la tarjeta WiFi'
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
    $best = Get-FastDnsPair
    if (-not $best) { return 'SKIPPED: no se pudo medir ningun DNS publico desde este equipo.' }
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
    $name = $x.Adapter.Name
    $done = @()

    # Metrica baja: el WiFi manda sobre adaptadores virtuales.
    $failed = @()
    $iface = @(Get-NetIPInterface -InterfaceAlias $name -AddressFamily IPv4 -ErrorAction SilentlyContinue)
    if ($iface.Count) {
        if (-not @($x.Metric | Where-Object { $_.Interface -eq $name }).Count) {
            $x.Metric = @($x.Metric) + @([pscustomobject]@{ Interface=$name; Original=$iface[0].InterfaceMetric; State='Pending' }); Save-Session
        }
        try {
            Set-NetIPInterface -InterfaceAlias $name -AddressFamily IPv4 -InterfaceMetric 10 -ErrorAction Stop
            $now = @(Get-NetIPInterface -InterfaceAlias $name -AddressFamily IPv4)[0].InterfaceMetric
            if ($now -eq 10) { $done += 'metrica 10 (WiFi preferente)' } else { $done += 'metrica no aplicada' }
            foreach ($e in @($x.Metric | Where-Object { $_.Interface -eq $name })) { $e.State='Applied' }
            Save-Session
        } catch { $failed += ('metrica: ' + $_.Exception.Message) }
    }

    # NetBIOS fuera: menos broadcast en la red domestica.
    $guid = $null
    try { $guid = (Get-NetAdapter -Name $name -ErrorAction Stop).InterfaceGuid } catch { $guid = $null }
    if (-not $guid) { $failed += 'no se pudo leer el GUID de la interfaz' }
    if ($guid) {
        $ifKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $guid
        $r = Set-ExtraRegSafe $ifKey 'NetbiosOptions' 'DWord' 2
        if ($r) { $failed += $r } else { $done += 'NetBIOS desactivado' }
        # Nagle off y ACK inmediato (misma clave de interfaz).
        $r1 = Set-ExtraRegSafe $ifKey 'TcpAckFrequency' 'DWord' 1
        $r2 = Set-ExtraRegSafe $ifKey 'TCPNoDelay' 'DWord' 1
        if ($r1 -or $r2) { $failed += 'Nagle/ACK: ' + (@($r1,$r2) | Where-Object { $_ }) -join '; ' } else { $done += 'Nagle off / ACK inmediato' }
    }

    # Cola de red sin reservas y prioridad de juegos (tipo ExitLag en el lado local).
    $mm = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    $games = $mm + '\Tasks\Games'
    $regMap = @(
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched'; Name='NonBestEffortLimit'; Kind='DWord'; Value=0 },
        @{ Path=$mm; Name='NetworkThrottlingIndex'; Kind='DWord'; Value=4294967295 },
        @{ Path=$mm; Name='SystemResponsiveness'; Kind='DWord'; Value=0 },
        @{ Path=$games; Name='GPU Priority'; Kind='DWord'; Value=8 },
        @{ Path=$games; Name='Priority'; Kind='DWord'; Value=6 },
        @{ Path=$games; Name='Scheduling Category'; Kind='String'; Value='High' },
        @{ Path=$games; Name='SFIO Priority'; Kind='String'; Value='High' }
    )
    $regOk = 0
    foreach ($item in $regMap) {
        $r = Set-ExtraRegSafe $item.Path $item.Name $item.Kind $item.Value
        if ($r) { $failed += $r } else { $regOk++ }
    }
    if ($regOk) { $done += ('QoS sin reserva, sin throttling multimedia y perfil Games (' + $regOk + ' ajustes)') }

    try {
        & "$env:SystemRoot\System32\netsh.exe" int tcp set global autotuninglevel=normal | Out-Null
        & "$env:SystemRoot\System32\netsh.exe" int tcp set global timestamps=disabled | Out-Null
        $done += 'TCP autotuning normal, timestamps off'
    } catch { $failed += ('netsh: ' + $_.Exception.Message) }

    if (-not $done.Count -and $failed.Count) { return ('SKIPPED: no se pudo aplicar en este equipo (' + ($failed -join '; ') + ').') }
    $detail = $done -join '; '
    if ($failed.Count) { $detail += '. No aplicados: ' + ($failed -join '; ') }
    return $detail
}

function Invoke-EthernetOff {
    Assert-Protection
    $x = Initialize-Extras
    $ethers = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
        -not $_.Virtual -and $_.InterfaceDescription -notmatch 'Wireless|WiFi|Wi-Fi|WLAN|802\.11' -and $_.Status -ne 'Disabled'
    })
    if ($ethers.Count -eq 0) { return 'NOT-APPLICABLE: no hay tarjetas de cable activas que desactivar.' }
    $done = @()
    foreach ($eth in $ethers) {
        Assert-Protection
        if (-not @($x.Ethernet | Where-Object { $_.Name -eq $eth.Name }).Count) {
            $x.Ethernet = @($x.Ethernet) + @([pscustomobject]@{ Name=$eth.Name; Description=$eth.InterfaceDescription; State='Pending' }); Save-Session
        }
        try {
            Disable-NetAdapter -Name $eth.Name -Confirm:$false -ErrorAction Stop
            $done += ($eth.Name + ' desactivada')
            foreach ($e in @($x.Ethernet | Where-Object { $_.Name -eq $eth.Name })) { $e.State='Applied' }
            Save-Session
        } catch { $done += ($eth.Name + ': ' + $_.Exception.Message) }
    }
    $done += 'Los adaptadores virtuales (VirtualBox, Npcap) no se tocan.'
    return ($done -join '; ')
}

# ---------- Servicios ----------
function Get-ExtraServices {
    return @('DiagTrack','dmwappushservice','WSearch','SysMain','WerSvc','MapsBroker','RetailDemo','RemoteRegistry','WalletService')
}

function Invoke-ServicesTuning {
    Assert-Protection
    $x = Initialize-Extras
    $done = @(); $failed = @()
    foreach ($name in (Get-ExtraServices)) {
        Assert-Protection
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        if (-not @($x.Services | Where-Object { $_.Name -eq $name }).Count) {
            $x.Services = @($x.Services) + @([pscustomobject]@{
                Name=$name; OriginalStart=[string]$svc.StartType; WasRunning=($svc.Status -eq 'Running'); State='Pending'
            }); Save-Session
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
    if (-not $done.Count -and $failed.Count) { return ('SKIPPED: no se pudo deshabilitar ningun servicio (' + ($failed -join '; ') + ').') }
    $detail = 'Deshabilitados: ' + ($done -join ', ') + '.'
    if ($failed.Count) { $detail += ' No aplicados: ' + ($failed -join '; ') }
    $detail += ' Defender, Firewall, Windows Update, UAC y drivers no se tocan. Los servicios de Xbox quedan como estaban.'
    return $detail
}

# ---------- Almacenamiento ----------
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

function Invoke-StorageTuning {
    Assert-Protection
    $x = Initialize-Extras
    $done = @()
    $failed = @()

    # Archivo de paginacion a 8 GB (antes solia estar sobredimensionado).
    $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    $current = @()
    try { $current = @((Get-ItemProperty -LiteralPath $mm -Name PagingFiles -ErrorAction SilentlyContinue).PagingFiles) } catch { $current = @() }
    if (-not @($x.Storage | Where-Object { $_.Kind -eq 'PageFile' }).Count) {
        $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='PageFile'; Original=(@($current) -join ';'); State='Pending' }); Save-Session
    }
    $r = Set-ExtraRegSafe $mm 'PagingFiles' 'MultiString' @('C:\pagefile.sys 8192 8192')
    if ($r) { $failed += $r } else { $done += 'pagefile 8 GB (se aplica al reiniciar)' }

    # Almacenamiento reservado de Windows.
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

    # Papelera.
    $rbBytes = 0L
    foreach ($f in @(Get-ChildItem -LiteralPath ($env:SystemDrive + '\$Recycle.Bin') -Recurse -File -Force -ErrorAction SilentlyContinue)) { $rbBytes += $f.Length }
    try {
        Clear-RecycleBin -Force -ErrorAction Stop
        $done += ('papelera vaciada (' + [math]::Round($rbBytes/1MB,1) + ' MB)')
    } catch { $done += 'papelera sin cambios' }

    $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='RecycleBin'; Bytes=$rbBytes; State='Applied'; Time=(Get-Date -Format o) }); Save-Session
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
            $st.State='Reverted'; Save-Json $File $Backup
        } catch { $errors++; Write-Warn ('Almacenamiento: ' + $_.Exception.Message) }
    }
    Write-Warn 'La papelera y las caches borradas no se recuperan con el deshacer.'
    return $errors
}

# ---------- Modo WiFi suelto (menu 13) ----------
function Invoke-WifiMode {
    if (-not (Confirm-Word 'Se optimizara el WiFi: adaptador, energia, DNS medido, latencia, metrica y desactivar cable. Guarda los originales para deshacer.' 'APLICAR')) { return }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    Invoke-PlanStep 'WiFi: adaptador al maximo' { Invoke-WifiAdapter }
    Invoke-PlanStep 'WiFi: energia sin ahorro' { Invoke-WifiPower }
    Invoke-PlanStep 'WiFi: DNS mas rapido (medido)' { Invoke-WifiDns }
    Invoke-PlanStep 'WiFi: latencia y prioridad de red' { Invoke-WifiStack }
    Invoke-PlanStep 'Cable Ethernet desactivado' { Invoke-EthernetOff }
    [void](Save-IntegratedReport)
}
