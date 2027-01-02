<#
.SYNOPSIS
    Verifies the progressive-disclosure split in instructions/ is intact.

.DESCRIPTION
    The core instructions/AGENTS.md is loaded into every session on every host. Conditional
    detail lives in instructions/rules/ and is loaded only when a trigger row in the core names
    it. Codex has no import directive, so a rule file with no trigger row is a file nobody ever
    opens, and a trigger row pointing at a missing file is an instruction nobody can follow.
    Neither failure is visible by reading either file on its own, which is why this runs.

    Checks:
      1. Every .md in instructions/rules/ (except README.md) has a trigger row in the core.
      2. Every rules/ path referenced by the core exists on disk.
      3. The core stays under -MaxCoreBytes, so the hot path does not silently regrow.

    Use -SkipCrossRepoTargets for a repository-only CI checkout. Local checks verify
    sibling targets by default.

    Exit 0 when all checks pass, 1 otherwise.
#>
[CmdletBinding()]
param(
    [string] $RepoRoot,
    [int]    $MaxCoreBytes = 26000,
    [switch] $SkipCrossRepoTargets
)

$ErrorActionPreference = 'Stop'
if (-not $RepoRoot) { $RepoRoot = Split-Path -Parent $PSScriptRoot }

$core     = Join-Path $RepoRoot 'instructions\AGENTS.md'
$rulesDir = Join-Path $RepoRoot 'instructions\rules'

if (-not (Test-Path -LiteralPath $core))     { Write-Error "Missing core: $core"; exit 1 }
if (-not (Test-Path -LiteralPath $rulesDir)) { Write-Error "Missing rules dir: $rulesDir"; exit 1 }

$coreText = Get-Content -LiteralPath $core -Raw
$crossRepoPattern = '`~/Repo/(?!agent-agnostic-harness/)([A-Za-z0-9._/-]+\.md)`'
$localCoreText = [regex]::Replace($coreText, $crossRepoPattern, '')
$failures = New-Object System.Collections.Generic.List[string]

# 1. Every rule file is triggered from the core.
$ruleFiles = Get-ChildItem -LiteralPath $rulesDir -Filter *.md |
             Where-Object { $_.Name -ne 'README.md' }

foreach ($f in $ruleFiles) {
    if ($localCoreText -notmatch [regex]::Escape("rules/$($f.Name)")) {
        $failures.Add("untriggered: instructions/rules/$($f.Name) is never named by AGENTS.md, so nothing will ever open it")
    }
}

# 2. Every referenced rules/ path exists.
$referenced = [regex]::Matches($localCoreText, 'instructions/rules/([A-Za-z0-9._-]+\.md)') |
              ForEach-Object { $_.Groups[1].Value } |
              Sort-Object -Unique

foreach ($name in $referenced) {
    if (-not (Test-Path -LiteralPath (Join-Path $rulesDir $name))) {
        $failures.Add("dangling: AGENTS.md points at instructions/rules/$name, which does not exist")
    }
}

# 3. Cross-repo trigger targets resolve.
#    Some rules are owned by the repository they apply to rather than by the harness - the
#    resume content rules live in Portfolio-Website, because they are worthless context in
#    every other project. The core still names them, so the path still has to resolve, and a
#    sibling repo can be renamed or moved without anything here noticing.
# @() so a single match is still a collection - Sort-Object -Unique returns a bare string
# for one item, and .Count on that throws under Set-StrictMode, which is how install.ps1
# runs this. The check reported cleanly on its own and crashed the installer.
$crossRepo = @([regex]::Matches($coreText, $crossRepoPattern) |
             ForEach-Object { $_.Groups[1].Value } |
             Sort-Object -Unique)

foreach ($rel in $crossRepo) {
    if ($SkipCrossRepoTargets) { break }
    $abs = Join-Path (Split-Path -Parent $RepoRoot) ($rel -replace '/', '\')
    if (Test-Path -LiteralPath $abs) { continue }

    # A missing file and a stale checkout look identical on disk and need opposite fixes.
    # Ask the sibling repo whether the path exists upstream before blaming the rule.
    $siblingRoot = Join-Path (Split-Path -Parent $RepoRoot) (($rel -split '/')[0])
    $upstreamHas = $false
    if (Test-Path -LiteralPath (Join-Path $siblingRoot '.git')) {
        $inRepo = ($rel -split '/', 2)[1]
        $head = (& git -C $siblingRoot symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>$null)
        if (-not $head) { $head = 'origin/HEAD' }
        & git -C $siblingRoot cat-file -e "${head}:${inRepo}" 2>$null
        if ($LASTEXITCODE -eq 0) { $upstreamHas = $true }
    }

    if ($upstreamHas) {
        $failures.Add("stale checkout: AGENTS.md points at ~/Repo/$rel, which exists upstream but not in the working tree at $siblingRoot - that checkout is behind its default branch, so bring it forward rather than rewriting the rule")
    } else {
        $failures.Add("dangling cross-repo: AGENTS.md points at ~/Repo/$rel, which does not exist - the rule it triggers is unreachable")
    }
}

# 4. The hot path has not regrown.
$coreBytes = (Get-Item -LiteralPath $core).Length
if ($coreBytes -gt $MaxCoreBytes) {
    $failures.Add("oversize: AGENTS.md is $coreBytes bytes, over the $MaxCoreBytes ceiling - move conditional detail into instructions/rules/ rather than raising this")
}

Write-Host "rule triggers" -ForegroundColor Green
Write-Host ("  core: {0:N0} bytes (ceiling {1:N0})" -f $coreBytes, $MaxCoreBytes)
Write-Host ("  rule files: {0}; triggered references: {1}; cross-repo targets: {2}" -f $ruleFiles.Count, $referenced.Count, $crossRepo.Count)
if ($SkipCrossRepoTargets) { Write-Host '  cross-repo target verification skipped for this checkout' }

if ($failures.Count -gt 0) {
    foreach ($msg in $failures) { Write-Host "  $msg" -ForegroundColor Red }
    exit 1
}

Write-Host "  all rule files triggered and all checked references resolve" -ForegroundColor Green
exit 0
