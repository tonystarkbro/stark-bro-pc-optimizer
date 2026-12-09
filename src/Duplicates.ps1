function Get-StarkDuplicateSignature {
    param([Parameter(Mandatory)][IO.FileInfo]$File)

    $File.Refresh()
    $skip = [IO.FileAttributes]'ReparsePoint, Offline, System, Hidden'
    if (-not $File.Exists -or $File.Length -eq 0 -or ($File.Attributes -band $skip)) {
        return
    }

    $length = $File.Length
    $written = $File.LastWriteTimeUtc
    $created = $File.CreationTimeUtc
    $stream = [IO.File]::Open($File.FullName, 'Open', 'Read', 'None')
    try {
        $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256 -ErrorAction Stop).Hash
        $File.Refresh()
        if ($File.Exists -and $stream.Length -eq $length -and $File.Length -eq $length -and
            $File.LastWriteTimeUtc -eq $written -and $File.CreationTimeUtc -eq $created -and
            -not ($File.Attributes -band $skip)) {
            "$length|$hash"
        }
    } finally {
        $stream.Dispose()
    }
}

function Get-StarkFixedDriveRoot {
    foreach ($drive in [IO.DriveInfo]::GetDrives()) {
        if ($drive.DriveType -eq [IO.DriveType]::Fixed -and $drive.IsReady) {
            $drive.RootDirectory.FullName
        }
    }
}

function Test-StarkProtectedFile {
    param([IO.FileInfo]$File)

    $File.Extension -in '.sys','.dll','.exe','.msi','.msix','.appx','.ocx','.cat','.inf','.efi',
        '.vbox','.vbox-prev','.vdi','.vmdk','.vhd','.vhdx','.qcow2','.vmsd','.vmsn',
        '.vmx','.vmxf','.nvram','.ova','.ovf','.sav','.vmem','.vmss','.vmtm','.vmcx','.vmrs' -or
        $File.Name -in 'bootmgr','bootnxt','boot.ini','pagefile.sys','swapfile.sys','hiberfil.sys'
}

function Test-StarkExcludedFolder {
    param([string]$Path, [string[]]$ExcludedRoots)

    foreach ($excluded in $ExcludedRoots) {
        if ($Path -eq $excluded -or $Path.StartsWith($excluded.TrimEnd('\') + '\', 'OrdinalIgnoreCase')) {
            return $true
        }
    }
    $driveRoot = [IO.Path]::GetPathRoot($Path)
    $relative = $Path.Substring($driveRoot.Length)
    $components = $relative -split '\\'
    if ($components[0] -in 'Windows','Windows.old','Program Files','Program Files (x86)','ProgramData',
        'Boot','EFI','Recovery','$Recycle.Bin','System Volume Information') {
        return $true
    }
    foreach ($name in $components) {
        if ($name -in 'AppData','VirtualBox VMs','.VirtualBox','.organizer','.git','StarkBroLab','Kali Transfer') {
            return $true
        }
    }
    return $false
}

function Test-StarkManagedWorkspace {
    param([IO.DirectoryInfo]$Directory)

    if ([IO.Directory]::Exists((Join-Path $Directory.FullName '.organizer')) -or
        [IO.File]::Exists((Join-Path $Directory.FullName 'organizer.py')) -or
        [IO.Directory]::Exists((Join-Path $Directory.FullName '.git')) -or
        [IO.File]::Exists((Join-Path $Directory.FullName '.git'))) {
        return $true
    }

    foreach ($item in $Directory.EnumerateFiles()) {
        if ($item.Extension -in '.vbox','.vbox-prev','.vmx','.vmcx','.vdi','.vmdk','.vhd','.vhdx','.qcow2') {
            return $true
        }
    }
    return $false
}

function Get-StarkDuplicatePlan {
    param(
        [string]$Root,
        [string[]]$ProtectFolder = @(),
        [ValidateRange(1,2000000)][int]$MaxEntries = 250000,
        [ValidateRange(1,[long]::MaxValue)][long]$MaxHashBytes = 100GB
    )

    $systemRoots = @([Environment]::GetFolderPath('Windows'), [Environment]::GetFolderPath('ProgramFiles'),
        [Environment]::GetFolderPath('ProgramFilesX86'), [Environment]::GetFolderPath('CommonApplicationData'),
        [Environment]::GetFolderPath('LocalApplicationData'), [Environment]::GetFolderPath('ApplicationData'), (Split-Path -Parent $PSScriptRoot)) |
        Where-Object { $_ }

    $protectedRoots = @($systemRoots)
    foreach ($protectedFolderPath in $ProtectFolder) {
        $protected = Get-Item -LiteralPath $protectedFolderPath -Force -ErrorAction Stop
        if ($protected -isnot [IO.DirectoryInfo]) {
            throw 'Each protected path must be an existing directory.'
        }
        Assert-StarkLocalReportPath -Path $protected.FullName
        $protectedRoots += $protected.FullName
    }

    if ($Root) {
        $rootItem = Get-Item -LiteralPath $Root -ErrorAction Stop
        if (-not $rootItem.PSIsContainer -or $rootItem -isnot [IO.DirectoryInfo]) {
            throw 'Choose a local folder.'
        }
        $resolved = $rootItem.FullName
        Assert-StarkLocalReportPath -Path $resolved
        if ($resolved -eq $rootItem.Root.FullName) {
            throw 'Omit the folder to scan the fixed drives, or choose a specific folder.'
        }
        if (Test-StarkExcludedFolder -Path $resolved -ExcludedRoots $protectedRoots) {
            throw 'The selected folder is protected. Choose a different folder.'
        }
        for ($ancestor = $rootItem; $null -ne $ancestor -and $ancestor.Parent; $ancestor = $ancestor.Parent) {
            if (Test-StarkManagedWorkspace -Directory $ancestor) {
                throw 'Choose a folder outside the detected virtual machine or Organizer workspace or Git checkout.'
            }
        }
        $roots = @($resolved)
    } else {
        $roots = @(Get-StarkFixedDriveRoot)
    }

    $folders = [System.Collections.Generic.Queue[string]]::new()
    foreach ($scanRoot in $roots) { $folders.Enqueue($scanRoot) }
    $files = [System.Collections.Generic.List[IO.FileInfo]]::new()
    $skip = [IO.FileAttributes]'ReparsePoint, Offline, System, Hidden'
    $visited = 0
    $unreadable = 0
    $skippedEntries = 0
    $limited = $false
    while ($folders.Count -gt 0 -and -not $limited) {
        $path = $folders.Dequeue()
        try {
            if (Test-StarkExcludedFolder -Path $path -ExcludedRoots $protectedRoots) { $skippedEntries++; continue }
            Assert-StarkLocalReportPath -Path $path
            $directory = [IO.DirectoryInfo]::new($path)
            if (Test-StarkManagedWorkspace -Directory $directory) {
                $skippedEntries++
                continue
            }
            foreach ($entry in $directory.EnumerateFileSystemInfos()) {
                if ($visited -ge $MaxEntries) {
                    $limited = $true
                    break
                }
                $visited++
                if (($entry.Attributes -band $skip) -or
                    ($entry -is [IO.DirectoryInfo] -and
                        (Test-StarkExcludedFolder -Path $entry.FullName -ExcludedRoots $protectedRoots))) {
                    $skippedEntries++
                    continue
                }
                if ($entry -is [IO.DirectoryInfo]) {
                    $folders.Enqueue($entry.FullName)
                } elseif ($entry -is [IO.FileInfo] -and (Test-StarkProtectedFile -File $entry)) {
                    $skippedEntries++
                } elseif ($entry -is [IO.FileInfo] -and $entry.Length -gt 0) {
                    $files.Add($entry)
                }
            }
        } catch {
            $unreadable++
        }
    }

    $candidates = @($files | Group-Object -Property Length | Where-Object Count -gt 1 |
        ForEach-Object { $_.Group } | Sort-Object -Property FullName)
    $groupsBySignature = [ordered]@{}
    $hashedBytes = 0L
    foreach ($file in $candidates) {
        if ($file.Length -gt $MaxHashBytes - $hashedBytes) {
            $limited = $true
            continue
        }
        try {
            Assert-StarkLocalReportPath -Path $file.DirectoryName
            $hashedBytes += $file.Length
            $signature = Get-StarkDuplicateSignature -File $file
            if ($signature) {
                if (-not $groupsBySignature.Contains($signature)) {
                    $groupsBySignature[$signature] = [System.Collections.Generic.List[object]]::new()
                }
                $groupsBySignature[$signature].Add([pscustomobject]@{
                    Path = $file.FullName
                    Bytes = $file.Length
                    LastWriteUtc = $file.LastWriteTimeUtc.ToString('o')
                })
            } else {
                $unreadable++
            }
        } catch {
            $unreadable++
        }
    }

    $row = 0
    $group = 0
    $rows = foreach ($copies in $groupsBySignature.Values) {
        if ($copies.Count -lt 2) { continue }
        $group++
        foreach ($copy in $copies) {
            [pscustomobject]@{
                Id = ++$row
                Group = $group
                Path = $copy.Path
                Bytes = $copy.Bytes
                LastWriteUtc = $copy.LastWriteUtc
            }
        }
    }

    [pscustomobject]@{
        Roots = $roots
        ProtectedRoots = $protectedRoots
        SkippedEntries = $skippedEntries
        EntriesVisited = $visited
        GroupCount = $group
        UnreadableCount = $unreadable
        Limited = $limited
        Rows = @($rows | Where-Object { $null -ne $_ })
    }
}

function Select-StarkDuplicateCandidate {
    param(
        [Parameter(Mandatory)]$Plan,
        [AllowEmptyString()][string]$InputText
    )

    if ([string]::IsNullOrWhiteSpace($InputText)) { return }
    $tokens = $InputText.Trim().Split(',')
    $ids = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($token in $tokens) {
        $id = 0
        if (-not [int]::TryParse($token.Trim(), [ref]$id) -or $id -lt 1 -or $id -gt $Plan.Rows.Count) {
            throw 'Use the displayed file numbers, separated by commas.'
        }
        [void]$ids.Add($id)
    }

    $selected = @($Plan.Rows | Where-Object { $ids.Contains($_.Id) })
    foreach ($group in ($Plan.Rows | Group-Object Group)) {
        if (@($group.Group | Where-Object { $ids.Contains($_.Id) }).Count -eq $group.Count) {
            throw "Keep at least one file in duplicate group $($group.Name)."
        }
    }
    $selected
}
