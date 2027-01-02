---
name: replay
description: "Run the software factory's local replay evaluator for a project manifest. Use when the user invokes replay or closing needs regression evidence for a factory change."
user-invocable: true
---

# Replay

Accept `$replay [case-id]` or `$replay --manifest <path> [case-id]`.
Resolve the target project from the current task and use its worktree, including proposed changes when closing is evaluating them.
Use the project manifest named in its instructions or ledger, then a root `factory.manifest.json` if present.
For the harness repository itself, fall back to `templates/software-factory/factory.manifest.json`.
If no manifest can be resolved, report the missing manifest and link to the harness template.

Read each selected case command and confirm it is in scope before execution.
Manifest commands are executable local work and do not grant permission for unrelated effects.
Resolve the evaluator at `tools/evaluate-factory.ps1` in the harness checkout that supplies this skill, or use the task worktree's evaluator when that worktree is the harness under test.
Always pass the target worktree explicitly as `-RepoRoot`.
Choose a unique report path outside version control and keep the report for the handoff.

```powershell
pwsh -NoProfile -File <evaluator> -RepoRoot <worktree> -Manifest <manifest> -Output <report>
```

Pass `-CaseId <id>` when one case is selected.
Read the report even if the evaluator exits nonzero.
Report passed, failed, and timed-out case counts, elapsed time, and the report path.
If the evaluator exits before writing a report, report its error.
Compare results to a prior run only when the cases and measurement conditions are comparable.

## Versioned model and hard-task replays

For model, prompt, retrieval, or budget changes, use the repository's existing evaluator with a versioned case set that includes hard tasks, paraphrases, and near-miss unsupported questions.
Keep stable IDs and expected sources, required facts, or abstention outcomes with the cases; run the same regression set before and after the change while holding profile, inputs, prompt, temperature, run count, and service settings constant except for the variable under test.
Record the app revision, case-set revision, exact model identifier or revision, profile and limits, comparison metrics, usage, latency, and report paths; mark results non-comparable when those conditions differ.
Apply pass/fail gates to the named regression set and keep a separately labeled challenge set diagnostic, outside the gate and out of tuning.
Replay is pre-release evidence; after release, measure the same objective through the real deployed telemetry or user path and keep it distinct from local replay results.

For the harness's Ship pilot, see [Ship behavioral replay](../../docs/SHIP-REPLAY.md) for the three frozen cases, offline timing fields, and a separate native smoke/resume procedure.
An offline reference case can establish its own observed effects and reject broken controls; it cannot establish live dispatch, model selection, or cross-session persistence.
Keep those results separate when reporting.
