Import-Module (Join-Path $PSScriptRoot '../src/StarkOptimizer.psm1') -Force

Describe 'Cleanup safeguards' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            $script:fixture = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
            [void][IO.Directory]::CreateDirectory($fixture)
            $file = Join-Path $fixture '[old].tmp'
            [IO.File]::WriteAllText($file, 'test')
            [IO.File]::SetLastWriteTimeUtc($file, [datetime]::UtcNow.AddDays(-9))
            Mock Get-StarkCleanupRoot { $script:fixture }
        }

        It 'only previews old ordinary immediate temp files' {
            [IO.File]::WriteAllText((Join-Path $fixture 'new.tmp'), 'test')
            $personal = Join-Path $fixture 'old.txt'
            [IO.File]::WriteAllText($personal, 'test')
            [IO.File]::SetLastWriteTimeUtc($personal, [datetime]::UtcNow.AddDays(-9))
            $nested = Join-Path $fixture 'nested'
            [void][IO.Directory]::CreateDirectory($nested)
            $nestedFile = Join-Path $nested 'nested.tmp'
            [IO.File]::WriteAllText($nestedFile, 'test')
            [IO.File]::SetLastWriteTimeUtc($nestedFile, [datetime]::UtcNow.AddDays(-9))
            $plan = Get-StarkCleanupPlan
            $plan.Files.Count | Should -Be 1
            $plan.Files[0].Name | Should -Be '[old].tmp'
            [IO.File]::Exists($file) | Should -BeTrue
        }
    }

    It 'exposes no module cleanup writer' {
        (Get-Module StarkOptimizer).ExportedCommands.ContainsKey('Invoke-StarkCleanup') | Should -BeFalse
    }
}


Describe 'Windows cleanup review' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            Mock Start-Process {}
        }

        It 'does not prompt or open Settings under WhatIf' {
            Mock Read-Host { throw 'WhatIf must not prompt.' }
            Open-StarkCleanup -WhatIf
            Should -Invoke Read-Host -Times 0 -Exactly
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'keeps Settings closed when confirmation is declined' {
            Mock Read-Host { 'No' }
            Open-StarkCleanup -Confirm:$false
            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It 'opens only Cleanup recommendations after explicit approval' {
            Mock Read-Host { 'Yes' }
            Open-StarkCleanup -Confirm:$false
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq 'ms-settings:storagerecommendations'
            }
        }
    }
}
Describe 'Public repair and report guards' {
    InModuleScope StarkOptimizer {
        It 'does not dispatch on WhatIf' {
            Mock Invoke-StarkApprovedRepair {}
            Invoke-StarkRepair -WhatIf
            Should -Invoke Invoke-StarkApprovedRepair -Times 0 -Exactly
        }

        It 'requires the typed approval in the exported repair command' {
            Mock Test-StarkInteractiveAdministrator { $true }
            Mock Read-Host { 'No' }
            Mock New-StarkRun {}
            Mock Invoke-StarkApprovedRepair {}
            Invoke-StarkRepair -Confirm:$false
            Should -Invoke Read-Host -Times 1 -Exactly
            Should -Invoke New-StarkRun -Times 0 -Exactly
            Should -Invoke Invoke-StarkApprovedRepair -Times 0 -Exactly
        }

        It 'dispatches only after the exported repair command receives approval' {
            Mock Test-StarkInteractiveAdministrator { $true }
            Mock Read-Host { 'REPAIR' }
            Mock New-StarkRun { @{ Action = 'Repair' } }
            Mock Invoke-StarkApprovedRepair {}
            Invoke-StarkRepair -Confirm:$false
            Should -Invoke Invoke-StarkApprovedRepair -Times 1 -Exactly
        }

        It 'rejects a junction in the report path' {
            $target = Join-Path $TestDrive 'junction-target'
            $link = Join-Path $TestDrive 'junction-link'
            [void][IO.Directory]::CreateDirectory($target)
            try {
                $null = New-Item -ItemType Junction -Path $link -Target $target -ErrorAction Stop
            } catch [ComponentModel.Win32Exception] {
                if ($_.Exception.NativeErrorCode -ne 5) { throw }
                Set-ItResult -Skipped -Because 'Windows denied creation of the junction test fixture.'
                return
            } catch [UnauthorizedAccessException] {
                Set-ItResult -Skipped -Because 'Windows denied creation of the junction test fixture.'
                return
            }
            try {
                { Assert-StarkLocalReportPath -Path (Join-Path $link 'child') -AllowMissing } |
                    Should -Throw '*includes a link*'
            } finally {
                [IO.Directory]::Delete($link)
            }
        }

        It 'rejects a custom destination for repair' {
            Mock Invoke-StarkApprovedRepair {}
            { Invoke-StarkRepair -ReportRoot $TestDrive -Confirm:$false } | Should -Throw '*Local AppData*'
            Should -Invoke Invoke-StarkApprovedRepair -Times 0 -Exactly
        }

        It 'rejects UNC report destinations without opening them' {
            { Assert-StarkLocalReportPath -Path '\\example.invalid\test' -AllowMissing } | Should -Throw '*fixed local*'
        }

        It 'rejects a file in the report directory path' {
            $file = Join-Path $TestDrive 'ordinary.txt'
            [IO.File]::WriteAllText($file, 'test')
            { Assert-StarkLocalReportPath -Path (Join-Path $file 'child') -AllowMissing } |
                Should -Throw '*non-directory*'
        }
    }
}

Describe 'Repair sequencing' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            Mock Get-StarkDiagnostic { @{} }
            Mock Save-StarkReport {}
            Mock Write-StarkEvent {}
        }

        It 'does not launch SFC after nonzero DISM' {
            Mock Invoke-StarkRepairCommand { 5 }
            $result = Invoke-StarkApprovedRepair -Run @{ Directory = $TestDrive }
            $result.DismExitCode | Should -Be 5
            Assert-MockCalled Invoke-StarkRepairCommand -Times 0 -Exactly -ParameterFilter { $Tool -eq 'SFC' }
        }

        It 'runs SFC after successful DISM and keeps both exit codes' {
            Mock Invoke-StarkRepairCommand { 0 } -ParameterFilter { $Tool -eq 'DISM' }
            Mock Invoke-StarkRepairCommand { 3 } -ParameterFilter { $Tool -eq 'SFC' }
            $result = Invoke-StarkApprovedRepair -Run @{ Directory = $TestDrive }
            $result.DismExitCode | Should -Be 0
            $result.SfcExitCode | Should -Be 3
        }
    }
}

Describe 'Report serialization' {
    It 'writes valid JSON and JSON lines and escapes HTML content' {
        $run = New-StarkRun -Action Scan -ReportRoot $TestDrive
        (Get-Acl -LiteralPath $run.Directory).AreAccessRulesProtected | Should -BeTrue
        Save-StarkReport -Run $run -Report @{ sample = '<script>alert(1)</script>' }
        $json = Get-Content -LiteralPath (Join-Path $run.Directory 'diagnostics.json') -Raw | ConvertFrom-Json
        $json.sample | Should -Be '<script>alert(1)</script>'
        $html = Get-Content -LiteralPath (Join-Path $run.Directory 'diagnostics.html') -Raw
        $html.Contains('&lt;script&gt;') | Should -Be $true
        $html.Contains('<script>') | Should -Be $false
        $events = @(Get-Content -LiteralPath (Join-Path $run.Directory 'events.jsonl') |
            ForEach-Object { ConvertFrom-Json -InputObject $_ })
        $events.Count | Should -Be 3
        $events[1].event | Should -Be 'report_write_started'
        $events[2].event | Should -Be 'report_saved'
        $events[2].data.name | Should -Be 'diagnostics'
        { Save-StarkReport -Run $run -Report @{ sample = 'replacement' } } | Should -Throw
        $original = Get-Content -LiteralPath (Join-Path $run.Directory 'diagnostics.json') -Raw | ConvertFrom-Json
        $original.sample | Should -Be '<script>alert(1)</script>'
        $lastEvent = Get-Content -LiteralPath (Join-Path $run.Directory 'events.jsonl') -Tail 1 | ConvertFrom-Json
        $lastEvent.event | Should -Be 'report_write_started'
    }
}
