---
name: learn
description: Review real friction from queue logs, the tracker archive, and PR activity across every repo the harness has touched, then apply grounded, evidence-cited refinements to the harness's own skills. Use when Faruk wants the harness to self-improve from what actually happened, or asks to run or invoke /learn. Use --audit for one evidence-backed proposal without applying changes.
user-invocable: true
---

# Learn

The harness's own self-improvement loop. Everything else in this repo does work for Faruk; this skill turns what happened while doing that work into edits to the harness itself.

Follow the [shared proactive workflow rule](../../instructions/rules/proactive-workflows.md) when a supported finding becomes a workflow change. Use its phone-visible delivery and recurring-work guidance when applicable.

The one rule that matters more than any process step below: a finding without a citable piece of evidence is not a finding. "Could be better" observations get discarded, not written down as if they were something else. Faruk cares specifically about not being able to claim a self-improvement capability that doesn't actually work: an apply run only counts when it reads real input and produces a real, cited diff. An audit may end with a cited proposal or no finding.

## Scoped audit (`--audit <evidence-ref>`)

Run this branch for a proposal-only audit of one real failure. Stop here after the audit; the broader Inputs and edit workflow below do not apply.

1. Resolve one authorized incident or explicit observed failure. Record its source, revision or time, affected workflow, and observable symptom. Cite the narrowest durable reference and omit unrelated, sensitive, or raw private traces. A hypothetical failure is a test idea, not an incident.
2. Freeze one reference case before considering a change: source and provenance, minimal synthetic input or authorized artifact, exact entry point, and what observable result would fail or pass. Keep expected results outside the candidate's write scope. When possible, prove the check rejects a deliberately wrong variant, as the [Ship replay pilot](../../docs/SHIP-REPLAY.md) does for each case. Label synthetic fixtures and negative controls separately from the real observation.
3. Replay the before and proposed after on separate safe snapshots using the same case, acceptance rule, host/tool conditions, inputs, and limits. Cite both revisions and reports. Count failed, timed-out, and missing cases separately, and compare timing only when measured with matching conditions. If either side is unavailable or not comparable, say so and do not claim improvement.
4. Propose the smallest scoped change that addresses the evidence. Include the one failure, input and check, before/after result, proposal, and limits. If the evidence does not warrant a change, say so. Do not edit shared skills, change settings, publish, or auto-apply a proposal under `--audit`.

Reference audit: [PR #123](https://github.com/Freddy-S3/agent-agnostic-harness/pull/123) documents the timeout failure, distinct from the synthetic `child-timeout` regression in [`evaluate-factory.tests.ps1`](../../tools/tests/evaluate-factory.tests.ps1). A matched Windows replay on 2026-12-18 with a 3,500 ms case limit observed the child start and a timeout report on both revisions: parent `ac931a4` took 10,570 ms (fails the fixed under-7,000 ms check); patched `a6a2492` took 3,599 ms (passes). The narrow fix bounded output collection with the command deadline. This is evidence for the one fixture, not a general speed result.

## Inputs

Read all three, every run:

1. `QUEUE-PC.md` and `QUEUE-PHONE.md` in full, including every entry's `Log:` section — resolve their directory per `skills/queue/SKILL.md`'s Model section (env var, then `~/.claude-harness/queue/`, then this repo's `queue/` as a last resort; neither file is tracked in `agent-agnostic-harness` git). This is the primary source — queue runs narrate their own process deviations, misdiagnoses, and verification gaps here. Read the items as artifacts as well as as evidence: an item whose `Blocked reason:` or `Options:` cannot be understood without its `Log:` is itself a finding, because it means a run wrote audit prose into a decision field and Faruk could not action it. Cite those the same way as any other friction, and repair the item rather than only noting it.
2. `status/TRACKER.md` and `status/TRACKER-ARCHIVE.md` (both gitignored, local-only). `TRACKER.md` holds currently-open assumptions; `TRACKER-ARCHIVE.md` holds ones `/status-report` has resolved and archived rather than deleted. If `TRACKER-ARCHIVE.md` doesn't exist yet or either file is empty, say so plainly in the report rather than treating it as a failure — the archive only fills up once `/status-report` runs after this skill's own fix lands, so early runs of `/learn` will lean on the queue files almost entirely, and that's expected, not a shortfall.
3. PR activity across every repo this harness has touched: `agent-agnostic-harness`, `Portfolio-Website`, `unattended-runs`, `petal-and-polish`, `hoshi-candle-co` (siblings under `C:\Users\Faruk\Repo`; extend this list as the harness touches more repos). For each:
   ```
   gh pr list --repo Freddy-S3/<repo> --state all
   gh pr view <n> --repo Freddy-S3/<repo> --comments
   gh pr view <n> --repo Freddy-S3/<repo> --json mergedBy,author
   ```
   Use the `gh` CLI, not a new MCP surface — `config/mcp-config.template.json` stays env-var-driven for connectors that genuinely need one, and reading PR comments doesn't need one.
   A repo or PR with nothing to say (no comments, nothing surprising) is a non-finding, not padding material. Report it as checked-and-quiet rather than manufacturing a finding to fill space.

## What counts as a finding

Concrete and specific, each traceable to one of the sources above:

- A repeated process deviation (the same rule skipped more than once).
- A convention stated in prose that nothing enforces, evidenced by what the logs or PR history actually show happening.
- A misdiagnosis pattern (the same wrong root cause guessed more than once for the same symptom).
- A gap between what a report claimed and what the evidence shows actually happened.

Not a finding: a stylistic preference, a hypothetical failure mode nothing has hit yet, or a generic "this skill could be clearer" note with no incident behind it. A weak run that surfaces two solid findings is a better outcome than a run padded to five with speculation.

## Process

1. Gather evidence per the Inputs section. Quote or closely paraphrase the actual line — a queue log sentence, a tracker entry, a PR comment — for every finding; a finding without a quotable source does not ship.
2. Group findings by the skill or standing rule they point at (`faruk`, `sleep`, `queue`, `status-report`, `pr`, `learn` itself, or an `instructions/AGENTS.md` standing rule).
3. On a fresh branch off `main` (`feature/learn-<short-slug>`), apply the smallest edit that closes the gap the evidence points at. Follow "Skill Harness Conventions" in `instructions/AGENTS.md`: update the `SKILL.md` file(s), `instructions/AGENTS.md` if a standing rule or the Native Skills table changed, `HARNESS.md` if day-to-day selection or gates changed, `README.md` if a new top-level path or install behavior changed. Don't force an edit into a file the change doesn't actually touch.
4. Commit as you go with real messages, no agent co-author.
5. Push and open a PR against `main` with `gh pr create` — never merge it (see the standing rule in `skills/pr/SKILL.md`; this applies doubly here, since a self-merged self-improvement PR is exactly the failure mode this skill exists to catch elsewhere). The PR body lists every change with its evidence citation inline, in the same shape as: "queue/QUEUE.md log line: '<quote>' shows X kept happening -> added Y to `skills/sleep/SKILL.md`."
6. If this run is the first time `/learn` has ever executed, say so explicitly in the PR body so Faruk knows to sanity-check the findings rather than trust an established track record.
7. Append a dated log line to `/learn`'s own queue entry (if one still exists) or to `status/TRACKER.md` describing what ran, and report back.

## Register check

A new `SKILL.md` under `skills/` is live automatically (`skills/` is a directory junction into `~/.claude`), but it is not discoverable until it has a row in the Native Skills table in `instructions/AGENTS.md`. Confirm that row exists before reporting `/learn` as added — a skill missing from that table is present on disk and invisible to routing, which is the exact half-applied state "Skill Harness Conventions" warns about.

## Non-goals

- Not a code reviewer for the harness's output repos; that's `/codereview`. `/learn` only edits the harness's own skills and instructions.
- Not a scheduled background nag. Run it on demand or, later, on the same cadence as `/queue`'s resumption — but only once there's evidence a cadence is worth the token cost.
- Never invents findings to hit a target count. Fewer well-evidenced changes beat a padded list.

## Reporting

```text
Sources checked: <queue log, tracker/archive state (quiet or not), repos with PR activity checked>
Findings (n):
1. <finding, one line> — evidence: <quote/citation> -> <file changed>
2. ...
PR: <url, left open for review>
```
