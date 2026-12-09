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
        & $executable @Arguments 2>&1 | Out-File -LiteralPath $log -Encoding utf8 -ErrorAction Stop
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
    Save-StarkReport -Run $Run -Report $before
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
        toolVersion = '5.0.0-preview.4'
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
