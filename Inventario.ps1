# PulsoPC 3.2 - Modulo de inventario: CPU, GPU, RAM, placa/BIOS, almacenamiento, red y dispositivos.
# Solo lectura. No cambia nada y no inventa datos: si un sensor no existe, se informa como no disponible.
$script:Inventario = $null
$script:DdrTypes = @{ 20='DDR'; 21='DDR2'; 24='DDR3'; 26='DDR4'; 34='DDR5' }

function ConvertTo-DdrType($Code) {
    if ($null -eq $Code -or "$Code" -eq '') { return 'Desconocido' }
    $key = 0
    if (-not [int]::TryParse([string]$Code, [ref]$key)) { return 'Desconocido' }
    if ($script:DdrTypes.ContainsKey($key)) { return $script:DdrTypes[$key] }
    return ('SMBIOS ' + $key)
}

function Get-RamChannelMode([string[]]$Locators) {
    # Heuristica por etiquetas SMBIOS (ChannelA/ChannelB, DIMM1/DIMM2...). No sustituye a CPU-Z.
    $list = @($Locators | Where-Object { $_ })
    if ($list.Count -lt 2) { return 'Un solo modulo' }
    $groups = @($list | ForEach-Object { ($_ -replace '\d+$','').Trim() } | Sort-Object -Unique)
    if ($groups.Count -ge 2) { return 'Dual Channel' }
    return 'No determinable por etiquetas'
}

function Get-CpuGeneration([string]$Name,[string]$Vendor) {
    if (-not $Name) { return '' }
    if ($Vendor -match 'AMD' -or $Name -match 'Ryzen|Threadripper|EPYC') {
        $m = [regex]::Match($Name,'Ryzen\s+(?:AI\s+)?(\d)\s+(\d{4})')
        if ($m.Success) { return ('Ryzen serie ' + $m.Groups[1].Value + ' (' + $m.Groups[2].Value + ')') }
        if ($Name -match 'Ryzen') { return 'Ryzen (modelo no interpretado)' }
        return ''
    }
    $m = [regex]::Match($Name,'i[3579]-(\d{4,5})')
    if ($m.Success) { return ('Intel Core ' + $m.Groups[1].Value.Substring(0,2) + 'xx / posterior') }
    return ''
}

function Get-GpuVendor([string]$Name) {
    if (-not $Name) { return 'Desconocido' }
    if ($Name -match 'NVIDIA') { return 'NVIDIA' }
    if ($Name -match 'AMD|Radeon') { return 'AMD' }
    if ($Name -match 'Intel') { return 'Intel' }
    if ($Name -match 'Microsoft|Basic Display') { return 'Microsoft (basico)' }
    return 'Otro'
}

function Get-CpuInfo {
    $cpu = [pscustomobject]@{ Vendor=''; Name=''; Cores=$null; Threads=$null; MaxClockMHz=$null; Socket=''; Virtualization=$null; L3KB=$null; AddressWidth=$null; Generation='' }
    try {
        $c = @(Get-CimInstance -ClassName Win32_Processor)[0]
        if ($c) {
            if ($c.PSObject.Properties['Manufacturer']) { $cpu.Vendor = [string]$c.Manufacturer }
            if ($c.PSObject.Properties['Name']) { $cpu.Name = ([string]$c.Name).Trim() }
            if ($c.PSObject.Properties['NumberOfCores']) { $cpu.Cores = [int]$c.NumberOfCores }
            if ($c.PSObject.Properties['NumberOfLogicalProcessors']) { $cpu.Threads = [int]$c.NumberOfLogicalProcessors }
            if ($c.PSObject.Properties['MaxClockSpeed']) { $cpu.MaxClockMHz = [int]$c.MaxClockSpeed }
            if ($c.PSObject.Properties['SocketDesignation']) { $cpu.Socket = [string]$c.SocketDesignation }
            if ($c.PSObject.Properties['VirtualizationFirmwareEnabled']) { $cpu.Virtualization = [bool]$c.VirtualizationFirmwareEnabled }
            if ($c.PSObject.Properties['L3CacheSize']) { $cpu.L3KB = [int]$c.L3CacheSize }
            if ($c.PSObject.Properties['AddressWidth']) { $cpu.AddressWidth = [int]$c.AddressWidth }
            $cpu.Generation = Get-CpuGeneration $cpu.Name $cpu.Vendor
        }
    } catch { Write-Audit ('CPU no consultable: ' + $_.Exception.Message) }
    return $cpu
}

function Get-GpuInfo {
    $list = @()
    try {
        foreach ($g in @(Get-CimInstance -ClassName Win32_VideoController)) {
            $name = ''
            if ($g.PSObject.Properties['Name']) { $name = ([string]$g.Name).Trim() }
            $ramMB = $null
            if ($g.PSObject.Properties['AdapterRAM'] -and $g.AdapterRAM) { $ramMB = [math]::Round([double]$g.AdapterRAM/1MB,0) }
            $driver = ''
            if ($g.PSObject.Properties['DriverVersion']) { $driver = [string]$g.DriverVersion }
            $date = ''
            if ($g.PSObject.Properties['DriverDate'] -and $g.DriverDate) { $date = ([datetime]$g.DriverDate).ToString('yyyy-MM-dd') }
            $note = ''
            if ($null -ne $ramMB -and $ramMB -ge 4095) { $note = 'limite de WMI; la VRAM real puede ser mayor' }
            $list += [pscustomobject]@{ Vendor=(Get-GpuVendor $name); Name=$name; DriverVersion=$driver; DriverDate=$date; VramMB=$ramMB; VramNote=$note }
        }
    } catch { Write-Audit ('GPU no consultable: ' + $_.Exception.Message) }
    return @($list)
}

function Get-RamInfo {
    $ram = [pscustomobject]@{ TotalMB=$null; Modules=@(); ModuleCount=0; Channels=''; Type='Desconocido'; SpeedMHz=$null; ConfiguredMHz=$null; ReservedMB=$null }
    try {
        $os = Get-SystemInfo
        if ($os.PSObject.Properties['TotalVisibleMemorySize'] -and $os.TotalVisibleMemorySize) { $ram.TotalMB = [math]::Round([double]$os.TotalVisibleMemorySize/1KB,0) }
        $modules = @(Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue)
        $locators = @(); $types = @(); $speeds = @(); $configured = @()
        foreach ($m in $modules) {
            $cap = $null; if ($m.PSObject.Properties['Capacity'] -and $m.Capacity) { $cap = [math]::Round([double]$m.Capacity/1MB,0) }
            $manufacturer = ''; if ($m.PSObject.Properties['Manufacturer']) { $manufacturer = ([string]$m.Manufacturer).Trim() }
            $part = ''; if ($m.PSObject.Properties['PartNumber']) { $part = ([string]$m.PartNumber).Trim() }
            $locator = ''; if ($m.PSObject.Properties['DeviceLocator']) { $locator = ([string]$m.DeviceLocator).Trim() }
            $speed = $null; if ($m.PSObject.Properties['Speed'] -and $m.Speed) { $speed = [int]$m.Speed }
            $conf = $null; if ($m.PSObject.Properties['ConfiguredClockSpeed'] -and $m.ConfiguredClockSpeed) { $conf = [int]$m.ConfiguredClockSpeed }
            $typeCode = $null; if ($m.PSObject.Properties['SMBIOSMemoryType'] -and $m.SMBIOSMemoryType) { $typeCode = $m.SMBIOSMemoryType }
            if ($locator) { $locators += $locator }
            if ($typeCode) { $types += [int]$typeCode }
            if ($speed) { $speeds += $speed }
            if ($conf) { $configured += $conf }
            $ram.Modules += [pscustomobject]@{ CapacityMB=$cap; Manufacturer=$manufacturer; PartNumber=$part; Locator=$locator; SpeedMHz=$speed; ConfiguredMHz=$conf; Type=(ConvertTo-DdrType $typeCode) }
        }
        $ram.ModuleCount = @($ram.Modules).Count
        $ram.Channels = Get-RamChannelMode $locators
        if ($types.Count) { $ram.Type = ConvertTo-DdrType ($types | Group-Object | Sort-Object Count -Descending | Select-Object -First 1).Name }
        if ($speeds.Count) { $ram.SpeedMHz = ($speeds | Measure-Object -Maximum).Maximum }
        if ($configured.Count) { $ram.ConfiguredMHz = ($configured | Measure-Object -Maximum).Maximum }
        $cs = @(Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue)[0]
        if ($cs -and $cs.PSObject.Properties['TotalPhysicalMemory'] -and $cs.TotalPhysicalMemory -and $ram.TotalMB) {
            $ram.ReservedMB = [math]::Round([double]$cs.TotalPhysicalMemory/1MB,0) - $ram.TotalMB
        }
    } catch { Write-Audit ('RAM no consultable: ' + $_.Exception.Message) }
    return $ram
}

function Get-BoardInfo {
    $board = [pscustomobject]@{ Manufacturer=''; Model=''; Version=''; BiosVendor=''; BiosVersion=''; BiosDate=''; BiosMode=''; SecureBoot='No consultable'; Tpm='No consultable'; Chipset='No consultable' }
    try {
        $bb = @(Get-CimInstance -ClassName Win32_BaseBoard -ErrorAction SilentlyContinue)[0]
        if ($bb) {
            if ($bb.PSObject.Properties['Manufacturer']) { $board.Manufacturer = ([string]$bb.Manufacturer).Trim() }
            if ($bb.PSObject.Properties['Product']) { $board.Model = ([string]$bb.Product).Trim() }
            if ($bb.PSObject.Properties['Version']) { $board.Version = ([string]$bb.Version).Trim() }
        }
    } catch { Write-Audit ('Placa base no consultable: ' + $_.Exception.Message) }
    try {
        $bios = @(Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue)[0]
        if ($bios) {
            if ($bios.PSObject.Properties['Manufacturer']) { $board.BiosVendor = ([string]$bios.Manufacturer).Trim() }
            if ($bios.PSObject.Properties['SMBIOSBIOSVersion']) { $board.BiosVersion = ([string]$bios.SMBIOSBIOSVersion).Trim() }
            if ($bios.PSObject.Properties['ReleaseDate'] -and $bios.ReleaseDate) { $board.BiosDate = ([datetime]$bios.ReleaseDate).ToString('yyyy-MM-dd') }
        }
    } catch { Write-Audit ('BIOS no consultable: ' + $_.Exception.Message) }
    try {
        $pe = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control' -Name 'PEFirmwareType' -ErrorAction Stop
        if ($pe.PSObject.Properties['PEFirmwareType']) {
            if ([int]$pe.PEFirmwareType -eq 2) { $board.BiosMode = 'UEFI' }
            elseif ([int]$pe.PEFirmwareType -eq 1) { $board.BiosMode = 'BIOS (heredado)' }
        }
    } catch { Write-Audit ('PEFirmwareType no consultable: ' + $_.Exception.Message) }
    if (-not $board.BiosMode) {
        try {
            $sys = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SystemInformation' -ErrorAction Stop
            if ($sys.PSObject.Properties['BIOSMode'] -and $sys.BIOSMode) { $board.BiosMode = [string]$sys.BIOSMode }
        } catch { Write-Audit ('Modo de BIOS no consultable: ' + $_.Exception.Message) }
    }
    try {
        $sb = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -Name 'UEFISecureBootEnabled' -ErrorAction Stop
        if ($sb.PSObject.Properties['UEFISecureBootEnabled']) {
            if ([int]$sb.UEFISecureBootEnabled -eq 1) { $board.SecureBoot = 'Habilitado' } else { $board.SecureBoot = 'Deshabilitado' }
        }
    } catch { Write-Audit ('Secure Boot por registro no consultable: ' + $_.Exception.Message) }
    if ($board.SecureBoot -eq 'No consultable') {
        try {
            $enabled = Confirm-SecureBootUEFI -ErrorAction Stop
            if ($enabled) { $board.SecureBoot = 'Habilitado' } else { $board.SecureBoot = 'Deshabilitado' }
        } catch { $board.SecureBoot = 'No compatible o no consultable' }
    }
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        if ($tpm) {
            $present = $true
            if ($tpm.PSObject.Properties['TpmPresent']) { $present = [bool]$tpm.TpmPresent }
            if (-not $present) { $board.Tpm = 'No presente' }
            elseif ($tpm.PSObject.Properties['TpmReady'] -and $tpm.TpmReady) { $board.Tpm = 'Presente y listo' }
            elseif ($tpm.PSObject.Properties['TpmEnabled'] -and $tpm.TpmEnabled) { $board.Tpm = 'Presente y habilitado' }
            else { $board.Tpm = 'Presente; estado no verificable (permisos o BIOS)' }
        }
    } catch { $board.Tpm = 'No consultable (Get-Tpm)' }
    if (-not $board.BiosMode -and $board.SecureBoot -eq 'Habilitado') { $board.BiosMode = 'UEFI' }
    if (-not $board.BiosMode) {
        try {
            if (@(Get-CimInstance -ClassName Win32_DiskPartition -ErrorAction SilentlyContinue | Where-Object { $_.Type -match 'GPT: System' }).Count) { $board.BiosMode = 'UEFI (particion GPT de sistema)' }
            else { $board.BiosMode = 'No consultable' }
        } catch { $board.BiosMode = 'No consultable' }
    }
    return $board
}

function Get-StorageInfo {
    $disks = @()
    $volumes = @()
    try {
        $physical = @(Get-PhysicalDisk -ErrorAction SilentlyContinue)
        foreach ($d in $physical) {
            $hours = $null; $temp = $null; $wear = $null; $readErrors = $null
            try {
                $counter = Get-StorageReliabilityCounter -PhysicalDisk $d -ErrorAction Stop
                if ($counter) {
                    if ($counter.PSObject.Properties['PowerOnHours'] -and $null -ne $counter.PowerOnHours) { $hours = [int]$counter.PowerOnHours }
                    if ($counter.PSObject.Properties['Temperature'] -and $null -ne $counter.Temperature) { $temp = [int]$counter.Temperature }
                    if ($counter.PSObject.Properties['Wear'] -and $null -ne $counter.Wear) { $wear = [int]$counter.Wear }
                    if ($counter.PSObject.Properties['ReadErrorsTotal'] -and $null -ne $counter.ReadErrorsTotal) { $readErrors = [long]$counter.ReadErrorsTotal }
                }
            } catch { Write-Audit ('SMART no disponible en ' + $d.FriendlyName + ': ' + $_.Exception.Message) }
            $disks += [pscustomobject]@{
                Name=[string]$d.FriendlyName
                MediaType=[string]$d.MediaType
                BusType=[string]$d.BusType
                SizeGB=[math]::Round([double]$d.Size/1GB,1)
                Health=[string]$d.HealthStatus
                Operational=[string]($d.OperationalStatus -join ',')
                Firmware=[string]$d.FirmwareVersion
                PowerOnHours=$hours
                TemperatureC=$temp
                Wear=$wear
                ReadErrors=$readErrors
            }
        }
    } catch { Write-Audit ('Almacenamiento no consultable: ' + $_.Exception.Message) }
    try {
        foreach ($v in @(Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter })) {
            $volumes += [pscustomobject]@{ Letter=([string]$v.DriveLetter + ':'); FileSystem=[string]$v.FileSystem; FreeGB=[math]::Round([double]$v.SizeRemaining/1GB,1); SizeGB=[math]::Round([double]$v.Size/1GB,1) }
        }
    } catch { Write-Audit ('Volumenes no consultables: ' + $_.Exception.Message) }
    $trim = 'No consultable'
    try {
        $out = @(& "$env:SystemRoot\System32\fsutil.exe" behavior query DisableDeleteNotify 2>&1)
        $text = ($out -join ' ')
        if ($text -match 'DisableDeleteNotify\s*=\s*0') { $trim = 'Habilitado (TRIM activo)' }
        elseif ($text -match 'DisableDeleteNotify\s*=\s*1') { $trim = 'Deshabilitado' }
    } catch { Write-Audit ('TRIM no consultable: ' + $_.Exception.Message) }
    return [pscustomobject]@{ Disks=@($disks); Volumes=@($volumes); Trim=$trim }
}

function Get-NetInfo {
    $list = @()
    try {
        foreach ($n in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -notmatch 'Loopback|Npcap|TAP-|WAN Miniport' })) {
            $driver = ''
            if ($n.PSObject.Properties['DriverVersion']) { $driver = [string]$n.DriverVersion }
            $speed = ''
            if ($n.PSObject.Properties['LinkSpeed']) { $speed = [string]$n.LinkSpeed }
            $list += [pscustomobject]@{ Name=[string]$n.Name; Description=[string]$n.InterfaceDescription; Status=[string]$n.Status; LinkSpeed=$speed; DriverVersion=$driver }
        }
    } catch { Write-Audit ('Red no consultable: ' + $_.Exception.Message) }
    return @($list)
}

function Get-ProblemDevices {
    $list = @()
    try {
        foreach ($d in @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.PSObject.Properties['ConfigManagerErrorCode'] -and $_.ConfigManagerErrorCode -ne 0 })) {
            $list += [pscustomobject]@{ Name=[string]$d.Name; Class=[string]$d.PNPClass; ErrorCode=[int]$d.ConfigManagerErrorCode }
        }
    } catch { Write-Audit ('Dispositivos con problemas no consultables: ' + $_.Exception.Message) }
    return @($list)
}

function Get-Inventario {
    $inv = [pscustomobject]@{ Schema=1; Version=$script:Version; Time=(Get-Date -Format o); Computer=$env:COMPUTERNAME }
    $os = $null; try { $os = Get-SystemInfo } catch { }
    $sys = $null; try { $sys = @(Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue)[0] } catch { }
    $osInfo = [pscustomobject]@{ Caption=''; Version=''; Build=''; UBR=$null; Edition=''; Architecture=''; LastBoot='' }
    if ($os) {
        foreach ($pair in @(@('Caption','Caption'),@('Version','Version'),@('BuildNumber','Build'),@('OSArchitecture','Architecture'))) {
            if ($os.PSObject.Properties[$pair[0]] -and $os.($pair[0])) { $osInfo.($pair[1]) = [string]$os.($pair[0]) }
        }
        if ($os.PSObject.Properties['LastBootUpTime'] -and $os.LastBootUpTime) { $osInfo.LastBoot = ([datetime]$os.LastBootUpTime).ToString('o') }
    }
    try {
        $reg = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        if ($reg.PSObject.Properties['UBR']) { $osInfo.UBR = [int]$reg.UBR }
        if ($reg.PSObject.Properties['EditionID']) { $osInfo.Edition = [string]$reg.EditionID }
    } catch { Write-Audit ('Edicion de Windows no consultable: ' + $_.Exception.Message) }
    $manufacturer = ''; $model = ''; $isLaptop = $false
    if ($sys) {
        if ($sys.PSObject.Properties['Manufacturer']) { $manufacturer = ([string]$sys.Manufacturer).Trim() }
        if ($sys.PSObject.Properties['Model']) { $model = ([string]$sys.Model).Trim() }
        if ($sys.PSObject.Properties['PCSystemType'] -and [int]$sys.PCSystemType -eq 2) { $isLaptop = $true }
    }
    if (-not $isLaptop) {
        try { if (@(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue).Count) { $isLaptop = $true } } catch { }
    }
    $inv | Add-Member -NotePropertyName OS -NotePropertyValue $osInfo
    $inv | Add-Member -NotePropertyName System -NotePropertyValue ([pscustomobject]@{ Manufacturer=$manufacturer; Model=$model; IsLaptop=$isLaptop })
    $inv | Add-Member -NotePropertyName Cpu -NotePropertyValue (Get-CpuInfo)
    $inv | Add-Member -NotePropertyName Gpus -NotePropertyValue (Get-GpuInfo)
    $inv | Add-Member -NotePropertyName Ram -NotePropertyValue (Get-RamInfo)
    $inv | Add-Member -NotePropertyName Board -NotePropertyValue (Get-BoardInfo)
    $inv | Add-Member -NotePropertyName Storage -NotePropertyValue (Get-StorageInfo)
    $inv | Add-Member -NotePropertyName Network -NotePropertyValue (Get-NetInfo)
    $inv | Add-Member -NotePropertyName Problems -NotePropertyValue (Get-ProblemDevices)
    $pending = $false; try { $pending = [bool](Test-PendingReboot) } catch { }
    $inv | Add-Member -NotePropertyName PendingReboot -NotePropertyValue $pending
    $script:Inventario = $inv
    return $inv
}

function Save-Inventario($Inventario) {
    if (-not (Test-Path -LiteralPath $script:DataRoot)) { [void](New-Item -ItemType Directory -Path $script:DataRoot -Force) }
    $file = Join-Path $script:DataRoot ('INVENTARIO-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
    Save-Json $file $Inventario
    return $file
}

function Show-Inventario($Inventario) {
    $inv = $Inventario
    if (-not $inv) { $inv = Get-Inventario }
    Write-Info 'INVENTARIO DEL EQUIPO (solo lectura)'
    $build = [string]$inv.OS.Build
    if ($null -ne $inv.OS.UBR) { $build = $build + '.' + $inv.OS.UBR }
    Write-Host ('Windows: {0} ({1}); compilacion {2}; {3}' -f $inv.OS.Caption, $inv.OS.Edition, $build, $inv.OS.Architecture)
    Write-Host ('Equipo: {0} {1}; {2}' -f $inv.System.Manufacturer, $inv.System.Model, $(if ($inv.System.IsLaptop) { 'portatil' } else { 'sobremesa' }))
    $cpu = $inv.Cpu
    Write-Host ('CPU: {0} [{1} nucleos / {2} hilos; {3} MHz max; L3 {4} KB; VM {5}]' -f $cpu.Name, $cpu.Cores, $cpu.Threads, $cpu.MaxClockMHz, $cpu.L3KB, $(if ($cpu.Virtualization) { 'si' } else { 'no' }))
    if ($cpu.Generation) { Write-Host ('  Generacion: ' + $cpu.Generation) }
    if (@($inv.Gpus).Count) {
        foreach ($g in @($inv.Gpus)) {
            $note = ''
            if ($g.PSObject.Properties['VramNote'] -and $g.VramNote) { $note = ' (' + $g.VramNote + ')' }
            Write-Host ('GPU: {0} - {1}; driver {2} ({3}); VRAM aprox. {4} MB{5}' -f $g.Vendor, $g.Name, $g.DriverVersion, $g.DriverDate, $g.VramMB, $note)
        }
    } else { Write-Host 'GPU: no consultable' }
    $ram = $inv.Ram
    Write-Host ('RAM: {0:N1} GB visibles; {1} modulo(s); {2}; {3}; {4} MHz configurados' -f ($ram.TotalMB/1024), $ram.ModuleCount, $ram.Type, $ram.Channels, $ram.ConfiguredMHz)
    foreach ($m in @($ram.Modules)) { Write-Host ('  {0} - {1} MB {2} {3} @ {4} MHz' -f $m.Locator, $m.CapacityMB, $m.Type, $m.Manufacturer, $m.ConfiguredMHz) }
    $board = $inv.Board
    Write-Host ('Placa: {0} {1}; BIOS {2} {3} ({4}); modo {5}; Secure Boot {6}; TPM {7}' -f $board.Manufacturer, $board.Model, $board.BiosVendor, $board.BiosVersion, $board.BiosDate, $board.BiosMode, $board.SecureBoot, $board.Tpm)
    foreach ($d in @($inv.Storage.Disks)) {
        Write-Host ('Disco: {0} | {1} {2} | {3} GB | salud {4} | firmware {5} | horas {6} | {7} C | desgaste {8}' -f $d.Name, $d.MediaType, $d.BusType, $d.SizeGB, $d.Health, $d.Firmware, $(if ($null -eq $d.PowerOnHours) { 'n/d' } else { $d.PowerOnHours }), $(if ($null -eq $d.TemperatureC) { 'n/d' } else { $d.TemperatureC }), $(if ($null -eq $d.Wear) { 'n/d' } else { [string]$d.Wear + '%' }))
    }
    if (-not @($inv.Storage.Disks).Count) { Write-Host 'Discos: no consultables (Get-PhysicalDisk no disponible).' }
    foreach ($v in @($inv.Storage.Volumes)) { Write-Host ('Volumen: {0} {1}; {2:N1} GB libres de {3:N1} GB' -f $v.Letter, $v.FileSystem, $v.FreeGB, $v.SizeGB) }
    Write-Host ('TRIM: ' + $inv.Storage.Trim)
    foreach ($n in @($inv.Network)) { Write-Host ('Red: {0} - {1}; {2}; {3}' -f $n.Name, $n.Description, $n.Status, $n.LinkSpeed) }
    if (@($inv.Problems).Count) {
        Write-Warn 'Dispositivos con problemas:'
        foreach ($p in @($inv.Problems)) { Write-Host ('  [{0}] {1}' -f $p.ErrorCode, $p.Name) }
    } else { Write-Host 'Dispositivos con problemas: ninguno detectado.' }
    if ($inv.PendingReboot) { Write-Warn 'Hay un reinicio pendiente o su estado no se pudo verificar.' }
    Write-Host 'Los sensores que Windows no expone se muestran como n/d: no se inventan valores.'
    return $inv
}
