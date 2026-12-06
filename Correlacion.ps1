# PulsoPC 4.0 - Medicion multiple, correlacion y reversion selectiva.
# Varias muestras por metrica (media, mediana, minimo, maximo, desviacion y variabilidad).
# Un empeoramiento solo se declara si supera el umbral Y la variabilidad de las muestras.
# Las correlaciones se presentan como correlacion, nunca como causa demostrada.

function Get-PerfStats($Values) {
    $vals = @($Values | Where-Object { $null -ne $_ } | ForEach-Object { [double]$_ })
    if (-not $vals.Count) {
        return [pscustomobject]@{ Count=0; Mean=$null; Median=$null; Min=$null; Max=$null; StdDev=$null; SpreadPercent=$null }
    }
    $mean = ($vals | Measure-Object -Average).Average
    $sorted = @($vals | Sort-Object)
    $median = 0.0
    $mid = [int][math]::Floor($sorted.Count / 2)
    if ($sorted.Count % 2 -eq 1) { $median = [double]$sorted[$mid] }
    else {
        if ($mid -eq 0) { $median = [double]$sorted[0] }
        else { $median = ([double]$sorted[$mid-1] + [double]$sorted[$mid]) / 2 }
    }
    $sumSq = 0.0
    foreach ($v in $vals) { $sumSq += [math]::Pow($v - $mean, 2) }
    $std = [math]::Sqrt($sumSq / $vals.Count)
    $spread = $null
    if ($mean -ne 0) { $spread = [math]::Round((($sorted[$sorted.Count-1] - $sorted[0]) / [math]::Abs($mean)) * 100, 1) }
    return [pscustomobject]@{
        Count=$vals.Count; Mean=[math]::Round($mean,2); Median=[math]::Round($median,2)
        Min=[math]::Round($sorted[0],2); Max=[math]::Round($sorted[$sorted.Count-1],2)
        StdDev=[math]::Round($std,2); SpreadPercent=$spread
    }
}

function Get-MetricSeries($Snapshots) {
    # Serie por metrica: solo valores medidos. Las no disponibles no se convierten en cero.
    $series = [ordered]@{}
    foreach ($snap in @($Snapshots)) {
        if (-not $snap -or -not $snap.Metrics) { continue }
        foreach ($e in (Get-PerfEntries $snap.Metrics)) {
            $m = $e.Value
            if (-not $m) { continue }
            if ([string]$m.Status -match 'no disponible|no compatible') { continue }
            if ($null -eq $m.Value) { continue }
            if (-not $series.Contains($e.Key)) { $series[$e.Key] = @() }
            $series[$e.Key] = @($series[$e.Key]) + @([double]$m.Value)
        }
    }
    return $series
}

function Get-AggregateMetrics($Snapshots) {
    $series = Get-MetricSeries $Snapshots
    $rows = @()
    foreach ($key in @($series.Keys)) {
        $label = $key
        if ($script:PerfLabels.ContainsKey($key)) { $label = $script:PerfLabels[$key] }
        $unit = ''
        foreach ($snap in @($Snapshots)) {
            if (-not $snap -or -not $snap.Metrics) { continue }
            foreach ($e in (Get-PerfEntries $snap.Metrics)) {
                if ($e.Key -eq $key -and $e.Value) { $unit = [string]$e.Value.Unit; break }
            }
            if ($unit) { break }
        }
        $better = 'lower'
        if ($script:PerfBetter.ContainsKey($key)) { $better = $script:PerfBetter[$key] }
        $rows += [pscustomobject]@{ Key=$key; Label=$label; Unit=$unit; Better=$better; Stats=(Get-PerfStats $series[$key]) }
    }
    return @($rows)
}

function Compare-MetricStats($BeforeRows, $AfterRows) {
    # Compara medianas. La tolerancia es el mayor de: umbral de la metrica, dispersion de las muestras
    # y 2% del valor inicial. Asi una sola muestra ruidosa no se convierte en conclusion.
    $rows = @()
    $improved = 0; $worsened = 0; $neutral = 0; $unclear = 0
    $map = @{}
    foreach ($r in @($AfterRows)) { $map[$r.Key] = $r }
    foreach ($b in @($BeforeRows)) {
        if (-not $map.ContainsKey($b.Key)) { continue }
        $a = $map[$b.Key]
        $bs = $b.Stats; $as = $a.Stats
        if ($null -eq $bs.Median -or $null -eq $as.Median) { continue }
        $threshold = 0.0
        if ($script:PerfThresholds.ContainsKey($b.Key)) { $threshold = [double]$script:PerfThresholds[$b.Key] }
        $noise = 0.0
        if ($null -ne $bs.StdDev) { $noise += [double]$bs.StdDev }
        if ($null -ne $as.StdDev) { $noise += [double]$as.StdDev }
        $relative = 0.0
        if ($bs.Median -ne 0) { $relative = [math]::Abs([double]$bs.Median) * 0.02 }
        $tolerance = $threshold
        if ($noise -gt $tolerance) { $tolerance = $noise }
        if ($relative -gt $tolerance) { $tolerance = $relative }
        $delta = [double]$as.Median - [double]$bs.Median
        $verdict = 'sin cambio'
        if ([math]::Abs($delta) -le $tolerance) { $verdict = 'no concluyente'; $unclear++ }
        elseif ($b.Better -eq 'none') { $verdict = 'sin cambio'; $neutral++ }
        elseif ($b.Better -eq 'higher') {
            if ($delta -gt 0) { $verdict = 'mejora'; $improved++ } else { $verdict = 'empeora'; $worsened++ }
        } else {
            if ($delta -lt 0) { $verdict = 'mejora'; $improved++ } else { $verdict = 'empeora'; $worsened++ }
        }
        $sign = ''
        if ($delta -gt 0) { $sign = '+' }
        $rows += [pscustomobject]@{
            Metrica=$b.Label
            Antes=([string]$bs.Median + ' (n=' + $bs.Count + ')')
            Ahora=([string]$as.Median + ' (n=' + $as.Count + ')')
            Cambio=($sign + [string]([math]::Round($delta,2)) + ' ' + $b.Unit)
            Tolerancia=[math]::Round($tolerance,2)
            Veredicto=$verdict
        }
    }
    $compared = $improved + $worsened + $neutral + $unclear
    $verdict = 'Resultado no concluyente'
    $reason = 'No hay metricas medibles en las dos tandas.'
    if ($compared -gt 0) {
        if ($worsened -gt 0) {
            $verdict = 'Empeoramiento medible'
            $reason = ($worsened.ToString() + ' metrica(s) empeoraron por encima del umbral y de su variabilidad. Revisa los ajustes aplicados y revierte el sospechoso desde el menu 10 o la opcion 29.')
        } elseif ($improved -ge 2) {
            $verdict = 'Mejora verificada'
            $reason = ($improved.ToString() + ' metricas mejoraron por encima del umbral y ninguna empeoro.')
        } elseif ($improved -eq 1) {
            $verdict = 'Resultado no concluyente'
            $reason = 'Solo una metrica mejoro; hace falta otra tanda o mas repeticiones.'
        } elseif ($unclear -gt 0) {
            $verdict = 'Resultado no concluyente'
            $reason = 'Las diferencias no superan la variabilidad de las muestras: repite la medicion con el equipo en reposo antes de concluir nada.'
        } else {
            $verdict = 'Sin cambios medibles'
            $reason = 'Ninguna metrica supero el umbral con la variabilidad observada.'
        }
    }
    return [pscustomobject]@{ Rows=@($rows); Verdict=$verdict; Reason=$reason; Improved=$improved; Worsened=$worsened; Unclear=$unclear }
}

function Get-MultiSampleSnapshot([int]$Samples = 3, [int]$SampleMs = 1000, [string]$Kind = 'Medicion multiple') {
    $count = $Samples
    if ($count -lt 1) { $count = 1 }
    if ($count -gt 10) { $count = 10 }
    $list = @()
    for ($i = 1; $i -le $count; $i++) {
        Write-Info ('Muestra ' + $i + ' de ' + $count + '...')
        $list += Get-RendimientoSnapshot -SampleMs $SampleMs -Kind ($Kind + ' ' + $i + '/' + $count)
    }
    $aggregate = @(Get-AggregateMetrics $list)
    $metrics = [ordered]@{}
    foreach ($row in $aggregate) {
        $value = $row.Stats.Median
        $status = 'medido'
        if ($null -eq $value) { $status = 'no disponible' }
        $metrics[$row.Key] = (New-PerfMetric $value $row.Unit $status $row.Better)
    }
    return [pscustomobject]@{
        Schema=2; Version=$script:Version; Time=(Get-Date -Format o); Kind=$Kind
        Computer=$env:COMPUTERNAME; Samples=$count; SampleSeconds=[math]::Round($SampleMs/1000,1)
        LogicalCpus=[int][Environment]::ProcessorCount
        Aggregate=$aggregate; Metrics=$metrics
        TopCpu=@($list[$list.Count-1].TopCpu); TopMemory=@($list[$list.Count-1].TopMemory)
        TemperatureSource=[string]$list[$list.Count-1].TemperatureSource
    }
}

function Get-JournalAdjustments {
    # Lista los ajustes registrados en los respaldos, del mas reciente al mas antiguo.
    $folder = Join-Path $script:DataRoot 'Backups'
    $rows = @()
    if (-not (Test-Path -LiteralPath $folder)) { return @() }
    $files = @(Get-ChildItem -LiteralPath $folder -Filter '*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
    $seen = @{}
    foreach ($file in $files) {
        $backup = $null
        try { $backup = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json } catch { continue }
        if (-not $backup) { continue }
        $created = ''
        if ($backup.PSObject.Properties['Created']) { $created = [string]$backup.Created }
        if ($backup.PSObject.Properties['Registry']) {
        foreach ($e in @($backup.Registry)) {
            if (-not $e -or -not $e.PSObject.Properties['Original']) { continue }
            $key = 'R|' + [string]$e.Original.Path + '|' + [string]$e.Original.Name
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $rows += [pscustomobject]@{
                Kind='Registro'; Id=[string]$e.Id; Time=$created
                Target=([string]$e.Original.Path + ' \ ' + [string]$e.Original.Name)
                NewValue=$e.DesiredValue; State=[string]$e.State; Backup=$file.FullName; Module=(Get-AdjustmentModule ([string]$e.Id))
            }
        }
        }
        if ($backup.PSObject.Properties['Extras']) {
            foreach ($e in @($backup.Extras.Registry)) {
                $key = 'R|' + [string]$e.Path + '|' + [string]$e.Name
                if ($seen.ContainsKey($key)) { continue }
                $seen[$key] = $true
                $rows += [pscustomobject]@{
                    Kind='Registro (extra)'; Id=[string]$e.Name; Time=$created
                    Target=([string]$e.Path + ' \ ' + [string]$e.Name)
                    NewValue=$null; State=[string]$e.State; Backup=$file.FullName; Module='Red o almacenamiento'
                }
            }
        }
        if ($backup.PSObject.Properties['Startup']) {
        foreach ($s in @($backup.Startup)) {
            if (-not $s) { continue }
            $key = 'S|' + [string]$s.Path + '|' + [string]$s.Name
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $rows += [pscustomobject]@{
                Kind='Inicio'; Id=[string]$s.Name; Time=$created
                Target=([string]$s.Path + ' \ ' + [string]$s.Name)
                NewValue='(desactivado)'; State=[string]$s.State; Backup=$file.FullName; Module='Inicio de Windows'
            }
        }
        }
        if ($backup.PSObject.Properties['Services']) {
            foreach ($s in @($backup.Services)) {
                $key = 'V|' + [string]$s.Name
                if ($seen.ContainsKey($key)) { continue }
                $seen[$key] = $true
                $rows += [pscustomobject]@{
                    Kind='Servicio'; Id=[string]$s.Name; Time=$created; Target=[string]$s.Name
                    NewValue='Disabled'; State=[string]$s.State; Backup=$file.FullName; Module='Servicios'
                }
            }
        }
    }
    return @($rows)
}

function Get-AdjustmentModule([string]$Id) {
    if ($Id -match '^(Animation|Transparency|TaskbarAnimations|VisualCustom|AeroPeek|SelectionAlpha|ListShadow|UserMask)$') { return 'Efectos visuales' }
    if ($Id -match '^(ExplorerAds|SilentApps|Tips|Suggestions|AdsId|Personalized|SuggestedToasts|SetupPrompts|SoftLanding|PaneSuggestions|Widget)') { return 'Microsoft extras' }
    if ($Id -match '^(BackgroundApps|Edge|DeliveryPeers)') { return 'Segundo plano' }
    if ($Id -match '^(GameMode|GameCapture|GameDVR)') { return 'Juegos' }
    if ($Id -match '^(Copilot|Recall|ClickToDo|Paint)') { return 'IA' }
    if ($Id -match '^Debloat') { return 'Windows limpio' }
    return 'Otro'
}

function Get-CorrelationRows($WorsenedRows, $Adjustments, [int]$MaxPerMetric = 5) {
    # Para cada metrica que empeoro, se listan los ajustes aplicados. Es correlacion, no causalidad.
    $rows = @()
    $list = @($Adjustments)
    foreach ($w in @($WorsenedRows)) {
        $candidates = @($list | Where-Object { $_.State -ne 'Reverted' })
        if (-not $candidates.Count) { $candidates = @($list) }
        $candidates = @($candidates | Select-Object -First $MaxPerMetric)
        if (-not $candidates.Count) {
            $rows += [pscustomobject]@{ Metrica=$w.Metrica; Ajuste='(sin ajustes registrados)'; Modulo=''; Conclusion='Sin datos para correlacionar' }
            continue
        }
        foreach ($c in $candidates) {
            $rows += [pscustomobject]@{
                Metrica=$w.Metrica; Ajuste=$c.Target; Modulo=$c.Module
                Conclusion='Correlacion: se aplico en la misma sesion; no demuestra que sea la causa'
            }
        }
    }
    return @($rows)
}

function Undo-Adjustment([string]$Id) {
    # Revierte un solo ajuste del respaldo mas reciente que lo contenga, verificando el resultado.
    if (-not $Id) { throw 'Indica el identificador del ajuste.' }
    $folder = Join-Path $script:DataRoot 'Backups'
    if (-not (Test-Path -LiteralPath $folder)) { throw 'No hay respaldos.' }
    $files = @(Get-ChildItem -LiteralPath $folder -Filter '*.json' | Sort-Object Name -Descending)
    foreach ($file in $files) {
        $backup = $null
        try { $backup = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json } catch { continue }
        if (-not $backup) { continue }
        if ($backup.UserSid -ne (Get-UserSid) -or $backup.Computer -ne $env:COMPUTERNAME) { continue }
        if ($backup.PSObject.Properties['Registry']) {
        foreach ($e in @($backup.Registry)) {
            if (-not $e -or -not $e.PSObject.Properties['Original']) { continue }
            if ([string]$e.Id -ne $Id) { continue }
            if ([string]$e.State -eq 'Reverted') { throw ('El ajuste ' + $Id + ' ya estaba revertido.') }
            Restore-Reg $e.Original
            $e.State='Reverted'; Save-Json $file.FullName $backup
            Write-Audit ('Ajuste revertido individualmente: ' + $Id)
            return ('revertido: ' + $Id)
        }
        }
        if ($backup.PSObject.Properties['Extras']) {
            foreach ($e in @($backup.Extras.Registry)) {
                if ([string]$e.Name -ne $Id) { continue }
                if ([string]$e.State -eq 'Reverted') { throw ('El ajuste ' + $Id + ' ya estaba revertido.') }
                Restore-ExtraReg $e
                $e.State='Reverted'; Save-Json $file.FullName $backup
                Write-Audit ('Ajuste extra revertido individualmente: ' + $Id)
                return ('revertido: ' + $Id)
            }
        }
        if ($backup.PSObject.Properties['Services']) {
            foreach ($s in @($backup.Services)) {
                if ([string]$s.Name -ne $Id) { continue }
                if ([string]$s.State -eq 'Reverted') { throw ('El servicio ' + $Id + ' ya estaba revertido.') }
                $mode = 'Manual'
                if ([string]$s.OriginalStart -eq 'Automatic') { $mode = 'Automatic' }
                elseif ([string]$s.OriginalStart -eq 'Disabled') { $mode = 'Disabled' }
                Set-Service -Name $s.Name -StartupType $mode -ErrorAction Stop
                if ($s.WasRunning) { Start-Service -Name $s.Name -ErrorAction SilentlyContinue }
                $s.State='Reverted'; Save-Json $file.FullName $backup
                return ('revertido servicio: ' + $Id)
            }
        }
    }
    throw ('No se encontro el ajuste ' + $Id + ' en los respaldos de este equipo y usuario.')
}

function Show-CorrelationReport($Comparison, $Adjustments) {
    Write-Info 'COMPARACION CON MEDICION MULTIPLE'
    if (@($Comparison.Rows).Count) { $Comparison.Rows | Format-Table -AutoSize | Out-Host }
    Write-Info ('Veredicto: ' + $Comparison.Verdict)
    Write-Host $Comparison.Reason
    $worsened = @($Comparison.Rows | Where-Object { $_.Veredicto -eq 'empeora' })
    if (-not $worsened.Count) { return @() }
    Write-Warn 'Metricas que empeoraron y ajustes aplicados en la misma epoca:'
    $rows = @(Get-CorrelationRows $worsened $Adjustments)
    if ($rows.Count) { $rows | Format-Table -AutoSize | Out-Host }
    Write-Host 'Esto es una CORRELACION, no una causa demostrada: puede haber carga de fondo, calor o actualizaciones.' -ForegroundColor DarkGray
    Write-Host 'Repite la medicion con el equipo en reposo antes de revertir. Si coincide, revierte el ajuste concreto.' -ForegroundColor DarkGray
    return @($rows)
}

function Invoke-CorrelacionMode {
    Write-Info 'CORRELACION, BENCHMARK Y REVERSION SELECTIVA'
    Write-Host '1 - Medir ahora 3 veces y comparar con la linea base de la opcion 16'
    Write-Host '2 - Ver los ajustes registrados y revertir uno concreto'
    Write-Host '0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '2') {
        $rows = @(Get-JournalAdjustments)
        if (-not $rows.Count) { Write-Info 'No hay ajustes registrados en los respaldos.'; return $null }
        $rows | Select-Object Kind,Id,Module,State,Time | Format-Table -AutoSize | Out-Host
        $id = Read-Host 'Identificador del ajuste a revertir (Enter cancela)'
        if ([string]::IsNullOrWhiteSpace($id)) { return $null }
        $confirm = Confirm-Word ('Se restaurara el valor original de ' + $id + '. No necesita punto de restauracion.') 'REVERTIR'
        if (-not $confirm) { return $null }
        $result = Undo-Adjustment $id.Trim()
        Write-Info $result
        return $result
    }
    if ($choice -ne '1') { return $null }
    $before = Get-RendimientoBaseline
    if (-not $before) { Write-Warn 'No hay linea base. Crea una con la opcion 16 antes de optimizar.'; return $null }
    $snapshot = Get-MultiSampleSnapshot -Samples 3 -SampleMs 1000 -Kind 'Medicion multiple'
    [void](Save-Rendimiento $snapshot)
    $beforeRows = @(Get-AggregateMetrics @($before))
    $comparison = Compare-MetricStats $beforeRows @($snapshot.Aggregate)
    $adjustments = @(Get-JournalAdjustments)
    $rows = @(Show-CorrelationReport $comparison $adjustments)
    return [pscustomobject]@{ Comparison=$comparison; Correlation=$rows; Adjustments=$adjustments }
}

function Invoke-BenchmarkMode {
    Write-Info 'BENCHMARK DE MEDICION REAL (varias muestras)'
    Write-Host 'Se mide CPU, RAM, disco, GPU, arranque y temperatura con lo que expone Windows.'
    Write-Host 'No se ejecutan benchmarks sinteticos ni se fuerzan cargas: eso no lo puede hacer PulsoPC sin herramientas externas.'
    $answer = Read-Host 'Numero de muestras (3 por defecto, maximo 10)'
    $samples = 3
    if (-not [string]::IsNullOrWhiteSpace($answer)) {
        $n = 0
        if ([int]::TryParse($answer.Trim(), [ref]$n) -and $n -ge 1 -and $n -le 10) { $samples = $n }
    }
    $snapshot = Get-MultiSampleSnapshot -Samples $samples -SampleMs 1000 -Kind 'Benchmark'
    $snapshot.Aggregate | ForEach-Object { [pscustomobject]@{ Metrica=$_.Label; Mediana=$_.Stats.Median; Media=$_.Stats.Mean; Min=$_.Stats.Min; Max=$_.Stats.Max; Desviacion=$_.Stats.StdDev; Variabilidad=($_.Stats.SpreadPercent -as [string]) + '%'; Unidad=$_.Unit } } | Format-Table -AutoSize | Out-Host
    $file = Save-Rendimiento $snapshot
    Write-Info ('Medicion guardada: ' + $file)
    if (Confirm-Word 'Guardar tambien como LINEA BASE?' 'BASE') {
        [void](Save-Rendimiento $snapshot -Baseline)
        Write-Info 'Linea base actualizada.'
    }
    Write-Host 'FPS y frametime: no disponibles sin una herramienta compatible; no se inventan.' -ForegroundColor DarkGray
    return $snapshot
}
