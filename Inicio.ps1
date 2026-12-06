# PulsoPC 3.3 - Modulo de inicio: registro Run/RunOnce, tareas de inicio, servicios automaticos y residentes.
# Clasifica cada elemento y solo permite desactivar lo marcado como PRESCINDIBLE, con diario y deshacer.
# Lo DESCONOCIDO nunca se toca. Los servicios solo se analizan; no se deshabilitan desde aqui.

$script:StartupRules = @(
    @{ Class='ESENCIAL'; Pattern='SecurityHealth|MsMpEng|WinDefend|RtkAudUService|Realtek|SynTP|Synaptics|nvlddmkm|NvContainer|AMDRSServ|atiesrxx|igfx|Intel\(R\) Management|Chipset|Windows\\System32'; Reason='Seguridad, audio, entrada o controlador de hardware.'; Consequences='Podrias perder seguridad, audio, touchpad o aceleracion grafica.' },
    @{ Class='PRESCINDIBLE'; Pattern='jusched|Java.*Update|SunJavaUpdate|Adobe ARM|AdobeGC|RealPlayer|WildTangent|Ask\.com|HP.*Participation|HPCustParticipation|BingWallpaper|Cortana'; Reason='Actualizador o promocion de un programa que no necesita arrancar con Windows.'; Consequences='Ninguna funcional: se actualiza al abrir el programa.' },
    @{ Class='RECOMENDADO'; Pattern='OneDrive|ArmouryCrate|MyASUS|Lenovo Vantage|Dell|HP Support|NVIDIA App|GeForce|Radeon Software|Logi|Logitech|Razer|Corsair|Update'; Reason='Mantiene el sistema, los drivers o la copia en la nube al dia.'; Consequences='Perderias actualizaciones o sincronizacion automatica.' },
    @{ Class='OPCIONAL'; Pattern='Steam|EpicGames|GalaxyClient|Battle\.net|Discord|Spotify|Teams|Slack|Zoom|Dropbox|GoogleDrive|Origin|Ubisoft|EA app|Telegram'; Reason='Aplicacion de uso voluntario; solo molesta si no la usas al arrancar.'; Consequences='Se abrira a mano cuando la necesites; no pierdes datos.' }
)


function Get-StartupClass([string]$Name, [string]$Command) {
    $text = ([string]$Name + ' ' + [string]$Command).Trim()
    foreach ($rule in $script:StartupRules) {
        if ($text -match $rule.Pattern) {
            return [pscustomobject]@{ Class=$rule.Class; Reason=$rule.Reason; Consequences=$rule.Consequences }
        }
    }
    return [pscustomobject]@{ Class='DESCONOCIDO'; Reason='PulsoPC no reconoce este programa; puede ser necesario.'; Consequences='No se puede garantizar que sea prescindible: no se desactiva.' }
}

function Get-StartupManufacturer([string]$Command) {
    try {
        $exe = ([string]$Command).Trim()
        if (-not $exe) { return '' }
        if ($exe.StartsWith('"')) { $exe = $exe.Substring(1).Split('"')[0] }
        elseif ($exe -match '^(.+?\.exe)') { $exe = $matches[1] }
        else { $exe = ($exe -split ' ')[0] }
        if ($exe -and (Test-Path -LiteralPath $exe)) {
            return [string](Get-Item -LiteralPath $exe).VersionInfo.CompanyName
        }
    } catch { }
    return ''
}

function New-StartupItem([string]$Name, [string]$Command, [string]$Source, [string]$Scope, [string]$KeyPath) {
    $cls = Get-StartupClass $Name $Command
    return [pscustomobject]@{
        Name=$Name; Command=$Command; Source=$Source; Scope=$Scope; KeyPath=$KeyPath
        Class=$cls.Class; Reason=$cls.Reason; Consequences=$cls.Consequences
        Manufacturer=(Get-StartupManufacturer $Command)
        Revert=$(if ($Source -eq 'Registro') { 'menu 10 restaura el valor original' } elseif ($Source -eq 'Tarea programada') { 'menu 10 vuelve a habilitar la tarea' } else { 'No se modifica' })
    }
}

function Get-StartupItems {
    $items = @()
    $runKeys = @(
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Scope='Todos los usuarios' },
        @{ Path='HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Scope='Todos los usuarios (32 bits)' },
        @{ Path='HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Scope='Usuario actual' },
        @{ Path='HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'; Scope='Usuario actual (una vez)' }
    )
    foreach ($k in $runKeys) {
        if (-not (Test-Path -LiteralPath $k.Path)) { continue }
        try {
            $props = Get-ItemProperty -LiteralPath $k.Path -ErrorAction Stop
            foreach ($p in $props.PSObject.Properties) {
                if ($p.Name -match '^PS') { continue }
                $items += New-StartupItem $p.Name ([string]$p.Value) 'Registro' $k.Scope $k.Path
            }
        } catch { Write-Audit ('Clave de inicio no legible (' + $k.Path + '): ' + $_.Exception.Message) }
    }
    try {
        foreach ($t in @(Get-ScheduledTask -ErrorAction SilentlyContinue)) {
            $types = @()
            foreach ($tr in @($t.Triggers)) { if ($tr -and $tr.CimClass) { $types += [string]$tr.CimClass.CimClassName } }
            if (-not ($types -match 'LogonTrigger|BootTrigger')) { continue }
            $items += New-StartupItem ([string]$t.TaskName) ([string]$t.TaskPath) 'Tarea programada' ('Estado: ' + [string]$t.State) ''
        }
    } catch { Write-Audit ('Tareas de inicio no consultables: ' + $_.Exception.Message) }
    try {
        foreach ($s in @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.StartType -eq 'Automatic' })) {
            $items += New-StartupItem ([string]$s.Name) ([string]$s.DisplayName) 'Servicio automatico' ('Estado: ' + [string]$s.Status) ''
        }
    } catch { Write-Audit ('Servicios automaticos no consultables: ' + $_.Exception.Message) }
    return @($items)
}

function Get-StartupSummary($Items) {
    $list = @($Items | Where-Object { $null -ne $_ })
    $essential = @($list | Where-Object { $_.Class -eq 'ESENCIAL' }).Count
    $recommended = @($list | Where-Object { $_.Class -eq 'RECOMENDADO' }).Count
    $optional = @($list | Where-Object { $_.Class -eq 'OPCIONAL' }).Count
    $disposable = @($list | Where-Object { $_.Class -eq 'PRESCINDIBLE' }).Count
    $unknown = @($list | Where-Object { $_.Class -eq 'DESCONOCIDO' }).Count
    return [pscustomobject]@{ Total=$list.Count; Essential=$essential; Recommended=$recommended; Optional=$optional; Disposable=$disposable; Unknown=$unknown }
}

function Show-StartupAnalysis($Items) {
    $list = @($Items | Where-Object { $null -ne $_ })
    Write-Info 'INICIO DE WINDOWS (analisis)'
    $s = Get-StartupSummary $list
    Write-Host ('Elementos: {0} | esenciales {1} | recomendados {2} | opcionales {3} | prescindibles {4} | desconocidos {5}' -f $s.Total, $s.Essential, $s.Recommended, $s.Optional, $s.Disposable, $s.Unknown)
    Write-Host ''
    $order = @('ESENCIAL','RECOMENDADO','OPCIONAL','PRESCINDIBLE','DESCONOCIDO')
    $index = 0
    foreach ($cls in $order) {
        $group = @($list | Where-Object { $_.Class -eq $cls })
        if (-not $group.Count) { continue }
        Write-Host ('== ' + $cls + ' (' + $group.Count + ')') -ForegroundColor Cyan
        foreach ($item in $group) {
            $index++
            $color = 'Gray'
            if ($cls -eq 'ESENCIAL') { $color = 'Green' }
            elseif ($cls -eq 'PRESCINDIBLE') { $color = 'Yellow' }
            elseif ($cls -eq 'DESCONOCIDO') { $color = 'DarkYellow' }
            Write-Host ('  {0,2}. [{1}] {2} - {3}' -f $index, $item.Source, $item.Name, $item.Scope) -ForegroundColor $color
            if ($item.Command) { Write-Host ('      ' + $item.Command) -ForegroundColor DarkGray }
            if ($item.Manufacturer) { Write-Host ('      Fabricante: ' + $item.Manufacturer) -ForegroundColor DarkGray }
            Write-Host ('      Motivo: ' + $item.Reason) -ForegroundColor DarkGray
            Write-Host ('      Si lo desactivas: ' + $item.Consequences) -ForegroundColor DarkGray
            Write-Host ('      Reversion: ' + $item.Revert) -ForegroundColor DarkGray
        }
    }
    Write-Host ''
    Write-Host 'El impacto real en el arranque solo se puede medir con herramientas como Autoruns; PulsoPC no lo estima.' -ForegroundColor DarkGray
    Write-Warn 'Solo se pueden desactivar elementos PRESCINDIBLES del registro o tareas. Servicios y desconocidos: solo analisis.'
    return $list
}

function Enable-StartupJournal {
    if (-not $script:Session) { return }
    if (-not $script:Session.PSObject.Properties['Startup']) {
        Add-Member -InputObject $script:Session -NotePropertyName Startup -NotePropertyValue @()
    }
}

function Disable-StartupItem($Item) {
    Assert-Protection
    if ($Item.Class -ne 'PRESCINDIBLE') { throw ('Solo se desactivan elementos PRESCINDIBLES; ' + $Item.Name + ' es ' + $Item.Class + '.') }
    if ($Item.Source -eq 'Registro') {
        Enable-StartupJournal
        $state = Get-ItemProperty -LiteralPath $Item.KeyPath -ErrorAction Stop
        if (-not $state.PSObject.Properties[$Item.Name]) { throw ('El valor ' + $Item.Name + ' ya no existe.') }
        $original = [string]$state.($Item.Name)
        if (-not @($script:Session.Startup | Where-Object { $_.Path -eq $Item.KeyPath -and $_.Name -eq $Item.Name }).Count) {
            $entry = [pscustomobject]@{ Path=$Item.KeyPath; Name=$Item.Name; OriginalValue=$original; State='Pending' }
            $script:Session.Startup = @($script:Session.Startup) + @($entry); Save-Session
        }
        Remove-ItemProperty -LiteralPath $Item.KeyPath -Name $Item.Name
        $after = Get-ItemProperty -LiteralPath $Item.KeyPath -ErrorAction Stop
        if ($after.PSObject.Properties[$Item.Name]) { throw ('Windows no quito ' + $Item.Name + '.') }
        foreach ($e in @($script:Session.Startup | Where-Object { $_.Path -eq $Item.KeyPath -and $_.Name -eq $Item.Name })) { $e.State='Applied' }
        Save-Session
        return ('desactivado en el registro: ' + $Item.Name)
    }
    if ($Item.Source -eq 'Tarea programada') {
        Enable-DebloatJournal
        $task = Get-ScheduledTask -TaskPath $Item.Command -TaskName $Item.Name -ErrorAction Stop
        if (-not @($script:Session.Tasks | Where-Object { $_.Path -eq $Item.Command -and $_.Name -eq $Item.Name }).Count) {
            $folder = Join-Path $script:DataRoot 'Tareas'
            if (-not (Test-Path -LiteralPath $folder)) { [void](New-Item -ItemType Directory -Path $folder -Force) }
            $safe = (($Item.Command + $Item.Name) -replace '[^A-Za-z0-9\.\-]','_')
            $xml = Join-Path $folder ($safe + '.xml')
            try { [IO.File]::WriteAllText($xml, (Export-ScheduledTask -TaskPath $Item.Command -TaskName $Item.Name), (New-Object Text.UTF8Encoding($false))) }
            catch { $xml = '' }
            $entry = [pscustomobject]@{ Path=$Item.Command; Name=$Item.Name; OriginalState=[string]$task.State; Export=$xml; State='Pending' }
            $script:Session.Tasks = @($script:Session.Tasks) + @($entry); Save-Session
        }
        [void](Disable-ScheduledTask -TaskPath $Item.Command -TaskName $Item.Name -ErrorAction Stop)
        $now = [string](Get-ScheduledTask -TaskPath $Item.Command -TaskName $Item.Name -ErrorAction Stop).State
        if ($now -ne 'Disabled') { throw ('La tarea quedo en estado ' + $now + '.') }
        foreach ($e in @($script:Session.Tasks | Where-Object { $_.Path -eq $Item.Command -and $_.Name -eq $Item.Name })) { $e.State='Applied' }
        Save-Session
        return ('tarea deshabilitada: ' + $Item.Name)
    }
    throw 'Este tipo de elemento solo se analiza; no se desactiva desde aqui.'
}

function Undo-Startup($Backup, [string]$File) {
    $errors = 0
    if (-not $Backup.PSObject.Properties['Startup']) { return 0 }
    foreach ($s in @($Backup.Startup)) {
        if ($s.State -eq 'Reverted') { continue }
        try {
            if (-not (Test-Path -LiteralPath $s.Path)) { [void](New-Item -Path $s.Path -Force) }
            [void](New-ItemProperty -LiteralPath $s.Path -Name $s.Name -PropertyType String -Value $s.OriginalValue -Force)
            $now = Get-ItemProperty -LiteralPath $s.Path -ErrorAction Stop
            if (-not $now.PSObject.Properties[$s.Name]) { throw 'No se pudo recrear el valor.' }
            $s.State='Reverted'; Save-Json $File $Backup
            Write-Info ('OK: inicio restaurado ' + $s.Name)
        } catch { $errors++; Write-Warn ('Inicio ' + $s.Name + ': ' + $_.Exception.Message) }
    }
    return $errors
}

function Save-StartupReport($Items) {
    $file = Join-Path $script:DataRoot ('INICIO-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
    Save-Json $file ([pscustomobject]@{ Schema=1; Time=(Get-Date -Format o); Computer=$env:COMPUTERNAME; Items=@($Items); Summary=(Get-StartupSummary $Items) })
    return $file
}

function Invoke-StartupMode {
    Write-Info 'ANALISIS DEL INICIO DE WINDOWS (solo lectura salvo lo que confirmes)'
    $items = Get-StartupItems
    [void](Show-StartupAnalysis $items)
    Write-Info ('Analisis guardado: ' + (Save-StartupReport $items))
    [void](Show-Recommendations (Get-DiagnosticDecisions -Startup $items))
    $disposable = @($items | Where-Object { $_.Class -eq 'PRESCINDIBLE' })
    if (-not $disposable.Count) { Write-Host 'No hay elementos prescindibles que desactivar.'; return }
    if (-not (Confirm-Word 'Quieres desactivar elementos PRESCINDIBLES? Se guarda el original y se revierte desde el menu 10.' 'REVISAR')) { return }
    for ($i=0; $i -lt $disposable.Count; $i++) { Write-Host ('{0,2} - {1} ({2})' -f ($i+1), $disposable[$i].Name, $disposable[$i].Source) }
    $answer = Read-Host 'Numeros separados por coma, TODOS o Enter para cancelar'
    if ([string]::IsNullOrWhiteSpace($answer)) { return }
    $selected = @()
    if ($answer -ceq 'TODOS') { $selected = $disposable }
    else {
        foreach ($part in ($answer -split ',')) {
            $n = 0
            if (-not [int]::TryParse($part.Trim(), [ref]$n) -or $n -lt 1 -or $n -gt $disposable.Count) { throw 'Seleccion invalida; no se ha desactivado nada.' }
            $selected += $disposable[$n-1]
        }
    }
    if (-not (Confirm-Word 'Desactivar los elementos seleccionados? Todo se puede revertir desde el menu 10.' 'DESACTIVAR')) { return }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    $done = @(); $failed = @()
    foreach ($item in @($selected | Sort-Object Name -Unique)) {
        try { $done += (Disable-StartupItem $item) } catch { $failed += ($item.Name + ': ' + $_.Exception.Message) }
    }
    if ($done.Count) { Write-Info ('Desactivados: ' + ($done -join '; ')) }
    if ($failed.Count) { Write-Warn ('No desactivados: ' + ($failed -join '; ')) }
    [void](Save-IntegratedReport)
    return $done
}
