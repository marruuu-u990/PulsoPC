# Offline tests. NO live registry, restore points, power plans or installed apps are changed.
[CmdletBinding()]
param([string]$WorkRoot = '')
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$app = Join-Path $PSScriptRoot 'PulsoPC.ps1'
$tokens=$null; $parseErrors=$null
[void][Management.Automation.Language.Parser]::ParseFile($app,[ref]$tokens,[ref]$parseErrors)
if ($parseErrors.Count) { throw 'La app tiene errores de sintaxis.' }
. $app -LibraryOnly
if (-not $WorkRoot) { $WorkRoot=Join-Path $env:TEMP ('PulsoPC-tests-' + [guid]::NewGuid().ToString('N')) }
[void](Microsoft.PowerShell.Management\New-Item -ItemType Directory -Path $WorkRoot -Force)
$script:Results = New-Object 'System.Collections.Generic.List[object]'
$realSetPower = (Get-Command Set-PowerGuid).ScriptBlock
$realWindowsNative = (Get-Command Invoke-WindowsNative).ScriptBlock
$realPendingReboot = (Get-Command Test-PendingReboot).ScriptBlock

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using Microsoft.Win32;
public class PulsoFakeRegistryKey {
    public Dictionary<string,object> Values = new Dictionary<string,object>(StringComparer.OrdinalIgnoreCase);
    public Dictionary<string,RegistryValueKind> Kinds = new Dictionary<string,RegistryValueKind>(StringComparer.OrdinalIgnoreCase);
    public string[] GetValueNames() { var a=new string[Values.Count]; Values.Keys.CopyTo(a,0); return a; }
    public string[] GetSubKeyNames() { return new string[0]; }
    public object GetValue(string name, object fallback, RegistryValueOptions options) { return Values.ContainsKey(name) ? Values[name] : fallback; }
    public RegistryValueKind GetValueKind(string name) { return Kinds[name]; }
}
'@

function Is-Reg([string]$Path) { return ($Path -match '^HK(CU|LM):\\') }
function Test-Path {
    param([string]$LiteralPath, [string]$Path, [string]$PathType='Any')
    $p=$LiteralPath; if (-not $p) { $p=$Path }
    if ($p -eq ($env:SystemDrive+'\Windows.old')) { return $script:VirtualOldPresent }
    if (Is-Reg $p) { return $script:FakeRegistry.ContainsKey($p) }
    if ($p -match '\\System32\\(dism|defrag|cleanmgr)\.exe$') { return $true }
    return Microsoft.PowerShell.Management\Test-Path -LiteralPath $p -PathType $PathType
}
function Get-Item {
    param([string]$LiteralPath, [switch]$Force)
    if (Is-Reg $LiteralPath) {
        if (-not $script:FakeRegistry.ContainsKey($LiteralPath)) { throw 'Fake key not found.' }
        return $script:FakeRegistry[$LiteralPath]
    }
    return Microsoft.PowerShell.Management\Get-Item -LiteralPath $LiteralPath -Force:$Force
}
function New-Item {
    param([string]$Path, [string]$ItemType, [switch]$Force)
    if (Is-Reg $Path) {
        $script:RegistryCreates++
        if (-not $script:FakeRegistry.ContainsKey($Path)) { $script:FakeRegistry[$Path]=New-Object PulsoFakeRegistryKey }
        return
    }
    Microsoft.PowerShell.Management\New-Item -Path $Path -ItemType $ItemType -Force:$Force
}
function New-ItemProperty {
    param([string]$LiteralPath,[string]$Name,[string]$PropertyType,$Value,[switch]$Force)
    if (-not (Is-Reg $LiteralPath)) { throw 'Live registry access prohibited by tests.' }
    $script:Writes++
    if ($script:VerifyJournal) {
        $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
        if (-not @($saved.Registry | Where-Object { $_.Original.Path -eq $LiteralPath -and $_.Original.Name -eq $Name -and $_.State -eq 'Pending' }).Count) { throw 'Original was not persisted before registry write.' }
        $script:JournalVerified=$true
    }
    if ($script:FailWrite) { throw 'Simulated registry write failure.' }
    $key=$script:FakeRegistry[$LiteralPath]
    $key.Values[$Name]=$Value
    $key.Kinds[$Name]=[Microsoft.Win32.RegistryValueKind]::$PropertyType
}
function Remove-ItemProperty {
    param([string]$LiteralPath,[string]$Name)
    if (-not (Is-Reg $LiteralPath)) { throw 'Live registry access prohibited.' }
    [void]$script:FakeRegistry[$LiteralPath].Values.Remove($Name)
    [void]$script:FakeRegistry[$LiteralPath].Kinds.Remove($Name)
}
function Remove-Item {
    param([string]$LiteralPath,[switch]$Force)
    if (Is-Reg $LiteralPath) { [void]$script:FakeRegistry.Remove($LiteralPath); return }
    if (-not ([IO.Path]::GetFullPath($LiteralPath).StartsWith([IO.Path]::GetFullPath($WorkRoot),[StringComparison]::OrdinalIgnoreCase))) { throw 'Test cannot delete outside its work folder.' }
    [IO.File]::Delete($LiteralPath)
}
function Invoke-RestMethod {
    param([string]$Uri,$Headers,[int]$TimeoutSec)
    if (-not $script:MockRelease) { throw 'Network requests prohibited in tests.' }
    return $script:MockRelease
}
function Invoke-WebRequest {
    param([string]$Uri,[string]$OutFile,[switch]$UseBasicParsing,[int]$TimeoutSec,$Headers)
    if (-not $script:MockBytes) { throw 'Network downloads prohibited in tests.' }
    [IO.File]::WriteAllBytes($OutFile,$script:MockBytes)
}
function Get-AuthenticodeSignature { param([string]$LiteralPath); return [pscustomobject]@{Status='NotSigned'} }
function Start-Process {
    param([string]$FilePath,[string[]]$ArgumentList,[switch]$PassThru,[switch]$Wait,[string]$Verb,[string]$RedirectStandardOutput,[string]$RedirectStandardError)
    $script:LaunchCalls++
    $script:LastLaunch=$FilePath
    $script:LastArguments=@($ArgumentList)
    if ($PassThru) { return [pscustomobject]@{ExitCode=0} }
}
function Get-UserSid { return 'PulsoPC-test-user' }
function Add-SimulatedPoint([string]$Description) {
    $seq=99L; foreach ($p in $script:Points) { if ([long]$p.SequenceNumber -gt $seq) { $seq=[long]$p.SequenceNumber } }
    $script:Points=@($script:Points)+@([pscustomobject]@{SequenceNumber=($seq+1);Description=$Description})
}
function Get-ComputerRestorePoint {
    $script:ReaderCalls++
    if ($script:FailPrimaryReader) { throw 'Simulated primary reader failure.' }
    if ($script:PendingPoint) {
        $script:PendingPolls++
        if ($script:PendingPolls -ge $script:CreateAfterPolls) { Add-SimulatedPoint $script:PendingPoint; $script:PendingPoint=$null }
    }
    $script:Points
}
function Checkpoint-Computer {
    param([string]$Description,[string]$RestorePointType)
    $script:CheckpointCalls++
    $script:RequestedDescription=$Description
    if ($script:FailCheckpoint) { throw 'Simulated Checkpoint-Computer error 5.' }
    if (-not $script:SkipCreate) { Add-SimulatedPoint $Description }
}
function Start-Sleep { param([int]$Seconds); $script:SleepCalls++ }
function Get-Service { param([string[]]$Name); @([pscustomobject]@{Name='VSS';Status='Stopped';StartType='Manual'}) }
function Get-ScheduledTask { param([string]$TaskPath,[string]$TaskName); $t=@($script:Tasks | Where-Object {$_.Path -eq $TaskPath -and $_.Name -eq $TaskName}); if(-not $t.Count){throw 'Task not found.'}; return [pscustomobject]@{TaskPath=$t[0].Path;TaskName=$t[0].Name;State=$t[0].State} }
function Disable-ScheduledTask { param([string]$TaskPath,[string]$TaskName); $t=@($script:Tasks | Where-Object {$_.Path -eq $TaskPath -and $_.Name -eq $TaskName}); if(-not $t.Count){throw 'Task not found.'}; $t[0].State='Disabled' }
function Enable-ScheduledTask { param([string]$TaskPath,[string]$TaskName); $t=@($script:Tasks | Where-Object {$_.Path -eq $TaskPath -and $_.Name -eq $TaskName}); if(-not $t.Count){throw 'Task not found.'}; $t[0].State='Ready' }
function Export-ScheduledTask { param([string]$TaskPath,[string]$TaskName); return '<Task xmlns="test"/>' }
function Get-WinEvent { param($FilterHashtable,[int]$MaxEvents); throw 'Event log access prohibited in tests.' }
function Enable-ComputerRestore { param([string]$Drive); $script:EnableCalls++; if ($script:FailEnable) { throw 'Simulated system protection failure.' } }
function Invoke-CimMethod {
    param([string]$Namespace,[string]$ClassName,[string]$MethodName,$Arguments)
    if ($Namespace -ne 'root/default' -or $ClassName -ne 'SystemRestore' -or $MethodName -ne 'CreateRestorePoint') { throw 'Unexpected CIM call.' }
    if ($Arguments.EventType -eq 101) {
        $script:EndCalls++
        $endCode=0; if ($script:FailEnd) { $endCode=5 }
        return [pscustomobject]@{ReturnValue=$endCode}
    }
    if ($Arguments.EventType -ne 100) { throw 'Unexpected restore lifecycle event.' }
    $script:RequestedDescription=$Arguments.Description
    if (-not $script:SkipCreate -and -not $script:FailCheckpoint -and -not $script:FailCimCreation) {
        if ($script:CreateAfterPolls -gt 0) { $script:PendingPoint=$Arguments.Description }
        else { Add-SimulatedPoint $Arguments.Description }
    }
    $code=0; if ($script:FailCheckpoint -or $script:FailCimCreation) { $code=5 }
    return [pscustomobject]@{ReturnValue=$code}
}
function Confirm-Word { param([string]$Message,[string]$Word); if ($Word -eq 'MANUAL') { return $script:ConfirmManual }; return $script:Confirm }
function Read-Host {
    param([string]$Prompt)
    if ($Prompt -like 'Pulsa Enter tras CREAR*' -and $script:CreateManual) { Add-SimulatedPoint $script:RequestedDescription }
    if ($script:Inputs.Count -eq 0) { throw ('Unexpected prompt: ' + $Prompt) }
    return $script:Inputs.Dequeue()
}
function Get-SystemInfo { return [pscustomobject]@{BuildNumber='22631';ProductType=1} }
function Get-AppxPackage { $script:Apps }
function Remove-AppxPackage {
    param([string]$Package)
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    if (-not @($saved.RemovedApps | Where-Object { $_.PackageFullName -eq $Package -and $_.State -eq 'Pending' }).Count) { throw 'App removal not journaled first.' }
    $script:RemovalCalls++
    $script:Apps=@($script:Apps | Where-Object { $_.PackageFullName -ne $Package })
    if ($script:DisappearAfterRemoval) { $script:Points=@() }
}
function Get-PowerGuid { return $script:PowerGuid }
function Set-PowerGuid { param([string]$Guid); $script:PowerWrites++; $script:PowerGuid=$Guid }
function Get-CimInstance {
    param([string]$ClassName,[string]$Namespace)
    if ($ClassName -eq 'SystemRestore' -and $Namespace -eq 'root/default') {
        if ($script:FailCimReader) { throw 'Simulated CIM reader failure.' }
        $script:Points; return
    }
    if ($ClassName -eq 'Win32_Battery') { $script:Batteries; return }
    throw 'Unexpected CIM access prohibited in tests.'
}

function Assert-True([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message } }
function Assert-Throws([scriptblock]$Action,[string]$Pattern='') {
    $threw=$false
    try { & $Action } catch {
        $threw=$true
        if ($Pattern -and $_.Exception.Message -notmatch $Pattern) { throw ('Unexpected error: ' + $_.Exception.Message) }
    }
    if (-not $threw) { throw 'Expected a failure, but operation succeeded.' }
}
function Reset-Test {
    $script:FakeRegistry=@{}; $script:Writes=0; $script:RegistryCreates=0
    $script:VerifyJournal=$false; $script:JournalVerified=$false; $script:FailWrite=$false
    $script:Points=@(); $script:EnableCalls=0; $script:FailEnable=$false
    $script:SkipCreate=$false; $script:FailCheckpoint=$false; $script:Confirm=$true
    $script:ConfirmManual=$false; $script:CreateManual=$false; $script:FailCimCreation=$false
    $script:FailPrimaryReader=$false; $script:FailCimReader=$false
    $script:PendingPoint=$null; $script:PendingPolls=0; $script:CreateAfterPolls=0
    $script:ReaderCalls=0; $script:CheckpointCalls=0; $script:SleepCalls=0; $script:RequestedDescription=''
    $script:EndCalls=0; $script:FailEnd=$false
    $script:RestorePollAttempts=4; $script:RestorePollDelaySeconds=0
    $script:Inputs=New-Object 'System.Collections.Generic.Queue[string]'
    $script:Apps=@(); $script:RemovalCalls=0; $script:DisappearAfterRemoval=$false; $script:Batteries=@()
    $script:PowerGuid='381b4222-f694-41f0-9685-ff5bb260df2e'; $script:PowerWrites=0
    $script:MockRelease=$null; $script:MockBytes=$null; $script:LaunchCalls=0; $script:LastLaunch=$null
    $script:Session=$null; $script:SessionFile=$null
    $script:FaseState=$null; $script:FaseFile=$null
    $script:StepIndex=0; $script:StepTotal=0; $script:RunStart=$null
    $script:Tasks=@([pscustomobject]@{Path='\Microsoft\Windows\Application Experience\';Name='ProgramDataUpdater';State='Ready'})
    $script:DataRoot=Join-Path $WorkRoot ([guid]::NewGuid().ToString('N'))
    Initialize-Data
    Reset-V2Mocks
}
function Add-FakeReg([string]$Id,$Value,[string]$Kind='DWord') {
    $s=$script:Settings[$Id]
    if (-not $script:FakeRegistry.ContainsKey($s.Path)) { $script:FakeRegistry[$s.Path]=New-Object PulsoFakeRegistryKey }
    $script:FakeRegistry[$s.Path].Values[$s.Name]=$Value
    $script:FakeRegistry[$s.Path].Kinds[$s.Name]=[Microsoft.Win32.RegistryValueKind]::$Kind
}
function Test-Case([string]$Name,[scriptblock]$Body) {
    Reset-Test
    try { & $Body; $script:Results.Add([pscustomobject]@{Name=$Name;Passed=$true;Error=$null}); Write-Host ('PASS: ' + $Name) -ForegroundColor Green }
    catch { $script:Results.Add([pscustomobject]@{Name=$Name;Passed=$false;Error=$_.Exception.Message}); Write-Host ('FAIL: ' + $Name + ': ' + $_.Exception.Message) -ForegroundColor Red; Write-Host $_.ScriptStackTrace; Write-Host $_.InvocationInfo.PositionMessage }
}

function Reset-V2Mocks {
    $script:FakeEffects=@{};foreach($name in $script:UiNames){$script:FakeEffects[$name]=$true};$script:FakeEffects['TooltipFade']=$false
    $script:UiWrites=0;$script:UiJournalVerified=$false;$script:FailUi=$false;$script:DropProtectionOnUI=$false
    $script:TestTargets=@();$script:OldLocations=@();$script:PendingReboot=$false;$script:FakeProcesses=@();$script:LastCleanupNames=@();$script:VirtualOldPresent=$false;$script:ConfirmOldDeletion=$true
    $script:RecallState='Disabled';$script:RecallDisables=0;$script:DeliveryDeletes=0;$script:RecallRequestsReboot=$false
    $script:WifiSteps=0;$script:ServiceSteps=0;$script:StorageSteps=0
    $script:NativeCalls=New-Object 'System.Collections.Generic.List[string]';$script:FailNativeAction=''
    $script:CleanupFlagName='';$script:CleanupFlagPaths=@();$script:LastArguments=@()
    $script:MockHandlers=@()
    foreach($name in @('Temporary Files','Previous Installations','Update Cleanup','Thumbnail Cache','DownloadsFolder','Recycle Bin','System error minidump files')){
        $rp=$script:VolumeCacheRoot+'\'+$name
        $script:FakeRegistry[$rp]=New-Object PulsoFakeRegistryKey
        $script:MockHandlers+=@([pscustomobject]@{Name=$name;Path=$rp})
    }
}
function Get-WindowsCapabilities { return [pscustomobject]@{Build=26100;UBR=5000;Edition='Professional';PolicyEdition=$true;RecallPolicy=$true;PaintPolicy=$true;ClickPolicy=$false} }
function Get-CleanupTargets {$script:TestTargets}
function Get-OldWindowsLocations {$script:OldLocations}
function Get-CleanupHandlers {$script:MockHandlers}
function Test-PendingReboot {return $script:PendingReboot}
function Get-UiEffect {param([string]$Name);return $script:FakeEffects[$Name]}
function Set-UiEffect {
    param([string]$Name,[bool]$Enabled)
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    if(-not @($saved.UiOriginal | Where-Object {$_.Name -eq $Name}).Count){throw 'UI state not saved before API setter.'}
    $script:UiJournalVerified=$true
    if($script:FailUi){throw 'Simulated UI setter failure.'}
    $script:UiWrites++;$script:FakeEffects[$Name]=$Enabled
    if($script:DropProtectionOnUI){$script:Points=@()}
    Add-FakeReg 'UserMask' ([byte[]]@(0,0,0,0,0,0,0,0)) 'Binary'
    if($Name -eq 'MinimizeAnimation'){Add-FakeReg 'Animation' $(if($Enabled){'1'}else{'0'}) 'String'}
}
function Get-Process {param([string]$Name,[int]$Id);if($script:FakeProcesses -contains $Name){return [pscustomobject]@{Name=$Name}}}
function Get-ItemProperty {
    param([string]$LiteralPath,[string]$Path,[string[]]$Name)
    $p=$LiteralPath;if(-not $p){$p=$Path}
    if(Is-Reg $p){
        if(-not $script:FakeRegistry.ContainsKey($p)){throw 'Fake registry key unavailable.'}
        $values=@{};foreach($n in $script:FakeRegistry[$p].Values.Keys){$values[$n]=$script:FakeRegistry[$p].Values[$n]}
        return [pscustomobject]$values
    }
    throw 'Unexpected property access prohibited in tests.'
}
function Get-WindowsOptionalFeature {param([switch]$Online,[string]$FeatureName);if($script:RecallState){return [pscustomobject]@{FeatureName='Recall';State=$script:RecallState}}}
function Disable-WindowsOptionalFeature {param([switch]$Online,[string]$FeatureName,[switch]$NoRestart);Assert-Protection;if($FeatureName -ne 'Recall' -or -not $NoRestart){throw 'Bad Recall disable arguments.'};$script:RecallDisables++;$script:RecallState='Disabled';if($script:RecallRequestsReboot){$script:PendingReboot=$true};return [pscustomobject]@{RestartNeeded=$true}}
function Delete-DeliveryOptimizationCache {param([switch]$Force);Assert-Protection;if(-not $Force){throw 'Missing Force.'};$script:DeliveryDeletes++}
function Invoke-WindowsNative {
    param([string]$Action,[int]$ProfileId=0)
    Assert-Protection;$script:NativeCalls.Add($Action)
    if($script:FailNativeAction -eq $Action){throw 'Simulated native command failure.'}
    if($Action -eq 'PreviousInstallationUI'){
        Assert-OwnedCleanupProfile 'PreviousInstallationUI'
        if($script:ConfirmOldDeletion){$script:VirtualOldPresent=$false}
    }
    if($Action -eq 'Cleanmgr'){
        Assert-OwnedCleanupProfile 'Cleanmgr' $ProfileId
        $flag='StateFlags'+$ProfileId
        foreach($h in $script:MockHandlers){
            $k=$script:FakeRegistry[$h.Path]
            if($k.GetValueNames() -contains $flag -and $k.Values[$flag] -eq 2){$script:LastCleanupNames+=$h.Name}
            if($h.Name -in @('DownloadsFolder','Recycle Bin','System error minidump files') -and $k.GetValueNames() -contains $flag){throw 'Forbidden cleanup category selected.'}
        }
    }
    return 'Windows native command simulated; no Windows optimization executed.'
}

# Los pasos que hablan con el equipo real (servicios, adaptador WiFi, netsh, papelera,
# pagefile) se sustituyen por dobles: las pruebas no deben cambiar este Windows.
function Invoke-WifiAdapter { Assert-Protection; $script:WifiSteps++; return 'WiFi: adaptador simulado; no se toco ningun adaptador.' }
function Invoke-WifiPower { Assert-Protection; $script:WifiSteps++; return 'WiFi: energia simulada; no se cambio ningun valor de energia.' }
function Invoke-WifiDns { Assert-Protection; $script:WifiSteps++; return 'WiFi: DNS simulado; se mantiene el actual.' }
function Invoke-WifiStack { Assert-Protection; $script:WifiSteps++; return 'WiFi: latencia y Nagle simulados; no se ejecuto netsh.' }
function Invoke-ServicesTuning { Assert-Protection; $script:ServiceSteps++; return 'Servicios simulados; no se deshabilito ninguno.' }
function Invoke-StorageTuning { Assert-Protection; $script:StorageSteps++; return 'Almacenamiento simulado; pagefile y papelera sin cambios.' }

Test-Case 'Missing protection blocks modifications' {
    Assert-Throws { Set-SavedSetting 'Transparency' } 'BLOQUEADO'
    Assert-True ($script:Writes -eq 0) 'An unprotected write occurred.'
}
Test-Case 'Cancelled protection changes nothing' {
    $script:Confirm=$false; Prepare-Protection
    Assert-True ($script:EnableCalls -eq 0 -and $script:Writes -eq 0 -and -not $script:Session) 'Cancellation changed state.'
}
Test-Case 'New restore point is verified and frequency absent stays absent' {
    Prepare-Protection; Assert-Protection
    Assert-True ($script:Session.Status -eq 'Protected') 'No protected session.'
    Assert-True (-not (Get-RegState $script:Settings.RestoreFrequency.Path $script:Settings.RestoreFrequency.Name).Existed) 'Frequency was not restored to absent.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:DataRoot 'restore-frequency-recovery.json'))) 'Recovery file remains.'
}
Test-Case 'Existing restore frequency is preserved exactly' {
    Add-FakeReg 'RestoreFrequency' 120 'DWord'; Prepare-Protection
    $s=Get-RegState $script:Settings.RestoreFrequency.Path $script:Settings.RestoreFrequency.Name
    Assert-True ($s.Value -eq 120 -and $s.Kind -eq 'DWord') 'Original frequency lost.'
}
Test-Case 'Checkpoint failure blocks session and restores frequency' {
    Add-FakeReg 'RestoreFrequency' 1440 'DWord'; $script:FailCheckpoint=$true
    Assert-Throws { Prepare-Protection } 'error 5'
    Assert-True (-not $script:Session) 'Failed checkpoint enabled changes.'
    Assert-True ((Get-RegState $script:Settings.RestoreFrequency.Path $script:Settings.RestoreFrequency.Name).Value -eq 1440) 'Frequency lost on failure.'
}
Test-Case 'Missing new checkpoint is not silently accepted' {
    $script:SkipCreate=$true; Assert-Throws { Prepare-Protection } 'no muestra'
    Assert-True (-not $script:Session) 'Unverified protection was accepted.'
}
Test-Case 'Enable failure restores bootstrap state' {
    $script:FailEnable=$true; Assert-Throws { Prepare-Protection } 'protection failure'
    Assert-True (-not $script:Session) 'Enable failure protected the app.'
    Assert-True (-not (Get-RegState $script:Settings.RestoreFrequency.Path $script:Settings.RestoreFrequency.Name).Existed) 'Unexpected frequency remains.'
}
Test-Case 'Disappeared checkpoint blocks later writes' {
    Prepare-Protection; $script:Points=@(); $previousWrites=$script:Writes
    Assert-Throws { Set-SavedSetting 'Transparency' } 'ya no existe'
    Assert-True ($script:Writes -eq $previousWrites) 'Write occurred without a surviving checkpoint.'
}
Test-Case 'Cross-user checkpoint cannot authorize changes' {
    Prepare-Protection; $script:Session.UserSid='other-user'
    Assert-Throws { Set-SavedSetting 'Transparency' } 'no corresponde'
}
Test-Case 'Original registry value is persisted before modification' {
    Prepare-Protection; Add-FakeReg 'Transparency' 1 'DWord'; $script:VerifyJournal=$true
    Set-SavedSetting 'Transparency'
    Assert-True $script:JournalVerified 'Journal was not checked.'
    Assert-True ($script:Session.Registry[0].Original.Value -eq 1) 'Original value lost.'
    Assert-True ($script:Session.Registry[0].State -eq 'Applied') 'Write not marked applied.'
}
Test-Case 'Reapplying does not replace the original baseline' {
    Prepare-Protection; Add-FakeReg 'Transparency' 1 'DWord'
    Set-SavedSetting 'Transparency'; Set-SavedSetting 'Transparency'
    Assert-True (@($script:Session.Registry).Count -eq 1) 'Duplicate original was recorded.'
    Assert-True ($script:Session.Registry[0].Original.Value -eq 1) 'Original was overwritten.'
}
Test-Case 'Existing key is not recreated or unrelated values changed' {
    Add-FakeReg 'Transparency' 1 'DWord'; $s=$script:Settings.Transparency
    $script:FakeRegistry[$s.Path].Values['Keep']='untouched'
    $script:FakeRegistry[$s.Path].Kinds['Keep']=[Microsoft.Win32.RegistryValueKind]::String
    Write-Reg $s.Path $s.Name $s.Kind $s.Value
    Assert-True ($script:RegistryCreates -eq 0 -and $script:FakeRegistry[$s.Path].Values['Keep'] -eq 'untouched') 'Existing registry key was recreated.'
}
Test-Case 'New value can be reverted to absence' {
    Prepare-Protection; Set-SavedSetting 'Transparency'
    $original=$script:Session.Registry[0].Original; Restore-Reg $original
    Assert-True (-not (Get-RegState $original.Path $original.Name).Existed) 'New value still exists.'
}
Test-Case 'String registry type and value are restored' {
    Add-FakeReg 'Animation' '1' 'String'; $s=$script:Settings.Animation; $original=Get-RegState $s.Path $s.Name
    Write-Reg $s.Path $s.Name $s.Kind $s.Value; Restore-Reg $original
    $now=Get-RegState $s.Path $s.Name
    Assert-True ($now.Kind -eq 'String' -and $now.Value -eq '1') 'String type/value not restored.'
}
Test-Case 'Binary and multistring original values survive JSON roundtrip' {
    $s=$script:Settings.Transparency
    foreach ($kind in @('Binary','MultiString','ExpandString','QWord')) {
        $value=switch ($kind) { 'Binary' {[byte[]]@(0,1,255)} 'MultiString' {[string[]]@('one','two')} 'ExpandString' {'%USERPROFILE%\original'} 'QWord' {[long]4294967296} }
        Add-FakeReg 'Transparency' $value $kind; $original=Get-RegState $s.Path $s.Name
        $original=ConvertFrom-Json (ConvertTo-Json -InputObject $original -Depth 10)
        Write-Reg $s.Path $s.Name 'DWord' 0; Restore-Reg $original
        $now=Get-RegState $s.Path $s.Name
        Assert-True ($now.Kind -eq $kind -and (ConvertTo-Json -InputObject $now.Value -Compress) -eq (ConvertTo-Json -InputObject $value -Compress)) ('Roundtrip failed: ' + $kind)
    }
}
Test-Case 'Failed registry write retains a pending original' {
    Prepare-Protection; Add-FakeReg 'Transparency' 1 'DWord'; $script:FailWrite=$true
    Assert-Throws { Set-SavedSetting 'Transparency' } 'write failure'
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    Assert-True ($saved.Registry[0].Original.Value -eq 1 -and $saved.Registry[0].State -eq 'Pending') 'Partial failure lost its original.'
}
Test-Case 'Unknown and bootstrap settings cannot be applied as tweaks' {
    Prepare-Protection
    Assert-Throws { Set-SavedSetting 'Unknown' } 'desconocido'
    Assert-Throws { Set-SavedSetting 'RestoreFrequency' } 'desconocido'
    Assert-Throws { Restore-Reg ([pscustomobject]@{Path='HKLM:\SOFTWARE\Unlisted';Name='bad';Existed=$true;Kind='DWord';Value=0}) } 'lista permitida'
}
Test-Case 'Invalid power GUID is rejected before any native command' {
    Assert-Throws { & $realSetPower 'not-a-guid' } 'invalido'
}
Test-Case 'Battery-powered laptop blocks high performance' {
    Prepare-Protection; $script:Inputs.Enqueue('2'); $script:Batteries=@([pscustomobject]@{BatteryStatus=1})
    Assert-Throws { Configure-Power } 'conecta'
    Assert-True ($script:PowerWrites -eq 0) 'Changed power plan on battery.'
}
Test-Case 'Power plan original is captured before changing' {
    Prepare-Protection; $script:Inputs.Enqueue('2'); Configure-Power
    Assert-True ($script:Session.PowerOriginal -eq '381b4222-f694-41f0-9685-ff5bb260df2e') 'Original power plan lost.'
    Assert-True ($script:PowerGuid -eq '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') 'New plan not set.'
}
Test-Case 'Optional apps whitelist preserves essential apps and games' {
    $script:Apps=@(
        [pscustomobject]@{Name='Microsoft.BingNews';PackageFullName='news-test';NonRemovable=$false},
        [pscustomobject]@{Name='Microsoft.WindowsStore';PackageFullName='store-test';NonRemovable=$false},
        [pscustomobject]@{Name='Microsoft.XboxGamingOverlay';PackageFullName='xbox-test';NonRemovable=$false},
        [pscustomobject]@{Name='Microsoft.BingWeather';PackageFullName='weather-test';NonRemovable=$true}
    )
    $optional=@(Get-OptionalApps)
    Assert-True ($optional.Count -eq 1 -and $optional[0].Name -eq 'Microsoft.BingNews') 'Whitelist included a protected app.'
}
Test-Case 'Invalid app selection does not remove anything' {
    Prepare-Protection; $script:Apps=@([pscustomobject]@{Name='Microsoft.BingNews';PackageFullName='news-test';NonRemovable=$false})
    $script:Inputs.Enqueue('1,999'); Assert-Throws { Remove-OptionalApps } 'invalida'
    Assert-True ($script:RemovalCalls -eq 0) 'Invalid selection removed an app.'
}
Test-Case 'Selected app removal is journaled and verified' {
    Prepare-Protection; $script:Apps=@([pscustomobject]@{Name='Microsoft.BingNews';PackageFullName='news-test';NonRemovable=$false})
    $script:Inputs.Enqueue('1,1'); Remove-OptionalApps
    Assert-True ($script:RemovalCalls -eq 1 -and $script:Session.RemovedApps[0].State -eq 'Removed') 'App removal was not deduplicated/verified.'
}
Test-Case 'Rollback restores original and invalidates active baseline' {
    Prepare-Protection; Add-FakeReg 'Transparency' 1 'DWord'; Set-SavedSetting 'Transparency'
    $file=$script:SessionFile; $script:Inputs.Enqueue('1'); Undo-Session
    Assert-True (-not $script:Session) 'Old baseline remains active.'
    $saved=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    Assert-True ($saved.Status -eq 'Reverted' -and $saved.Registry[0].State -eq 'Reverted') 'Rollback not saved.'
    Assert-True ((Get-RegState $script:Settings.Transparency.Path $script:Settings.Transparency.Name).Value -eq 1) 'Original value not restored.'
}
Test-Case 'Interrupted checkpoint recovers original frequency first' {
    $s=$script:Settings.RestoreFrequency; Add-FakeReg 'RestoreFrequency' 360 'DWord'; $state=Get-RegState $s.Path $s.Name
    Save-Json (Join-Path $script:DataRoot 'restore-frequency-recovery.json') ([pscustomobject]@{Computer=$env:COMPUTERNAME;State=$state})
    Write-Reg $s.Path $s.Name 'DWord' 0; Repair-RestoreFrequency
    Assert-True ((Get-RegState $s.Path $s.Name).Value -eq 360) 'Interrupted frequency not recovered.'
}
Test-Case 'Temp preview includes only old normal files' {
    $root=Join-Path $script:DataRoot 'TempTest'; [void](New-Item -ItemType Directory -Path $root)
    $old=Join-Path $root 'old.tmp'; $recent=Join-Path $root 'recent.tmp'
    [IO.File]::WriteAllText($old,'old'); [IO.File]::WriteAllText($recent,'recent')
    [IO.File]::SetLastWriteTime($old,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($old,(Get-Date).AddDays(-10))
    $candidates=@(Get-SafeTempCandidates $root (Get-Date).AddDays(-7))
    Assert-True ($candidates.Count -eq 1 -and $candidates[0].Name -eq 'old.tmp') 'Preview included a recent/nonfile entry.'
    Assert-True ((Test-Path -LiteralPath $old) -and (Test-Path -LiteralPath $recent)) 'Preview deleted something.'
}
Test-Case 'Temp traversal ignores a junction to another folder' {
    $root=Join-Path $script:DataRoot 'TempJunction'; $outside=Join-Path $script:DataRoot 'Outside'
    [void](New-Item -ItemType Directory -Path $root); [void](New-Item -ItemType Directory -Path $outside)
    $old=Join-Path $outside 'do-not-delete.tmp'; [IO.File]::WriteAllText($old,'preserve')
    [IO.File]::SetLastWriteTime($old,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($old,(Get-Date).AddDays(-10))
    [void](Microsoft.PowerShell.Management\New-Item -ItemType Junction -Path (Join-Path $root 'link') -Value $outside)
    $candidates=@(Get-SafeTempCandidates $root (Get-Date).AddDays(-7))
    Assert-True ($candidates.Count -eq 0) 'Traversal followed a junction.'
    Assert-True (Test-Path -LiteralPath $old) 'File outside Temp disappeared.'
}
Test-Case 'Temp root itself cannot be a junction' {
    $outside=Join-Path $script:DataRoot 'OutsideRoot'; [void](New-Item -ItemType Directory -Path $outside)
    $link=Join-Path $script:DataRoot 'RootLink'; [void](Microsoft.PowerShell.Management\New-Item -ItemType Junction -Path $link -Value $outside)
    Assert-Throws { @(Get-SafeTempCandidates $link (Get-Date).AddDays(-7)) } 'normal'
}

Test-Case 'App batch stops if checkpoint disappears after first removal' {
    Prepare-Protection
    $script:Apps=@([pscustomobject]@{Name='Microsoft.BingNews';PackageFullName='news-test';NonRemovable=$false},[pscustomobject]@{Name='Microsoft.BingWeather';PackageFullName='weather-test';NonRemovable=$false})
    $script:DisappearAfterRemoval=$true; $script:Inputs.Enqueue('TODOS')
    Assert-Throws { Remove-OptionalApps } 'ya no existe'
    Assert-True ($script:RemovalCalls -eq 1) 'Batch continued without checkpoint.'
}
Test-Case 'Atomic journal replacement keeps valid previous JSON' {
    $file=Join-Path $script:DataRoot 'atomic.json'
    Save-Json $file ([pscustomobject]@{Value=1}); Save-Json $file ([pscustomobject]@{Value=2})
    $now=Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $previous=Get-Content -LiteralPath ($file+'.previous') -Raw | ConvertFrom-Json
    Assert-True ($now.Value -eq 2 -and $previous.Value -eq 1) 'Atomic replacement lost the previous document.'
}
Test-Case 'Native cleaner deletes old normal file through its handle' {
    Initialize-NativeCleaner
    $root=Join-Path $script:DataRoot 'Native'; [void](New-Item -ItemType Directory -Path $root)
    $file=Join-Path $root 'old.tmp'; [IO.File]::WriteAllText($file,'old')
    [IO.File]::SetLastWriteTime($file,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($file,(Get-Date).AddDays(-10))
    $handle=[PulsoPC.NativeTempCleaner]::OpenRoot($root)
    try {
        $bytes=0L; $reason=''
        $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$root,$file,(Get-Date).AddDays(-7).ToUniversalTime().ToFileTimeUtc(),[ref]$bytes,[ref]$reason)
        Assert-True $ok ('Native deletion failed: '+$reason)
        Assert-True ($bytes -eq 3 -and -not (Test-Path -LiteralPath $file)) 'Wrong deleted bytes or file remains.'
    } finally { $handle.Dispose() }
}
Test-Case 'Native cleaner preserves recent and concurrently written files' {
    Initialize-NativeCleaner
    $root=Join-Path $script:DataRoot 'NativeRecent'; [void](New-Item -ItemType Directory -Path $root)
    $file=Join-Path $root 'recent.tmp'; [IO.File]::WriteAllText($file,'preserve')
    $handle=[PulsoPC.NativeTempCleaner]::OpenRoot($root)
    try {
        $bytes=0L; $reason=''
        $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$root,$file,(Get-Date).AddDays(-7).ToUniversalTime().ToFileTimeUtc(),[ref]$bytes,[ref]$reason)
        Assert-True (-not $ok -and (Test-Path -LiteralPath $file)) 'Recent file was deleted.'
        [IO.File]::SetLastWriteTime($file,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($file,(Get-Date).AddDays(-10))
        $writer=[IO.File]::Open($file,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
        try {
            $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$root,$file,(Get-Date).AddDays(-7).ToUniversalTime().ToFileTimeUtc(),[ref]$bytes,[ref]$reason)
            Assert-True (-not $ok -and (Test-Path -LiteralPath $file)) 'Open writable file was deleted.'
        } finally { $writer.Dispose() }
    } finally { $handle.Dispose() }
}
Test-Case 'Native cleaner rejects candidate through an outside junction' {
    Initialize-NativeCleaner
    $root=Join-Path $script:DataRoot 'NativeLink'; $outside=Join-Path $script:DataRoot 'External'
    [void](New-Item -ItemType Directory -Path $root); [void](New-Item -ItemType Directory -Path $outside)
    $file=Join-Path $outside 'outside.tmp'; [IO.File]::WriteAllText($file,'preserve')
    [IO.File]::SetLastWriteTime($file,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($file,(Get-Date).AddDays(-10))
    $link=Join-Path $root 'link'; [void](Microsoft.PowerShell.Management\New-Item -ItemType Junction -Path $link -Value $outside)
    $handle=[PulsoPC.NativeTempCleaner]::OpenRoot($root)
    try {
        $bytes=0L; $reason=''
        $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$root,(Join-Path $link 'outside.tmp'),(Get-Date).AddDays(-7).ToUniversalTime().ToFileTimeUtc(),[ref]$bytes,[ref]$reason)
        Assert-True (-not $ok -and (Test-Path -LiteralPath $file)) ('Outside file was deleted: '+$reason)
    } finally { $handle.Dispose() }
}
Test-Case 'Native cleaner rejects hardlinked temporary files' {
    Initialize-NativeCleaner
    $root=Join-Path $script:DataRoot 'NativeHard'; [void](New-Item -ItemType Directory -Path $root)
    $file=Join-Path $root 'original.tmp'; [IO.File]::WriteAllText($file,'preserve')
    [IO.File]::SetLastWriteTime($file,(Get-Date).AddDays(-10)); [IO.File]::SetLastAccessTime($file,(Get-Date).AddDays(-10))
    $link=Join-Path $root 'hard.tmp'; [void](Microsoft.PowerShell.Management\New-Item -ItemType HardLink -Path $link -Value $file)
    $handle=[PulsoPC.NativeTempCleaner]::OpenRoot($root)
    try {
        $bytes=0L; $reason=''
        $ok=[PulsoPC.NativeTempCleaner]::TryDelete($handle,$root,$link,(Get-Date).AddDays(-7).ToUniversalTime().ToFileTimeUtc(),[ref]$bytes,[ref]$reason)
        Assert-True (-not $ok -and (Test-Path -LiteralPath $file) -and (Test-Path -LiteralPath $link)) 'Hardlinked file was deleted.'
    } finally { $handle.Dispose() }
}


Test-Case 'Delayed point is polled instead of immediately rejected' {
    $script:CreateAfterPolls=3
    Prepare-Protection; Assert-Protection
    Assert-True ($script:PendingPolls -eq 3 -and $script:SleepCalls -eq 2) 'Delayed point was not awaited.'
    Assert-True ($script:CheckpointCalls -eq 0) 'Fallback ran unnecessarily.'
}
Test-Case 'Secondary reader verifies point when primary reader fails' {
    $script:FailPrimaryReader=$true
    Prepare-Protection; Assert-Protection
    Assert-True ($script:Session.Status -eq 'Protected') 'CIM reader fallback failed.'
}
Test-Case 'Primary reader works when direct CIM reader fails' {
    $script:FailCimReader=$true
    Prepare-Protection; Assert-Protection
    Assert-True ($script:Session.Status -eq 'Protected') 'Primary reader fallback failed.'
}
Test-Case 'Both failed readers block before changing protection settings' {
    $script:FailPrimaryReader=$true; $script:FailCimReader=$true
    Assert-Throws { Prepare-Protection } 'No se pudo consultar'
    Assert-True ($script:EnableCalls -eq 0 -and $script:Writes -eq 0 -and -not $script:Session) 'Unreadable restore state changed Windows.'
}
Test-Case 'Official Checkpoint-Computer fallback is verified' {
    $script:FailCimCreation=$true
    Prepare-Protection; Assert-Protection
    Assert-True ($script:CheckpointCalls -eq 1 -and $script:Session.Status -eq 'Protected') 'Official cmdlet fallback failed.'
}
Test-Case 'Success without a visible point stays blocked and saves diagnostics' {
    $script:SkipCreate=$true
    Assert-Throws { Prepare-Protection } 'no muestra'
    Assert-True (-not $script:Session) 'Success code alone unlocked changes.'
    $reports=@(Get-ChildItem -LiteralPath $script:DataRoot -Filter 'restauracion-diagnostico-*.txt')
    Assert-True ($reports.Count -eq 1) 'Missing diagnostic report.'
    Assert-True (-not (Get-RegState $script:Settings.RestoreFrequency.Path $script:Settings.RestoreFrequency.Name).Existed) 'Frequency left modified after timeout.'
}
Test-Case 'Manual freshly created point must match the requested name' {
    $script:SkipCreate=$true; $script:ConfirmManual=$true; $script:CreateManual=$true; $script:Inputs.Enqueue('')
    Prepare-Protection; Assert-Protection
    Assert-True ($script:Session.RestoreDescription -eq $script:RequestedDescription) 'Manual point name mismatch.'
    Assert-True ($script:LaunchCalls -eq 2) 'Manual instructions/windows were not opened via mocks.'
}
Test-Case 'Manual cancellation does not unlock changes' {
    $script:SkipCreate=$true; $script:ConfirmManual=$true; $script:Inputs.Enqueue('')
    Assert-Throws { Prepare-Protection } 'no muestra'
    Assert-True (-not $script:Session) 'Manual cancellation unlocked changes.'
}
Test-Case 'Old or unrelated checkpoint is never used as protection' {
    $script:Points=@([pscustomobject]@{SequenceNumber=500;Description='Existing other point'})
    $script:SkipCreate=$true
    Assert-Throws { Prepare-Protection } 'no muestra'
    Assert-True (-not $script:Session) 'An unrelated checkpoint unlocked changes.'
    $script:Points=@([pscustomobject]@{SequenceNumber=500;Description='Requested name'})
    $p=Wait-RestorePoint 'Requested name' 500
    Assert-True (-not $p) 'A point at/before baseline was accepted.'
}

Test-Case 'Successful CIM begin is paired with matching end event' {
    Prepare-Protection
    Assert-True ($script:EndCalls -eq 1) 'CIM event lifecycle not closed.'
    Assert-True ($script:CheckpointCalls -eq 0) 'CIM success needed unnecessary fallback.'
}
Test-Case 'Failed CIM end event invokes the verified official fallback' {
    $script:FailEnd=$true
    Prepare-Protection; Assert-Protection
    Assert-True ($script:EndCalls -eq 1 -and $script:CheckpointCalls -eq 1) 'End failure bypassed fallback.'
}
Test-Case 'Startup recovery precedes the menu (static guard)' {
    $definition=(Get-Command Start-App).ScriptBlock.ToString()
    $repairIndex=$definition.IndexOf('Repair-RestoreFrequency')
    $menuIndex=$definition.IndexOf('Show-Menu')
    Assert-True ($repairIndex -ge 0 -and $menuIndex -gt $repairIndex) 'Startup does not recover frequency before menu.'
}

Test-Case 'Production app contains no downloader or remote execution' {
    $sources=(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'PulsoPC.ps1') -Raw)+(Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Integrado.ps1') -Raw)
    Assert-True ($sources -notmatch 'Invoke-WebRequest|Invoke-RestMethod|Invoke-Expression|Download-Tool|Start-DownloadedTool') 'Remote tool system remains.'
}
Test-Case 'Native effects component compiles without calling its setters' {
    Initialize-Effects
    Assert-True ([bool]('PulsoPC.WindowsEffects' -as [type])) 'Effects helper did not compile.'
    Assert-True ($script:UiWrites -eq 0) 'Compilation changed a UI setting.'
}
Test-Case 'Profile defaults and saved exclusions are honored' {
    $p=Get-V2Profile;Assert-True ($p.WindowsOld -and $p.AI -and $p.Components) 'Missing default integrated categories.'
    $p.WindowsOld=$false;$p.AI=$false;Save-Json (Join-Path $script:DataRoot 'perfil-v2.json') $p
    $loaded=Get-V2Profile;Assert-True (-not $loaded.WindowsOld -and -not $loaded.AI) 'Saved exclusions lost.'
}
Test-Case 'Nonboolean profile settings are rejected' {
    Save-Json (Join-Path $script:DataRoot 'perfil-v2.json') ([pscustomobject]@{Schema=2;WindowsOld='false'})
    Assert-Throws {Get-V2Profile} 'booleano'
}
Test-Case 'Cancelled Apply All does not create protection or modify anything' {
    $script:Confirm=$false;Invoke-AllInOne
    Assert-True ($script:EnableCalls -eq 0 -and $script:Writes -eq 0 -and $script:UiWrites -eq 0 -and $script:NativeCalls.Count -eq 0) 'Cancellation changed Windows.'
}
Test-Case 'Apply All creates protection then runs integrated native plan' {
    Invoke-AllInOne
    Assert-True ($script:Session.Status -eq 'Protected' -and $script:EnableCalls -eq 1) 'All-in-one did not prepare protection.'
    Assert-True ($script:UiWrites -eq 10 -and $script:NativeCalls.Contains('Components') -and $script:NativeCalls.Contains('Cleanmgr') -and $script:NativeCalls.Contains('DiskOptimize')) 'Missing integrated operations.'
    Assert-True (@($script:Session.Steps | Where-Object {$_.State -in @('Failed','Blocked','Partial')}).Count -eq 0) 'Unexpected failure in mocked all-in-one.'
    Assert-True ((Test-Path -LiteralPath (Join-Path $script:DataRoot ('informe-'+$script:Session.Id+'.md')))) 'Final report missing.'
}
Test-Case 'Failed protection blocks every Apply All operation' {
    $script:FailCheckpoint=$true
    Assert-Throws {Invoke-AllInOne} 'no muestra'
    Assert-True ($script:UiWrites -eq 0 -and $script:NativeCalls.Count -eq 0 -and $script:RemovalCalls -eq 0) 'Apply All bypassed protection.'
}
Test-Case 'All visual originals are saved before API writes' {
    Prepare-Protection;Add-FakeReg 'Animation' '1' 'String';Add-FakeReg 'UserMask' ([byte[]]@(144,18,3,128,16,0,0,0)) 'Binary'
    Invoke-VisualEffects
    Assert-True ($script:UiJournalVerified -and @($script:Session.UiOriginal).Count -eq 10) 'API state was not journaled.'
    Assert-True (-not $script:Session.UiOriginal.Where({$_.Name -eq 'TooltipFade'})[0].Enabled) 'A false original effect was invented as true.'
    $entry=@($script:Session.Registry | Where-Object {$_.Id -eq 'Animation'})[0]
    Assert-True ($entry.Original.Value -eq '1') 'API write destroyed the original registry baseline.'
    Assert-True (@($script:FakeEffects.Values | Where-Object {$_}).Count -eq 0) 'An intended animation remains enabled.'
}
Test-Case 'Visual rollback restores exact API states and registry mask last' {
    Prepare-Protection;Add-FakeReg 'Animation' '1' 'String';$mask=[byte[]]@(144,18,3,128,16,0,0,0);Add-FakeReg 'UserMask' $mask 'Binary'
    Invoke-VisualEffects;$script:Inputs.Enqueue('1');Undo-Session
    Assert-True ($script:FakeEffects['MenuAnimation'] -and -not $script:FakeEffects['TooltipFade']) 'Individual API states not restored.'
    $s=$script:Settings.UserMask;$now=Get-RegState $s.Path $s.Name
    Assert-True ((ConvertTo-Json -InputObject $now.Value -Compress) -eq (ConvertTo-Json -InputObject $mask -Compress)) 'Exact original mask was not restored after API calls.'
}
Test-Case 'Failed visual setter retains recoverable pending originals' {
    Prepare-Protection;$script:FailUi=$true
    Assert-Throws {Invoke-VisualEffects} 'setter failure'
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    Assert-True ($saved.UiOriginal.Count -eq 10 -and $saved.Registry.Count -ge 2) 'Visual originals lost on failure.'
}
Test-Case 'Cleanmgr excludes personal files, recycle bin and diagnostics' {
    Prepare-Protection;[void](Invoke-SystemCleanup $false)
    Assert-True ($script:LastCleanupNames -notcontains 'Previous Installations') 'Global cleanup includes Windows.old.'
    Assert-True ($script:LastCleanupNames -notcontains 'DownloadsFolder' -and $script:LastCleanupNames -notcontains 'Recycle Bin' -and $script:LastCleanupNames -notcontains 'System error minidump files') 'Unsafe categories included.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:DataRoot 'cleanmgr-recovery.json'))) 'Cleanup profile not recovered.'
}
Test-Case 'Cleanmgr keeps existing profiles intact and restores its flags' {
    Prepare-Protection;$h=$script:MockHandlers[0];$k=$script:FakeRegistry[$h.Path];$k.Values['StateFlags9000']=2;$k.Kinds['StateFlags9000']=[Microsoft.Win32.RegistryValueKind]::DWord
    [void](Invoke-SystemCleanup $false)
    Assert-True ($k.Values['StateFlags9000'] -eq 2 -and -not ($k.GetValueNames() -contains 'StateFlags9001')) 'Existing profile was overwritten or temporary profile remains.'
    Assert-True ($script:LastCleanupNames -notcontains 'Previous Installations') 'Excluded Windows.old still selected.'
}
Test-Case 'Cleanmgr failure restores temporary registry profile in finally' {
    Prepare-Protection;$script:FailNativeAction='Cleanmgr'
    Assert-Throws {Invoke-SystemCleanup $false} 'native command failure'
    foreach($h in $script:MockHandlers){Assert-True (-not ($script:FakeRegistry[$h.Path].GetValueNames() -contains 'StateFlags9000')) 'Temporary cleanup flag remains.'}
    Assert-True (-not $script:CleanupFlagName) 'Active cleanup allowlist remains.'
}
Test-Case 'Remaining Windows.old is reported Partial, never force deleted' {
    Prepare-Protection;$script:VirtualOldPresent=$true;$script:ConfirmOldDeletion=$false
    Assert-Throws {Invoke-PreviousInstallationCleanup} '^PARTIAL:'
}
Test-Case 'Pending reboot blocks DISM and Windows.old cleanup' {
    Prepare-Protection;$script:PendingReboot=$true
    Assert-Throws {Invoke-ComponentCleanup} '^BLOCKED:'
    Assert-Throws {Invoke-SystemCleanup $true} '^BLOCKED:'
    Assert-True ($script:NativeCalls.Count -eq 0) 'A servicing operation ran with pending reboot.'
}
Test-Case 'Native DISM command has no ResetBase and cannot run arbitrary commands' {
    Prepare-Protection;[void](& $realWindowsNative 'Components')
    Assert-True ($script:LastArguments -contains '/StartComponentCleanup' -and $script:LastArguments -notcontains '/ResetBase' -and $script:LastArguments -contains '/NoRestart') 'Unsafe or missing DISM arguments.'
    $launches=$script:LaunchCalls;Assert-Throws {& $realWindowsNative 'Anything'} 'no permitido'
    Assert-True ($script:LaunchCalls -eq $launches) 'Arbitrary command launched.'
    Assert-Throws {& $realWindowsNative 'Cleanmgr' 5} 'no permitido'
}
Test-Case 'Drive optimization skips a laptop on battery' {
    Prepare-Protection;$script:Batteries=@([pscustomobject]@{BatteryStatus=1})
    $result=Invoke-DriveOptimization
    Assert-True ($result -match '^SKIPPED:' -and $script:NativeCalls.Count -eq 0) 'Drive optimization ran on battery.'
}
Test-Case 'Delivery cache uses Windows cmdlet with protection' {
    Assert-Throws {Invoke-DeliveryCleanup} 'BLOQUEADO'
    Prepare-Protection;[void](Invoke-DeliveryCleanup)
    Assert-True ($script:DeliveryDeletes -eq 1) 'Delivery cache command was not used.'
}
Test-Case 'AI policies are gated by edition, build and Insider support' {
    $homeCaps=[pscustomobject]@{Build=26100;UBR=5000;Edition='Core';PolicyEdition=$false;RecallPolicy=$false;PaintPolicy=$false;ClickPolicy=$false}
    $ids=@(Get-AiIds $homeCaps)
    Assert-True ($ids -notcontains 'RecallSnapshots' -and $ids -notcontains 'RecallAvailability' -and $ids -notcontains 'PaintCreator' -and $ids -notcontains 'ClickToDo') 'Unsupported Home/Insider policies included.'
    $pro=Get-WindowsCapabilities;$ids=@(Get-AiIds $pro)
    Assert-True ($ids -contains 'RecallSnapshots' -and $ids -contains 'PaintCreator' -and $ids -notcontains 'ClickToDo') 'Policy capability gates incorrect.'
}
Test-Case 'Recall is disabled through optional-feature API without reboot' {
    Prepare-Protection;$script:RecallState='Enabled';[void](Invoke-RecallRemoval)
    Assert-True ($script:RecallDisables -eq 1 -and $script:RecallState -eq 'Disabled') 'Recall feature API was not verified.'
    $script:RecallState='DisablePending';$result=Invoke-RecallRemoval
    Assert-True ($result -match '^SKIPPED:' -and $script:RecallDisables -eq 1) 'Pending Recall removal ran again.'
}
Test-Case 'Integrated app list includes Copilot but preserves Store and games' {
    $script:Apps=@([pscustomobject]@{Name='Microsoft.Copilot';PackageFullName='copilot-test';NonRemovable=$false},[pscustomobject]@{Name='Microsoft.BingNews';PackageFullName='news-test';NonRemovable=$false},[pscustomobject]@{Name='Microsoft.WindowsStore';PackageFullName='store-test';NonRemovable=$false},[pscustomobject]@{Name='Game.ActuallyPlayed';PackageFullName='game-test';NonRemovable=$false})
    $plan=New-IntegratedPlan (Get-V2Profile)
    Assert-True ($plan.Apps.Count -eq 2) 'All-in-one includes an unapproved app/game.'
    Prepare-Protection;[void](Remove-IntegratedApps $plan.Apps)
    Assert-True ($script:RemovalCalls -eq 2 -and $script:Apps.Count -eq 2) 'Integrated removal did not preserve essential/game packages.'
    Assert-Throws {Remove-IntegratedApps $script:Apps} 'lista permitida'
}
Test-Case 'Cache cleanup deletes only approved pattern in test folder' {
    Prepare-Protection;$root=Join-Path $script:DataRoot 'CachePattern';[void](New-Item -ItemType Directory -Path $root)
    $cache=Join-Path $root 'thumbcache_test.db';$save=Join-Path $root 'game-save.sav'
    foreach($file in @($cache,$save)){[IO.File]::WriteAllText($file,'preserve-or-cache');[IO.File]::SetLastWriteTime($file,(Get-Date).AddDays(-20));[IO.File]::SetLastAccessTime($file,(Get-Date).AddDays(-20))}
    $script:TestTargets=@([pscustomobject]@{Name='test thumbs';Root=$root;Days=7;Pattern='thumbcache_*.db';Process=@()})
    $preview=@(Get-CleanupPreview);Assert-True ($preview[0].Files.Count -eq 1) 'Pattern preview included personal data.'
    [void](Invoke-CacheCleanup $preview)
    Assert-True (-not (Test-Path -LiteralPath $cache) -and (Test-Path -LiteralPath $save)) 'Cleanup deleted a save file or failed to delete cache.'
}
Test-Case 'Running browser cache is skipped without killing process' {
    $root=Join-Path $script:DataRoot 'Browser';[void](New-Item -ItemType Directory -Path $root)
    $script:TestTargets=@([pscustomobject]@{Name='test browser';Root=$root;Days=3;Pattern='*';Process=@('fake-browser')});$script:FakeProcesses=@('fake-browser')
    $preview=@(Get-CleanupPreview)
    Assert-True ($preview[0].State -eq 'Skipped' -and $preview[0].Files.Count -eq 0) 'Open browser cache was selected.'
}
Test-Case 'Failed native step is reported and later independent steps can run' {
    Prepare-Protection;$script:FailNativeAction='Components'
    $plan=New-IntegratedPlan (Get-V2Profile);Execute-IntegratedPlan $plan
    Assert-True (@($script:Session.Steps | Where-Object {$_.Name -like 'DISM:*' -and $_.State -eq 'Failed'}).Count -eq 1) 'Native failure reported as success.'
    Assert-True ($script:NativeCalls.Contains('DiskOptimize')) 'Independent later step did not run.'
}
Test-Case 'Lost restore point aborts remaining plan and still saves report' {
    Prepare-Protection;$script:DropProtectionOnUI=$true
    $plan=New-IntegratedPlan (Get-V2Profile)
    Assert-Throws {Execute-IntegratedPlan $plan} 'ya no existe'
    Assert-True ($script:NativeCalls.Count -eq 0 -and (Test-Path -LiteralPath (Join-Path $script:DataRoot ('informe-'+$script:Session.Id+'.md')))) 'Lost protection ran native commands or lost report.'
}

Test-Case 'Global cleanmgr refuses Windows.old and any unowned profile' {
    Prepare-Protection
    Assert-Throws {Invoke-SystemCleanup $true} 'requiere'
    Assert-Throws {& $realWindowsNative 'Cleanmgr' 9000} 'perfil de limpieza propio'
    Assert-True ($script:LaunchCalls -eq 0) 'An unowned cleanup profile was launched.'
}
Test-Case 'Windows.old is scoped to system-drive Windows UI and checked afterwards' {
    Prepare-Protection;$script:VirtualOldPresent=$true
    [void](Invoke-PreviousInstallationCleanup)
    Assert-True (-not $script:VirtualOldPresent -and $script:NativeCalls.Contains('PreviousInstallationUI')) 'Native scoped cleanup not verified.'
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:DataRoot 'cleanmgr-recovery.json'))) 'Generic selection flags not recovered.'
    foreach($h in $script:MockHandlers){Assert-True (-not ($script:FakeRegistry[$h.Path].GetValueNames() -contains 'StateFlags')) 'Generic flag left changed.'}
}
Test-Case 'Windows.old UI restores exact prior selection flags even after cancellation' {
    Prepare-Protection;$script:VirtualOldPresent=$true;$script:ConfirmOldDeletion=$false
    $h=@($script:MockHandlers | Where-Object {$_.Name -eq 'Recycle Bin'})[0]
    $k=$script:FakeRegistry[$h.Path];$k.Values['StateFlags']=2;$k.Kinds['StateFlags']=[Microsoft.Win32.RegistryValueKind]::DWord
    Assert-Throws {Invoke-PreviousInstallationCleanup} '^PARTIAL:'
    Assert-True ($k.Values['StateFlags'] -eq 2) 'User generic cleanup selection was not restored.'
}
Test-Case 'Native servicing boundary repeats pending-reboot guard' {
    Prepare-Protection;$script:PendingReboot=$true
    Assert-Throws {& $realWindowsNative 'Components'} '^BLOCKED:'
    Assert-Throws {& $realWindowsNative 'Cleanmgr' 9000} '^BLOCKED:'
    Assert-Throws {& $realWindowsNative 'PreviousInstallationUI'} '^BLOCKED:'
    Assert-True ($script:LaunchCalls -eq 0) 'Boundary launched servicing with pending reboot.'
}
Test-Case 'Pending-reboot detector includes file rename and computer rename markers' {
    $sm='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager';$script:FakeRegistry[$sm]=New-Object PulsoFakeRegistryKey
    $script:FakeRegistry[$sm].Values['PendingFileRenameOperations']=[string[]]@('source','destination')
    Assert-True ([bool](& $realPendingReboot)) 'File rename marker not detected.'
    $script:FakeRegistry[$sm].Values.Clear()
    $a='HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName';$b='HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName'
    $script:FakeRegistry[$a]=New-Object PulsoFakeRegistryKey;$script:FakeRegistry[$a].Values['ComputerName']='before'
    $script:FakeRegistry[$b]=New-Object PulsoFakeRegistryKey;$script:FakeRegistry[$b].Values['ComputerName']='after'
    Assert-True ([bool](& $realPendingReboot)) 'Computer rename marker not detected.'
    $script:FakeRegistry[$b].Values['ComputerName']='before'
    Assert-True (-not [bool](& $realPendingReboot)) 'No-marker state falsely detected.'
}
Test-Case 'Interrupted cleanup profile is not recovered while cleanmgr is active' {
    Prepare-Protection
    $h=$script:MockHandlers[0];$state=[pscustomobject]@{Path=$h.Path;Name='StateFlags9000';KeyExisted=$true;Existed=$false;Kind=$null;Value=$null}
    Save-Json (Join-Path $script:DataRoot 'cleanmgr-recovery.json') ([pscustomobject]@{Computer=$env:COMPUTERNAME;Mode='Cleanmgr';Flag='StateFlags9000';Entries=@($state)})
    $script:FakeProcesses=@('cleanmgr')
    Assert-Throws {Restore-CleanupProfile} '^BLOCKED:'
    Assert-True (Test-Path -LiteralPath (Join-Path $script:DataRoot 'cleanmgr-recovery.json')) 'Active cleanup recovery record was removed.'
    $script:FakeProcesses=@();Restore-CleanupProfile
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:DataRoot 'cleanmgr-recovery.json'))) 'Inactive cleanup did not recover.'
}

Test-Case 'Unverifiable reboot registry state fails closed' {
    Assert-True ([bool](& $realPendingReboot)) 'Unreadable reboot metadata was treated as safe.'
}
Test-Case 'Cleanup boundary rejects mismatched IDs and injected unsafe categories' {
    Prepare-Protection
    $h=$script:MockHandlers[0];$state=[pscustomobject]@{Path=$h.Path;Name='StateFlags9000';KeyExisted=$true;Existed=$false;Kind=$null;Value=$null}
    Save-Json (Join-Path $script:DataRoot 'cleanmgr-recovery.json') ([pscustomobject]@{Computer=$env:COMPUTERNAME;Mode='Cleanmgr';Flag='StateFlags9000';Entries=@($state)})
    $script:CleanupFlagName='StateFlags9000';$script:CleanupFlagPaths=@($h.Path)
    Assert-Throws {& $realWindowsNative 'Cleanmgr' 9001} 'ajeno'
    $bad=@($script:MockHandlers | Where-Object {$_.Name -eq 'Recycle Bin'})[0]
    $script:FakeRegistry[$bad.Path].Values['StateFlags9000']=2;$script:FakeRegistry[$bad.Path].Kinds['StateFlags9000']=[Microsoft.Win32.RegistryValueKind]::DWord
    Assert-Throws {& $realWindowsNative 'Cleanmgr' 9000} 'categoria'
    Assert-True ($script:LaunchCalls -eq 0) 'An injected category/profile was launched.'
}

Test-Case 'Recall that requests reboot runs after all servicing cleanup' {
    Prepare-Protection;$script:RecallState='Enabled';$script:RecallRequestsReboot=$true
    Execute-IntegratedPlan (New-IntegratedPlan (Get-V2Profile))
    Assert-True ($script:NativeCalls.Contains('Components') -and $script:NativeCalls.Contains('Cleanmgr') -and $script:NativeCalls.Contains('DiskOptimize')) 'Recall reboot requirement prematurely blocked our own cleanup.'
    Assert-True ($script:Session.Steps[-1].Name -eq 'Componente opcional Recall' -and $script:PendingReboot) 'Recall is not the last potentially rebooting action.'
}

Test-Case 'Unrestorable original registry types are not overwritten' {
    Prepare-Protection;Add-FakeReg 'Transparency' 1 'None'
    $before=$script:Writes
    Assert-Throws {Set-SavedSetting 'Transparency'} 'no restaurable'
    Assert-True ($script:Writes -eq $before) 'Unsupported original type was overwritten.'
}

Test-Case 'Performance comparison is honest without evidence' {
    $mk = { param($v) [pscustomobject]@{ Value=$v; Unit='MB'; Status='medido'; Better='lower' } }
    $before=[pscustomobject]@{Metrics=[pscustomobject]@{'ram.usada'=(& $mk 1000);'cpu.uso'=(& $mk 20)}}
    $same=[pscustomobject]@{Metrics=[pscustomobject]@{'ram.usada'=(& $mk 1000);'cpu.uso'=(& $mk 20)}}
    $one=[pscustomobject]@{Metrics=[pscustomobject]@{'ram.usada'=(& $mk 500);'cpu.uso'=(& $mk 20)}}
    $two=[pscustomobject]@{Metrics=[pscustomobject]@{'ram.usada'=(& $mk 500);'cpu.uso'=(& $mk 5)}}
    $worse=[pscustomobject]@{Metrics=[pscustomobject]@{'ram.usada'=(& $mk 2000);'cpu.uso'=(& $mk 5)}}
    Assert-True ((Compare-Rendimiento $before $same).Verdict -eq 'Sin cambios medibles') 'Equal metrics were not reported as no change.'
    Assert-True ((Compare-Rendimiento $before $one).Verdict -eq 'Resultado no concluyente') 'A single improved metric was claimed as improvement.'
    Assert-True ((Compare-Rendimiento $before $two).Verdict -eq 'Mejora verificada') 'Two improved metrics were not detected.'
    Assert-True ((Compare-Rendimiento $before $worse).Verdict -eq 'Empeoramiento medible') 'A regression was hidden.'
    Assert-True ((Compare-Rendimiento $null $two).Verdict -eq 'Resultado no concluyente') 'Missing baseline produced a verdict.'
}
Test-Case 'Unavailable performance data is never compared as zero' {
    $before=[pscustomobject]@{Metrics=[pscustomobject]@{'gpu.uso'=[pscustomobject]@{Value=$null;Unit='%';Status='no disponible';Better='lower'};'ram.usada'=[pscustomobject]@{Value=1000;Unit='MB';Status='medido';Better='lower'}}}
    $after=[pscustomobject]@{Metrics=[pscustomobject]@{'gpu.uso'=[pscustomobject]@{Value=$null;Unit='%';Status='no disponible';Better='lower'};'ram.usada'=[pscustomobject]@{Value=900;Unit='MB';Status='medido';Better='lower'}}}
    $r=Compare-Rendimiento $before $after
    Assert-True (@($r.Rows).Count -eq 1) 'An unavailable metric was compared.'
    Assert-True ($r.Rows[0].Metrica -eq 'RAM usada') 'Wrong metric compared.'
}
Test-Case 'Hardware matrix covers AMD, Intel, GPU vendors, laptops and disks' {
    function New-FakeInventory([string]$cpuVendor,[string]$cpuName,[string]$gpu,[string]$media,[string]$bus,[string]$net,[bool]$laptop) {
        return [pscustomobject]@{
            Computer='T'; OS=[pscustomobject]@{Build='22631'}; System=[pscustomobject]@{IsLaptop=$laptop}
            Cpu=[pscustomobject]@{Vendor=$cpuVendor;Name=$cpuName}
            Gpus=@([pscustomobject]@{Vendor=$gpu})
            Ram=[pscustomobject]@{TotalMB=32768;Type='DDR5';Channels='Dual Channel'}
            Storage=[pscustomobject]@{Disks=@([pscustomobject]@{BusType=$bus;MediaType=$media})}
            Network=@([pscustomobject]@{Description=$net})
            Problems=@(); Board=[pscustomobject]@{BiosMode='UEFI';SecureBoot='Habilitado';Tpm='Presente y listo'}
            Report=$null
        }
    }
    $amdDesktop=Get-HardwareProfile (New-FakeInventory 'AuthenticAMD' 'AMD Ryzen 7 7800X3D' 'NVIDIA' 'SSD' 'NVMe' 'Realtek PCIe GbE' $false)
    Assert-True ($amdDesktop.CpuVendor -eq 'AMD' -and -not $amdDesktop.IsLaptop -and $amdDesktop.HasNvme -and -not $amdDesktop.HasWifi) 'AMD desktop profile wrong.'
    $intelLaptop=Get-HardwareProfile (New-FakeInventory 'GenuineIntel' 'Intel(R) Core(TM) i5-1235U' 'Intel' 'SSD' 'SATA' 'Intel(R) Wi-Fi 6 AX201' $true)
    Assert-True ($intelLaptop.CpuVendor -eq 'Intel' -and $intelLaptop.IsLaptop -and $intelLaptop.HasSsd -and $intelLaptop.HasWifi) 'Intel laptop profile wrong.'
    $amdLaptopHdd=Get-HardwareProfile (New-FakeInventory 'AuthenticAMD' 'AMD Ryzen 5 5600H' 'AMD' 'HDD' 'SATA' 'Realtek PCIe GbE' $true)
    Assert-True ($amdLaptopHdd.HasHdd -and -not $amdLaptopHdd.HasSsd -and -not $amdLaptopHdd.HasWifi) 'AMD laptop with HDD profile wrong.'
    $hybrid=Get-HardwareProfile (New-FakeInventory 'GenuineIntel' 'Intel(R) Core(TM) i7-13700K' 'NVIDIA' 'SSD' 'NVMe' 'Realtek PCIe GbE' $false)
    Assert-True ($hybrid.GpuVendors -contains 'NVIDIA' -and $hybrid.HasNvme -and -not $hybrid.IsLaptop) 'Hybrid desktop profile wrong.'
    $recs=@(Get-Recommendations $amdLaptopHdd)
    Assert-True (@($recs | Where-Object {$_.Item -eq 'Optimizar unidad' -and $_.Reason -match 'HDD'}).Count -eq 1) 'HDD was not treated as HDD.'
}
Test-Case 'Driver severity and vendor links are evidence based' {
    Assert-True ((Get-DeviceSeverity 28) -eq 'Alta') 'Missing driver was not severe.'
    Assert-True ((Get-DeviceSeverity 22) -eq 'Baja') 'Disabled device was not low severity.'
    Assert-True ((Get-DeviceSeverity 1) -eq 'Media') 'Misconfigured device was not medium severity.'
    $nvidia=Get-HardwareVendorLink 'PCI\VEN_10DE&DEV_2504'
    Assert-True ($nvidia -and $nvidia.Name -eq 'NVIDIA' -and $nvidia.Url -match '^https://www\.nvidia\.com/') 'NVIDIA link missing or not official.'
    $amd=Get-HardwareVendorLink 'PCI\VEN_1002&DEV_73DF'
    Assert-True ($amd -and $amd.Url -match '^https://www\.amd\.com/') 'AMD link missing or not official.'
    Assert-True ($null -eq (Get-HardwareVendorLink 'PCI\VEN_FFFF&DEV_0001')) 'Unknown vendor invented a link.'
    Assert-True ((Get-DeviceErrorText 28) -match 'No hay controlador') 'Error text not explained.'
}
Test-Case 'Network assessment proposes only with measured evidence' {
    $clean=[pscustomobject]@{
        Adapters=@([pscustomobject]@{Name='Ethernet';Status='Up';Description='Intel Ethernet'})
        Dns=@([pscustomobject]@{Interface='Ethernet';Servers=@('1.1.1.1')}); Stats=@()
        GatewayPing=[pscustomobject]@{Available=$true;LossPercent=0;AvgMs=2}
        InternetPing=[pscustomobject]@{Available=$true;AvgMs=15}
        DnsTest=[pscustomobject]@{Available=$true;Ms=25;Name='x'}
    }
    $cleanItems=@(Get-RedAssessment $clean)
    Assert-True ($cleanItems.Count -eq 1 -and $cleanItems[0].Decision -eq 'OMITIR') 'A healthy network produced a change proposal.'
    $lossy=[pscustomobject]@{
        Adapters=@([pscustomobject]@{Name='Wi-Fi';Status='Up';Description='Wireless'})
        Dns=@([pscustomobject]@{Interface='Wi-Fi';Servers=@('9.9.9.9')}); Stats=@()
        GatewayPing=[pscustomobject]@{Available=$true;LossPercent=25;AvgMs=40}
        InternetPing=[pscustomobject]@{Available=$true;AvgMs=50}
        DnsTest=[pscustomobject]@{Available=$true;Ms=30;Name='x'}
    }
    Assert-True (@(Get-RedAssessment $lossy | Where-Object {$_.Decision -eq 'DIAGNOSTICAR'}).Count -ge 1) 'Packet loss was not flagged for diagnosis.'
    $slowDns=[pscustomobject]@{
        Adapters=@([pscustomobject]@{Name='Ethernet';Status='Up';Description='Intel Ethernet'})
        Dns=@([pscustomobject]@{Interface='Ethernet';Servers=@('8.8.8.8')}); Stats=@()
        GatewayPing=[pscustomobject]@{Available=$true;LossPercent=0;AvgMs=2}
        InternetPing=[pscustomobject]@{Available=$true;AvgMs=20}
        DnsTest=[pscustomobject]@{Available=$true;Ms=250;Name='x'}
    }
    Assert-True (@(Get-RedAssessment $slowDns | Where-Object {$_.Decision -eq 'MANUAL'}).Count -eq 1) 'Slow DNS did not become a manual proposal.'
    $unknown=[pscustomobject]@{Adapters=@();Dns=@();Stats=@();GatewayPing=[pscustomobject]@{Available=$false;LossPercent=$null;AvgMs=$null};InternetPing=[pscustomobject]@{Available=$false;AvgMs=$null};DnsTest=[pscustomobject]@{Available=$false;Ms=$null;Name='x'}}
    Assert-True (@(Get-RedAssessment $unknown | Where-Object {$_.Decision -eq 'DIAGNOSTICAR'}).Count -ge 1) 'A disconnected network was not flagged.'
}
Test-Case 'Startup classification protects essential and unknown items' {
    Assert-True ((Get-StartupClass 'SecurityHealth' 'C:\Windows\System32\SecurityHealthSystray.exe').Class -eq 'ESENCIAL') 'Security component not essential.'
    Assert-True ((Get-StartupClass 'Steam' 'C:\Steam\steam.exe').Class -eq 'OPCIONAL') 'Steam not optional.'
    Assert-True ((Get-StartupClass 'SunJavaUpdateSched' 'C:\Program Files\Java\jusched.exe').Class -eq 'PRESCINDIBLE') 'Java updater not disposable.'
    Assert-True ((Get-StartupClass 'MiProgramaRaro' 'C:\Programas\raro.exe').Class -eq 'DESCONOCIDO') 'Unknown program was classified as safe.'
    Assert-True ((Get-StartupClass 'OneDrive' 'C:\Users\x\OneDrive\OneDrive.exe').Class -eq 'RECOMENDADO') 'OneDrive not recommended.'
}
Test-Case 'Startup disable is journaled, verified and reverted' {
    Prepare-Protection
    $runKey='HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    $script:FakeRegistry[$runKey]=New-Object PulsoFakeRegistryKey
    $script:FakeRegistry[$runKey].Values['SunJavaUpdateSched']='C:\Program Files\Java\jusched.exe'
    $script:FakeRegistry[$runKey].Kinds['SunJavaUpdateSched']=[Microsoft.Win32.RegistryValueKind]::String
    $items=@(Get-StartupItems)
    $target=@($items | Where-Object {$_.Name -eq 'SunJavaUpdateSched'})[0]
    Assert-True ($target.Class -eq 'PRESCINDIBLE') 'Registry startup item was not classified.'
    [void](Disable-StartupItem $target)
    Assert-True (-not $script:FakeRegistry[$runKey].Values.ContainsKey('SunJavaUpdateSched')) 'Startup value was not removed.'
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    Assert-True (@($saved.Startup).Count -eq 1 -and $saved.Startup[0].OriginalValue -match 'jusched') 'Startup original was not journaled.'
    [void](Undo-Startup $saved $script:SessionFile)
    Assert-True ($script:FakeRegistry[$runKey].Values['SunJavaUpdateSched'] -match 'jusched') 'Startup value was not restored.'
}
Test-Case 'Startup disable rejects non-disposable and service items' {
    Prepare-Protection
    $essential=[pscustomobject]@{Name='SecurityHealth';Command='x';Source='Registro';Class='ESENCIAL';KeyPath='HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'}
    Assert-Throws {Disable-StartupItem $essential} 'PRESCINDIBLES'
    $service=[pscustomobject]@{Name='Spooler';Command='x';Source='Servicio automatico';Class='PRESCINDIBLE';KeyPath=''}
    Assert-Throws {Disable-StartupItem $service} 'solo se analiza'
}
Test-Case 'DPC/ISR tools are detected, never simulated' {
    $status=Get-DpcToolStatus
    Assert-True ($status.WprUrl -match '^https://learn\.microsoft\.com/') 'WPR official URL missing.'
    Assert-True ($status.WpaUrl -match '^https://learn\.microsoft\.com/') 'WPA official URL missing.'
    Assert-True ($status.LatencyMonUrl -match '^https://www\.resplendence\.com/') 'LatencyMon official URL missing.'
    Assert-True (-not $status.PSObject.Properties['MeasuredDpc']) 'A DPC measurement field was invented.'
}
Test-Case 'Previous menu options are preserved' {
    $text=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Integrado.ps1') -Raw
    for($n=1;$n -le 21;$n++){
        Assert-True ([regex]::IsMatch($text, "(?m)Write-Host ' \s*" + $n + "  ")) ('Menu option ' + $n + ' missing.')
    }
}

Test-Case 'Debloat applies only the allowlist and writes the report' {
    Prepare-Protection
    $detail=Invoke-DebloatWindows
    Assert-True ($detail -match 'Ajustes aplicados y verificados: 11') 'Debloat did not report the expected tweaks.'
    $adv=$script:FakeRegistry['HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced']
    Assert-True ($adv.Values['Start_IrisRecommendations'] -eq 0) 'Start recommendations were not disabled.'
    $explorer=$script:FakeRegistry['HKCU:\Software\Policies\Microsoft\Windows\Explorer']
    Assert-True ($explorer.Values['DisableSearchBoxSuggestions'] -eq 1) 'Web search suggestions were not disabled.'
    $report=Join-Path $script:DataRoot 'WINDOWS_DEBLOAT_REPORT.txt'
    Assert-True ([IO.File]::Exists($report)) 'Debloat report was not created.'
    $text=Get-Content -LiteralPath $report -Raw
    Assert-True ($text -match 'Original:' -and $text -match 'Reversion: menu 10') 'Report lacks original values or revert instructions.'
}
Test-Case 'Debloat never touches global notifications, security or services' {
    foreach($id in $script:DebloatIds){
        $s=$script:Settings[$id]
        Assert-True ($s.Name -ne 'ToastEnabled') 'Global toast notifications were disabled.'
        Assert-True ($s.Path -notmatch 'CurrentControlSet\\Services|Windows Defender|WinDefend') 'A service or Defender key is in the debloat list.'
        Assert-True ($s.Path -match '^HKCU:|^HKLM:\\SOFTWARE\\Policies') 'Debloat writes outside user or policy scope.'
    }
    foreach($t in @(Get-DebloatTaskList)){
        Assert-True ($t.Name -notmatch '\bUpdate\b|Defender|Security|Servicing|Microsoft Store') 'A security or update task is in the debloat list.'
    }
}
Test-Case 'Debloat scheduled task is exported, disabled and reverted' {
    Prepare-Protection
    [void](Invoke-DebloatTasks)
    Assert-True ($script:Tasks[0].State -eq 'Disabled') 'Scheduled task was not disabled.'
    $saved=Get-Content -LiteralPath $script:SessionFile -Raw | ConvertFrom-Json
    Assert-True (@($saved.Tasks).Count -eq 1) 'Task was not journaled.'
    Assert-True ([string]$saved.Tasks[0].Export -and [IO.File]::Exists([string]$saved.Tasks[0].Export)) 'Task XML was not exported.'
    [void](Undo-DebloatTasks $saved $script:SessionFile)
    Assert-True ($script:Tasks[0].State -eq 'Ready') 'Task was not restored to its original state.'
}
Test-Case 'Resume state skips steps completed before a reboot' {
    Prepare-Protection
    [void](Start-FaseRun $false)
    Complete-FaseStep 'Paso simulado'
    $script:Marker=$null
    Invoke-PlanStep 'Paso simulado' { $script:Marker='ejecutado' }
    Assert-True (-not $script:Marker) 'A completed step ran again after resume.'
    [void](Start-FaseRun $true)
    Assert-True (Test-FaseStepDone 'Paso simulado') 'Resume did not keep the completed step.'
    [void](Start-FaseRun $false)
    Assert-True (-not (Test-FaseStepDone 'Paso simulado')) 'A new run inherited old completed steps.'
}
Test-Case 'Hardware profile and decisions fit a laptop without WiFi' {
    $inv=[pscustomobject]@{
        Computer='TEST'; OS=[pscustomobject]@{Build='22631'}; System=[pscustomobject]@{IsLaptop=$true}
        Cpu=[pscustomobject]@{Vendor='AuthenticAMD';Name='AMD Ryzen 7 5800H with Radeon Graphics'}
        Gpus=@([pscustomobject]@{Vendor='NVIDIA'})
        Ram=[pscustomobject]@{TotalMB=16384;Type='DDR4';Channels='Dual Channel'}
        Storage=[pscustomobject]@{Disks=@([pscustomobject]@{BusType='NVMe';MediaType='SSD'})}
        Network=@([pscustomobject]@{Description='Realtek PCIe GbE Family Controller'})
        Problems=@()
        Board=[pscustomobject]@{BiosMode='UEFI';SecureBoot='Habilitado';Tpm='Presente y habilitado'}
    }
    $profile=Get-HardwareProfile $inv
    Assert-True ($profile.CpuVendor -eq 'AMD' -and $profile.IsLaptop) 'CPU vendor or laptop detection failed.'
    Assert-True ($profile.HasWifi -eq $false -and $profile.HasNvme -and $profile.HasSsd) 'Storage or WiFi detection failed.'
    $recs=@(Get-Recommendations $profile)
    Assert-True (@($recs | Where-Object {$_.Item -eq 'WiFi y latencia' -and $_.Decision -eq 'Omitir'}).Count -eq 1) 'WiFi was proposed without an adapter.'
    Assert-True (@($recs | Where-Object {$_.Item -match 'Plan de energia' -and $_.Reason -match 'Portatil'}).Count -eq 1) 'Laptop power decision is wrong.'
    Assert-True (@($recs | Where-Object {$_.Item -match 'Secure Boot' -and $_.Decision -eq 'Omitir'}).Count -eq 1) 'Security settings were proposed for change.'
    Assert-True (@($recs | Where-Object {$_.Item -match 'BIOS' -and $_.Decision -eq 'Manual'}).Count -ge 1) 'BIOS proposal missing.'
}
Test-Case 'New modules contain no downloader or remote execution' {
    foreach($name in @('Inventario.ps1','Motor.ps1','Debloat.ps1','Rendimiento.ps1','Controladores.ps1','Red.ps1','Inicio.ps1')){
        $text=Get-Content -LiteralPath (Join-Path $PSScriptRoot $name) -Raw
        Assert-True ($text -notmatch 'Invoke-WebRequest|Invoke-RestMethod|Start-BitsTransfer|DownloadFile|DownloadString|Invoke-Expression|curl\.exe|wget') ('Downloader or dynamic execution found in ' + $name)
    }
}

Test-Case 'Live WiFi, service and storage steps are simulated, never applied' {
    Prepare-Protection
    Execute-IntegratedPlan (New-IntegratedPlan (Get-V2Profile))
    Assert-True ($script:WifiSteps -eq 4) 'WiFi steps were not the simulated ones.'
    Assert-True ($script:ServiceSteps -eq 1 -and $script:StorageSteps -eq 1) 'Service/storage steps were not simulated.'
}
Test-Case 'Pagefile is written on the Windows drive, not a fixed C:' {
    Assert-True ((Get-PageFileEntry) -eq ($env:SystemDrive + '\pagefile.sys 8192 8192')) 'Pagefile entry does not use the Windows drive.'
}
Test-Case 'Registry writes are verified by value, not only by presence' {
    Assert-True (Test-RegValueSame 4294967295 -1 'DWord') 'Unsigned DWORD read back as -1 was rejected.'
    Assert-True (Test-RegValueSame 24 24 'DWord') 'Equal DWORD rejected.'
    Assert-True (Test-RegValueSame 'High' 'High' 'String') 'Equal strings rejected.'
    Assert-True (Test-RegValueSame @('a 1 1') @('a 1 1') 'MultiString') 'Equal multistrings rejected.'
    Assert-True (-not (Test-RegValueSame 24 -1 'DWord')) 'A different DWORD was accepted as applied.'
    Assert-True (-not (Test-RegValueSame @('a') @('b') 'MultiString')) 'A different multistring was accepted as applied.'
}
Test-Case 'Before/after diagnostics compare only shared metrics' {
    $before=[pscustomobject]@{RamFreeMB=2048;DiskFreeGB=10.5;ServicesRunning=200;Processes=210;StartupItems=9;BootMinutes=5}
    $after=[pscustomobject]@{RamFreeMB=3072;DiskFreeGB=12.25;ServicesRunning=190;Processes=205;BootMinutes=6}
    $rows=@(Compare-PulseSnapshot $before $after)
    Assert-True ($rows.Count -eq 4) 'Metrics missing on one side were not skipped.'
    $ram=@($rows | Where-Object {$_.Metrica -eq 'RAM libre'})[0]
    Assert-True ($ram.Ahora -eq '3072' -and $ram.Cambio -eq '+1024 MB') 'RAM delta was not reported.'
    $cpu=@($rows | Where-Object {$_.Metrica -eq 'Servicios activos'})[0]
    Assert-True ($cpu.Cambio -eq '-10') 'Unitless service delta was not reported.'
    Assert-True (-not @($rows | Where-Object {$_.Metrica -eq 'Apps de inicio'}).Count) 'Startup metric compared without a value.'
}

Test-Case 'Version 4.0.0 is declared and every module loads' {
    Assert-True ($script:Version -eq '4.0.0') 'Version is not 4.0.0.'
    foreach($fn in @('Invoke-ProcessosMode','Invoke-SaludMode','Invoke-FabricantesMode','Invoke-PlataformaMode','Invoke-GamingMode','Invoke-RedAvanzadaMode','Invoke-LimpiezaMode','Invoke-PerfilesMode','Invoke-CorrelacionMode','Get-DeepProfile','Get-AutoDecisions','Get-PlanScope')){
        Assert-True ($null -ne (Get-Command $fn -ErrorAction SilentlyContinue)) ('Missing function: ' + $fn)
    }
}
Test-Case 'New menu options 22 to 30 are present without removing older ones' {
    $text=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'Integrado.ps1') -Raw
    for($n=1;$n -le 30;$n++){
        Assert-True ([regex]::IsMatch($text, "(?m)Write-Host ' \s*" + $n + "  ")) ('Menu option ' + $n + ' missing.')
    }
    Assert-True ([regex]::IsMatch($text, "(?m)Write-Host ' \s*30  ")) 'Correlation menu option missing.'
}
Test-Case 'New modules contain no downloader or remote execution' {
    foreach($name in @('Procesos.ps1','Salud.ps1','Fabricantes.ps1','Plataforma.ps1','Gaming.ps1','Limpieza.ps1','Perfiles.ps1','Correlacion.ps1')){
        $text=Get-Content -LiteralPath (Join-Path $PSScriptRoot $name) -Raw
        Assert-True ($text -notmatch 'Invoke-WebRequest|Invoke-RestMethod|Start-BitsTransfer|DownloadFile|DownloadString|Invoke-Expression|curl\.exe|wget') ('Downloader or dynamic execution found in ' + $name)
    }
}
Test-Case 'APLICAR TODO honours the saved profile exclusions' {
    $p=Get-V2Profile
    foreach($prop in $p.PSObject.Properties){ if($prop.Name -ne 'Schema'){ $p.($prop.Name)=$false } }
    $p.Visual=$true
    Save-Json (Join-Path $script:DataRoot 'perfil-v2.json') $p
    Prepare-Protection
    Invoke-AllInOne
    Assert-True (@($script:Session.Steps).Count -eq 1) ('APLICAR TODO ran ' + @($script:Session.Steps).Count + ' steps instead of only the profile ones.')
    Assert-True (@($script:Session.Steps)[0].Name -match 'Animaciones') 'The only enabled category did not run.'
}
Test-Case 'Plan scope lists runs, exclusions and manual work separately' {
    $p=Get-V2Profile
    foreach($prop in $p.PSObject.Properties){ if($prop.Name -ne 'Schema'){ $p.($prop.Name)=$false } }
    $p.Visual=$true; $p.Wifi=$true
    $scope=Get-PlanScope $p
    Assert-True (@($scope.Runs).Count -eq 2) 'Enabled categories were not listed.'
    Assert-True (@($scope.Excluded).Count -eq 16) 'Excluded categories were not listed.'
    Assert-True (@($scope.Runs) -notcontains 'Servicios innecesarios de Windows') 'An excluded category appears as runnable.'
    Assert-True (@($scope.Manual | Where-Object { $_ -match 'BIOS' }).Count -ge 1) 'Manual BIOS guidance missing.'
}
Test-Case 'Plan scope names every menu option that APLICAR TODO does not run' {
    $p=Get-V2Profile
    $scope=Get-PlanScope $p
    Assert-True (@($scope.OutsideOptions).Count -eq 9) 'The options outside APLICAR TODO were not listed.'
    $text=@($scope.Manual) -join ' '
    foreach($n in 22..30){ Assert-True ($text -match ('Opcion '+$n+' ')) ('Option '+$n+' is not explained as manual work.') }
    $plan=New-IntegratedPlan $p
    $steps=@(Get-IntegratedSteps $plan).Count
    Assert-True ($steps -ge 25) ('The default plan has only '+$steps+' steps.')
    Assert-True ($steps -lt 30) 'The plan counts menu entries that are not automatic steps.'
}
Test-Case 'Service plan never disables SysMain or Windows Search on an HDD' {
    $plan=@(Get-ServiceTuningPlan -StorageType 'HDD' -RamGB 16 -IsLaptop $false)
    $sysmain=@($plan | Where-Object { $_.Service -eq 'SysMain' })[0]
    $search=@($plan | Where-Object { $_.Service -eq 'WSearch' })[0]
    Assert-True ($sysmain.Decision -eq 'OMITIR') 'SysMain was proposed for an HDD.'
    Assert-True ($search.Decision -eq 'OMITIR') 'Windows Search was proposed for an HDD.'
    $telemetry=@($plan | Where-Object { $_.Service -eq 'DiagTrack' })[0]
    Assert-True ($telemetry.Decision -eq 'APLICAR') 'Telemetry was not proposed.'
    foreach($row in $plan){
        Assert-True ($row.Service -notmatch 'WinDefend|mpssvc|wuauserv|RpcSs|AudioSrv') 'A security, update, RPC or audio service is in the tuning list.'
    }
}
Test-Case 'Service plan makes SysMain and Search manual on an SSD with enough RAM' {
    $plan=@(Get-ServiceTuningPlan -StorageType 'NVMe' -RamGB 16 -IsLaptop $false)
    $sysmain=@($plan | Where-Object { $_.Service -eq 'SysMain' })[0]
    $search=@($plan | Where-Object { $_.Service -eq 'WSearch' })[0]
    Assert-True ($sysmain.Decision -eq 'MANUAL') 'SysMain on SSD is not MANUAL.'
    Assert-True ($search.Decision -eq 'MANUAL') 'Windows Search on SSD is not MANUAL.'
    Assert-True ($sysmain.Reason -match 'no hay beneficio|no esta demostrado|pequeno' -or $sysmain.Reason.Length -gt 20) 'SysMain lacks a reason.'
}
Test-Case 'Service and process classification never guesses in favour of disabling' {
    Assert-True ((Get-ServiceClassification 'RpcSs').Class -eq 'ESENCIAL') 'RPC is not essential.'
    Assert-True ((Get-ServiceClassification 'WinDefend').Class -eq 'ESENCIAL') 'Defender is not essential.'
    Assert-True ((Get-ServiceClassification 'ServicioDesconocidoXYZ').Class -eq 'DESCONOCIDO') 'Unknown service is not marked unknown.'
    Assert-True ((Get-ProcessClassification 'jusched' '' '').Class -eq 'PRESCINDIBLE') 'Java updater is not disposable.'
    Assert-True ((Get-ProcessClassification 'ProgramaRaroXYZ' '' '').Class -eq 'DESCONOCIDO') 'Unknown process is not marked unknown.'
    Assert-True ((Get-ProcessClassification 'lsass' '' '').Class -eq 'ESENCIAL') 'lsass is not essential.'
}
Test-Case 'Integrity decision reads DISM output instead of assuming' {
    $ok=Get-IntegrityDecision 'No se detectaron danos en el almacen de componentes.'
    Assert-True ($ok.Decision -eq 'OMITIR') 'Healthy store was not omitted.'
    $rep=Get-IntegrityDecision 'The component store is repairable.'
    Assert-True ($rep.Decision -eq 'APLICAR') 'Repairable store was not flagged.'
    $unknown=Get-IntegrityDecision 'texto sin sentido'
    Assert-True ($unknown.Decision -eq 'DIAGNOSTICAR') 'Unknown output was interpreted as healthy.'
    Assert-True ((Get-IntegrityDecision '').Decision -eq 'DIAGNOSTICAR') 'Empty output was interpreted.'
}
Test-Case 'Event analysis does not call one event a defective component' {
    $one=@([pscustomobject]@{ProviderName='Microsoft-Windows-WHEA-Logger';Id=17;TimeCreated=(Get-Date)})
    $rows=@(Get-EventAnalysis $one)
    Assert-True ($rows.Count -eq 1 -and $rows[0].Categoria -match 'WHEA') 'WHEA event was not grouped.'
    Assert-True ($rows[0].Significado -match 'unico|aislado') 'A single event was not qualified as isolated.'
    $many=@(1..3 | ForEach-Object { [pscustomobject]@{ProviderName='Microsoft-Windows-WHEA-Logger';Id=17;TimeCreated=(Get-Date)} })
    $rows=@(Get-EventAnalysis $many)
    Assert-True ($rows[0].Eventos -eq 3 -and $rows[0].Significado -match 'Varios') 'Repeated WHEA events were not escalated.'
    $none=@(Get-EventAnalysis @())
    Assert-True ($none[0].Decision -eq 'OMITIR') 'Empty log was not reported as clean.'
}
Test-Case 'Pagefile decision never applies a fixed universal size' {
    $low=Get-PagefileDecision 32 4 @('C:\pagefile.sys 8192 8192')
    Assert-True ($low.Decision -eq 'OMITIR') 'Low disk did not block the change.'
    $managed=Get-PagefileDecision 16 100 @()
    Assert-True ($managed.Decision -eq 'OMITIR') 'System managed pagefile was not left alone.'
    $big=Get-PagefileDecision 64 200 @('C:\pagefile.sys 8192 8192')
    Assert-True ($big.Decision -eq 'OMITIR') 'A 64 GB machine was proposed a fixed pagefile.'
    $small=Get-PagefileDecision 8 100 @('C:\pagefile.sys 1024 2048')
    Assert-True ($small.Decision -eq 'MANUAL') 'Small RAM was not left as a manual decision.'
    foreach($ram in @(4,8,16,32,64)){ foreach($free in @(5,50,500)){ Assert-True ((Get-PagefileDecision $ram $free @('C:\pagefile.sys 8192 8192')).Decision -ne 'APLICAR') 'A universal pagefile was applied.' } }
}
Test-Case 'DNS is not changed when it already resolves well' {
    $good=Get-DnsDecision @('192.168.1.1') 20 15 'Cloudflare'
    Assert-True ($good.Decision -eq 'OMITIR') 'A fast DNS was replaced.'
    $slow=Get-DnsDecision @('192.168.1.1') 300 40 'Cloudflare'
    Assert-True ($slow.Decision -eq 'APLICAR') 'A clearly slow DNS was not improved.'
    $close=Get-DnsDecision @('192.168.1.1') 100 90 'Cloudflare'
    Assert-True ($close.Decision -eq 'OMITIR') 'A marginal DNS difference was applied.'
    $unknown=Get-DnsDecision @() $null 40 'Cloudflare'
    Assert-True ($unknown.Decision -eq 'MANUAL') 'Unmeasured current DNS was changed.'
    $nobest=Get-DnsDecision @() 100 $null ''
    Assert-True ($nobest.Decision -eq 'OMITIR') 'DNS changed without any measurement.'
}
Test-Case 'Universal TCP tweaks are omitted and packet loss is diagnosed' {
    $eth=Get-TcpTweakDecision 'Intel(R) Ethernet Controller I225-V' ([pscustomobject]@{Available=$true;AvgMs=1;JitterMs=1;LossPercent=0}) 'omitir'
    Assert-True ($eth.Decision -eq 'OMITIR') 'Ethernet received universal TCP tweaks.'
    $loss=Get-TcpTweakDecision 'Wireless LAN adapter Wi-Fi' ([pscustomobject]@{Available=$true;AvgMs=40;JitterMs=10;LossPercent=5}) 'omitir'
    Assert-True ($loss.Decision -eq 'DIAGNOSTICAR') 'Packet loss was not diagnosed first.'
    $jitter=Get-TcpTweakDecision 'Wireless LAN adapter Wi-Fi' ([pscustomobject]@{Available=$true;AvgMs=20;JitterMs=80;LossPercent=0}) 'omitir'
    Assert-True ($jitter.Decision -eq 'DIAGNOSTICAR') 'High jitter was not diagnosed first.'
}
Test-Case 'Performance statistics use median and variability' {
    $stats=Get-PerfStats @(1,2,3,4)
    Assert-True ($stats.Count -eq 4 -and $stats.Mean -eq 2.5 -and $stats.Median -eq 2.5) 'Mean or median are wrong.'
    Assert-True ($stats.Min -eq 1 -and $stats.Max -eq 4) 'Min or max are wrong.'
    Assert-True ($stats.SpreadPercent -eq 120) 'Spread percentage is wrong.'
    $empty=Get-PerfStats @()
    Assert-True ($empty.Count -eq 0 -and $null -eq $empty.Median) 'Empty statistics were filled with zeros.'
}
Test-Case 'Metric comparison needs more than noise to declare a worsening' {
    $before=@(
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=10;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=40;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=70;Unit='%';Status='medido';Better='lower'}}}
    )
    $after=@(
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}}
    )
    $cmp=Compare-MetricStats @(Get-AggregateMetrics $before) @(Get-AggregateMetrics $after)
    Assert-True ($cmp.Verdict -eq 'Resultado no concluyente') 'Noise inside variability was declared a change.'
    $stable=@(
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=20;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=20;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=20;Unit='%';Status='medido';Better='lower'}}}
    )
    $worse=@(
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}},
        [pscustomobject]@{Metrics=@{'cpu.uso'=[pscustomobject]@{Value=50;Unit='%';Status='medido';Better='lower'}}}
    )
    $cmp=Compare-MetricStats @(Get-AggregateMetrics $stable) @(Get-AggregateMetrics $worse)
    Assert-True ($cmp.Verdict -eq 'Empeoramiento medible' -and $cmp.Worsened -eq 1) 'A clear worsening was not detected.'
    Assert-True (@($cmp.Rows)[0].Tolerancia -ge 5) 'Tolerance is below the metric threshold.'
}
Test-Case 'Correlations are presented as correlation, not as proven cause' {
    $w=@([pscustomobject]@{Metrica='RAM usada';Veredicto='empeora'})
    $adj=@([pscustomobject]@{Kind='Registro';Id='Tips';Target='HKCU:\X \ Tips';Module='Microsoft extras';State='Applied'})
    $rows=@(Get-CorrelationRows $w $adj)
    Assert-True ($rows.Count -eq 1) 'Adjustment was not linked to the worsened metric.'
    Assert-True ($rows[0].Conclusion -match 'Correlacion' -and $rows[0].Conclusion -match 'no demuestra') 'Correlation was presented as causation.'
    $rows=@(Get-CorrelationRows $w @())
    Assert-True ($rows[0].Conclusion -match 'Sin datos') 'Missing adjustments were not reported.'
}
Test-Case 'A single adjustment can be reverted without touching the rest' {
    Prepare-Protection
    Set-SavedSetting 'Tips'
    Set-SavedSetting 'Suggestions'
    $before=Get-RegState $script:Settings['Tips'].Path $script:Settings['Tips'].Name
    Assert-True ($before.Existed -and [int]$before.Value -eq 0) 'Tips was not applied.'
    $result=Undo-Adjustment 'Tips'
    Assert-True ($result -match 'revertido') 'Undo-Adjustment did not report success.'
    $tips=Get-RegState $script:Settings['Tips'].Path $script:Settings['Tips'].Name
    Assert-True (-not $tips.Existed) 'Tips was not restored to absence.'
    $sug=Get-RegState $script:Settings['Suggestions'].Path $script:Settings['Suggestions'].Name
    Assert-True ($sug.Existed -and [int]$sug.Value -eq 0) 'A different adjustment was reverted too.'
}
Test-Case 'BIOS guide uses measured RAM speed and never claims to write UEFI' {
    $report=[pscustomobject]@{ Board='B550-F'; BoardManufacturer='ASUSTeK'; BiosVendor='American Megatrends'; BiosVersion='3002'; BiosDate='2024-01-01'; BiosAgeMonths=24; BootMode='UEFI'; SecureBoot='Habilitado'; Tpm='Presente y listo'; Cpu='Ryzen 5 5600X'; CpuVendor='AMD'; Chipset='AMD B550'; Virtualization=$true; RamTotalGB=16; RamSpeedMHz=3200; RamConfiguredMHz=2400; RamModules=2; RamChannels='Dual Channel'; SupportUrl='https://www.asus.com/support/'; IsLaptop=$false; Battery=@() }
    $rows=@(Get-BiosGuide $report)
    $xmp=@($rows | Where-Object { $_.Ajuste -match 'XMP' })[0]
    Assert-True ($xmp.Recomendado -eq 'MANUAL') 'XMP was automated.'
    Assert-True ($xmp.Beneficio -match 'desactivado') 'XMP evidence from configured speed is missing.'
    Assert-True ($xmp.Actual -match '2400') 'Current memory speed is missing.'
    $sb=@($rows | Where-Object { $_.Ajuste -match 'Secure Boot' })[0]
    Assert-True ($sb.Recomendado -match 'Mantener') 'Secure Boot was recommended for disabling.'
    foreach($r in $rows){ Assert-True ($r.Donde -match 'varian|manual|BIOS') 'A BIOS path was presented as exact.' }
}
Test-Case 'RAM recommendations detect XMP off and never clean memory' {
    $report=[pscustomobject]@{ TotalMB=16384; FreeMB=4096; UsedMB=12288; CommittedMB=17000; Modules=@(); ModuleCount=2; Type='DDR4'; Channels='Dual Channel'; SpeedMHz=3200; ConfiguredMHz=2400; Pagefile=@('C:\pagefile.sys 8192 8192'); PagefileManaged=$false; TopConsumers=@(); PressurePercent=75 }
    $rows=@(Get-RamRecommendations $report)
    Assert-True (@($rows | Where-Object { $_.Item -match 'XMP' }).Count -eq 1) 'XMP recommendation missing.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'Limpiadores' -and $_.Decision -eq 'OMITIR' }).Count -eq 1) 'RAM cleaners were not rejected.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'paginacion' }).Count -eq 1) 'Pagefile decision missing.'
    Assert-True (@($rows | Where-Object { $_.Decision -eq 'APLICAR' }).Count -eq 0) 'RAM recommendations applied something automatically.'
}
Test-Case 'Storage recommendations protect data and reactivate only TRIM' {
    $inv=[pscustomobject]@{ Storage=[pscustomobject]@{
        Disks=@(
            [pscustomobject]@{ Name='KIOXIA'; MediaType='SSD'; BusType='NVMe'; SizeGB=953; Health='Unhealthy'; Firmware='ECFA12'; PowerOnHours=100; TemperatureC=45; Wear=85 },
            [pscustomobject]@{ Name='WD'; MediaType='HDD'; BusType='SATA'; SizeGB=2000; Health='Healthy'; Firmware='01'; PowerOnHours=9000; TemperatureC=38; Wear=$null }
        )
        Volumes=@([pscustomobject]@{ Letter='C:'; FileSystem='NTFS'; FreeGB=5; SizeGB=953 })
        Trim='Deshabilitado'
    } }
    $rows=@(Get-StorageRecommendations $inv)
    Assert-True (@($rows | Where-Object { $_.Decision -eq 'APLICAR' -and $_.Item -eq 'TRIM' }).Count -eq 1) 'TRIM was not proposed.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'Salud' -and $_.Decision -eq 'MANUAL' }).Count -eq 1) 'Unhealthy disk was not flagged as manual.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'Desgaste' -and $_.Decision -eq 'MANUAL' }).Count -eq 1) 'Wear was not flagged.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'Espacio libre' -and $_.Decision -eq 'APLICAR' }).Count -eq 1) 'Low free space was not reported.'
    Assert-True (@($rows | Where-Object { $_.Decision -eq 'APLICAR' -and $_.Item -match 'firmware|Firmware' }).Count -eq 0) 'A firmware update was automated.'
}
Test-Case 'GPU profiles differ per use and stay manual' {
    $gaming=@(Get-GpuProfilePlan 'NVIDIA' 'GAMING')
    $low=@(Get-GpuProfilePlan 'NVIDIA' 'BAJO CONSUMO')
    $max=@(Get-GpuProfilePlan 'NVIDIA' 'MAXIMO RENDIMIENTO')
    $lat=@(Get-GpuProfilePlan 'NVIDIA' 'LATENCIA REDUCIDA')
    Assert-True ($gaming.Count -ge 4) 'NVIDIA guide is empty.'
    $gPower=@($gaming | Where-Object { $_.Ajuste -match 'energia' })[0]
    $lPower=@($low | Where-Object { $_.Ajuste -match 'energia' })[0]
    Assert-True ($gPower.Valor -ne $lPower.Valor) 'Power profile does not change between GAMING and LOW POWER.'
    $gLat=@($lat | Where-Object { $_.Ajuste -match 'baja latencia' })[0]
    Assert-True ($gLat.Valor -match 'Ultra') 'LATENCIA profile is not the lowest latency.'
    foreach($r in $gaming){ Assert-True ($r.Donde -match 'Panel|Configuracion|Adrenalin|Arc') 'A setting lacks its official panel location.' }
    Assert-True (@(Get-GpuProfilePlan 'AMD' 'GAMING').Count -ge 4) 'AMD guide is empty.'
    Assert-True (@(Get-GpuProfilePlan 'Intel' 'GAMING').Count -ge 2) 'Intel guide is empty.'
    Assert-True (@(Get-GpuProfilePlan 'Otro' 'GAMING').Count -eq 0) 'An unknown vendor received invented settings.'
}
Test-Case 'Gaming decisions protect security and keep capture when recording exists' {
    $display=[pscustomobject]@{ Gpus=@([pscustomobject]@{ Gpu='RTX 3060'; Vendor='NVIDIA'; Width=1920; Height=1080; RefreshHz=144; Status='Ok' }); Supported=@(); MaxRefreshHz=165 }
    $state=[pscustomobject]@{ GameMode=1; CaptureEnabled=1; GameDvrEnabled=1; Hags=2; GameBarInstalled=$true; XboxServices=@(); StreamingTools=@('OBS Studio'); CapturesFolder='' }
    $rows=@(Get-GamingDecisions $state $display ([pscustomobject]@{ IsLaptop=$false }))
    Assert-True (@($rows | Where-Object { $_.Item -match 'Captura' -and $_.Decision -eq 'MANUAL' }).Count -eq 1) 'Capture was disabled while a recorder is installed.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'Antivirus|firewall' -and $_.Decision -eq 'BLOQUEADO POR SEGURIDAD' }).Count -eq 1) 'Security was not blocked.'
    Assert-True (@($rows | Where-Object { $_.Item -match 'FPS' -and $_.Decision -eq 'DIAGNOSTICAR' }).Count -eq 1) 'FPS were promised without measurement.'
    Assert-True (@($rows | Where-Object { $_.Decision -eq 'APLICAR' -and $_.Item -match 'G-SYNC|FreeSync' }).Count -eq 0) 'A monitor feature was automated.'
}
Test-Case 'Smart profiles exist and only enable their own categories' {
    Assert-True ($script:SmartProfileNames.Count -eq 8) 'There are not eight profiles.'
    $g=Get-SmartProfile 'GAMING'
    Assert-True ($g.Profile.Gaming -eq $true -and $g.Profile.WindowsOld -eq $false -and $g.Profile.TempCaches -eq $true) 'GAMING flags are wrong.'
    $s=Get-SmartProfile 'MAXIMA ESTABILIDAD'
    Assert-True ($s.Profile.Services -eq $false -and $s.Profile.Wifi -eq $false -and $s.Profile.Diagnostics -eq $true -and $s.Profile.Visual -eq $false) 'MAXIMA ESTABILIDAD enables risky categories.'
    $p=Get-SmartProfile 'PERSONALIZADO'
    Assert-True ($null -ne $p.Profile.Visual) 'Custom profile did not load the saved profile.'
    Assert-Throws { Get-SmartProfile 'INVENTADO' } 'Perfil no valido'
    foreach($name in $script:SmartProfileNames){
        $sp=Get-SmartProfile $name
        foreach($key in @($script:SmartProfileCategories[$name])){ Assert-True ($sp.Profile.$key -eq $true) ('Category ' + $key + ' is not enabled in ' + $name) }
    }
}
Test-Case 'Profile compatibility removes WiFi and warns about laptops' {
    $desktop=[pscustomobject]@{ HasWifi=$false; HasHdd=$false; HasSsd=$true; IsLaptop=$false; GpuVendors=@('NVIDIA') }
    $p=Get-SmartProfile 'GAMING'
    $compat=Get-ProfileCompatibility 'GAMING' $p.Profile $desktop
    Assert-True ($compat.Profile.Wifi -eq $false) 'WiFi stayed enabled without an adapter.'
    Assert-True (@($compat.Rows | Where-Object { $_.Item -eq 'WiFi' -and $_.Decision -eq 'OMITIR' }).Count -eq 1) 'The WiFi omission lacks a reason.'
    $laptop=[pscustomobject]@{ HasWifi=$true; HasHdd=$false; HasSsd=$true; IsLaptop=$true; GpuVendors=@('AMD') }
    $c2=Get-ProfileCompatibility 'MAXIMO RENDIMIENTO' (Get-SmartProfile 'MAXIMO RENDIMIENTO').Profile $laptop
    Assert-True (@($c2.Rows | Where-Object { $_.Item -match 'MAXIMO' -and $_.Decision -eq 'MANUAL' }).Count -eq 1) 'Laptop warning missing for max performance.'
    $hd=[pscustomobject]@{ HasWifi=$true; HasHdd=$true; HasSsd=$false; IsLaptop=$false; GpuVendors=@() }
    $c3=Get-ProfileCompatibility 'GAMING' (Get-SmartProfile 'GAMING').Profile $hd
    Assert-True (@($c3.Rows | Where-Object { $_.Item -eq 'Servicios' }).Count -eq 1) 'HDD services caveat missing.'
}
Test-Case 'Deep profile and seven-state decisions cover unavailable hardware' {
    $inv=[pscustomobject]@{
        Computer='TEST'; OS=[pscustomobject]@{Build='22631'}; System=[pscustomobject]@{IsLaptop=$false}
        Cpu=[pscustomobject]@{Vendor='AuthenticAMD';Name='AMD Ryzen 5 5600X';Cores=6;Threads=12;Generation='Ryzen serie 5'}
        Gpus=@([pscustomobject]@{Vendor='NVIDIA';Name='NVIDIA GeForce RTX 3060';VramMB=4095})
        Ram=[pscustomobject]@{TotalMB=16384;Type='DDR4';Channels='Dual Channel';SpeedMHz=3200;ConfiguredMHz=2400;Modules=@();ModuleCount=2}
        Storage=[pscustomobject]@{ Disks=@([pscustomobject]@{Name='KIOXIA';MediaType='SSD';BusType='NVMe';Health='Healthy';Wear=4;TemperatureC=40;Firmware='1';PowerOnHours=100}); Trim='Habilitado' }
        Network=@([pscustomobject]@{Description='Intel I225-V'})
        Problems=@()
        Board=[pscustomobject]@{Manufacturer='ASUSTeK';Model='B550-F';BiosVendor='AMI';BiosVersion='3002';BiosDate='2024-01-01';BiosMode='UEFI';SecureBoot='Habilitado';Tpm='Presente y listo'}
    }
    $deep=Get-DeepProfile $inv
    Assert-True ($deep.CpuCores -eq 6 -and $deep.CpuThreads -eq 12) 'Deep CPU data missing.'
    Assert-True ($deep.VramMB -eq 4095 -and $deep.RamGB -eq 16) 'Deep GPU or RAM data missing.'
    Assert-True (@($deep.SmartWarnings).Count -eq 0) 'Healthy disk produced SMART warnings.'
    $rows=@(Get-AutoDecisions $deep)
    Assert-True (@($rows | Where-Object { $_.State -eq 'MANUAL' -and $_.Item -match 'BIOS' }).Count -eq 1) 'BIOS is not MANUAL.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'BLOQUEADO POR SEGURIDAD' -and $_.Item -match 'Overclock' }).Count -eq 1) 'Overclock is not blocked.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'OMITIR' -and $_.Item -match 'TCP' }).Count -eq 1) 'TCP tweaks are not omitted.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'MANUAL' -and $_.Item -eq 'Perfil de memoria XMP/EXPO' }).Count -eq 1) 'XMP off was not detected from the measured speeds.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'NO COMPATIBLE' -and $_.Item -match 'Intel Application' }).Count -eq 1) 'Intel-only feature was offered on AMD.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'NO DISPONIBLE' -and $_.Item -match 'Temperaturas' }).Count -eq 1) 'Missing sensors were not reported as unavailable.'
    Assert-True (@($rows | Where-Object { $_.State -eq 'DIAGNOSTICAR' -and $_.Item -match 'Linea base' }).Count -eq 1) 'Missing baseline was not flagged.'
}
Test-Case 'Unused Windows features never include Store, Defender or Update' {
    $rows=@(Get-UnusedFeatureReport)
    Assert-True (@($rows | Where-Object { $_.Componente -match 'Store' -and $_.Decision -eq 'BLOQUEADO POR SEGURIDAD' }).Count -eq 1) 'Store was not protected.'
    Assert-True (@($rows | Where-Object { $_.Componente -match 'OneDrive' }).Count -eq 1) 'OneDrive was not evaluated.'
    foreach($row in $rows){
        if($row.Id){ Assert-True ($script:Settings.ContainsKey($row.Id)) ('Unknown setting id: ' + $row.Id) }
        Assert-True ($row.Decision -ne 'APLICAR' -or $row.Id) 'An applicable row has no setting id.'
    }
}

$failed=@($script:Results | Where-Object {-not $_.Passed})
$report=[pscustomobject]@{AppVersion=$script:Version;PowerShell=$PSVersionTable.PSVersion.ToString();Date=(Get-Date -Format o);Total=$script:Results.Count;Passed=($script:Results.Count-$failed.Count);Failed=$failed.Count;Tests=$script:Results.ToArray()}
Save-Json (Join-Path $WorkRoot 'resultado.json') $report
Write-Host ''
Write-Host ('RESULTADO: {0}/{1} correctas; {2} fallos.' -f $report.Passed,$report.Total,$report.Failed)
Write-Host ('Informe local: ' + (Join-Path $WorkRoot 'resultado.json'))
Write-Host 'Pruebas con mocks y archivos de prueba. No se ha optimizado Windows ni ejecutado codigo descargado.'
if ($failed.Count) { exit 1 } else { exit 0 }
