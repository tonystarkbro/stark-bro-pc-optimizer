#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [ValidateSet('Scan','FullCheckup','Optimize','Maintenance','Benchmark','CompareBenchmark','AppInstall','AppUpdate','PowerPlan','ComponentStore','PreviewCleanup','Cleanup','Repair')]
    [string]$Action = 'Scan',
    [string]$ReportRoot,
    [switch]$IncludeAppUpdates,
    [string]$PackageId,
    [guid]$PowerPlanId,
    [switch]$ApplyComponentCleanup,
    [string]$BaselineReport,
    [string]$FollowupReport,
    [string]$DuplicateRoot,
    [switch]$RecycleDuplicates,
    [ValidateSet('Recycle','Permanent')][string]$DuplicateRemoval,
    [string[]]$ProtectFolder = @(),
    [ValidateRange(1,2000000)][int]$DuplicateMaxEntries = 250000,
    [ValidateRange(1,4096)][int]$DuplicateMaxHashGiB = 100
)

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This tool requires Windows.'
}
if ($RecycleDuplicates -and $DuplicateRemoval -eq 'Permanent') {
    throw 'Choose one duplicate removal method.'
}
if ($RecycleDuplicates) { $DuplicateRemoval = 'Recycle' }
if ($DuplicateRemoval -and ($Action -ne 'FullCheckup' -or -not $DuplicateRoot)) {
    throw 'Use -DuplicateRemoval with FullCheckup and an explicit -DuplicateRoot.'
}
Import-Module (Join-Path $PSScriptRoot 'src/StarkOptimizer.psm1') -ErrorAction Stop

$actionParameters = @{}
if ($PSBoundParameters.ContainsKey('WhatIf')) { $actionParameters.WhatIf = $PSBoundParameters.WhatIf }
if ($PSBoundParameters.ContainsKey('Confirm')) { $actionParameters.Confirm = $PSBoundParameters.Confirm }

switch ($Action) {
    { $_ -in 'Scan','FullCheckup','Optimize','Maintenance' } {
        $run = New-StarkRun -Action $Action -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
        $report = Get-StarkDiagnostic -Run $run
        if ($Action -in 'Maintenance','FullCheckup') {
            $report.maintenance = Get-StarkMaintenanceInventory -IncludeAppUpdates:($IncludeAppUpdates -and -not $WhatIfPreference)
        }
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
                    $plan.Rows | Select-Object Id, Group, Recommendation, Bytes, LastWriteUtc, @{
                        Name = 'Path'
                        Expression = { [regex]::Replace($_.Path, '[\p{C}\p{Zl}\p{Zp}]', '?') }
                    } | Format-Table -AutoSize -Wrap | Out-Host
                    if (-not $WhatIfPreference -and [Environment]::UserInteractive) {
                        $selection = Read-Host 'Numbers to mark for removal review (for example 2,4). Enter keeps all files'
                        try {
                            if (-not [string]::IsNullOrWhiteSpace($selection)) {
                                $selected = @(Get-StarkVerifiedDuplicateSelection -Plan $plan -InputText $selection)
                            }
                        } catch {
                            Write-Warning $_.Exception.Message
                        }
                    }
                }
                $report.duplicates = $plan
                $report.shortlistedIds = @($selected | ForEach-Object { $_.Id })
                $report.keptIds = @($plan.Rows | Where-Object { $_.Id -notin $report.shortlistedIds } | ForEach-Object { $_.Id })
                if ($selected.Count) {
                    Write-Information "Selected for review: $($report.shortlistedIds -join ', '). Kept: $($report.keptIds -join ', ')." -InformationAction Continue
                }
                Write-StarkEvent -Run $run -EventName 'duplicate_preview' -Data @{
                    GroupCount = $plan.GroupCount
                    ShortlistedCount = $selected.Count
                    Limited = $plan.Limited
                }
            }
        }
        Save-StarkReport -Run $run -Report $report
        if ($DuplicateRemoval -and $report.shortlistedIds.Count) {
            Invoke-StarkDuplicateRemoval -Run $run -Plan $plan -InputText $selection -Mode $DuplicateRemoval @actionParameters
        }
        if ($Action -in 'Optimize','FullCheckup') {
            Write-Information "Report saved to $($run.Directory)" -InformationAction Continue
            Open-StarkCleanup -Run $run @actionParameters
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
    { $_ -in 'AppInstall','AppUpdate' } {
        if (-not $PackageId) { throw 'Specify a single WinGet package using -PackageId.' }
        $operation = if ($Action -eq 'AppInstall') { 'install' } else { 'upgrade' }
        Invoke-StarkPackageAction -Operation $operation -PackageId $PackageId -ReportRoot $ReportRoot @actionParameters
    }
    'PowerPlan' {
        if (-not $PowerPlanId -or $PowerPlanId -eq [guid]::Empty) {
            throw 'Run Maintenance and supply an existing power plan GUID with -PowerPlanId.'
        }
        Set-StarkPowerPlan -PlanId $PowerPlanId -ReportRoot $ReportRoot @actionParameters
    }
    'Benchmark' {
        $run = New-StarkRun -Action Benchmark -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
        $result = Measure-StarkWorkload
        Save-StarkReport -Run $run -Report @{
            schemaVersion = 1
            benchmark = $result
        }
        Write-Information "Benchmark median: $($result.medianMs) ms. Report: $($run.Directory)" -InformationAction Continue
        $run
    }
    'CompareBenchmark' {
        if (-not $BaselineReport -or -not $FollowupReport) {
            throw 'Supply the two diagnostics.json files with -BaselineReport and -FollowupReport.'
        }
        $before = Get-Content -LiteralPath $BaselineReport -Raw | ConvertFrom-Json
        $after = Get-Content -LiteralPath $FollowupReport -Raw | ConvertFrom-Json
        Compare-StarkWorkload -Before $before.benchmark -After $after.benchmark
    }
    'ComponentStore' {
        if ($ReportRoot) { throw 'Component-store logs use the private default report directory.' }
        Invoke-StarkComponentStore -ApplyComponentCleanup:$ApplyComponentCleanup @actionParameters
    }
    'Repair' {
        Invoke-StarkRepair -ReportRoot $ReportRoot @actionParameters
    }
}
