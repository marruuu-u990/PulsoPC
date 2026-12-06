# PulsoPC 4.0 - Salud de Windows: herramientas oficiales de Microsoft, integridad, estabilidad y errores.
# Usa DISM, SFC, WMI/CIM, Visor de eventos, Defender y almacenamiento: todo nativo, sin descargas.
# Las reparaciones exigen confirmacion expresa y se registran; nunca se ejecutan solas.

$script:EventCategories = @(
    @{ Name='Reinicios inesperados o BSOD'; Providers=@('Microsoft-Windows-Kernel-Power','Microsoft-Windows-WER-SystemErrorReporting','BugCheck'); Ids=@(41,1001); Decision='MANUAL'; Meaning='Un reinicio inesperado o un volcado de pantalla azul. Un solo evento no demuestra un componente defectuoso: revisa frecuencia, drivers y temperaturas.' }
    @{ Name='Errores de hardware (WHEA)'; Providers=@('Microsoft-Windows-WHEA-Logger'); Ids=@(17,18,19,47); Decision='MANUAL'; Meaning='Windows detecto un error de hardware corregido o no corregido. Si se repite, revisa memoria, CPU, fuente y temperaturas.' }
    @{ Name='Almacenamiento'; Providers=@('disk','Ntfs','storahci','stornvme','volmgr'); Ids=@(7,11,51,55,153); Decision='MANUAL'; Meaning='Errores de disco o del sistema de archivos. Comprueba el estado SMART y haz copia de seguridad antes de nada.' }
    @{ Name='Graficos'; Providers=@('Display','nvlddmkm','amdwddmg','igfx'); Ids=@(4101,4102,13,14); Decision='DIAGNOSTICAR'; Meaning='El controlador grafico dejo de responder y se recupero. Suele ser driver, overclock o temperatura.' }
    @{ Name='Servicios'; Providers=@('Service Control Manager'); Ids=@(7000,7009,7011,7031,7034,7043); Decision='DIAGNOSTICAR'; Meaning='Un servicio no arranco o termino con error. Revisa el nombre del servicio y su programa.' }
    @{ Name='Aplicaciones'; Providers=@('Application Error','.NET Runtime','Application Hang','Microsoft-Windows-AppModel-Runtime'); Ids=@(1000,1002,1026); Decision='DIAGNOSTICAR'; Meaning='Una aplicacion fallo. Si se repite con el mismo programa, actualizalo o reinstalalo.' }
    @{ Name='Energia'; Providers=@('Microsoft-Windows-Kernel-Processor-Power'); Ids=@(35,37); Decision='DIAGNOSTICAR'; Meaning='Limitacion de rendimiento por energia o temperatura. Revisa el plan de energia y la refrigeracion.' }
)

function Get-IntegrityDecision([string]$Text) {
    # Interpreta la salida de DISM /CheckHealth en espanol o ingles, sin inventar el resultado.
    if (-not $Text) { return [pscustomobject]@{ Decision='DIAGNOSTICAR'; Reason='No se obtuvo salida de DISM.' } }
    if ($Text -match '(?i)no (se )?(detect|encontr).*(dan|corrup)|no component store corruption|no corruption') {
        return [pscustomobject]@{ Decision='OMITIR'; Reason='DISM no detecto dano en el almacen de componentes. No hace falta reparar.' }
    }
    if ($Text -match '(?i)reparab|repairable|corrupci|corruption') {
        return [pscustomobject]@{ Decision='APLICAR'; Reason='DISM indica dano reparable. Se puede ejecutar RestoreHealth y despues SFC /scannow, con confirmacion y registro.' }
    }
    return [pscustomobject]@{ Decision='DIAGNOSTICAR'; Reason='La salida de DISM no se pudo interpretar. Revisa el registro guardado antes de reparar.' }
}

function Get-EventAnalysis($Events) {
    # Agrupa eventos por categoria. Una sola aparicion no se presenta como fallo de hardware.
    $list = @($Events | Where-Object { $null -ne $_ })
    $rows = @()
    foreach ($cat in $script:EventCategories) {
        $matchesEvents = @()
        foreach ($ev in $list) {
            $provider = ''
            if ($ev.PSObject.Properties['ProviderName']) { $provider = [string]$ev.ProviderName }
            $id = $null
            if ($ev.PSObject.Properties['Id']) { $id = [int]$ev.Id }
            $providerHit = $false
            foreach ($p in $cat.Providers) { if ($provider -match [regex]::Escape($p)) { $providerHit = $true; break } }
            if (-not $providerHit -and $id) { if ($cat.Ids -contains $id) { $providerHit = $true } }
            if ($providerHit) { $matchesEvents += $ev }
        }
        if (-not $matchesEvents.Count) { continue }
        $last = ''
        try {
            $times = @($matchesEvents | ForEach-Object { if ($_.PSObject.Properties['TimeCreated'] -and $_.TimeCreated) { [datetime]$_.TimeCreated } })
            if ($times.Count) { $last = (($times | Sort-Object -Descending)[0]).ToString('yyyy-MM-dd HH:mm') }
        } catch { }
        $decision = $cat.Decision
        $meaning = $cat.Meaning
        if ($matchesEvents.Count -eq 1) { $meaning = 'Un unico evento aislado; no demuestra un componente defectuoso. ' + $meaning }
        if ($matchesEvents.Count -ge 3 -and $cat.Name -eq 'Errores de hardware (WHEA)') { $meaning = 'Varios eventos WHEA: revisa memoria, CPU y refrigeracion antes de cambiar hardware. ' + $meaning }
        $rows += [pscustomobject]@{ Categoria=$cat.Name; Eventos=$matchesEvents.Count; Ultimo=$last; Decision=$decision; Significado=$meaning }
    }
    if (-not $rows.Count) {
        $rows += [pscustomobject]@{ Categoria='Sin errores criticos'; Eventos=0; Ultimo=''; Decision='OMITIR'; Significado='No hay eventos criticos o de error en el periodo revisado.' }
    }
    return @($rows)
}

function Get-WindowsHealthReport {
    $report = [pscustomobject]@{
        Computer=$env:COMPUTERNAME; Time=(Get-Date -Format o)
        Caption=''; Build=''; UptimeHours=$null; PendingReboot=$false
        Defender=$null; IntegrityText=''; IntegrityDecision=$null
        DiskHealth=@(); DriverErrors=@(); Events=@(); EventAnalysis=@(); StorageTrim=''
        Warnings=@()
    }
    try {
        $os = Get-SystemInfo
        if ($os.PSObject.Properties['Caption']) { $report.Caption = [string]$os.Caption }
        if ($os.PSObject.Properties['BuildNumber']) { $report.Build = [string]$os.BuildNumber }
        if ($os.PSObject.Properties['LastBootUpTime'] -and $os.LastBootUpTime) { $report.UptimeHours = [math]::Round(((Get-Date) - [datetime]$os.LastBootUpTime).TotalHours,1) }
    } catch { $report.Warnings += ('Sistema no consultable: ' + $_.Exception.Message) }
    try { $report.PendingReboot = [bool](Test-PendingReboot) } catch { $report.Warnings += 'Estado de reinicio no verificable.' }
    try {
        $mp = Get-MpComputerStatus -ErrorAction Stop
        $report.Defender = [pscustomobject]@{
            AntivirusEnabled=$(if ($mp.PSObject.Properties['AntivirusEnabled']) { $mp.AntivirusEnabled } else { $null })
            RealTimeProtection=$(if ($mp.PSObject.Properties['RealTimeProtectionEnabled']) { $mp.RealTimeProtectionEnabled } else { $null })
            SignatureAge=$(if ($mp.PSObject.Properties['AntivirusSignatureAge']) { [int]$mp.AntivirusSignatureAge } else { $null })
            QuickScanAge=$(if ($mp.PSObject.Properties['QuickScanAge']) { [int]$mp.QuickScanAge } else { $null })
        }
    } catch { $report.Warnings += 'Estado de Microsoft Defender no consultable (puede haber otro antivirus o faltar permisos).' }
    try {
        $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
        if (Test-Path -LiteralPath $dism) {
            $out = @(& $dism /Online /Cleanup-Image /CheckHealth 2>&1)
            $report.IntegrityText = ($out -join ' ')
            $report.IntegrityDecision = Get-IntegrityDecision $report.IntegrityText
        }
    } catch { $report.Warnings += ('DISM CheckHealth no ejecutado: ' + $_.Exception.Message) }
    try {
        $inv = Get-Inventario
        $report.DiskHealth = @($inv.Storage.Disks)
        $report.StorageTrim = $inv.Storage.Trim
        $report.DriverErrors = @($inv.Problems)
    } catch { $report.Warnings += ('Inventario de almacenamiento no disponible: ' + $_.Exception.Message) }
    try {
        $events = @()
        foreach ($log in @('System','Application')) {
            try {
                $events += @(Get-WinEvent -FilterHashtable @{ LogName=$log; Level=1,2,3; StartTime=(Get-Date).AddDays(-7) } -MaxEvents 300 -ErrorAction Stop)
            } catch { Write-Audit ('Registro ' + $log + ' no legible: ' + $_.Exception.Message) }
        }
        $report.Events = @($events)
        $report.EventAnalysis = @(Get-EventAnalysis $events)
    } catch { $report.Warnings += 'Visor de eventos no consultable.' }
    return $report
}

function Show-WindowsHealthReport($Report) {
    Write-Info 'SALUD DEL SISTEMA (solo lectura)'
    Write-Host ('Windows: ' + $Report.Caption + ' ' + $Report.Build + ' | encendido hace ' + $Report.UptimeHours + ' h')
    if ($Report.PendingReboot) { Write-Warn 'Hay un reinicio pendiente.' }
    if ($Report.Defender) {
        Write-Host ('Defender: antivirus ' + $(if ($Report.Defender.AntivirusEnabled) { 'activo' } else { 'inactivo' }) + ' | proteccion en tiempo real ' + $(if ($Report.Defender.RealTimeProtection) { 'activa' } else { 'inactiva' }) + ' | firmas de hace ' + $Report.Defender.SignatureAge + ' dias')
    }
    if ($Report.IntegrityDecision) {
        Write-Host ('Integridad de Windows: [' + $Report.IntegrityDecision.Decision + '] ' + $Report.IntegrityDecision.Reason)
    }
    if (@($Report.DiskHealth).Count) {
        Write-Info 'Discos:'
        $Report.DiskHealth | Select-Object Name,MediaType,BusType,SizeGB,Health,TemperatureC,Wear | Format-Table -AutoSize | Out-Host
    }
    Write-Host ('TRIM: ' + $Report.StorageTrim)
    if (@($Report.DriverErrors).Count) {
        Write-Warn ('Dispositivos con error: ' + @($Report.DriverErrors).Count + ' (ver opcion 17).')
    } else { Write-Host 'Dispositivos con error: ninguno detectado.' }
    Write-Host ''
    Write-Info 'Errores de los ultimos 7 dias (agrupados):'
    $Report.EventAnalysis | Format-Table -AutoSize -Wrap | Out-Host
    if (@($Report.Warnings).Count) {
        Write-Warn 'Limitaciones de esta lectura:'
        foreach ($w in @($Report.Warnings)) { Write-Host ('  - ' + $w) -ForegroundColor DarkYellow }
    }
    Write-Warn 'Un evento suelto no demuestra que un componente este defectuoso. Este informe no cambia nada.'
    return $Report
}

function Invoke-IntegrityScan([switch]$Repair) {
    if (-not (Test-Admin)) { throw 'BLOQUEADO: DISM y SFC requieren una ventana de PulsoPC como administrador.' }
    $dism = Join-Path $env:SystemRoot 'System32\dism.exe'
    $sfc = Join-Path $env:SystemRoot 'System32\sfc.exe'
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $log = Join-Path $script:DataRoot ('integridad-' + $stamp + '.log')
    $lines = @('PulsoPC ' + $script:Version, 'Fecha: ' + (Get-Date -Format o))
    if (-not $Repair) {
        Write-Info 'Comprobando la salud del almacen de componentes (DISM CheckHealth). Es de solo lectura.'
        $out = @(& $dism /Online /Cleanup-Image /CheckHealth 2>&1)
        $text = ($out -join ' ')
        $decision = Get-IntegrityDecision $text
        $lines += $text
        [IO.File]::WriteAllLines($log, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
        Write-Info ('Resultado: [' + $decision.Decision + '] ' + $decision.Reason)
        Write-Info ('Registro: ' + $log)
        return $decision
    }
    if (-not (Confirm-Word 'Se ejecutara DISM RestoreHealth y despues SFC /scannow. Puede tardar entre 15 y 60 minutos y requiere no apagar el equipo. Continuar?' 'REPARAR')) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason='El usuario cancelo la reparacion.' }
    }
    Write-Info 'DISM RestoreHealth en curso. No cierres esta ventana.'
    $out1 = @(& $dism /Online /Cleanup-Image /RestoreHealth 2>&1)
    $code1 = $LASTEXITCODE
    $lines += '== DISM RestoreHealth (codigo ' + $code1 + ') =='
    $lines += $out1
    Write-Info ('DISM termino con codigo ' + $code1 + '. Ejecutando SFC /scannow...')
    $out2 = @(& $sfc /scannow 2>&1)
    $code2 = $LASTEXITCODE
    $lines += '== SFC /scannow (codigo ' + $code2 + ') =='
    $lines += $out2
    [IO.File]::WriteAllLines($log, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
    $ok = ($code1 -in @(0,3010)) -and ($code2 -eq 0)
    Write-Audit ('Reparacion de integridad: DISM=' + $code1 + '; SFC=' + $code2 + '; registro=' + $log)
    if (-not $ok) {
        return [pscustomobject]@{ Decision='MANUAL'; Reason=('DISM=' + $code1 + '; SFC=' + $code2 + '. Revisa ' + $log + ' y guarda el codigo exacto; no se insiste automaticamente.') }
    }
    return [pscustomobject]@{ Decision='APLICAR'; Reason=('DISM y SFC terminaron sin error. Registro: ' + $log + '. Reinicia si Windows lo pide.') }
}

function Invoke-SaludMode {
    Write-Info 'HERRAMIENTAS MICROSOFT Y SALUD DEL SISTEMA'
    Write-Host '1 - Informe de salud (DISM CheckHealth, Defender, discos, eventos)'
    Write-Host '2 - Reparar integridad (DISM RestoreHealth + SFC /scannow)'
    Write-Host '0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '1') {
        $report = Get-WindowsHealthReport
        [void](Show-WindowsHealthReport $report)
        $file = Join-Path $script:DataRoot ('SALUD-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
        Save-Json $file ([pscustomobject]@{
            Schema=1; Time=$report.Time; Computer=$report.Computer; Build=$report.Build; UptimeHours=$report.UptimeHours
            PendingReboot=$report.PendingReboot; Defender=$report.Defender
            Integrity=([string]$report.IntegrityDecision.Decision); IntegrityReason=([string]$report.IntegrityDecision.Reason)
            DiskHealth=$report.DiskHealth; DriverErrors=$report.DriverErrors
            Trim=$report.StorageTrim; Events=$report.EventAnalysis; Warnings=$report.Warnings
        })
        Write-Info ('Informe guardado: ' + $file)
        return $report
    }
    if ($choice -eq '2') {
        Write-Warn 'Esta operacion modifica componentes de Windows para repararlos. No es una optimizacion de rendimiento.'
        return (Invoke-IntegrityScan -Repair)
    }
    return $null
}
