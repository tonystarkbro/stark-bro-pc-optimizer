# STARK BRO PC OPTIMIZER v3.0

A PowerShell tool for Windows 11 diagnostics, temporary-file cleanup preview, and optional Windows repair. The default action reads system information and writes local reports.

## Run locally

Extract the source archive and open PowerShell in the extracted folder. Use Windows PowerShell 5.1 or PowerShell 7. Use a standard Windows desktop session for scans and cleanup.

```powershell
.\StarkOptimizer.ps1
.\StarkOptimizer.ps1 -Action PreviewCleanup
```

Preview lists regular, top-level temporary files older than seven days. The Cleanup action refuses file removal in this review build. File removal requires a verified implementation that binds the operation to the previewed file and fails safely when Windows cannot recycle it.

For repair, open native PowerShell as Administrator and run the following command. The tool asks you to type `REPAIR` before starting. DISM can use Windows Update. SFC runs after DISM returns exit code 0. Review the native output files for the result. [Microsoft guidance on DISM and SFC](https://support.microsoft.com/en-us/windows/experience/backup-recovery/using-system-file-checker-in-windows)

```powershell
.\StarkOptimizer.ps1 -Action Repair
```

## Reports and privacy

Open the run directory printed at the end of the command. The default parent directory is `%LOCALAPPDATA%\StarkBroOptimizer\Runs`. Use -ReportRoot with a scan or preview to choose a directory on a fixed local drive. Repair uses the default location. Each run directory is created with access for the current Windows user.

- Scans create `diagnostics.html`, `diagnostics.json`, and `events.jsonl`.
- Cleanup previews create an `events.jsonl` with candidate counts.
- Repair adds the native tool transcripts and records diagnostic sections before and after the operation.
- Reports can reveal installed software, running processes, startup names, and hardware details. Keep reports and repair transcripts local. The tool contains no report upload or telemetry.

See the [operations guide](docs/OPERATIONS.md), [verification record](docs/VERIFICATION.md), and [changelog](CHANGELOG.md). GitHub destination is `tonystarkbro/stark-bro-pc-optimizer`. The source package is staged for review.

