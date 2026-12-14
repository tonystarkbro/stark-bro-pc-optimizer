# STARK BRO PC OPTIMIZER

## Windows cleanup and Optimizer · পদ্ধতি বেছে নিন

| পদ্ধতি / Method | কীভাবে কাজ করে / What you get |
| --- | --- |
| **Windows Run → `%temp%`** | Opens the Temp folder in Explorer. কোন ফাইলটি সরাবেন, সেটা হাতে খুঁজে ও বেছে নেবেন। |
| **Windows Settings → Storage → Temporary files** | Windows groups caches and temporary files by category. Windows Update cache, Thumbnails ও অন্যান্য ক্যাটাগরি একসঙ্গে দেখতে এই পথটি ব্যবহার করুন। |
| **Optimizer · Copy and run** | Pastes into an existing PowerShell window. ফাইলের নাম ও সাইজ নম্বরসহ দেখায়, বাছাই করা তালিকা আবার দেখায় এবং অনুমতি পেলে কাজ শেষে আগে-পরে খালি জায়গা ও কত ফাইল সরেছে জানায়। |

## How Optimizer works · কাজের ধাপ

**Preview → Select → Confirm → Review results**

1. **Preview / দেখুন।** বর্তমান ব্যবহারকারীর Temp ফোল্ডারে থাকা যোগ্য ফাইলের তালিকা তৈরি হয়।
2. **Select / বাছুন।** যে ফাইলগুলো সরাতে চান, সেগুলোর নম্বর লিখুন। অন্য ক্যাটাগরি দেখতে **S** দিয়ে Windows Storage খুলুন।
3. **Confirm / নিশ্চিত করুন।** চূড়ান্ত তালিকা দেখে স্থায়ীভাবে সরাতে **DELETE** লিখুন। খালি Enter দিলে বাতিল হবে।
4. **Review results / ফল দেখুন।** কতটি ফাইল সরেছে এবং ডিস্কে কতটা খালি জায়গা বদলেছে, তা আলাদাভাবে দেখা যাবে।

### Full Optimizer · ডায়াগনস্টিক ও ডুপ্লিকেট যাচাই

For CPU, RAM, GPU, storage and startup reports, or to review duplicate files, use the full PowerShell package. এই মোডগুলোর জন্য প্রকাশিত ZIP একবার Extract All করে রাখুন। পরে একই ফোল্ডার থেকে চালাতে পারবেন। Windows 11 Preview এবং তার checksum রিলিজ পেজে আছে। [Published release](https://github.com/tonystarkbro/stark-bro-pc-optimizer/releases/tag/v5.0.0-preview.5)

## Copy and run · PowerShell থেকে চালান

Preview older temporary files and select which ones to remove. কাজ শুরুর আগে ফাইলের নাম ও সাইজ দেখুন, তারপর যেগুলো সরাতে চান সেগুলো বাছুন।

1. **Copy** the complete block and paste it into Windows PowerShell. নিচের পুরো ব্লক কপি করে PowerShell-এ পেস্ট করুন এবং **Enter** চাপুন।
2. Enter file numbers, such as **1,3**. চূড়ান্ত তালিকা দেখে স্থায়ীভাবে মুছতে **DELETE** লিখুন। খালি Enter দিলে বাতিল হবে।
3. Read the **Cleanup summary**. কতটি ফাইল সরেছে এবং ড্রাইভে আগে ও পরে কতটা খালি জায়গা ছিল, ফলাফলে দেখুন।

**Scope / পরিধি** — Reviews up to 50 top-level `.tmp` and `.temp` files in your user Temp folder, older than seven days. আরও ক্লিনআপ ক্যাটাগরি দেখতে তালিকার প্রশ্নে **S** চাপুন। কোনো ফাইল না মিললে Storage খোলার প্রশ্নে **y** দিন।

```powershell
& {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'This cleanup requires Windows PowerShell or PowerShell on Windows.'
    }

    $local = [Environment]::GetFolderPath('LocalApplicationData')
    if (-not $local) { throw 'Local AppData is unavailable.' }
    $root = [IO.Path]::GetFullPath((Join-Path $local 'Temp'))
    $cutoff = [datetime]::UtcNow.AddDays(-7)
    $excluded = [IO.FileAttributes]'Directory, ReparsePoint, System, Hidden, ReadOnly, Offline'

    function Assert-QuickCleanupRoot {
        $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($root))
        if ($drive.DriveType -ne [IO.DriveType]::Fixed) { throw 'Temp must be on a fixed drive.' }
        for ($folder = [IO.DirectoryInfo]::new($root); $folder; $folder = $folder.Parent) {
            $attributes = [IO.File]::GetAttributes($folder.FullName)
            if (($attributes -band [IO.FileAttributes]::ReparsePoint) -or
                -not ($attributes -band [IO.FileAttributes]::Directory)) {
                throw 'Temp path contains a linked or invalid folder.'
            }
        }
    }

    function Test-QuickCleanupFile {
        param([IO.FileInfo]$File)
        $File.Refresh()
        $File.Exists -and $File.DirectoryName -eq $root -and
            $File.Extension -in '.tmp', '.temp' -and $File.LastWriteTimeUtc -lt $cutoff -and
            -not ($File.Attributes -band $excluded)
    }

    Assert-QuickCleanupRoot
    $files = @(Get-ChildItem -LiteralPath $root -File -ErrorAction Stop |
        Where-Object { Test-QuickCleanupFile $_ } |
        Sort-Object Length -Descending |
        Select-Object -First 50)
    if (-not $files.Count) {
        'No matching temporary files. Nothing removed.'
        if ((Read-Host 'Open Windows Storage settings to review more categories? [y/N]') -eq 'y') {
            Start-Process 'ms-settings:storagesense'
        }
        return
    }

    $rows = for ($i = 0; $i -lt $files.Count; $i++) {
        [pscustomobject]@{ Number = $i + 1; Bytes = $files[$i].Length; File = $files[$i].Name }
    }
    ''
    'STARK BRO PC OPTIMIZER | Temporary file review'
    '======================================='
    'পর্যালোচনা / Review'
    "লোকাল Temp / Local Temp: $root"
    $rows | Format-Table -AutoSize | Out-Host
    $choice = Read-Host 'ফাইলের নম্বর দিন (যেমন 1,3) / Select files. S = Storage, Enter = Cancel'
    if ($choice -eq 'S') {
        Start-Process 'ms-settings:storagesense'
        return
    }
    if ([string]::IsNullOrWhiteSpace($choice)) { 'Cancelled. Nothing removed.'; return }
    if ($choice -notmatch '^\s*\d{1,2}(\s*,\s*\d{1,2})*\s*$') {
        'Invalid selection. Nothing removed.'; return
    }
    $numbers = @($choice.Split(',') | ForEach-Object { [int]$_ } | Sort-Object -Unique)
    if (@($numbers | Where-Object { $_ -lt 1 -or $_ -gt $files.Count }).Count) {
        'Invalid selection. Nothing removed.'; return
    }
    $rows | Where-Object Number -in $numbers | Format-Table -AutoSize | Out-Host
    if ((Read-Host 'স্থায়ীভাবে মুছতে DELETE লিখুন / Type DELETE to confirm') -cne 'DELETE') {
        'Cancelled. Nothing removed.'; return
    }

    $driveRoot = [IO.Path]::GetPathRoot($root)
    $before = [IO.DriveInfo]::new($driveRoot).AvailableFreeSpace
    $removed = 0
    $removedBytes = 0L
    foreach ($number in $numbers) {
        $original = $files[$number - 1]
        try {
            Assert-QuickCleanupRoot
            $current = Get-Item -LiteralPath $original.FullName -Force -ErrorAction Stop
            if ($current -isnot [IO.FileInfo] -or -not (Test-QuickCleanupFile $current) -or
                $current.Length -ne $original.Length -or
                $current.LastWriteTimeUtc -ne $original.LastWriteTimeUtc -or
                $current.CreationTimeUtc -ne $original.CreationTimeUtc) {
                Write-Warning "Skipped file $number because it changed."
                continue
            }
            Remove-Item -LiteralPath $current.FullName -ErrorAction Stop
            $removed++
            $removedBytes += $original.Length
        } catch {
            Write-Warning "Skipped file ${number}: $($_.Exception.Message)"
        }
    }
    $after = [IO.DriveInfo]::new($driveRoot).AvailableFreeSpace
    ''
    "পরিষ্কারের ফল / Cleanup summary ($driveRoot)"
    $metrics = [ordered]@{
        'আগে খালি / Free before' = '{0:N2} GiB' -f ($before / 1GB)
        'পরে খালি / Free after' = '{0:N2} GiB' -f ($after / 1GB)
        'পরিবর্তন / Observed change' = '{0:+0.00;-0.00;0.00} MiB' -f (($after - $before) / 1MB)
        'বাছাই / Selected' = $numbers.Count
        'সরানো হয়েছে / Removed' = $removed
        'সরানো হয়নি / Skipped' = $numbers.Count - $removed
        'সরানো ফাইলের মোট সাইজ / File sizes' = '{0:N0} bytes ({1:N2} MiB)' -f $removedBytes, ($removedBytes / 1MB)
    }
    foreach ($metric in $metrics.GetEnumerator()) {
        '{0,-43} {1}' -f $metric.Key, $metric.Value
    }
    'অন্য অ্যাপের কাজেও খালি জায়গা বদলাতে পারে। / Other apps can affect free space.'
}
```

### Reading the results · ফলাফল বোঝা

| Field | Meaning |
| --- | --- |
| **Free before / আগে খালি** | নির্বাচিত ফাইল সরানোর আগে ওই ড্রাইভে খালি জায়গা। |
| **Free after / পরে খালি** | কাজ শেষ হওয়ার পর একই ড্রাইভে খালি জায়গা। |
| **Observed change / পরিবর্তন** | দুই মাপের পার্থক্য। অন্য অ্যাপের কাজেও এই সংখ্যা বদলাতে পারে। |
| **Selected / Removed / Skipped** | বাছাই করা, সরানো হয়েছে এবং সরানো হয়নি—তিনটির সংখ্যা। |
| **File sizes / সরানো ফাইলের মোট সাইজ** | যে ফাইলগুলো সফলভাবে সরেছে, তাদের মূল সাইজের যোগফল। |

[MIT License](LICENSE)
