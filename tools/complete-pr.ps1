[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[^/\s]+/[^/\s]+$')][string] $Repository,
    [Parameter(Mandatory)][ValidateRange(1, [int]::MaxValue)][int] $Number,
    [Parameter(Mandatory)][ValidateSet('personal', 'delivery')][string] $Mode,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{40}$')][string] $ExpectedHead,
    [ValidatePattern('^[0-9a-fA-F]{40}$')][string] $ApprovedHead,
    [ValidateSet('squash', 'merge', 'rebase')][string] $Method = 'squash'
)

$ErrorActionPreference = 'Stop'
if ($Mode -eq 'delivery' -and $ApprovedHead -ne $ExpectedHead) {
    throw 'Delivery requires an explicit lgtm for the current head before merging.'
}

$default = gh repo view $Repository --json defaultBranchRef --jq .defaultBranchRef.name
if ($LASTEXITCODE -ne 0 -or -not $default) { throw 'Could not resolve the repository default branch.' }
$metadata = gh pr view $Number -R $Repository --json baseRefName,headRefOid,state,isDraft,autoMergeRequest
if ($LASTEXITCODE -ne 0) { throw 'Could not read the pull request.' }
$pr = $metadata | ConvertFrom-Json
if ($pr.baseRefName -cne $default) { throw "PR #$Number must target '$default'." }
if ($pr.headRefOid -ne $ExpectedHead) { throw "PR #$Number changed since verification." }
if ($pr.state -eq 'MERGED') { return }
if ($pr.state -ne 'OPEN' -or $pr.isDraft) { throw "PR #$Number must be open and ready for review." }

gh pr checks $Number -R $Repository
$checkExit = $LASTEXITCODE
$canQueue = $false
if ($Mode -eq 'personal' -and $checkExit -eq 8) {
    # Only queue a pending head when GitHub itself is waiting on required checks.
    gh pr checks $Number -R $Repository --required
    $canQueue = $LASTEXITCODE -eq 8
}
if ($checkExit -ne 0 -and -not $canQueue) {
    throw "PR #$Number has pending or unsuccessful checks. Recheck the current head before proceeding."
}

$mergeOptions = @("--$Method", '--match-head-commit', $ExpectedHead)
if ($Mode -eq 'personal') { $mergeOptions += '--auto' }
if ($Mode -ne 'personal' -or -not $pr.autoMergeRequest) {
    gh pr merge $Number -R $Repository @mergeOptions
    if ($LASTEXITCODE -ne 0) { throw "GitHub did not accept the merge request for PR #$Number." }
}

$readback = gh pr view $Number -R $Repository --json state,baseRefName,headRefOid,mergeCommit,autoMergeRequest
if ($LASTEXITCODE -ne 0) { throw 'Could not verify the merge result.' }
$result = $readback | ConvertFrom-Json
if ($result.baseRefName -cne $default -or $result.headRefOid -ne $ExpectedHead) {
    throw "PR #$Number changed during the merge request. Verify the current head and base."
}
if ($result.state -eq 'MERGED' -and $result.mergeCommit.oid) {
    Write-Output "PR #$Number merged into $default at $($result.mergeCommit.oid)."
    return
}
if ($Mode -eq 'personal' -and $result.state -eq 'OPEN' -and $result.autoMergeRequest) {
    Write-Output "Auto-merge enabled for PR #$Number at $ExpectedHead. The PR is still open."
    return
}
throw "PR #$Number has not landed on '$default' and auto-merge could not be confirmed. Check for a merge queue before retrying."
