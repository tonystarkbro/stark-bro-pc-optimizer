#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$session = (Get-Process -Id $PID).SessionId
if (-not @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $session).Count) {
    throw 'Open PowerShell from the Explorer desktop to run this test.'
}
if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    throw 'Start PowerShell using pwsh -STA or powershell.exe -STA.'
}

$id = [guid]::NewGuid().ToString('N')
$root = Join-Path ([Environment]::GetFolderPath('MyDocuments')) "StarkRecycleTest-$id"
$fixtures = Join-Path $root 'fixtures'
[void][IO.Directory]::CreateDirectory($fixtures)
$name = "StarkRecycleTest-$id.txt"
$target = Join-Path $fixtures $name
$keeper = Join-Path $fixtures 'keeper.txt'
$sample = "Synthetic duplicate test $id"
[IO.File]::WriteAllText($keeper, $sample)
[IO.File]::Copy($keeper, $target)

Import-Module (Join-Path $PSScriptRoot '../src/StarkOptimizer.psm1') -Force
$plan = Get-StarkDuplicatePlan -Root $fixtures
$selected = @($plan.Rows | Where-Object Path -eq $target)
if ($plan.GroupCount -ne 1 -or $plan.Rows.Count -ne 2 -or $selected.Count -ne 1) {
    throw "Unexpected duplicate plan. Fixtures: $fixtures"
}
$run = New-StarkRun -Action 'RecycleAcceptance' -ReportRoot (Join-Path $root 'reports') -Confirm:$false
Invoke-StarkDuplicateRemoval -Run $run -Plan $plan -Mode Recycle -InputText ([string]$selected[0].Id) -Confirm:$false

$shell = New-Object -ComObject Shell.Application
$bin = $shell.NameSpace(10)
$entries = @($bin.Items() | Where-Object {
    $_.ExtendedProperty('System.FileName') -eq $name -or
    $_.Name -in $name, [IO.Path]::GetFileNameWithoutExtension($name)
})
if ($entries.Count -ne 1 -or [IO.File]::Exists($target) -or [IO.File]::ReadAllText($keeper) -cne $sample) {
    throw "Recycle acceptance failed or was cancelled. Fixtures: $fixtures"
}
Write-Output "PASS: $name is in the Windows Recycle Bin and keeper.txt is unchanged."
