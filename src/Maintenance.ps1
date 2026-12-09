function Invoke-StarkInventoryCommand {
    param([string]$Path, [string[]]$Arguments)

    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $lines = @(& $Path @Arguments 2>$null)
        $exitCode = $LASTEXITCODE
        [pscustomobject]@{
            Status = if ($exitCode -eq 0) { 'ok' } else { 'unavailable' }
            ExitCode = $exitCode
            Lines = @($lines | ForEach-Object { [regex]::Replace([string]$_, '\x1B\[[0-?]*[ -/]*[@-~]', '') })
        }
    } catch {
        [pscustomobject]@{ Status = 'unavailable'; ExitCode = $null; Lines = @() }
    }
}

function Get-StarkMaintenanceInventory {
    param([switch]$IncludeAppUpdates)

    $powerConfig = Join-Path ([Environment]::SystemDirectory) 'powercfg.exe'
    $result = [ordered]@{
        activePowerPlan = Invoke-StarkInventoryCommand -Path $powerConfig -Arguments @('/getactivescheme')
        powerPlans = Invoke-StarkInventoryCommand -Path $powerConfig -Arguments @('/list')
        appUpdates = @{ Status = 'skipped'; ExitCode = $null; Lines = @() }
    }
    if ($IncludeAppUpdates) {
        $winget = Get-Command winget.exe -CommandType Application -ErrorAction SilentlyContinue
        if ($winget) {
            $result.appUpdates = Invoke-StarkInventoryCommand -Path $winget.Source -Arguments @('upgrade','--disable-interactivity')
        } else {
            $result.appUpdates = @{ Status = 'unavailable'; ExitCode = $null; Lines = @() }
        }
    }
    $result
}

function Invoke-StarkMaintenanceNative {
    param([string]$Path, [string[]]$Arguments)

    $PSNativeCommandUseErrorActionPreference = $false
    & $Path @Arguments | Out-Host
    $LASTEXITCODE
}

function Invoke-StarkPackageAction {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][ValidateSet('install','upgrade')][string]$Operation,
        [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9.-]{0,127}$')][string]$PackageId,
        [string]$ReportRoot
    )

    if (-not $PSCmdlet.ShouldProcess("WinGet package $PackageId", $Operation)) { return }
    $winget = Get-Command winget.exe -CommandType Application -ErrorAction Stop
    if ((Read-Host "Type APP to approve WinGet $Operation for $PackageId from the winget source") -cne 'APP') {
        return
    }

    $run = New-StarkRun -Action $Operation -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
    Write-StarkEvent -Run $run -EventName 'package_requested' -Data @{
        operation = $Operation
        packageId = $PackageId
    }
    $code = Invoke-StarkMaintenanceNative -Path $winget.Source -Arguments @(
        $Operation, '--id', $PackageId, '--exact', '--source', 'winget', '--interactive'
    )
    Write-StarkEvent -Run $run -EventName 'package_finished' -Data @{ exitCode = $code }
    Write-Information "Maintenance log: $($run.Directory)" -InformationAction Continue
    if ($code -ne 0) { throw "WinGet ended with exit code $code. Check the installer output before trying again." }
    $run
}

function Get-StarkSchemeGuid {
    param($Inventory)

    if ($Inventory.Status -ne 'ok') { return }
    $pattern = '\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b'
    foreach ($line in $Inventory.Lines) {
        $match = [regex]::Match($line, $pattern, 'IgnoreCase')
        if ($match.Success) { [guid]$match.Value }
    }
}

function Set-StarkPowerPlan {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][guid]$PlanId,
        [string]$ReportRoot
    )

    if (-not $PSCmdlet.ShouldProcess($PlanId.ToString(), 'Activate the selected existing Windows power plan')) {
        return
    }
    $powerConfig = Join-Path ([Environment]::SystemDirectory) 'powercfg.exe'
    $inventory = Get-StarkMaintenanceInventory
    $available = @(Get-StarkSchemeGuid -Inventory $inventory.powerPlans)
    $active = @(Get-StarkSchemeGuid -Inventory $inventory.activePowerPlan)
    if ($active.Count -ne 1 -or $PlanId -notin $available) {
        throw 'Could not verify the current plan and the selected Windows power plan.'
    }
    if ($active[0] -eq $PlanId) {
        Write-Information 'The selected power plan is already active.' -InformationAction Continue
        return
    }
    if ((Read-Host "Type POWER to change from $($active[0]) to $PlanId") -cne 'POWER') { return }

    # Persist the previous plan before changing anything.
    $run = New-StarkRun -Action 'PowerPlan' -ReportRoot $ReportRoot -WhatIf:$false -Confirm:$false
    Write-StarkEvent -Run $run -EventName 'power_plan_requested' -Data @{
        previous = $active[0].ToString()
        requested = $PlanId.ToString()
    }
    $beforeApply = @(Get-StarkSchemeGuid -Inventory (Invoke-StarkInventoryCommand -Path $powerConfig -Arguments @('/getactivescheme')))
    if ($beforeApply.Count -ne 1 -or $beforeApply[0] -ne $active[0]) {
        Write-StarkEvent -Run $run -EventName 'power_plan_cancelled_changed'
        throw 'The active plan changed after review. Run Maintenance and review the current plan.'
    }
    $code = Invoke-StarkMaintenanceNative -Path $powerConfig -Arguments @('/setactive', $PlanId.ToString())
    $observed = @(Get-StarkSchemeGuid -Inventory (Invoke-StarkInventoryCommand -Path $powerConfig -Arguments @('/getactivescheme')))
    $verified = $code -eq 0 -and $observed.Count -eq 1 -and $observed[0] -eq $PlanId
    Write-StarkEvent -Run $run -EventName 'power_plan_finished' -Data @{
        exitCode = $code
        verified = $verified
        observed = @($observed | ForEach-Object { $_.ToString() })
    }
    Write-Information "Maintenance log: $($run.Directory)" -InformationAction Continue
    if (-not $verified) { throw 'The selected plan could not be verified. Check the current plan before retrying.' }
    $run
}
