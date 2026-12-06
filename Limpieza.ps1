# PulsoPC 4.0 - Limpieza profunda inteligente y funciones de Windows sin usar.
# Toda limpieza enseña ruta, tamano, propietario, riesgo y si es recuperable antes de borrar.
# No borra datos personales, no vacia la papelera sin confirmacion y no usa limpiadores del registro.

function Get-DeepCleanupTargets {
    $targets = @()
    $add = {
        param($Name, $Root, $Days, $Pattern, $Owner, $Risk, $Recoverable, $Apps)
        if ($Root -and (Test-Path -LiteralPath $Root)) {
            $script:CleanupTargets40 += [pscustomobject]@{
                Name=$Name; Root=$Root; Days=$Days; Pattern=$Pattern; Owner=$Owner
                Risk=$Risk; Recoverable=$Recoverable; RequiresClosed=$Apps; Kind='Cache'
            }
        }
    }
    $script:CleanupTargets40 = @()
    & $add 'Temporales del usuario' (Join-Path $env:LOCALAPPDATA 'Temp') 3 '*' 'Windows / tus programas' 'Bajo: archivos temporales' 'No recuperable' @()
    & $add 'Temporales de Windows' (Join-Path $env:SystemRoot 'Temp') 7 '*' 'Windows' 'Bajo: archivos temporales del sistema' 'No recuperable' @()
    & $add 'Cache de sombreadores DirectX' (Join-Path $env:LOCALAPPDATA 'D3DSCache') 7 '*' 'Controlador grafico' 'Bajo: se regenera' 'Se regenera solo' @()
    & $add 'Sombreadores NVIDIA DX' (Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache') 7 '*' 'NVIDIA' 'Bajo: se regenera' 'Se regenera solo' @()
    & $add 'Sombreadores NVIDIA GL' (Join-Path $env:LOCALAPPDATA 'NVIDIA\GLCache') 7 '*' 'NVIDIA' 'Bajo: se regenera' 'Se regenera solo' @()
    & $add 'Sombreadores AMD DX' (Join-Path $env:LOCALAPPDATA 'AMD\DxCache') 7 '*' 'AMD' 'Bajo: se regenera' 'Se regenera solo' @()
    & $add 'Sombreadores AMD GL' (Join-Path $env:LOCALAPPDATA 'AMD\GLCache') 7 '*' 'AMD' 'Bajo: se regenera' 'Se regenera solo' @()
    & $add 'Miniaturas del Explorador' (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer') 7 'thumbcache_*.db' 'Windows' 'Bajo: se regeneran' 'Se regenera solo' @()
    & $add 'Informes de errores (WER)' (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\WER') 7 '*' 'Windows' 'Bajo: diagnosticos' 'No recuperable' @()
    & $add 'Volcados de fallos de usuario' (Join-Path $env:LOCALAPPDATA 'CrashDumps') 7 '*' 'Aplicaciones' 'Medio: sirven para diagnosticar fallos' 'No recuperable' @()
    foreach ($browser in @(@{ Name='Chrome'; Folder='Google\Chrome\User Data'; Process='chrome' }, @{ Name='Edge'; Folder='Microsoft\Edge\User Data'; Process='msedge' }, @{ Name='Firefox'; Folder='Mozilla\Firefox\Profiles'; Process='firefox' })) {
        $base = Join-Path $env:LOCALAPPDATA $browser.Folder
        if (-not (Test-Path -LiteralPath $base)) { continue }
        if ($browser.Name -eq 'Firefox') {
            foreach ($profile in @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Select-Object -First 4)) {
                & $add ($browser.Name + ' cache ' + $profile.Name) (Join-Path $profile.FullName 'cache2') 3 '*' $browser.Name 'Bajo: cache del navegador' 'No recuperable (se regenera)' @($browser.Process)
            }
            continue
        }
        foreach ($profile in @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue)) {
            if (($profile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $profile.Name -notmatch '^(Default|Profile \d+)$') { continue }
            foreach ($sub in @('Cache', 'Code Cache', 'GPUCache')) {
                & $add ($browser.Name + ' ' + $profile.Name + ' ' + $sub) (Join-Path $profile.FullName $sub) 3 '*' $browser.Name 'Bajo: cache del navegador' 'No recuperable (se regenera)' @($browser.Process)
            }
        }
    }
    $targets = @($script:CleanupTargets40)
    $script:CleanupTargets40 = @()
    return $targets
}

function Get-DeepCleanupPreview {
    $rows = @()
    foreach ($t in @(Get-DeepCleanupTargets)) {
        $files = @(); $state = 'Ready'; $reason = ''
        if (@($t.RequiresClosed | ForEach-Object { Get-Process -Name $_ -ErrorAction SilentlyContinue }).Count) {
            $state = 'Skipped'; $reason = 'La aplicacion esta abierta; no se cierra a la fuerza.'
        } else {
            try { $files = @(Get-SafeTempCandidates $t.Root (Get-Date).AddDays(-$t.Days) | Where-Object { $_.Name -like $t.Pattern }) }
            catch { $state = 'Skipped'; $reason = $_.Exception.Message }
        }
        $bytes = 0L
        foreach ($f in $files) { $bytes += $f.Length }
        $rows += [pscustomobject]@{
            Target=$t; Files=$files; Bytes=$bytes; State=$state; Reason=$reason
            Risk=$t.Risk; Owner=$t.Owner; Recoverable=$t.Recoverable
        }
    }
    return @($rows)
}

function Get-CleanupRiskRow($Row) {
    # Se muestra siempre el nivel de riesgo y si el dato se puede recuperar.
    $reversible = $false
    if ([string]$Row.Target.Recoverable -match 'Se regenera') { $reversible = $true }
    return [pscustomobject]@{
        Carpeta=$Row.Target.Name; Ruta=$Row.Target.Root; Archivos=@($Row.Files).Count
        MB=[math]::Round($Row.Bytes/1MB,1); Propietario=$Row.Target.Owner
        Riesgo=$Row.Target.Risk; Recuperable=$Row.Target.Recoverable
        Reversible=$reversible; Estado=$Row.State; Motivo=$Row.Reason
    }
}

function Invoke-DeepCleanup {
    Assert-Protection
    $preview = @(Get-DeepCleanupPreview)
    if (-not $preview.Count) { return 'NOT-APPLICABLE: no hay carpetas de limpieza en este usuario.' }
    $rows = @($preview | ForEach-Object { Get-CleanupRiskRow $_ })
    Write-Info 'VISTA PREVIA DE LIMPIEZA (nada se ha borrado)'
    $rows | Format-Table -AutoSize -Wrap | Out-Host
    $total = 0L
    foreach ($r in $preview) { $total += $r.Bytes }
    Write-Host ('Total seleccionable: ' + [math]::Round($total/1MB,1) + ' MB. Descargas, Documentos y partidas NO se tocan.')
    $ready = @($preview | Where-Object { $_.State -eq 'Ready' -and @($_.Files).Count })
    if (-not $ready.Count) { return 'SKIPPED: no hay archivos que cumplan la antiguedad o las apps estan abiertas.' }
    Write-Host 'Pulsa Enter para limpiar todas las filas Ready, o escribe los numeros separados por coma.'
    for ($i=0; $i -lt $ready.Count; $i++) { Write-Host ('{0,2} - {1} ({2} MB)' -f ($i+1), $ready[$i].Target.Name, [math]::Round($ready[$i].Bytes/1MB,1)) }
    $answer = Read-Host 'Seleccion (Enter = todas, 0 = cancelar)'
    if ($answer -eq '0') { return 'OMITIR: el usuario cancelo.' }
    $selected = @()
    if ([string]::IsNullOrWhiteSpace($answer)) { $selected = $ready }
    else {
        foreach ($part in ($answer -split ',')) {
            $n = 0
            if (-not [int]::TryParse($part.Trim(), [ref]$n) -or $n -lt 1 -or $n -gt $ready.Count) { throw 'Seleccion invalida; no se ha borrado nada.' }
            $selected += $ready[$n-1]
        }
    }
    if (-not (Confirm-Word 'El borrado de estas caches es permanente. Los shaders se regeneran y pueden causar tirones la primera vez. Continuar?' 'BORRAR')) { return 'OMITIR: el usuario cancelo.' }
    Initialize-NativeCleaner
    $deleted = 0; $skipped = 0; $bytes = 0L
    foreach ($row in @($selected)) {
        $handle = $null
        try { $handle = [PulsoPC.NativeTempCleaner]::OpenRoot($row.Target.Root) }
        catch { $skipped += @($row.Files).Count; Write-Audit ('Raiz omitida: ' + $row.Target.Root + '; ' + $_.Exception.Message); continue }
        try {
            foreach ($file in @($row.Files)) {
                Assert-Protection
                $b = 0L; $reason = ''
                $ok = [PulsoPC.NativeTempCleaner]::TryDelete($handle, $row.Target.Root, $file.FullName, (Get-Date).AddDays(-$row.Target.Days).ToUniversalTime().ToFileTimeUtc(), [ref]$b, [ref]$reason)
                if ($ok) { $deleted++; $bytes += $b } else { $skipped++; Write-Audit ('Archivo omitido: ' + $reason) }
            }
        } finally { if ($handle) { $handle.Dispose() } }
    }
    $x = Initialize-Extras
    $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='DeepCleanup'; Bytes=$bytes; State='Applied'; Time=(Get-Date -Format o) }); Save-Session
    return ('Eliminados ' + $deleted + ' archivos / ' + [math]::Round($bytes/1MB,1) + ' MB; omitidos ' + $skipped + '. No se borraron carpetas completas ni datos personales.')
}

function Invoke-RecycleBinCleanup {
    Assert-Protection
    $root = $env:SystemDrive + '\$Recycle.Bin'
    $bytes = 0L; $count = 0
    try {
        foreach ($f in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)) { $bytes += $f.Length; $count++ }
    } catch { }
    Write-Info 'PAPELERA'
    Write-Host ('Contenido: ' + $count + ' archivo(s), ' + [math]::Round($bytes/1MB,1) + ' MB en ' + $root)
    Write-Warn 'Vaciar la papelera es PERMANENTE: no se recupera con el punto de restauracion ni con el deshacer.'
    if ($count -eq 0) { return 'NOT-APPLICABLE: la papelera esta vacia.' }
    if (-not (Confirm-Word 'Vaciar la papelera ahora? Comprueba antes que no necesitas nada de ella.' 'VACIAR')) { return 'OMITIR: el usuario cancelo.' }
    try {
        Clear-RecycleBin -DriveLetter $env:SystemDrive.TrimEnd(':') -Force -ErrorAction Stop
    } catch { Clear-RecycleBin -Force -ErrorAction Stop }
    $after = 0L
    try { foreach ($f in @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -ErrorAction SilentlyContinue)) { $after += $f.Length } } catch { }
    $x = Initialize-Extras
    $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='RecycleBin'; Bytes=$bytes; State='Applied'; Time=(Get-Date -Format o) }); Save-Session
    return ('Papelera vaciada: ' + [math]::Round(($bytes-$after)/1MB,1) + ' MB liberados.')
}

function Get-UnusedFeatureReport {
    # Componentes de Windows que suelen quedar sin usar. Se informa del estado real, no se asume.
    $rows = @()
    $checks = @(
        @{ Name='Widgets / Noticias'; Id='WidgetButton'; State=$(Get-RegValueText 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarDa'); Hint='Oculta el boton; no elimina el paquete web.' }
        @{ Name='Sugerencias y anuncios del sistema'; Id='SilentApps'; State=$(Get-RegValueText 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SilentInstalledAppsEnabled'); Hint='Evita apps promocionales instaladas solas.' }
        @{ Name='Datos curiosos de Spotlight'; Id='DebloatLockFacts'; State=$(Get-RegValueText 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338387Enabled'); Hint='Pantalla de bloqueo sin textos promocionales.' }
        @{ Name='Historial de actividad'; Id='DebloatActivityFeed'; State=$(Get-RegValueText 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableActivityFeed'); Hint='No afecta a programas; solo al historial.' }
        @{ Name='Captura Game DVR'; Id='GameDVR'; State=$(Get-RegValueText 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'); Hint='Si grabas, no lo desactives.' }
        @{ Name='Busqueda web en el menu Inicio'; Id='DebloatSearchWeb'; State=$(Get-RegValueText 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions'); Hint='La busqueda local sigue funcionando.' }
    )
    foreach ($c in $checks) {
        $current = 'no consultable'
        if ($c.State -ne $null -and $c.State -ne '') { $current = [string]$c.State }
        $decision = 'APLICAR'
        $reason = $c.Hint
        if ($c.Id -eq 'GameDVR') {
            $gaming = Get-GamingState
            if (@($gaming.StreamingTools).Count) { $decision = 'MANUAL'; $reason = 'Hay software de grabacion instalado: puede ser util mantenerlo.' }
        }
        $rows += [pscustomobject]@{ Componente=$c.Name; ValorActual=$current; Id=$c.Id; Decision=$decision; Motivo=$reason }
    }
    $oneDrive = Join-Path $env:USERPROFILE 'OneDrive'
    $oneDriveRunning = [bool](@(Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue).Count)
    $rows += [pscustomobject]@{
        Componente='OneDrive'; ValorActual=$(if (Test-Path -LiteralPath $oneDrive) { 'carpeta presente' } else { 'no configurado' }) + $(if ($oneDriveRunning) { '; en ejecucion' } else { '' })
        Id=''; Decision=$(if ($oneDriveRunning) { 'OMITIR' } else { 'MANUAL' })
        Motivo=$(if ($oneDriveRunning) { 'Esta sincronizando: no se toca.' } else { 'Si no lo usas, se desinstala desde Configuracion > Aplicaciones; PulsoPC no lo hace solo.' })
    }
    $xbox = @(Get-Service -Name 'XblAuthManager','XblGameSave','XboxNetApiSvc' -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Running' })
    $rows += [pscustomobject]@{ Componente='Servicios de Xbox'; ValorActual=$(if ($xbox.Count) { 'en ejecucion: ' + ((@($xbox) | ForEach-Object { $_.Name }) -join ', ') } else { 'no en ejecucion' }); Id=''; Decision='MANUAL'; Motivo='Solo se desactivan si no usas juegos de Xbox/Game Pass; se hace desde la opcion 22 con reversion.' }
    $rows += [pscustomobject]@{ Componente='Recall / Click to Do'; ValorActual=$(if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI') { 'politica presente' } else { 'sin politica' }); Id=''; Decision='MANUAL'; Motivo='Solo en equipos compatibles (Copilot+ PC); se gestiona desde la opcion 6.' }
    $rows += [pscustomobject]@{ Componente='Microsoft Store, Defender, Firewall, Windows Update'; ValorActual='protegidos'; Id=''; Decision='BLOQUEADO POR SEGURIDAD'; Motivo='No se desactivan ni se eliminan: son necesarios para seguridad y actualizaciones.' }
    return @($rows)
}

function Get-RegValueText([string]$Path, [string]$Name) {
    try {
        $props = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        if ($props.PSObject.Properties[$Name]) { return [string]$props.($Name) }
    } catch { }
    return ''
}

function Invoke-UnusedFeaturesMode {
    Write-Info 'FUNCIONES DE WINDOWS QUE NO SE USAN'
    $rows = @(Get-UnusedFeatureReport)
    $rows | Format-Table -AutoSize -Wrap | Out-Host
    $applicable = @($rows | Where-Object { $_.Decision -eq 'APLICAR' -and $_.Id })
    if (-not $applicable.Count) { Write-Host 'No hay ajustes automaticos pendientes.'; return $rows }
    if (-not (Confirm-Word 'Desactivar los componentes marcados APLICAR? Se guardan los valores originales y se revierten desde el menu 10.' 'APLICAR')) { return $rows }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    $done = 0; $failed = @()
    foreach ($row in $applicable) {
        try { Set-SavedSetting $row.Id; $done++ } catch { $failed += ($row.Id + ': ' + $_.Exception.Message) }
    }
    Write-Info ('Ajustes aplicados y verificados: ' + $done)
    if ($failed.Count) { Write-Warn ('No aplicados: ' + ($failed -join '; ')) }
    Write-Warn 'Store, Defender, Firewall, Windows Update y las notificaciones de seguridad no se tocan.'
    return $rows
}

function Invoke-LimpiezaMode {
    Write-Info 'LIMPIEZA PROFUNDA INTELIGENTE'
    Write-Host '1 - Previsualizar y limpiar caches (con riesgo y recuperabilidad)'
    Write-Host '2 - Vaciar la papelera (permanente, con confirmacion)'
    Write-Host '3 - Componentes y funciones de Windows sin usar'
    Write-Host '0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '1') {
        if (-not $script:Session) { Prepare-Protection }
        return (Invoke-DeepCleanup)
    }
    if ($choice -eq '2') {
        if (-not $script:Session) { Prepare-Protection }
        return (Invoke-RecycleBinCleanup)
    }
    if ($choice -eq '3') { return (Invoke-UnusedFeaturesMode) }
    return $null
}
