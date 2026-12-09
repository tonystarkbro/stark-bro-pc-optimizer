function Get-StarkDiagnostic {
    param($Run)

    $checks = [ordered]@{
        Windows = {
            Get-CimInstance Win32_OperatingSystem -ErrorAction Stop |
                Select-Object Caption, Version, BuildNumber
        }
        CPU = {
            Get-CimInstance Win32_Processor -ErrorAction Stop |
                Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, LoadPercentage
        }
        RAM = {
            Get-CimInstance Win32_OperatingSystem -ErrorAction Stop |
                Select-Object @{n='TotalGiB'; e={[math]::Round($_.TotalVisibleMemorySize / 1MB, 2)}},
                    @{n='AvailableGiB'; e={[math]::Round($_.FreePhysicalMemory / 1MB, 2)}}
        }
        TopMemory = {
            Get-Process -ErrorAction Stop | Sort-Object WorkingSet64 -Descending |
                Select-Object -First 10 Name, @{n='WorkingSetMiB'; e={[math]::Round($_.WorkingSet64 / 1MB, 1)}}
        }
        TopCPU = {
            Get-Process -ErrorAction Stop | Where-Object { $null -ne $_.CPU } |
                Sort-Object CPU -Descending |
                Select-Object -First 10 Name, @{n='LifetimeCpuSeconds'; e={[math]::Round($_.CPU, 1)}}
        }
        GPU = {
            Get-CimInstance Win32_VideoController -ErrorAction Stop |
                Select-Object Name, DriverVersion, Status, ConfigManagerErrorCode
        }
        Volumes = {
            Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop |
                Select-Object DeviceID, FileSystem, Size, FreeSpace
        }
        PhysicalDisks = {
            Get-PhysicalDisk -ErrorAction Stop |
                Select-Object MediaType, BusType, HealthStatus, OperationalStatus, Size
        }
        Startup = {
            Get-CimInstance Win32_StartupCommand -ErrorAction Stop |
                Select-Object Name
        }
    }
    $results = [ordered]@{}
    foreach ($section in $checks.Keys) {
        try {
            $items = @(& $checks[$section])
            $results[$section] = @{ status = 'ok'; items = $items }
        } catch {
            $results[$section] = @{ status = 'unavailable'; items = @() }
        }
        Write-StarkEvent -Run $Run -EventName 'diagnostic_check' -Data @{
            section = $section
            status = $results[$section].status
        }
    }
    [ordered]@{
        schemaVersion = 1
        toolVersion = '5.0.0-preview.4'
        generatedUtc = [DateTime]::UtcNow.ToString('o')
        sections = $results
    }
}
