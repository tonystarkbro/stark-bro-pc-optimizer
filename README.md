# STARK BRO PC Optimizer · Temp Cleanup Preview

Review older temporary files on Windows before sending selected items to the Recycle Bin. Windows PowerShell-এ কোডটি চালিয়ে আগে ফাইলের নাম ও সাইজ দেখুন, তারপর কী সরাবেন ঠিক করুন।

## Copy and run

1. **এই README-র নিচের PowerShell বক্সের Copy বাটন চাপুন।** Start মেনু থেকে **Windows PowerShell** খুলে পুরো কোডটি পেস্ট করুন, তারপর **Enter** চাপুন। ZIP বা আলাদা ফাইল লাগবে না।
2. **তালিকা থেকে বাছুন।** উদাহরণ হিসেবে `1,3` লিখলে ওই দুই নম্বর ফাইল বাছাই হবে। শুধু তালিকা দেখতে চাইলে খালি **Enter** চাপুন। Windows-এর অন্য ক্যাশ ক্যাটাগরি দেখতে **S** লিখুন। তালিকা খালি হলে Settings খোলার প্রশ্নে **y** দিতে পারেন।
3. **বাছাই করা নামগুলো আবার পড়ুন।** Recycle Bin-এ পাঠাতে `RECYCLE` লিখুন। Windows যদি নিশ্চিত করতে বলে, বার্তাটি পড়ে সিদ্ধান্ত নিন। Windows স্থায়ীভাবে মোছার কথা বললে **Cancel** চাপুন। খালি **Enter** দিলে স্ক্রিপ্ট এখানেই থেমে যাবে।

**What it scans / কী দেখে।** বর্তমান ব্যবহারকারীর লোকাল Temp ফোল্ডারের সরাসরি ভেতরে সাত দিনের বেশি পুরোনো সর্বোচ্চ ৫০টি `.tmp` ও `.temp` ফাইল। সাবফোল্ডার স্ক্যানের বাইরে।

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
    if ((Read-Host 'Recycle Bin-এ পাঠাতে RECYCLE লিখুন / Type RECYCLE to confirm') -cne 'RECYCLE') {
        'Cancelled. Nothing removed.'; return
    }

    if (-not ('Microsoft.VisualBasic.FileIO.FileSystem' -as [type])) {
        Add-Type -AssemblyName Microsoft.VisualBasic -ErrorAction Stop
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
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(
                $current.FullName,
                [Microsoft.VisualBasic.FileIO.UIOption]::AllDialogs,
                [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin,
                [Microsoft.VisualBasic.FileIO.UICancelOption]::ThrowException
            )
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
        'Recycle Bin-এ পাঠানো / Recycled' = $removed
        'সরানো হয়নি / Skipped' = $numbers.Count - $removed
        'Recycle Bin-এ পাঠানো ফাইলের সাইজ / File sizes' = '{0:N0} bytes ({1:N2} MiB)' -f $removedBytes, ($removedBytes / 1MB)
    }
    foreach ($metric in $metrics.GetEnumerator()) {
        '{0,-43} {1}' -f $metric.Key, $metric.Value
    }
    'Recycle Bin-এ ফাইল থাকলে ডিস্কের জায়গা সঙ্গে সঙ্গে খালি নাও হতে পারে। / Recycled files may still take up disk space.'
}
```
## ফলাফল / Cleanup summary

**Free before** ও **Free after** দেখায় একই ড্রাইভে আগে ও পরে কতটা জায়গা খালি ছিল। **Selected**, **Recycled** ও **Skipped** থেকে বুঝবেন কতটি বেছেছিলেন, কতটি Recycle Bin-এ পাঠানো হয়েছে আর কতটি বাদ গেছে। Recycle Bin-এ ফাইল থাকলে ডিস্কের জায়গা সঙ্গে সঙ্গে খালি নাও হতে পারে।

Windows Run-এ `%temp%` লিখলে Explorer-এ হাতে ফাইল বাছতে হয়। এই স্ক্রিপ্ট পুরোনো ফাইলগুলো নম্বর ও সাইজসহ একসঙ্গে দেখায়। Windows Update cache, Thumbnails বা অন্য ক্যাটাগরির জন্য **Settings → System → Storage → Temporary files** ব্যবহার করুন।

CPU, RAM, GPU ও স্টোরেজ রিপোর্ট, ডুপ্লিকেট যাচাই এবং ড্যাশবোর্ডের জন্য পূর্ণ Windows 11 সংস্করণ দেখুন। [Full Optimizer Preview](https://github.com/tonystarkbro/stark-bro-pc-optimizer/releases/tag/v5.0.0-preview.5)

[MIT License](LICENSE)
