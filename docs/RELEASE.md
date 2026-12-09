# STARK BRO PC OPTIMIZER v5.0 Development Preview

This Windows 11 preview combines hardware diagnostics, local HTML and JSON reports, duplicate review, and optional Windows Storage cleanup. See the [README](../README.md) for setup and usage.

Duplicate review skips protected Windows paths, Git checkouts, recognized VM and Download Organizer workspaces, linked folders, and files that cannot be opened exclusively. Use `-ProtectFolder` to exclude other folders. With an explicit scan folder and removal mode, the tool rechecks the selected copies and a keeper before acting. Recycle requires `Yes`, and permanent deletion requires `DELETE`.

The Windows Recycle Bin desktop test passed with synthetic fixtures. Pester passed 47 tests, with one skipped junction fixture. PSScriptAnalyzer reported zero findings. See the [verification record](VERIFICATION.md).

Live testing of Windows Storage cleanup, DISM/SFC, WinGet changes, and power-plan changes remains pending. Performance measurements are limited to the documented synthetic benchmark.
