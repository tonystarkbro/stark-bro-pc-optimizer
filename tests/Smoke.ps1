#Requires -Version 5.1
param([Parameter(Mandatory)][string]$ReportRoot)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$entry = Join-Path $root 'StarkOptimizer.ps1'
$files = @(Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.Extension -in '.ps1','.psm1' })
foreach ($file in $files) {
    $tokens = $null
    $errorsFound = $null
    $null = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errorsFound)
    if ($errorsFound.Count) { throw ($errorsFound | Out-String) }
}
"Parsed $($files.Count) PowerShell files on PowerShell $($PSVersionTable.PSVersion)."

$scan = & $entry -ReportRoot $ReportRoot
$scanReport = Get-Content -LiteralPath (Join-Path $scan.Directory 'diagnostics.json') -Raw | ConvertFrom-Json
if ($scanReport.schemaVersion -ne 1 -or $scanReport.toolVersion -ne '5.0.0-preview.4') {
    throw 'Scan report schema mismatch.'
}
foreach ($section in 'Windows','CPU','RAM','TopMemory','TopCPU','GPU','Volumes','PhysicalDisks','Startup') {
    $result = $scanReport.sections.$section
    if ($result.status -notin 'ok','unavailable') {
        throw "Unexpected diagnostic status for $section."
    }
    "$section = $($result.status)"
}
if (-not (Test-Path -LiteralPath (Join-Path $scan.Directory 'diagnostics.html') -PathType Leaf)) {
    throw 'Missing HTML report.'
}
$preview = & $entry -Action PreviewCleanup -ReportRoot $ReportRoot
$optimization = & $entry -Action Optimize -WhatIf -ReportRoot $ReportRoot
if (-not (Test-Path -LiteralPath (Join-Path $optimization.Directory 'diagnostics.html') -PathType Leaf)) {
    throw 'Optimize WhatIf did not produce the diagnostic report.'
}
$cleanupSimulation = & $entry -Action Cleanup -WhatIf
if ($null -ne $cleanupSimulation) {
    throw 'Cleanup WhatIf unexpectedly returned a result.'
}
$events = @(Get-Content -LiteralPath (Join-Path $preview.Directory 'events.jsonl') |
    ForEach-Object { ConvertFrom-Json -InputObject $_ })
if ($events.event -notcontains 'cleanup_preview' -or $events.event -contains 'cleanup_file_started') {
    throw 'Cleanup preview unexpectedly initiated a file operation.'
}
$repairSimulation = & $entry -Action Repair -WhatIf -ReportRoot $ReportRoot
if ($null -ne $repairSimulation) {
    throw 'Repair WhatIf unexpectedly returned a repair result.'
}
'Scan, reports, cleanup preview, cleanup WhatIf, and repair WhatIf completed.'
