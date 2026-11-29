param(
    [string]$OutputBareRepo = 'C:\Users\bradl\Desktop\Courses\AAE497\bayesianFiltering-LFS-clean-prep.git',
    [string]$ArchiveRepo = 'bgroneck/bayesianFiltering-OrbitData',
    [string]$ArchiveTag = 'orbit-archive-v1'
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$OutputBareRepo = [System.IO.Path]::GetFullPath($OutputBareRepo)
if ($OutputBareRepo -eq $repo -or
    $OutputBareRepo.StartsWith($repo.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar,
        [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'The preparation directory must be outside the source repository.'
}

function Invoke-Git {
    param([string[]]$Arguments)
    & git -C $repo @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed ($LASTEXITCODE)" }
}

function Get-LfsInventory {
    param([string]$GitDirectory)
    @(& git -C $GitDirectory lfs ls-files --all --long | ForEach-Object {
        if ($_ -match '^([0-9a-f]{64})\s+([-*])\s+(.+)$') {
            [pscustomobject]@{Oid=$matches[1]; Status=$matches[2]; Path=$matches[3]}
        }
    })
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect Git LFS objects.' }
}

function Is-ArchivedPath {
    param([string]$Path)
    $Path -match '(^|/)run_[0-9]+/csv/' -or
        $Path -match '(^|/)propagatedOrbits/[^/]+\.csv$'
}

# The release belongs in a SEPARATE GitHub repository, so deleting this code
# repository later cannot also delete the archive. Verify every remote digest.
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'Install and authenticate GitHub CLI (gh) before running this script.'
}
if ($ArchiveRepo -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$' -or
    $ArchiveTag -notmatch '^[A-Za-z0-9_.-]+$') {
    throw 'Specify a GitHub repository and release tag for the orbit archive.'
}
$manifestPath = Join-Path $repo 'documentation\orbit-archive-manifest.csv'
$orbitDir = Join-Path $repo 'orbitGeneration\tleFiles\propagatedOrbits'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw "Missing $manifestPath" }
$manifest = @(Import-Csv -LiteralPath $manifestPath)
$orbitFiles = @(Get-ChildItem -LiteralPath $orbitDir -File -Filter '*.csv')
if ($manifest.Count -ne 50 -or $orbitFiles.Count -ne 50 -or
    @($manifest.FileName | Sort-Object -Unique).Count -ne 50) {
    throw 'Expected exactly 50 orbit CSVs with 50 distinct manifest entries.'
}
$json = & gh api "repos/$ArchiveRepo/releases/tags/$ArchiveTag"
if ($LASTEXITCODE -ne 0) { throw 'Could not read the orbit Release. Authenticate with gh and publish the Release.' }
$release = ($json -join "`n") | ConvertFrom-Json
if ($release.draft) { throw 'Publish the orbit archive Release first.' }
$assets = @($release.assets)
if ($assets.Count -ne 51) { throw 'The orbit Release must have 50 CSVs and the manifest.' }
foreach ($row in $manifest) {
    $localPath = Join-Path $orbitDir $row.FileName
    if (-not (Test-Path -LiteralPath $localPath -PathType Leaf)) { throw "Missing orbit $($row.FileName)" }
    $local = Get-Item -LiteralPath $localPath
    if ($local.Length -ne [long]$row.Bytes) { throw "Orbit size mismatch: $($row.FileName)" }
    $sha = (Get-FileHash -LiteralPath $localPath -Algorithm SHA256).Hash
    if ($sha -ine $row.SHA256) { throw "Orbit hash mismatch: $($row.FileName)" }
    $remote = @($assets | Where-Object { $_.name -eq $row.FileName })
    if ($remote.Count -ne 1 -or $remote[0].size -ne $local.Length -or
        $remote[0].digest -ine "sha256:$sha") {
        throw "Orbit Release asset missing or mismatched: $($row.FileName)"
    }
}
$remoteManifest = @($assets | Where-Object { $_.name -eq 'orbit-archive-manifest.csv' })
$manifestSha = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash
if ($remoteManifest.Count -ne 1 -or $remoteManifest[0].size -ne (Get-Item $manifestPath).Length -or
    $remoteManifest[0].digest -ine "sha256:$manifestSha") {
    throw 'The archived manifest does not match the local manifest.'
}
Write-Host 'Verified the complete remote orbit archive.'

if ((Invoke-Git -Arguments @('branch', '--show-current')) -ne 'AllFilters') {
    throw 'Check out AllFilters in the source worktree first.'
}
if (@(Invoke-Git -Arguments @('status', '--porcelain', '--untracked-files=no')).Count -ne 0) {
    throw 'Commit or set aside tracked changes before preparing the cleanup.'
}
if (Test-Path -LiteralPath $OutputBareRepo) {
    throw "The preparation directory already exists: $OutputBareRepo"
}
$originUrl = (Invoke-Git -Arguments @('remote', 'get-url', 'origin')).Trim()
if ($originUrl -notmatch '^https://github\.com/') {
    throw 'Review the source origin URL before fetching retained LFS objects.'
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
$toAdd = @('documentation/orbit-archive-manifest.csv')
if ($trackedPlotCsv.Count -eq 0) {
    if ($plotCsv.Count -ne 114) {
        throw "Expected the reviewed set of 114 plotted-run CSVs; found $($plotCsv.Count). Review before continuing."
    }
    $toAdd += $plotCsv
} elseif ($trackedPlotCsv.Count -ne $plotCsv.Count) {
    throw 'Only some plotted-run CSVs are tracked. Review the source branch first.'
}
$attribute = @(Invoke-Git -Arguments @('check-attr', 'filter', '--', 'documentation/orbit-archive-manifest.csv'))
if ($attribute.Count -ne 1 -or $attribute[0] -notmatch ': filter: unset$') {
    throw 'Exempt the archive manifest from Git LFS in .gitattributes before continuing.'
}
Invoke-Git -Arguments (@('add', '-f', '--') + $toAdd)
$staged = @(Invoke-Git -Arguments @('diff', '--cached', '--name-only'))
if (@($staged | Where-Object { $_ -notin $toAdd }).Count) {
    throw 'Unexpected staged changes; review the index before committing.'
}
if ($staged.Count) {
    Invoke-Git -Arguments @('commit', '-m', 'Preserve plotted filter CSVs and orbit archive manifest')
}

$sourceInventory = @(Get-LfsInventory -GitDirectory $repo)
$retained = @($sourceInventory | Where-Object { -not (Is-ArchivedPath $_.Path) })
$expectedLfs = @($retained | ForEach-Object { "$($_.Oid) $($_.Path)" } | Sort-Object -Unique)
$expectedTree = @(Invoke-Git -Arguments @('ls-tree', '-r', '--name-only', 'AllFilters') |
    Where-Object { -not (Is-ArchivedPath $_) })
$sourceBranches = @(Invoke-Git -Arguments @('for-each-ref', '--format=%(refname:short)', 'refs/heads'))
$sourceTags = @(Invoke-Git -Arguments @('tag', '--list'))

# The original worktree and all its branches remain untouched by the rewrite.
& git clone --bare --no-local -- $repo $OutputBareRepo
if ($LASTEXITCODE -ne 0) { throw 'Could not create the separate bare preparation repository.' }

$env:FILTER_BRANCH_SQUELCH_WARNING = '1'
try {
    & git -C $OutputBareRepo filter-branch `
        --index-filter "git rm -r -q --cached --ignore-unmatch -- ':(glob)**/run_*/csv/**' ':(glob)**/propagatedOrbits/*.csv'" `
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

$rewritten = @(Get-LfsInventory -GitDirectory $OutputBareRepo)
$archived = @($rewritten | Where-Object { Is-ArchivedPath $_.Path })
$cleanLfs = @($rewritten | ForEach-Object { "$($_.Oid) $($_.Path)" } | Sort-Object -Unique)
$plotted = @(& git -C $OutputBareRepo ls-tree -r --name-only AllFilters -- 'filters') |
    Where-Object { $_ -match '^filters/[^/]+/results/csv/[^/]+\.csv$' }
$cleanTree = @(& git -C $OutputBareRepo ls-tree -r --name-only AllFilters)
$cleanBranches = @(& git -C $OutputBareRepo for-each-ref --format='%(refname:short)' refs/heads)
$cleanTags = @(& git -C $OutputBareRepo tag --list)
if ($archived.Count -or @($plotted).Count -ne 114 -or
    @(Compare-Object $expectedLfs $cleanLfs).Count -or
    @(Compare-Object $expectedTree $cleanTree).Count -or
    @(Compare-Object $sourceBranches $cleanBranches).Count -or
    @(Compare-Object $sourceTags $cleanTags).Count) {
    throw 'Cleaned branches, tags, file tree, or retained LFS objects failed audit. Do not publish this clone.'
}

<# Copy retained objects already present locally into the separate bare repo.
   Then fetch missing objects through the OLD remote, using only rewritten refs.
   No LFS object store is shared with the source repository. #>
$commonDir = (Invoke-Git -Arguments @('rev-parse', '--path-format=absolute', '--git-common-dir')).Trim()
$sourceLfs = Join-Path $commonDir 'lfs\objects'
$cleanLfsRoot = Join-Path $OutputBareRepo 'lfs\objects'
$oids = @($rewritten.Oid | Sort-Object -Unique)
foreach ($oid in $oids) {
    $relative = Join-Path (Join-Path $oid.Substring(0,2) $oid.Substring(2,2)) $oid
    $from = Join-Path $sourceLfs $relative
    if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { continue }
    $to = Join-Path $cleanLfsRoot $relative
    $folder = Split-Path -Path $to -Parent
    if (-not (Test-Path -LiteralPath $folder)) { New-Item -Path $folder -ItemType Directory -Force | Out-Null }
    Copy-Item -LiteralPath $from -Destination $to
}
& git -C $OutputBareRepo remote set-url origin $originUrl
if ($LASTEXITCODE -ne 0) { throw 'Could not set the old GitHub remote for retained-object fetching.' }
& git -C $OutputBareRepo lfs fetch --all origin
if ($LASTEXITCODE -ne 0) { throw 'Retained LFS fetch failed. Do not delete the original GitHub repository.' }
# A bare clone has no checked-out worktree. In a bare clone, ls-files prints '-'
# even for LFS objects present on disk, so check the actual bytes by SHA-256.
$missing = 0
$invalid = 0
foreach ($oid in $oids) {
    $relative = Join-Path (Join-Path $oid.Substring(0,2) $oid.Substring(2,2)) $oid
    $file = Join-Path $cleanLfsRoot $relative
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        $missing++
        continue
    }
    if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ine $oid) { $invalid++ }
}
if ($missing -or $invalid) {
    throw "$missing retained objects are missing; $invalid failed SHA-256 verification. Do not delete the original GitHub repository."
}

Write-Host "Prepared clean history: $OutputBareRepo"
Write-Host "Removed orbit and trial CSVs; retained $($oids.Count) independent LFS objects."
Write-Host 'No GitHub repository was changed or deleted. Keep the original repo until the replacement is verified.'
