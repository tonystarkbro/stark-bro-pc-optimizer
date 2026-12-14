# STARK BRO PC Optimizer · Temp Cleanup Preview

পুরোনো Temp ফাইলের নাম ও সাইজ PowerShell-এ দেখুন। ক্লিনআপ করতে চাইলে সেখান থেকেই Windows Storage খুলতে পারবেন। Review old temporary files in PowerShell, then open Windows Storage if you want to clean up.

## Copy and run

1. নিচের PowerShell বক্সের **Copy** বাটন চাপুন। Start মেনু থেকে **Windows PowerShell** খুলে কোড পেস্ট করুন, তারপর **Enter** চাপুন।
2. তালিকা থেকে ফাইলের নম্বর লিখুন, যেমন **1,3** বা **১,৩**। বাছাই করা ফাইলের পুরো নাম ও মোট সাইজ দেখাবে। খালি **Enter** দিলে বন্ধ হবে।
3. Windows Storage খুলতে **S** লিখুন। বাছাইয়ের পর বা তালিকা খালি থাকলে Settings খোলার প্রশ্নে **y** লিখুন। Settings-এ গিয়ে কী পরিষ্কার করবেন, নিজে বেছে নিন।

বর্তমান ব্যবহারকারীর লোকাল Temp ফোল্ডারের সরাসরি ভেতরে সাত দিনের বেশি পুরোনো সর্বোচ্চ ৫০টি `.tmp` ও `.temp` ফাইল দেখানো হয়। এই Preview শুধু তালিকা দেখায়। বাছাই করা ফাইলের মোট সাইজ হলো ওই ফাইলগুলোর সাইজের যোগফল।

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
    for ($digit = 0; $digit -lt 10; $digit++) {
        $choice = $choice.Replace([char](0x09E6 + $digit), [char](0x30 + $digit))
    }
    if ($choice -notmatch '^\s*[0-9]{1,2}(\s*,\s*[0-9]{1,2})*\s*$') {
        'Invalid selection. Nothing removed.'; return
    }
    $numbers = @($choice.Split(',') | ForEach-Object { [int]$_ } | Sort-Object -Unique)
    if (@($numbers | Where-Object { $_ -lt 1 -or $_ -gt $files.Count }).Count) {
        'Invalid selection. Nothing removed.'; return
    }
    ''
    'বাছাই করা ফাইল / Selected files'
    $selected = @($rows | Where-Object Number -in $numbers)
    foreach ($item in $selected) {
        '[{0}] {1} ({2:N0} bytes)' -f $item.Number, $item.File, $item.Bytes
    }
    $total = ($selected | Measure-Object -Property Bytes -Sum).Sum
    'বাছাই করা ফাইলের মোট সাইজ / Selected size: {0:N2} MiB' -f ($total / 1MB)
    'কোনো ফাইল সরানো হয়নি। / No files were removed.'
    if ((Read-Host 'Windows Storage খুলবেন? / Open Windows Storage? [y/N]') -eq 'y') {
        Start-Process 'ms-settings:storagesense'
    }
}
```

Windows Run-এ `%temp%` লিখলে File Explorer-এ Temp ফোল্ডার খুলে যায়। এই কোড পুরোনো ফাইলগুলো সাইজ অনুযায়ী সাজিয়ে দেখায়। Windows Update cache বা Thumbnails দেখতে **Settings → System → Storage → Temporary files** খুলুন।

CPU, RAM, GPU ও স্টোরেজ রিপোর্ট, ডুপ্লিকেট যাচাই এবং ড্যাশবোর্ডের জন্য [পূর্ণ Windows 11 Preview](https://github.com/tonystarkbro/stark-bro-pc-optimizer/releases/tag/v5.0.0-preview.5) দেখুন।

[MIT License](LICENSE)
