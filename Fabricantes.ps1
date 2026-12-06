# PulsoPC 4.0 - Fabricantes: NVIDIA, AMD e Intel.
# Detecta GPU, CPU Ryzen, chipset y software oficial instalado, y prepara perfiles por aplicacion.
# No escribe valores de registro inventados: lo que solo existe en el panel del fabricante queda MANUAL,
# con la ruta exacta del panel y el valor recomendado. No instala drivers ni aplica overclock o voltajes.

$script:GpuProfileNames = @('EQUILIBRADO','GAMING','MAXIMO RENDIMIENTO','BAJO CONSUMO','LATENCIA REDUCIDA')

$script:GpuSettingGuide = @{
    'NVIDIA' = @(
        @{ Setting='Modo de administracion de energia'; Where='Panel de control de NVIDIA > Administrar configuracion 3D'; Balanced='Normal'; Gaming='Preferir el maximo rendimiento'; MaxPerf='Preferir el maximo rendimiento'; LowPower='Potencia optima'; LowLatency='Preferir el maximo rendimiento'; Risk='Bajo; mas consumo y calor en escritorio.' }
        @{ Setting='Modo de baja latencia'; Where='Panel de control de NVIDIA > Administrar configuracion 3D'; Balanced='Desactivado'; Gaming='Activado'; MaxPerf='Ultra'; LowPower='Desactivado'; LowLatency='Ultra'; Risk='Bajo la latencia en juegos compatibles; puede reducir algo los FPS maximos.' }
        @{ Setting='Sincronizacion vertical'; Where='Panel de control de NVIDIA > Administrar configuracion 3D'; Balanced='Usar la configuracion de la aplicacion 3D'; Gaming='Desactivado'; MaxPerf='Desactivado'; LowPower='Activado'; LowLatency='Desactivado'; Risk='Desactivarla puede producir tearing; el monitor manda.' }
        @{ Setting='Tamano de la cache de sombreadores'; Where='Panel de control de NVIDIA > Administrar configuracion 3D'; Balanced='Predeterminado'; Gaming='10 GB'; MaxPerf='10 GB'; LowPower='Predeterminado'; LowLatency='10 GB'; Risk='Ocupa espacio en disco; reduce tirones al repetir escenas.' }
        @{ Setting='G-SYNC'; Where='Panel de control de NVIDIA > Configurar G-SYNC'; Balanced='Segun el monitor'; Gaming='Activado si el monitor lo admite'; MaxPerf='Activado si el monitor lo admite'; LowPower='Segun el monitor'; LowLatency='Activado si el monitor lo admite'; Risk='Requiere monitor compatible; no se puede forzar por software.' }
        @{ Setting='Preferencia de GPU de alto rendimiento'; Where='Configuracion de Windows > Pantalla > Graficos'; Balanced='Dejar que Windows decida'; Gaming='GPU dedicada por juego'; MaxPerf='GPU dedicada por juego'; LowPower='Dejar que Windows decida'; LowLatency='GPU dedicada por juego'; Risk='Bajo; solo elige el adaptador para esa aplicacion.' }
    )
    'AMD' = @(
        @{ Setting='Radeon Anti-Lag'; Where='AMD Software: Adrenalin Edition > Juegos > Global'; Balanced='Desactivado'; Gaming='Activado'; MaxPerf='Activado'; LowPower='Desactivado'; LowLatency='Activado'; Risk='Bajo; reduce la latencia de entrada en juegos compatibles.' }
        @{ Setting='Radeon Chill'; Where='AMD Software: Adrenalin Edition > Juegos > Global'; Balanced='Desactivado'; Gaming='Desactivado'; MaxPerf='Desactivado'; LowPower='Activado'; LowLatency='Desactivado'; Risk='Limita FPS para ahorrar; nunca se activa en un perfil de maximo rendimiento.' }
        @{ Setting='Radeon Boost'; Where='AMD Software: Adrenalin Edition > Juegos > Global'; Balanced='Desactivado'; Gaming='Desactivado'; MaxPerf='Desactivado'; LowPower='Desactivado'; LowLatency='Opcional segun el juego'; Risk='Reduce resolucion en movimiento: puede verse borroso.' }
        @{ Setting='Enhanced Sync / FreeSync'; Where='AMD Software: Adrenalin Edition > Pantalla'; Balanced='Segun el monitor'; Gaming='FreeSync si el monitor lo admite'; MaxPerf='FreeSync si el monitor lo admite'; LowPower='Segun el monitor'; LowLatency='FreeSync si el monitor lo admite'; Risk='Requiere monitor compatible y cable adecuado.' }
        @{ Setting='Cache de sombreadores'; Where='AMD Software: Adrenalin Edition > Juegos'; Balanced='AMD optimizado'; Gaming='AMD optimizado'; MaxPerf='AMD optimizado'; LowPower='AMD optimizado'; LowLatency='AMD optimizado'; Risk='No desactivar: evita recompilar sombreadores.' }
        @{ Setting='Perfil por juego'; Where='AMD Software: Adrenalin Edition > Juegos > <juego>'; Balanced='Global'; Gaming='Perfil propio por juego'; MaxPerf='Perfil propio por juego'; LowPower='Global'; LowLatency='Perfil propio por juego'; Risk='Bajo; no se copian valores de un juego a otro.' }
    )
    'Intel' = @(
        @{ Setting='Intel Arc Control / Intel Graphics Software'; Where='Intel Arc Control o Intel Graphics Software'; Balanced='Valores predeterminados'; Gaming='Rendimiento'; MaxPerf='Rendimiento'; LowPower='Equilibrado'; LowLatency='Rendimiento'; Risk='Bajo; no cambia voltajes.' }
        @{ Setting='Resizable BAR'; Where='BIOS/UEFI (Above 4G Decoding + Re-Size BAR Support)'; Balanced='Activado si la placa lo admite'; Gaming='Activado si la placa lo admite'; MaxPerf='Activado si la placa lo admite'; LowPower='Activado si la placa lo admite'; LowLatency='Activado si la placa lo admite'; Risk='Requiere placa, BIOS y GPU compatibles; si no arranca, se revierte en BIOS.' }
        @{ Setting='Preferencia de GPU por aplicacion'; Where='Configuracion de Windows > Pantalla > Graficos'; Balanced='Dejar que Windows decida'; Gaming='GPU dedicada por juego'; MaxPerf='GPU dedicada por juego'; LowPower='Dejar que Windows decida'; LowLatency='GPU dedicada por juego'; Risk='Bajo.' }
    )
}

function Get-InstalledProgramNames {
    $names = @()
    foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')) {
        try {
            foreach ($key in @(Get-ItemProperty -Path $root -ErrorAction SilentlyContinue)) {
                if ($key.PSObject.Properties['DisplayName'] -and $key.DisplayName) { $names += [string]$key.DisplayName }
            }
        } catch { Write-Audit ('Lista de programas no consultable: ' + $_.Exception.Message) }
    }
    return @($names | Sort-Object -Unique)
}

function Get-VendorSoftware {
    # Deteccion de paneles y asistentes oficiales: por carpeta conocida o por nombre en Programas.
    $programs = @(Get-InstalledProgramNames)
    $rows = @()
    $defs = @(
        @{ Vendor='NVIDIA'; Name='NVIDIA App'; Path=(Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVIDIA app\CEF\NVIDIA App.exe'); Match='NVIDIA App' }
        @{ Vendor='NVIDIA'; Name='NVIDIA Control Panel'; Path=(Join-Path $env:ProgramFiles 'NVIDIA Corporation\Control Panel Client\nvcplui.exe'); Match='NVIDIA Graphics Driver|NVIDIA Control Panel' }
        @{ Vendor='NVIDIA'; Name='GeForce Experience'; Path=(Join-Path $env:ProgramFiles 'NVIDIA Corporation\NVIDIA GeForce Experience\NVIDIA GeForce Experience.exe'); Match='GeForce Experience' }
        @{ Vendor='AMD'; Name='AMD Software: Adrenalin'; Path=(Join-Path $env:ProgramFiles 'AMD\CNext\CNext\RadeonSoftware.exe'); Match='AMD Software|Adrenalin' }
        @{ Vendor='AMD'; Name='AMD Ryzen Master'; Path=(Join-Path $env:ProgramFiles 'AMD\RyzenMaster\AMD Ryzen Master.exe'); Match='Ryzen Master' }
        @{ Vendor='AMD'; Name='AMD Chipset Software'; Path=''; Match='AMD Chipset' }
        @{ Vendor='Intel'; Name='Intel Graphics Software'; Path=(Join-Path $env:ProgramFiles 'Intel\Intel(R) Graphics Software\Intel Graphics Software.exe'); Match='Intel Graphics Software|Intel Arc Control' }
        @{ Vendor='Intel'; Name='Intel Arc Control'; Path=(Join-Path $env:ProgramFiles 'Intel\ArcControl\ArcControlAssist.exe'); Match='Intel Arc Control' }
        @{ Vendor='Intel'; Name='Intel Driver & Support Assistant'; Path=(Join-Path $env:ProgramFiles 'Intel\Intel Driver & Support Assistant\DSA.exe'); Match='Intel Driver & Support Assistant' }
        @{ Vendor='Intel'; Name='Intel Chipset Device Software'; Path=''; Match='Intel Chipset Device Software' }
    )
    foreach ($d in $defs) {
        $found = $false
        if ($d.Path -and (Test-Path -LiteralPath $d.Path)) { $found = $true }
        if (-not $found -and @($programs | Where-Object { $_ -match $d.Match }).Count) { $found = $true }
        $rows += [pscustomobject]@{ Vendor=$d.Vendor; Name=$d.Name; Installed=$found; Path=$d.Path }
    }
    return @($rows)
}

function Get-GpuReport {
    $rows = @()
    try {
        foreach ($g in @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction Stop)) {
            $name = ''
            if ($g.PSObject.Properties['Name']) { $name = ([string]$g.Name).Trim() }
            $vendor = 'Desconocido'
            $vendor = Get-GpuVendor $name
            $vram = $null
            if ($g.PSObject.Properties['AdapterRAM'] -and $g.AdapterRAM) { $vram = [math]::Round([double]$g.AdapterRAM/1MB,0) }
            $driver = ''
            if ($g.PSObject.Properties['DriverVersion']) { $driver = [string]$g.DriverVersion }
            $date = ''
            if ($g.PSObject.Properties['DriverDate'] -and $g.DriverDate) { $date = ([datetime]$g.DriverDate).ToString('yyyy-MM-dd') }
            $status = 'Ok'
            if ($g.PSObject.Properties['ConfigManagerErrorCode'] -and [int]$g.ConfigManagerErrorCode -ne 0) { $status = ('Error ' + [int]$g.ConfigManagerErrorCode) }
            $w = $null; $h = $null; $hz = $null
            if ($g.PSObject.Properties['CurrentHorizontalResolution']) { $w = $g.CurrentHorizontalResolution }
            if ($g.PSObject.Properties['CurrentVerticalResolution']) { $h = $g.CurrentVerticalResolution }
            if ($g.PSObject.Properties['CurrentRefreshRate']) { $hz = $g.CurrentRefreshRate }
            $rows += [pscustomobject]@{
                Vendor=$vendor; Name=$name; DriverVersion=$driver; DriverDate=$date
                VramMB=$vram; VramNote=$(if ($null -ne $vram -and $vram -ge 4095) { 'limite de WMI; la VRAM real puede ser mayor' } else { '' })
                Status=$status; Width=$w; Height=$h; RefreshHz=$hz
                Dedicated=($vendor -ne 'Intel' -or $name -match 'Arc')
            }
        }
    } catch { Write-Audit ('GPU no consultable: ' + $_.Exception.Message) }
    return @($rows)
}

function Get-GpuSettingRows([string]$Vendor) {
    if ($script:GpuSettingGuide.ContainsKey($Vendor)) { return @($script:GpuSettingGuide[$Vendor]) }
    return @()
}

function Get-GpuProfilePlan([string]$Vendor, [string]$ProfileName) {
    # Devuelve el valor recomendado de cada ajuste del panel para el perfil elegido.
    $rows = @()
    $guide = @(Get-GpuSettingRows $Vendor)
    if (-not $guide.Count) { return @() }
    foreach ($g in $guide) {
        $value = ''
        switch ($ProfileName) {
            'EQUILIBRADO' { $value = $g.Balanced }
            'GAMING' { $value = $g.Gaming }
            'MAXIMO RENDIMIENTO' { $value = $g.MaxPerf }
            'BAJO CONSUMO' { $value = $g.LowPower }
            'LATENCIA REDUCIDA' { $value = $g.LowLatency }
            default { $value = $g.Balanced }
        }
        $rows += [pscustomobject]@{ Ajuste=$g.Setting; Donde=$g.Where; Valor=$value; Riesgo=$g.Risk }
    }
    return @($rows)
}

function Save-GpuPreferences($Data) {
    $file = Join-Path $script:DataRoot 'PERFILES-GPU.json'
    $existing = @()
    if (Test-Path -LiteralPath $file) {
        try {
            $saved = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
            if ($saved.PSObject.Properties['Entries']) { $existing = @($saved.Entries) }
        } catch { Write-Audit ('Preferencias de GPU no legibles: ' + $_.Exception.Message) }
    }
    $existing = @($existing) + @($Data)
    Save-Json $file ([pscustomobject]@{ Schema=1; Computer=$env:COMPUTERNAME; Updated=(Get-Date -Format o); Entries=@($existing) })
    return $file
}

function Get-AmdCpuReport {
    $row = [pscustomobject]@{ Model=''; IsRyzen=$false; RyzenMaster=$false; Chipset=''; Features=@(); Notes=@() }
    try {
        $cpu = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0]
        if ($cpu -and $cpu.PSObject.Properties['Name']) {
            $row.Model = ([string]$cpu.Name).Trim()
            $row.IsRyzen = [bool]($row.Model -match 'Ryzen|Threadripper')
        }
    } catch { Write-Audit ('CPU AMD no consultable: ' + $_.Exception.Message) }
    $software = @(Get-VendorSoftware)
    $row.RyzenMaster = [bool](@($software | Where-Object { $_.Name -eq 'AMD Ryzen Master' -and $_.Installed }).Count)
    $row.Chipset = Get-ChipsetName
    if ($row.IsRyzen) {
        $row.Features = @(
            [pscustomobject]@{ Feature='Precision Boost'; State='lo gestiona la CPU'; Decision='OMITIR'; Note='Es automatico; no se configura desde Windows.' }
            [pscustomobject]@{ Feature='Precision Boost Overdrive (PBO)'; State='solo BIOS o Ryzen Master'; Decision='MANUAL'; Note='Cambia limites de potencia y temperatura. No se automatiza ni se toca el voltaje.' }
            [pscustomobject]@{ Feature='Curve Optimizer'; State='solo BIOS o Ryzen Master'; Decision='MANUAL'; Note='Ajuste por nucleo de voltaje/frecuencia. Un valor incorrecto provoca inestabilidad; solo manual.' }
            [pscustomobject]@{ Feature='SMT'; State='BIOS'; Decision='MANUAL'; Note='Desactivarlo reduce hilos; no aporta rendimiento en juegos modernos.' }
            [pscustomobject]@{ Feature='CPPC / Preferred Cores'; State='BIOS'; Decision='MANUAL'; Note='Afecta a la seleccion de nucleos; se revisa en BIOS.' }
            [pscustomobject]@{ Feature='Planes de energia AMD'; State='Windows powercfg'; Decision='OMITIR'; Note='Si el chipset instala un plan AMD, PulsoPC no lo sustituye.' }
        )
        if (-not $row.RyzenMaster) {
            $row.Notes += 'Ryzen Master no esta instalado: PBO y Curve Optimizer solo se pueden revisar en BIOS.'
        }
    }
    return $row
}

function Get-IntelReport {
    $row = [pscustomobject]@{ Cpu=''; Igpu=''; Chipset=''; ManagementEngine=''; Network=@(); Dsa=$false; Features=@() }
    try {
        $cpu = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)[0]
        if ($cpu -and $cpu.PSObject.Properties['Name']) { $row.Cpu = ([string]$cpu.Name).Trim() }
    } catch { }
    foreach ($g in @(Get-GpuReport)) { if ($g.Vendor -eq 'Intel') { $row.Igpu = $g.Name } }
    $row.Chipset = Get-ChipsetName
    try {
        foreach ($d in @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'Management Engine|MEI' })) { $row.ManagementEngine = [string]$d.Name; break }
    } catch { }
    try {
        foreach ($n in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match 'Intel' })) {
            $row.Network += [pscustomobject]@{ Name=[string]$n.Name; Description=[string]$n.InterfaceDescription; Driver=[string]$n.DriverVersion; Status=[string]$n.Status }
        }
    } catch { }
    $software = @(Get-VendorSoftware)
    $row.Dsa = [bool](@($software | Where-Object { $_.Name -eq 'Intel Driver & Support Assistant' -and $_.Installed }).Count)
    $row.Features = @(
        [pscustomobject]@{ Feature='Turbo Boost'; State='BIOS y firmware'; Decision='OMITIR'; Note='Lo gestiona la CPU; no se modifica.' }
        [pscustomobject]@{ Feature='PL1/PL2 y Tau'; State='BIOS'; Decision='MANUAL'; Note='Limites de potencia: solo BIOS o Intel XTU con intervencion del usuario.' }
        [pscustomobject]@{ Feature='Resizable BAR'; State='BIOS'; Decision='MANUAL'; Note='Requiere Above 4G Decoding; se comprueba en BIOS.' }
        [pscustomobject]@{ Feature='Intel Application Optimization'; State='solo con software oficial y CPU compatible'; Decision='MANUAL'; Note='Se instala desde Microsoft Store o Intel; PulsoPC no lo instala.' }
        [pscustomobject]@{ Feature='VT-x / VT-d'; State='BIOS'; Decision='MANUAL'; Note='No se desactivan por rendimiento: afectan a virtualizacion y seguridad.' }
    )
    return $row
}

function Get-ChipsetName {
    # Solo se nombra el chipset si un dispositivo del sistema lo identifica. Si no, no se adivina.
    try {
        $names = @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue | ForEach-Object { [string]$_.Name })
        foreach ($pattern in @(@{P='(?i)\b(X570|B550|A520|X470|B450|X670E|X670|B650E|B650|A620|TRX40|WRX80)\b';V='AMD'},@{P='(?i)\b(Z790|Z690|B760|B660|H770|H670|H610|Z890|B860|W680)\b';V='Intel'})) {
            foreach ($n in $names) {
                $m = [regex]::Match($n, $pattern.P)
                if ($m.Success) { return ($pattern.V + ' ' + $m.Groups[1].Value.ToUpper()) }
            }
        }
    } catch { }
    return 'no consultable'
}

function Show-VendorDetection {
    $gpus = @(Get-GpuReport)
    Write-Info 'GPU DETECTADAS'
    if (-not $gpus.Count) { Write-Host 'No se pudo consultar ninguna GPU.' }
    foreach ($g in $gpus) {
        Write-Host ('  {0}: {1} | driver {2} ({3}) | VRAM {4} MB {5} | {6} | {7}x{8} @ {9} Hz' -f $g.Vendor, $g.Name, $g.DriverVersion, $g.DriverDate, $g.VramMB, $g.VramNote, $g.Status, $g.Width, $g.Height, $g.RefreshHz)
    }
    Write-Host ''
    Write-Info 'SOFTWARE OFICIAL DETECTADO'
    foreach ($s in @(Get-VendorSoftware)) {
        if ($s.Vendor -eq 'Intel' -and -not ($gpus | Where-Object { $_.Vendor -eq 'Intel' })) { continue }
        if ($s.Vendor -eq 'AMD' -and -not ($gpus | Where-Object { $_.Vendor -eq 'AMD' }) -and -not (Get-AmdCpuReport).IsRyzen) { continue }
        if ($s.Vendor -eq 'NVIDIA' -and -not ($gpus | Where-Object { $_.Vendor -eq 'NVIDIA' })) { continue }
        Write-Host ('  {0,-34} {1}' -f $s.Name, $(if ($s.Installed) { 'instalado' } else { 'no detectado' }))
    }
    return [pscustomobject]@{ Gpus=@($gpus); Software=@(Get-VendorSoftware) }
}

function Show-GpuProfileGuide([string]$Vendor, [string]$ProfileName) {
    $rows = @(Get-GpuProfilePlan $Vendor $ProfileName)
    if (-not $rows.Count) { Write-Warn ('No hay guia para ' + $Vendor + '.'); return @() }
    Write-Info ('PERFIL ' + $ProfileName + ' EN ' + $Vendor + ' (se aplica en el panel oficial)')
    $rows | Format-Table -AutoSize -Wrap | Out-Host
    Write-Host 'PulsoPC no escribe estos valores en el registro: no existe una API oficial documentada para hacerlo.' -ForegroundColor DarkGray
    Write-Host 'Abre el panel, cambia solo estos valores y anota los originales para poder volver.' -ForegroundColor DarkGray
    return $rows
}

function Invoke-GpuVendorMode([string]$Vendor) {
    if ($Vendor -notin @('NVIDIA','AMD','Intel')) { throw 'Fabricante no admitido.' }
    $gpus = @((Get-GpuReport) | Where-Object { $_.Vendor -eq $Vendor })
    if (-not $gpus.Count) { Write-Warn ('No se detecto hardware ' + $Vendor + ' en este equipo.'); return $null }
    Write-Info ('MODULO ' + $Vendor)
    foreach ($g in $gpus) { Write-Host ('  ' + $g.Name + ' | driver ' + $g.DriverVersion + ' | ' + $g.Status) }
    foreach ($s in @((Get-VendorSoftware) | Where-Object { $_.Vendor -eq $Vendor -and $_.Installed })) { Write-Host ('  Software: ' + $s.Name) }
    $driverAge = ''
    foreach ($g in $gpus) {
        if ($g.DriverDate) {
            try {
                $months = [int](((Get-Date) - [datetime]$g.DriverDate).TotalDays / 30)
                $driverAge = ($months.ToString() + ' meses desde el driver instalado')
                Write-Host ('  ' + $driverAge)
            } catch { }
        }
    }
    Write-Host ''
    Write-Host '1 - Guia de perfiles (EQUILIBRADO / GAMING / MAXIMO / BAJO CONSUMO / LATENCIA)'
    Write-Host '2 - Guardar preferencia por aplicacion'
    Write-Host '0 - Volver'
    $choice = Read-Host 'Opcion'
    if ($choice -eq '1') {
        for ($i=0; $i -lt $script:GpuProfileNames.Count; $i++) { Write-Host (($i+1).ToString() + ' - ' + $script:GpuProfileNames[$i]) }
        $n = 0
        $pick = Read-Host 'Perfil'
        if (-not [int]::TryParse($pick, [ref]$n) -or $n -lt 1 -or $n -gt $script:GpuProfileNames.Count) { return $null }
        return (Show-GpuProfileGuide $Vendor $script:GpuProfileNames[$n-1])
    }
    if ($choice -eq '2') {
        $app = Read-Host 'Nombre exacto de la aplicacion o juego'
        if ([string]::IsNullOrWhiteSpace($app)) { return $null }
        for ($i=0; $i -lt $script:GpuProfileNames.Count; $i++) { Write-Host (($i+1).ToString() + ' - ' + $script:GpuProfileNames[$i]) }
        $n = 0
        $pick = Read-Host 'Perfil'
        if (-not [int]::TryParse($pick, [ref]$n) -or $n -lt 1 -or $n -gt $script:GpuProfileNames.Count) { return $null }
        $profile = $script:GpuProfileNames[$n-1]
        $plan = @(Get-GpuProfilePlan $Vendor $profile)
        $file = Save-GpuPreferences ([pscustomobject]@{ Vendor=$Vendor; Application=$app.Trim(); Profile=$profile; Rows=$plan; Applied='manual'; Time=(Get-Date -Format o) })
        Write-Info ('Preferencia guardada en ' + $file + '. Se aplica a mano en el panel con la guia mostrada.')
        return $file
    }
    return $null
}

function Invoke-FabricantesMode {
    Write-Info 'FABRICANTES: NVIDIA, AMD E INTEL'
    $det = Show-VendorDetection
    Write-Host ''
    $amd = Get-AmdCpuReport
    if ($amd.IsRyzen) {
        Write-Info ('CPU AMD: ' + $amd.Model + ' | chipset: ' + $amd.Chipset + ' | Ryzen Master: ' + $(if ($amd.RyzenMaster) { 'si' } else { 'no' }))
        foreach ($f in @($amd.Features)) { Write-Host ('  [{0}] {1}: {2} ({3})' -f $f.Decision, $f.Feature, $f.State, $f.Note) -ForegroundColor $(if ($f.Decision -eq 'OMITIR') { 'DarkGray' } else { 'Yellow' }) }
    }
    $intel = Get-IntelReport
    if ($intel.Cpu -match 'Intel') {
        Write-Info ('CPU Intel: ' + $intel.Cpu + ' | chipset: ' + $intel.Chipset + ' | DSA: ' + $(if ($intel.Dsa) { 'si' } else { 'no' }))
        foreach ($f in @($intel.Features)) { Write-Host ('  [{0}] {1}: {2} ({3})' -f $f.Decision, $f.Feature, $f.State, $f.Note) -ForegroundColor $(if ($f.Decision -eq 'OMITIR') { 'DarkGray' } else { 'Yellow' }) }
    }
    Write-Host ''
    Write-Host '1 - NVIDIA   2 - AMD   3 - Intel   0 - Volver'
    $choice = Read-Host 'Opcion'
    switch ($choice) {
        '1' { return (Invoke-GpuVendorMode 'NVIDIA') }
        '2' { return (Invoke-GpuVendorMode 'AMD') }
        '3' { return (Invoke-GpuVendorMode 'Intel') }
        default { return $det }
    }
}
