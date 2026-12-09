#Requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or
    [Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    throw 'Open this dashboard in Windows PowerShell with STA enabled.'
}

Add-Type -AssemblyName PresentationFramework
$entry = Join-Path $PSScriptRoot 'StarkOptimizer.ps1'
$shell = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
$layout = Join-Path $PSScriptRoot 'src/Dashboard.xaml'
$reader = [Xml.XmlReader]::Create($layout, [Xml.XmlReaderSettings]::new())
try {
    $window = [Windows.Markup.XamlReader]::Load($reader)
} finally {
    $reader.Dispose()
}
$status = $window.FindName('StatusText')
$actions = @{
    ScanButton = 'Scan'
    CheckupButton = 'FullCheckup'
    MaintenanceButton = 'Maintenance'
    CleanupButton = 'Cleanup'
}
foreach ($name in $actions.Keys) {
    $button = $window.FindName($name)
    $button.Tag = $actions[$name]
    $button.Add_Click({
        param($clickedButton)
        try {
            Start-Process -FilePath $shell -ArgumentList @(
                '-NoProfile', '-NoExit', '-File', ('"{0}"' -f $entry), '-Action', [string]$clickedButton.Tag
            ) -WindowStyle Normal -ErrorAction Stop
            $status.Text = "$($clickedButton.Content) opened in PowerShell."
        } catch {
            $status.Text = "Could not open PowerShell. $($_.Exception.Message)"
        }
    })
}
[void]$window.ShowDialog()
