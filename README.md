# STARK BRO PC OPTIMIZER v5.0 Preview 5

**[Copy and run / কপি করে চালান](COPY-AND-RUN.md)** — PowerShell-এ কোড পেস্ট করে পুরোনো Temp ফাইল দেখুন, বাছাই করুন এবং ক্লিনআপের আগে-পরে ফল দেখুন।

## Quick start / দ্রুত শুরু

**English** • Start with Scan for a local HTML/JSON report. FullCheckup adds duplicate-file review. Cleanup opens Windows Settings so you can choose what to remove.

**বাংলা** • প্রথমে Scan চালিয়ে পিসির রিপোর্ট দেখুন। FullCheckup একই কনটেন্টের ফাইল খুঁজে দেয়। Cleanup অনুমতি নিয়ে Windows Settings খুলবে, সেখানে আপনিই কী পরিষ্কার করবেন বাছবেন।

1. [Download Preview 5 for Windows 11](https://github.com/tonystarkbro/stark-bro-pc-optimizer/releases/download/v5.0.0-preview.5/stark-bro-pc-optimizer-v5.0.0-preview.5.zip). ZIP-এ **Extract All** চাপুন।
2. Open the extracted folder containing `StarkOptimizer.ps1` and `src`. File Explorer-এর ঠিকানার বারে `powershell.exe` লিখে Enter চাপুন।
3. Copy and run the first command below. পরে আবার ব্যবহার করতে একই ফোল্ডার থেকেই PowerShell খুলুন। একই ZIP আবার ডাউনলোড করতে হবে না।

```powershell
.\StarkOptimizer.ps1 -Action Scan
```

To review cleanup options / ক্লিনআপের তালিকা খুলতে:

```powershell
.\StarkOptimizer.ps1 -Action Cleanup
```

**Compatibility / সামঞ্জস্য** • Published Preview 5 targets Windows 11. Windows 10 compatibility is under test. প্রকাশিত ZIP-টি Windows 11-এর প্রিভিউ। Windows 10-এর পরীক্ষা চলছে।


[Download Preview 5 and see the release notes](https://github.com/tonystarkbro/stark-bro-pc-optimizer/releases/tag/v5.0.0-preview.5).

Scan Windows 11, review duplicate files, and decide whether to open Windows cleanup. Start in an extracted folder using PowerShell 5.1 or 7.

```powershell
.\StarkOptimizer.ps1 -Action FullCheckup
```

FullCheckup discovers fixed local drives automatically and compares matches across them. The report lists CPU, RAM, GPU, storage and startup information, plus a count of eligible per-user temporary files. Duplicate matches are grouped by size and SHA-256. All copies start as kept. Enter comma-separated numbers to mark copies for removal review. The report records both kept and shortlisted files. Each group must keep at least one entry unselected. The duplicate shortlist is saved for review. The default run leaves the files in place.

The scan skips Windows and application directories, linked folders, offline items and protected attributes. Inaccessible and in-use files are skipped. The scanner also skips recognized VirtualBox and Download Organizer workspaces, virtual disks, and system executable files. A recognized workspace can be identified by its VM configuration or Organizer state files. Applications with custom folders may leave no such marker. Git checkouts and worktrees are skipped. To keep another existing folder and its descendants out of duplicate scanning, pass ProtectFolder:

~~~powershell
.\StarkOptimizer.ps1 -Action FullCheckup -ProtectFolder 'D:\My VM Files','D:\My Organizer Inbox'
~~~

ProtectFolder applies to the duplicate scanner. Review categories separately in Windows Cleanup recommendations. The Windows cleanup screen decides which files it shows and removes. The default limits are 250,000 entries and 100 GiB of candidate data to hash. If a limit is hit, the report marks the list as partial. Use DuplicateMaxEntries or DuplicateMaxHashGiB to raise a limit. Archive or backup copies can have identical contents and still deserve to be kept. The report uses file sizes and does not estimate space recovery from hard links.

## How it works

The main path runs with standard user permissions. Benchmark runs are optional and should use the same laptop, PowerShell version, power setting, and similar background workload.

```mermaid
flowchart TD
    Start["Open STARK BRO PC Optimizer"] --> Mode{"Choose a mode"}
    Mode -->|Benchmark| Before["Save baseline timing"]
    Before --> Full
    Mode -->|FullCheckup| Full["Read Windows diagnostics and Temp totals"]
    Mode -->|Scan only| Scan["Read diagnostics"] --> Report
    Full --> Review["Find matching file contents on fixed drives"]
    Review --> Protect["Skip protected, linked and in-use files"]
    Protect --> Pick["Show duplicate groups and suggest a copy to keep"]
    Pick --> Report["Save local HTML and JSON reports"]
    Report --> Scope{"FullCheckup mode?"}
    Scope -->|No| Done["Finish"]
    Scope -->|Yes| Choice{"Remove selected duplicates?"}
    Choice -->|Review only| Approval{"Open Windows Cleanup?"}
    Choice -->|Recycle and Yes| Recycle["Recheck copies and send selected files to Recycle Bin"]
    Choice -->|Permanent and DELETE| Permanent["Recheck copies and permanently delete selected files"]
    Recycle --> Approval
    Permanent --> Approval
    Approval -->|No or Enter| Done
    Approval -->|Yes| Windows["Choose categories and confirm in Windows Settings"]
    Windows --> Measure["Optionally measure the change in free disk space"]
    Measure --> Done
    Done -. "If you saved a baseline" .-> After["Run the same benchmark again and compare both reports"]
```

The duplicate shortlist is saved for review. To remove selected copies, specify the folder and choose one of the following commands:

~~~powershell
.\StarkOptimizer.ps1 -Action FullCheckup -DuplicateRoot 'C:\Path\To\Review' -DuplicateRemoval Recycle
.\StarkOptimizer.ps1 -Action FullCheckup -DuplicateRoot 'C:\Path\To\Review' -DuplicateRemoval Permanent
~~~

Review the exact paths. Enter **Yes** for Recycle or **DELETE** for Permanent. Enter **No** or leave the answer blank to cancel. Recycle mode requires a Windows Explorer desktop session and PowerShell running in STA. If necessary, reopen PowerShell with `pwsh -STA` or `powershell.exe -STA`. Windows must confirm each recycled item before the script records success. To recover a recycled file, open the Windows Recycle Bin and choose **Restore**. Permanent mode bypasses the Recycle Bin. The report records the shortlist and the event log tracks the chosen operation.

## Cleanup and reports

After saving the HTML and JSON reports, the tool asks whether to open Windows Cleanup recommendations. Enter **Yes** to open it or **No** to stop. In Windows, select the Temporary files categories you intend to clean and confirm with **Clean up**. Keep Downloads, Recycle Bin and Previous Windows installation unchecked if you intend to retain them. Windows controls the options and deletion. [Microsoft cleanup guide](https://support.microsoft.com/en-us/windows/experience/storage-filemanagement/free-up-drive-space-in-windows)

To limit a preview to one folder, use DuplicateRoot. This example avoids prompts and the cleanup launch:

```powershell
.\StarkOptimizer.ps1 -Action FullCheckup -DuplicateRoot 'C:\Path\To\TestFiles' -WhatIf
```

Reports and logs are stored locally under `%LOCALAPPDATA%\StarkBroOptimizer\Runs` by default. They can include private file paths and process names. `Scan` runs diagnostics only. `PreviewCleanup` lists eligible per-user temporary files. `Repair` remains a separate administrator action with typed approval.

[Operations guide](docs/OPERATIONS.md) · [Verification](docs/VERIFICATION.md) · [Changelog](CHANGELOG.md)

## Development build maintenance inventory

Run StarkOptimizer.ps1 with -Action Maintenance to add the active and available Windows power plans to the local report. Add -IncludeAppUpdates if you want to query WinGet for available upgrades. WinGet may contact its configured sources to list them. This path does not install updates or change power plans. WhatIf suppresses the WinGet query.

## Optional maintenance actions

| Action | Behavior |
| --- | --- |
| AppInstall and AppUpdate | Use PackageId to select one exact WinGet package. The tool asks for APP and logs the exit code. |
| PowerPlan | Supply an existing GUID with PowerPlanId. The tool asks for POWER, records the previous GUID before applying, and checks the active plan afterwards. To go back, select the saved previous GUID using the same action. |
| ComponentStore | Native administrator PowerShell is required. The default action logs DISM analysis. ApplyComponentCleanup adds a separate COMPONENT prompt after successful analysis. It never uses ResetBase. |
| Optimize and FullCheckup | After opening Windows Cleanup, MEASURE records the observed change in available disk space in events.jsonl. Other applications can affect the measurements. |

JSON and HTML reports are created once per name in each run directory. For Repair, `before-repair.json` and `before-repair.html` preserve the baseline. The final diagnostics pair includes the before and after results. In `events.jsonl`, a `report_write_started` event without a subsequent `report_saved` event for that name indicates an incomplete write.
| Dashboard | Run Show-StarkDashboard.ps1 in Windows PowerShell with STA. Its buttons start PowerShell with the selected workflow. Approval remains in the engine. |

Use WhatIf when reviewing an action with side effects. These development additions still require live acceptance tests on a designated Windows 11 machine. Scheduled power switching and broad app removal are outside this preview.

## Compare before and after

Run the benchmark before and after maintenance using the same PowerShell version, power setting, and similar background workload:

~~~powershell
.\StarkOptimizer.ps1 -Action Benchmark
.\StarkOptimizer.ps1 -Action CompareBenchmark -BaselineReport 'C:\Path\To\Before\diagnostics.json' -FollowupReport 'C:\Path\To\After\diagnostics.json'
~~~

The benchmark reports the median of five runs of a fixed in-memory SHA-256 workload. A positive time reduction means that workload finished sooner. It does not measure overall laptop, gaming, or disk performance. Benchmark reports identify the local machine and are stored locally.

Duplicate groups suggest keeping the oldest last-modified copy, using the path as a tie-breaker. This is a review hint. A timestamp does not establish which copy is original or important. All files remain kept unless explicitly shortlisted. Shortlisting still does not remove anything.

Before saving a shortlist, FullCheckup checks the selected copies and one remaining copy per group against their scan fingerprints. If a checked file changed, became unavailable, or is now in a protected workspace, rerun the scan. Partial scans can show matches and require a completed scan for shortlisting. The local report includes the fingerprints.
