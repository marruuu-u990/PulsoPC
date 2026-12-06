# PulsoPC 3.3 - Modulo de red: estado, latencia, perdida, DNS y conexiones por proceso.
# Solo diagnostica. No cambia DNS, MTU, TCP ni ningun parametro sin una peticion explicita del usuario.

function Measure-RedPing([string]$Target, [int]$Count = 4) {
    # Devuelve media en ms y perdida en %. Si no se puede medir, los valores son nulos, no cero.
    $result = [pscustomobject]@{ Target=$Target; Sent=$Count; Received=0; LossPercent=$null; AvgMs=$null; Available=$false }
    if (-not $Target) { return $result }
    try {
        $replies = @(Test-Connection -ComputerName $Target -Count $Count -ErrorAction Stop)
        $times = @()
        foreach ($r in $replies) {
            if ($r -and $r.PSObject.Properties['ResponseTime'] -and $null -ne $r.ResponseTime) { $times += [int]$r.ResponseTime }
        }
        $result.Received = $times.Count
        if ($times.Count) {
            $result.AvgMs = [math]::Round(($times | Measure-Object -Average).Average,1)
            $result.LossPercent = [math]::Round((($Count - $times.Count) / $Count) * 100,0)
            $result.Available = $true
        } elseif ($Count -gt 0) {
            $result.LossPercent = 100
        }
    } catch { Write-Audit ('Ping a ' + $Target + ' no disponible: ' + $_.Exception.Message) }
    return $result
}

function Measure-DnsResolution([string]$Name = 'www.microsoft.com') {
    $result = [pscustomobject]@{ Name=$Name; Ms=$null; Answers=0; Available=$false }
    try {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $answers = @(Resolve-DnsName -Name $Name -Type A -DnsOnly -QuickTimeout -ErrorAction Stop)
        $sw.Stop()
        $result.Ms = [int]$sw.ElapsedMilliseconds
        $result.Answers = @($answers | Where-Object { $_.PSObject.Properties['IPAddress'] }).Count
        $result.Available = ($result.Answers -gt 0)
    } catch { Write-Audit ('Resolucion DNS no disponible: ' + $_.Exception.Message) }
    return $result
}

function Get-RedReport {
    $adapters = @(); $addresses = @(); $gateways = @(); $dns = @()
    try {
        foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -notmatch 'Loopback|Npcap|TAP-|WAN Miniport' })) {
            $speed = ''
            if ($a.PSObject.Properties['LinkSpeed']) { $speed = [string]$a.LinkSpeed }
            $adapters += [pscustomobject]@{ Name=[string]$a.Name; Description=[string]$a.InterfaceDescription; Status=[string]$a.Status; LinkSpeed=$speed }
        }
    } catch { Write-Audit ('Adaptadores no consultables: ' + $_.Exception.Message) }
    try {
        foreach ($ip in @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' })) {
            $addresses += [pscustomobject]@{ Interface=[string]$ip.InterfaceAlias; Address=[string]$ip.IPAddress; Prefix=[int]$ip.PrefixLength }
        }
    } catch { Write-Audit ('Direcciones IP no consultables: ' + $_.Exception.Message) }
    try {
        foreach ($r in @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue)) {
            $gateways += [pscustomobject]@{ Interface=[string]$r.InterfaceAlias; Gateway=[string]$r.NextHop; Metric=[int]$r.RouteMetric }
        }
    } catch { Write-Audit ('Puerta de enlace no consultable: ' + $_.Exception.Message) }
    try {
        foreach ($d in @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
            $servers = @($d.ServerAddresses | Where-Object { $_ })
            if ($servers.Count) { $dns += [pscustomobject]@{ Interface=[string]$d.InterfaceAlias; Servers=$servers } }
        }
    } catch { Write-Audit ('DNS no consultable: ' + $_.Exception.Message) }
    $stats = @()
    try {
        foreach ($s in @(Get-NetAdapterStatistics -ErrorAction SilentlyContinue)) {
            $stats += [pscustomobject]@{ Name=[string]$s.Name; ReceivedDiscarded=[long]$s.ReceivedDiscardedPackets; OutboundDiscarded=[long]$s.OutboundDiscardedPackets; ReceivedErrors=[long]$s.ReceivedPacketErrors }
        }
    } catch { Write-Audit ('Estadisticas del adaptador no disponibles: ' + $_.Exception.Message) }

    $activeAdapter = $null
    foreach ($a in $adapters) { if ($a.Status -eq 'Up') { $activeAdapter = $a; break } }
    $gateway = $null
    if ($gateways.Count) { $gateway = $gateways[0].Gateway }
    $gwPing = Measure-RedPing $gateway 4
    $netPing = Measure-RedPing '1.1.1.1' 4
    $dnsTest = Measure-DnsResolution

    $connections = @()
    try {
        $grouped = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Group-Object OwningProcess)
        foreach ($g in ($grouped | Sort-Object Count -Descending | Select-Object -First 8)) {
            $name = ''
            try { $name = [string](Get-Process -Id ([int]$g.Name) -ErrorAction Stop).ProcessName } catch { $name = '' }
            $connections += [pscustomobject]@{ ProcessId=[int]$g.Name; Process=$name; Connections=[int]$g.Count }
        }
    } catch { Write-Audit ('Conexiones TCP no consultables: ' + $_.Exception.Message) }

    return [pscustomobject]@{
        Schema=1; Time=(Get-Date -Format o); Computer=$env:COMPUTERNAME
        Adapters=@($adapters); Addresses=@($addresses); Gateways=@($gateways); Dns=@($dns)
        Stats=@($stats); GatewayPing=$gwPing; InternetPing=$netPing; DnsTest=$dnsTest
        Connections=@($connections); ActiveAdapter=$(if ($activeAdapter) { $activeAdapter.Name } else { '' })
        EthernetUp=@($adapters | Where-Object { $_.Description -notmatch 'Wireless|WiFi|Wi-Fi' -and $_.Status -eq 'Up' }).Count
        WifiUp=@($adapters | Where-Object { $_.Description -match 'Wireless|WiFi|Wi-Fi' -and $_.Status -eq 'Up' }).Count
    }
}

function Get-RedAssessment($Report) {
    # Cada conclusion sale de un dato medido. Sin dato, no hay propuesta.
    $items = @()
    if ($Report.GatewayPing -and $Report.GatewayPing.Available -and $Report.GatewayPing.LossPercent -gt 0) {
        $items += [pscustomobject]@{ Problem='Perdida de paquetes hacia la puerta de enlace'; Evidence=([string]$Report.GatewayPing.LossPercent + '% de perdida, media ' + [string]$Report.GatewayPing.AvgMs + ' ms'); Decision='DIAGNOSTICAR'; Reason='Revisa WiFi (senal, canal), cable y el router antes de tocar Windows; no hay ajuste local que arregle la perdida.' }
    }
    if ($Report.GatewayPing -and $Report.GatewayPing.Available -and $null -ne $Report.GatewayPing.AvgMs -and $Report.GatewayPing.AvgMs -gt 10) {
        $items += [pscustomobject]@{ Problem='Latencia alta en la red local'; Evidence=([string]$Report.GatewayPing.AvgMs + ' ms a la puerta de enlace'); Decision='DIAGNOSTICAR'; Reason='Por encima de 10 ms en local suele ser WiFi saturada o interferencias; prueba la opcion 13 solo despues de revisar el canal.' }
    }
    if ($Report.DnsTest -and $Report.DnsTest.Available -and $Report.DnsTest.Ms -gt 120) {
        $items += [pscustomobject]@{ Problem='Resolucion DNS lenta'; Evidence=([string]$Report.DnsTest.Ms + ' ms para resolver ' + $Report.DnsTest.Name); Decision='MANUAL'; Reason='El modulo WiFi (opcion 13) mide Cloudflare, Quad9 y Google y fija el mas rapido con deshacer; no se cambia aqui sin pedirlo.' }
    }
    if (-not @($Report.Dns).Count) {
        $items += [pscustomobject]@{ Problem='Sin servidores DNS IPv4 configurados'; Evidence='Get-DnsClientServerAddress no devolvio servidores'; Decision='DIAGNOSTICAR'; Reason='Comprueba que el adaptador obtiene DNS por DHCP antes de fijar uno manual.' }
    }
    foreach ($s in @($Report.Stats)) {
        if ($s.ReceivedErrors -gt 0 -or $s.ReceivedDiscarded -gt 0) {
            $items += [pscustomobject]@{ Problem=('Descartes o errores en ' + $s.Name); Evidence=('descartados: ' + $s.ReceivedDiscarded + '; errores: ' + $s.ReceivedErrors); Decision='DIAGNOSTICAR'; Reason='Suele ser driver del adaptador, cable o router; no es un ajuste de Windows.' }
            break
        }
    }
    if (-not @($Report.Adapters | Where-Object { $_.Status -eq 'Up' })) {
        $items += [pscustomobject]@{ Problem='Ningun adaptador de red activo'; Evidence='Todos los adaptadores estan desconectados o deshabilitados'; Decision='DIAGNOSTICAR'; Reason='Revisa cable, WiFi y estado del adaptador; PulsoPC no activa ni desactiva tarjetas.' }
    }
    if ($Report.InternetPing -and $Report.InternetPing.Available -and $null -ne $Report.InternetPing.AvgMs -and $Report.InternetPing.AvgMs -gt 60) {
        $items += [pscustomobject]@{ Problem='Latencia alta hacia Internet'; Evidence=([string]$Report.InternetPing.AvgMs + ' ms a 1.1.1.1'); Decision='DIAGNOSTICAR'; Reason='Compara con la latencia local: si la local es baja, el problema esta fuera del equipo.' }
    }
    if (-not $items.Count) {
        $items += [pscustomobject]@{ Problem='Sin problemas de red medibles'; Evidence='Sin perdida, latencia local normal y DNS resolviendo'; Decision='OMITIR'; Reason='No se propone ningun cambio de red porque no hay un problema que justifique.' }
    }
    return @($items)
}

function Show-RedReport($Report) {
    Write-Info 'RED: ESTADO Y MEDICIONES (solo lectura)'
    foreach ($a in @($Report.Adapters)) { Write-Host ('Adaptador: {0} - {1}; {2}; {3}' -f $a.Name, $a.Description, $a.Status, $a.LinkSpeed) }
    if (-not @($Report.Adapters).Count) { Write-Host 'Adaptadores: no consultables.' }
    foreach ($ip in @($Report.Addresses)) { Write-Host ('IP: {0} {1}/{2}' -f $ip.Interface, $ip.Address, $ip.Prefix) }
    foreach ($g in @($Report.Gateways)) { Write-Host ('Puerta de enlace: {0} via {1} (metrica {2})' -f $g.Gateway, $g.Interface, $g.Metric) }
    foreach ($d in @($Report.Dns)) { Write-Host ('DNS {0}: {1}' -f $d.Interface, (@($d.Servers) -join ', ')) }
    Write-Host ''
    $gw = $Report.GatewayPing; $net = $Report.InternetPing; $dns = $Report.DnsTest
    Write-Host ('Latencia local: ' + $(if ($gw.Available) { ([string]$gw.AvgMs + ' ms; perdida ' + [string]$gw.LossPercent + '%') } else { 'no disponible' }))
    Write-Host ('Latencia a Internet: ' + $(if ($net.Available) { ([string]$net.AvgMs + ' ms; perdida ' + [string]$net.LossPercent + '%') } else { 'no disponible' }))
    Write-Host ('Resolucion DNS: ' + $(if ($dns.Available) { ([string]$dns.Ms + ' ms') } else { 'no disponible' }))
    if (@($Report.Connections).Count) {
        Write-Info 'Conexiones establecidas por proceso (recuento, no trafico):'
        $Report.Connections | Format-Table ProcessId,Process,Connections -AutoSize | Out-Host
    } else { Write-Host 'Conexiones por proceso: no disponible.' }
    Write-Host ''
    Write-Info 'Evaluacion:'
    foreach ($item in @(Get-RedAssessment $Report)) {
        $color = 'DarkGray'
        if ($item.Decision -eq 'MANUAL') { $color = 'Yellow' }
        elseif ($item.Decision -eq 'DIAGNOSTICAR') { $color = 'Cyan' }
        Write-Host ('  [{0}] {1}: {2}' -f $item.Decision, $item.Problem, $item.Reason) -ForegroundColor $color
        Write-Host ('      Evidencia: ' + $item.Evidence) -ForegroundColor DarkGray
    }
    Write-Warn 'No se modifica DNS, MTU ni parametros TCP. Cualquier cambio de red requiere pedirlo y se revierte desde el menu 10.'
    return $Report
}

function Save-RedReport($Report) {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { [void](New-Item -ItemType Directory -Path $script:DataRoot -Force) }
    $file = Join-Path $script:DataRoot ('RED-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
    Save-Json $file $Report
    return $file
}

function Invoke-RedMode {
    Write-Info 'DIAGNOSTICO DE RED (solo lectura)'
    Write-Host 'Pings y resolucion DNS tardan unos segundos. No se cambia ninguna configuracion.'
    $report = Get-RedReport
    [void](Show-RedReport $report)
    [void](Show-Recommendations (Get-DiagnosticDecisions -Red $report))
    Write-Info ('Informe guardado: ' + (Save-RedReport $report))
    return $report
}
