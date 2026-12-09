function Test-StarkPlainDirectory {
    param([string]$Path)

    $directory = [IO.DirectoryInfo]::new($Path)
    while ($null -ne $directory) {
        $entry = Get-Item -LiteralPath $directory.FullName -Force -ErrorAction Stop
        if (-not $entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            return $false
        }
        $directory = $directory.Parent
    }
    return $true
}

function Get-StarkCleanupRoot {
    $local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if (-not $local -or -not $env:TEMP -or $env:TEMP -notmatch '^[a-zA-Z]:[\\/]') {
        return
    }
    $expected = [IO.Path]::GetFullPath((Join-Path $local 'Temp'))
    $actual = [IO.Path]::GetFullPath($env:TEMP).TrimEnd('\')
    if ($expected -eq $actual -and (Test-StarkPlainDirectory -Path $expected)) {
        if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($expected)).DriveType -eq [IO.DriveType]::Fixed) {
            $expected
        }
    }
}

function Test-StarkTempFile {
    param($File, [datetime]$Cutoff)

    $excluded = [IO.FileAttributes]'Directory, ReparsePoint, System, Hidden, ReadOnly, Offline'
    $File -is [IO.FileInfo] -and
        $File.Extension -in '.tmp','.temp' -and
        $File.LastWriteTimeUtc -lt $Cutoff -and
        -not ($File.Attributes -band $excluded)
}

function Get-StarkCleanupPlan {
    $cutoff = [datetime]::UtcNow.AddDays(-7)
    try {
        $root = Get-StarkCleanupRoot
        if ($root) {
            $files = @(Get-ChildItem -LiteralPath $root -File -Force -ErrorAction Stop |
                Where-Object { Test-StarkTempFile -File $_ -Cutoff $cutoff })
            return [pscustomobject]@{ Root = $root; Cutoff = $cutoff; Files = $files; Status = 'ready' }
        }
    } catch {
        Write-Verbose 'The configured temporary directory could not be enumerated safely.'
    }
    [pscustomobject]@{ Root = $null; Cutoff = $cutoff; Files = @(); Status = 'User Temp could not be verified.' }
}

function Get-StarkDiskSnapshot {
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        try {
            if ($drive.DriveType -eq [IO.DriveType]::Fixed -and $drive.IsReady) {
                [pscustomobject]@{ Drive = $drive.Name; FreeBytes = $drive.AvailableFreeSpace }
            }
        } catch {
            Write-Verbose 'Drive became unavailable during the space check.'
        }
    }
}

function Measure-StarkDiskChange {
    param([object[]]$Before, [object[]]$After)

    foreach ($drive in $After) {
        $prior = @($Before | Where-Object Drive -eq $drive.Drive)
        if ($prior.Count -eq 1) {
            [pscustomobject]@{
                Drive = $drive.Drive
                BeforeFreeBytes = $prior[0].FreeBytes
                AfterFreeBytes = $drive.FreeBytes
                ChangeBytes = $drive.FreeBytes - $prior[0].FreeBytes
            }
        }
    }
}

function Open-StarkCleanup {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param($Run)

    if (-not $PSCmdlet.ShouldProcess('Windows Storage', 'Open Cleanup recommendations')) {
        return
    }

    Write-Information 'Windows will show the categories and estimated space. Review only Temporary files. Leave Downloads, Recycle Bin and Previous Windows installation unchecked.' -InformationAction Continue
    if ((Read-Host 'Open Windows cleanup recommendations? Type Yes or No [No]') -ine 'Yes') {
        Write-Information 'Cleanup cancelled.' -InformationAction Continue
        return
    }

    if ($Run) {
        $before = @(Get-StarkDiskSnapshot)
        Write-StarkEvent -Run $Run -EventName 'cleanup_storage_before' -Data @{ volumes = $before }
    }
    Start-Process -FilePath 'ms-settings:storagerecommendations' -ErrorAction Stop
    if ($Run -and (Read-Host 'After reviewing Windows Cleanup, type MEASURE to record disk space, or press Enter to finish') -ceq 'MEASURE') {
        $change = @(Measure-StarkDiskChange -Before $before -After @(Get-StarkDiskSnapshot))
        Write-StarkEvent -Run $Run -EventName 'cleanup_storage_observed' -Data @{ volumes = $change }
        $change | Format-Table -AutoSize | Out-Host
        Write-Information 'These are observed disk-space changes. Other applications can change the total.' -InformationAction Continue
    }
}
