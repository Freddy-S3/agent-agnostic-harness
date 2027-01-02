$ErrorActionPreference = 'Stop'
$completion = Join-Path $PSScriptRoot '../complete-pr.ps1'
$head = 'a' * 40
$otherHead = 'b' * 40
$fixture = @{}

function gh {
    $global:LASTEXITCODE = 0
    switch ("$($args[0]) $($args[1])") {
        'repo view' { 'main' }
        'pr view' { $fixture.pull | ConvertTo-Json -Compress }
        'pr checks' {
            $global:LASTEXITCODE = if ($args -contains '--required') { $fixture.requiredExit } else { $fixture.checkExit }
        }
        'pr merge' {
            $fixture.mergeArgs = $args
            $expectedIndex = [Array]::IndexOf($args, '--match-head-commit') + 1
            if ($expectedIndex -eq 0 -or $args[$expectedIndex] -ne $head) { throw 'Missing exact head constraint.' }
            if ($fixture.checkExit -eq 8) { $fixture.pull.autoMergeRequest = @{ mergeMethod = 'SQUASH' } }
            else { $fixture.pull.state = 'MERGED'; $fixture.pull.mergeCommit = @{ oid = $otherHead } }
        }
        default { throw "Unexpected GitHub command: $args" }
    }
}

function Reset-Fixture($CheckExit = 0, $RequiredExit = 0) {
    $fixture.pull = @{ state = 'OPEN'; baseRefName = 'main'; headRefOid = $head; isDraft = $false; autoMergeRequest = $null }
    $fixture.checkExit = $CheckExit
    $fixture.requiredExit = $RequiredExit
    $fixture.mergeArgs = @()
}

function Assert($Condition, $Message) {
    if (-not $Condition) { throw $Message }
}

function Assert-Blocked($Mode, $Message, $ApprovedHead) {
    $caught = $null
    try {
        $params = @{ Repository = 'offline/fixture'; Number = 1; Mode = $Mode; ExpectedHead = $head }
        if ($ApprovedHead) { $params.ApprovedHead = $ApprovedHead }
        & $completion @params | Out-Null
    } catch { $caught = $_.Exception.Message }
    Assert ($caught -match $Message) "Expected rejection matching '$Message', saw '$caught'."
    Assert ($fixture.mergeArgs.Count -eq 0) 'A blocked PR must not call merge.'
}

Reset-Fixture 8 8
$result = & $completion -Repository 'offline/fixture' -Number 1 -Mode personal -ExpectedHead $head
Assert ($fixture.mergeArgs -contains '--auto' -and $result -match 'still open') 'Required pending checks should arm auto-merge and report an open PR.'
$fixture.mergeArgs = @()
$result = & $completion -Repository 'offline/fixture' -Number 1 -Mode personal -ExpectedHead $head
Assert ($fixture.mergeArgs.Count -eq 0 -and $result -match 'still open') 'A retry should recognize auto-merge already enabled for this head.'

Reset-Fixture
$result = & $completion -Repository 'offline/fixture' -Number 1 -Mode personal -ExpectedHead $head
Assert ($fixture.mergeArgs -contains '--auto' -and $result -match 'merged into main') 'A green personal PR should merge through GitHub auto-merge.'

Reset-Fixture 8 0
Assert-Blocked personal 'pending or unsuccessful checks'
Reset-Fixture 1 8
Assert-Blocked personal 'pending or unsuccessful checks'
Reset-Fixture
$fixture.pull.headRefOid = $otherHead
Assert-Blocked personal 'changed since verification'
Reset-Fixture
Assert-Blocked delivery 'requires an explicit lgtm'
Reset-Fixture 8 8
Assert-Blocked delivery 'pending or unsuccessful checks' $head

Reset-Fixture
$result = & $completion -Repository 'offline/fixture' -Number 1 -Mode delivery -ExpectedHead $head -ApprovedHead $head
Assert ($fixture.mergeArgs -notcontains '--auto' -and $result -match 'merged into main') 'Delivery must merge only the approved head after checks pass.'
Write-Output 'PR completion checks passed.'
