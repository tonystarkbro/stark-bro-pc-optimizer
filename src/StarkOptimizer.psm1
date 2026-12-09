Set-StrictMode -Version Latest
foreach ($file in 'Reporting','Diagnostics','Cleanup','Duplicates','Repair') {
    . (Join-Path $PSScriptRoot "$file.ps1")
}
Export-ModuleMember -Function New-StarkRun, Write-StarkEvent, Save-StarkReport,
    Get-StarkDiagnostic, Get-StarkCleanupPlan, Open-StarkCleanup, Get-StarkDuplicatePlan, Select-StarkDuplicateCandidate, Invoke-StarkRepair
