<#
.SYNOPSIS
  Split observed Ship phase timings on one clock. Missing evidence yields null.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path)

$ErrorActionPreference = 'Stop'
$observations = Get-Content -Raw -LiteralPath $Path -Encoding UTF8 | ConvertFrom-Json

function Get-Interval($Start, $End) {
    if ($null -eq $Start -or $null -eq $End) { return $null }
    if ($Start -isnot [ValueType] -or $End -isnot [ValueType] -or $Start -is [bool] -or $End -is [bool]) { return $null }
    $first = [double]$Start
    $last = [double]$End
    if ([double]::IsNaN($first) -or [double]::IsNaN($last) -or [double]::IsInfinity($first) -or [double]::IsInfinity($last) -or $first -lt 0 -or $last -lt $first) { return $null }
    return [math]::Round($last - $first, 3)
}

$previous = $null
$timings = @(
    foreach ($phase in $observations) {
        if (-not $phase.phase -or -not $phase.clock -or -not $phase.source) {
            throw 'Each timing observation requires phase, clock and source.'
        }
        $gap = if ($previous.clock -ceq $phase.clock) { Get-Interval $previous.resultAtMs $phase.queuedAtMs } else { $null }
        [pscustomobject]@{
            phase = $phase.phase
            attempt = $phase.attempt
            clock = $phase.clock
            source = $phase.source
            totalObservedMs = Get-Interval $phase.queuedAtMs $phase.resultAtMs
            queueMs = Get-Interval $phase.queuedAtMs $phase.launchAtMs
            launchCallMs = Get-Interval $phase.launchAtMs $phase.launchReturnedAtMs
            workerStartupMs = Get-Interval $phase.launchAtMs $phase.workerStartedAtMs
            modelMs = Get-Interval $phase.modelStartedAtMs $phase.modelEndedAtMs
            sincePreviousResultMs = $gap
        }
        $previous = $phase
    }
)
ConvertTo-Json -InputObject $timings -Depth 4 -Compress
