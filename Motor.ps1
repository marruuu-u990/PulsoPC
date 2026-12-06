# PulsoPC 3.2 - Motor de decision: perfil de hardware, recomendaciones y estado de fases.
# El motor NO aplica nada: decide que optimizaciones tienen sentido y cuales se descartan, con el motivo.
$script:FaseFile = $null
$script:FaseState = $null

function Get-HardwareProfile($Inventario) {
    $inv = $Inventario
    $cpuVendor = 'Otro'
    if ($inv.Cpu.Vendor -match 'AMD' -or $inv.Cpu.Name -match 'Ryzen|Threadripper|EPYC') { $cpuVendor = 'AMD' }
    elseif ($inv.Cpu.Vendor -match 'Intel' -or $inv.Cpu.Name -match 'Intel') { $cpuVendor = 'Intel' }
    $gpuVendors = @($inv.Gpus | ForEach-Object { $_.Vendor } | Sort-Object -Unique)
    $hasSsd = $false; $hasHdd = $false; $hasNvme = $false
    foreach ($d in @($inv.Storage.Disks)) {
        if ($d.BusType -match 'NVMe') { $hasNvme = $true; $hasSsd = $true }
        elseif ($d.MediaType -match 'SSD|Unspecified') { if ($d.MediaType -match 'SSD') { $hasSsd = $true } }
        if ($d.MediaType -match 'HDD') { $hasHdd = $true }
    }
    $wifi = @($inv.Network | Where-Object { $_.Description -match 'Wireless|WiFi|Wi-Fi|WLAN|802\.11' }).Count -gt 0
    $ramGB = 0
    if ($inv.Ram.TotalMB) { $ramGB = [math]::Round($inv.Ram.TotalMB/1024,1) }
    return [pscustomobject]@{
        Computer=$inv.Computer
        CpuVendor=$cpuVendor
        CpuName=$inv.Cpu.Name
        GpuVendors=@($gpuVendors)
        IsLaptop=[bool]$inv.System.IsLaptop
        HasSsd=$hasSsd
        HasNvme=$hasNvme
        HasHdd=$hasHdd
        HasWifi=$wifi
        RamGB=$ramGB
        DdrType=$inv.Ram.Type
        Channels=$inv.Ram.Channels
        WindowsBuild=[string]$inv.OS.Build
        BiosMode=$inv.Board.BiosMode
        SecureBoot=$inv.Board.SecureBoot
        Tpm=$inv.Board.Tpm
        ProblemDevices=@($inv.Problems).Count
    }
}

function Get-Recommendations($Profile) {
    # Devuelve el plan razonado: Aplicar, Omitir o Manual (no automatizable).
    $p = $Profile
    $rows = @()
    $rows += [pscustomobject]@{ Item='Animaciones y sugerencias'; Decision='Aplicar'; Reason='Reversible y sin riesgo; se guardan los originales.' }
    $rows += [pscustomobject]@{ Item='Windows limpio (notificaciones, anuncios, inicio)'; Decision='Aplicar'; Reason='Politicas y tareas de telemetria; las alertas de seguridad no se tocan.' }
    $rows += [pscustomobject]@{ Item='Servicios innecesarios'; Decision='Aplicar'; Reason='Lista cerrada; Defender, Update, UAC y drivers fuera de la lista.' }
    if ($p.IsLaptop) {
        $rows += [pscustomobject]@{ Item='Plan de energia'; Decision='Aplicar'; Reason='Portatil: se usa Equilibrado para no disparar consumo ni temperatura.' }
    } else {
        $rows += [pscustomobject]@{ Item='Plan de energia'; Decision='Aplicar'; Reason='Sobremesa: Alto rendimiento si el fabricante lo expone.' }
    }
    if ($p.HasWifi) {
        $rows += [pscustomobject]@{ Item='WiFi y latencia'; Decision='Aplicar'; Reason='Adaptador WiFi detectado; el cable no se toca.' }
    } else {
        $rows += [pscustomobject]@{ Item='WiFi y latencia'; Decision='Omitir'; Reason='No hay adaptador WiFi en este equipo.' }
    }
    if ($p.HasHdd -and -not $p.HasSsd) {
        $rows += [pscustomobject]@{ Item='Optimizar unidad'; Decision='Aplicar'; Reason='HDD detectado: Windows desfragmenta.' }
    } elseif ($p.HasSsd) {
        $rows += [pscustomobject]@{ Item='Optimizar unidad'; Decision='Aplicar'; Reason='SSD/NVMe: Windows aplica retrim, nunca desfragmentacion clasica.' }
    } else {
        $rows += [pscustomobject]@{ Item='Optimizar unidad'; Decision='Omitir'; Reason='No se pudo identificar el tipo de unidad.' }
    }
    if ($p.RamGB -ge 32) {
        $rows += [pscustomobject]@{ Item='Pagefile 8 GB'; Decision='Aplicar'; Reason='Con 32 GB o mas el pagefile fijo de 8 GB sobra como respaldo; se puede revertir.' }
    } else {
        $rows += [pscustomobject]@{ Item='Pagefile 8 GB'; Decision='Aplicar'; Reason='Pagefile fijo en la unidad de Windows; se omite si quedan menos de 9 GB libres.' }
    }
    $rows += [pscustomobject]@{ Item='Perfil Games y QoS local'; Decision='Aplicar'; Reason='Prioridad de juegos y sin reserva de ancho de banda; no sustituye a ExitLag.' }
    if ($p.CpuVendor -eq 'AMD') {
        $rows += [pscustomobject]@{ Item='CPU AMD: PBO, Curve Optimizer, PPT/TDC/EDC'; Decision='Manual'; Reason='Depende del modelo y de la BIOS; no se escriben voltajes desde Windows.' }
        $rows += [pscustomobject]@{ Item='CPU AMD: CPPC y Preferred Cores'; Decision='Manual'; Reason='Se activan en BIOS; se recomienda revisarlos alli.' }
    } elseif ($p.CpuVendor -eq 'Intel') {
        $rows += [pscustomobject]@{ Item='CPU Intel: PL1/PL2, Tau, XTU'; Decision='Manual'; Reason='Los limites de potencia se fijan en BIOS o con XTU; no se automatizan.' }
        $rows += [pscustomobject]@{ Item='CPU Intel: Speed Shift / Turbo'; Decision='Manual'; Reason='Se revisa en BIOS/panel del fabricante.' }
    } else {
        $rows += [pscustomobject]@{ Item='Perfil de CPU'; Decision='Manual'; Reason='Fabricante no identificado; se aplican solo los ajustes generales de Windows.' }
    }
    foreach ($vendor in @($p.GpuVendors)) {
        if ($vendor -eq 'NVIDIA') { $rows += [pscustomobject]@{ Item='GPU NVIDIA'; Decision='Manual'; Reason='Driver y modo de energia se ajustan en NVIDIA App/Inspector; no se descargan controladores.' } }
        elseif ($vendor -eq 'AMD') { $rows += [pscustomobject]@{ Item='GPU AMD'; Decision='Manual'; Reason='Anti-Lag/Chill y energia se ajustan en Adrenalin; no se descargan controladores.' } }
        elseif ($vendor -eq 'Intel') { $rows += [pscustomobject]@{ Item='GPU Intel'; Decision='Manual'; Reason='ReBAR y energia se revisan en Intel Graphics Software.' } }
    }
    if ($p.BiosMode -match 'UEFI') {
        $rows += [pscustomobject]@{ Item='BIOS/UEFI: XMP/EXPO, Resizable BAR, Above 4G'; Decision='Manual'; Reason='No hay API universal; se revisa en la BIOS con la documentacion del fabricante.' }
    } else {
        $rows += [pscustomobject]@{ Item='BIOS/UEFI'; Decision='Manual'; Reason=('Modo actual: ' + $(if ($p.BiosMode) { $p.BiosMode } else { 'no consultable' }) + '. Se revisa en la BIOS.') }
    }
    $rows += [pscustomobject]@{ Item='Secure Boot / TPM / virtualizacion'; Decision='Omitir'; Reason='No se desactivan por rendimiento: afectan a seguridad y a funciones del sistema.' }
    if ($p.ProblemDevices -gt 0) {
        $rows += [pscustomobject]@{ Item='Controladores con error'; Decision='Manual'; Reason=($p.ProblemDevices -as [string]) + ' dispositivo(s) con error en el Administrador de dispositivos; revisar driver firmado del fabricante.' }
    }
    return @($rows)
}

function Show-Recommendations($Rows) {
    Write-Info 'DECISIONES DEL MOTOR SEGUN EL HARDWARE'
    foreach ($r in @($Rows)) {
        $color = 'Gray'
        if ($r.Decision -eq 'Aplicar') { $color = 'Green' }
        elseif ($r.Decision -eq 'Omitir') { $color = 'DarkGray' }
        elseif ($r.Decision -eq 'DIAGNOSTICAR') { $color = 'Cyan' }
        else { $color = 'Yellow' }
        Write-Host ('  [{0}] {1}: {2}' -f $r.Decision, $r.Item, $r.Reason) -ForegroundColor $color
    }
    Write-Host 'APLICAR = seguro y reversible; OMITIR = no hace falta; MANUAL = requiere tu intervencion; DIAGNOSTICAR = faltan datos.' -ForegroundColor DarkGray
    return $Rows
}

function Get-DiagnosticDecisions {
    # Decisiones a partir de lo medido. Sin dato medido no se propone un cambio.
    param($Perf, $Red, $Drv, $Startup)
    $rows = @()
    $baseline = Get-RendimientoBaseline
    if (-not $baseline) {
        $rows += [pscustomobject]@{ Item='Linea base de rendimiento'; Decision='DIAGNOSTICAR'; Reason='Sin linea base no se puede demostrar ninguna mejora: usa la opcion 16 y guarda una antes de optimizar.' }
    }
    if ($Drv) {
        $high = @($Drv.Devices | Where-Object { $_.Severity -eq 'Alta' }).Count
        if ($high) {
            $rows += [pscustomobject]@{ Item=('Controladores con error grave (' + $high + ')'); Decision='MANUAL'; Reason='Instala el controlador firmado del fabricante del dispositivo; PulsoPC no descarga ni sustituye controladores.' }
        } elseif (@($Drv.Devices).Count) {
            $rows += [pscustomobject]@{ Item='Dispositivos con error leve'; Decision='OMITIR'; Reason='Deshabilitados o ausentes: no afectan al rendimiento mientras no los uses.' }
        } else {
            $rows += [pscustomobject]@{ Item='Controladores'; Decision='OMITIR'; Reason='No hay dispositivos con error detectados.' }
        }
    }
    if ($Red) {
        foreach ($a in @(Get-RedAssessment $Red)) {
            if ($a.Decision -eq 'OMITIR') { continue }
            $rows += [pscustomobject]@{ Item=$a.Problem; Decision=$a.Decision; Reason=$a.Reason }
        }
    }
    if ($Startup) {
        $s = Get-StartupSummary $Startup
        if ($s.Disposable) { $rows += [pscustomobject]@{ Item=('Elementos prescindibles en el inicio (' + $s.Disposable + ')'); Decision='APLICAR'; Reason='Se desactivan uno a uno desde la opcion 19; cada cambio guarda el original y se revierte desde el menu 10.' } }
        if ($s.Unknown) { $rows += [pscustomobject]@{ Item=('Elementos de inicio desconocidos (' + $s.Unknown + ')'); Decision='DIAGNOSTICAR'; Reason='No se identifican con certeza: no se desactivan sin saber que son.' } }
    }
    if ($Perf) {
        $props = @(Get-PerfEntries $Perf.Metrics)
        $measured = @($props | Where-Object { $null -ne $_.Value.Value }).Count
        if ($measured -ge 6) {
            $rows += [pscustomobject]@{ Item=('Metricas de rendimiento (' + $measured + '/' + $props.Count + ')'); Decision='OMITIR'; Reason='Hay datos suficientes para comparar antes y despues.' }
        } else {
            $rows += [pscustomobject]@{ Item=('Metricas de rendimiento (' + $measured + '/' + $props.Count + ')'); Decision='DIAGNOSTICAR'; Reason='Faltan contadores: actualiza el driver de chipset y repite la medicion antes de concluir nada.' }
        }
    }
    if (-not $rows.Count) { $rows += [pscustomobject]@{ Item='Diagnosticos'; Decision='OMITIR'; Reason='No hay problemas medibles que justifiquen cambios.' } }
    return @($rows)
}

# ---------- Pasos del plan TODO para medir antes y despues ----------
function Invoke-PlanBaseline {
    $snapshot = Get-RendimientoSnapshot -SampleMs 1000 -Kind 'Linea base'
    $file = Save-Rendimiento $snapshot -Baseline
    $props = @(Get-PerfEntries $snapshot.Metrics)
    $measured = @($props | Where-Object { $null -ne $_.Value.Value }).Count
    return ('Linea base: ' + $measured + ' de ' + $props.Count + ' metricas medidas; guardada en ' + $file + '.') }
function Invoke-PlanFinalMeasure {
    $before = Get-RendimientoBaseline
    if (-not $before) { return 'SKIPPED: no hay linea base; no se puede comparar.' }
    $after = Get-RendimientoSnapshot -SampleMs 1000 -Kind 'Medicion final'
    [void](Save-Rendimiento $after)
    $result = Compare-Rendimiento $before $after
    return ('Veredicto: ' + $result.Verdict + '. ' + $result.Reason)
}
function Invoke-PlanFinalDiagnostics {
    $drv = Get-DriverReport
    [void](Save-DriverReport $drv)
    $items = Get-StartupItems
    [void](Save-StartupReport $items)
    $s = Get-StartupSummary $items
    return ('Controladores con error: ' + @($drv.Devices).Count + ' (graves ' + $drv.HighCount + '). Inicio: ' + $s.Total + ' elementos, ' + $s.Disposable + ' prescindibles, ' + $s.Unknown + ' desconocidos. Sin cambios en este paso.')
}

# Herramientas externas: solo se detectan. PulsoPC no descarga ni ejecuta binarios de Internet.
function Get-ToolInventory {
    $known = @(
        @{ Name='Autoruns'; Match='Autoruns' },
        @{ Name='Process Explorer'; Match='procexp' },
        @{ Name='Process Monitor'; Match='procmon' },
        @{ Name='RAMMap'; Match='RAMMap' },
        @{ Name='TCPView'; Match='tcpview' },
        @{ Name='System Informer'; Match='SystemInformer' },
        @{ Name='HWiNFO'; Match='HWiNFO' },
        @{ Name='CPU-Z'; Match='cpuz' },
        @{ Name='GPU-Z'; Match='GPU-Z' },
        @{ Name='CrystalDiskInfo'; Match='DiskInfo' },
        @{ Name='LatencyMon'; Match='LatencyMon' },
        @{ Name='WizTree'; Match='WizTree' },
        @{ Name='Process Lasso'; Match='ProcessLasso' }
    )
    $installed = @()
    try {
        foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
            foreach ($key in @(Get-ItemProperty -Path $root -ErrorAction SilentlyContinue)) {
                if ($key.PSObject.Properties['DisplayName'] -and $key.DisplayName) { $installed += [string]$key.DisplayName }
            }
        }
    } catch { Write-Audit ('Inventario de programas no consultable: ' + $_.Exception.Message) }
    $rows = @()
    foreach ($t in $known) {
        $found = @($installed | Where-Object { $_ -match [regex]::Escape($t.Match) }).Count -gt 0
        $rows += [pscustomobject]@{ Name=$t.Name; Installed=$found }
    }
    return @($rows)
}

function Show-ToolInventory {
    Write-Info 'HERRAMIENTAS DE DIAGNOSTICO (solo deteccion, sin descargas)'
    foreach ($t in @(Get-ToolInventory)) {
        Write-Host ('  {0,-22} {1}' -f $t.Name, $(if ($t.Installed) { 'instalada' } else { 'no instalada' }))
    }
    Write-Warn 'PulsoPC no descarga ni ejecuta binarios de Internet. Si necesitas una, instalala desde la web oficial del fabricante; sus resultados se pueden revisar a mano.'
    Write-Host 'Los datos que PulsoPC obtiene salen de CIM/WMI, PowerCfg, PowerStore y del propio Windows.'
    return $null
}

function Invoke-InventarioMode {
    $inv = Get-Inventario
    [void](Show-Inventario $inv)
    $profile = Get-HardwareProfile $inv
    [void](Show-Recommendations (Get-Recommendations $profile))
    $deep = Get-DeepProfile $inv
    [void](Show-DeepProfile $deep)
    [void](Show-Recommendations (Get-AutoDecisions $deep))
    [void](Show-ToolInventory)
    Write-Info ('Inventario guardado: ' + (Save-Inventario $inv))
    Write-Warn 'Nada de esto modifica el equipo: es deteccion y propuestas. Lo automatizable se aplica con la opcion 1.'
}

function Get-DeepProfile($Inventario) {
    # Perfil ampliado del equipo: nucleos, VRAM, canales, BIOS, SMART, red, energia y sensores disponibles.
    $inv = $Inventario
    $hw = Get-HardwareProfile $inv
    $vram = $null
    foreach ($g in @($inv.Gpus)) {
        if ($null -ne $g.VramMB -and ($null -eq $vram -or [double]$g.VramMB -gt [double]$vram)) { $vram = $g.VramMB }
    }
    $smart = @()
    foreach ($d in @($inv.Storage.Disks)) {
        if ($d.Health -and [string]$d.Health -notmatch '(?i)^healthy$|^correcto$|^bien$|^ok$') { $smart += ([string]$d.Name + ': salud ' + [string]$d.Health) }
        if ($null -ne $d.Wear -and [int]$d.Wear -ge 80) { $smart += ([string]$d.Name + ': desgaste ' + [string]$d.Wear + '%') }
        if ($null -ne $d.TemperatureC -and [int]$d.TemperatureC -ge 70) { $smart += ([string]$d.Name + ': ' + [string]$d.TemperatureC + ' C') }
    }
    $power = ''
    try { $power = Get-PowerGuid } catch { $power = '' }
    $temp = $null
    try {
        $zones = @(Get-CimInstance -Namespace 'root/wmi' -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
        $vals = @()
        foreach ($z in $zones) {
            if ($z.PSObject.Properties['CurrentTemperature'] -and $z.CurrentTemperature) {
                $c = ([double]$z.CurrentTemperature/10) - 273.15
                if ($c -gt 0 -and $c -lt 130) { $vals += [math]::Round($c,1) }
            }
        }
        if ($vals.Count) { $temp = ($vals | Measure-Object -Maximum).Maximum }
    } catch { Write-Audit ('Temperatura ACPI no disponible: ' + $_.Exception.Message) }
    $apps = @()
    try { $apps = @(Get-VendorSoftware | Where-Object { $_.Installed } | ForEach-Object { $_.Name }) } catch { }
    return [pscustomobject]@{
        Schema=1; Computer=$inv.Computer; Time=(Get-Date -Format o)
        WindowsBuild=$hw.WindowsBuild; Cpu=$hw.CpuName; CpuVendor=$hw.CpuVendor
        CpuCores=$inv.Cpu.Cores; CpuThreads=$inv.Cpu.Threads; CpuGeneration=$inv.Cpu.Generation
        GpuVendors=@($hw.GpuVendors); VramMB=$vram; GpuNames=@($inv.Gpus | ForEach-Object { $_.Name })
        RamGB=$hw.RamGB; RamType=$hw.DdrType; RamChannels=$hw.Channels
        RamSpeedMHz=$inv.Ram.SpeedMHz; RamConfiguredMHz=$inv.Ram.ConfiguredMHz
        Board=([string]$inv.Board.Manufacturer + ' ' + [string]$inv.Board.Model); BiosVendor=$inv.Board.BiosVendor
        BiosVersion=$inv.Board.BiosVersion; BiosDate=$inv.Board.BiosDate
        BiosMode=$hw.BiosMode; SecureBoot=$hw.SecureBoot; Tpm=$hw.Tpm; Chipset=(Get-ChipsetName)
        HasSsd=$hw.HasSsd; HasNvme=$hw.HasNvme; HasHdd=$hw.HasHdd; Trim=$inv.Storage.Trim
        SmartWarnings=@($smart); Network=@($inv.Network); IsLaptop=$hw.IsLaptop
        PowerPlan=$power; TemperatureC=$temp; ProblemDevices=$hw.ProblemDevices
        VendorApps=@($apps); HardwareProfile=$hw
    }
}

function Get-AutoDecisions($Deep) {
    # Decisiones del motor con siete estados. Sin dato no se aplica: se diagnostica o se marca no disponible.
    $rows = @()
    $rows += [pscustomobject]@{ Item='Ajustes de Windows (efectos, sugerencias, segundo plano)'; State='APLICAR'; Reason='Reversibles, sin riesgo para seguridad y con originales guardados.' }
    $rows += [pscustomobject]@{ Item='Limpieza de caches con vista previa'; State='APLICAR'; Reason='Muestra ruta, tamano y riesgo antes de borrar; nunca toca datos personales.' }
    if ($Deep.HasSsd -or $Deep.HasHdd) {
        $rows += [pscustomobject]@{ Item='Optimizar unidad'; State='APLICAR'; Reason=$(if ($Deep.HasSsd) { 'Windows aplica retrim en SSD/NVMe; nunca desfragmentacion clasica.' } else { 'HDD detectado: Windows desfragmenta.' }) }
    } else {
        $rows += [pscustomobject]@{ Item='Optimizar unidad'; State='NO DISPONIBLE'; Reason='No se pudo identificar el tipo de unidad.' }
    }
    $rows += [pscustomobject]@{ Item='Servicios prescindibles'; State='APLICAR'; Reason='Solo telemetria, informes de errores, mapas, demo, cartera y registro remoto. Se guarda el modo original.' }
    if ($Deep.HasHdd -and -not $Deep.HasSsd) {
        $rows += [pscustomobject]@{ Item='SysMain y Windows Search'; State='OMITIR'; Reason='Con HDD aportan cache e indice; desactivarlos puede empeorar la experiencia.' }
    } else {
        $rows += [pscustomobject]@{ Item='SysMain y Windows Search'; State='MANUAL'; Reason='En SSD el beneficio no esta demostrado y depende de tu uso: se deciden uno a uno en la opcion 22.' }
    }
    $rows += [pscustomobject]@{ Item='Modo Juego de Windows'; State='APLICAR'; Reason='Prioridad de juegos reversible; no desactiva seguridad.' }
    if ($Deep.HardwareProfile.HasWifi) {
        $rows += [pscustomobject]@{ Item='WiFi: DNS y calidad medidas'; State='APLICAR'; Reason='Solo se cambia el DNS si la medicion demuestra mejora; el resto se informa.' }
    } else {
        $rows += [pscustomobject]@{ Item='WiFi: DNS y calidad medidas'; State='NO DISPONIBLE'; Reason='No hay adaptador WiFi en este equipo.' }
    }
    $rows += [pscustomobject]@{ Item='Ajustes TCP globales (Nagle, ACK, NetworkThrottlingIndex)'; State='OMITIR'; Reason='No hay evidencia de mejora general; queda como ajuste manual y especifico.' }
    foreach ($vendor in @($Deep.GpuVendors)) {
        if ($vendor -eq 'NVIDIA') { $rows += [pscustomobject]@{ Item='GPU NVIDIA (energia, baja latencia, G-SYNC)'; State='MANUAL'; Reason='Se ajusta en el Panel de control/NVIDIA App con la guia de la opcion 24.' } }
        if ($vendor -eq 'AMD') { $rows += [pscustomobject]@{ Item='GPU AMD (Anti-Lag, Chill, FreeSync)'; State='MANUAL'; Reason='Se ajusta en Adrenalin; no se escriben valores de registro inventados.' } }
        if ($vendor -eq 'Intel') { $rows += [pscustomobject]@{ Item='GPU Intel (Arc Control, ReBAR)'; State='MANUAL'; Reason='Se ajusta en Intel Graphics Software y en BIOS si procede.' } }
    }
    if (-not @($Deep.GpuVendors).Count) { $rows += [pscustomobject]@{ Item='Perfil de GPU'; State='NO COMPATIBLE'; Reason='No se identifico ninguna GPU compatible.' } }
    $rows += [pscustomobject]@{ Item='BIOS/UEFI (XMP/EXPO, Resizable BAR, PBO)'; State='MANUAL'; Reason='No hay API universal segura; se usa la guia de la opcion 25.' }
    if ($Deep.RamSpeedMHz -and $Deep.RamConfiguredMHz -and ([int]$Deep.RamSpeedMHz - [int]$Deep.RamConfiguredMHz) -ge 100) {
        $rows += [pscustomobject]@{ Item='Perfil de memoria XMP/EXPO'; State='MANUAL'; Reason=('Los modulos admiten ' + $Deep.RamSpeedMHz + ' MHz y estan a ' + $Deep.RamConfiguredMHz + ' MHz: el perfil parece desactivado. Se activa en BIOS.') }
    } else {
        $rows += [pscustomobject]@{ Item='Perfil de memoria XMP/EXPO'; State='OMITIR'; Reason='No hay evidencia de que la memoria este por debajo de su frecuencia admitida.' }
    }
    $rows += [pscustomobject]@{ Item='Archivo de paginacion'; State='MANUAL'; Reason='Se decide con RAM y espacio libre; no se aplica un tamano fijo universal.' }
    $rows += [pscustomobject]@{ Item='Secure Boot, TPM y antivirus'; State='BLOQUEADO POR SEGURIDAD'; Reason='No se desactivan por rendimiento en ningun perfil.' }
    if ($Deep.Trim -match 'Deshabilitado') { $rows += [pscustomobject]@{ Item='TRIM'; State='APLICAR'; Reason='Esta desactivado en un equipo con SSD/NVMe y se puede reactivar de forma reversible.' } }
    elseif ($Deep.Trim -match 'Habilitado') { $rows += [pscustomobject]@{ Item='TRIM'; State='OMITIR'; Reason='Ya esta activo.' } }
    else { $rows += [pscustomobject]@{ Item='TRIM'; State='DIAGNOSTICAR'; Reason='No se pudo leer su estado.' } }
    if (@($Deep.SmartWarnings).Count) { $rows += [pscustomobject]@{ Item='Salud de los discos'; State='DIAGNOSTICAR'; Reason=((@($Deep.SmartWarnings) -join '; ') + '. Haz copia de seguridad y revisa la unidad.') } }
    else { $rows += [pscustomobject]@{ Item='Salud de los discos'; State='OMITIR'; Reason='Windows no informa de fallos, desgaste alto ni temperatura excesiva.' } }
    $baseline = $null
    try { $baseline = Get-RendimientoBaseline } catch { $baseline = $null }
    if (-not $baseline) { $rows += [pscustomobject]@{ Item='Linea base de rendimiento'; State='DIAGNOSTICAR'; Reason='Sin linea base no se puede demostrar ninguna mejora: opcion 16 antes de optimizar.' } }
    else { $rows += [pscustomobject]@{ Item='Linea base de rendimiento'; State='OMITIR'; Reason='Ya existe una linea base para comparar.' } }
    if ($null -eq $Deep.TemperatureC) { $rows += [pscustomobject]@{ Item='Temperaturas'; State='NO DISPONIBLE'; Reason='Este equipo no expone zonas termicas ACPI; no se inventan valores.' } }
    else { $rows += [pscustomobject]@{ Item='Temperaturas'; State='OMITIR'; Reason=('Zona ACPI a ' + $Deep.TemperatureC + ' C (aproximada); no es temperatura de nucleo.') } }
    if (@($Deep.ProblemDevices).Count) { $rows += [pscustomobject]@{ Item='Controladores con error'; State='MANUAL'; Reason=([string]@($Deep.ProblemDevices).Count + ' dispositivo(s): instala el driver firmado del fabricante; no se descarga desde aqui.') } }
    $build = 0
    if ($Deep.WindowsBuild) { [void][int]::TryParse([string]$Deep.WindowsBuild, [ref]$build) }
    if ($build -gt 0 -and $build -lt 26100) { $rows += [pscustomobject]@{ Item='Recall / Click to Do'; State='NO COMPATIBLE'; Reason='Requiere Windows 11 24H2 o posterior en un Copilot+ PC.' } }
    elseif ($build -ge 26100) { $rows += [pscustomobject]@{ Item='Recall / Click to Do'; State='MANUAL'; Reason='Solo en Copilot+ PC compatibles; se gestiona en la opcion 6.' } }
    if ($Deep.CpuVendor -eq 'AMD') { $rows += [pscustomobject]@{ Item='Intel Application Optimization'; State='NO COMPATIBLE'; Reason='Requiere CPU Intel compatible y software oficial.' } }
    elseif ($Deep.CpuVendor -eq 'Intel') { $rows += [pscustomobject]@{ Item='Intel Application Optimization'; State='MANUAL'; Reason='Requiere CPU compatible y se instala desde Intel o Microsoft Store.' } }
    $tools = $null
    try { $tools = Get-DpcToolStatus } catch { $tools = $null }
    if ($tools -and $tools.Wpr) { $rows += [pscustomobject]@{ Item='Analisis DPC/ISR (WPR)'; State='OMITIR'; Reason='WPR esta disponible; el procedimiento es manual y esta en la opcion 20.' } }
    else { $rows += [pscustomobject]@{ Item='Analisis DPC/ISR (WPR)'; State='NO DISPONIBLE'; Reason='Windows Performance Recorder no esta instalado; se obtiene con Windows ADK, no se descarga aqui.' } }
    $rows += [pscustomobject]@{ Item='Overclock, undervolt y voltajes'; State='BLOQUEADO POR SEGURIDAD'; Reason='PulsoPC no modifica voltajes, frecuencias ni limites de potencia.' }
    return @($rows)
}

function Show-DeepProfile($Deep) {
    Write-Info 'PERFIL PROFUNDO DEL EQUIPO (solo lectura)'
    Write-Host ('Windows: ' + $Deep.WindowsBuild + ' | ' + $Deep.Board + ' | chipset: ' + $Deep.Chipset)
    Write-Host ('CPU: ' + $Deep.Cpu + ' [' + $Deep.CpuCores + ' nucleos / ' + $Deep.CpuThreads + ' hilos]' + $(if ($Deep.CpuGeneration) { ' ' + $Deep.CpuGeneration } else { '' }))
    Write-Host ('GPU: ' + ((@($Deep.GpuNames) -join '; ')) + ' | VRAM aprox. ' + $(if ($null -ne $Deep.VramMB) { [string]$Deep.VramMB + ' MB' } else { 'no disponible' }))
    Write-Host ('RAM: ' + $Deep.RamGB + ' GB ' + $Deep.RamType + ' | ' + $Deep.RamChannels + ' | ' + $Deep.RamConfiguredMHz + '/' + $Deep.RamSpeedMHz + ' MHz')
    Write-Host ('BIOS: ' + $Deep.BiosVendor + ' ' + $Deep.BiosVersion + ' (' + $Deep.BiosDate + ') | ' + $Deep.BiosMode + ' | Secure Boot ' + $Deep.SecureBoot + ' | TPM ' + $Deep.Tpm)
    Write-Host ('Disco: NVMe ' + $(if ($Deep.HasNvme) { 'si' } else { 'no' }) + ' | SSD ' + $(if ($Deep.HasSsd) { 'si' } else { 'no' }) + ' | HDD ' + $(if ($Deep.HasHdd) { 'si' } else { 'no' }) + ' | TRIM: ' + $Deep.Trim)
    if (@($Deep.SmartWarnings).Count) { Write-Warn ('SMART: ' + (@($Deep.SmartWarnings) -join '; ')) }
    Write-Host ('Red: ' + $(if (@($Deep.Network).Count) { (@($Deep.Network) | ForEach-Object { $_.Description }) -join '; ' } else { 'no disponible' }))
    Write-Host ('Energia: ' + $(if ($Deep.PowerPlan) { $Deep.PowerPlan } else { 'no consultable' }) + ' | temperatura ACPI: ' + $(if ($null -ne $Deep.TemperatureC) { [string]$Deep.TemperatureC + ' C (aprox.)' } else { 'no disponible' }))
    if (@($Deep.VendorApps).Count) { Write-Host ('Software de fabricante: ' + (@($Deep.VendorApps) -join ', ')) }
}

# ---------- Estado de fases: permite continuar tras un reinicio ----------
function Get-FaseState {
    $file = Join-Path $script:DataRoot 'estado-fases.json'
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    try {
        $state = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        if ($state.Schema -ne 1 -or -not $state.PSObject.Properties['Completed']) { throw 'Formato de estado no valido.' }
        return $state
    } catch { Write-Audit ('Estado de fases no legible: ' + $_.Exception.Message); return $null }
}

function Start-FaseRun([bool]$Continue) {
    $existing = Get-FaseState
    $completed = @()
    if ($Continue -and $existing -and $existing.Computer -eq $env:COMPUTERNAME -and $existing.Pending) {
        $completed = @($existing.Completed)
    }
    $script:FaseState = [pscustomobject]@{
        Schema=1; Computer=$env:COMPUTERNAME; RunId=([guid]::NewGuid().ToString('N').Substring(0,8))
        Started=(Get-Date -Format o); Pending=$true; Completed=@($completed)
    }
    $script:FaseFile = Join-Path $script:DataRoot 'estado-fases.json'
    Save-Json $script:FaseFile $script:FaseState
    return $script:FaseState
}

function Complete-FaseStep([string]$Name) {
    if (-not $script:FaseState) { return }
    if (@($script:FaseState.Completed) -contains $Name) { return }
    $script:FaseState.Completed = @($script:FaseState.Completed) + @($Name)
    if ($script:FaseFile) { Save-Json $script:FaseFile $script:FaseState }
}

function Test-FaseStepDone([string]$Name) {
    if (-not $script:FaseState) { return $false }
    return (@($script:FaseState.Completed) -contains $Name)
}

function Complete-FaseRun {
    if (-not $script:FaseState -or -not $script:FaseFile) { return }
    $script:FaseState.Pending = $false
    Save-Json $script:FaseFile $script:FaseState
}
