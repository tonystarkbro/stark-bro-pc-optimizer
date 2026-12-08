# Verification record

Checked 8 December 2026 on a Windows 11 host reporting build 26300. These results refer to the current review build unless stated otherwise.

| Check | Result |
| --- | --- |
| PowerShell parser | All 8 PowerShell files passed in Windows PowerShell 5.1.26100.10068 and PowerShell 7.6.9. |
| Windows runtime smoke | Passed in PowerShell 7.6.9 for process queries, HTML/JSON/log creation, cleanup preview, cleanup refusal, and repair WhatIf. Host restrictions blocked hardware CIM queries and the Windows PowerShell 5.1 execution run. Automated permission review rejected the elevated rerun. |
| Pester 5.7.1 | 11 passed, 0 failed, 1 skipped. Covered preview filtering, absence of a module cleanup writer, typed repair approval via the public command, repair WhatIf and sequencing, UNC and non-directory path rejection, the protected run directory ACL, and report encoding. Windows denied creation of the junction test fixture. Pester's optional TestRegistry was disabled. |
| PSScriptAnalyzer 1.24.0 | Zero diagnostics with default rules. |

The earlier build collected all nine diagnostic sections on this host in both PowerShell editions. That result predates the report path and permission changes.

The review build disables file removal. Live recycling, file substitution handling, and restoration require a new implementation and a Windows VM test before enabling cleanup. The revised tool also needs a Windows PowerShell 5.1 runtime test, a real junction rejection test, and an approved live repair run on a disposable VM. Public release remains pending.

