# PulsoPC 3.3 - Modulo de controladores: dispositivos con error, desconocidos y drivers a revisar.
# Solo diagnostica. No desinstala, no sustituye y no descarga controladores.

$script:DeviceErrorText = @{
    1='No configurado correctamente'; 3='Controlador danado o memoria insuficiente'; 10='El dispositivo no puede iniciarse'
    12='Recursos insuficientes'; 14='Requiere reiniciar el equipo'; 18='Hay que reinstalar los controladores'
    19='Fallo al leer el registro'; 21='Windows esta quitando el dispositivo'; 22='Deshabilitado'
    24='Dispositivo ausente'; 28='No hay controlador instalado'; 31='No puede cargar el controlador'
    32='Controlador de inicio deshabilitado'; 37='El controlador no pudo inicializarse'
    39='Controlador danado o ausente'; 43='El dispositivo se detuvo tras un error'
    45='No conectado actualmente'; 52='Firma del controlador no verificada'
}
$script:VendorLinks = @{
    '10DE' = @{ Name='NVIDIA'; Url='https://www.nvidia.com/es-es/drivers/' }
    '1002' = @{ Name='AMD'; Url='https://www.amd.com/es/support' }
    '1022' = @{ Name='AMD'; Url='https://www.amd.com/es/support' }
    '8086' = @{ Name='Intel'; Url='https://www.intel.com/content/www/us/en/support/detect.html' }
    '8087' = @{ Name='Intel'; Url='https://www.intel.com/content/www/us/en/support/detect.html' }
    '10EC' = @{ Name='Realtek'; Url='https://www.realtek.com/Download/List?cate_id=593' }
    '14E4' = @{ Name='Broadcom'; Url='https://www.broadcom.com/support' }
    '168C' = @{ Name='Qualcomm Atheros'; Url='https://www.qualcomm.com/support' }
    '1B21' = @{ Name='ASMedia'; Url='https://www.asmedia.com.tw/' }
}

function Get-DeviceErrorText($Code) {
    if ($null -eq $Code) { return 'Sin error' }
    $key = 0
    if (-not [int]::TryParse([string]$Code, [ref]$key)) { return 'Codigo no interpretado' }
    if ($script:DeviceErrorText.ContainsKey($key)) { return $script:DeviceErrorText[$key] }
    return ('Codigo ' + $key + ' (no documentado aqui)')
}

function Get-DeviceSeverity($Code) {
    # Alta: el dispositivo no funciona. Media: funciona mal o puede fallar. Baja: deshabilitado/ausente.
    $key = 0
    if ($null -eq $Code -or -not [int]::TryParse([string]$Code, [ref]$key)) { return 'Baja' }
    if ($key -in @(3,10,19,28,31,37,39,43)) { return 'Alta' }
    if ($key -in @(1,12,18,21,24,32,52)) { return 'Media' }
    return 'Baja'
}

function Get-HardwareVendorLink([string]$HardwareId) {
    if (-not $HardwareId) { return $null }
    $m = [regex]::Match($HardwareId, 'VEN_([0-9A-Fa-f]{4})')
    if (-not $m.Success) { return $null }
    $ven = $m.Groups[1].Value.ToUpper()
    if ($script:VendorLinks.ContainsKey($ven)) { return $script:VendorLinks[$ven] }
    return $null
}

function Get-DriverReport {
    $devices = @(); $unsigned = @(); $byClass = @{}
    try {
        foreach ($d in @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue)) {
            $code = 0
            if ($d.PSObject.Properties['ConfigManagerErrorCode'] -and $null -ne $d.ConfigManagerErrorCode) { $code = [int]$d.ConfigManagerErrorCode }
            $name = ''; if ($d.PSObject.Properties['Name']) { $name = ([string]$d.Name).Trim() }
            $hw = ''; if ($d.PSObject.Properties['HardwareID'] -and $d.HardwareID) { $hw = (@($d.HardwareID)[0]) }
            $class = ''; if ($d.PSObject.Properties['PNPClass']) { $class = [string]$d.PNPClass }
            if ($class) { if (-not $byClass.ContainsKey($class)) { $byClass[$class] = 0 }; $byClass[$class]++ }
            if ($code -eq 0) { continue }
            $link = Get-HardwareVendorLink $hw
            $devices += [pscustomobject]@{
                Name=$name; Class=$class; ErrorCode=$code; ErrorText=(Get-DeviceErrorText $code)
                Severity=(Get-DeviceSeverity $code); HardwareId=$hw
                Vendor=$(if ($link) { $link.Name } else { '' })
                VendorUrl=$(if ($link) { $link.Url } else { '' })
                Unknown=($code -eq 28 -or (-not $class))
                Recommended=(Get-DeviceRecommendation $code $name $link)
            }
        }
    } catch { Write-Audit ('Dispositivos no consultables: ' + $_.Exception.Message) }
    try {
        foreach ($drv in @(Get-CimInstance -ClassName Win32_PnPSignedDriver -ErrorAction SilentlyContinue)) {
            $signer = ''
            if ($drv.PSObject.Properties['Signer']) { $signer = [string]$drv.Signer }
            if ($signer) { continue }
            $name = ''
            if ($drv.PSObject.Properties['DeviceName'] -and $drv.DeviceName) { $name = [string]$drv.DeviceName }
            if (-not $name) { continue }
            $unsigned += [pscustomobject]@{ Device=$name; Provider=$(if ($drv.PSObject.Properties['DriverProviderName']) { [string]$drv.DriverProviderName } else { '' }); Version=$(if ($drv.PSObject.Properties['DriverVersion']) { [string]$drv.DriverVersion } else { '' }) }
            if ($unsigned.Count -ge 15) { break }
        }
    } catch { Write-Audit ('Firmas de controladores no consultables: ' + $_.Exception.Message) }
    return [pscustomobject]@{
        Schema=1; Time=(Get-Date -Format o); Computer=$env:COMPUTERNAME
        Devices=@($devices); Unsigned=@($unsigned); Classes=$byClass
        HighCount=@($devices | Where-Object { $_.Severity -eq 'Alta' }).Count
        MediumCount=@($devices | Where-Object { $_.Severity -eq 'Media' }).Count
        TotalDevices=@($byClass.Values | Measure-Object -Sum).Sum
    }
}

function Get-DeviceRecommendation($Code, [string]$Name, $Link) {
    $key = 0
    if ($Code -and -not [int]::TryParse([string]$Code, [ref]$key)) { $key = 0 }
    if ($key -eq 28) { return 'Falta el controlador. Usa Windows Update o la pagina oficial del fabricante del dispositivo; comprueba el ID de hardware antes de instalar nada.' }
    if ($key -eq 22) { return 'Esta deshabilitado. Si lo necesitas, se habilita desde el Administrador de dispositivos (no se hace aqui).' }
    if ($key -eq 10 -or $key -eq 31 -or $key -eq 43) {
        if ($Link) { return ('Reinstala el controlador desde la pagina oficial de ' + $Link.Name + ' y comprueba la version instalada.') }
        return 'Reinstala el controlador firmado del fabricante del equipo o del dispositivo.'
    }
    if ($key -eq 12) { return 'Faltan recursos (IRQ, memoria o puerto). Revisa si hay dispositivos duplicados o BIOS antigua.' }
    return 'Revisa el dispositivo en el Administrador de dispositivos y actualiza desde el fabricante si el problema continua.'
}

function Show-DriverReport($Report) {
    Write-Info 'CONTROLADORES Y DISPOSITIVOS (solo lectura)'
    Write-Host ('Dispositivos PnP enumerados: ' + $(if ($null -ne $Report.TotalDevices) { $Report.TotalDevices } else { 'no consultable' }))
    Write-Host ('Con error: ' + @($Report.Devices).Count + ' (graves: ' + $Report.HighCount + ', medios: ' + $Report.MediumCount + ')')
    if (@($Report.Devices).Count) {
        $Report.Devices | Format-Table Severity,Name,Class,ErrorCode,ErrorText,Vendor -AutoSize | Out-Host
        Write-Host ''
        foreach ($d in @($Report.Devices | Where-Object { $_.Severity -in @('Alta','Media') })) {
            Write-Host ('- ' + $d.Name + ': ' + $d.ErrorText) -ForegroundColor Yellow
            Write-Host ('  ' + $d.Recommended)
            if ($d.HardwareId) { Write-Host ('  ID de hardware: ' + $d.HardwareId) -ForegroundColor DarkGray }
            if ($d.VendorUrl) { Write-Host ('  Web oficial: ' + $d.VendorUrl) -ForegroundColor DarkGray }
        }
    } else { Write-Host 'No se detectaron dispositivos con error.' }
    if (@($Report.Unsigned).Count) {
        Write-Warn 'Controladores sin firma reportada (revisar procedencia):'
        $Report.Unsigned | Format-Table Device,Provider,Version -AutoSize | Out-Host
    } else { Write-Host 'Controladores sin firma: ninguno detectado.' }
    Write-Warn 'PulsoPC no desinstala, no sustituye ni descarga controladores. Instala solo desde el fabricante.'
    return $Report
}

function Save-DriverReport($Report) {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { [void](New-Item -ItemType Directory -Path $script:DataRoot -Force) }
    $file = Join-Path $script:DataRoot ('CONTROLADORES-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
    Save-Json $file $Report
    return $file
}

function Invoke-DriverMode {
    $report = Get-DriverReport
    [void](Show-DriverReport $report)
    [void](Show-Recommendations (Get-DiagnosticDecisions -Drv $report))
    Write-Info ('Informe guardado: ' + (Save-DriverReport $report))
    return $report
}
