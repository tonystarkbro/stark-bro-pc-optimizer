# STARK BRO PC OPTIMIZER v5.0 Preview 4

Scan Windows 11, review duplicate files, and decide whether to open Windows cleanup. Start in an extracted folder using PowerShell 5.1 or 7.

```powershell
.\StarkOptimizer.ps1 -Action FullCheckup
```

FullCheckup discovers fixed local drives automatically and compares matches across them. The report lists CPU, RAM, GPU, storage and startup information, plus a count of eligible per-user temporary files. Duplicate matches are grouped by size and SHA-256. All copies start as kept. Enter comma-separated numbers to mark copies for removal review. The report records both kept and shortlisted files. Each group must keep at least one entry unselected. The duplicate shortlist is saved for review. This build does not move or delete duplicate files.

The scan skips Windows and application directories, linked folders, offline items and protected attributes. Inaccessible and in-use files are skipped. The scanner also skips recognized VirtualBox and Download Organizer workspaces, virtual disks, and system executable files. A recognized workspace can be identified by its VM configuration or Organizer state files. Applications with custom folders may leave no such marker. Git checkouts and worktrees are skipped. To keep another existing folder and its descendants out of duplicate scanning, pass ProtectFolder:

~~~powershell
.\StarkOptimizer.ps1 -Action FullCheckup -ProtectFolder 'D:\My VM Files','D:\My Organizer Inbox'
~~~

ProtectFolder applies to the duplicate scanner. Review categories separately in Windows Cleanup recommendations. The Windows cleanup screen decides which files it shows and removes. The default limits are 250,000 entries and 100 GiB of candidate data to hash. If a limit is hit, the report marks the list as partial. Use DuplicateMaxEntries or DuplicateMaxHashGiB to raise a limit. Archive or backup copies can have identical contents and still deserve to be kept. The report uses file sizes and does not estimate space recovery from hard links.

## Cleanup and reports

After saving the HTML and JSON reports, the tool asks whether to open Windows Cleanup recommendations. Enter **Yes** to open it or **No** to stop. In Windows, select the Temporary files categories you intend to clean and confirm with **Clean up**. Keep Downloads, Recycle Bin and Previous Windows installation unchecked if you intend to retain them. Windows controls the options and deletion. [Microsoft cleanup guide](https://support.microsoft.com/en-us/windows/experience/storage-filemanagement/free-up-drive-space-in-windows)

To limit a preview to one folder, use DuplicateRoot. This example avoids prompts and the cleanup launch:

```powershell
.\StarkOptimizer.ps1 -Action FullCheckup -DuplicateRoot 'C:\Path\To\TestFiles' -WhatIf
```

Reports and logs are stored locally under `%LOCALAPPDATA%\StarkBroOptimizer\Runs` by default. They can include private file paths and process names. `Scan` runs diagnostics only. `PreviewCleanup` lists eligible per-user temporary files. `Repair` remains a separate administrator action with typed approval.

[Operations guide](docs/OPERATIONS.md) · [Verification](docs/VERIFICATION.md) · [Changelog](CHANGELOG.md)
