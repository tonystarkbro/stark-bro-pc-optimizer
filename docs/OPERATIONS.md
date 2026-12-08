# Operations guide

## Interpret the scan

CPU load is a point-in-time Windows estimate. Top CPU processes are ranked by accumulated CPU seconds. Top memory rows show process working sets, which can include shared pages. GPU inventory exposes Windows-reported status and driver versions. Storage lists fixed logical volumes and physical disk status as exposed by the Windows Storage provider. Startup includes entries visible to Win32_StartupCommand, with command lines and account fields omitted. Each provider has an independent status. An empty successful result reflects the items returned by that provider. An unavailable status means the query failed or was blocked.

## Review cleanup

Preview uses the v1.0 seven-day age cutoff and checks the top level of the verified per-user Temp directory. It lists ordinary .tmp and .temp candidates. The Cleanup action refuses file removal. Live cleanup stays disabled until file identity is bound to the operation and recycle failures leave the original intact.

## Review Windows repair

DISM and SFC are the only repair commands. They can replace Windows servicing components and protected system files. The exported repair command checks the session and requests typed approval. It writes its output to a private per-run directory under Local AppData. Run it during a maintenance window. The tool does not schedule a restart, modify drivers or registry settings directly, or manage startup entries. Compare the before and after diagnostics and inspect the localized DISM and SFC output. An exit code and a changed report alone do not establish that the original problem has been resolved.

## Reproduce verification

From the repository root, run these with a writable local folder for diagnostic output. Pester 5 and PSScriptAnalyzer are development dependencies. The runtime has no third-party PowerShell module dependency.

```powershell
.\tests\Smoke.ps1 -ReportRoot C:\Path\To\LocalTestReports
Invoke-Pester -Path .\tests -Output Detailed
Invoke-ScriptAnalyzer -Path . -Recurse
```

Live acceptance testing uses a disposable, interactive Windows 11 VM. Verify the preview with synthetic old Temp files. Before enabling a future cleanup implementation, test cancellation, approval, file substitution, recycling and restoration, and verify that recent files, subfolders, and links stay untouched. Test repair cancellation and approval separately. Review the exit codes, transcripts, and before/after reports.

