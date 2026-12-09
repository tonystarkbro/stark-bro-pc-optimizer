#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [ValidateSet('Scan','FullCheckup','Optimize','PreviewCleanup','Cleanup','Repair')]
    [string]$Action = 'Scan',
    [string]$ReportRoot,
    [string]$DuplicateRoot,
    [string[]]$ProtectFolder = @(),
    [ValidateRange(1,2000000)][int]$DuplicateMaxEntries = 250000,
    [ValidateRange(1,4096)][int]$DuplicateMaxHashGiB = 100
)

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This tool requires Windows.'
}
Import-Module (Join-Path $PSScriptRoot 'src/StarkOptimizer.psm1') -ErrorAction Stop

$actionParameters = @{}
if ($PSBoundParameters.ContainsKey('WhatIf')) { $actionParameters.WhatIf = $PSBoundParameters.WhatIf }
if ($PSBoundParameters.ContainsKey('Confirm')) { $actionParameters.Confirm = $PSBoundParameters.Confirm }

switch ($Action) {
    { $_ -in 'Scan','FullCheckup','Optimize' } {
        $run = New-StarkRun -Action $Action -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
        $report = Get-StarkDiagnostic -Run $run
        if ($Action -eq 'FullCheckup') {
            $report.tempPreview = Get-StarkCleanupPlan
            $report.tempPreview = @{
                Status = $report.tempPreview.Status
                Count = $report.tempPreview.Files.Count
                EstimatedBytes = [long](($report.tempPreview.Files | Measure-Object Length -Sum).Sum)
            }
            if (-not $WhatIfPreference -or $DuplicateRoot) {
                $plan = Get-StarkDuplicatePlan -Root $DuplicateRoot -ProtectFolder $ProtectFolder -MaxEntries $DuplicateMaxEntries -MaxHashBytes ($DuplicateMaxHashGiB * 1GB)
                $selected = @()
                if ($plan.Limited) {
                    Write-Warning 'Scan reached its entry or hashing limit. The duplicate list is partial.'
                }
                if ($plan.GroupCount -gt 0) {
                    $plan.Rows | Select-Object Id, Group, Bytes, LastWriteUtc, @{
                        Name = 'Path'
                        Expression = { [regex]::Replace($_.Path, '[\p{C}\p{Zl}\p{Zp}]', '?') }
                    } | Format-Table -AutoSize -Wrap | Out-Host
                    if (-not $WhatIfPreference -and [Environment]::UserInteractive) {
                        $selection = Read-Host 'Numbers to mark for removal review (for example 2,4). Enter keeps all files'
                        try {
                            $selected = @(Select-StarkDuplicateCandidate -Plan $plan -InputText $selection)
                        } catch {
                            Write-Warning $_.Exception.Message
                        }
                    }
                }
                $report.duplicates = $plan
                $report.shortlistedIds = @($selected | ForEach-Object { $_.Id })
                $report.keptIds = @($plan.Rows | Where-Object { $_.Id -notin $report.shortlistedIds } | ForEach-Object { $_.Id })
                if ($selected.Count) {
                    Write-Information "Marked for removal review: $($report.shortlistedIds -join ', '). Kept: $($report.keptIds -join ', '). No duplicates were removed." -InformationAction Continue
                }
                Write-StarkEvent -Run $run -EventName 'duplicate_preview' -Data @{
                    GroupCount = $plan.GroupCount
                    ShortlistedCount = $selected.Count
                    Limited = $plan.Limited
                }
            }
        }
        Save-StarkReport -Run $run -Report $report
        if ($Action -in 'Optimize','FullCheckup') {
            Write-Information "Report saved to $($run.Directory)" -InformationAction Continue
            Open-StarkCleanup @actionParameters
        }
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
        Open-StarkCleanup @actionParameters
    }
    'Repair' {
        Invoke-StarkRepair -ReportRoot $ReportRoot @actionParameters
    }
}
