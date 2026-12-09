function Test-StarkInteractiveAdministrator {
    if (-not [Environment]::UserInteractive) { return $false }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $principal = [Security.Principal.WindowsPrincipal]::new($identity)
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } finally {
        $identity.Dispose()
    }
}

function Invoke-StarkRepairCommand {
    param($Run, [ValidateSet('DISM','SFC')][string]$Tool, [string[]]$Arguments)

    $executable = Join-Path ([Environment]::SystemDirectory) "$Tool.exe"
    $log = Join-Path $Run.Directory "$Tool.txt"
    Assert-StarkLocalReportPath -Path $Run.Directory
    $PSNativeCommandUseErrorActionPreference = $false
    Write-StarkEvent -Run $Run -EventName 'repair_tool_started' -Data @{ tool = $Tool }
    try {
        $stream = [IO.File]::Open($log, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        try {
            $writer = [IO.StreamWriter]::new($stream)
            try {
                & $executable @Arguments 2>&1 | ForEach-Object { $writer.WriteLine([string]$_) }
            } finally {
                $writer.Dispose()
            }
        } finally {
            $stream.Dispose()
        }
        $code = $LASTEXITCODE
    } catch {
        Write-StarkEvent -Run $Run -EventName 'repair_tool_failed' -Data @{ tool = $Tool }
        throw
    }
    Write-StarkEvent -Run $Run -EventName 'repair_tool_finished' -Data @{ tool = $Tool; exitCode = $code }
    $code
}

function Invoke-StarkApprovedRepair {
    param($Run)

    $before = Get-StarkDiagnostic -Run $Run
    Save-StarkReport -Run $Run -Report $before -Name 'before-repair'
    $dism = Invoke-StarkRepairCommand -Run $Run -Tool DISM -Arguments @('/Online','/Cleanup-Image','/RestoreHealth')
    $sfc = $null
    if ($dism -eq 0) {
        $sfc = Invoke-StarkRepairCommand -Run $Run -Tool SFC -Arguments @('/scannow')
    } else {
        Write-StarkEvent -Run $Run -EventName 'repair_tool_skipped' -Data @{ tool = 'SFC'; reason = 'DISM returned a nonzero exit code' }
    }

    $after = Get-StarkDiagnostic -Run $Run
    Save-StarkReport -Run $Run -Report ([ordered]@{
        schemaVersion = 1
        toolVersion = '5.0.0-dev'
        before = $before
        after = $after
        repair = @{ dismExitCode = $dism; sfcExitCode = $sfc }
    })
    [pscustomobject]@{ DismExitCode = $dism; SfcExitCode = $sfc; OutputDirectory = $Run.Directory }
}

function Invoke-StarkRepair {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param([string]$ReportRoot)

    if (-not $PSCmdlet.ShouldProcess('Online Windows installation', 'Run DISM RestoreHealth and then SFC scannow')) {
        return
    }
    if ($ReportRoot) {
        throw 'Repair reports use the current user private Local AppData directory.'
    }
    if (-not (Test-StarkInteractiveAdministrator)) {
        throw 'Open native PowerShell as Administrator in an interactive Windows session.'
    }
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Open native 64-bit PowerShell for Repair.'
    }
    if ((Read-Host 'DISM may use Windows Update. Type REPAIR to approve DISM and SFC') -cne 'REPAIR') {
        return
    }

    $run = New-StarkRun -Action Repair -WhatIf:$false -Confirm:$false
    Invoke-StarkApprovedRepair -Run $run
}

function Invoke-StarkComponentStore {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param([switch]$ApplyComponentCleanup)

    if (-not $PSCmdlet.ShouldProcess('Online Windows component store', 'Run DISM analysis')) { return }
    if (-not (Test-StarkInteractiveAdministrator) -or
        ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess)) {
        throw 'Use an interactive, native Windows PowerShell session as administrator.'
    }

    $analysisRun = New-StarkRun -Action 'ComponentStoreAnalysis' -WhatIf:$false -Confirm:$false
    $analysisExit = Invoke-StarkRepairCommand -Run $analysisRun -Tool DISM -Arguments @(
        '/Online', '/Cleanup-Image', '/AnalyzeComponentStore'
    )
    Write-Information "DISM analysis log: $(Join-Path $analysisRun.Directory 'DISM.txt')" -InformationAction Continue
    if ($analysisExit -ne 0) { throw 'DISM analysis failed. Component cleanup was not started.' }
    $analysisRun

    if (-not $ApplyComponentCleanup -or
        -not $PSCmdlet.ShouldProcess('Online Windows component store', 'Remove superseded components through DISM')) {
        return
    }

    Get-Content -LiteralPath (Join-Path $analysisRun.Directory 'DISM.txt') -ErrorAction Stop | Out-Host
    if ((Read-Host 'Read the DISM result. Type COMPONENT to approve Windows component cleanup') -cne 'COMPONENT') { return }

    $cleanupRun = New-StarkRun -Action 'ComponentStoreCleanup' -WhatIf:$false -Confirm:$false
    $cleanupExit = Invoke-StarkRepairCommand -Run $cleanupRun -Tool DISM -Arguments @(
        '/Online', '/Cleanup-Image', '/StartComponentCleanup'
    )
    Write-Information "DISM cleanup log: $(Join-Path $cleanupRun.Directory 'DISM.txt')" -InformationAction Continue
    if ($cleanupExit -ne 0) { throw 'DISM cleanup returned a nonzero exit code. Check the cleanup log.' }
    $cleanupRun
}
