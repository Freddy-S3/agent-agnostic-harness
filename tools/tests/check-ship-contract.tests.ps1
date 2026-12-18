<#
.SYNOPSIS
  Check the user-visible /ship gate and automatic context contract.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$script:Failures = 0
$script:Ran = 0

function Assert($condition, [string]$label) {
    $script:Ran++
    if ($condition) { return }
    $script:Failures++
    Write-Host "FAIL  $label" -ForegroundColor Red
}

$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSCommandPath))
$ship = Get-Content -Raw -LiteralPath (Join-Path $root 'skills\ship\SKILL.md')
$core = Get-Content -Raw -LiteralPath (Join-Path $root 'instructions\AGENTS.md')
$router = Get-Content -Raw -LiteralPath (Join-Path $root 'skills\faruk\ROUTER-CONTRACT.md')
$harness = Get-Content -Raw -LiteralPath (Join-Path $root 'HARNESS.md')
$duck = Get-Content -Raw -LiteralPath (Join-Path $root 'skills\ship-rubber-duck\SKILL.md')

$planPhase = [regex]::Match($ship, '(?ms)^### Phase 1-2: Plan[^\r\n]*\r?\n(.*?)^### Phase 3:').Groups[1].Value
$implementPhase = [regex]::Match($ship, '(?ms)^### Phase 3: Implement[^\r\n]*\r?\n(.*?)^### Phase 4:').Groups[1].Value
$reviewPhase = [regex]::Match($ship, '(?ms)^### Phase 5: Evaluate[^\r\n]*\r?\n(.*?)^### Phase 6:').Groups[1].Value
$duckLink = '\[Ship rubber duck\]\(\.\./ship-rubber-duck/SKILL\.md\)'

$profiles = Get-Content -Raw -LiteralPath (Join-Path $root 'skills/ship/phase-profiles.json') | ConvertFrom-Json
$planWorker = Get-Content -Raw -LiteralPath (Join-Path $root 'skills/ship-plan/SKILL.md')
$reviewWorker = Get-Content -Raw -LiteralPath (Join-Path $root 'skills/ship-review/SKILL.md')
$implementWorker = Get-Content -Raw -LiteralPath (Join-Path $root 'skills/ship-implement/SKILL.md')

Write-Host 'check-ship-contract.tests' -ForegroundColor Cyan

Assert ($ship -match 'An explicit request to run the harness Ship by its `skills/ship/SKILL\.md` path has the same delivery-mode semantics') 'explicit harness file invocation selects delivery mode'
Assert ($ship -match 'Use native skill loading when it resolves to that file\. Otherwise open the file directly') 'phase execution falls back to the harness file'
Assert ($implementWorker -match 'Otherwise the parent performs the same context step after the main implementation') 'context capture runs inline without isolation'


Assert ($ship -match '## Human-visible gates') 'ship names the human-visible gate contract'
Assert (($ship -split 'Stop with the complete Gate 1 block').Count -eq 2) 'Gate 1 is required as a standalone response'
Assert (($ship -split 'Stop with the complete Gate 2 block').Count -eq 2) 'Gate 2 is required as a standalone response'
Assert (($ship -split 'Stop with the complete Gate 3 block').Count -eq 2) 'Gate 3 is required as a standalone response'
Assert ($ship -match 'Elapsed-time.*never replace') 'telemetry cannot replace gate text'
Assert ($ship -match 'After every `proceed`, run the context step') 'proceed always schedules context capture'
Assert ($ship -match 'After every approved implementation, always run the context worker') 'every approved implementation reviews and refreshes project context'
Assert ($ship -notmatch 'proceed \+ context') 'ship no longer exposes the optional context shortcut'
Assert ($harness -notmatch 'proceed \+ context') 'harness guide no longer exposes the optional context shortcut'
Assert ($ship -match 'Planning reminder: default = auto \+ no time limit') 'Ship displays the quick mode and timing reminder'
Assert ($ship -match 'Planning setup\? Reply `default`') 'Ship asks one compact mode and timing question'
Assert ($ship -match 'tools/check-repository\.ps1 -Path <target>') 'professional Ship checks the target repository'
Assert ($ship -match 'Personal mode skips this preflight') 'personal mode skips repository initialization'
Assert ($ship -match 'Repository: <resolved Git root and commit state') 'Gate 1 shows repository state'
Assert ($ship -match 'missing - initialization required') 'missing repositories are visible at Gate 1'
Assert ($ship -match 'tools/check-repository\.ps1 -Path <target> -Initialize') 'initialization happens only after proceed'
Assert ($harness -match 'tools/check-repository\.ps1') 'harness guide documents repository preflight'
Assert ($core -match 'human-typed `/ship` also runs delivery mode') 'direct Ship invocation selects delivery mode'
Assert ($core -match 'automatically.*`/ship` inherits the current route') 'automatic Ship preserves the active route'
Assert ($router -match 'human-typed `/ship <task>` starts a delivery-mode route') 'router contract records direct Ship mode'
Assert ($router -match 'selected automatically by `/faruk`.*preserves the existing') 'router contract preserves personal auto-Ship mode'
Assert ($ship -match 'human-typed `/ship <task>` selects professional delivery mode') 'Ship records direct invocation behavior'
Assert ($ship -match 'automatically for an ordinary request.*inherit the current') 'Ship records automatic invocation behavior'
Assert ($ship -match 'pull request target is always the repository default branch') 'Ship requires PRs to target the repository default branch'
Assert ($ship -match 'At closeout, verify `gh pr view <number> --json baseRefName` reports that default branch') 'Ship verifies the actual GitHub PR base at closeout'
Assert ($ship -match 'Never count a merge into a feature branch as delivery') 'Ship does not count feature-branch merges as completion'
Assert ($harness -match 'When you type `/ship` yourself.*professional delivery mode') 'harness guide explains direct Ship mode'

Assert ($duck -match '(?ms)\A---\r?\nname: ship-rubber-duck\r?\n.*?^---\s.*^## Planning\r?$.*^## Review\r?$.*^## Result\r?$') 'the portable skill defines planning, review, and a result'
Assert ($duck -notmatch '(?m)^disable-model-invocation:\s*true') 'the skill remains model-invocable'
Assert ($planWorker -match "(?s)Then apply \[Plan\]\(\.\./plan/SKILL\.md\).*?run $duckLink in planning mode" -and $planPhase -match '(?s)\[Plan phase\].*?require current planning rubber-duck evidence.*?GATE 1 - PLAN') 'planning skill and gate require current rubber-duck evidence'
Assert ($implementPhase -match '(?s)Require a clear planning rubber-duck result.*?Dispatch \[Implement phase\]' -and $implementWorker -match 'Load \[New Feature\]') 'implementation checks current planning before dispatch'
Assert ($reviewWorker -match "(?s)The synthesis owner must reconcile duplicate findings.*?Before finalizing .*? verdict, run $duckLink in review mode against the settled diff and validation evidence" -and $reviewPhase -match 'Use the worker.s complete verdict in Gate 2') 'settled review and gate use the full verdict and current challenge'
Assert ($reviewPhase -match '(?s)require a current review rubber-duck result, including after any rerun, resume, personal run, or `skip review`.*?GATE 2 - CODE REVIEW') 'review reruns, resumes, and gate-free paths require a current result'

Assert ($profiles.version -eq 1) 'phase profile schema version is explicit'
Assert (($profiles.phases.id -join ',') -eq 'explore,plan,implement,synthesize,review,reflect') 'all six phases have an ordered dispatch mapping'
Assert ($profiles.orchestrator.mode -eq 'inherit-current-session' -and -not $profiles.orchestrator.model) 'orchestrator inherits the selected conversation model'
Assert ($profiles.worker.model -eq 'gpt-6-luna' -and $profiles.worker.reasoningEffort -eq 'max') 'workers request Luna Max'
Assert ($ship -match 'spawn_agent.*model.*reasoning_effort' -and $ship -match 'requested profile, observed profile or unverified') 'host model binding is explicit and recorded'
Assert ($ship -match 'pause only the affected phase.*--allow-inline') 'unsupported exact model never substitutes silently'
Assert ($ship -match 'The orchestrator keeps the model and reasoning effort already selected for the current chat') 'active turn cannot claim an orchestrator model change'
Assert ($ship -match 'Only the orchestrator updates the master ledger') 'master ledger has one owner'
foreach ($phase in $profiles.phases) {
    $name = 'ship-' + $phase.id
    $worker = Get-Content -Raw -LiteralPath (Join-Path $root $phase.skill)
    $expectedAccess = if ($phase.id -in 'implement','synthesize') { 'scoped-write' } else { 'read-only' }
    Assert (($phase.skill -eq "skills/$name/SKILL.md") -and ($worker -match "(?m)^name: $name\s*$") -and ($worker -match '(?m)^disable-model-invocation: false\s*$')) "$name has a discoverable canonical skill"
    Assert (($phase.access -eq $expectedAccess) -and ($worker -match 'phase handoff contract') -and ($worker -notmatch ' GATE [123] -')) "$name preserves phase ownership and handoff"
}
Assert ($ship -match 'Implement phase' -and $implementPhase -notmatch 'Load \[New Feature\]') 'Ship dispatches instead of repeating implementation'
Assert ($ship -match 'Dispatch \[Synthesize\]' -and $ship -match 'Dispatch \[Reflect\]') 'synthesis and closing are dispatched explicitly'

if ($script:Failures -gt 0) {
    Write-Host ("check-ship-contract.tests: {0} assertion(s) failed out of {1}" -f $script:Failures, $script:Ran) -ForegroundColor Red
    exit 1
}
Write-Host ("check-ship-contract.tests: {0} assertions passed" -f $script:Ran) -ForegroundColor Green
exit 0
