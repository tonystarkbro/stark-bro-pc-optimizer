# V5.0 preview verification

- Pester 5.7.1 passed 25 tests. The junction fixture was skipped because Windows denied creating the test link.
- FullCheckup WhatIf completed using two synthetic matching files. The JSON report showed one duplicate group and an empty shortlist, and both files recorded as kept. An automatic discovery test used two synthetic roots and confirmed cross-root grouping. The run did not launch Windows Settings.
- Duplicate tests cover same-content files with different extensions, same-size nonmatches, empty selection, keeping one copy, invalid selection, scan limits, and drive-root rejection.
- Settings confirmation tests use a mock. Neither Windows cleanup nor live DISM/SFC ran. Duplicate deletion and restoration are pending implementation and acceptance testing.
- Hardware collection inherits the restrictions and coverage limits of the earlier preview. No speed or reclaimed-space claims were measured.

Three protection tests cover Windows folders and binaries, a custom VirtualBox workspace, a custom Download Organizer library, and a file held open in Windows. These are fixture tests. No personal data or active VM was used.

Preview 4: protected-folder and Git checkout tests passed. FullCheckup -WhatIf produced an HTML/JSON report while excluding the provided protected fixture. All ten PowerShell files parsed in Windows PowerShell 5.1. PSScriptAnalyzer reported zero diagnostics. This run made no personal file changes.
