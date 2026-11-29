param(
    [string]$OutputBareRepo = 'C:\Users\bradl\Desktop\Courses\AAE497\bayesianFiltering-LFS-clean-prep.git'
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path

function Invoke-Git {
    param([string[]]$Arguments)
    & git -C $repo @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed ($LASTEXITCODE)" }
}

if ((Invoke-Git -Arguments @('branch', '--show-current')) -ne 'AllFilters') {
    throw 'Check out AllFilters in the source worktree first.'
}
if (@(Invoke-Git -Arguments @('status', '--porcelain', '--untracked-files=no')).Count -ne 0) {
    throw 'Commit or set aside tracked changes before preparing the cleanup.'
}
if (Test-Path -LiteralPath $OutputBareRepo) {
    throw "The preparation directory already exists: $OutputBareRepo"
}

# Capture exactly one existing normal-run CSV set per filter. Other results and
# every Monte Carlo summary, aggregate, metadata file, and comparison stay intact.
$plotCsv = @(
    Get-ChildItem -LiteralPath (Join-Path $repo 'filters') -Directory |
        ForEach-Object {
            $filter = $_.Name
            Get-ChildItem -LiteralPath (Join-Path $_.FullName 'results\csv') -File -Filter '*.csv' -ErrorAction SilentlyContinue |
                ForEach-Object { "filters/$filter/results/csv/$($_.Name)" }
        }
)
$trackedPlotCsv = @(Invoke-Git -Arguments @('ls-files', '--', ':(glob)filters/*/results/csv/*.csv'))
if ($trackedPlotCsv.Count -eq 0) {
    if ($plotCsv.Count -ne 114) {
        throw "Expected the reviewed set of 114 plotted-run CSVs; found $($plotCsv.Count). Review before continuing."
    }
    Invoke-Git -Arguments (@('add', '-f', '--') + $plotCsv)
    $staged = @(Invoke-Git -Arguments @('diff', '--cached', '--name-only', '--diff-filter=A'))
    if ($staged.Count -ne $plotCsv.Count -or @($staged | Where-Object { $_ -notin $plotCsv }).Count) {
        throw 'Staged files differ from the single-run plot CSV selection.'
    }
    Invoke-Git -Arguments @('commit', '-m', 'Preserve plotted single-run filter CSVs')
} elseif ($trackedPlotCsv.Count -ne $plotCsv.Count) {
    throw 'Only some plotted-run CSVs are tracked. Review the source branch first.'
}

# Some historical LFS objects are absent locally. Download them while the old
# GitHub repository still exists, so retained history can be pushed later.
Invoke-Git -Arguments @('lfs', 'fetch', '--all', 'origin')
$missing = @(Invoke-Git -Arguments @('lfs', 'ls-files', '--all', '--long') | Where-Object { $_ -match '^[0-9a-f]{64}\s+-\s+' })
$retainedMissing = @($missing | Where-Object { $_ -notmatch '/run_[0-9]+/csv/' })
if ($retainedMissing.Count) {
    throw "$($retainedMissing.Count) retained historical LFS objects remain unavailable locally. Do not delete the GitHub repository."
}

# The original worktree and all its branches remain untouched by the rewrite.
& git clone --bare --no-local -- $repo $OutputBareRepo
if ($LASTEXITCODE -ne 0) { throw 'Could not create the separate bare preparation repository.' }

$commonDir = (Invoke-Git -Arguments @('rev-parse', '--path-format=absolute', '--git-common-dir')).Trim()
& git -C $OutputBareRepo config lfs.storage (Join-Path $commonDir 'lfs')
if ($LASTEXITCODE -ne 0) { throw 'Could not point the preparation clone at the retained local LFS objects.' }

$env:FILTER_BRANCH_SQUELCH_WARNING = '1'
try {
    & git -C $OutputBareRepo filter-branch `
        --index-filter "git rm -r -q --cached --ignore-unmatch -- ':(glob)**/run_*/csv/**'" `
        --tag-name-filter cat -- --all
    if ($LASTEXITCODE -ne 0) { throw 'History rewrite failed. The original repository is intact.' }
} finally {
    Remove-Item Env:FILTER_BRANCH_SQUELCH_WARNING -ErrorAction SilentlyContinue
}

# filter-branch keeps backup refs; remove them only from this separate clone.
$backupRefs = @(& git -C $OutputBareRepo for-each-ref --format='%(refname)' refs/original)
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect rewrite backup refs.' }
foreach ($ref in $backupRefs) {
    & git -C $OutputBareRepo update-ref -d $ref
    if ($LASTEXITCODE -ne 0) { throw "Could not remove backup ref $ref" }
}

$rewritten = @(& git -C $OutputBareRepo lfs ls-files --all --long)
if ($LASTEXITCODE -ne 0) { throw 'Could not audit the rewritten LFS history.' }
$trials = @($rewritten | Where-Object { $_ -match '/run_[0-9]+/csv/' })
$orbits = @($rewritten | Where-Object { $_ -match ' orbitGeneration/' })
$plotted = @(& git -C $OutputBareRepo ls-tree -r --name-only AllFilters -- 'filters') |
    Where-Object { $_ -match '^filters/[^/]+/results/csv/[^/]+\.csv$' }
if ($trials.Count -or $orbits.Count -ne 49 -or @($plotted).Count -ne 114) {
    throw "Audit failed: trial raw=$($trials.Count), orbit LFS=$($orbits.Count), plotted CSV=$(@($plotted).Count). Do not publish this clone."
}

Write-Host "Prepared clean history: $OutputBareRepo"
Write-Host 'Removed per-trial raw CSVs from all cloned branches and tags.'
Write-Host 'Retained 49 orbit LFS objects and 114 plotted single-run CSVs.'
Write-Host 'No GitHub repository was changed or deleted.'
