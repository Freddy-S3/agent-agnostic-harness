# Software factory contract

The software factory is a versioned loop from intake through monitoring and feedback.

`/ship` owns the interactive six-phase execution loop.
`tools/queue-runner.ps1` owns one-item selection, checkpointing, and resumability.
`tools/validate-factory-result.ps1` owns the machine-checkable handoff contract.
`tools/check-factory-progress.ps1` detects idle or repeating worker event sequences.
`tools/evaluate-factory.ps1` replays representative local cases and records outcome, latency, and optional run metrics.

## Result contract

Every phase or worker result should carry `schemaVersion: 1`, a `runId`, a `phase`, an explicit `status`, timestamps, a summary, and evidence.

Valid statuses are `completed`, `partial`, `failed`, `blocked`, `cancelled`, `rejected`, `stale`, and `unknown`.
An incomplete result carries a `nextAction`.
Failed, blocked, stale, and unknown results also carry a `failureReason`.
Unknown results carry an `unknownReason`; a timeout is not silently converted into failure.

Evidence carries a kind, reference, source, revision, and `asOf` timestamp so a later decision can check provenance and freshness.

Side effects carry an identity, operation, idempotency key, and confirmation read-back.
A result is not complete while a side effect is only planned, submitted, or unknown.

Progress records event count and can mark a repeated signature or a stall.
Completed results cannot claim to be stalled or repeating.
The independent JSONL progress check fails after a configured idle or repeated-signature threshold, so a worker cannot certify its own lack of progress as success.

Resources record fan-out and its budget, plus any available token, latency, or cost measurements.
The validator refuses a result that exceeds the configured fan-out budget.

## Manifest and replay

Start from [`templates/software-factory/factory.manifest.json`](../templates/software-factory/factory.manifest.json).
Keep the manifest in the project repository beside the workflow it describes.
Review commands before running them because evaluation cases are executable local commands.

In Codex, invoke `$replay` to run the current project's manifest, or `$replay <case-id>` for one case.
Use `$replay --manifest <path>` for a manifest in a custom location.
Closing invokes replay for factory or case changes and reuses matching evidence from Ship verification when available.

Run a replay evaluation with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/evaluate-factory.ps1 `
  -Manifest templates/software-factory/factory.manifest.json `
  -Output .software-factory/runs/latest.json
```

The report preserves case origin, expected and actual exit status, latency, bounded output, and optional metrics loaded from a case `metricsPath`.
A case's optional `maxDurationMs` covers both command execution and output collection. On timeout, the evaluator attempts to terminate the live process tree, allows up to one second for remaining output, and records the case as `timeout`. Keep replay commands in the foreground so their children stay in the managed process tree.
Use the report to compare harness changes against a representative baseline.

## Human decisions

The factory keeps human gates for product intent, security, destructive effects, review, and reflection.
The gate text must be emitted as a standalone visible response so a host's progress UI cannot hide the approval boundary.
Every approved `/ship` implementation also refreshes or creates `docs/PROJECT-CONTEXT.md`.

## Running against the private queue in Cloud

Use the saved Cloud environment that mounts the owning repositories and provides the AWS OIDC identity.
Give each run a writable queue directory via `CLAUDE_HARNESS_QUEUE_DIR` and a checkpoint directory accessible to later firings.
Use PowerShell 7 and Node.js 24 with the environment proxy and system CA trust enabled.
Supply the existing queue token through `QUEUE_SYNC_TOKEN` or `QUEUE_SYNC_TOKEN_FILE`.
With AWS OIDC, the approved profile can read the SecureString `/queue-relay/unlock-token` in `us-east-1` into the sync process.

Have the website subagent run `node --use-env-proxy --use-system-ca tools/queue-sync.mjs sync --queue-dir <queue-dir>` before selection.
Select one phone item per firing.
Keep the website claim verified before starting substantive work, and have the same website subagent sync and verify completion or pause updates.
Queue writes use the authenticated API.

```powershell
pwsh -NoProfile -File tools/queue-runner.ps1 start -Gate phone -QueueDir <queue-dir> -RepoRoot /workspace -CheckpointDir <persistent-checkpoints> -RequireResumeCheckpoint
```

`-RepoRoot` resolves imported Windows `Repo` paths to matching mounted Git checkouts.
Use the same checkpoint directory for every runner action.
The runner skips work with unfinished dependencies or an unavailable resume checkpoint.
If a missing resume checkpoint is the only barrier to eligible work, the runner returns exit code 6 so the factory can reconcile the earlier work before resuming.
