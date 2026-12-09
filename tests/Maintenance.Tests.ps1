Import-Module (Join-Path $PSScriptRoot '../src/StarkOptimizer.psm1') -Force

Describe 'Read-only maintenance inventory' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            Mock Invoke-StarkInventoryCommand { @{ Status = 'ok'; ExitCode = 0; Lines = @('sample') } }
            Mock Get-Command { [pscustomobject]@{ Source = 'winget.exe' } } -ParameterFilter { $Name -eq 'winget.exe' }
        }

        It 'only reads power plans by default' {
            $result = Get-StarkMaintenanceInventory
            $result.appUpdates.Status | Should -Be 'skipped'
            Should -Invoke Invoke-StarkInventoryCommand -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq '/getactivescheme' }
            Should -Invoke Invoke-StarkInventoryCommand -Times 1 -Exactly -ParameterFilter { $Arguments[0] -eq '/list' }
            Should -Invoke Get-Command -Times 0 -Exactly -ParameterFilter { $Name -eq 'winget.exe' }
        }

        It 'asks WinGet for the update list without selecting any package' {
            $result = Get-StarkMaintenanceInventory -IncludeAppUpdates
            $result.appUpdates.Status | Should -Be 'ok'
            Should -Invoke Invoke-StarkInventoryCommand -Times 1 -Exactly -ParameterFilter {
                $Path -eq 'winget.exe' -and ($Arguments -join ' ') -eq 'upgrade --disable-interactivity'
            }
        }
    }
}

Describe 'Approved maintenance actions' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            $script:oldPlan = [guid]'381b4222-f694-41f0-9685-ff5bb260df2e'
            $script:newPlan = [guid]'a1841308-3541-4fab-bc81-f71556f20b4a'
            $script:observedPlan = $script:oldPlan
            Mock Get-Command { [pscustomobject]@{ Source = 'winget.exe' } } -ParameterFilter { $Name -eq 'winget.exe' }
            Mock New-StarkRun { @{ Directory = 'test report folder' } }
            Mock Write-StarkEvent {}
            Mock Get-StarkMaintenanceInventory {
                @{
                    activePowerPlan = @{ Status = 'ok'; Lines = @("$script:oldPlan") }
                    powerPlans = @{ Status = 'ok'; Lines = @("$script:oldPlan","$script:newPlan") }
                }
            }
            Mock Invoke-StarkInventoryCommand { @{ Status = 'ok'; Lines = @("$script:observedPlan") } }
            Mock Invoke-StarkMaintenanceNative {
                if ($Arguments[0] -eq '/setactive') { $script:observedPlan = [guid]$Arguments[1] }
                0
            }
        }

        It 'does not prompt or execute an app update under WhatIf' {
            Mock Read-Host { throw 'WhatIf must not prompt.' }
            Invoke-StarkPackageAction -Operation upgrade -PackageId '7zip.7zip' -WhatIf
            Should -Invoke Invoke-StarkMaintenanceNative -Times 0 -Exactly
            Should -Invoke New-StarkRun -Times 0 -Exactly
        }

        It 'does not run an installer if the user declines' {
            Mock Read-Host { 'No' }
            Invoke-StarkPackageAction -Operation install -PackageId '7zip.7zip' -Confirm:$false
            Should -Invoke Invoke-StarkMaintenanceNative -Times 0 -Exactly
        }

        It 'uses one exact package and the official WinGet source when approved' {
            Mock Read-Host { 'APP' }
            $null = Invoke-StarkPackageAction -Operation upgrade -PackageId '7zip.7zip' -Confirm:$false
            Should -Invoke Invoke-StarkMaintenanceNative -Times 1 -Exactly -ParameterFilter {
                $Path -eq 'winget.exe' -and
                ($Arguments -join ' ') -eq 'upgrade --id 7zip.7zip --exact --source winget --interactive'
            }
        }

        It 'rejects a package ID containing additional command options' {
            { Invoke-StarkPackageAction -Operation upgrade -PackageId '7zip.7zip --all' -WhatIf } | Should -Throw
            Should -Invoke Invoke-StarkMaintenanceNative -Times 0 -Exactly
        }

        It 'records the prior plan, applies one selected plan, and verifies the result' {
            Mock Read-Host { 'POWER' }
            $null = Set-StarkPowerPlan -PlanId $script:newPlan -Confirm:$false
            Should -Invoke Write-StarkEvent -Times 1 -Exactly -ParameterFilter {
                $EventName -eq 'power_plan_requested' -and $Data.previous -eq $script:oldPlan.ToString()
            }
            Should -Invoke Invoke-StarkMaintenanceNative -Times 1 -Exactly -ParameterFilter {
                $Arguments[0] -eq '/setactive' -and $Arguments[1] -eq $script:newPlan.ToString()
            }
            Should -Invoke Write-StarkEvent -Times 1 -Exactly -ParameterFilter {
                $EventName -eq 'power_plan_finished' -and $Data.verified
            }
        }

        It 'refuses a power plan if another plan became active after confirmation' {
            Mock Read-Host { 'POWER' }
            $script:observedPlan = $script:newPlan
            { Set-StarkPowerPlan -PlanId $script:newPlan -Confirm:$false } |
                Should -Throw '*active plan changed*'
            Should -Invoke Invoke-StarkMaintenanceNative -Times 0 -Exactly
        }

        It 'refuses a plan not present on the host' {
            Mock Read-Host { throw 'An unknown plan must not prompt.' }
            { Set-StarkPowerPlan -PlanId ([guid]::NewGuid()) -Confirm:$false } |
                Should -Throw '*Could not verify*'
            Should -Invoke Invoke-StarkMaintenanceNative -Times 0 -Exactly
        }
    }
}

Describe 'Cleanup space measurement' {
    InModuleScope StarkOptimizer {
        It 'records a signed change for drives present in both snapshots' {
            $before = @(@{ Drive = 'C:\'; FreeBytes = 20 }, @{ Drive = 'D:\'; FreeBytes = 50 })
            $after = @(@{ Drive = 'C:\'; FreeBytes = 14 }, @{ Drive = 'E:\'; FreeBytes = 90 })
            $change = @(Measure-StarkDiskChange -Before $before -After $after)
            $change.Count | Should -Be 1
            $change[0].ChangeBytes | Should -Be -6
        }

        It 'records the follow-up measurement only when explicitly requested' {
            Mock Start-Process {}
            Mock Get-StarkDiskSnapshot { @{ Drive = 'C:\'; FreeBytes = 25 } }
            Mock Write-StarkEvent {}
            Mock Read-Host { 'Yes' } -ParameterFilter { $Prompt -like 'Open*' }
            Mock Read-Host { 'MEASURE' } -ParameterFilter { $Prompt -like 'After*' }
            Open-StarkCleanup -Run @{ Id = 'sample' } -Confirm:$false
            Should -Invoke Start-Process -Times 1 -Exactly
            Should -Invoke Get-StarkDiskSnapshot -Times 2 -Exactly
            Should -Invoke Write-StarkEvent -Times 1 -Exactly -ParameterFilter {
                $EventName -eq 'cleanup_storage_observed' -and @($Data.volumes).Count -eq 1
            }
        }
    }
}

Describe 'Component-store operations' {
    InModuleScope StarkOptimizer {
        BeforeEach {
            Mock Test-StarkInteractiveAdministrator { $true }
            Mock New-StarkRun { @{ Directory = 'test report folder' } }
            Mock Get-Content { 'Sample DISM analysis' }
            Mock Invoke-StarkRepairCommand { 0 }
        }

        It 'runs analysis without cleaning by default' {
            $null = Invoke-StarkComponentStore -Confirm:$false
            Should -Invoke Invoke-StarkRepairCommand -Times 1 -Exactly -ParameterFilter {
                ($Arguments -join ' ') -eq '/Online /Cleanup-Image /AnalyzeComponentStore'
            }
            Should -Invoke Invoke-StarkRepairCommand -Times 0 -Exactly -ParameterFilter {
                $Arguments -contains '/StartComponentCleanup'
            }
        }

        It 'never proceeds to cleanup after an unsuccessful analysis' {
            Mock Invoke-StarkRepairCommand { 50 } -ParameterFilter { $Arguments -contains '/AnalyzeComponentStore' }
            { Invoke-StarkComponentStore -ApplyComponentCleanup -Confirm:$false } |
                Should -Throw '*analysis failed*'
            Should -Invoke Invoke-StarkRepairCommand -Times 0 -Exactly -ParameterFilter {
                $Arguments -contains '/StartComponentCleanup'
            }
        }

        It 'only uses the supported cleanup command after a separate approval' {
            Mock Read-Host { 'COMPONENT' }
            $null = Invoke-StarkComponentStore -ApplyComponentCleanup -Confirm:$false
            Should -Invoke Get-Content -Times 1 -Exactly
            Should -Invoke Invoke-StarkRepairCommand -Times 1 -Exactly -ParameterFilter {
                ($Arguments -join ' ') -eq '/Online /Cleanup-Image /StartComponentCleanup'
            }
            Should -Invoke Invoke-StarkRepairCommand -Times 0 -Exactly -ParameterFilter { $Arguments -contains '/ResetBase' }
        }
    }
}

Describe 'Benchmark comparison' {
    BeforeEach {
        $script:benchmarkBefore = @{ benchmarkId = 'same'; hostName = 'fixture'; shellVersion = '7'; osBuild = '1'; medianMs = 1000 }
        $script:benchmarkAfter = $script:benchmarkBefore.Clone()
    }

    It 'reports the percentage of time saved for the same workload' {
        $script:benchmarkAfter.medianMs = 800
        (Compare-StarkWorkload -Before $script:benchmarkBefore -After $script:benchmarkAfter).timeReductionPercent | Should -Be 20
    }

    It 'reports a slower repeat without claiming improvement' {
        $script:benchmarkAfter.medianMs = 1200
        (Compare-StarkWorkload -Before $script:benchmarkBefore -After $script:benchmarkAfter).timeReductionPercent | Should -Be -20
    }

    It 'rejects incompatible reports and invalid timings' {
        $script:benchmarkAfter.hostName = 'another PC'
        { Compare-StarkWorkload -Before $script:benchmarkBefore -After $script:benchmarkAfter } | Should -Throw '*same laptop*'
        $script:benchmarkAfter.hostName = $script:benchmarkBefore.hostName
        $script:benchmarkAfter.medianMs = 0
        { Compare-StarkWorkload -Before $script:benchmarkBefore -After $script:benchmarkAfter } | Should -Throw '*positive finite*'
    }
}
