# PulsoPC 3.3 - Modulo de rendimiento: linea base y comparacion antes/despues.
# Solo mide. Cada dato lleva su estado: medido, aproximado, no disponible o no compatible.
# No estima lo que Windows no expone y no declara mejoras sin evidencia.

$script:PerfThresholds = @{
    'cpu.uso' = 5; 'ram.usada' = 256; 'ram.disponible' = 256; 'ram.comprometida' = 256
    'disco.actividad' = 10; 'disco.respuesta' = 2; 'disco.libre' = 0.5
    'gpu.uso' = 10; 'gpu.vram' = 256; 'arranque.duracion' = 2; 'temperatura.acpi' = 3
}
$script:PerfLabels = @{
    'cpu.uso' = 'CPU en uso'; 'cpu.frecuencia' = 'Frecuencia actual'; 'ram.usada' = 'RAM usada'
    'ram.disponible' = 'RAM disponible'; 'ram.comprometida' = 'Memoria comprometida'
    'disco.actividad' = 'Actividad de disco'; 'disco.respuesta' = 'Respuesta media de disco'
    'disco.libre' = 'Disco libre'; 'gpu.uso' = 'GPU en uso'; 'gpu.vram' = 'VRAM dedicada en uso'
    'arranque.duracion' = 'Duracion del arranque'; 'temperatura.acpi' = 'Temperatura ACPI'
}
$script:PerfBetter = @{
    'cpu.uso' = 'lower'; 'cpu.frecuencia' = 'none'; 'ram.usada' = 'lower'; 'ram.disponible' = 'higher'
    'ram.comprometida' = 'lower'; 'disco.actividad' = 'lower'; 'disco.respuesta' = 'lower'
    'disco.libre' = 'higher'; 'gpu.uso' = 'lower'; 'gpu.vram' = 'lower'
    'arranque.duracion' = 'lower'; 'temperatura.acpi' = 'lower'
}

function New-PerfMetric($Value, [string]$Unit, [string]$Status, [string]$Better = 'lower') {
    return [pscustomobject]@{ Value=$Value; Unit=$Unit; Status=$Status; Better=$Better }
}

function New-PerfMetrics {
    # Diccionario ordenado de metricas. Solo se rellena lo que se ha podido medir.
    return [ordered]@{}
}

function Add-PerfMetric($Metrics, [string]$Key, $Value, [string]$Unit, [string]$Status) {
    $better = 'lower'
    if ($script:PerfBetter.ContainsKey($Key)) { $better = $script:PerfBetter[$Key] }
    $Metrics[$Key] = (New-PerfMetric $Value $Unit $Status $better)
    return $Metrics
}

function Get-RendimientoSnapshot([int]$SampleMs = 1000, [string]$Kind = 'Medicion') {
    $metrics = New-PerfMetrics
    $sampleSeconds = [math]::Round($SampleMs/1000,1)
    $logical = [Environment]::ProcessorCount

    # CPU: uso real por diferencia de tiempos de proceso y contador de rendimiento del SO.
    $cpuUsage = $null; $cpuStatus = 'no disponible'
    try {
        $os = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -ErrorAction Stop | Where-Object { $_.Name -eq '_Total' })[0]
        if ($os -and $os.PSObject.Properties['PercentProcessorTime']) { $cpuUsage = [int]$os.PercentProcessorTime; $cpuStatus = 'medido' }
    } catch { Write-Audit ('CPU (contador) no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'cpu.uso' $cpuUsage '%' $cpuStatus)

    $clock = $null; $clockStatus = 'no disponible'
    try {
        $p = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0]
        if ($p -and $p.PSObject.Properties['CurrentClockSpeed'] -and $p.CurrentClockSpeed) { $clock = [int]$p.CurrentClockSpeed; $clockStatus = 'medido' }
    } catch { Write-Audit ('Frecuencia de CPU no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'cpu.frecuencia' $clock 'MHz' $clockStatus)

    # Memoria.
    $ramUsed = $null; $ramFree = $null; $committed = $null
    try {
        $os = Get-SystemInfo
        if ($os.PSObject.Properties['TotalVisibleMemorySize'] -and $os.TotalVisibleMemorySize) {
            $totalMB = [double]$os.TotalVisibleMemorySize/1KB
            if ($os.PSObject.Properties['FreePhysicalMemory'] -and $null -ne $os.FreePhysicalMemory) {
                $ramFree = [math]::Round([double]$os.FreePhysicalMemory/1KB,0)
                $ramUsed = [math]::Round($totalMB - $ramFree,0)
            }
        }
    } catch { Write-Audit ('Memoria no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'ram.usada' $ramUsed 'MB' $(if ($null -ne $ramUsed) { 'medido' } else { 'no disponible' }))
    [void](Add-PerfMetric $metrics 'ram.disponible' $ramFree 'MB' $(if ($null -ne $ramFree) { 'medido' } else { 'no disponible' }))
    try {
        $mem = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Memory -ErrorAction Stop)[0]
        if ($mem -and $mem.PSObject.Properties['CommittedBytes'] -and $mem.CommittedBytes) { $committed = [math]::Round([double]$mem.CommittedBytes/1MB,0) }
    } catch { Write-Audit ('Memoria comprometida no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'ram.comprometida' $committed 'MB' $(if ($null -ne $committed) { 'medido' } else { 'no disponible' }))

    # Procesos: % de CPU real por diferencia entre dos muestras.
    $topCpu = @(); $topMemory = @()
    try {
        $firstStart = Get-Date
        $first = @{}
        foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
            try { $first[$proc.Id] = $proc.TotalProcessorTime.TotalMilliseconds } catch { }
        }
        Start-Sleep -Milliseconds $SampleMs
        $elapsed = ((Get-Date) - $firstStart).TotalMilliseconds
        if ($elapsed -lt 50) { $elapsed = $SampleMs }
        $rows = @()
        foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
            try {
                $before = $null
                if ($first.ContainsKey($proc.Id)) { $before = $first[$proc.Id] }
                if ($null -eq $before) { continue }
                $delta = $proc.TotalProcessorTime.TotalMilliseconds - $before
                if ($delta -lt 0) { continue }
                $pct = ($delta / $elapsed / $logical) * 100
                if ($pct -lt 0.05) { continue }
                $rows += [pscustomobject]@{ Name=$proc.ProcessName; Id=$proc.Id; CpuPercent=[math]::Round($pct,1); WorkingSetMB=[math]::Round($proc.WorkingSet64/1MB,1) }
            } catch { }
        }
        $topCpu = @($rows | Sort-Object CpuPercent -Descending | Select-Object -First 8)
    } catch { Write-Audit ('Muestreo de procesos no disponible: ' + $_.Exception.Message) }
    try {
        $topMemory = @(Get-Process -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First 8 | ForEach-Object {
            [pscustomobject]@{ Name=$_.ProcessName; Id=$_.Id; WorkingSetMB=[math]::Round($_.WorkingSet64/1MB,1) }
        })
    } catch { }

    # Disco: actividad y tiempo de respuesta del conjunto de discos fisicos.
    $diskActivity = $null; $diskResponse = $null
    try {
        $d = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfDisk_PhysicalDisk -ErrorAction Stop | Where-Object { $_.Name -eq '_Total' })[0]
        if ($d) {
            if ($d.PSObject.Properties['PercentDiskTime'] -and $null -ne $d.PercentDiskTime) { $diskActivity = [int]$d.PercentDiskTime }
            if ($d.PSObject.Properties['AvgDiskSecPerTransfer'] -and $null -ne $d.AvgDiskSecPerTransfer) { $diskResponse = [math]::Round([double]$d.AvgDiskSecPerTransfer*1000,2) }
        }
    } catch { Write-Audit ('Actividad de disco no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'disco.actividad' $diskActivity '%' $(if ($null -ne $diskActivity) { 'medido' } else { 'no disponible' }))
    [void](Add-PerfMetric $metrics 'disco.respuesta' $diskResponse 'ms' $(if ($null -ne $diskResponse) { 'medido' } else { 'no disponible' }))
    $freeGB = $null
    try {
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='" + $env:SystemDrive + "'") -ErrorAction Stop
        if ($disk -and $null -ne $disk.FreeSpace) { $freeGB = [math]::Round([double]$disk.FreeSpace/1GB,2) }
    } catch { }
    [void](Add-PerfMetric $metrics 'disco.libre' $freeGB 'GB' $(if ($null -ne $freeGB) { 'medido' } else { 'no disponible' }))

    # GPU: contadores de Windows. Si el driver no los expone, se informa, no se inventa.
    $gpuUse = $null; $gpuVram = $null
    try {
        $engines = @(Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction Stop | Where-Object { $_.Name -match 'engtype_3D' })
        if ($engines.Count) {
            $max = ($engines | ForEach-Object { [int]$_.UtilizationPercentage } | Measure-Object -Maximum).Maximum
            if ($null -ne $max) { $gpuUse = [int]$max }
        }
    } catch { Write-Audit ('GPU (uso) no disponible: ' + $_.Exception.Message) }
    try {
        $mem = @(Get-CimInstance -ClassName Win32_PerfFormattedData_GPUPerformanceCounters_GPUAdapterMemory -ErrorAction Stop)
        if ($mem.Count) {
            $sum = 0L
            foreach ($m in $mem) { if ($m.PSObject.Properties['DedicatedUsage'] -and $m.DedicatedUsage) { $sum += [long]$m.DedicatedUsage } }
            if ($sum -gt 0) { $gpuVram = [math]::Round($sum/1MB,0) }
        }
    } catch { Write-Audit ('GPU (VRAM) no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'gpu.uso' $gpuUse '%' $(if ($null -ne $gpuUse) { 'medido' } else { 'no disponible' }))
    [void](Add-PerfMetric $metrics 'gpu.vram' $gpuVram 'MB' $(if ($null -ne $gpuVram) { 'medido' } else { 'no disponible' }))

    # Arranque: solo desde el registro de diagnostico de rendimiento de Windows.
    $bootSeconds = $null
    try {
        $evt = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-Diagnostics-Performance/Operational'; Id=100 } -MaxEvents 1 -ErrorAction Stop
        if ($evt -and $evt.PSObject.Properties['Properties'] -and $evt.Properties.Count -gt 0) {
            $ms = [double]$evt.Properties[0].Value
            if ($ms -gt 0) { $bootSeconds = [math]::Round($ms/1000,1) }
        }
    } catch { Write-Audit ('Duracion del arranque no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'arranque.duracion' $bootSeconds 's' $(if ($null -ne $bootSeconds) { 'medido' } else { 'no disponible' }))

    # Temperatura: solo zona termica ACPI, marcada como aproximada. Nunca se presenta como temperatura de nucleo.
    $tempC = $null; $tempSource = 'no disponible'
    try {
        $zones = @(Get-CimInstance -Namespace 'root/wmi' -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
        $vals = @()
        foreach ($z in $zones) {
            if ($z.PSObject.Properties['CurrentTemperature'] -and $z.CurrentTemperature) {
                $c = ([double]$z.CurrentTemperature/10) - 273.15
                if ($c -gt 0 -and $c -lt 130) { $vals += [math]::Round($c,1) }
            }
        }
        if ($vals.Count) { $tempC = ($vals | Measure-Object -Maximum).Maximum; $tempSource = 'zona termica ACPI (aproximada)' }
    } catch { Write-Audit ('Temperatura ACPI no disponible: ' + $_.Exception.Message) }
    [void](Add-PerfMetric $metrics 'temperatura.acpi' $tempC 'C' $(if ($null -ne $tempC) { 'aprox' } else { 'no compatible' }))

    return [pscustomobject]@{
        Schema=1; Version=$script:Version; Time=(Get-Date -Format o); Kind=$Kind
        Computer=$env:COMPUTERNAME; SampleSeconds=$sampleSeconds; LogicalCpus=$logical
        Metrics=$metrics; TopCpu=@($topCpu); TopMemory=@($topMemory); TemperatureSource=$tempSource
    }
}

function Save-Rendimiento($Snapshot, [switch]$Baseline) {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { [void](New-Item -ItemType Directory -Path $script:DataRoot -Force) }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $file = Join-Path $script:DataRoot ('RENDIMIENTO-' + $(if ($Baseline) { 'BASE' } else { 'MEDICION' }) + '-' + $stamp + '.json')
    Save-Json $file $Snapshot
    if ($Baseline) {
        $pointer = Join-Path $script:DataRoot 'RENDIMIENTO-BASE.json'
        Save-Json $pointer $Snapshot
    }
    return $file
}

function Get-RendimientoBaseline {
    $file = Join-Path $script:DataRoot 'RENDIMIENTO-BASE.json'
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    try { return (Get-Content -LiteralPath $file -Raw | ConvertFrom-Json) }
    catch { Write-Audit ('Linea base no legible: ' + $_.Exception.Message); return $null }
}

function Get-PerfEntries($Metrics) {
    # Devuelve las metricas como pares nombre/valor, tanto del diccionario en memoria como del JSON guardado.
    $list = @()
    if ($null -eq $Metrics) { return @() }
    if ($Metrics -is [System.Collections.IDictionary]) {
        foreach ($e in $Metrics.GetEnumerator()) { $list += [pscustomobject]@{ Key=[string]$e.Key; Value=$e.Value } }
    } else {
        foreach ($p in $Metrics.PSObject.Properties) { $list += [pscustomobject]@{ Key=[string]$p.Name; Value=$p.Value } }
    }
    return $list
}

function Compare-Rendimiento($Before, $After) {
    # Solo compara metricas con valor real en las dos mediciones.
    $rows = @()
    $improved = 0; $worsened = 0; $neutral = 0; $inconclusive = 0
    if (-not $Before -or -not $After -or -not $Before.Metrics -or -not $After.Metrics) {
        return [pscustomobject]@{ Rows=@(); Verdict='Resultado no concluyente'; Reason='Falta una de las dos mediciones.'; Improved=0; Worsened=0 }
    }
    $afterMap = @{}
    foreach ($e in (Get-PerfEntries $After.Metrics)) { $afterMap[$e.Key] = $e.Value }
    foreach ($e in (Get-PerfEntries $Before.Metrics)) {
        $key = $e.Key
        $b = $e.Value
        $a = $null
        if ($afterMap.ContainsKey($key)) { $a = $afterMap[$key] }
        if ($null -eq $a -or $null -eq $b) { continue }
        if ($b.Status -match 'no disponible|no compatible' -or $a.Status -match 'no disponible|no compatible') { continue }
        if ($null -eq $b.Value -or $null -eq $a.Value) { continue }
        $delta = [double]$a.Value - [double]$b.Value
        $threshold = 0
        if ($script:PerfThresholds.ContainsKey($key)) { $threshold = [double]$script:PerfThresholds[$key] }
        $verdict = 'sin cambio'
        if ([math]::Abs($delta) -lt $threshold) { $neutral++ }
        elseif ($script:PerfBetter[$key] -eq 'higher') {
            if ($delta -gt 0) { $verdict = 'mejora'; $improved++ } else { $verdict = 'empeora'; $worsened++ }
        } elseif ($script:PerfBetter[$key] -eq 'lower') {
            if ($delta -lt 0) { $verdict = 'mejora'; $improved++ } else { $verdict = 'empeora'; $worsened++ }
        } else { $verdict = 'sin cambio'; $neutral++ }
        $label = $key
        if ($script:PerfLabels.ContainsKey($key)) { $label = $script:PerfLabels[$key] }
        $sign = ''
        if ($delta -gt 0) { $sign = '+' }
        $rows += [pscustomobject]@{
            Metrica=$label; Antes=[string]$b.Value; Ahora=[string]$a.Value
            Cambio=($sign + [string]([math]::Round($delta,2)) + ' ' + $b.Unit); Veredicto=$verdict
        }
    }
    $compared = $improved + $worsened + $neutral
    if ($compared -eq 0) {
        return [pscustomobject]@{ Rows=@($rows); Verdict='Resultado no concluyente'; Reason='No hay metricas medibles en ambas mediciones.'; Improved=0; Worsened=0 }
    }
    if ($worsened -gt 0) {
        return [pscustomobject]@{ Rows=@($rows); Verdict='Empeoramiento medible'; Reason=($worsened.ToString() + ' metrica(s) empeoraron por encima del umbral; revisa esos ajustes y usa el menu 10.'); Improved=$improved; Worsened=$worsened }
    }
    if ($improved -ge 2) {
        return [pscustomobject]@{ Rows=@($rows); Verdict='Mejora verificada'; Reason=($improved.ToString() + ' metrica(s) mejoraron por encima del umbral y ninguna empeoro.'); Improved=$improved; Worsened=0 }
    }
    if ($improved -eq 1) {
        return [pscustomobject]@{ Rows=@($rows); Verdict='Resultado no concluyente'; Reason='Solo una metrica mejoro; no basta para afirmar una mejora.'; Improved=1; Worsened=0 }
    }
    return [pscustomobject]@{ Rows=@($rows); Verdict='Sin cambios medibles'; Reason='Ninguna metrica supero su umbral.'; Improved=0; Worsened=0 }
}

function Show-Rendimiento($Snapshot) {
    Write-Info ('RENDIMIENTO ({0}) - ' + $Snapshot.Time)
    Write-Host ('Equipo: {0}; muestreo de {1} s; {2} CPU logicas' -f $Snapshot.Computer, $Snapshot.SampleSeconds, $Snapshot.LogicalCpus)
    Write-Host ''
    Write-Host ('{0,-28} {1,12} {2,10} {3}' -f 'Metrica','Valor','Unidad','Estado')
    foreach ($e in (Get-PerfEntries $Snapshot.Metrics)) {
        $m = $e.Value
        $label = $e.Key
        if ($script:PerfLabels.ContainsKey($e.Key)) { $label = $script:PerfLabels[$e.Key] }
        $value = 'n/d'
        if ($null -ne $m.Value) { $value = [string]$m.Value }
        Write-Host ('{0,-28} {1,12} {2,10} {3}' -f $label, $value, $m.Unit, $m.Status)
    }
    Write-Host ''
    if (@($Snapshot.TopCpu).Count) {
        Write-Info 'Procesos con mas CPU durante el muestreo:'
        $Snapshot.TopCpu | Format-Table Name,Id,CpuPercent,WorkingSetMB -AutoSize | Out-Host
    } else { Write-Host 'Consumo por proceso: no disponible.' }
    if (@($Snapshot.TopMemory).Count) {
        Write-Info 'Procesos con mas memoria residente:'
        $Snapshot.TopMemory | Format-Table Name,Id,WorkingSetMB -AutoSize | Out-Host
    }
    if ($Snapshot.TemperatureSource) { Write-Host ('Temperatura: ' + $Snapshot.TemperatureSource) }
    Write-Host 'n/d no es cero: significa que Windows no expone ese dato en este equipo.' -ForegroundColor DarkGray
    return $Snapshot
}

function Invoke-RendimientoMode {
    Write-Info 'DIAGNOSTICO DE RENDIMIENTO (solo lectura)'
    Write-Host 'Se mide CPU, memoria, procesos, disco, GPU, arranque y temperatura con lo que expone este Windows.'
    $snapshot = Get-RendimientoSnapshot -Kind 'Medicion'
    [void](Show-Rendimiento $snapshot)
    [void](Show-Recommendations (Get-DiagnosticDecisions -Perf $snapshot))
    $file = Save-Rendimiento $snapshot
    Write-Info ('Medicion guardada: ' + $file)
    if (Confirm-Word 'Quieres guardarla tambien como LINEA BASE para comparar despues?' 'BASE') {
        [void](Save-Rendimiento $snapshot -Baseline)
        Write-Info ('Linea base: ' + (Join-Path $script:DataRoot 'RENDIMIENTO-BASE.json'))
    }
    return $file
}

# ---------- DPC/ISR: solo deteccion y procedimiento asistido ----------
function Get-DpcToolStatus {
    # No se simula ninguna medicion DPC/ISR: solo se dice que hay instalado y que se puede hacer.
    $wpr = Join-Path $env:SystemRoot 'System32\wpr.exe'
    $wpa = ''
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        $candidate = Join-Path $base 'Windows Kits\10\Windows Performance Toolkit\wpa.exe'
        if (Test-Path -LiteralPath $candidate) { $wpa = $candidate; break }
    }
    $latency = ''
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not $base) { continue }
        $candidate = Join-Path $base 'LatencyMon\LatencyMon.exe'
        if (Test-Path -LiteralPath $candidate) { $latency = $candidate; break }
    }
    return [pscustomobject]@{
        Schema=1; Time=(Get-Date -Format o)
        Wpr=$(if (Test-Path -LiteralPath $wpr) { $wpr } else { '' })
        Wpa=$wpa
        LatencyMon=$latency
        WprUrl='https://learn.microsoft.com/windows-hardware/test/wpt/windows-performance-recorder'
        WpaUrl='https://learn.microsoft.com/windows-hardware/test/wpt/windows-performance-analyzer'
        LatencyMonUrl='https://www.resplendence.com/latencymon'
    }
}

function Invoke-DpcMode {
    Write-Info 'DIAGNOSTICO AVANZADO DPC/ISR (sin mediciones simuladas)'
    $status = Get-DpcToolStatus
    Write-Host ('Windows Performance Recorder: ' + $(if ($status.Wpr) { 'disponible en ' + $status.Wpr } else { 'no instalado' }))
    Write-Host ('Windows Performance Analyzer: ' + $(if ($status.Wpa) { 'disponible en ' + $status.Wpa } else { 'no instalado' }))
    Write-Host ('LatencyMon: ' + $(if ($status.LatencyMon) { 'disponible en ' + $status.LatencyMon } else { 'no instalado' }))
    Write-Host ''
    if ($status.Wpr) {
        Write-Info 'Procedimiento asistido con WPR (lo ejecutas tu, no PulsoPC):'
        Write-Host '  1. Abre PowerShell como administrador.'
        Write-Host '  2. wpr -start CPU -filemode   (graba actividad de CPU y drivers)'
        Write-Host '  3. Reproduce el problema entre 30 y 60 segundos y para: wpr -stop C:\temp\dpcisr.etl'
        Write-Host '  4. Abre el .etl con WPA y revisa DPC/ISR, Usage (Dpc Time, Interrupt Time) por driver.'
    } else {
        Write-Warn 'WPR no esta instalado. Se obtiene con Windows ADK (Windows Performance Toolkit) desde Microsoft: '
        Write-Host ('  ' + $status.WprUrl)
        Write-Host ('  ' + $status.WpaUrl)
        Write-Host '  PulsoPC no descarga ni instala ADK: es un instalador grande y requiere aceptar la licencia de Microsoft.'
    }
    if ($status.LatencyMon) {
        Write-Info 'Con LatencyMon instalado: ejecutalo con el equipo en reposo, deja 2-3 minutos en la pestana Drivers y anota el driver con mayor DPC/ISR.'
    } else {
        Write-Host ''
        Write-Host ('LatencyMon (gratuito, del fabricante Resplendence): ' + $status.LatencyMonUrl) -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Warn 'PulsoPC no mide DPC/ISR por si mismo: sin WPR o LatencyMon no hay dato, y no se inventa ninguno.'
    Write-Host 'Si el origen es un driver, la solucion es actualizarlo desde el fabricante (opcion 17 lista los dispositivos con error).'
    return $status
}

function Invoke-RendimientoCompare {
    Write-Info 'COMPARACION ANTES / DESPUES'
    $before = Get-RendimientoBaseline
    if (-not $before) {
        Write-Warn 'No hay linea base. Usa la opcion 16 y guarda una antes de optimizar.'
        return
    }
    Write-Host ('Linea base: ' + $before.Time + ' (' + @(Get-PerfEntries $before.Metrics).Count + ' metricas)')
    $after = Get-RendimientoSnapshot -Kind 'Medicion'
    [void](Show-Rendimiento $after)
    $result = Compare-Rendimiento $before $after
    Write-Host ''
    if (@($result.Rows).Count) { $result.Rows | Format-Table -AutoSize | Out-Host }
    Write-Info ('Veredicto: ' + $result.Verdict)
    Write-Host $result.Reason
    if ($result.Verdict -eq 'Empeoramiento medible') { Write-Warn 'El menu 10 revierte los ajustes. Repite la medicion tras reiniciar antes de sacar conclusiones.' }
    if ($result.Verdict -eq 'Resultado no concluyente') { Write-Host 'Una sola medicion no demuestra nada: repite con el equipo en reposo.' -ForegroundColor DarkGray }
    [void](Save-Rendimiento $after)
    return $result
}
