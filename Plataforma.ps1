# PulsoPC 4.0 - Plataforma: BIOS/UEFI, RAM y almacenamiento SSD/NVMe.
# Diagnostica y genera guias concretas para la placa detectada. No escribe variables UEFI,
# no flashea BIOS, no cambia voltajes y no aplica configuraciones de otra placa.

$script:BoardSupportUrls = @(
    @{ Match='ASUS'; Url='https://www.asus.com/support/' }
    @{ Match='MSI'; Url='https://www.msi.com/support' }
    @{ Match='Gigabyte'; Url='https://www.gigabyte.com/Support' }
    @{ Match='ASRock'; Url='https://www.asrock.com/support/index.asp' }
    @{ Match='Lenovo'; Url='https://support.lenovo.com/' }
    @{ Match='Dell'; Url='https://www.dell.com/support' }
    @{ Match='HP|Hewlett'; Url='https://support.hp.com/' }
)

function Get-BoardSupportUrl([string]$Manufacturer) {
    foreach ($b in $script:BoardSupportUrls) { if ($Manufacturer -match $b.Match) { return $b.Url } }
    return ''
}

function Get-BiosReport {
    $inv = $null
    try { $inv = Get-Inventario } catch { $inv = $null }
    $report = [pscustomobject]@{
        Computer=$env:COMPUTERNAME; Time=(Get-Date -Format o)
        Board=''; BoardManufacturer=''; BiosVendor=''; BiosVersion=''; BiosDate=''; BiosAgeMonths=$null
        BootMode='no consultable'; SecureBoot='no consultable'; Tpm='no consultable'
        Cpu=''; CpuVendor=''; Chipset='no consultable'; Virtualization=$null
        RamTotalGB=$null; RamSpeedMHz=$null; RamConfiguredMHz=$null; RamModules=0; RamChannels=''
        SupportUrl=''; IsLaptop=$false; Battery=@()
    }
    if ($inv) {
        $report.Board = $inv.Board.Model
        $report.BoardManufacturer = $inv.Board.Manufacturer
        $report.BiosVendor = $inv.Board.BiosVendor
        $report.BiosVersion = $inv.Board.BiosVersion
        $report.BiosDate = $inv.Board.BiosDate
        $report.BootMode = $inv.Board.BiosMode
        $report.SecureBoot = $inv.Board.SecureBoot
        $report.Tpm = $inv.Board.Tpm
        $report.Cpu = $inv.Cpu.Name
        $report.CpuVendor = $inv.Cpu.Vendor
        $report.Virtualization = $inv.Cpu.Virtualization
        if ($inv.Ram.TotalMB) { $report.RamTotalGB = [math]::Round([double]$inv.Ram.TotalMB/1024,1) }
        $report.RamSpeedMHz = $inv.Ram.SpeedMHz
        $report.RamConfiguredMHz = $inv.Ram.ConfiguredMHz
        $report.RamModules = $inv.Ram.ModuleCount
        $report.RamChannels = $inv.Ram.Channels
        $report.IsLaptop = [bool]$inv.System.IsLaptop
        if ($report.BiosDate) {
            try { $report.BiosAgeMonths = [int](((Get-Date) - [datetime]$report.BiosDate).TotalDays / 30) } catch { }
        }
    }
    $report.SupportUrl = Get-BoardSupportUrl $report.BoardManufacturer
    $report.Chipset = Get-ChipsetName
    try { $report.Battery = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue) } catch { $report.Battery = @() }
    return $report
}

function Get-BiosGuide($Report) {
    # Recomendaciones concretas con valor actual cuando Windows puede leerlo. Donde no hay API, MANUAL.
    $rows = @()
    $vendor = ''
    if ($Report.BiosVendor) { $vendor = $Report.BiosVendor }
    $where = 'BIOS/UEFI en modo avanzado; los nombres de menu varian segun el modelo. Referencia: ' + $(if ($Report.SupportUrl) { $Report.SupportUrl } else { 'manual de la placa' })
    $memCurrent = 'no disponible'
    if ($Report.RamConfiguredMHz -and $Report.RamSpeedMHz) {
        $memCurrent = ([string]$Report.RamConfiguredMHz + ' MHz configurados de ' + [string]$Report.RamSpeedMHz + ' MHz admitidos')
    } elseif ($Report.RamConfiguredMHz) { $memCurrent = ([string]$Report.RamConfiguredMHz + ' MHz configurados') }
    $memDecision = 'MANUAL'
    $memWhy = 'Activa XMP (Intel), DOCP (ASUS/AMD) o EXPO (AMD) solo si la memoria y la placa lo admiten.'
    if ($Report.RamSpeedMHz -and $Report.RamConfiguredMHz -and ([int]$Report.RamSpeedMHz - [int]$Report.RamConfiguredMHz) -ge 100) {
        $memWhy = 'La memoria admite mas frecuencia de la que tiene configurada: XMP/DOCP/EXPO parece desactivado. Activarlo puede dar mas ancho de banda, con riesgo de inestabilidad si el modulo no esta validado con esta placa.'
    }
    $rows += [pscustomobject]@{ Ajuste='XMP / DOCP / EXPO'; Actual=$memCurrent; Recomendado=$memDecision; Beneficio=$memWhy; Riesgo='Si el equipo no arranca, apaga y vuelve a entrar en BIOS: la mayoria de placas restauran los valores seguros automaticamente.'; Restaurar='Desactiva el perfil de memoria (Auto/Disabled) y guarda.'; Donde=$where }
    $rebarCurrent = 'no comprobable desde Windows'
    $rows += [pscustomobject]@{ Ajuste='Resizable BAR / Above 4G Decoding'; Actual=$rebarCurrent; Recomendado='MANUAL'; Beneficio='Permite a la CPU acceder a toda la VRAM; algunos juegos mejoran, otros no cambian. Requiere GPU, placa y BIOS compatibles.'; Riesgo='Con hardware no compatible puede impedir el arranque o empeorar; se revierte en BIOS.'; Restaurar='Deja Above 4G y Re-Size BAR en el valor anterior.'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='SMT / Hyper-Threading'; Actual=$(if ($null -ne $Report.Virtualization) { 'CPU detectada' } else { 'no consultable' }); Recomendado='MANUAL'; Beneficio='Activado da mas hilos y suele rendir mejor en juegos modernos y multitarea.'; Riesgo='Desactivarlo reduce rendimiento en la mayoria de cargas.'; Restaurar='Vuelve a Enabled.'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='Virtualizacion (SVM / VT-x) e IOMMU'; Actual=$(if ($Report.Virtualization -eq $true) { 'visible para Windows' } else { 'no confirmado' }); Recomendado='MANUAL'; Beneficio='Necesario para maquinas virtuales, WSL2 y algunas funciones de seguridad.'; Riesgo='Desactivarlo no mejora el rendimiento de juegos de forma fiable y rompe la virtualizacion.'; Restaurar='Enabled.'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='Secure Boot'; Actual=$Report.SecureBoot; Recomendado='Mantener como esta'; Beneficio='Protege el arranque; no penaliza el rendimiento.'; Riesgo='Desactivarlo reduce seguridad y puede impedir anti-cheats que lo exigen.'; Restaurar='Enabled (o el valor original).'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='TPM 2.0'; Actual=$Report.Tpm; Recomendado='Mantener habilitado'; Beneficio='Requisito de Windows 11, BitLocker y algunas funciones de seguridad.'; Riesgo='Desactivarlo no mejora el rendimiento.'; Restaurar='Enabled / Firmware TPM.'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='Precision Boost Overdrive / Curve Optimizer (AMD)'; Actual='solo BIOS o Ryzen Master'; Recomendado='MANUAL'; Beneficio='Puede subir frecuencias sostenidas; no se aplica automaticamente y nunca se toca el voltaje.'; Riesgo='Un valor agresivo provoca inestabilidad o temperaturas altas. Se pierde la garantia si el ajuste es extremo.'; Restaurar='PBO en Auto y Curve Optimizer en 0.'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='PL1/PL2/Tau (Intel)'; Actual='solo BIOS o Intel XTU'; Recomendado='MANUAL'; Beneficio='Los limites de potencia del fabricante suelen ser el mejor equilibrio; subirlos da mas calor y consumo.'; Riesgo='Sostener limites altos puede degradar la refrigeracion y la estabilidad.'; Restaurar='Valores de fabrica (Auto).'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='Perfil de ventiladores'; Actual='no consultable'; Recomendado='MANUAL'; Beneficio='Un perfil silencioso reduce ruido; uno agresivo mantiene frecuencias altas.'; Riesgo='Ventilacion insuficiente acelera el throttling.'; Restaurar='Perfil anterior (Normal/Balanced).'; Donde=$where }
    $rows += [pscustomobject]@{ Ajuste='C-States'; Actual='no consultable'; Recomendado='Mantener en Auto'; Beneficio='Ahorra energia en reposo; desactivarlo rara vez mejora nada y aumenta el consumo.'; Riesgo='Desactivarlo sube temperatura y consumo en reposo.'; Restaurar='Auto.'; Donde=$where }
    if ($Report.IsLaptop) {
        $rows += [pscustomobject]@{ Ajuste='Perfil de energia del portatil'; Actual='Windows: plan activo'; Recomendado='Equilibrado'; Beneficio='Mejor autonomia y temperaturas; el rendimiento maximo solo con corriente.'; Riesgo='El maximo rendimiento con bateria dura menos.'; Restaurar='Plan anterior.'; Donde='Windows > Energia y bateria' }
    }
    return @($rows)
}

function Show-BiosReport($Report) {
    Write-Info 'BIOS / UEFI (solo lectura)'
    Write-Host ('Placa: ' + $Report.BoardManufacturer + ' ' + $Report.Board + ' | chipset: ' + $Report.Chipset)
    Write-Host ('BIOS: ' + $Report.BiosVendor + ' ' + $Report.BiosVersion + ' (' + $Report.BiosDate + ')' + $(if ($null -ne $Report.BiosAgeMonths) { ' - ' + $Report.BiosAgeMonths + ' meses' } else { '' }))
    Write-Host ('Arranque: ' + $Report.BootMode + ' | Secure Boot: ' + $Report.SecureBoot + ' | TPM: ' + $Report.Tpm)
    Write-Host ('CPU: ' + $Report.Cpu + ' | virtualizacion: ' + $(if ($Report.Virtualization -eq $true) { 'visible' } else { 'no confirmada' }))
    Write-Host ('RAM: ' + $Report.RamTotalGB + ' GB | ' + $Report.RamModules + ' modulo(s) | ' + $Report.RamChannels + ' | ' + $Report.RamConfiguredMHz + ' MHz configurados de ' + $Report.RamSpeedMHz + ' admitidos')
    if ($Report.SupportUrl) { Write-Host ('Soporte oficial: ' + $Report.SupportUrl) }
    if ($null -ne $Report.BiosAgeMonths -and $Report.BiosAgeMonths -ge 24) {
        Write-Warn 'La BIOS tiene mas de 2 anos. Una version mas reciente puede corregir compatibilidad de memoria o estabilidad, pero actualizarla conlleva riesgo: no se hace desde aqui.'
    }
    Write-Host ''
    Write-Info 'GUIA DE CONFIGURACION (manual, para esta placa)'
    Get-BiosGuide $Report | Format-Table -AutoSize -Wrap | Out-Host
    Write-Warn 'PulsoPC no escribe variables UEFI, no flashea la BIOS y no cambia voltajes ni overclock. Todo esto se hace en la BIOS, con tu confirmacion.'
    Write-Host 'Antes de cambiar algo: anota el valor anterior y comprueba como restaurar la BIOS en el manual de la placa.' -ForegroundColor DarkGray
    return $Report
}

function Get-PagefileDecision([double]$RamGB, [double]$FreeGB, $PagingFiles) {
    # No existe un pagefile universal: se decide con RAM, espacio libre y configuracion actual.
    $entries = @($PagingFiles | Where-Object { $_ })
    if ($FreeGB -gt 0 -and $FreeGB -lt 9) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason=('Quedan ' + [math]::Round($FreeGB,1) + ' GB libres: fijar el pagefile podria dejar el equipo sin espacio al reiniciar.') }
    }
    if (-not $entries.Count) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason='Windows gestiona el archivo de paginacion automaticamente; no hay motivo para fijarlo.' }
    }
    if ($RamGB -ge 32) {
        return [pscustomobject]@{ Decision='OMITIR'; Reason=('Con ' + $RamGB + ' GB y gestion automatica no hace falta fijar el pagefile; un tamano fijo no mejora el rendimiento.') }
    }
    if ($RamGB -gt 0 -and $RamGB -lt 8) {
        return [pscustomobject]@{ Decision='MANUAL'; Reason=('Con ' + $RamGB + ' GB el pagefile es necesario. Dejalo gestionado por Windows o ajustalo solo con un motivo concreto y comprobando el espacio libre.') }
    }
    return [pscustomobject]@{ Decision='MANUAL'; Reason='El pagefile depende de tus aplicaciones y del espacio libre. PulsoPC no aplica un tamano fijo universal.' }
}

function Get-RamReport {
    $inv = $null
    try { $inv = Get-Inventario } catch { $inv = $null }
    $os = $null
    try { $os = Get-SystemInfo } catch { $os = $null }
    $report = [pscustomobject]@{
        TotalMB=$null; FreeMB=$null; UsedMB=$null; CommittedMB=$null; Modules=@(); ModuleCount=0
        Type='Desconocido'; Channels=''; SpeedMHz=$null; ConfiguredMHz=$null
        Pagefile=@(); PagefileManaged=$true; TopConsumers=@(); PressurePercent=$null
    }
    if ($os) {
        if ($os.PSObject.Properties['TotalVisibleMemorySize'] -and $os.TotalVisibleMemorySize) { $report.TotalMB = [math]::Round([double]$os.TotalVisibleMemorySize/1KB,0) }
        if ($os.PSObject.Properties['FreePhysicalMemory'] -and $null -ne $os.FreePhysicalMemory) {
            $report.FreeMB = [math]::Round([double]$os.FreePhysicalMemory/1KB,0)
            if ($report.TotalMB) { $report.UsedMB = $report.TotalMB - $report.FreeMB }
        }
    }
    if ($report.TotalMB -and $null -ne $report.FreeMB) {
        $report.PressurePercent = [math]::Round((($report.TotalMB - $report.FreeMB) / $report.TotalMB) * 100,1)
    }
    if ($inv) {
        $report.Modules = @($inv.Ram.Modules); $report.ModuleCount = $inv.Ram.ModuleCount
        $report.Type = $inv.Ram.Type; $report.Channels = $inv.Ram.Channels
        $report.SpeedMHz = $inv.Ram.SpeedMHz; $report.ConfiguredMHz = $inv.Ram.ConfiguredMHz
    }
    try {
        $mem = @(Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Memory -ErrorAction Stop)[0]
        if ($mem -and $mem.PSObject.Properties['CommittedBytes'] -and $mem.CommittedBytes) { $report.CommittedMB = [math]::Round([double]$mem.CommittedBytes/1MB,0) }
    } catch { Write-Audit ('Memoria comprometida no disponible: ' + $_.Exception.Message) }
    try {
        $mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
        $props = Get-ItemProperty -LiteralPath $mm -ErrorAction Stop
        if ($props.PSObject.Properties['PagingFiles']) { $report.Pagefile = @($props.PagingFiles | Where-Object { $_ }) }
        $report.PagefileManaged = (-not @($report.Pagefile).Count)
    } catch { Write-Audit ('Pagefile no consultable: ' + $_.Exception.Message) }
    try {
        $report.TopConsumers = @(Get-Process -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First 8 | ForEach-Object { [pscustomobject]@{ Name=$_.ProcessName; MB=[math]::Round($_.WorkingSet64/1MB,1) } })
    } catch { }
    return $report
}

function Get-RamRecommendations($Report) {
    $rows = @()
    if ($Report.ConfiguredMHz -and $Report.SpeedMHz -and ([int]$Report.SpeedMHz - [int]$Report.ConfiguredMHz) -ge 100) {
        $rows += [pscustomobject]@{ Item='Perfil de memoria (XMP/DOCP/EXPO)'; Decision='MANUAL'; Reason=('Los modulos admiten ' + $Report.SpeedMHz + ' MHz y estan a ' + $Report.ConfiguredMHz + ' MHz. Se activa en BIOS; puede dar mas ancho de banda con riesgo de inestabilidad.') }
    }
    if ($Report.ModuleCount -eq 1 -and $Report.TotalMB -and ($Report.TotalMB/1024) -le 16) {
        $rows += [pscustomobject]@{ Item='Un solo modulo de memoria'; Decision='MANUAL'; Reason='Un segundo modulo igual habilita doble canal y mejora el ancho de banda; requiere comprar memoria compatible.' }
    }
    if ($Report.Channels -match 'Dual') {
        $rows += [pscustomobject]@{ Item='Canales de memoria'; Decision='OMITIR'; Reason='La configuracion ya parece de doble canal segun los zocalos SMBIOS.' }
    }
    if ($null -ne $Report.PressurePercent -and $Report.PressurePercent -ge 85) {
        $rows += [pscustomobject]@{ Item='Presion de memoria'; Decision='DIAGNOSTICAR'; Reason=('RAM usada al ' + $Report.PressurePercent + '%. Revisa los procesos de la lista; cerrar apps es decision tuya y ampliar RAM depende del equipo.') }
    }
    $ramGB = 0
    if ($Report.TotalMB) { $ramGB = [math]::Round([double]$Report.TotalMB/1024,1) }
    $freeGB = -1
    try { $freeGB = [math]::Round([double](Get-FreeSpaceMB $env:SystemDrive)/1024,1) } catch { $freeGB = -1 }
    $pf = Get-PagefileDecision $ramGB $freeGB $Report.Pagefile
    $rows += [pscustomobject]@{ Item='Archivo de paginacion'; Decision=$pf.Decision; Reason=$pf.Reason }
    $rows += [pscustomobject]@{ Item='Limpiadores de RAM'; Decision='OMITIR'; Reason='Vaciar caches utiles no mejora el rendimiento; Windows ya gestiona la memoria.' }
    return @($rows)
}

function Show-RamReport($Report) {
    Write-Info 'MEMORIA RAM (solo lectura)'
    Write-Host ('Total: ' + [math]::Round($Report.TotalMB/1024,1) + ' GB | usada: ' + [math]::Round($Report.UsedMB/1024,1) + ' GB (' + $Report.PressurePercent + '%) | comprometida: ' + $Report.CommittedMB + ' MB')
    Write-Host ('Modulos: ' + $Report.ModuleCount + ' | ' + $Report.Type + ' | ' + $Report.Channels + ' | ' + $Report.ConfiguredMHz + ' MHz configurados de ' + $Report.SpeedMHz + ' admitidos')
    foreach ($m in @($Report.Modules)) { Write-Host ('  ' + $m.Locator + ': ' + $m.CapacityMB + ' MB ' + $m.Type + ' ' + $m.Manufacturer + ' @ ' + $m.ConfiguredMHz + ' MHz') }
    Write-Host ('Pagefile: ' + $(if ($Report.PagefileManaged) { 'gestionado por Windows' } else { (@($Report.Pagefile) -join '; ') }))
    if (@($Report.TopConsumers).Count) {
        Write-Info 'Procesos que mas memoria usan:'
        $Report.TopConsumers | Format-Table -AutoSize | Out-Host
    }
    Write-Info 'Recomendaciones:'
    foreach ($r in @(Get-RamRecommendations $Report)) {
        Write-Host ('  [{0}] {1}: {2}' -f $r.Decision, $r.Item, $r.Reason) -ForegroundColor $(if ($r.Decision -eq 'OMITIR') { 'DarkGray' } elseif ($r.Decision -eq 'MANUAL') { 'Yellow' } else { 'Cyan' })
    }
    return $Report
}

function Get-StorageRecommendations($Inventory) {
    $rows = @()
    if (-not $Inventory) { return @([pscustomobject]@{ Item='Almacenamiento'; Decision='DIAGNOSTICAR'; Reason='No se pudo leer el inventario de discos.' }) }
    $disks = @($Inventory.Storage.Disks)
    if (-not $disks.Count) {
        return @([pscustomobject]@{ Item='Discos'; Decision='DIAGNOSTICAR'; Reason='Get-PhysicalDisk no devolvio discos: puede faltar el modulo de almacenamiento o permisos.' })
    }
    foreach ($d in $disks) {
        if ($d.Health -and [string]$d.Health -notmatch '(?i)^healthy$|^correcto$|^bien$|^ok$') {
            $rows += [pscustomobject]@{ Item=('Salud del disco ' + $d.Name); Decision='MANUAL'; Reason=('Windows informa "' + $d.Health + '". Copia tus datos y revisa la garantia; no se ejecutan pruebas destructivas.') }
        }
        if ($null -ne $d.Wear -and [int]$d.Wear -ge 80) {
            $rows += [pscustomobject]@{ Item=('Desgaste de ' + $d.Name); Decision='MANUAL'; Reason=('Desgaste del ' + $d.Wear + '%. Haz copia de seguridad y valora sustituir la unidad.') }
        }
        if ($null -ne $d.TemperatureC -and [int]$d.TemperatureC -ge 70) {
            $rows += [pscustomobject]@{ Item=('Temperatura de ' + $d.Name); Decision='DIAGNOSTICAR'; Reason=([string]$d.TemperatureC + ' C. Mejora la ventilacion o el disipador antes de cargarlo.') }
        }
        if ($d.Firmware) {
            $rows += [pscustomobject]@{ Item=('Firmware de ' + $d.Name); Decision='MANUAL'; Reason=('Version instalada: ' + $d.Firmware + '. Si el fabricante publica una mas nueva, se actualiza con su herramienta oficial; no se hace desde PulsoPC.') }
        }
    }
    foreach ($v in @($Inventory.Storage.Volumes)) {
        if ($v.SizeGB -gt 0 -and ($v.FreeGB / $v.SizeGB) -lt 0.10) {
            $rows += [pscustomobject]@{ Item=('Espacio libre en ' + $v.Letter); Decision='APLICAR'; Reason=('Solo ' + $v.FreeGB + ' GB libres de ' + $v.SizeGB + '. Usa la limpieza de la opcion 27; no se borra nada sin previsualizacion.') }
        }
    }
    if ($Inventory.Storage.Trim -match 'Deshabilitado') {
        $rows += [pscustomobject]@{ Item='TRIM'; Decision='APLICAR'; Reason='TRIM esta desactivado en un equipo con SSD/NVMe. Se puede reactivar con fsutil y es reversible.' }
    } elseif ($Inventory.Storage.Trim -match 'Habilitado') {
        $rows += [pscustomobject]@{ Item='TRIM'; Decision='OMITIR'; Reason='TRIM ya esta activo.' }
    } else {
        $rows += [pscustomobject]@{ Item='TRIM'; Decision='DIAGNOSTICAR'; Reason='No se pudo leer el estado de TRIM.' }
    }
    return @($rows)
}

function Invoke-TrimEnable {
    Assert-Protection
    $current = ''
    try { $current = ((& "$env:SystemRoot\System32\fsutil.exe" behavior query DisableDeleteNotify 2>&1) -join ' ') } catch { $current = '' }
    if ($current -match 'DisableDeleteNotify\s*=\s*0') { return 'OMITIR: TRIM ya estaba activado.' }
    $confirm = Confirm-Word 'Reactivar TRIM (recomendado en SSD/NVMe). Es reversible y no borra datos.' 'ACTIVAR'
    if (-not $confirm) { return 'OMITIR: el usuario cancelo.' }
    $out = @(& "$env:SystemRoot\System32\fsutil.exe" behavior set DisableDeleteNotify 0 2>&1)
    $after = ((& "$env:SystemRoot\System32\fsutil.exe" behavior query DisableDeleteNotify 2>&1) -join ' ')
    if ($after -notmatch 'DisableDeleteNotify\s*=\s*0') { throw ('Windows no activo TRIM: ' + ($out -join ' ')) }
    $x = $null
    try { $x = Initialize-Extras } catch { $x = $null }
    if ($x) {
        $x.Storage = @($x.Storage) + @([pscustomobject]@{ Kind='Trim'; Original=1; State='Applied'; Time=(Get-Date -Format o) }); Save-Session
    }
    Write-Audit 'TRIM reactivado.'
    return 'TRIM activado y verificado. Para deshacerlo: menu 10 (o fsutil behavior set DisableDeleteNotify 1).'
}

function Invoke-PlataformaMode {
    Write-Info 'BIOS/UEFI, RAM Y ALMACENAMIENTO'
    Write-Host '1 - Diagnostico de BIOS y guia para esta placa'
    Write-Host '2 - Analisis de RAM y pagefile'
    Write-Host '3 - Analisis de SSD/NVMe y TRIM'
    Write-Host '0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '1') { return (Show-BiosReport (Get-BiosReport)) }
    if ($choice -eq '2') { return (Show-RamReport (Get-RamReport)) }
    if ($choice -eq '3') {
        $inv = Get-Inventario
        Write-Info 'ALMACENAMIENTO (solo lectura)'
        foreach ($d in @($inv.Storage.Disks)) {
            Write-Host ('  {0} | {1} {2} | {3} GB | salud {4} | firmware {5} | horas {6} | {7} C | desgaste {8}' -f $d.Name, $d.MediaType, $d.BusType, $d.SizeGB, $d.Health, $d.Firmware, $(if ($null -eq $d.PowerOnHours) { 'n/d' } else { $d.PowerOnHours }), $(if ($null -eq $d.TemperatureC) { 'n/d' } else { $d.TemperatureC }), $(if ($null -eq $d.Wear) { 'n/d' } else { [string]$d.Wear + '%' }))
        }
        foreach ($v in @($inv.Storage.Volumes)) { Write-Host ('  Volumen ' + $v.Letter + ': ' + $v.FreeGB + ' GB libres de ' + $v.SizeGB) }
        Write-Host ('  TRIM: ' + $inv.Storage.Trim)
        $recs = @(Get-StorageRecommendations $inv)
        foreach ($r in $recs) { Write-Host ('  [{0}] {1}: {2}' -f $r.Decision, $r.Item, $r.Reason) -ForegroundColor $(if ($r.Decision -eq 'OMITIR') { 'DarkGray' } elseif ($r.Decision -eq 'APLICAR') { 'Green' } else { 'Yellow' }) }
        if (@($recs | Where-Object { $_.Item -eq 'TRIM' -and $_.Decision -eq 'APLICAR' }).Count) {
            if (-not $script:Session) { Prepare-Protection }
            [void](Invoke-TrimEnable)
        }
        Write-Warn 'No se desfragmenta un SSD, no se ejecutan benchmarks destructivos y no se actualiza firmware.'
        return $inv.Storage
    }
    return $null
}
