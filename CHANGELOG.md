# Changelog

## 5.0.0-preview.4

- Added user-specified protected folders and exclusion of Git checkout and worktree directories from duplicate review.
- Includes automatic fixed-drive duplicate scanning and protected Windows, VM and Organizer paths developed in previous local previews.

## 5.0.0-preview.1

- Added FullCheckup and bounded, report-only SHA-256 duplicate review.

- Added an Optimize action that saves diagnostics and asks whether to open Windows Cleanup recommendations. Windows handles category selection and deletion.

## 3.0.0

- Split diagnostics, reporting, cleanup, and repair into PowerShell modules and scripts.
- Carried forward v1.0 RAM totals, process rankings, fixed-drive space, and the seven-day User Temp cutoff.
- Added CPU and GPU inventory, physical disk status, and startup inventory.
- Made diagnostics the default and separated cleanup preview from independently approved repair. Disabled file removal in the review build.
- Restricted report destinations to fixed drives and plain directories. Created private per-run directories and restricted repair reports to Local AppData.
- Added local HTML, JSON, and structured JSON Lines logs.
- Added native DISM and SFC repair with explicit approval and before/after reports.
