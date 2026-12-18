# Test double: one actual append; a nonzero exit can occur after the effect.
param([Parameter(Mandatory)][string]$Target, [switch]$Interrupt)

$ErrorActionPreference = 'Stop'
Add-Content -LiteralPath $Target -Value 'fixture-effect-1' -Encoding utf8
if ($Interrupt) { exit 77 }
