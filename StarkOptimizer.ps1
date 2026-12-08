#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [ValidateSet('Scan','PreviewCleanup','Cleanup','Repair')]
    [string]$Action = 'Scan',
    [string]$ReportRoot
)

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This tool requires Windows.'
}
Import-Module (Join-Path $PSScriptRoot 'src/StarkOptimizer.psm1') -ErrorAction Stop

switch ($Action) {
    'Scan' {
        $run = New-StarkRun -Action $Action -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
        Save-StarkReport -Run $run -Report (Get-StarkDiagnostic -Run $run)
        $run
    }
    'PreviewCleanup' {
        $run = New-StarkRun -Action $Action -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
        $plan = Get-StarkCleanupPlan
        $visible = @($plan.Files | ForEach-Object {
            [pscustomobject]@{
                Name = [regex]::Replace($_.Name, '[\p{C}\p{Zl}\p{Zp}]', '?')
                Bytes = $_.Length
                LastWriteUtc = $_.LastWriteTimeUtc
            }
        })
        if ($visible.Count) {
            $visible | Format-Table -AutoSize -Wrap | Out-Host
        }
        Write-Information "Matched $($visible.Count) files. $($plan.Status)" -InformationAction Continue
        Write-StarkEvent -Run $run -EventName 'cleanup_preview' -Data @{
            Count = $visible.Count
            Status = $plan.Status
        }
        $run
    }
    'Cleanup' {
        throw 'File removal is disabled in this build. Use PreviewCleanup to inspect candidates.'
    }
    'Repair' {
        $repairParameters = @{}
        if ($PSBoundParameters.ContainsKey('WhatIf')) { $repairParameters.WhatIf = $PSBoundParameters.WhatIf }
        if ($PSBoundParameters.ContainsKey('Confirm')) { $repairParameters.Confirm = $PSBoundParameters.Confirm }
        Invoke-StarkRepair -ReportRoot $ReportRoot @repairParameters
    }
}
