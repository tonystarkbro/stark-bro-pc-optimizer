# V5.0 preview verification

- Pester 5.7.1 passed 25 tests. The junction fixture was skipped because Windows denied creating the test link.
- FullCheckup WhatIf completed using two synthetic matching files. The JSON report showed one duplicate group and an empty shortlist, and both files recorded as kept. An automatic discovery test used two synthetic roots and confirmed cross-root grouping. The run did not launch Windows Settings.
- Duplicate tests cover same-content files with different extensions, same-size nonmatches, empty selection, keeping one copy, invalid selection, scan limits, and drive-root rejection.
- Settings confirmation tests use a mock. Neither Windows cleanup nor live DISM/SFC ran. Duplicate deletion and restoration are pending implementation and acceptance testing.
- Hardware collection inherits the restrictions and coverage limits of the earlier preview. No speed or reclaimed-space claims were measured.

Three protection tests cover Windows folders and binaries, a custom VirtualBox workspace, a custom Download Organizer library, and a file held open in Windows. These are fixture tests. No personal data or active VM was used.

Preview 4: protected-folder and Git checkout tests passed. FullCheckup -WhatIf produced an HTML/JSON report while excluding the provided protected fixture. All ten PowerShell files parsed in Windows PowerShell 5.1. PSScriptAnalyzer reported zero diagnostics. This run made no personal file changes.

## Development build after Preview 4

Pester passed 27 tests, with one Windows junction fixture skipped. PSScriptAnalyzer returned zero diagnostics. The Maintenance report read the host power profiles in a PowerShell 7 smoke run. The WinGet command and flags were tested with mocks. WhatIf skipped WinGet, and no application or power setting changes were applied.

## Development maintenance and dashboard

- Pester: 39 passed and one junction-fixture test skipped. Package execution, power changes, DISM cleanup and the Storage settings launch were mocked. Tests covered cancellation, preview, scoped package arguments, unknown and changed power plans, recording the prior plan, post-change verification, and failure of a DISM analysis before cleanup.
- All 13 scripts parsed on Windows PowerShell 5.1. The dashboard XAML loaded in STA and contained the expected controls. The dashboard was not shown or clicked during this test.
- The public AppInstall, AppUpdate, PowerPlan and ComponentStore commands accepted WhatIf without dispatching their operations. There was no live install, update, power change, component cleanup, or file deletion.
- Stable release remains pending. Duplicate removal and restoration, additional Settings and app management features, and a live Windows 11 acceptance run are still required.

## Development benchmark and duplicate suggestions

43 Pester tests passed, with one Windows junction fixture skipped. The benchmark comparison tests covered faster, slower, mismatched and invalid samples. A local benchmark captured a 290.245 ms median for the synthetic workload. Comparing the report with itself verified zero change. No post-cleanup improvement was measured. An additional duplicate test confirmed that the older copy is suggested while the default shortlist stays empty.

## Windows Recycle Bin acceptance

- On 2026-12-09, the project owner ran `tests/RecycleBin.Acceptance.ps1` through Windows PowerShell with `-STA` in an Explorer desktop session. The run returned PASS after finding the selected synthetic duplicate in the Windows Recycle Bin and verifying that `keeper.txt` retained its original contents.
- The automated suite passed 47 Pester tests, with one junction fixture skipped. The permanent removal test deleted only the selected synthetic duplicate, preserved its keeper, and checked cancellation and WhatIf. PSScriptAnalyzer returned zero findings.
- Actual Windows Storage cleanup, DISM/SFC, WinGet changes, and power-plan changes have yet to pass a live acceptance run.
