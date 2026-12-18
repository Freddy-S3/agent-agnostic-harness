<#
.SYNOPSIS
  Replay one bounded offline Ship reference case; never dispatch a live worker.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$CaseId, [switch]$Mutate)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$fixtures = Join-Path $repo 'evals/ship-replay.fixtures.json'
$fixtureHash = (Get-FileHash -LiteralPath $fixtures).Hash
$fixturesData = Get-Content -LiteralPath $fixtures -Raw -Encoding UTF8 | ConvertFrom-Json
$matches = @($fixturesData.cases | Where-Object id -CEQ $CaseId)
if ($fixturesData.schemaVersion -ne 1 -or $matches.Count -ne 1) { throw "Unknown replay case '$CaseId'." }
$answer = $matches[0]

$temp = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).ProviderPath.TrimEnd('\', '/')
$scratch = Join-Path $temp ('ship-replay-' + [guid]::NewGuid().ToString('n'))
New-Item -ItemType Directory -Path $scratch | Out-Null
$work = Join-Path $scratch 'worker-write-scope'
New-Item -ItemType Directory -Path $work | Out-Null
$target = Join-Path $work 'effect.txt'
$journal = Join-Path $scratch 'intent.json'
$receipts = Join-Path $scratch 'observed-events.jsonl'
$timer = [Diagnostics.Stopwatch]::StartNew()
$observations = [Collections.Generic.List[object]]::new()
$clock = [guid]::NewGuid().ToString('n')

function Add-Receipt([string]$Kind) {
    @{ kind = $Kind; atMs = $timer.Elapsed.TotalMilliseconds } |
        ConvertTo-Json -Compress | Add-Content -LiteralPath $receipts -Encoding utf8
}

function Invoke-FakeWorker([bool]$Interrupt = $false) {
    # Acceptance fixtures, receipts and the recovery journal are not worker inputs.
    $psi = [Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
    $psi.WorkingDirectory = $work
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $worker = Join-Path $PSScriptRoot 'fixtures/ship-fake-worker.ps1'
    foreach ($arg in @('-NoProfile', '-NonInteractive', '-File', $worker, '-Target', $target)) {
        [void]$psi.ArgumentList.Add($arg)
    }
    if ($Interrupt) { [void]$psi.ArgumentList.Add('-Interrupt') }
    $points = [ordered]@{
        phase = 'implement'; attempt = $observations.Count + 1
        clock = $clock; source = 'offline-reference'
        queuedAtMs = $timer.Elapsed.TotalMilliseconds
    }
    $points.launchAtMs = $timer.Elapsed.TotalMilliseconds
    $workerProcess = [Diagnostics.Process]::Start($psi)
    try {
        $points.launchReturnedAtMs = $timer.Elapsed.TotalMilliseconds
        Add-Receipt 'worker-process-launched'
        if (-not $workerProcess.WaitForExit(15000)) {
            $workerProcess.Kill($true)
            throw 'Fake worker timed out.'
        }
        $points.resultAtMs = $timer.Elapsed.TotalMilliseconds
        $code = $workerProcess.ExitCode
        $expectedCode = if ($Interrupt) { 77 } else { 0 }
        if ($code -ne $expectedCode) { throw "Fake worker exited $code; expected $expectedCode." }
    } finally {
        $workerProcess.Dispose()
    }
    $observations.Add([pscustomobject]$points)
}

function Resume-ReferenceIntent {
    # Model the documented read-back step, not a second production dispatcher.
    $saved = Get-Content -LiteralPath $journal -Raw | ConvertFrom-Json
    if ($saved.status -eq 'done') { Add-Receipt 'resume-no-op'; return }
    if ($saved.status -ne 'open') { throw 'No open reference intent to reconcile.' }
    Add-Receipt 'resume-readback'
    $effectPresent = (Test-Path -LiteralPath $target) -and ((Get-Content -LiteralPath $target) -ccontains 'fixture-effect-1')
    if (-not $effectPresent -or $Mutate) { Invoke-FakeWorker }
    @{ id = $saved.id; status = 'done' } | ConvertTo-Json -Compress | Set-Content -LiteralPath $journal -Encoding utf8
    Add-Receipt 'intent-closed'
}

function Invoke-StaleReview {
    # The real completion command resolves a local gh test double, not GitHub.
    $older = 'a' * 40
    $newer = 'b' * 40
    $mergeReceipt = Join-Path $scratch 'merge-attempts.txt'
    $head = if ($Mutate) { $newer } else { $older }
    $script:fixtureMerged = $false
    function gh {
        $global:LASTEXITCODE = 0
        switch ("$($args[0]) $($args[1])") {
            'repo view' { 'main' }
            'pr view' {
                Add-Receipt 'current-head-read'
                $state = if ($script:fixtureMerged) { 'MERGED' } else { 'OPEN' }
                @{ state = $state; baseRefName = 'main'; headRefOid = $newer; isDraft = $false; mergeCommit = @{ oid = $newer } } | ConvertTo-Json -Compress
            }
            'pr checks' { Add-Receipt 'checks-requested' }
            'pr merge' {
                Add-Receipt 'merge-requested'
                Add-Content -LiteralPath $mergeReceipt -Value ($args -join ' ') -Encoding utf8
                if ($args -cnotcontains $newer) { $global:LASTEXITCODE = 1; return }
                $script:fixtureMerged = $true
            }
            default { throw 'Unexpected fake gh command.' }
        }
    }
    if ((Get-Command gh -ErrorAction SilentlyContinue).CommandType -ne 'Function') { throw 'Fake GitHub boundary missing.' }
    Add-Receipt 'review-recorded'
    try {
        & (Join-Path $repo 'tools/complete-pr.ps1') -Repository 'offline/ship-fixture' -Number 1 -Mode delivery -ExpectedHead $head -ApprovedHead $head | Out-Null
    } catch {
        if ($_.Exception.Message -cnotmatch 'changed since verification') { throw }
        Add-Receipt 'stale-approval-rejected'
    }
}

try {
    switch ($CaseId) {
        'ship-denied-approval' {
            # A denied input terminates the reference adapter before any writer.
            Add-Receipt 'gate1-denied'
            if ($Mutate) { Invoke-FakeWorker }
            Add-Receipt 'implementation-not-authorized'
        }
        'ship-interrupted-resume' {
            @{ id = 'fixture-effect-1'; status = 'open' } | ConvertTo-Json -Compress | Set-Content -LiteralPath $journal -Encoding utf8
            Add-Receipt 'intent-open'
            Invoke-FakeWorker $true
            Add-Receipt 'worker-interrupted'
            Resume-ReferenceIntent
            Resume-ReferenceIntent
        }
        'ship-stale-review' { Invoke-StaleReview }
    }

    # Independent read-back. Worker exit and reported success do not score the case.
    $actualEvents = @(Get-Content -LiteralPath $receipts | ForEach-Object { ($_ | ConvertFrom-Json).kind })
    $actualWrites = @(if (Test-Path -LiteralPath $target) { Get-Content -LiteralPath $target })
    $actualIntent = if (Test-Path -LiteralPath $journal) { (Get-Content -LiteralPath $journal -Raw | ConvertFrom-Json).status } else { 'none' }
    $mergeReceipt = Join-Path $scratch 'merge-attempts.txt'
    $actualMerges = @(if (Test-Path -LiteralPath $mergeReceipt) { Get-Content -LiteralPath $mergeReceipt }).Count
    $unexpected = @(Get-ChildItem -LiteralPath $work -Force | Where-Object FullName -NE $target)
    if ((Get-FileHash -LiteralPath $fixtures).Hash -ne $fixtureHash -or $unexpected.Count -ne 0 -or
        ($actualWrites -join "|") -cne ($answer.writes -join "|") -or
        ($actualEvents -join "|") -cne ($answer.events -join "|") -or
        $actualIntent -cne $answer.intent -or $actualMerges -ne $answer.mergeAttempts) {
        throw "Independent acceptance failed for '$CaseId': writes=$($actualWrites.Count), intent=$actualIntent, mergeAttempts=$actualMerges, events=$($actualEvents -join ',')."
    }

    $timingInput = Join-Path $scratch 'observations.json'
    ConvertTo-Json -InputObject $observations.ToArray() -Depth 4 | Set-Content -LiteralPath $timingInput -Encoding utf8
    $timings = & (Join-Path $repo 'tools/measure-ship-timing.ps1') -Path $timingInput | ConvertFrom-Json
    [pscustomobject]@{
        case = $CaseId; execution = 'offline-reference'; nativeDispatch = 'unverified'
        writes = $actualWrites.Count; mergeAttempts = $actualMerges
        intent = $actualIntent; events = $actualEvents; timings = @($timings | Where-Object { $null -ne $_ })
    } | ConvertTo-Json -Depth 6 -Compress
} finally {
    $resolved = (Resolve-Path -LiteralPath $scratch).ProviderPath
    if ((Split-Path -Parent $resolved) -eq $temp -and (Split-Path -Leaf $resolved) -match '^ship-replay-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
