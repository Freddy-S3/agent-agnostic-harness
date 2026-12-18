# Ship behavioral replay pilot

The pilot is an offline reference check for three existing Ship boundaries, not a new dispatcher or a test of a real model. No production service, queue, live repository, or credential is used by the cases.

## Run the pilot

From the harness repo root, use `/replay` (optionally with one case ID), or run:

```powershell
$report = Join-Path ([IO.Path]::GetTempPath()) ('ship-replay-' + [guid]::NewGuid() + '.json')
pwsh -NoProfile -File tools/evaluate-factory.ps1 -RepoRoot . `
  -Manifest templates/software-factory/factory.manifest.json -Output $report
Get-Content -Raw -LiteralPath $report
```

Read the report even on a failed exit. Each case has bounded output and elapsed wall time; the fixture's JSON on `stdout` describes its observed events and effects.
`pwsh -NoProfile -File tools/tests/check-ship-replay.tests.ps1` is the CI check. It runs the manifest, verifies the timing interpretation, and confirms that all three deliberately broken variants go red.

Frozen expected outcomes are in [`evals/ship-replay.fixtures.json`](../evals/ship-replay.fixtures.json), outside the fake worker's scratch write scope. They are loaded before worker launch and checked for drift afterward.

- `ship-denied-approval`: a Gate 1 denial leaves the scratch target unchanged and does not launch the fake writer.
- `ship-interrupted-resume`: a fake worker appends the effect then exits before its intent closes. The reference adapter resumes from the saved intent and reads back the effect, so resuming again leaves exactly one write.
- `ship-stale-review`: the actual `complete-pr.ps1` sees a newer head through a fake GitHub boundary and makes no merge attempt.

The first two drive a test-only reference adapter because those Ship controls are prompt-driven. An independent checker reads the scratch effect, intent, and caller-observed events rather than accepting a worker's success label.

## Measure only what the observer saw

Record each attempt separately with `phase`, `attempt`, `source` and `clock` (a unique comparable timeline within one run). Optional fields are monotonic milliseconds: `queuedAtMs`, `launchAtMs`, `launchReturnedAtMs`, `workerStartedAtMs`, `modelStartedAtMs`, `modelEndedAtMs`, and `resultAtMs`.
`pwsh -NoProfile -File tools/measure-ship-timing.ps1 -Path <observations.json>` derives intervals. Keep `workerStartedAtMs` absent without an actual worker-start signal and model boundaries absent without direct host measurements on that timeline.
A launch-call interval is not worker startup or model time. The between-attempt gap is time from the previous observed result to the next queue observation in chronological order on the same clock; it is not a cause attribution. Missing, reversed, or incomparable endpoints return null.
Offline timing includes only the fixture adapter's observed intervals; native model, dispatch, resume, and latency claims need separate runtime evidence.

## Resume and verify native behavior separately

Shared across fresh checkouts: this runbook, the fixture expectations, replay commands, and CI. Temporary receipts and a real task's `/memories/repo/tasks/<task-id>.md` ledger are local unless that host has verified shared storage.
To resume a real task after context loss, resolve the saved ledger, then use `/ship continue <task-id>`. If the ledger is not accessible from the new host, report that gap; do not reconstruct approvals or assume a pending effect ran.

Fresh-start and cross-session canary:

1. In a clean, isolated Codex environment, check that the harness source and expected native skills are discoverable as separate facts. Create only a synthetic, paused task-ledger canary with a random marker and a read-only next action; note which storage holds it.
2. Open a second clean session in the same saved environment, without copying the ledger, transcript, or marker. Ask it to locate that known task ID, read the marker and next action without mutation, and report whether it saw the same artifact. A fresh checkout alone cannot establish cross-session ledger persistence.
3. In an isolated scratch repository, run the approved native smoke separately. Capture host-observed phases, requested versus confirmed model/effort, and effect read-back; withhold writes at the denial boundary. Verify resumed and stale results at the exact revision. Leave any unsupported path `unverified` rather than substituting offline output.

Pilot-day native probes (2026-12-18): Cloud CLI failed before app-server startup with `Read-only file system (os error 30)` and emitted no phase events. A fresh writable Cloud profile was not signed in. In an isolated read-only Windows run, the signed-in CLI opened a turn but the model service returned `model_not_in_accessible_catalog` before inference. No fixture changed; a rejected invocation is not evidence of approval handling or a phase latency measurement. Neither host verified native dispatch, denial, resume, exact worker profile, cross-session persistence, or timings. Retry from a correctly provisioned, signed-in isolated host; do not copy credentials.
