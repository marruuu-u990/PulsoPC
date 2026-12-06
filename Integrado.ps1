# PulsoPC 2.0. Original integrated implementation. No remote code or binaries.
$script:VolumeCacheRoot='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches'
$script:CleanupFlagName=''
$script:CleanupFlagPaths=@()
$script:UiNames=@('UIEffects','ClientArea','MenuAnimation','MenuFade','TooltipAnimation','TooltipFade','ComboAnimation','ListSmoothScroll','SelectionFade','MinimizeAnimation')
$script:ExtraSettings=@{
    TaskbarAnimations=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='TaskbarAnimations';Kind='DWord';Value=0}
    VisualCustom=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects';Name='VisualFXSetting';Kind='DWord';Value=3}
    AeroPeek=@{Path='HKCU:\Software\Microsoft\Windows\DWM';Name='EnableAeroPeek';Kind='DWord';Value=0}
    SelectionAlpha=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='ListviewAlphaSelect';Kind='DWord';Value=0}
    ListShadow=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='ListviewShadow';Kind='DWord';Value=0}
    UserMask=@{Path='HKCU:\Control Panel\Desktop';Name='UserPreferencesMask';Kind='Binary';Value=[byte[]]@(0,0,0,0,0,0,0,0)}
    SuggestedToasts=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested';Name='Enabled';Kind='DWord';Value=0}
    SetupPrompts=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement';Name='ScoobeSystemSettingEnabled';Kind='DWord';Value=0}
    SoftLanding=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SoftLandingEnabled';Kind='DWord';Value=0}
    PaneSuggestions=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager';Name='SystemPaneSuggestionsEnabled';Kind='DWord';Value=0}
    BackgroundApps=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications';Name='GlobalUserDisabled';Kind='DWord';Value=1}
    EdgeBackground=@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Edge';Name='BackgroundModeEnabled';Kind='DWord';Value=0}
    EdgeStartup=@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Edge';Name='StartupBoostEnabled';Kind='DWord';Value=0}
    DeliveryPeers=@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization';Name='DODownloadMode';Kind='DWord';Value=0}
    CopilotButton=@{Path='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced';Name='ShowCopilotButton';Kind='DWord';Value=0}
    CopilotLegacy=@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot';Name='TurnOffWindowsCopilot';Kind='DWord';Value=1}
    RecallSnapshots=@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';Name='DisableAIDataAnalysis';Kind='DWord';Value=1}
    RecallAvailability=@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';Name='AllowRecallEnablement';Kind='DWord';Value=0}
    ClickToDo=@{Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';Name='DisableClickToDo';Kind='DWord';Value=1}
    PaintCreator=@{Path='HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\Paint';Name='DisableImageCreator';Kind='DWord';Value=1}
    PaintCocreator=@{Path='HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\Paint';Name='DisableCocreator';Kind='DWord';Value=1}
    EdgeSidebar=@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Edge';Name='HubsSidebarEnabled';Kind='DWord';Value=0}
    EdgeCopilotIcon=@{Path='HKCU:\SOFTWARE\Policies\Microsoft\Edge';Name='Microsoft365CopilotChatIconEnabled';Kind='DWord';Value=0}
}
foreach($id in $script:ExtraSettings.Keys){$script:Settings[$id]=$script:ExtraSettings[$id]}
$script:VisualIds=@('Animation','Transparency','TaskbarAnimations','VisualCustom','AeroPeek','SelectionAlpha','ListShadow')
$script:MicrosoftIds=@('ExplorerAds','SilentApps','Tips','Suggestions','AdsId','Personalized','SuggestedToasts','SetupPrompts','SoftLanding','PaneSuggestions')
$script:ProfileLabels=@{Visual='Animaciones/efectos';MicrosoftExtras='Widgets y sugerencias';Background='Segundo plano UWP/Edge y P2P';Gaming='Modo Juego sin grabacion';AI='Funciones de IA compatibles';RemoveOptionalApps='Apps opcionales seleccionadas por la lista';TempCaches='Temporales y caches antiguas';Components='Componentes sustituidos de actualizaciones';WindowsOld='Windows.old de la unidad Windows (confirmacion nativa)';DeliveryCache='Cache de distribucion de actualizaciones';DriveOptimization='Optimizar HDD/SSD del sistema';Power='Plan de energia segun equipo';Wifi='WiFi y latencia de red (tipo ExitLag local)';Services='Servicios innecesarios de Windows';Storage='Pagefile, almacenamiento reservado y papelera';FiveM='Caches de FiveM/GTA V';Debloat='Windows limpio: anuncios, notificaciones y tareas';Diagnostics='Medicion inicial, medicion final y diagnostico de controladores/inicio'}
$script:DefaultProfile=[pscustomobject]@{
    Schema=2; Visual=$true; MicrosoftExtras=$true; Background=$true; Gaming=$true; AI=$true
    RemoveOptionalApps=$true; TempCaches=$true; Components=$true; WindowsOld=$true
    DeliveryCache=$true; DriveOptimization=$true; Power=$true
    Wifi=$true; Services=$true; Storage=$true; FiveM=$true; Debloat=$true; Diagnostics=$true
}

function Assert-AllowedSetting([string]$Path,[string]$Name){
    foreach($s in $script:Settings.Values){if($s.Path -eq $Path -and $s.Name -eq $Name){return}}
    if($script:CleanupFlagName -and $Name -eq $script:CleanupFlagName -and $script:CleanupFlagPaths -contains $Path){return}
    throw 'El respaldo contiene un ajuste fuera de la lista permitida.'
}
function Ensure-V2Journal {
    if(-not $script:Session){return}
    foreach($name in @('UiOriginal','Steps')){
        if(-not $script:Session.PSObject.Properties[$name]){Add-Member -InputObject $script:Session -NotePropertyName $name -NotePropertyValue @()}
    }
}
function Get-V2Profile {
    $file=Join-Path $script:DataRoot 'perfil-v2.json'
    $p=$script:DefaultProfile | ConvertTo-Json | ConvertFrom-Json
    if(Test-Path -LiteralPath $file){
        $saved=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        if($saved.Schema -ne 2){throw 'Perfil no compatible. Usa el menu 12 para restablecerlo.'}
        foreach($prop in $script:DefaultProfile.PSObject.Properties){
            if($prop.Name -eq 'Schema'){continue}
            if($saved.PSObject.Properties[$prop.Name]){
                if($saved.($prop.Name) -isnot [bool]){throw ('El perfil contiene un valor no booleano: '+$prop.Name)}
                $p.($prop.Name)=$saved.($prop.Name)
            }
        }
    }
    return $p
}
function Get-WindowsCapabilities {
    $os=Get-SystemInfo
    $reg=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build=[int]$os.BuildNumber; $ubr=0
    if($reg.PSObject.Properties['UBR']){$ubr=[int]$reg.UBR}
    $policyEdition=([string]$reg.EditionID -match 'Professional|Enterprise|Education|IoT')
    $insider=$false
    try{$ins=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\WindowsSelfHost\Applicability'; $insider=([string]$ins.BranchName -match 'prerelease|flight')}catch{}
    $recallSupport=$policyEdition -and ($build -gt 26100 -or ($build -eq 26100 -and $ubr -ge 3915))
    $paintSupport=$policyEdition -and ($build -gt 26100 -or ($build -eq 26100 -and $ubr -ge 3360) -or ($build -ge 22621 -and $build -lt 26100 -and $ubr -ge 4870))
    return [pscustomobject]@{Build=$build;UBR=$ubr;Edition=[string]$reg.EditionID;PolicyEdition=$policyEdition;RecallPolicy=$recallSupport;PaintPolicy=$paintSupport;ClickPolicy=($policyEdition -and $insider)}
}
function Get-WidgetIds($Capabilities){
    if($Capabilities.Build -ge 22000){
        $ids=@('WidgetButton'); if($Capabilities.PolicyEdition){$ids+='WidgetPolicy'}; return $ids
    }
    return @('NewsButton')
}
function Get-AiIds($Capabilities){
    $ids=@('CopilotButton','EdgeSidebar','EdgeCopilotIcon')
    if($Capabilities.PolicyEdition -and $Capabilities.Build -ge 19044){$ids+='CopilotLegacy'}
    if($Capabilities.RecallPolicy){$ids+=@('RecallSnapshots','RecallAvailability')}
    if($Capabilities.PaintPolicy){$ids+=@('PaintCreator','PaintCocreator')}
    if($Capabilities.ClickPolicy){$ids+='ClickToDo'}
    return $ids
}
function Get-AiApps {
    return @(Get-AppxPackage | Where-Object { $_.Name -in @('Microsoft.Copilot','Microsoft.Windows.Ai.Copilot') -and -not $_.NonRemovable })
}
function Get-RecallFeature {
    try { return Get-WindowsOptionalFeature -Online -FeatureName 'Recall' -ErrorAction Stop }
    catch { return $null }
}
function Initialize-Effects {
    if(-not ('PulsoPC.WindowsEffects' -as [type])){Add-Type -Path (Join-Path $script:AppRoot 'EfectosWindows.cs')}
}
function Get-UiEffect([string]$Name){Initialize-Effects; return [PulsoPC.WindowsEffects]::Get($Name)}
function Set-UiEffect([string]$Name,[bool]$Enabled){Initialize-Effects; [PulsoPC.WindowsEffects]::Set($Name,$Enabled)}
function Record-OriginalSetting([string]$Id){
    $s=$script:Settings[$Id]
    $found=@($script:Session.Registry | Where-Object {$_.Original.Path -eq $s.Path -and $_.Original.Name -eq $s.Name})
    if($found.Count){return}
    $e=[pscustomobject]@{Id=$Id;Original=(Get-RegState $s.Path $s.Name);DesiredKind=$s.Kind;DesiredValue=$s.Value;State='Pending'}
    $script:Session.Registry=@($script:Session.Registry)+@($e); Save-Session
}
function Invoke-VisualEffects {
    Assert-Protection; Ensure-V2Journal
    # Capture API state AND its backing registry values before any API setter persists changes.
    Record-OriginalSetting 'UserMask'; Record-OriginalSetting 'Animation'
    $snapshot=@()
    foreach($name in $script:UiNames){
        if(-not @($script:Session.UiOriginal | Where-Object {$_.Name -eq $name}).Count){
            $snapshot+=[pscustomobject]@{Name=$name;Enabled=(Get-UiEffect $name);State='Pending'}
        }
    }
    $script:Session.UiOriginal=@($script:Session.UiOriginal)+$snapshot; Save-Session
    foreach($name in $script:UiNames){
        Assert-Protection
        Set-UiEffect $name $false
        if(Get-UiEffect $name){throw ('Windows no desactivo el efecto: '+$name)}
        $entry=@($script:Session.UiOriginal | Where-Object {$_.Name -eq $name})[0]
        $entry.State='Applied'; Save-Session
    }
    $maskEntry=@($script:Session.Registry | Where-Object {$_.Id -eq 'UserMask'})[0]
    $actual=Get-RegState $maskEntry.Original.Path $maskEntry.Original.Name
    $maskEntry.DesiredKind=$actual.Kind; $maskEntry.DesiredValue=$actual.Value; $maskEntry.State='Applied'; Save-Session
    foreach($id in $script:VisualIds){Set-SavedSetting $id}
    Write-Info 'Animaciones de Windows desactivadas por API y verificadas. Transparencia/barra pueden requerir cerrar sesion.'
}
function Undo-IntegratedUI($Backup,[string]$File){
    $errors=0
    if(-not $Backup.PSObject.Properties['UiOriginal']){return 0}
    # Master flag first, individual flags afterwards, registry originals restored by caller LAST.
    foreach($name in $script:UiNames){
        $entries=@($Backup.UiOriginal | Where-Object {$_.Name -eq $name -and $_.State -ne 'Reverted'})
        foreach($entry in $entries){
            try {Set-UiEffect $name ([bool]$entry.Enabled); $entry.State='Reverted'; Save-Json $File $Backup}
            catch {$errors++;Write-Warn ('Efecto '+$name+': '+$_.Exception.Message)}
        }
    }
    return $errors
}
function Get-CleanupTargets {
    $defs=@(
        @{Name='Temporales del usuario';Root=(Join-Path $env:LOCALAPPDATA 'Temp');Days=3;Pattern='*';Process=@()},
        @{Name='Temporales de Windows';Root=(Join-Path $env:SystemRoot 'Temp');Days=7;Pattern='*';Process=@()},
        @{Name='Shaders DirectX';Root=(Join-Path $env:LOCALAPPDATA 'D3DSCache');Days=7;Pattern='*';Process=@()},
        @{Name='Shaders NVIDIA DX';Root=(Join-Path $env:LOCALAPPDATA 'NVIDIA\DXCache');Days=7;Pattern='*';Process=@()},
        @{Name='Shaders NVIDIA GL';Root=(Join-Path $env:LOCALAPPDATA 'NVIDIA\GLCache');Days=7;Pattern='*';Process=@()},
        @{Name='Shaders AMD DX';Root=(Join-Path $env:LOCALAPPDATA 'AMD\DxCache');Days=7;Pattern='*';Process=@()},
        @{Name='Shaders AMD GL';Root=(Join-Path $env:LOCALAPPDATA 'AMD\GLCache');Days=7;Pattern='*';Process=@()},
        @{Name='Miniaturas antiguas';Root=(Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer');Days=7;Pattern='thumbcache_*.db';Process=@()}
    )
    foreach($browser in @(@{Name='Chrome';Folder='Google\Chrome\User Data';Process='chrome'},@{Name='Edge';Folder='Microsoft\Edge\User Data';Process='msedge'})){
        $base=Join-Path $env:LOCALAPPDATA $browser.Folder
        if(Test-Path -LiteralPath $base){
            foreach($profile in @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue)){
                if(($profile.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $profile.Name -notmatch '^(Default|Profile \d+)$'){continue}
                foreach($sub in @('Cache','Code Cache','GPUCache')){
                    $defs+=@{Name=($browser.Name+' '+$profile.Name+' '+$sub);Root=(Join-Path $profile.FullName $sub);Days=3;Pattern='*';Process=@($browser.Process)}
                }
            }
        }
    }
    foreach($d in $defs){[pscustomobject]$d}
}
function Get-CleanupPreview {
    $rows=@()
    foreach($target in @(Get-CleanupTargets)){
        $files=@();$state='Ready';$reason=''
        if(-not (Test-Path -LiteralPath $target.Root)){$state='NotApplicable';$reason='Carpeta no presente'}
        elseif(@($target.Process | ForEach-Object {Get-Process -Name $_ -ErrorAction SilentlyContinue}).Count){$state='Skipped';$reason='Navegador abierto; no se cierra a la fuerza'}
        else {
            try {$files=@(Get-SafeTempCandidates $target.Root (Get-Date).AddDays(-$target.Days) | Where-Object {$_.Name -like $target.Pattern})}
            catch {$state='Skipped';$reason=$_.Exception.Message}
        }
        $bytes=0L;foreach($f in $files){$bytes+=$f.Length}
        $rows+=[pscustomobject]@{Target=$target;Files=$files;Bytes=$bytes;State=$state;Reason=$reason}
    }
    return $rows
}
function Invoke-CacheCleanup($Preview){
    Assert-Protection;Initialize-NativeCleaner
    $deleted=0;$skipped=0;$bytes=0L;$missingRoots=0;$skippedRoots=@();$readyRoots=0
    foreach($row in @($Preview)){
        if($row.State -ne 'Ready'){
            Write-Host ($row.Target.Name+': '+$row.Reason)
            if($row.State -eq 'NotApplicable'){$missingRoots++}else{$skippedRoots+=($row.Target.Name+': '+$row.Reason)}
            continue
        }
        $readyRoots++
        if(@($row.Target.Process | ForEach-Object {Get-Process -Name $_ -ErrorAction SilentlyContinue}).Count){$skipped+=@($row.Files).Count;continue}
        if(@($row.Files).Count -eq 0){continue}
        $handle=$null
        try {$handle=[PulsoPC.NativeTempCleaner]::OpenRoot($row.Target.Root)}
        catch {$skipped+=@($row.Files).Count;$skippedRoots+=($row.Target.Name+': '+$_.Exception.Message);Write-Audit ('Raiz de cache omitida: '+$_.Exception.Message);continue}
        try {
            foreach($file in @($row.Files)){
                Assert-Protection
                if($file.Name -notlike $row.Target.Pattern){$skipped++;continue}
                $b=0L;$reason=''
                $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$row.Target.Root,$file.FullName,(Get-Date).AddDays(-$row.Target.Days).ToUniversalTime().ToFileTimeUtc(),[ref]$b,[ref]$reason)
                if($ok){$deleted++;$bytes+=$b}else{$skipped++;Write-Audit ('Cache omitida: '+$row.Target.Name+'; '+$reason)}
            }
        } catch {Write-Audit ('Limpieza interrumpida: '+$_.Exception.Message);throw}
        finally {if($handle){$handle.Dispose()}}
    }
    $detail=('Eliminados '+$deleted+' archivos / '+[math]::Round($bytes/1MB,1)+' MB; archivos omitidos '+$skipped+'; raices ausentes '+$missingRoots+'.')
    if($skippedRoots.Count){$detail+=' Carpetas omitidas: '+($skippedRoots -join '; ')}
    if($readyRoots -eq 0){if($skippedRoots.Count){return ('SKIPPED: '+$detail)}else{return ('NOT-APPLICABLE: '+$detail)}}
    return ($detail+' No se borraron carpetas completas ni datos personales.')
}
function Get-CleanupHandlers {
    return @(Get-ChildItem -LiteralPath $script:VolumeCacheRoot | ForEach-Object {[pscustomobject]@{Name=$_.PSChildName;Path=($script:VolumeCacheRoot+'\'+$_.PSChildName)}})
}
function Get-DiskCleanupNames([bool]$IncludeOld){
    $names=@('Temporary Files','Thumbnail Cache','D3D Shader Cache','Delivery Optimization Files','Update Cleanup')
    # Previous Installations is NEVER part of a global /sagerun profile.
    return $names
}
function Restore-CleanupProfile {
    $file=Join-Path $script:DataRoot 'cleanmgr-recovery.json'
    if(-not (Test-Path -LiteralPath $file)){return}
    if(@(Get-Process -Name cleanmgr -ErrorAction SilentlyContinue).Count){throw 'BLOCKED: aun hay una ventana/proceso de limpieza de Windows. Cierrala antes de recuperar el perfil anterior.'}
    $r=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    if($r.Computer -ne $env:COMPUTERNAME -or $r.Flag -notmatch '^StateFlags(?:9\d{3})?$'){throw 'Recuperacion de limpieza no valida.'}
    foreach($entry in @($r.Entries)){
        if($entry.Name -ne $r.Flag -or -not $entry.Path.StartsWith(($script:VolumeCacheRoot+'\'),[StringComparison]::OrdinalIgnoreCase) -or
            $entry.Path.Substring($script:VolumeCacheRoot.Length+1).Contains('\')){throw 'Ruta de recuperacion de limpieza no valida.'}
    }
    $script:CleanupFlagName=$r.Flag;$script:CleanupFlagPaths=@($r.Entries | ForEach-Object {$_.Path})
    try {foreach($entry in @($r.Entries)){Restore-Reg $entry};[IO.File]::Delete($file)}
    finally {$script:CleanupFlagName='';$script:CleanupFlagPaths=@()}
}
function Get-OldWindowsLocations {
    $locations=@()
    foreach($d in @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3')){
        $folder=$d.DeviceID+'\Windows.old'
        if(Test-Path -LiteralPath $folder){$locations+=$folder}
    }
    return $locations
}
function Test-PendingReboot {
    foreach($key in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootInProgress','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')){
        if(Test-Path -LiteralPath $key){return $true}
    }
    try {
        $sm=Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
        foreach($name in @('PendingFileRenameOperations','PendingFileRenameOperations2')){
            if($sm.PSObject.Properties[$name] -and @($sm.($name) | Where-Object {$_}).Count){return $true}
        }
    } catch {Write-Audit ('Estado de reinicio no verificable (archivos pendientes): '+$_.Exception.Message);return $true}
    try {
        $active=(Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName').ComputerName
        $pending=(Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName').ComputerName
        if(-not $active -or -not $pending){throw 'Nombre de equipo no verificable.'}
        if($active -ne $pending){return $true}
    } catch {Write-Audit ('Estado de reinicio no verificable (nombre de equipo): '+$_.Exception.Message);return $true}
    return $false
}
function Assert-OwnedCleanupProfile([string]$Mode,[int]$ProfileId=0){
    $file=Join-Path $script:DataRoot 'cleanmgr-recovery.json'
    if(-not (Test-Path -LiteralPath $file)){throw 'No hay perfil de limpieza propio respaldado.'}
    $r=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $flag='StateFlags'+$ProfileId;if($Mode -eq 'PreviousInstallationUI'){$flag='StateFlags'}
    if($r.Computer -ne $env:COMPUTERNAME -or $r.Mode -ne $Mode -or $r.Flag -ne $flag -or $script:CleanupFlagName -ne $flag){throw 'Perfil de limpieza ajeno o no activo. Ejecucion bloqueada.'}
    if($Mode -eq 'PreviousInstallationUI' -and $r.ScopeDrive -ne $env:SystemDrive){throw 'La unidad solicitada no coincide con el perfil de limpieza.'}
    $owned=@($r.Entries | ForEach-Object {$_.Path})
    foreach($h in @(Get-CleanupHandlers)){
        $key=Get-Item -LiteralPath $h.Path
        if($key.GetValueNames() -notcontains $flag){continue}
        $value=$key.GetValue($flag,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if($value -eq 2){
            $allowed=@(Get-DiskCleanupNames $false)
            if($Mode -eq 'PreviousInstallationUI'){$allowed=@('Previous Installations')}
            if($owned -notcontains $h.Path -or $allowed -notcontains $h.Name){throw 'El perfil selecciona una categoria ajena/no permitida.'}
        } elseif($value -ne 0){throw 'El perfil tiene un valor de seleccion no valido.'}
    }
}
function Test-NativeProcessExited($Process){
    try{return [bool]$Process.HasExited}catch{return $true}
}
function Wait-CleanupProcess($Process){
    # cleanmgr puede quedarse en una ventana que nunca se pinta: sin CPU ni disco no avanza y la ejecucion no terminaria nunca.
    $stallMinutes=10;$limitMinutes=180;$limite=(Get-Date).AddMinutes($limitMinutes)
    $lastSignature=$null;$lastChange=Get-Date
    while(-not (Test-NativeProcessExited $Process)){
        if((Get-Date) -gt $limite){
            try{Stop-Process -Id $Process.Id -Force -ErrorAction Stop;Write-Audit 'cleanmgr supero el limite de 3 horas y se cerro.'}catch{}
            throw ('STALLED: cleanmgr siguio mas de '+$limitMinutes+' minutos. Se cerro sin dar la fase por completada.')
        }
        $exited=$false
        try{$exited=$Process.WaitForExit(5000)}catch{$exited=$true}
        if($exited){break}
        $signature=$null
        try{$Process.Refresh();$signature=[string]$Process.TotalProcessorTime.Ticks+'/'+[string]$Process.ReadTransferCount+'/'+[string]$Process.WriteTransferCount}catch{$signature=$null}
        if($signature -and $signature -ne $lastSignature){$lastSignature=$signature;$lastChange=Get-Date}
        elseif(((Get-Date)-$lastChange).TotalMinutes -ge $stallMinutes){
            try{Stop-Process -Id $Process.Id -Force -ErrorAction Stop;Write-Audit 'cleanmgr llevaba 10 minutos sin CPU ni disco y se cerro.'}catch{}
            throw ('STALLED: cleanmgr no trabajo nada durante '+$stallMinutes+' minutos (ninguna CPU ni lectura/escritura de disco). Se cerro para no dejar la ejecucion colgada; la fase no se da por completada.')
        }
    }
    try{return $Process.ExitCode}catch{return -1}
}
function Invoke-WindowsNative([string]$Action,[int]$ProfileId=0){
    Assert-Protection
    if($Action -in @('Components','Cleanmgr','PreviousInstallationUI') -and (Test-PendingReboot)){throw 'BLOCKED: reinicio pendiente; no se inicia una limpieza de sistema.'}
    # Closed command list. No arbitrary shell strings, user-supplied executables or scripts.
    switch($Action){
        'Components' {$exe=Join-Path $env:SystemRoot 'System32\dism.exe';$args=@('/Online','/Cleanup-Image','/StartComponentCleanup','/NoRestart')}
        'DiskOptimize' {$exe=Join-Path $env:SystemRoot 'System32\defrag.exe';$args=@($env:SystemDrive,'/O','/U','/V')}
        'Cleanmgr' {
            if($ProfileId -lt 9000 -or $ProfileId -gt 9999){throw 'Perfil de limpieza no permitido.'}
            Assert-OwnedCleanupProfile 'Cleanmgr' $ProfileId
            $exe=Join-Path $env:SystemRoot 'System32\cleanmgr.exe';$args=@('/sagerun:'+$ProfileId)
        }
        'PreviousInstallationUI' {
            if($env:SystemDrive -notmatch '^[A-Za-z]:$'){throw 'Unidad del sistema no valida.'}
            Assert-OwnedCleanupProfile 'PreviousInstallationUI'
            $exe=Join-Path $env:SystemRoot 'System32\cleanmgr.exe';$args=@('/d',$env:SystemDrive)
        }
        default {throw 'Comando de Windows no permitido.'}
    }
    if(-not (Test-Path -LiteralPath $exe)){throw ('Herramienta de Windows no disponible: '+$exe)}
    $id=[guid]::NewGuid().ToString('N').Substring(0,8)
    $out=Join-Path $script:DataRoot ('native-'+$Action+'-'+$id+'.out.log')
    $err=Join-Path $script:DataRoot ('native-'+$Action+'-'+$id+'.err.log')
    $gui=$Action -in @('Cleanmgr','PreviousInstallationUI')
    if($gui){
        Write-Info ('Windows: '+$Action+'. Se abre la ventana del Liberador de espacio en disco; si no la ves, buscala en la barra de tareas.')
        $p=Start-Process -FilePath $exe -ArgumentList $args -PassThru -WindowStyle Normal
    } else {
        Write-Info ('Windows: '+$Action+'. Puede tardar varios minutos. No cierres esta ventana.')
        $p=Start-Process -FilePath $exe -ArgumentList $args -RedirectStandardOutput $out -RedirectStandardError $err -PassThru -Wait
    }
    if($Action -eq 'Cleanmgr'){$code=Wait-CleanupProcess $p}
    else {
        $running=$true
        try{$running=-not $p.HasExited}catch{$running=$false}
        if($running){$p.WaitForExit()}
        $code=$p.ExitCode
    }
    if($code -notin @(0,3010)){
        if($gui){throw ('Windows '+$Action+' devolvio '+$code+'. La ventana se cerro, se cancelo o se interrumpio; la fase no se da por completada.')}
        throw ('Windows '+$Action+' devolvio '+$code+'. Consulta '+$out+' y '+$err)
    }
    if($code -eq 3010){return 'Windows termino y solicita reinicio. No se reiniciara automaticamente.'}
    if($gui){return 'Windows termino con codigo 0.'}
    return ('Windows termino con codigo 0. Registro: '+$out)
}
function Invoke-SystemCleanup([bool]$IncludeOld){
    Assert-Protection
    if(Test-PendingReboot){throw 'BLOCKED: Windows tiene un reinicio pendiente. Reinicia antes de limpiar actualizaciones o Windows.old.'}
    Restore-CleanupProfile
    if($IncludeOld){throw 'Windows.old requiere la limpieza por unidad con confirmacion de Windows, no /sagerun.'}
    $handlers=@(Get-CleanupHandlers);$names=@(Get-DiskCleanupNames $false)
    $selected=@($handlers | Where-Object {$names -contains $_.Name})
    if($selected.Count -eq 0){throw 'No hay categorias compatibles de cleanmgr. No se borraran carpetas del sistema manualmente.'}
    $profileId=0
    for($i=9000;$i -le 9999;$i++){
        $flag='StateFlags'+$i
        $used=$false
        foreach($handler in $handlers){$key=Get-Item -LiteralPath $handler.Path;if($key.GetValueNames() -contains $flag){$used=$true;break}}
        if(-not $used){$profileId=$i;break}
    }
    if(-not $profileId){throw 'No hay un perfil libre de cleanmgr. No se sobrescribiran perfiles existentes.'}
    $script:CleanupFlagName='StateFlags'+$profileId;$script:CleanupFlagPaths=@($selected | ForEach-Object {$_.Path})
    $states=@();foreach($h in $selected){$states+=Get-RegState $h.Path $script:CleanupFlagName}
    $recovery=Join-Path $script:DataRoot 'cleanmgr-recovery.json'
    Save-Json $recovery ([pscustomobject]@{Computer=$env:COMPUTERNAME;Mode='Cleanmgr';Flag=$script:CleanupFlagName;Entries=$states})
    $oldBefore=@(Get-OldWindowsLocations)
    try {
        foreach($state in $states){Write-Reg $state.Path $state.Name 'DWord' 2}
        Write-Info ('Categorias nativas: '+(($selected | ForEach-Object {$_.Name}) -join ', '))
        Write-Warn 'cleanmgr /sagerun enumera las unidades: estas categorias pueden limpiarse en todas las unidades montadas.'
        Assert-Protection
        $message=Invoke-WindowsNative 'Cleanmgr' $profileId
    } finally {
        try {foreach($state in $states){Restore-Reg $state};[IO.File]::Delete($recovery)}
        finally {$script:CleanupFlagName='';$script:CleanupFlagPaths=@()}
    }
    if($IncludeOld -and $oldBefore.Count){
        $remaining=@(Get-OldWindowsLocations)
        if(@($oldBefore | Where-Object {$remaining -contains $_}).Count){throw ('PARTIAL: cleanmgr termino pero sigue Windows.old en '+($remaining -join ', ')+'. No se forzara su borrado.')}
    }
    return $message
}
function Invoke-PreviousInstallationCleanup {
    Assert-Protection
    if(Test-PendingReboot){throw 'BLOCKED: reinicia antes de limpiar Windows.old.'}
    $old=$env:SystemDrive+'\Windows.old'
    if(-not (Test-Path -LiteralPath $old)){return 'NOT-APPLICABLE: no hay Windows.old en la unidad de Windows.'}
    Restore-CleanupProfile
    $handlers=@(Get-CleanupHandlers)
    if(-not @($handlers | Where-Object {$_.Name -eq 'Previous Installations'}).Count){
        Start-Process 'ms-settings:storagesense'
        return 'MANUAL-REQUIRED: este Windows no ofrece el handler de instalaciones anteriores. Se abrio Almacenamiento; revisa Archivos temporales > Instalaciones anteriores. No se borra a mano.'
    }
    $script:CleanupFlagName='StateFlags';$script:CleanupFlagPaths=@($handlers | ForEach-Object {$_.Path})
    $states=@();foreach($h in $handlers){$states+=Get-RegState $h.Path 'StateFlags'}
    $recovery=Join-Path $script:DataRoot 'cleanmgr-recovery.json'
    Save-Json $recovery ([pscustomobject]@{Computer=$env:COMPUTERNAME;Mode='PreviousInstallationUI';ScopeDrive=$env:SystemDrive;Flag='StateFlags';Entries=$states})
    Write-Warn ('Windows.old SOLO en '+$env:SystemDrive+'. En la ventana de Windows revisa Instalaciones anteriores y confirma si ya guardaste sus archivos. La ventana es controlada por ti: si marcas otras categorias, Windows tambien las borrara. PulsoPC solo preselecciona la copia anterior.')
    try {
        foreach($h in $handlers){$value=0;if($h.Name -eq 'Previous Installations'){$value=2};Write-Reg $h.Path 'StateFlags' 'DWord' $value}
        [void](Invoke-WindowsNative 'PreviousInstallationUI')
    } finally {
        try {foreach($state in $states){Restore-Reg $state};[IO.File]::Delete($recovery)}
        finally {$script:CleanupFlagName='';$script:CleanupFlagPaths=@()}
    }
    if(Test-Path -LiteralPath $old){throw ('PARTIAL: Windows.old sigue en '+$old+'. Puede haberse cancelado o Windows no pudo eliminarlo. No se forzara el borrado.')}
    return ('Windows.old ya no aparece en '+$env:SystemDrive+'. Limpieza confirmada por presencia de la carpeta, sin actuar en otros discos.')
}
function Invoke-DeliveryCleanup {
    Assert-Protection
    if(-not (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue)){return 'NOT-APPLICABLE: Windows no expone Delete-DeliveryOptimizationCache.'}
    Delete-DeliveryOptimizationCache -Force -ErrorAction Stop
    return 'Cache de distribucion de actualizaciones limpiada mediante el cmdlet de Windows.'
}
function Invoke-ComponentCleanup {
    Assert-Protection
    if(Test-PendingReboot){throw 'BLOCKED: reinicio pendiente; no se inicia DISM.'}
    return Invoke-WindowsNative 'Components'
}
function Invoke-DriveOptimization {
    Assert-Protection
    $b=@(Get-CimInstance -ClassName Win32_Battery)
    if($b.Count -and @($b | Where-Object {$_.BatteryStatus -notin @(2,3,6,7,8,9,11)}).Count){return 'SKIPPED: portatil en bateria. Conecta a corriente para optimizar la unidad.'}
    return Invoke-WindowsNative 'DiskOptimize'
}
function Invoke-AutoPower {
    Assert-Protection
    $b=@(Get-CimInstance -ClassName Win32_Battery)
    $target='8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    if($b.Count){$target='381b4222-f694-41f0-9685-ff5bb260df2e'}
    $current=Get-PowerGuid
    if($current -eq $target){return 'El plan adecuado ya estaba activo.'}
    if(-not $script:Session.PowerOriginal){$script:Session.PowerOriginal=$current;Save-Session}
    try {Set-PowerGuid $target}
    catch {return ('SKIPPED: Windows no acepta ese plan (no se crean planes). '+$_.Exception.Message)}
    return 'Plan verificado: Alto rendimiento en sobremesa; Equilibrado si se detecta bateria. Mas consumo no garantiza mas FPS.'
}
function Remove-IntegratedApps($Packages){
    Assert-Protection
    foreach($app in @($Packages)){
        Assert-Protection
        if($app.Name -notin ($script:OptionalApps+@('Microsoft.Copilot','Microsoft.Windows.Ai.Copilot')) -or $app.NonRemovable){throw 'Intento de quitar una app fuera de la lista permitida.'}
        if(Get-ProtectedAppMatch ([string]$app.Name)){throw ('APP PROTEGIDA: ' + $app.Name + ' esta en la lista de proteccion y no se desinstala desde el plan.')}
        $installed=@(Get-AppxPackage | Where-Object {$_.PackageFullName -eq $app.PackageFullName})
        if(-not $installed.Count){continue}
        $e=[pscustomobject]@{Name=$app.Name;PackageFullName=$app.PackageFullName;State='Pending';Time=(Get-Date -Format o)}
        $script:Session.RemovedApps=@($script:Session.RemovedApps)+@($e);Save-Session
        try {Remove-AppxPackage -Package $app.PackageFullName;if(@(Get-AppxPackage | Where-Object {$_.PackageFullName -eq $app.PackageFullName}).Count){throw 'La app sigue instalada.'};$e.State='Removed';Save-Session}
        catch {$e.State='Failed';Save-Session;throw}
    }
    return ('Procesadas '+@($Packages).Count+' apps opcionales del usuario actual. No se borran sus carpetas a mano.')
}
function Invoke-RecallRemoval {
    Assert-Protection
    $feature=Get-RecallFeature
    if($feature -and [string]$feature.State -eq 'DisablePending'){return 'SKIPPED: Recall ya esta desactivandose. Reinicia Windows para terminar.'}
    if(-not $feature -or [string]$feature.State -notin @('Enabled','EnablePending')){return 'NOT-APPLICABLE: el componente Recall no esta habilitado/presente.'}
    $result=Disable-WindowsOptionalFeature -Online -FeatureName 'Recall' -NoRestart -ErrorAction Stop
    $after=Get-RecallFeature
    if(-not $after -or [string]$after.State -notin @('Disabled','DisablePending','DisabledWithPayloadRemoved')){throw 'Windows no confirmo la desactivacion de Recall.'}
    return 'Recall desactivado mediante DISM/Windows. Puede requerir reinicio. Sus capturas anteriores pueden eliminarse; el deshacer local no las recupera.'
}
function Invoke-RegistryGroup([string[]]$Ids){foreach($id in $Ids){Set-SavedSetting $id};return ('Escritos y leidos de nuevo '+$Ids.Count+' ajustes. Una politica puede depender de edicion/version o requerir cerrar sesion.')}
function Invoke-PlanStep([string]$Name,[scriptblock]$Work,$Argument){
    Assert-Protection;Ensure-V2Journal
    if(Test-FaseStepDone $Name){
        Write-Host ''
        Write-Host ('>>> '+$Name+' (ya completado en la ejecucion anterior; se omite)') -ForegroundColor DarkGray
        return
    }
    $step=[pscustomobject]@{Name=$Name;Started=(Get-Date -Format o);State='Running';Detail=''}
    $script:Session.Steps=@($script:Session.Steps)+@($step);Save-Session
    $script:StepIndex++
    if($script:StepTotal -lt $script:StepIndex){$script:StepTotal=$script:StepIndex}
    $progress=''
    if($script:StepTotal -gt 0){$progress='['+$script:StepIndex+'/'+$script:StepTotal+'] '}
    $elapsed=''
    if($script:RunStart){$elapsed=' (+'+[int]((Get-Date)-$script:RunStart).TotalSeconds+'s)'}
    Write-Host ''
    Write-Host ('>>> '+$progress+$Name+$elapsed) -ForegroundColor Cyan
    try {
        $output=@(& $Work $Argument);$detail=($output | ForEach-Object {[string]$_}) -join ' '
        $step.State='Completed';$step.Detail=$detail
        if($detail -match '^NOT-APPLICABLE:'){$step.State='NotApplicable'}
        elseif($detail -match '^SKIPPED:'){$step.State='Skipped'}
        elseif($detail -match '^MANUAL-REQUIRED:'){$step.State='ManualRequired'}
        Write-Host ($step.State+': '+$detail) -ForegroundColor Green
    } catch {
        $step.State='Failed';$step.Detail=$_.Exception.Message
        if($step.Detail -match '^BLOCKED:'){$step.State='Blocked'}
        elseif($step.Detail -match '^PARTIAL:'){$step.State='Partial'}
        Write-Warn ($step.State+': '+$step.Detail)
    } finally {
        Save-Session;Write-Audit ('Paso '+$Name+': '+$step.State+'; '+$step.Detail)
        if($step.State -in @('Completed','NotApplicable','Skipped')){Complete-FaseStep $Name}
    }
}
function New-IntegratedPlan($Profile){
    $cap=Get-WindowsCapabilities
    $apps=@();if($Profile.RemoveOptionalApps){$apps+=@(Get-OptionalApps)}
    if($Profile.AI){$apps+=@(Get-AiApps)}
    $apps=@($apps | Sort-Object PackageFullName -Unique)
    $preview=@();if($Profile.TempCaches){$preview=@(Get-CleanupPreview)}
    return [pscustomobject]@{Profile=$Profile;Capabilities=$cap;Apps=$apps;CachePreview=$preview;OldWindows=@(Get-OldWindowsLocations);PendingReboot=(Test-PendingReboot)}
}
function Get-PlanScope($Profile){
    # Que categorias se ejecutan, cuales estan excluidas y que requiere intervencion manual.
    $runs=@();$excluded=@();$manual=@()
    foreach($prop in $Profile.PSObject.Properties){
        if($prop.Name -eq 'Schema'){continue}
        $label=$script:ProfileLabels[$prop.Name]
        if(-not $label){$label=$prop.Name}
        if($prop.Value -eq $true){$runs+=$label}else{$excluded+=$label}
    }
    $manual+=@('Opcion 22 Procesos: APLICAR TODO solo desactiva servicios PRESCINDIBLE; el resto se elige uno a uno.')
    $manual+=@('Opcion 23 Salud: SFC y RestoreHealth piden confirmacion aparte (DISM de componentes si entra en el plan).')
    $manual+=@('Opcion 24 GPU NVIDIA/AMD/Intel: no hay API oficial; se ajusta en el panel con la guia.')
    $manual+=@('Opcion 25 BIOS/UEFI y XMP/EXPO: se configura en la BIOS; la app muestra el valor actual y la guia.')
    $manual+=@('Opcion 26 Gaming: TODO activa Modo Juego y quita la captura; perfiles por juego y VRR se eligen a mano.')
    $manual+=@('Opcion 27 Red avanzada: TODO mide; no aplica TCP universal ni cambios de adaptador sin evidencia.')
    $manual+=@('Opcion 28 Limpieza: las caches entran en el plan; la papelera y los archivos de apps abiertas piden confirmacion.')
    $manual+=@('Opcion 29 Perfiles: elegir otro perfil cambia las categorias que ejecuta APLICAR TODO.')
    $manual+=@('Opcion 30 Correlacion/reversion: medir otra vez y revertir un ajuste concreto son acciones tuyas.')
    return [pscustomobject]@{ Runs=@($runs); Excluded=@($excluded); Manual=@($manual); OutsideOptions=@(22..30) }
}
function Show-PlanScope($Profile,$Plan){
    $scope=Get-PlanScope $Profile
    Write-Info 'ALCANCE EXACTO DEL PLAN (el perfil del menu 12 manda)'
    Write-Host '  SE EJECUTA:' -ForegroundColor Green
    foreach($r in @($scope.Runs)){Write-Host ('    + '+$r)}
    if(@($scope.Excluded).Count){
        Write-Host '  EXCLUIDO (no se ejecutara):' -ForegroundColor DarkGray
        foreach($r in @($scope.Excluded)){Write-Host ('    - '+$r) -ForegroundColor DarkGray}
    } else { Write-Host '  No hay categorias excluidas.' -ForegroundColor DarkGray }
    if($Plan){
        $steps=@(Get-IntegratedSteps $Plan).Count
        Write-Host ('  COBERTURA: '+$steps+' pasos automaticos en '+@($scope.Runs).Count+' categorias activas.') -ForegroundColor Cyan
        Write-Host ('  El menu tiene 30 opciones: las 22-30 son herramientas sueltas (diagnostico, BIOS/GPU manual y reversion) y no se ejecutan solas.') -ForegroundColor Cyan
    }
    Write-Host '  REQUIERE TU INTERVENCION (no automatizable o delicado):' -ForegroundColor Yellow
    foreach($r in @($scope.Manual)){Write-Host ('    ! '+$r) -ForegroundColor Yellow}
    return $scope
}
function Show-IntegratedPreview($Plan){
    $p=$Plan.Profile
    Write-Info 'PLAN TODO EN UNO - no se ha aplicado nada todavia'
    Write-Host ('Windows: '+$Plan.Capabilities.Build+'.'+$Plan.Capabilities.UBR+' / '+$Plan.Capabilities.Edition)
    foreach($prop in $p.PSObject.Properties){if($prop.Name -ne 'Schema'){Write-Host ('  '+$script:ProfileLabels[$prop.Name]+': '+$prop.Value)}}
    $stepCount=@(Get-IntegratedSteps $Plan).Count
    Write-Host ('PASOS AUTOMATICOS: '+$stepCount+'. Se ejecutan en orden con progreso [n/'+$stepCount+'] y se pueden reanudar.') -ForegroundColor Cyan
    Write-Host 'Las opciones 22-30 son herramientas sueltas (diagnostico, BIOS/GPU manual y reversion): APLICAR TODO no las ejecuta.' -ForegroundColor DarkGray
    if($Plan.Apps.Count){Write-Warn 'Se DESINSTALARAN estas apps del usuario actual (pueden perder datos):';$Plan.Apps | ForEach-Object {Write-Host ('  '+$_.Name)}}
    else {Write-Host 'No hay apps de la lista permitida que quitar.'}
    $total=0L;foreach($row in $Plan.CachePreview){$total+=$row.Bytes;Write-Host ('  Cache: '+$row.Target.Name+' | '+@($row.Files).Count+' archivos | '+[math]::Round($row.Bytes/1MB,1)+' MB | '+$row.State)}
    Write-Host ('Previsualizacion de archivos: '+[math]::Round($total/1MB,1)+' MB. La limpieza de Windows se calcula por separado.')
    if($p.WindowsOld){
        Write-Warn ('WINDOWS.OLD: SOLO '+$env:SystemDrive+'\Windows.old. Se abrira la limpieza de esa unidad y Windows pedira confirmacion.')
        Write-Warn 'PERMANENTE: pierdes Volver a la version anterior. Revisa Windows.old\Users y copia antes cualquier archivo antiguo que necesites.'
        Write-Host ('Windows.old detectado: '+($Plan.OldWindows -join ', '))
    }
    if($p.Diagnostics){Write-Warn 'Diagnosticos: se mide una linea base al empezar y se compara al final. Puede tardar unos segundos por muestra; no se ejecutan herramientas externas ni pruebas prolongadas.'}
    if($p.Debloat){Write-Warn 'Windows limpio: desactiva sugerencias, anuncios, historial de actividad, busqueda web y tareas de telemetria (se exportan antes). Las notificaciones de seguridad, Defender, Windows Update y Microsoft Store NO se tocan.'}
    if($p.AI){Write-Warn 'IA: Copilot, Recall y Paint segun disponibilidad. Recall puede borrar sus capturas. No afecta IA de terceros; Click to Do solo usa politica cuando se detecta Insider compatible.'}
    if($p.Background){Write-Warn 'Segundo plano: apps UWP y Edge. Puede afectar notificaciones de esas apps; no desactiva servicios esenciales.'}
    if($p.Power){Write-Warn 'Energia: Alto rendimiento en sobremesa si existe; Equilibrado en portatil. Puede aumentar consumo, calor y ruido, sin garantizar mas FPS.'}
    if($p.Gaming){Write-Warn 'Juegos: Modo Juego activado y captura Game DVR desactivada. No elimina Steam/Epic, partidas ni bibliotecas de juegos.'}
    if($p.Wifi){Write-Warn 'WiFi: se ajusta el radio del adaptador y el ahorro de energia; despues se MIDE latencia, jitter y DNS. El DNS solo se cambia si la medicion demuestra mejora y no se aplican ajustes TCP universales. Las tarjetas de cable NO se desactivan. Todo reversible desde el menu 10.'}
    if($p.Services){Write-Warn 'Servicios: solo se deshabilitan los PRESCINDIBLE segun tu disco y RAM (telemetria, informes de error, mapas, demo, registro remoto y cartera). SysMain y Windows Search NO se desactivan solos: se deciden en la opcion 22. No se tocan Defender, Firewall, Update, UAC ni drivers.'}
    if($p.Storage){Write-Warn 'Almacenamiento: el pagefile NO se fija con un tamano universal; se informa de la decision segun RAM y espacio libre. Se desactiva el almacenamiento reservado (reversible). La PAPELERA NO se vacia aqui: es una accion aparte con vista previa (opcion 28).'}
    if($p.FiveM){
        $fm=@(Get-FiveMPreview)
        if($fm.Count){
            $fmb=0L;foreach($r in $fm){$fmb+=$r.Bytes}
            Write-Warn ('FiveM: se vaciaran caches de servidores y logs ('+[math]::Round($fmb/1MB,1)+' MB). Se re-descargan al entrar; la primera carga tarda mas.')
            $fm | ForEach-Object {Write-Host ('  '+$_.Name+' | '+$_.Files+' archivos | '+[math]::Round($_.Bytes/1MB,1)+' MB')}
        } else {Write-Host 'FiveM: no se encontro la carpeta del usuario; el paso se omitira.'}
    }
    if($p.TempCaches){Write-Warn 'Shaders antiguos pueden reconstruirse y causar tirones en el primer arranque de un juego. No se borran contrasenas, marcadores, sesiones ni Descargas.'}
    if($Plan.PendingReboot){Write-Warn 'Hay reinicio pendiente o su estado no se pudo verificar: DISM y cleanmgr se marcaran bloqueados. Revisa el registro/reinicia antes de completarlos.'}
    Write-Warn 'Un punto de restauracion NO recupera archivos borrados, Windows.old, datos de apps o capturas de Recall.'
    Write-Host 'Para excluir una categoria antes de TODO: menu 12. Defender/Update/UAC/VBS: se conservan.'
}
function Save-IntegratedReport {
    $file=Join-Path $script:DataRoot ('informe-'+$script:Session.Id+'.md')
    $lines=@(('# PulsoPC '+$script:Version), '', ('Fecha: '+(Get-Date -Format o)), ('Punto: '+$script:Session.RestoreDescription), '', '## Resultados')
    foreach($step in $script:Session.Steps){$lines+=('- **'+$step.State+'** '+$step.Name+': '+$step.Detail)}
    $lines+=@('', '## Alcance', 'Completed indica que la operacion termino y supero sus comprobaciones, no que haya mejorado los FPS.',
        'Los ajustes del registro se verifican como valores, no como garantia de que toda politica se aplique en cualquier edicion.',
        'El menu 10 revierte registro, efectos de Windows y energia. No recupera archivos, apps/datos, Windows.old ni capturas de Recall.',
        'Windows Update, Defender, UAC, drivers y servicios esenciales no se desactivaron por este perfil.')
    [IO.File]::WriteAllLines($file,[string[]]$lines,(New-Object Text.UTF8Encoding($false)))
    Write-Info ('Informe final: '+$file)
    $script:Session.Steps | Select-Object Name,State | Format-Table -AutoSize | Out-Host
    return $file
}
function Get-IntegratedSteps($Plan){
    # Lista ordenada de pasos: permite mostrar progreso y reanudar tras un reinicio.
    $p=$Plan.Profile;$cap=$Plan.Capabilities;$steps=@()
    if($p.Diagnostics){$steps+=@{Name='Medicion de rendimiento (linea base)';Work={Invoke-PlanBaseline}}}
    if($p.Visual){$steps+=@{Name='Animaciones y efectos reales de Windows';Work={Invoke-VisualEffects}}}
    if($p.MicrosoftExtras){$steps+=@{Name='Widgets y sugerencias de Microsoft';Work={param($ids) Invoke-RegistryGroup $ids};Arg=@($script:MicrosoftIds+@(Get-WidgetIds $cap))}}
    if($p.Debloat){$steps+=@{Name='Windows limpio: notificaciones, sugerencias y tareas';Work={Invoke-DebloatWindows}}}
    if($p.Background){$steps+=@{Name='Apps/Edge en segundo plano y P2P de actualizaciones';Work={Invoke-RegistryGroup @('BackgroundApps','EdgeBackground','EdgeStartup','DeliveryPeers')}}}
    if($p.Gaming){$steps+=@{Name='Modo Juego sin captura Game DVR';Work={Invoke-RegistryGroup @('GameMode','GameCapture','GameDVR')}}}
    if($p.Wifi){
        $steps+=@{Name='WiFi: adaptador al maximo';Work={Invoke-WifiAdapter}}
        $steps+=@{Name='WiFi: energia sin ahorro';Work={Invoke-WifiPower}}
        $steps+=@{Name='WiFi: DNS mas rapido (medido)';Work={Invoke-WifiDns}}
        $steps+=@{Name='WiFi: latencia medida (sin ajustes TCP automaticos)';Work={Invoke-WifiStack}}
        $steps+=@{Name='Cable Ethernet restaurado';Work={Restore-Ethernet}}
    }
    if($p.Services){$steps+=@{Name='Servicios prescindibles segun hardware';Work={Invoke-ServicesTuning}}}
    if($p.FiveM){$steps+=@{Name='Caches de FiveM/GTA V';Work={Invoke-FiveMCleanup}}}
    if($Plan.Apps.Count){$steps+=@{Name='Desinstalar apps opcionales mostradas en el plan';Work={param($apps) Remove-IntegratedApps $apps};Arg=$Plan.Apps}}
    if($p.Power){$steps+=@{Name='Plan de energia segun equipo';Work={Invoke-AutoPower}}}
    if($p.TempCaches){$steps+=@{Name='Temporales de usuario/Windows y caches antiguas';Work={param($preview) Invoke-CacheCleanup $preview};Arg=$Plan.CachePreview}}
    if($p.DeliveryCache){$steps+=@{Name='Cache de Delivery Optimization (Microsoft)';Work={Invoke-DeliveryCleanup}}}
    if($p.WindowsOld){$steps+=@{Name='Windows.old: unidad de Windows con confirmacion nativa';Work={Invoke-PreviousInstallationCleanup}}}
    if($p.TempCaches){$steps+=@{Name='cleanmgr: categorias de cache de sistema (sin Windows.old)';Work={Invoke-SystemCleanup $false}}}
    if($p.Components){$steps+=@{Name='DISM: componentes de actualizaciones sustituidos';Work={Invoke-ComponentCleanup}}}
    if($p.DriveOptimization){$steps+=@{Name='Optimizar unidad: Windows elige segun HDD/SSD';Work={Invoke-DriveOptimization}}}
    if($p.Storage){$steps+=@{Name='Pagefile, almacenamiento reservado y papelera';Work={Invoke-StorageTuning}}}
    # Medicion posterior y diagnosticos finales, antes de los cambios que pueden pedir reinicio.
    if($p.Diagnostics){
        $steps+=@{Name='Medicion final y comparacion antes/despues';Work={Invoke-PlanFinalMeasure}}
        $steps+=@{Name='Diagnostico final: controladores e inicio';Work={Invoke-PlanFinalDiagnostics}}
    }
    # Feature/policy changes that can request a reboot come LAST, so they do not block our own preceding cleanup.
    if($p.AI){
        $steps+=@{Name='Politicas de IA compatibles';Work={param($ids) Invoke-RegistryGroup $ids};Arg=@(Get-AiIds $cap)}
        $steps+=@{Name='Componente opcional Recall';Work={Invoke-RecallRemoval}}
    }
    return @($steps)
}
function Execute-IntegratedPlan($Plan){
    Assert-Protection
    $steps=@(Get-IntegratedSteps $Plan)
    $script:StepTotal=$steps.Count
    $script:StepIndex=0
    $script:RunStart=Get-Date
    try {
        foreach($step in $steps){
            if($step.ContainsKey('Arg')){Invoke-PlanStep $step.Name $step.Work $step.Arg}
            else{Invoke-PlanStep $step.Name $step.Work}
        }
    } catch {
        Ensure-V2Journal
        $script:Session.Steps=@($script:Session.Steps)+@([pscustomobject]@{Name='Secuencia interrumpida';Started=(Get-Date -Format o);State='Blocked';Detail=$_.Exception.Message})
        Save-Session
        throw
    } finally {[void](Save-IntegratedReport)}
    Write-Warn 'Guarda el informe. Cierra sesion o reinicia manualmente para los ajustes que lo necesiten. Si hay Failed/Blocked/Partial/ManualRequired, NO esta todo completado.'
}
function Invoke-AllInOne {
    # APLICAR TODO respeta SIEMPRE el perfil guardado en el menu 12: una exclusion no se salta nunca.
    $saved=Get-V2Profile
    $plan=New-IntegratedPlan $saved
    Write-Info 'APLICAR TODO: ejecuta las categorias ACTIVAS del perfil guardado (menu 12). Las excluidas NO se ejecutan.'
    [void](Show-PlanScope $saved $plan)
    Show-IntegratedPreview $plan
    if(-not (Confirm-Word 'TODO ejecutara las categorias activas mostradas, creara primero proteccion y puede borrar datos de forma permanente. Confirma SOLO si has revisado el plan y guardado lo importante.' 'TODO')){return}
    if(-not $script:Session){Prepare-Protection -AlreadyConfirmed}
    Assert-Protection
    $resume=$false
    $previous=Get-FaseState
    if($previous -and $previous.Pending -and $previous.Computer -eq $env:COMPUTERNAME -and @($previous.Completed).Count){
        Write-Warn ('Hay una ejecucion anterior sin terminar ('+$previous.Started+'): '+@($previous.Completed).Count+' paso(s) completados.')
        $resume=Confirm-Word 'Continuar esa ejecucion y omitir los pasos ya completados? (si no, se empieza de nuevo)' 'CONTINUAR'
    }
    [void](Start-FaseRun $resume)
    try {Execute-IntegratedPlan $plan}
    finally {Complete-FaseRun}
}
function Invoke-VisualMode {
    if(-not (Confirm-Word 'Desactivar animaciones/efectos de Windows y guardar los originales?' 'APLICAR')){return}
    if(-not $script:Session){Prepare-Protection -AlreadyConfirmed}
    Invoke-PlanStep 'Efectos de Windows' {Invoke-VisualEffects};[void](Save-IntegratedReport)
}
function Invoke-MicrosoftMode {
    if(-not (Confirm-Word 'Widgets, sugerencias y segundo plano UWP/Edge. Puede afectar notificaciones de esas apps.' 'APLICAR')){return}
    if(-not $script:Session){Prepare-Protection -AlreadyConfirmed}
    $c=Get-WindowsCapabilities
    Invoke-PlanStep 'Microsoft sin extras' {Invoke-RegistryGroup ($script:MicrosoftIds+@(Get-WidgetIds $c)+@('BackgroundApps','EdgeBackground','EdgeStartup','DeliveryPeers'))};[void](Save-IntegratedReport)
}
function Invoke-AIMode {
    $p=$script:DefaultProfile | ConvertTo-Json | ConvertFrom-Json
    foreach($prop in $p.PSObject.Properties){if($prop.Name -ne 'Schema'){$p.($prop.Name)=$false}};$p.AI=$true
    $plan=New-IntegratedPlan $p;Show-IntegratedPreview $plan
    if(-not (Confirm-Word 'Desactivar funciones de IA compatibles y quitar Copilot. Recall puede borrar capturas anteriores.' 'IA')){return}
    if(-not $script:Session){Prepare-Protection -AlreadyConfirmed};Execute-IntegratedPlan $plan
}
function Invoke-CleanupMode {
    $p=$script:DefaultProfile | ConvertTo-Json | ConvertFrom-Json
    foreach($prop in $p.PSObject.Properties){if($prop.Name -ne 'Schema'){$p.($prop.Name)=$false}}
    $p.TempCaches=$true;$p.Components=$true;$p.DeliveryCache=$true
    Write-Host '1 - Limpieza sin Windows.old    2 - Incluir Windows.old    Enter - Volver'
    $choice=Read-Host 'Opcion';if($choice -notin @('1','2')){return};$p.WindowsOld=($choice -eq '2')
    $plan=New-IntegratedPlan $p;Show-IntegratedPreview $plan
    if(-not (Confirm-Word 'El borrado es permanente; con Windows.old pierdes Volver. No borra documentos ni partidas.' 'LIMPIAR')){return}
    if(-not $script:Session){Prepare-Protection -AlreadyConfirmed};Execute-IntegratedPlan $plan
}
function Show-InstalledSoftware {
    Write-Info 'APPS/JUEGOS: inventario de solo lectura. Fecha de instalacion NO es ultimo uso.'
    Get-AppxPackage | Select-Object Name,NonRemovable | Sort-Object Name | Format-Table -AutoSize | Out-Host
    foreach($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')){
        Get-ItemProperty -Path $root -ErrorAction SilentlyContinue | Where-Object {$_.PSObject.Properties['DisplayName'] -and $_.DisplayName} | Select-Object DisplayName,InstallDate,EstimatedSize | Format-Table -AutoSize | Out-Host
    }
    Write-Warn 'No se deduce inactividad por fechas de carpetas. No se ejecutan UninstallString ni se borran bibliotecas/partidas a mano.'
    if(Confirm-Word 'Abrir el desinstalador oficial de Windows para elegir tus juegos/apps que ya no uses?' 'ABRIR'){Start-Process 'ms-settings:appsfeatures'}
}
function Show-PowerTools {
    Write-Host '1 - Cambiar plan de energia (reversible)    2 - Optimizar unidad con Windows    0 - Volver'
    switch(Read-Host 'Opcion'){
        '1'{Configure-Power}
        '2'{if(Confirm-Word 'Windows optimizara la unidad del sistema segun HDD/SSD. Puede tardar.' 'APLICAR'){if(-not $script:Session){Prepare-Protection -AlreadyConfirmed};Invoke-PlanStep 'Optimizar unidad' {Invoke-DriveOptimization};[void](Save-IntegratedReport)}}
    }
}
function Configure-V2Profile {
    $p=Get-V2Profile
    $names=@($script:DefaultProfile.PSObject.Properties | Where-Object {$_.Name -ne 'Schema'} | ForEach-Object {$_.Name})
    for($i=0;$i -lt $names.Count;$i++){Write-Host (($i+1).ToString()+' - '+$script:ProfileLabels[$names[$i]]+' = '+$p.($names[$i]))}
    Write-Host 'Numeros separados por coma: activar/desactivar esas categorias. TODO restablece todo; Enter cancela.'
    $answer=Read-Host 'Cambio';if(-not $answer){return}
    if($answer -ceq 'TODO'){$p=$script:DefaultProfile | ConvertTo-Json | ConvertFrom-Json}
    else{
        $selected=@()
        foreach($part in ($answer -split ',')){$n=0;if(-not [int]::TryParse($part.Trim(),[ref]$n) -or $n -lt 1 -or $n -gt $names.Count){throw 'Seleccion invalida. Perfil sin cambios.'};$selected+=$n}
        foreach($n in @($selected | Sort-Object -Unique)){$p.($names[$n-1])=-not $p.($names[$n-1])}
    }
    Save-Json (Join-Path $script:DataRoot 'perfil-v2.json') $p
    Write-Info 'Perfil guardado. Solo afecta al proximo plan TODO; no aplica ajustes por si solo.'
}
function Show-Menu {
    Clear-Host
    Write-Host '================================================================' -ForegroundColor Cyan
    Write-Host '   PULSOPC 4.0 | OPTIMIZACION AVANZADA | SIN DESCARGAS' -ForegroundColor Cyan
    Write-Host '================================================================' -ForegroundColor Cyan
    if($script:Session -and $script:Session.Status -eq 'Protected'){Write-Host 'Proteccion creada; se comprueba antes de cada paso.' -ForegroundColor Green}else{Write-Warn 'Los cambios crearan primero un punto verificado. Sin el, se bloquean.'}
    Write-Host ''
    Write-Host '  1  APLICAR TODO: 18 categorias del perfil (25 pasos automaticos)'
    Write-Host '     Las opciones 22-30 son herramientas sueltas: no forman parte de APLICAR TODO' -ForegroundColor DarkGray
    Write-Host '  2  Diagnostico del PC y comparacion antes/despues'
    Write-Host '  3  Eliminar animaciones y efectos de Windows'
    Write-Host '  4  Widgets, sugerencias y apps en segundo plano'
    Write-Host '  5  Elegir apps opcionales de Microsoft para desinstalar'
    Write-Host '  6  Desactivar IA: Copilot / Recall / Paint compatibles'
    Write-Host '  7  Limpieza profunda: caches / actualizaciones / Windows.old'
    Write-Host '  8  Revisar apps/juegos y abrir desinstalador de Windows'
    Write-Host '  9  Energia y optimizacion nativa de HDD/SSD'
    Write-Host ' 10  Revertir ajustes, efectos y energia (no archivos borrados)'
    Write-Host ' 11  Restauracion, herramientas Windows y registros'
    Write-Host ' 12  Configurar que incluye APLICAR TODO'
    Write-Host ' 13  WiFi y red: adaptador, DNS y latencia'
    Write-Host ' 14  Windows limpio: anuncios, notificaciones y tareas'
    Write-Host ' 15  Inventario de hardware, herramientas y recomendaciones'
    Write-Host ' 16  Diagnostico de rendimiento (linea base y mediciones)'
    Write-Host ' 17  Diagnostico de controladores y dispositivos'
    Write-Host ' 18  Diagnostico de red: latencia, perdida y DNS'
    Write-Host ' 19  Analisis del inicio de Windows'
    Write-Host ' 20  Diagnostico avanzado DPC/ISR (WPR / LatencyMon)'
    Write-Host ' 21  Comparacion de rendimiento antes/despues'
    Write-Host ' 22  Procesos, servicios, tareas y segundo plano avanzados'
    Write-Host ' 23  Herramientas Microsoft y salud del sistema (DISM/SFC/eventos)'
    Write-Host ' 24  Fabricantes: NVIDIA, AMD, Intel y perfiles de GPU'
    Write-Host ' 25  BIOS/UEFI, RAM y SSD/NVMe'
    Write-Host ' 26  Gaming: perfil, pantalla y latencia'
    Write-Host ' 27  Red avanzada: adaptador, calidad y DNS medido'
    Write-Host ' 28  Limpieza profunda y funciones de Windows sin usar'
    Write-Host ' 29  Perfiles inteligentes y automatizacion por hardware'
    Write-Host ' 30  Correlacion, benchmark y reversion selectiva'
    Write-Host '  0  Salir'
    Write-Host ''
    Write-Host 'Microsoft: DISM, cleanmgr, SystemParametersInfo, PowerCfg, defrag.' -ForegroundColor DarkGray
    Write-Host 'No desactiva Defender/Update/UAC. No mata procesos ni borra partidas.' -ForegroundColor DarkGray
}
