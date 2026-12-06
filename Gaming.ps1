# PulsoPC 4.0 - Gaming y red avanzada.
# Perfiles de juego por compatibilidad, sin prometer FPS y sin tocar antivirus, firewall ni servicios esenciales.
# Red: mide antes de proponer; no aplica ajustes TCP universales sin evidencia.

function Get-DisplayReport {
    $rows = @()
    foreach ($g in @(Get-GpuReport)) {
        $rows += [pscustomobject]@{ Gpu=$g.Name; Vendor=$g.Vendor; Width=$g.Width; Height=$g.Height; RefreshHz=$g.RefreshHz; Status=$g.Status }
    }
    $supported = @()
    try {
        foreach ($m in @(Get-CimInstance -Namespace 'root/wmi' -ClassName WmiMonitorListedSupportedSourceModes -ErrorAction Stop)) {
            foreach ($mode in @($m.MonitorSourceModes)) {
                $w = $null; $h = $null; $hz = $null
                if ($mode.PSObject.Properties['HorizontalActivePixels']) { $w = $mode.HorizontalActivePixels }
                if ($mode.PSObject.Properties['VerticalActivePixels']) { $h = $mode.VerticalActivePixels }
                if ($mode.PSObject.Properties['VerticalRefreshRateNumerator'] -and $mode.PSObject.Properties['VerticalRefreshRateDenominator'] -and $mode.VerticalRefreshRateDenominator) {
                    $hz = [math]::Round([double]$mode.VerticalRefreshRateNumerator / [double]$mode.VerticalRefreshRateDenominator, 1)
                }
                if ($w -and $h) { $supported += [pscustomobject]@{ Width=[int]$w; Height=[int]$h; MaxHz=$hz } }
            }
        }
    } catch { Write-Audit ('Modos del monitor no consultables: ' + $_.Exception.Message) }
    $maxHz = $null
    foreach ($s in $supported) { if ($null -ne $s.MaxHz -and ($null -eq $maxHz -or $s.MaxHz -gt $maxHz)) { $maxHz = $s.MaxHz } }
    return [pscustomobject]@{ Gpus=@($rows); Supported=@($supported); MaxRefreshHz=$maxHz }
}

function Get-GamingState {
    $state = [pscustomobject]@{
        GameMode=$null; CaptureEnabled=$null; GameDvrEnabled=$null; Hags=$null
        GameBarInstalled=$false; XboxServices=@(); StreamingTools=@(); CapturesFolder=''
    }
    $pairs = @(
        @{ Prop='GameMode'; Path='HKCU:\Software\Microsoft\GameBar'; Name='AutoGameModeEnabled' }
        @{ Prop='CaptureEnabled'; Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled' }
        @{ Prop='GameDvrEnabled'; Path='HKCU:\System\GameConfigStore'; Name='GameDVR_Enabled' }
        @{ Prop='Hags'; Path='HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'; Name='HwSchMode' }
    )
    foreach ($p in $pairs) {
        try {
            $props = Get-ItemProperty -LiteralPath $p.Path -Name $p.Name -ErrorAction Stop
            if ($props.PSObject.Properties[$p.Name]) { $state.($p.Prop) = [int]$props.($p.Name) }
        } catch { Write-Audit ('Ajuste de juego no consultable: ' + $p.Name) }
    }
    try { $state.GameBarInstalled = [bool](@(Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -ErrorAction SilentlyContinue).Count) } catch { }
    foreach ($svc in @('XblAuthManager','XblGameSave','XboxGipSvc','XboxNetApiSvc')) {
        try { $s = Get-Service -Name $svc -ErrorAction Stop; $state.XboxServices += [pscustomobject]@{ Name=$svc; Status=[string]$s.Status; StartType=[string]$s.StartType } } catch { }
    }
    $programs = @(Get-InstalledProgramNames)
    foreach ($tool in @(@{ Name='OBS Studio'; Match='OBS Studio' }, @{ Name='Medal'; Match='Medal' }, @{ Name='Overwolf'; Match='Overwolf' }, @{ Name='NVIDIA App / ShadowPlay'; Match='NVIDIA App|GeForce Experience' })) {
        if (@($programs | Where-Object { $_ -match $tool.Match }).Count) { $state.StreamingTools += $tool.Name }
    }
    $captures = Join-Path ([Environment]::GetFolderPath('MyVideos')) 'Captures'
    if (Test-Path -LiteralPath $captures) { $state.CapturesFolder = $captures }
    return $state
}

function Get-GamingDecisions($State, $Display, $Hardware) {
    $rows = @()
    $rows += [pscustomobject]@{ Item='Modo Juego de Windows'; Decision='APLICAR'; Reason='Activa la prioridad de juegos de Windows; es reversible y no desactiva seguridad.' }
    if (@($State.StreamingTools).Count) {
        $rows += [pscustomobject]@{ Item='Captura Game DVR'; Decision='MANUAL'; Reason=('Hay software de grabacion instalado (' + (@($State.StreamingTools) -join ', ') + '). Desactivar Game DVR puede quitar atajos de grabacion; decide tu.') }
    } else {
        $rows += [pscustomobject]@{ Item='Captura Game DVR'; Decision='APLICAR'; Reason='No se detecto software de grabacion: la captura en segundo plano consume recursos sin usarse.' }
    }
    $rows += [pscustomobject]@{ Item='Xbox Game Bar'; Decision='OMITIR'; Reason='No se desinstala ni se desactiva: muchas funciones de juego dependen de ella.' }
    $rows += [pscustomobject]@{ Item='Programacion de GPU por hardware (HAGS)'; Decision='MANUAL'; Reason='Se cambia en Configuracion > Pantalla > Graficos > Cambiar la configuracion predeterminada de graficos. Requiere reinicio; no se escribe a mano.' }
    $rows += [pscustomobject]@{ Item='G-SYNC / FreeSync / VRR'; Decision='MANUAL'; Reason='Depende del monitor y del cable; se activa en el panel del fabricante o en Windows. No se puede forzar por software.' }
    $currentHz = 'no disponible'
    if (@($Display.Gpus).Count -and $null -ne $Display.Gpus[0].RefreshHz -and $Display.Gpus[0].RefreshHz) { $currentHz = [string]$Display.Gpus[0].RefreshHz + ' Hz' }
    $rows += [pscustomobject]@{ Item='Frecuencia de refresco'; Decision='MANUAL'; Reason=('Windows informa ' + $currentHz + ' y el monitor declara hasta ' + $(if ($null -ne $Display.MaxRefreshHz) { [string]$Display.MaxRefreshHz } else { 'un valor no disponible' }) + ' Hz. Se cambia en Configuracion > Pantalla > Configuracion de pantalla avanzada.') }
    $rows += [pscustomobject]@{ Item='GPU preferida por juego'; Decision='MANUAL'; Reason='Se asigna por aplicacion en Configuracion > Pantalla > Graficos o en el panel NVIDIA/AMD. No se copia la misma configuracion a todos los juegos.' }
    $rows += [pscustomobject]@{ Item='Plan de energia'; Decision='APLICAR'; Reason=$(if ($Hardware.IsLaptop) { 'Portatil: Equilibrado, y Alto rendimiento solo con corriente.' } else { 'Sobremesa: Alto rendimiento si existe; aumenta consumo y calor, sin garantizar mas FPS.' }) }
    $rows += [pscustomobject]@{ Item='Antivirus, firewall y servicios esenciales'; Decision='BLOQUEADO POR SEGURIDAD'; Reason='No se desactivan por rendimiento en ningun perfil.' }
    $rows += [pscustomobject]@{ Item='Aumento de FPS'; Decision='DIAGNOSTICAR'; Reason='No hay medicion de FPS sin una herramienta compatible. PulsoPC no promete ni estima FPS.' }
    return @($rows)
}

function Get-GamingProfileRows([string]$ProfileName) {
    $rows = @()
    switch ($ProfileName) {
        'GAMING' {
            $rows += [pscustomobject]@{ Ajuste='Modo Juego'; Valor='Activado'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Captura Game DVR'; Valor='Desactivada si no grabas'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Plan de energia'; Valor='Alto rendimiento en sobremesa'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Superposiciones y residentes'; Valor='Revisar en la opcion 22'; Tipo='Manual' }
            $rows += [pscustomobject]@{ Ajuste='GPU por juego'; Valor='Perfil propio por juego'; Tipo='Panel del fabricante' }
        }
        'EQUILIBRADO' {
            $rows += [pscustomobject]@{ Ajuste='Modo Juego'; Valor='Activado'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Captura Game DVR'; Valor='Sin cambios'; Tipo='Manual' }
            $rows += [pscustomobject]@{ Ajuste='Plan de energia'; Valor='Equilibrado'; Tipo='Windows, reversible' }
        }
        'TRABAJO' {
            $rows += [pscustomobject]@{ Ajuste='Modo Juego'; Valor='Sin cambios'; Tipo='Manual' }
            $rows += [pscustomobject]@{ Ajuste='Captura Game DVR'; Valor='Sin cambios'; Tipo='Manual' }
            $rows += [pscustomobject]@{ Ajuste='Plan de energia'; Valor='Equilibrado'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Sugerencias y anuncios'; Valor='Desactivados'; Tipo='Windows, reversible' }
        }
        'BAJO CONSUMO' {
            $rows += [pscustomobject]@{ Ajuste='Plan de energia'; Valor='Equilibrado (o ahorro si existe)'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='Captura Game DVR'; Valor='Desactivada'; Tipo='Windows, reversible' }
            $rows += [pscustomobject]@{ Ajuste='GPU'; Valor='Perfil de bajo consumo del panel'; Tipo='Panel del fabricante' }
        }
    }
    return @($rows)
}

function Invoke-GamingMode {
    Write-Info 'PERFIL GAMING'
    $display = Get-DisplayReport
    $state = Get-GamingState
    $inv = $null
    try { $inv = Get-Inventario } catch { $inv = $null }
    $hw = [pscustomobject]@{ IsLaptop=$(if ($inv) { [bool]$inv.System.IsLaptop } else { $false }) }
    foreach ($g in @($display.Gpus)) { Write-Host ('Pantalla: ' + $g.Gpu + ' | ' + $g.Width + 'x' + $g.Height + ' @ ' + $g.RefreshHz + ' Hz') }
    Write-Host ('Monitor: frecuencia maxima declarada ' + $(if ($null -ne $display.MaxRefreshHz) { [string]$display.MaxRefreshHz + ' Hz' } else { 'no disponible' }))
    Write-Host ('Modo Juego: ' + $(if ($null -eq $state.GameMode) { 'no consultable' } elseif ($state.GameMode -eq 1) { 'activado' } else { 'desactivado' }) + ' | Captura: ' + $(if ($null -eq $state.CaptureEnabled) { 'no consultable' } elseif ($state.CaptureEnabled -eq 0) { 'desactivada' } else { 'activada' }))
    if (@($state.XboxServices).Count) { Write-Host ('Servicios Xbox: ' + ((@($state.XboxServices) | ForEach-Object { $_.Name + '=' + $_.Status }) -join ', ')) }
    if (@($state.StreamingTools).Count) { Write-Host ('Grabacion detectada: ' + (@($state.StreamingTools) -join ', ')) }
    Write-Host ''
    Write-Info 'DECISIONES'
    $decisions = @(Get-GamingDecisions $state $display $hw)
    foreach ($d in $decisions) {
        Write-Host ('  [{0}] {1}: {2}' -f $d.Decision, $d.Item, $d.Reason) -ForegroundColor $(if ($d.Decision -eq 'APLICAR') { 'Green' } elseif ($d.Decision -eq 'BLOQUEADO POR SEGURIDAD') { 'Red' } elseif ($d.Decision -eq 'MANUAL') { 'Yellow' } else { 'DarkGray' })
    }
    Write-Host ''
    Write-Host '1 - GAMING   2 - EQUILIBRADO   3 - TRABAJO   4 - BAJO CONSUMO   0 - Volver'
    $pick = Read-Host 'Perfil'
    $name = switch ($pick) { '1' { 'GAMING' } '2' { 'EQUILIBRADO' } '3' { 'TRABAJO' } '4' { 'BAJO CONSUMO' } default { '' } }
    if (-not $name) { return $decisions }
    Get-GamingProfileRows $name | Format-Table -AutoSize | Out-Host
    if ($name -eq 'GAMING') {
        if (-not (Confirm-Word 'Aplicar Modo Juego, desactivar captura Game DVR y ajustar el plan de energia? Todo reversible desde el menu 10.' 'APLICAR')) { return $decisions }
        if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
        $ids = @('GameMode','GameDVR')
        if (-not @($state.StreamingTools).Count) { $ids += 'GameCapture' } else { Write-Warn 'Se mantiene la captura porque hay software de grabacion instalado.' }
        Apply-Settings $ids
        [void](Invoke-AutoPower)
        Write-Info 'Perfil GAMING aplicado en Windows. Las opciones de GPU y monitor se cambian en su panel (arriba tienes la guia).'
        return $decisions
    }
    if ($name -eq 'EQUILIBRADO' -or $name -eq 'TRABAJO') {
        if (-not (Confirm-Word 'Cambiar al plan Equilibrado? Es reversible desde el menu 10.' 'APLICAR')) { return $decisions }
        if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
        if (-not $script:Session.PowerOriginal) { $script:Session.PowerOriginal = Get-PowerGuid; Save-Session }
        Set-PowerGuid '381b4222-f694-41f0-9685-ff5bb260df2e'
        Write-Info 'Plan Equilibrado verificado.'
        return $decisions
    }
    Write-Warn 'BAJO CONSUMO se ajusta en el panel de la GPU y en el plan de energia; PulsoPC no crea planes nuevos.'
    return $decisions
}

# ---------- Red avanzada ----------
function Measure-RedQuality([string]$Target, [int]$Count = 8) {
    # Minimo, media, maximo, jitter y perdida. Sin respuestas no hay valores: no se rellenan con cero.
    $result = [pscustomobject]@{ Target=$Target; Sent=$Count; Received=0; LossPercent=$null; MinMs=$null; AvgMs=$null; MaxMs=$null; JitterMs=$null; Available=$false }
    if (-not $Target) { return $result }
    try {
        $times = @()
        for ($i=0; $i -lt $Count; $i++) {
            try {
                $r = Test-Connection -ComputerName $Target -Count 1 -ErrorAction Stop
                if ($r -and $r.PSObject.Properties['ResponseTime'] -and $null -ne $r.ResponseTime) { $times += [double]$r.ResponseTime }
            } catch { }
        }
        $result.Received = $times.Count
        if ($times.Count) {
            $result.MinMs = ($times | Measure-Object -Minimum).Minimum
            $result.AvgMs = [math]::Round(($times | Measure-Object -Average).Average,1)
            $result.MaxMs = ($times | Measure-Object -Maximum).Maximum
            $jitter = 0.0
            for ($i=1; $i -lt $times.Count; $i++) { $jitter += [math]::Abs($times[$i] - $times[$i-1]) }
            if ($times.Count -gt 1) { $result.JitterMs = [math]::Round($jitter / ($times.Count-1),1) }
            $result.LossPercent = [math]::Round((($Count - $times.Count) / $Count) * 100,0)
            $result.Available = $true
        } elseif ($Count -gt 0) { $result.LossPercent = 100 }
    } catch { Write-Audit ('Calidad de red no medible: ' + $_.Exception.Message) }
    return $result
}

function Get-NetAdapterDetail([string]$Name) {
    $rows = @()
    if (-not $Name) { return @() }
    try {
        foreach ($p in @(Get-NetAdapterAdvancedProperty -Name $Name -ErrorAction Stop)) {
            $rows += [pscustomobject]@{
                Display=[string]$p.DisplayName; Keyword=[string]$p.RegistryKeyword
                Value=[string]$p.DisplayValue; RegistryValue=$p.RegistryValue
            }
        }
    } catch { Write-Audit ('Propiedades avanzadas del adaptador no consultables: ' + $_.Exception.Message) }
    return @($rows)
}

function Get-DnsDecision($CurrentServers, $CurrentMs, $BestMs, [string]$BestName) {
    # No se cambia un DNS que ya funciona bien. Solo se propone si la mejora es clara y medida.
    $current = @($CurrentServers | Where-Object { $_ })
    $currentText = 'automatico/DHCP'
    if ($current.Count) { $currentText = ($current -join ', ') }
    if ($null -eq $BestMs -or $BestMs -le 0) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason='No se pudo medir ningun DNS publico con fiabilidad; se mantiene el actual.'; Current=$currentText }
    }
    if ($null -eq $CurrentMs -or $CurrentMs -le 0) {
        return [pscustomobject]@{ Decision='MANUAL'; Reason=('No se pudo medir la resolucion DNS actual (' + $currentText + '). Cambiarlo sin dato no esta justificado.'); Current=$currentText }
    }
    if ($CurrentMs -le 80) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason=('El DNS actual resuelve en ' + $CurrentMs + ' ms, que ya es bueno. El mejor publico fue ' + $BestMs + ' ms (' + $BestName + '); no compensa el cambio.'); Current=$currentText }
    }
    if ($BestMs -lt ($CurrentMs * 0.7)) {
        return [pscustomobject]@{ Decision='APLICAR'; Reason=('El DNS actual tarda ' + $CurrentMs + ' ms y ' + $BestName + ' tarda ' + $BestMs + ' ms (mejora de mas del 30%). Se guarda el original y se revierte desde el menu 10.'); Current=$currentText }
    }
    return [pscustomobject]@{ Decision='OMITIR'; Reason=('La diferencia entre el DNS actual (' + $CurrentMs + ' ms) y el mejor medido (' + $BestMs + ' ms) no es suficiente para justificar el cambio.'); Current=$currentText }
}

function Get-TcpTweakDecision([string]$AdapterKind, $Quality, [string]$DnsDecision) {
    # Los ajustes TCP globales no se aplican por defecto: no hay evidencia de mejora general.
    $kind = 'Desconocido'
    if ($AdapterKind -match 'Wireless|WiFi|Wi-Fi|WLAN') { $kind = 'WiFi' } elseif ($AdapterKind) { $kind = 'Ethernet' }
    $reason = 'Los ajustes TCP globales (Nagle, ACK, NetworkThrottlingIndex) no tienen beneficio demostrado y pueden perjudicar a otras aplicaciones. Se omiten.'
    if ($kind -eq 'WiFi' -and $Quality -and $Quality.Available -and $null -ne $Quality.LossPercent -and $Quality.LossPercent -gt 0) {
        $reason = ('Hay ' + $Quality.LossPercent + '% de perdida medido: el problema es la senal o el router, no un parametro TCP. Corregir eso primero.')
        return [pscustomobject]@{ Decision='DIAGNOSTICAR'; Reason=$reason; Adapter=$kind }
    }
    if ($kind -eq 'WiFi' -and $Quality -and $Quality.Available -and $null -ne $Quality.JitterMs -and $Quality.JitterMs -gt 30) {
        $reason = ('Jitter de ' + $Quality.JitterMs + ' ms medido en WiFi: revisa canal, distancia e interferencias antes de tocar TCP.')
        return [pscustomobject]@{ Decision='DIAGNOSTICAR'; Reason=$reason; Adapter=$kind }
    }
    return [pscustomobject]@{ Decision='OMITIR'; Reason=$reason; Adapter=$kind }
}

function Invoke-RedAvanzadaMode {
    Write-Info 'RED AVANZADA: ADAPTADOR, LATENCIA Y DNS (medido)'
    $adapters = @()
    try { $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -notmatch 'Loopback|Npcap|TAP-|WAN Miniport' }) } catch { $adapters = @() }
    if (-not $adapters.Count) { Write-Warn 'No se detecto ningun adaptador fisico.'; return $null }
    foreach ($a in $adapters) {
        Write-Host ('Adaptador: ' + $a.Name + ' | ' + $a.InterfaceDescription + ' | ' + $a.Status + ' | ' + $a.LinkSpeed)
        foreach ($p in @(Get-NetAdapterDetail $a.Name | Where-Object { $_.Keyword -match 'RSS|Interrupt|Offload|Power|EEE|Green|Wake|FlowControl|Moderation' } | Select-Object -First 12)) {
            Write-Host ('  ' + $p.Display + ': ' + $p.Value) -ForegroundColor DarkGray
        }
    }
    $up = @($adapters | Where-Object { $_.Status -eq 'Up' })[0]
    if (-not $up) { Write-Warn 'Ningun adaptador activo: no se puede medir latencia.'; return $null }
    $gw = $null
    try { $route = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Sort-Object RouteMetric)[0]; if ($route) { $gw = [string]$route.NextHop } } catch { }
    Write-Info ('Midiendo 8 pings a la puerta de enlace (' + $(if ($gw) { $gw } else { 'no disponible' }) + ') y a Internet...')
    $local = Measure-RedQuality $gw 8
    $net = Measure-RedQuality '1.1.1.1' 8
    Write-Host ('Local: ' + $(if ($local.Available) { ('min ' + $local.MinMs + ' / media ' + $local.AvgMs + ' / max ' + $local.MaxMs + ' ms; jitter ' + $local.JitterMs + ' ms; perdida ' + $local.LossPercent + '%') } else { 'no disponible' }))
    Write-Host ('Internet: ' + $(if ($net.Available) { ('min ' + $net.MinMs + ' / media ' + $net.AvgMs + ' / max ' + $net.MaxMs + ' ms; jitter ' + $net.JitterMs + ' ms; perdida ' + $net.LossPercent + '%') } else { 'no disponible' }))
    $dnsCurrent = @()
    try { $dnsCurrent = @((Get-DnsClientServerAddress -InterfaceAlias $up.Name -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses) } catch { }
    $dnsTest = Measure-DnsResolution
    $best = Get-FastDnsPair
    $bestMs = $null; $bestName = ''
    if ($best) { $bestMs = $best.Avg; $bestName = $best.Name }
    $dnsDecision = Get-DnsDecision $dnsCurrent $(if ($dnsTest.Available) { $dnsTest.Ms } else { $null }) $bestMs $bestName
    $tcp = Get-TcpTweakDecision $up.InterfaceDescription $local 'omitir'
    Write-Host ''
    Write-Host ('DNS actual: ' + $dnsDecision.Current + ' | resolucion ' + $(if ($dnsTest.Available) { [string]$dnsTest.Ms + ' ms' } else { 'no disponible' }))
    Write-Host ('Decision DNS: [' + $dnsDecision.Decision + '] ' + $dnsDecision.Reason) -ForegroundColor $(if ($dnsDecision.Decision -eq 'APLICAR') { 'Green' } elseif ($dnsDecision.Decision -eq 'MANUAL') { 'Yellow' } else { 'DarkGray' })
    Write-Host ('Decision TCP: [' + $tcp.Decision + '] ' + $tcp.Reason) -ForegroundColor $(if ($tcp.Decision -eq 'OMITIR') { 'DarkGray' } else { 'Cyan' })
    if ($dnsDecision.Decision -eq 'APLICAR') {
        if (-not (Confirm-Word ('Fijar ' + $bestName + ' (' + $best.Primary + ', ' + $best.Secondary + ') en ' + $up.Name + '? Se guarda el DNS original.') 'APLICAR')) { return $null }
        if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
        $x = Initialize-Extras
        if (-not @($x.Dns | Where-Object { $_.Interface -eq $up.Name }).Count) {
            $x.Dns = @($x.Dns) + @([pscustomobject]@{ Interface=$up.Name; Original=@($dnsCurrent); State='Pending' }); Save-Session
        }
        Set-DnsClientServerAddress -InterfaceAlias $up.Name -ServerAddresses @($best.Primary,$best.Secondary) -ErrorAction Stop
        $after = @((Get-DnsClientServerAddress -InterfaceAlias $up.Name -AddressFamily IPv4).ServerAddresses)
        if (-not ($after -contains $best.Primary)) { throw 'Windows no acepto el DNS indicado.' }
        foreach ($e in @($x.Dns | Where-Object { $_.Interface -eq $up.Name })) { $e.State='Applied' }
        Save-Session
        & ipconfig.exe /flushdns | Out-Null
        Write-Info ('DNS ' + $bestName + ' aplicado y verificado; cache vaciada.')
    }
    Write-Host 'Nagle/ACK y NetworkThrottlingIndex no se modifican automaticamente.' -ForegroundColor DarkGray
    Write-Host 'Si un juego concreto lo necesita, se puede aplicar a mano y revertir; no se presenta como mejora general.' -ForegroundColor DarkGray
    return [pscustomobject]@{ Local=$local; Internet=$net; DnsDecision=$dnsDecision; TcpDecision=$tcp }
}
