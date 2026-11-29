# Run the remaining matched-seed trials in fresh MATLAB processes.
# Completed chunks in the manifest are checked and skipped on rerun.
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$matlab = 'C:\Program Files\MATLAB\R2024b\bin\matlab.exe'
$manifest = Join-Path $repo 'comparisons\SelectedFilters_additional_batches.csv'

if (-not (Test-Path -LiteralPath $matlab -PathType Leaf)) {
    throw "MATLAB executable not found: $matlab"
}
if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
    throw "Existing EKF batch manifest not found: $manifest"
}

# The new EKF 220000-319000 batch is already complete. Each row is 50 seeds.
$plan = @(
    @{ Filter = 'LPF';                     BaseSeed = 220000; Runs = 50 },
    @{ Filter = 'LPF';                     BaseSeed = 270000; Runs = 50 },
    @{ Filter = 'EKF_PriorMeasEdit';       BaseSeed = 220000; Runs = 50 },
    @{ Filter = 'EKF_PriorMeasEdit';       BaseSeed = 270000; Runs = 50 },
    @{ Filter = 'LPF_PostMeasEdit';       BaseSeed = 220000; Runs = 50 },
    @{ Filter = 'LPF_PostMeasEdit';       BaseSeed = 270000; Runs = 50 },
    @{ Filter = 'LPF_PriorMeasEdit';      BaseSeed = 220000; Runs = 50 },
    @{ Filter = 'LPF_PriorMeasEdit';      BaseSeed = 270000; Runs = 50 },
    @{ Filter = 'LPF_PriorMeasEdit';      BaseSeed = 120000; Runs = 50 },
    @{ Filter = 'LPF_PriorMeasEdit';      BaseSeed = 170000; Runs = 50 }
)

function Confirm-Batch([string] $folder, [int] $baseSeed, [int] $runs) {
    $summaryFile = Join-Path $folder 'summary.csv'
    if (-not (Test-Path -LiteralPath $summaryFile -PathType Leaf)) {
        throw "Saved batch lacks a summary: $folder"
    }
    $trials = @(Import-Csv -LiteralPath $summaryFile)
    if ($trials.Count -ne $runs) {
        throw "Expected $runs saved trials; found $($trials.Count): $folder"
    }
    for ($i = 0; $i -lt $runs; $i++) {
        if ([int]$trials[$i].Seed -ne $baseSeed + 1000 * $i -or
            $trials[$i].Success -ne '1') {
            throw "Incorrect seed or failed trial at row $($i + 1): $folder"
        }
    }
}

foreach ($item in $plan) {
    $filter = [string]$item.Filter
    $seed = [int]$item.BaseSeed
    $count = [int]$item.Runs
    $existing = @(Import-Csv -LiteralPath $manifest | Where-Object {
        $_.Filter -eq $filter -and [int]$_.BaseSeed -eq $seed
    })
    if ($existing.Count -gt 1) {
        throw "Duplicate manifest rows for $filter at seed $seed"
    }
    if ($existing.Count -eq 1) {
        Confirm-Batch $existing[0].Batch $seed $count
        Write-Host "Skipping saved $filter seed $seed ($count successes)."
        continue
    }

    if ((Get-PSDrive -Name C).Free -lt 5GB) {
        throw 'Less than 5 GB free on C:. Free space, then rerun this script; completed chunks will be skipped.'
    }

    Write-Host "Starting ${filter}: $count runs, seeds $seed-$($seed + 1000 * ($count - 1))"
    $repoMatlab = $repo.Replace("'", "''")
    $expression = "cd('$repoMatlab'); setupFilteringPaths; s=allFiltersMonteCarlo('$filter',$count,BaseSeed=$seed,StopTime='86400',SaveTrialCSVs=false,MakePlots=false); assert(all(s.Success),'Monte Carlo batch contains failed trials'); fprintf('SAVED_BATCH_PATH=%s\n',char(fileparts(s.RunFolder(1))));"
    $script:batchMarker = ''
    & $matlab -batch $expression 2>&1 | ForEach-Object {
        $line = [string]$_
        Write-Host $line
        if ($line.StartsWith('SAVED_BATCH_PATH=')) {
            $script:batchMarker = $line.Substring('SAVED_BATCH_PATH='.Length).Trim()
        }
    }
    if ($LASTEXITCODE -ne 0) {
        throw "MATLAB failed for $filter seed $seed. Inspect its latest batch summary before retrying."
    }
    if ([string]::IsNullOrWhiteSpace($script:batchMarker)) {
        throw "MATLAB did not report a batch folder for $filter seed $seed"
    }
    $batch = $script:batchMarker
    Confirm-Batch $batch $seed $count

    [pscustomobject]@{
        Filter = $filter
        BaseSeed = $seed
        Batch = $batch
        Completed = $count
        Failed = 0
    } | Export-Csv -LiteralPath $manifest -NoTypeInformation -Append
    Write-Host "Saved $filter seed $seed to manifest."
}

Write-Host 'All remaining batches completed. Each of the five filters has 300 valid runs.'
