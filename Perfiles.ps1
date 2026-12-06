# PulsoPC 4.0 - Perfiles inteligentes y automatizacion por hardware.
# Ocho perfiles que solo activan categorias compatibles con el equipo detectado.
# Los perfiles no inventan compatibilidad: lo que depende de BIOS, panel de GPU o hardware ausente queda MANUAL.

$script:SmartProfileNames = @(
    'EQUILIBRADO','GAMING','MAXIMO RENDIMIENTO','BAJA LATENCIA',
    'TRABAJO Y PRODUCTIVIDAD','PORTATIL Y AUTONOMIA','MAXIMA ESTABILIDAD','PERSONALIZADO'
)

$script:SmartProfileCategories = @{
    'EQUILIBRADO' = @('Visual','MicrosoftExtras','Background','Gaming','AI','TempCaches','DeliveryCache','DriveOptimization','Power','Wifi','Debloat','Diagnostics')
    'GAMING' = @('Visual','MicrosoftExtras','Background','Gaming','AI','TempCaches','DeliveryCache','DriveOptimization','Power','Wifi','Services','Debloat','Diagnostics')
    'MAXIMO RENDIMIENTO' = @('Visual','MicrosoftExtras','Background','Gaming','Power','Wifi','Services','DriveOptimization','Debloat','Diagnostics')
    'BAJA LATENCIA' = @('Visual','Background','Gaming','Power','Wifi','Services','Diagnostics')
    'TRABAJO Y PRODUCTIVIDAD' = @('MicrosoftExtras','Gaming','TempCaches','DeliveryCache','DriveOptimization','Power','Wifi','Debloat','Diagnostics')
    'PORTATIL Y AUTONOMIA' = @('Visual','MicrosoftExtras','Background','Power','Wifi','TempCaches','Debloat','Diagnostics')
    'MAXIMA ESTABILIDAD' = @('DriveOptimization','Diagnostics')
    'PERSONALIZADO' = @()
}

$script:SmartProfileDescriptions = @{
    'EQUILIBRADO' = 'Ajustes seguros y reversibles de Windows, sin tocar servicios ni almacenamiento agresivo.'
    'GAMING' = 'Modo Juego, sin captura si no grabas, plan de energia y limpieza de caches de shaders. No toca antivirus ni servicios esenciales.'
    'MAXIMO RENDIMIENTO' = 'Anade servicios prescindibles y limpieza; no modifica voltajes, frecuencias ni limites de potencia.'
    'BAJA LATENCIA' = 'Enfocado a juegos y red medida: juegos, segundo plano y servicios prescindibles. Sin promesas de ping.'
    'TRABAJO Y PRODUCTIVIDAD' = 'Menos anuncios y sugerencias, energia equilibrada, sin desactivar busqueda ni servicios de seguridad.'
    'PORTATIL Y AUTONOMIA' = 'Equilibrado, sin Alto rendimiento; evita desactivar servicios que ayudan a la bateria.'
    'MAXIMA ESTABILIDAD' = 'Solo diagnostico y optimizacion de unidad: no cambia servicios, red, energia ni efectos. Para equipos criticos.'
    'PERSONALIZADO' = 'Usa el perfil guardado en el menu 12, con tus exclusiones.'
}

function Get-SmartProfile([string]$Name) {
    if ($script:SmartProfileNames -notcontains $Name) { throw ('Perfil no valido: ' + $Name) }
    $profile = $script:DefaultProfile | ConvertTo-Json | ConvertFrom-Json
    if ($Name -eq 'PERSONALIZADO') {
        return [pscustomobject]@{ Name=$Name; Description=$script:SmartProfileDescriptions[$Name]; Profile=(Get-V2Profile) }
    }
    foreach ($prop in $profile.PSObject.Properties) {
        if ($prop.Name -ne 'Schema') { $profile.($prop.Name) = $false }
    }
    foreach ($key in @($script:SmartProfileCategories[$Name])) {
        if ($profile.PSObject.Properties[$key]) { $profile.($key) = $true }
    }
    return [pscustomobject]@{ Name=$Name; Description=$script:SmartProfileDescriptions[$Name]; Profile=$profile }
}

function Get-ProfileCompatibility($Name, $Profile, $Hardware) {
    # Ajusta el perfil al hardware y explica cada descarte. No bloquea el perfil, solo omite lo inviable.
    $p = $Profile | ConvertTo-Json | ConvertFrom-Json
    $rows = @()
    if (-not $Hardware) { return [pscustomobject]@{ Profile=$p; Rows=@() } }
    if ($p.Wifi -and $Hardware.HasWifi -eq $false) {
        $p.Wifi = $false
        $rows += [pscustomobject]@{ Item='WiFi'; Decision='OMITIR'; Reason='No se detecto adaptador WiFi en este equipo.' }
    }
    if ($p.Services -and $Hardware.HasHdd -and -not $Hardware.HasSsd) {
        $rows += [pscustomobject]@{ Item='Servicios'; Decision='MANUAL'; Reason='El sistema esta en HDD: se omite SysMain y Windows Search para no quitar sus ventajas; el resto se decide uno a uno.' }
    }
    if ($p.Power -and $Hardware.IsLaptop) {
        $rows += [pscustomobject]@{ Item='Energia'; Decision='APLICAR'; Reason='Portatil: se usa Equilibrado; Alto rendimiento solo con corriente.' }
    }
    if ($Name -eq 'MAXIMO RENDIMIENTO' -and $Hardware.IsLaptop) {
        $rows += [pscustomobject]@{ Item='Perfil MAXIMO RENDIMIENTO'; Decision='MANUAL'; Reason='En portatil aumenta consumo, calor y ruido. Se aplica igual porque lo has elegido, pero vigila las temperaturas.' }
    }
    if ($Name -eq 'PORTATIL Y AUTONOMIA' -and -not $Hardware.IsLaptop) {
        $rows += [pscustomobject]@{ Item='Perfil de portatil'; Decision='OMITIR'; Reason='Este equipo es de sobremesa: el perfil de autonomia no aporta nada. Usa EQUILIBRADO.' }
    }
    if (@($Hardware.GpuVendors).Count -eq 0) {
        $rows += [pscustomobject]@{ Item='Perfil de GPU'; Decision='DIAGNOSTICAR'; Reason='No se pudo identificar la GPU: no se propone ningun perfil de panel.' }
    }
    return [pscustomobject]@{ Profile=$p; Rows=@($rows) }
}

function Get-AutomationProposal($Hardware) {
    # Propuestas automaticas por fabricante: se preparan y se explican, no se aplican solas.
    $rows = @()
    if (-not $Hardware) { return @() }
    foreach ($vendor in @($Hardware.GpuVendors)) {
        if ($vendor -eq 'NVIDIA') { $rows += [pscustomobject]@{ Area='NVIDIA'; Decision='MANUAL'; Proposal='Perfil GAMING en el Panel de control de NVIDIA y GPU dedicada por juego en Configuracion > Pantalla > Graficos.'; Why='No hay API oficial documentada para escribir esos ajustes desde PowerShell.' } }
        if ($vendor -eq 'AMD') { $rows += [pscustomobject]@{ Area='AMD'; Decision='MANUAL'; Proposal='Anti-Lag y FreeSync en Adrenalin; PBO y Curve Optimizer solo en BIOS o Ryzen Master.'; Why='Cambiar voltajes o limites sin control puede provocar inestabilidad.' } }
        if ($vendor -eq 'Intel') { $rows += [pscustomobject]@{ Area='Intel'; Decision='MANUAL'; Proposal='Revisar Resizable BAR en BIOS y usar Intel Graphics Software / DSA para drivers.'; Why='PulsoPC no instala drivers ni cambia la BIOS.' } }
    }
    if ($Hardware.CpuVendor -eq 'AMD') { $rows += [pscustomobject]@{ Area='CPU AMD'; Decision='MANUAL'; Proposal='SMT y CPPC en BIOS; PBO/Curve Optimizer solo con intervencion y pruebas de estabilidad.'; Why='No se automatiza ningun ajuste de voltaje o frecuencia.' } }
    if ($Hardware.CpuVendor -eq 'Intel') { $rows += [pscustomobject]@{ Area='CPU Intel'; Decision='MANUAL'; Proposal='PL1/PL2 y Turbo en BIOS o Intel XTU; no se cambian desde PulsoPC.'; Why='Los limites de potencia afectan a temperatura y estabilidad.' } }
    if ($Hardware.BiosMode -match 'UEFI') {
        $rows += [pscustomobject]@{ Area='BIOS/UEFI'; Decision='MANUAL'; Proposal='XMP/EXPO, Resizable BAR y Above 4G segun la guia de la opcion 25.'; Why='No existe una API universal segura para escribir variables UEFI.' }
    }
    $rows += [pscustomobject]@{ Area='Automatizacion segura'; Decision='APLICAR'; Proposal='Ajustes de Windows, servicios prescindibles, limpieza con vista previa y perfiles por hardware.'; Why='Todo tiene mecanismo nativo, verificacion y reversion desde el menu 10.' }
    return @($rows)
}

function Show-SmartProfileList {
    Write-Info 'PERFILES INTELIGENTES'
    for ($i=0; $i -lt $script:SmartProfileNames.Count; $i++) {
        $name = $script:SmartProfileNames[$i]
        Write-Host ('{0,2} - {1}' -f ($i+1), $name)
        Write-Host ('     ' + $script:SmartProfileDescriptions[$name]) -ForegroundColor DarkGray
    }
}

function Invoke-PerfilesMode {
    Show-SmartProfileList
    $pick = Read-Host 'Numero de perfil (Enter cancela)'
    if ([string]::IsNullOrWhiteSpace($pick)) { return $null }
    $n = 0
    if (-not [int]::TryParse($pick, [ref]$n) -or $n -lt 1 -or $n -gt $script:SmartProfileNames.Count) { throw 'Seleccion invalida.' }
    $name = $script:SmartProfileNames[$n-1]
    $smart = Get-SmartProfile $name
    $inv = $null
    try { $inv = Get-Inventario } catch { $inv = $null }
    $hardware = $null
    if ($inv) { $hardware = Get-HardwareProfile $inv }
    $compat = Get-ProfileCompatibility $name $smart.Profile $hardware
    $plan = New-IntegratedPlan $compat.Profile
    Write-Host ''
    Write-Info ('PERFIL ' + $name + ': ' + $smart.Description)
    foreach ($row in @($compat.Rows)) {
        Write-Host ('  [' + $row.Decision + '] ' + $row.Item + ': ' + $row.Reason) -ForegroundColor $(if ($row.Decision -eq 'OMITIR') { 'DarkGray' } else { 'Yellow' })
    }
    Show-PlanScope $compat.Profile
    Write-Host ''
    Write-Info 'AUTOMATIZACION PROPUESTA PARA ESTE EQUIPO'
    foreach ($a in @(Get-AutomationProposal $hardware)) {
        Write-Host ('  [' + $a.Decision + '] ' + $a.Area + ': ' + $a.Proposal) -ForegroundColor $(if ($a.Decision -eq 'APLICAR') { 'Green' } else { 'Yellow' })
        Write-Host ('     ' + $a.Why) -ForegroundColor DarkGray
    }
    if (-not (Confirm-Word ('Ejecutar el perfil ' + $name + '? Se crea proteccion y cada paso se puede revertir desde el menu 10 (salvo archivos borrados).') 'APLICAR')) { return $smart }
    if (-not $script:Session) { Prepare-Protection -AlreadyConfirmed }
    Assert-Protection
    [void](Start-FaseRun $false)
    try { Execute-IntegratedPlan $plan }
    finally { Complete-FaseRun }
    return $smart
}
