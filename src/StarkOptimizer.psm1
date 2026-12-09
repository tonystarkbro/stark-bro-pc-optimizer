Set-StrictMode -Version Latest
foreach ($file in 'Reporting','Diagnostics','Cleanup','Duplicates','Maintenance','Benchmark','Repair') {
    . (Join-Path $PSScriptRoot "$file.ps1")
}
Export-ModuleMember -Function New-StarkRun, Write-StarkEvent, Save-StarkReport, Get-StarkVerifiedDuplicateSelection, Invoke-StarkDuplicateRemoval,
    Get-StarkDiagnostic, Get-StarkCleanupPlan, Open-StarkCleanup, Get-StarkDuplicatePlan, Select-StarkDuplicateCandidate, Get-StarkMaintenanceInventory, Invoke-StarkPackageAction, Set-StarkPowerPlan, Invoke-StarkComponentStore, Measure-StarkWorkload, Compare-StarkWorkload, Invoke-StarkRepair
