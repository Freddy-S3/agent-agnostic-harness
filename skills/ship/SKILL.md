---
name: ship
description: "Full 6-phase loop orchestrator. Invoke with a task description to run Plan → Implement → Synthesize → Review → Reflect in a single guided conversation with only 3 human checkpoints."
user-invocable: true
disable-model-invocation: false
---

# Ship Skill - Full Loop Orchestrator

Execute all 6 phases automatically.
Only stop at Gate 1, Gate 2, and Gate 3 when reflection has proposed updates.
Never ask the user to invoke a sub-skill manually.

## Gate presentation contract

Direct Ship also loads the [proactive workflow rule](../../instructions/rules/proactive-workflows.md) when triggered. Carry any recurrence candidate and its authority boundary into the handoff. Existing gates govern implementation and external effects.

Render the complete gate in the user-visible reply.
Fill the gate template with the concrete task state, evidence, findings, and decisions for the current run; do not replace it with a short summary or a one-line request for the gate keyword.
A concise summary may precede or follow the full gate, but the full gate is mandatory.
Use `none` or `not applicable` for fields that do not apply, and include the complete reply options and fork line after the gate.

## Invocation

```
/ship [--plan-mode <auto|fast|standard|deep>] [--plan-within <duration>]
      [--worker-model <model>] [--worker-effort <effort>] [--allow-inline] <task description>
```

A human-typed `/ship <task>` selects professional delivery mode: set `mode: delivery` and `director: /ship` before preflight, regardless of the working directory or ordinary personal default.
When a router or the harness selects `/ship` automatically for an ordinary request, inherit the current `mode` and `director`; an automatic Ship run under personal mode remains gate-free.
The direct command is the user's delivery-mode switch; `/freddy` remains the delivery router when the user does not type `/ship`.

`--plan-mode` is optional and defaults to `auto`.
`auto` selects the smallest planning mode that preserves correctness; `fast`, `standard`, and `deep` explicitly select a mode.
`--plan-within <duration>` is optional and has no default.
It sets a planning window only when the user asks for one; without it, take the time the task needs.
Treat the window as a quality-preserving deadline: keep required ticket, security, and scoped-instruction checks, and if the window expires, report the incomplete evidence instead of inventing confidence.

An explicit request to run the harness Ship by its `skills/ship/SKILL.md` path has the same delivery-mode semantics as a human-typed `/ship <task>`. For a continuation, load the same file and use the recorded mode, phase, and gate from the ledger.
When the host exposes another command named `/ship`, select this file explicitly.

### Phase dispatch and model profiles

Load [phase-profiles.json](phase-profiles.json) from the same harness checkout. It defines the six ordered skills, access scope, an inherited orchestrator, and GPT-6 Luna / max for phase workers.
Only `--worker-model` and `--worker-effort` override the worker defaults. Validate the selected pair against the host's advertised capabilities before launch. On resume, reuse the recorded requested profile unless the user explicitly changes it.
The orchestrator keeps the model and reasoning effort already selected for the current chat. Do not switch models, silently fork, or re-run an approved gate.

Start a fresh, narrowly scoped phase worker in order: Explore → Plan → Implement → Synthesize → Review → Reflect. Preflight authorization, ledger edits, user-facing gates, claims, integration, publication and final decisions remain orchestrator-owned.
Use the host's supported model and effort fields when it exposes them (for example, `spawn_agent` with `model`, `reasoning_effort`, and `fork_turns: "none"` where available). Verify the admitted model and effort where the host exposes them. Do not assume a model alias or silently inherit. Record requested profile, observed profile or unverified, and delegated or inline for each phase.
If delegation or the requested profile is unsupported, disclose which is unavailable and pause only the affected phase. Run it inline sequentially only if the user selected `--allow-inline` or explicitly approves that fallback. Never launch a silently substituted worker or label an inline or unverified run as confirmed delegation.
Pass only the task, same-checkout phase skill path, compact packet, ledger reference, exact input revision, allowed paths and completion check. Preserve the worker prompt and artifact contract below. Never send the discussion transcript or secrets.
Only the orchestrator updates the master ledger. Apply the existing write-claim rule to implementation or synthesis writers; review, planning and reflection drafts are read-only. Do not advance until the phase result is validated against its input. Retry the failed phase only, not completed phases. Avoid nested phase recursion; only the orchestrator starts phase workers. Any existing bounded verification lenses or implementation lanes follow the same requested worker profile and wave cap.

### Resolve phase skills

Names such as `/plan`, `/closing`, and `/codereview` refer to harness skills. Resolve each applicable phase skill to its `skills/<name>/SKILL.md` in the same harness checkout or installed copy as Ship.
Use native skill loading when it resolves to that file. Otherwise open the file directly and apply it in the current conversation with the current phase packet.
Load phase instructions when their step runs. If the applicable file cannot be read, record the missing path and affected step in the ledger and surface the gap at the existing blocker or evidence boundary.

When the host supports scoped agent modes, invoking `/ship` from a project-specific agent (`@<agent> /ship <task>`) is preferred, since the agent supplies the project's conventions.

---

## Context Management

Token cost accumulates with conversation length. Each presented gate is a valid fork point.
The live ledger below - not the chat history - is what the next conversation needs.

## Human-visible gates

Gate 1, Gate 2, and Gate 3 are standalone user-facing messages.
Emit the complete gate heading, decision data, findings, and reply options directly in the response that stops for approval.
Do not place the gate only in progress commentary, a tool result, a collapsed work-duration section, or a hidden handoff.
Elapsed-time, worker-count, and telemetry summaries come after the gate block and never replace it.
Use the exact gate templates below so a host can render the approval boundary without relying on surrounding narration.

**At every gate**, append after the reply options:
`→ Reply "fork" to start a new chat with "/ship continue <task-id>" — resets token count, the ledger preserves full state.`
`→ Reply "REALIGN" to reread the ledger and continue from its recorded state.`

## Live Task Ledger

The handoff artifact is a **live ledger**, not an end-of-session summary.
It is the compact recovery source of truth; the conversation is supplementary context.
Writing it only at the end is worthless, because a session that dies on a usage limit never reaches the end.

Create it at preflight, before any work: `/memories/repo/tasks/<ticket-id>-<slug>.md` for tracker-backed work, `/memories/repo/tasks/adhoc-<slug>.md` otherwise.
Keep one ledger per active task and never overwrite an unrelated active one.

```text
status: active | paused
mode: personal | delivery
director: /freddy | /faruk | /ship | none
owner: /ship
phase: plan | implement | synthesize | review | reflect
gate: none | 1 | 2 | 3
plan_mode: requested auto | fast | standard | deep; resolved fast | standard | deep
planning_window: none | <duration>
context: pending | updated
timing: <phase elapsed times and worker counts>
phase_profiles: <observed orchestrator if available; requested worker pair, observed or unverified pair and execution mode per phase>
phase_packet: acceptance | changed paths | risk markers | validation lanes | open questions
rubber_duck: <planning and review results with input revision, challenge, evidence, and disposition>
verification_map: none | feature -> entry point -> action -> expected state -> evidence
repository: <resolved root and commit state | missing - initialization required | ambiguous>
objective: <one sentence>
acceptance: <observable definition of done>
decisions: <settled choices>
changed: <paths or none>
evidence: <validation and its actual output, or none>
blocker: <none, or the one blocking decision>
next: <single next action>
updated: <timestamp>
```

Refresh it at startup, after each settled decision, after each worker wave, after each validation, at every phase transition and gate reply, and on any change to `objective`, `changed`, `evidence`, `blocker`, or `next`.

At startup and each phase transition, capture the available wall-clock timestamp.
At Gate 1, report compact planning telemetry: preflight elapsed, planning elapsed, tool-call count, number of workers launched, and whether any delegation or timing measurement was unavailable.
Store the same summary in the ledger's `timing` field so a later run can distinguish model deliberation, tool latency, and worker startup overhead without replaying the whole conversation.

For phase launch observations, use the [timing receipt](../../docs/SHIP-REPLAY.md#measure-only-what-the-observer-saw).
Only derive queue, launch-call, worker-startup, model, and between-attempt intervals when their own endpoints are directly observed on a comparable clock.
Record unsupported timing as `unverified` in the ledger rather than filling it from worker elapsed time, an inline run, or offline replay.


For gate-free personal runs, record the same phase timestamps and elapsed durations in the ledger even though there is no Gate 1 report.

When the user reports an unexpectedly slow run, or environment failures require multiple recovery attempts, preserve a concise retrospective before deleting the completed ledger: task scope, measured elapsed time if available, failed paths, and the successful fallback.
Do not estimate missing timings.
Append one dated, non-sensitive line to `status/TRACKER.md` using the established format after reading `instructions/rules/queue-and-persistence.md`; if that write is unavailable, state the exact failure and retain the retrospective in the final report.
Do not record routine successful runs.

### Write-Ahead Entries

Death is unannounced, so the ledger records what is **about to** happen, not only what did.

Before any risky operation - an irreversible change, an outward-facing action, a git operation beyond reading, or a pass that crosses a repository boundary - append to the ledger body:

```text
## INTENT <n> <timestamp>
op: <what is about to be attempted>
partial: <the half-completed state this could leave>
discriminator: <the exact command a successor runs to tell which happened>
```

Append `## OUTCOME <n>` with `result: done | failed | abandoned` when it finishes.
`discriminator` must be a runnable command whose output differs between the two states; a description is not a discriminator.

A run of independently reversible same-kind edits may share one INTENT. Anything irreversible gets its own.

An INTENT with no matching OUTCOME is unfinished work, and it is how a successor distinguishes a session that **died** from one that **chose to stop** - a deliberate stop writes `status: paused` with every INTENT closed.

### Lifecycle

If a matching active ledger conflicts with the new task, ask whether to `resume`, `restart with a new task id`, or `archive`. Never silently replace it.
At `fork` or `pause`, set `status: paused` and record the exact next action.
On `REALIGN`, reread the ledger, print the state record, reconcile it with the newest request, and continue at the recorded phase or gate - do not re-plan and do not re-route.
Delete a completed ledger only after the task finishes and any approved harness updates are applied, so it cannot bind a later task.

**Subagent invocations:** pass only the specific sub-task + ledger + reference file path.
Never pass conversation history or full exploration output.
Open every worker prompt with `First read ~/Repo/agent-agnostic-harness/instructions/AGENTS.md and follow it.` - a worker starts with none of this conversation and no guarantee of the standing rules, so an uninstructed one will violate them silently.
Require each worker to end with a compact report: files written, the validation it ran and that check's actual output, and anything it could not complete. A worker that reports only prose has not been verified.

**Parallel delegation:** fan out reads, serialise writes.
Read-only workers - exploration, audits, verification, research - take no claim, cannot conflict, and should be launched as wide as the plan usefully allows.
A writing worker must hold the claim for the tree it writes in before it starts: `tools/claim.ps1 acquire -Tree <path> -Session <id>`, exit 3 meaning the tree is taken and the worker needs its own worktree instead.
A worker producing shared generated output also claims that cascade by name (`-Cascade <name>`); one owner at a time, because those files collide at merge rather than corrupting on write.
Launch independent workers in the same batch; do not wait for one before starting another in the same wave.
- Parallelize only tasks that have no dependency on another task's output and have disjoint write ownership.
- Run tasks sequentially when they touch the same files, share mutable state, require prior output, or the harness does not expose the agent/runSubagent tool.
- Wait for every worker in a parallel wave to finish before starting dependent work or Phase 4 synthesis.
- Resolve worker model and effort through the phase dispatch profile above; never imply inherited execution used the requested profile.
- If the harness cannot perform parallel delegation, state `Parallel delegation unavailable` and continue sequentially; never imply that the work ran in parallel.

**Drop after each phase:**
- Post-Gate 1: Phase 1 exploration is dead weight (it lives in the ledger). Fork here for cheapest implementation phase.
- Post-Phase 3: implementation details are dead weight (they live in the changed files). Fork here for cheapest review.
- Post-Phase 6: after explicit Gate 3 approval or implicit no-update completion, delete the completed ledger (knowledge absorbed into instruction files and memory).

### Phase-Boundary Decision Rule

Use phase boundaries (Gate 1, Gate 2, conditional Gate 3, or the automatic phases between them) for context-management decisions. During a phase, continue the scoped work by default; if a blocking decision or unexpected dependency arises, surface it immediately and pause the affected slice rather than guessing.

- **Continue** — default whenever the next phase needs this one as a primary source (Plan → Implement is the standard case) or token budget is not yet tight. Costs nothing, loses nothing; rule this out first.
- **Compact** — relevant context, same session, but budget is getting tight and nothing below applies. Compress and carry on; this is the fallback, not the first reach.
- **Handoff / fork** — only when something is actually leaving this session: a fresh chat, a new harness, a colleague, or a paused/side task branched mid-phase. This is the existing gate-reply `fork` behavior above — write/refresh the handoff artifact, then resume with `/ship continue <ticket-id>`.
- **Subagent delegation** — the remaining work is scoped tightly enough to run unattended (a parallel-wave worker, a focused review or build check). Hand it only its sub-task, the handoff artifact, and the reference file path; take back a compact report. If the delegation is not independent, keep it sequential.

**Orchestration vs. discipline:** `/ship` is user- and model-invocable: a human can start it with the slash command, and the harness starts it automatically for file-changing work. A human-typed command selects delivery mode; an automatic selection inherits the active route. It owns Gate 1, Gate 2, the conditional Gate 3, and the fork wording above. The six phase skills it drives are model-invoked reusable disciplines: each can also fire on its own outside `/ship` when a task only needs that one piece. Driving them through `/ship` does not change their own internal judgment — it only means the gates and handoff/fork decisions in this file are `/ship`'s to make, not theirs.

### Scoped Project Context

When the target area has a scoped instructions file (a repo `.github/instructions/*.instructions.md`, `AGENTS.md`, or `CLAUDE.md` covering that path), consult it before broad exploration.
Use its entry-point, route, service, store, and test map to select the smallest owning files and nearest validation target.
Do not duplicate the full map in the plan or handoff; record only the selected paths and task-specific findings.

### Task Intake (automatic - before Handoff Check)

Classify the request before looking up Jira:

- Extract an explicitly supplied Jira key matching `PROJECT-123` (uppercase project key, hyphen, numeric issue id).
- If a Jira key is present, mark the task **ticket-backed**. Before planning or implementation, require successful MCP authentication to the configured Jira (`JIRA_URL`) and Confluence (`CONFLUENCE_URL`); if either authentication fails, stop immediately and do not proceed. After both succeed, fetch the issue, including all comments, before planning. Read every comment and capture the summary, description, acceptance criteria, status, priority, relevant links, and comment requirements. Treat comments as acceptance criteria; surface any conflict with the ticket description before planning. Use the Jira Data Center MCP server for a self-hosted Jira instance; use the Atlassian MCP server for Confluence and for an actual Cloud site. Never print credentials, cookies, tokens, or full authentication payloads. When no tracker is configured at all, treat the task as ticketless rather than blocking.
- If no Jira key is present, mark the task **ticketless** and continue normally. Do not search Jira and do not treat missing Jira access as a blocker for a coding question, local bug report, refactor, test request, or other ad hoc task.
- If the user asks to work from Jira but gives no issue key, ask for the key at Gate 1 rather than guessing from a search result.
- Record the classification in the Gate 1 output as `Ticket: <key>` or `Ticket: none (ticketless)`.

`/ship` owns preflight context.
It performs the handoff check, ledger setup, ticket classification, branch/worktree preparation, and project-context discovery before invoking `/plan`.
When a Jira key is present, start the independent ticket retrieval and repository exploration work together where the host supports parallel delegation; branch/worktree preparation may run in the same wave because it does not depend on the ticket body.
Do not begin implementation writes until the task branch/worktree is ready.
If Jira is not configured and no key was supplied, record `Jira: unavailable; ticketless work continues` and proceed locally.
If a supplied key cannot be authenticated or retrieved, keep that as a blocker rather than silently downgrading it to ticketless work.

### Planning modes and optional timing

Select the smallest mode that preserves correctness before Phase 1 begins.
The mode is scope- and risk-based, not a promise to rush:

- **Fast** - one file or an obvious, low-risk docs/config/test change with no external service, auth, migration, or ambiguous behavior.
  Read the affected area, identify the observable done condition, and surface blockers.
  Skip broad sibling searches and dependency decomposition unless the scope expands.
- **Standard** - a normal feature or fix touching up to three files.
  Read the affected area, one closest sibling, and the nearest validation path, then produce a short dependency-ordered plan.
- **Deep** - more than three files, external integrations, auth, migrations, ambiguous requirements, or a task whose failure cost is high.
  Use the full exploration and decomposition workflow.

The fast path is a scope gate, not a lower quality bar.
If new evidence breaks its assumptions, promote the task to Standard or Deep before implementation.
Professional and personal work may use any mode; neither mode receives an artificial default time limit.

When `--plan-within <duration>` is supplied, record it in the ledger and show whether the planning window was met or expired at Gate 1.
On expiry, stop opening new discovery branches, synthesize the evidence already gathered, and list any unverified areas or blockers.
The user may reply `continue planning` to extend the window before implementation.

Professional mode keeps the required quality checks and uses concurrency, caching, and targeted validation to reduce elapsed time.
Personal mode may use the same accelerators, but never receives an implied planning deadline.
An optional window is a deadline for reporting evidence, not permission to skip ticket, security, test, or review obligations.

### Compact planning setup

Show this one-line reminder before the question:
`Planning reminder: default = auto + no time limit | fast | standard | deep | <mode> <duration>`

If the task text did not already provide `--plan-mode` or `--plan-within`, ask one short intake question before the full preflight:

```
Planning setup? Reply `default` for auto mode with no time limit, or send `<mode>` / `<mode> <duration>`.
```

Accept `default`, `fast`, `standard`, `deep`, `fast 2m`, `standard 5m`, or `deep 10m`.
Record the answer in the ledger and continue immediately.
Do not ask again when the task text or command already supplied either value; display the resolved mode and window instead.
This is a planning-preference intake, not an approval gate.

---

## Execution Sequence

### Mainline delivery invariant

For repository changes, the pull request target is always the repository default branch.
If dependent work was developed on feature branches, publish the complete intended change set in one pull request to the default branch.
At closeout, verify `gh pr view <number> --json baseRefName` reports that default branch and keep the task open until the current head's required checks pass.
Never count a merge into a feature branch as delivery to the default branch.
Ship opens or updates pull requests through `/pr`.
Casual runs that inherit personal mode merge after checks pass.
For a professional Ship run, record the reviewed PR head in the ledger at Gate 2 and wait for Faruk's explicit `lgtm` before merging it.
After approval, use the `/pr` completion step for that head.
If a later change moves the head, return to Gate 2 for fresh approval before merging.

### Automatic coordination closeout

Every substantial outcome routed through `/ship` includes `/closing` automatically after verification.

The closeout runs in this order:

1. Record verification evidence in the live task ledger.
2. Use the Reflect phase’s Closing draft to persist authorized stable decisions, refresh the repository handoff, and prepare the coordination summary. Retain proposed harness changes until Gate 3 resolves.
3. Apply the summary to the owning `00 Main - Coordination` chat when the host supports that action; otherwise present it as ready-to-paste text.
4. Archive the outcome chat only after the durable files and coordination update are complete.

The local harness can write repository files but cannot inject text into ChatGPT's web or desktop chat UI. That UI update remains a human action when ChatGPT is the coordination host.

### Pre-flight: Handoff Check (automatic - no gate)

Check `/memories/repo/tasks/` for a handoff artifact matching this task. For ticket-backed work, match `<ticket-id>-*.md`. For ticketless work, match `adhoc-<slug>.md`.

- **Found:** read it, state what was already decided and what was already done, and run the `discriminator` of any INTENT with no OUTCOME before touching anything - that entry is a half-applied operation from a session that did not survive.
Skip Phase 1-2 and jump directly to Gate 1 with the existing plan pre-filled.
- **Not found:** create the ledger, then proceed to Phase 1.

The ad hoc ledger is created at startup like a tracker-backed one, not only when the task pauses. A ledger that only appears on a clean pause is absent in exactly the case it exists for.

The preflight packet passed to `/plan` includes the ledger path, task mode, planning window, ticket result, branch/worktree readiness, scoped instruction paths, and any existing `docs/PROJECT-CONTEXT.md` findings.
`/plan` must not repeat these checks when invoked by `/ship`.

The preflight packet is the first phase handoff and the source of truth for later phases.
Carry forward only its compact facts - acceptance criteria, touched paths, risk markers, validation lanes, settled decisions, and open questions - instead of replaying the transcript or rediscovering completed checks.
Read an existing project-context file during preflight when it is present.
After every approved implementation, always run the context worker to update or create `docs/PROJECT-CONTEXT.md` with stable project facts and settled decisions.
If there are no new stable facts or decisions, the worker must report that it reviewed the file and found nothing to add; it must not skip the context review.

### Pre-flight: Professional repository check (automatic - delivery mode only)

Before branch or worktree preparation, run `tools/check-repository.ps1 -Path <target>`.
The checker resolves the actual Git root, reports whether it has a commit, identifies a unique nested repository, and refuses ambiguous roots.

- **Found:** carry the resolved root and `hasCommit` result in the preflight packet and use that root for branch/worktree setup.
- **Unique nested candidate:** use the candidate only when it is the project the task names; otherwise surface the candidate paths as a Gate 1 blocker instead of initializing the parent.
- **Missing:** report `Repository: missing - initialization required` at Gate 1 and include the exact initialization step in the approved implementation plan.
  After `proceed`, run `tools/check-repository.ps1 -Path <target> -Initialize`; this creates only Git metadata, never a remote or an invented baseline commit.
  If the repository has no commit yet, keep the work on its local branch until the first deliberate baseline commit exists; do not create a detached worktree from an unborn repository.
- **Invalid or ambiguous:** stop before branch/worktree writes and ask for the repository root or a repair decision.

Personal mode skips this preflight and does not initialize Git implicitly.

---

### Phase 1-2: Plan (automatic → outputs Gate 1)

Run [Explore](../ship-explore/SKILL.md), then pass its verified findings to [Plan phase](../ship-plan/SKILL.md).
Use both results to fill Gate 1; require current planning rubber-duck evidence before proceeding, also in personal mode.

```
════════════════════════════════════════════════
 GATE 1 - PLAN  (reply to continue)
════════════════════════════════════════════════
Task:       <task name>
Premise:    <what must be true for this to be worth doing> - <verified how, or "assumed">
Ticket:     <Jira key> | none (ticketless)
Jira:       <fetched | unavailable; ticketless | not requested | blocked>
Repository: <resolved Git root and commit state | missing - initialization required | ambiguous>
Mode:       <auto | fast | standard | deep> (resolved: <fast | standard | deep>)
Planning:   <no window | <duration> met | <duration> expired>
Timing:     preflight <duration> | plan <duration> | tool calls <N> | workers <N>
Packet:     acceptance | changed paths | risk markers | validation lanes | open questions
Verification: <none | feature map rows and proof artifacts>
Rubber duck: <planning challenge, evidence, and disposition>
Reference:  <file being modeled after>
Type:       feature | bugfix | refactor

Parallel waves (optional, only when the benefit justifies the extra context and merge cost):
  Wave 1:
    • <sub-task>
    • <sub-task>
  Wave 2:
    • <sub-task>

Sequential sub-tasks (in order, including tasks that depend on a parallel wave):
  1. <sub-task>
  2. <sub-task>

Blockers (resolve before I start):
  • <question> — or "none"

Scope estimate: ~<N> lines changed across <N> files
════════════════════════════════════════════════
Reply "proceed" to implement and update `docs/PROJECT-CONTEXT.md` | "continue planning" to extend an expired planning window | adjust any item | "fork" to reset context (handoff preserves state)
```

Stop with the complete Gate 1 block as the standalone user-facing response before waiting for `proceed`.
The Gate 1 block above is a rendering contract: replace every placeholder with the current run's actual values before presenting it.

---

### Phase 3: Implement (automatic after Gate 1 approval)

Require a clear planning rubber-duck result for the current plan before implementation, including on resume and in personal mode.
Return to Phase 1-2 if the result is missing, stale, or unresolved.
If the professional Gate 1 packet reported `missing - initialization required`, initialize the approved target before any branch/worktree write and record the returned repository root in the phase handoff.
Dispatch [Implement phase](../ship-implement/SKILL.md) after recording approval when required.
After every `proceed`, run the context step through the implementation phase and verify its result before advancing.

### Factory handoff contract

Every worker and phase handoff is a result artifact, not only a prose report.
Write the result with `tools/validate-factory-result.ps1` before treating the lane as complete.
Capture observable worker events in JSONL and run `tools/check-factory-progress.ps1`; a nonzero result marks the lane stalled or repeating.
Carry an explicit status, evidence with source and freshness, next action for incomplete work, progress signals, resource usage, and side-effect confirmation.
Treat `unknown`, `stale`, `partial`, and `blocked` as real outcomes that require reconciliation or a named next action.
Retry only from evidence; an external effect needs an idempotency key and read-back confirmation before a completed result is allowed.
If a result is invalid, preserve other completed lanes and retry only the invalidated lane.

---

### Phase 4: Synthesize (automatic - no gate)

Dispatch [Synthesize](../ship-synthesize/SKILL.md) against the settled implementation.
Record its final revision and validation evidence before sending the review packet.

---

### Phase 5: Evaluate (automatic → outputs Gate 2)

Dispatch [Review](../ship-review/SKILL.md) with the exact revision and validation packet.
Before publishing a verdict or advancing, require a current review rubber-duck result, including after any rerun, resume, personal run, or `skip review`.
Use the worker’s complete verdict in Gate 2. The orchestrator owns remediation, re-review and the approval boundary.
Professional `/ship` runs require a live manual hand-test surface at Gate 2 whenever the task has a runnable local UI, service, preview, or other local surface.
Start that surface in a persistent session before presenting Gate 2.
Verify its exact address or command and keep it running while Gate 2 waits for the user's `lgtm`, `fork`, `pause`, or other reply.
Include `Hand-test URL: <url>` or `Hand-test command: <command>` in Gate 2 so the user can exercise the result before approving the review.
Do not report only automated test results when a manual hand-test surface exists.
If startup fails, report `Manual hand test: blocked - <actual error>` and do not offer `lgtm` until the user explicitly accepts the limitation.
For changes with no runnable local surface, report `Manual hand test: not applicable - <reason>`.
Stop the local process only after the gate resolves or the task ends, and record cleanup in the ledger.

```
════════════════════════════════════════════════
 GATE 2 - CODE REVIEW  (reply to continue)
════════════════════════════════════════════════
Hand-test surface: <URL, command, or not applicable with reason>
Rubber duck: <review challenge, evidence, and disposition>
<complete /codereview verdict and findings>
BLOCKs: N  |  NITs: N  |  SUGGESTs: N
════════════════════════════════════════════════
If BLOCKs: 0, reply "lgtm" to accept | list items to fix | "fork" to reset context before reflect
If BLOCKs > 0, fix each `[BLOCK]` and rerun review | "fork" to reset context before review
```

Stop with the complete Gate 2 block as the standalone user-facing response before waiting for `lgtm`.
The Gate 2 block must include the complete review verdict and every finding, even when all counts are zero; a one-line `Gate 2 is ready` prompt is not sufficient.

Before Gate 2 approval, fix every `[BLOCK]` and rerun the complete review.
Only offer `lgtm` when `BLOCKs: 0`.
After Gate 2 approval: auto-fix all `[NIT]` items and rerun focused validation.
Do not auto-fix anything labeled [SUGGEST] — those need intent.
For post-review fixes, reuse the validation packet and rerun only lanes invalidated by the changed paths before the final required check.
Refresh the review rubber-duck result against any changed diff or evidence before leaving Evaluate.

---

### Phase 6: Reflect (automatic → conditionally outputs Gate 3)

Dispatch [Reflect](../ship-reflect/SKILL.md) to draft the [Closing](../closing/SKILL.md) result, then handle coordination closeout and any proposed updates under Gate 3.

If there are no proposed harness updates, treat Gate 3 as implicitly approved: delete any completed task handoff and finish the session without presenting Gate 3.
When at least one proposed harness update needs approval, keep the handoff through Gate 3 so `fork` remains resumable.
Update it if pausing; after `done`, apply the approved updates and delete the completed task's handoff.

```
════════════════════════════════════════════════
 GATE 3 - REFLECT  (reply to finish)
════════════════════════════════════════════════
Handoff artifact: <retain until "done" - task complete | update - pausing mid-task>

Proposed harness updates:
  • <file>: <one-line fact being added or changed>
  • <file>: <one-line fact being added or changed>

Not capturing (and why):
  • <item> - <reason, e.g. "one-off, unlikely to recur">
════════════════════════════════════════════════
Reply "done" to apply all | adjust any item | "skip" to discard updates and finish
```

Stop with the complete Gate 3 block as the standalone user-facing response before waiting for `done`.
The Gate 3 block must list every proposed harness update and every intentionally unrecorded item before requesting `done` or `skip`.

After `done`, apply all updates and delete a completed task's handoff.
After `skip`, discard the proposed updates and delete a completed task's handoff.
Either path completes the session.

---

## Gate Reply Shortcuts

| Reply | Effect |
|---|---|
| `proceed` | Approve Gate 1, start implementing, and create or update `docs/PROJECT-CONTEXT.md` after implementation state is available |
| `lgtm` | Approve Gate 2, continue to Phase 6 |
| `done` | Approve Gate 3, apply harness updates |
| `pause` | At any gate - write handoff artifact, stop (resumable next session) |
| `continue planning` | Extend an expired optional planning window and resume Phase 1-2 |
| `skip review` | Skip Gate 2 for trivial/config-only changes after the review rubber-duck check |
| `skip reflect` | Skip Phase 6, delete the completed task handoff, and finish - not recommended, harness degrades over time |

Any other reply at a gate is treated as an adjustment to the current phase.
