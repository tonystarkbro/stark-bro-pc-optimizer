function Assert-StarkLocalReportPath {
    param([string]$Path, [switch]$AllowMissing)

    $drive = [IO.Path]::GetPathRoot($Path)
    if ($drive -notmatch '^[a-zA-Z]:\\$' -or
        [IO.DriveInfo]::new($drive).DriveType -ne [IO.DriveType]::Fixed) {
        throw 'Reports require a fixed local Windows drive.'
    }

    $pending = [System.Collections.Generic.Stack[string]]::new()
    $directory = [IO.DirectoryInfo]::new($Path)
    while ($null -ne $directory) {
        $pending.Push($directory.FullName)
        $directory = $directory.Parent
    }

    foreach ($component in $pending) {
        try {
            $attributes = [IO.File]::GetAttributes($component)
        } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
            if ($AllowMissing) { return }
            throw
        }
        if (($attributes -band [IO.FileAttributes]::ReparsePoint) -or
            -not ($attributes -band [IO.FileAttributes]::Directory)) {
            throw 'The report path includes a link or a non-directory entry.'
        }
    }
}

function New-StarkRun {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$Action, [string]$ReportRoot)

    if (-not $ReportRoot) {
        $local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
        if (-not $local) { throw 'Local AppData is unavailable.' }
        $ReportRoot = Join-Path $local 'StarkBroOptimizer/Runs'
    }
    $ReportRoot = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReportRoot))
    Assert-StarkLocalReportPath -Path $ReportRoot -AllowMissing
    $id = [guid]::NewGuid().ToString('N')
    $root = Join-Path $ReportRoot $id
    if (-not $PSCmdlet.ShouldProcess($root, 'Create the local run report directory')) { return }
    $security = [Security.AccessControl.DirectorySecurity]::new()
    $security.SetAccessRuleProtection($true, $false)
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $permission = [Security.AccessControl.FileSystemAccessRule]::new(
            $identity.User, 'FullControl', 'ContainerInherit, ObjectInherit', 'None', 'Allow')
        $security.AddAccessRule($permission)
    } finally {
        $identity.Dispose()
    }
    $directory = [IO.DirectoryInfo]::new($root)
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        $directory.Create($security)
    } else {
        [IO.FileSystemAclExtensions]::Create($directory, $security)
    }
    Assert-StarkLocalReportPath -Path $root
    $run = [pscustomobject]@{ Id = $id; Directory = $root; Action = $Action }
    Write-StarkEvent -Run $run -EventName 'run_started'
    $run
}

function Write-StarkEvent {
    param($Run, [string]$EventName, [hashtable]$Data = @{})

    $record = [ordered]@{
        utc = [DateTime]::UtcNow.ToString('o')
        runId = $Run.Id
        action = $Run.Action
        event = $EventName
        data = $Data
    }
    $line = ConvertTo-Json -InputObject $record -Compress -Depth 6
    Assert-StarkLocalReportPath -Path $Run.Directory
    $path = Join-Path $Run.Directory 'events.jsonl'
    if ($EventName -eq 'run_started') {
        Write-StarkNewReportFile -Path $path -Content ($line + [Environment]::NewLine)
        return
    }
    $attributes = [IO.File]::GetAttributes($path)
    if ($attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Directory)) {
        throw 'The event log must be a regular file.'
    }
    $stream = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Write, [IO.FileShare]::Read)
    try {
        [void]$stream.Seek(0, [IO.SeekOrigin]::End)
        $bytes = [Text.Encoding]::UTF8.GetBytes($line + [Environment]::NewLine)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally {
        $stream.Dispose()
    }
}

function Write-StarkNewReportFile {
    param([string]$Path, [string]$Content)

    $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Content)
        $stream.Write($bytes, 0, $bytes.Length)
    } finally {
        $stream.Dispose()
    }
}

function Save-StarkReport {
    param($Run, $Report, [ValidateSet('diagnostics','before-repair')][string]$Name = 'diagnostics')

    $json = ConvertTo-Json -InputObject $Report -Depth 12
    $encoded = [Net.WebUtility]::HtmlEncode($json)
    $html = @"
<!doctype html>
<html lang="en"><meta charset="utf-8"><title>STARK BRO PC OPTIMIZER</title>
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<style>body{font:16px system-ui;margin:2rem;color:#17233c;background:#f3f5f8}pre{padding:1rem;background:white;white-space:pre-wrap;overflow-wrap:anywhere}</style>
<h1>STARK BRO PC OPTIMIZER v5.0 Preview</h1>
<p>Local Windows diagnostics. Review before sharing.</p>
<pre>$encoded</pre>
</html>
"@
    Assert-StarkLocalReportPath -Path $Run.Directory
    Write-StarkEvent -Run $Run -EventName 'report_write_started' -Data @{ name = $Name }
    Write-StarkNewReportFile -Path (Join-Path $Run.Directory "$Name.json") -Content $json
    Assert-StarkLocalReportPath -Path $Run.Directory
    Write-StarkNewReportFile -Path (Join-Path $Run.Directory "$Name.html") -Content $html
    Write-StarkEvent -Run $Run -EventName 'report_saved' -Data @{ name = $Name }
}
