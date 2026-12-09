function Measure-StarkWorkload {
    # Fixed workload so any two runs can compare equivalent work.
    $bufferBytes = 16MB
    $iterations = 32
    $sampleCount = 5
    $buffer = [byte[]]::new($bufferBytes)
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $null = $hash.ComputeHash($buffer)
        $samples = @(for ($sample = 0; $sample -lt $sampleCount; $sample++) {
            $timer = [Diagnostics.Stopwatch]::StartNew()
            for ($iteration = 0; $iteration -lt $iterations; $iteration++) {
                $null = $hash.ComputeHash($buffer)
            }
            $timer.Stop()
            $timer.Elapsed.TotalMilliseconds
        })
    } finally {
        $hash.Dispose()
    }

    $orderedSamples = @($samples | Sort-Object)
    [pscustomobject]@{
        benchmarkId = 'sha256-16mib-x32-5samples-v1'
        hostName = [Environment]::MachineName
        shellVersion = $PSVersionTable.PSVersion.ToString()
        osBuild = [Environment]::OSVersion.Version.ToString()
        samplesMs = @($samples | ForEach-Object { [math]::Round($_, 3) })
        medianMs = [math]::Round($orderedSamples[[int][math]::Floor($sampleCount / 2)], 3)
    }
}

function Compare-StarkWorkload {
    param([Parameter(Mandatory)]$Before, [Parameter(Mandatory)]$After)

    if ($Before.benchmarkId -ne $After.benchmarkId -or
        $Before.hostName -ne $After.hostName -or
        $Before.shellVersion -ne $After.shellVersion -or
        $Before.osBuild -ne $After.osBuild) {
        throw 'Compare the same benchmark on the same laptop, Windows build, and PowerShell version.'
    }

    $beforeMs = [double]$Before.medianMs
    $afterMs = [double]$After.medianMs
    if ([double]::IsNaN($beforeMs) -or [double]::IsInfinity($beforeMs) -or $beforeMs -le 0 -or
        [double]::IsNaN($afterMs) -or [double]::IsInfinity($afterMs) -or $afterMs -le 0) {
        throw 'Both benchmark medians must be positive finite times.'
    }

    [pscustomobject]@{
        benchmarkId = $Before.benchmarkId
        beforeMs = $beforeMs
        afterMs = $afterMs
        timeReductionPercent = [math]::Round(100 * ($beforeMs - $afterMs) / $beforeMs, 2)
        interpretation = 'Positive means this workload took less time. This does not measure overall laptop or gaming performance.'
    }
}
