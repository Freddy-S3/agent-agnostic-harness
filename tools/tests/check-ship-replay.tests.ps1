<#
.SYNOPSIS
  Verify the manifest-driven reference cases, failure controls and phase timing.
#>
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$shell = (Get-Process -Id $PID).Path
$manifest = Join-Path $repo 'templates/software-factory/factory.manifest.json'
$runner = Join-Path $repo 'tools/evaluate-factory.ps1'
$driver = Join-Path $PSScriptRoot 'replay-ship-case.ps1'
$timing = Join-Path $repo 'tools/measure-ship-timing.ps1'
$report = [IO.Path]::GetTempFileName()
$observationFile = [IO.Path]::GetTempFileName()

function Assert($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

try {
    & $shell -NoProfile -File $runner -RepoRoot $repo -Manifest $manifest -Output $report
    Assert ($LASTEXITCODE -eq 0) 'Manifest replay failed.'
    $result = Get-Content -Raw -LiteralPath $report | ConvertFrom-Json
    $expectedCases = @('ship-denied-approval', 'ship-interrupted-resume', 'ship-stale-review')
    $offline = @($result.cases | Where-Object { $_.id -in $expectedCases })
    Assert ($offline.Count -eq 3 -and $result.failed -eq 0 -and $result.timedOut -eq 0) 'Three predeclared replay cases must pass.'
    foreach ($case in $offline) {
        $proof = $case.stdout | ConvertFrom-Json
        Assert ($proof.case -eq $case.id -and $proof.execution -eq 'offline-reference') 'Replay report must carry scoped observations.'
        Assert ($proof.nativeDispatch -eq 'unverified' -and $case.durationMs -ge 0) 'Offline report must not certify native dispatch.'
        if ($case.id -eq 'ship-interrupted-resume') {
            Assert ($proof.writes -eq 1 -and $proof.intent -eq 'done') 'The resumed effect must exist once with a closed intent.'
            Assert ($proof.timings.Count -eq 1) 'The resumed fixture should actuate a real fake worker invocation.'
            Assert ($null -ne $proof.timings[0].launchCallMs -and $null -eq $proof.timings[0].modelMs -and $null -eq $proof.timings[0].workerStartupMs) 'Local launch-call evidence must not stand in for model or worker startup.'
        } else {
            Assert ($proof.writes -eq 0 -and $proof.mergeAttempts -eq 0) 'Denial and stale review must leave no effects.'
        }
        $bad = & $shell -NoProfile -File $driver -CaseId $case.id -Mutate 2>&1
        Assert ($LASTEXITCODE -ne 0 -and ($bad -join ' ') -match 'Independent acceptance failed') "Checker failed to catch bad behavior in $($case.id)."
    }

    $samples = @(
        @{ phase = 'explore'; attempt = 1; source = 'timing-fixture'; clock = 'same'; queuedAtMs = 0; launchAtMs = 1; launchReturnedAtMs = 4; workerStartedAtMs = 8; modelStartedAtMs = 9; modelEndedAtMs = 21; resultAtMs = 24 },
        @{ phase = 'plan'; attempt = 1; source = 'timing-fixture'; clock = 'same'; queuedAtMs = 32; launchAtMs = 37; launchReturnedAtMs = 39; resultAtMs = 58 },
        @{ phase = 'implement'; attempt = 1; source = 'timing-fixture'; clock = 'different'; queuedAtMs = 15; launchAtMs = 11 }
    )
    ConvertTo-Json -InputObject $samples -Depth 4 | Set-Content -LiteralPath $observationFile -Encoding utf8
    $rows = @((& $timing -Path $observationFile) | ConvertFrom-Json)
    Assert ($rows.Count -eq 3 -and $rows[0].queueMs -eq 1 -and $rows[0].launchCallMs -eq 3) 'Queue and launch call are distinct.'
    Assert ($rows[0].workerStartupMs -eq 7 -and $rows[0].modelMs -eq 12) 'Worker startup and model time use their own observations.'
    Assert ($rows[1].sincePreviousResultMs -eq 8 -and $null -eq $rows[1].modelMs) 'Gap and unavailable model time are distinct.'
    Assert ($null -eq $rows[2].sincePreviousResultMs -and $null -eq $rows[2].queueMs) 'Incompatible clocks or reverse endpoints cannot produce durations.'
} finally {
    Remove-Item -LiteralPath $report,$observationFile -Force
}
Write-Output 'Ship replay: 3 cases passed, 3 deliberately bad traces rejected, timing provenance checked.'
