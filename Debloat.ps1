# PulsoPC 3.2 - Modulo Windows limpio (debloat): notificaciones, sugerencias, anuncios,
# inicio, busqueda web y tareas de telemetria. Todo reversible desde el menu 10.
# No desactiva notificaciones criticas de seguridad, Defender, Update, Store ni firewall.

$script:DebloatSettings = @{
    DebloatAppTips      = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-353694Enabled'; Kind='DWord'; Value=0; Reason='Sugerencias de aplicaciones en el sistema' }
    DebloatSettingsTips = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338393Enabled'; Kind='DWord'; Value=0; Reason='Sugerencias dentro de Configuracion' }
    DebloatLockFacts    = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='SubscribedContent-338387Enabled'; Kind='DWord'; Value=0; Reason='Datos curiosos de Windows Spotlight en la pantalla de bloqueo' }
    DebloatLockOverlay  = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name='RotatingLockScreenOverlayEnabled'; Kind='DWord'; Value=0; Reason='Texto y enlaces superpuestos en la pantalla de bloqueo' }
    DebloatStartRecommendations = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='Start_IrisRecommendations'; Kind='DWord'; Value=0; Reason='Recomendaciones del menu Inicio (Windows 11)' }
    DebloatStartAccount = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='Start_AccountNotifications'; Kind='DWord'; Value=0; Reason='Avisos de cuenta en el menu Inicio' }
    DebloatTaskbarChat  = @{ Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name='TaskbarMn'; Kind='DWord'; Value=0; Reason='Boton de chat/Teams en la barra de tareas (oculta el acceso, no desinstala Teams)' }
    DebloatSearchWeb    = @{ Path='HKCU:\Software\Policies\Microsoft\Windows\Explorer'; Name='DisableSearchBoxSuggestions'; Kind='DWord'; Value=1; Reason='Sugerencias y resultados web en la busqueda del menu Inicio; la busqueda local sigue funcionando' }
    DebloatActivityFeed = @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name='EnableActivityFeed'; Kind='DWord'; Value=0; Reason='Historial de actividad' }
    DebloatPublishActivities = @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name='PublishUserActivities'; Kind='DWord'; Value=0; Reason='Publicar actividades en el historial' }
    DebloatUploadActivities = @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name='UploadUserActivities'; Kind='DWord'; Value=0; Reason='Subir actividades a la nube' }
}
foreach ($id in $script:DebloatSettings.Keys) {
    if (-not $script:Settings.ContainsKey($id)) { $script:Settings[$id] = $script:DebloatSettings[$id] }
}
$script:DebloatIds = @('DebloatAppTips','DebloatSettingsTips','DebloatLockFacts','DebloatLockOverlay','DebloatStartRecommendations','DebloatStartAccount','DebloatTaskbarChat','DebloatSearchWeb','DebloatActivityFeed','DebloatPublishActivities','DebloatUploadActivities')

# Solo tareas de telemetria, feedback y diagnosticos. Nunca actualizaciones, Store ni seguridad.
function Get-DebloatTaskList {
    return @(
        @{ Path='\Microsoft\Windows\Application Experience\'; Name='ProgramDataUpdater'; Text='Telemetria de compatibilidad de programas' },
        @{ Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='Consolidator'; Text='Programa de mejora de la experiencia (Consolidator)' },
        @{ Path='\Microsoft\Windows\Customer Experience Improvement Program\'; Name='UsbCeip'; Text='Programa de mejora de la experiencia (USB)' },
        @{ Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClient'; Text='Recopilacion de opiniones (DmClient)' },
        @{ Path='\Microsoft\Windows\Feedback\Siuf\'; Name='DmClientOnScenarioDownload'; Text='Descarga de escenarios de opiniones' },
        @{ Path='\Microsoft\Windows\DiskDiagnostic\'; Name='Microsoft-Windows-DiskDiagnosticDataCollector'; Text='Recopilacion de diagnosticos de disco' }
    )
}

function Enable-DebloatJournal {
    if (-not $script:Session) { return }
    if (-not $script:Session.PSObject.Properties['Tasks']) {
        Add-Member -InputObject $script:Session -NotePropertyName Tasks -NotePropertyValue @()
    }
}

function Invoke-DebloatTasks {
    Assert-Protection
    Enable-DebloatJournal
    $folder = Join-Path $script:DataRoot 'Tareas'
    if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }
    $done = @(); $failed = @(); $absent = @()
    foreach ($t in @(Get-DebloatTaskList)) {
        Assert-Protection
        $task = $null
        try { $task = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop } catch { $absent += $t.Name; continue }
        if (-not @($script:Session.Tasks | Where-Object { $_.Path -eq $t.Path -and $_.Name -eq $t.Name }).Count) {
            $safe = (($t.Path + $t.Name) -replace '[^A-Za-z0-9\.\-]','_')
            $xml = Join-Path $folder ($safe + '.xml')
            try { [IO.File]::WriteAllText($xml, (Export-ScheduledTask -TaskPath $t.Path -TaskName $t.Name), (New-Object Text.UTF8Encoding($false))) }
            catch { $xml = ''; Write-Audit ('No se pudo exportar la tarea ' + $t.Name + ': ' + $_.Exception.Message) }
            $entry = [pscustomobject]@{ Path=$t.Path; Name=$t.Name; OriginalState=[string]$task.State; Export=$xml; State='Pending' }
            $script:Session.Tasks = @($script:Session.Tasks) + @($entry); Save-Session
        }
        try {
            [void](Disable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop)
            $now = [string](Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop).State
            if ($now -ne 'Disabled') { throw ('quedo en estado ' + $now) }
            foreach ($e in @($script:Session.Tasks | Where-Object { $_.Path -eq $t.Path -and $_.Name -eq $t.Name })) { $e.State='Applied' }
            Save-Session
            $done += $t.Name
            Write-Host ('  OK: tarea ' + $t.Name) -ForegroundColor Green
        } catch {
            $failed += ($t.Name + ': ' + $_.Exception.Message)
            Write-Audit ('Tarea no deshabilitada: ' + $t.Name + '; ' + $_.Exception.Message)
        }
    }
    $detail = 'Tareas deshabilitadas: ' + $(if ($done.Count) { $done -join ', ' } else { 'ninguna' }) + '.'
    if ($absent.Count) { $detail += ' No existen en este equipo: ' + ($absent -join ', ') + '.' }
    if ($failed.Count) { $detail += ' No aplicadas: ' + ($failed -join '; ') + '.' }
    return $detail
}

function Undo-DebloatTasks($Backup,[string]$File) {
    $errors = 0
    if (-not $Backup.PSObject.Properties['Tasks']) { return 0 }
    foreach ($t in @($Backup.Tasks)) {
        if ($t.State -eq 'Reverted') { continue }
        try {
            if ([string]$t.OriginalState -eq 'Disabled') { [void](Disable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop) }
            else { [void](Enable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop) }
            $now = [string](Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop).State
            if ($t.OriginalState -ne 'Disabled' -and $now -eq 'Disabled') { throw 'La tarea sigue deshabilitada.' }
            $t.State='Reverted'; Save-Json $File $Backup
            Write-Info ('OK: tarea ' + $t.Name)
        } catch { $errors++; Write-Warn ('Tarea ' + $t.Name + ': ' + $_.Exception.Message) }
    }
    return $errors
}

function Get-DebloatVerification {
    Assert-Protection
    $rows = @()
    foreach ($name in @('WinDefend','mpssvc','wuauserv')) {
        try {
            $s = Get-Service -Name $name -ErrorAction Stop
            $rows += [pscustomobject]@{ Check=('Servicio ' + $name); State=[string]$s.Status }
        } catch { $rows += [pscustomobject]@{ Check=('Servicio ' + $name); State='no consultable' } }
    }
    try {
        $store = @(Get-AppxPackage -Name 'Microsoft.WindowsStore' -ErrorAction Stop).Count -gt 0
        $rows += [pscustomobject]@{ Check='Microsoft Store'; State=$(if ($store) { 'presente' } else { 'no presente' }) }
    } catch { $rows += [pscustomobject]@{ Check='Microsoft Store'; State='no consultable' } }
    $toast = ''
    try {
        $key = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications' -ErrorAction Stop
        if ($key.PSObject.Properties['ToastEnabled']) { $toast = [string]$key.ToastEnabled }
    } catch { }
    $rows += [pscustomobject]@{ Check='Notificaciones generales (ToastEnabled)'; State=$(if ($toast) { 'sin cambios (' + $toast + ')' } else { 'sin cambios' }) }
    return @($rows)
}

function Write-DebloatReport {
    if (-not $script:Session) { return $null }
    $file = Join-Path $script:DataRoot 'WINDOWS_DEBLOAT_REPORT.txt'
    $lines = @()
    $lines += 'PULSOPC - INFORME DE WINDOWS LIMPIO (DEBLOAT)'
    $lines += ('Generado: ' + (Get-Date -Format o))
    $lines += ('Equipo: ' + $env:COMPUTERNAME + ' | Usuario SID: ' + (Get-SessionSidSafe))
    $lines += ('Respaldo: ' + $script:Session.Id + ' (' + $script:Session.RestoreDescription + ')')
    $lines += ''
    $lines += '== AJUSTES DE REGISTRO (valor original -> valor nuevo) =='
    foreach ($entry in @($script:Session.Registry)) {
        if ($script:DebloatIds -notcontains $entry.Id) { continue }
        $orig = 'no existia'
        if ($entry.Original.Existed) { $orig = ([string]$entry.Original.Kind + ' = ' + (ConvertTo-Json -InputObject $entry.Original.Value -Compress)) }
        $reason = ''
        if ($script:Settings[$entry.Id] -and $script:Settings[$entry.Id].Reason) { $reason = [string]$script:Settings[$entry.Id].Reason }
        $lines += ('- ' + $entry.Id + ': ' + $entry.Original.Path + ' \ ' + $entry.Original.Name)
        $lines += ('  Original: ' + $orig)
        $lines += ('  Nuevo:    ' + [string]$entry.DesiredKind + ' = ' + (ConvertTo-Json -InputObject $entry.DesiredValue -Compress))
        $lines += ('  Motivo:   ' + $reason)
        $lines += ('  Estado:   ' + $entry.State)
        $lines += '  Reversion: menu 10 (restaura el valor original guardado).'
    }
    $lines += ''
    $lines += '== TAREAS PROGRAMADAS =='
    $tasks = @()
    if ($script:Session.PSObject.Properties['Tasks']) { $tasks = @($script:Session.Tasks) }
    if (-not $tasks.Count) { $lines += '- Ninguna tarea modificada.' }
    foreach ($t in $tasks) {
        $lines += ('- ' + $t.Path + $t.Name)
        $lines += ('  Estado original: ' + $t.OriginalState + ' | Estado aplicado: ' + $t.State)
        $lines += ('  Copia XML: ' + $(if ($t.Export) { $t.Export } else { 'no disponible (Export-ScheduledTask fallo)' }))
        $lines += '  Reversion: menu 10 vuelve a dejarla como estaba.'
    }
    $lines += ''
    $lines += '== APLICACIONES QUITADAS =='
    if (-not @($script:Session.RemovedApps).Count) { $lines += '- Ninguna aplicacion desinstalada en esta sesion.' }
    foreach ($a in @($script:Session.RemovedApps)) { $lines += ('- ' + $a.Name + ' (' + $a.State + '). Reversion: Microsoft Store o reinstalacion manual; el deshacer no reinstala apps.') }
    $lines += ''
    $lines += '== COMPROBACIONES POSTERIORES =='
    foreach ($r in @(Get-DebloatVerification)) { $lines += ('- ' + $r.Check + ': ' + $r.State) }
    $lines += ''
    $lines += 'Notas:'
    $lines += '- Las notificaciones generales NO se desactivan: las alertas de seguridad, Defender, firewall y Windows Update siguen avisando.'
    $lines += '- Defender, Firewall, Windows Update, UAC, Microsoft Store, RPC, Plug and Play y drivers no se tocan.'
    $lines += '- Ocultar un icono de la barra de tareas no desinstala la aplicacion: se indica en cada caso.'
    $lines += '- Un punto de restauracion no recupera aplicaciones desinstaladas ni archivos borrados.'
    [IO.File]::WriteAllLines($file, [string[]]$lines, (New-Object Text.UTF8Encoding($false)))
    Write-Info ('Informe de debloat: ' + $file)
    return $file
}

function Get-SessionSidSafe {
    try { return (Get-UserSid) } catch { return 'no consultable' }
}

function Invoke-DebloatWindows {
    Assert-Protection
    Enable-DebloatJournal
    $done = 0; $failed = @()
    foreach ($id in $script:DebloatIds) {
        Assert-Protection
        try { Set-SavedSetting $id; $done++ }
        catch { $failed += ($id + ': ' + $_.Exception.Message) }
    }
    $taskDetail = ''
    try { $taskDetail = Invoke-DebloatTasks } catch { $failed += ('tareas: ' + $_.Exception.Message) }
    $report = Write-DebloatReport
    $detail = ('Ajustes aplicados y verificados: ' + $done + '. ' + $taskDetail)
    if ($failed.Count) { $detail += ' No aplicados: ' + ($failed -join '; ') + '.' }
    $detail += ' Las notificaciones criticas y Defender/Update/Store siguen activos.'
    return $detail
}

function Invoke-DebloatMode {
    Write-Info 'WINDOWS LIMPIO: sugerencias, anuncios, historial de actividad, busqueda web y tareas de telemetria.'
    Write-Host 'No se tocan: notificaciones de seguridad, Defender, Firewall, Windows Update, UAC ni Microsoft Store.'
    Write-Host 'Se oculta el boton de chat; no se desinstala Teams. Se exportan las tareas antes de deshabilitarlas.'
    if (-not (Confirm-Word 'Aplicar el modulo Windows limpio con respaldo previo y deshacer desde el menu 10?' 'APLICAR')) { return }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    Invoke-PlanStep 'Windows limpio: notificaciones, sugerencias y tareas' { Invoke-DebloatWindows }
    [void](Save-IntegratedReport)
}
