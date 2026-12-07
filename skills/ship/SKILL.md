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

Render the complete gate in the user-visible reply.
Fill the gate template with the concrete task state, evidence, findings, and decisions for the current run; do not replace it with a short summary or a one-line request for the gate keyword.
A concise summary may precede or follow the full gate, but the full gate is mandatory.
Use `none` or `not applicable` for fields that do not apply, and include the complete reply options and fork line after the gate.

## Invocation

```
/ship [--plan-mode <auto|fast|standard|deep>] [--plan-within <duration>] <task description>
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
- Unless the user explicitly requests otherwise, let each worker inherit the parent session's selected model.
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

**Orchestration vs. discipline:** `/ship` is user- and model-invocable: a human can start it with the slash command, and the harness starts it automatically for file-changing work. A human-typed command selects delivery mode; an automatic selection inherits the active route. It owns Gate 1, Gate 2, the conditional Gate 3, and the fork wording above. The phases it drives (PLAN, NEWFEATURE/DEBUGGING, CLOSING) are model-invoked reusable disciplines: each can also fire on its own outside `/ship` when a task only needs that one piece. Driving them through `/ship` does not change their own internal judgment — it only means the gates and handoff/fork decisions in this file are `/ship`'s to make, not theirs.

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
2. Run `/closing` to persist stable decisions, refresh the repository handoff, and prepare the coordination summary.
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

Interrogate the premise BEFORE planning, per `instructions/rules/premise-interrogation.md`.
Planning takes the task's framing as given and optimises inside it, so a premise that is false survives planning intact.
Name what must be true, say how it was established, run the cheapest check that would falsify it, and name what scope could be dropped.
If the premise is large or cannot be checked cheaply, route to `/grilling` instead of proceeding on the assumption.

Then apply [Plan](../plan/SKILL.md) with the preflight packet and selected mode.
Fast mode uses the narrow path described above; Standard and Deep may fan out independent, read-only exploration before the parent synthesizes the plan.
Use no more than three workers in a wave, start them together, wait for all reports, and keep writes serialized.
The completion predicate is: affected files and why, observable done condition, reference or an explicit reason none exists, blockers, and an ordered implementation plan appropriate to the selected mode.
Stop when that predicate is satisfied.
Surface any blockers as part of the Gate 1 output.

For UI or workflow-visible work, include a compact verification map in the plan: feature, entry point, user action, expected state, and proof artifact.
Reuse an existing map when one is present; do not replace it with a vague claim that the page or workflow was checked.

Before presenting Gate 1 or handing a personal-mode plan to implementation, run [Ship rubber duck](../ship-rubber-duck/SKILL.md) in planning mode.
Record its result in the ledger, address requested revisions, and carry any blocker into the existing blocker path.
This step applies to every planning mode and after resuming an expired planning window.

When a parallel wave runs, show compact status so the user can see the swarm without exposing hidden reasoning:

```
[parallel] Wave 1 started: ticket | project context | code map
[parallel] Wave 1 complete: ticket ✓ | project context ✓ | code map ✓
```

If the host cannot delegate, state `Parallel delegation unavailable` and continue sequentially.

Choose a parallel wave only when the expected wall-time saving exceeds worker startup and merge overhead.
The default preflight wave may combine independent reads such as ticket retrieval, project-context lookup, code mapping, and baseline validation; branch/worktree writes remain serialized.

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
Load [New Feature](../newfeature/SKILL.md) or [Debugging](../debugging/SKILL.md) based on task type.
If the professional Gate 1 packet reported `missing - initialization required`, initialize the approved target before any branch/worktree write and record the returned repository root in the phase handoff.
Implement the plan as dependency-ordered waves:
1. Keep the default path sequential with one task owner and one active writing agent per worktree.
2. For an approved parallel wave, launch only independently bounded work, cap the wave at three agents, and give each writer an isolated worktree.
3. Pass each worker only its specific sub-task, the handoff artifact, and the reference file path.
4. Wait for all workers in the wave to finish before starting the next wave.
5. After the wave completes, output one status line per sub-task:
  `  ✓ <sub-task> → <file> (parallel wave <N>)`
6. Run sequential sub-tasks in order after their dependencies are complete.
7. For sequential work, output the existing status format:
  `  ✓ <sub-task> → <file>`

At each implementation wave, emit one compact start line and one completion line with the worker count.
For example: `[parallel] Wave 1 started: service | tests` and `[parallel] Wave 1 complete: 2 workers returned`.

For each delegated implementation slice, derive its allowed paths, required inputs, observable completion check, and result artifact from the approved plan.
Keep slices that share a write path or need another slice's uncommitted output in dependency order. When delegation or worktree isolation is unavailable, run the same slices in order in the owning tree.

Use the Gate 1 plan to form an implementation packet with three optional lanes: the owning implementation slice, disjoint test or fixture work, and documentation or context work.
Run only lanes with disjoint write ownership and a clear completion predicate; keep shared-file edits and integration wiring with one owner.
If a worker fails, preserve the completed lanes and retry only the failed or stale lane rather than restarting the whole phase.

After every `proceed`, run the context step once the implementation changes are available and before final synthesis/review, even when no stable context changes are expected.
The context step reads the settled diff, existing context file if present, and `docs/PROJECT-CONTEXT-TEMPLATE.md` when creating a new file.
The step may write only `docs/PROJECT-CONTEXT.md`, must preserve existing factual entries and settled decisions, and must not copy chat history or speculative implementation details.
Use an isolated worktree and claim for the context writer when the host supports it. Otherwise the parent performs the same context step after the main implementation and reports that it ran inline.
If an isolated worktree cannot see uncommitted implementation changes, pass the settled changed paths and diff as its reference or use the serialized fallback.
The parent integrates only the returned context-file change after checking it against the settled implementation state.
Report its status as `  ✓ project context → docs/PROJECT-CONTEXT.md` or `  ↳ project context unavailable → parent will apply the template`.

Do not create a parallel wave merely because tasks are independent.
Do not run parallel workers that edit the same file or depend on each other's uncommitted changes.
If a blocking decision arises mid-implementation that was not in Gate 1, follow `instructions/rules/queue-and-persistence.md` under Continue while awaiting input. Pause the affected slice, ask in the active conversation, and continue authorized independent slices when available. Record the paused slice and its next action in the ledger. Apply the answer before resuming that slice.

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

Before forming the validation packet for a code change, scan the implementation diff for duplicated logic, needless indirection, and avoidable work on the changed path.
Apply only behavior-preserving fixes within the approved scope. Carry uncertain or broader findings into Evaluate for disposition.
Form the validation packet from the resulting changed paths, risk markers, and acceptance criteria.
When a project has a factory manifest, invoke `/replay` for its representative cases and record the JSON report and tested changes in the ledger so Closing can reuse the result.
Run independent checks in one bounded validation wave when their tools do not share a server, generated output, or mutable fixture: build, lint or static checks, focused tests, and browser or integration checks.
Keep dependent checks sequential, wait for every lane, and synthesize one evidence record.
Always retain the required broad check for the project; impact-based selection narrows the first signal but never replaces a required full suite when one exists.
Reuse an already-running service and installed dependencies when they are known to match the settled worktree instead of restarting them for every lane.
Fix compilation or test failures automatically without pausing when the correction is mechanical, then rerun only the affected lane before repeating the full validation packet.
Output one compact line per lane and a final `Validation: ✓` or `Validation: ✗ <error summary>` result.

When changed paths touch HTML, CSS, client-side JavaScript, or another user-facing UI, invoke `/browsertest` even when the project has no existing E2E suite.
Drive each applicable verification-map row through the running application and capture the proof artifact required by the map.
Do not call UI verification complete from a build, unit test, or markup inspection alone.
If no runnable browser path is available, report `Browser verification blocked: <reason>` and leave UI verification incomplete.

When the changed UI has an E2E suite, run the browser validation path:

1. Reuse the application artifact from the validation wave; if no compatible artifact exists, build it once.
2. If a saved authenticated session and the required target URL env var are both present, run the stable E2E project against the saved session, skipping the interactive setup dependency (e.g. `playwright test --config <config> --project=<project> --no-deps --retries=0`).
3. If the saved session is missing or expired, report `E2E blocked: interactive re-authentication required` and identify the auth-refresh command as the recovery step. Never write a fake token, copy a token into application storage, or bypass the authenticated assertion.
4. Treat a passing page-load check plus the authenticated view assertion as the browser validation result. Do not expose token or cookie values in logs.

---

### Phase 5: Evaluate (automatic → outputs Gate 2)

Run an **adversarial** review of the complete diff using [Code Review](../codereview/SKILL.md) and hold its findings for synthesis before publishing a verdict.
`/codereview` owns the reviewer mindset, review checklist, finding labels, Standards and Spec-Fidelity axes, smell baseline, and debugging-change filter.
`/ship` owns the gate presentation, approval timing, and the post-approval remediation sequence below.
Make the complete `/codereview` verdict and its findings visible inside Gate 2.

When the change has multiple material risk markers, run up to three independent read-only review lenses in parallel - behavior and spec fidelity, integration and security, and tests and operability - then give their reports to one synthesis owner.
Do not launch review lenses merely to increase the worker count, and do not let them edit the worktree.
The synthesis owner must reconcile duplicate findings against the settled diff and required checks before presenting Gate 2.
Before finalizing the `/codereview` verdict, run [Ship rubber duck](../ship-rubber-duck/SKILL.md) in review mode against the settled diff and validation evidence.
Record its result in the ledger and reconcile material findings into the existing `/codereview` verdict and remediation path.
Treat unresolved material findings as review blockers.
Require a current review rubber-duck result to publish a verdict or leave Evaluate, including after a review rerun or resume.
Personal mode and the trivial/config-only `skip review` shortcut still require the check.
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

Run CLOSING skill, including its project coordination handoff when the outcome worked inside a repository with `AGENTS.md`.
Draft all proposed harness updates.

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
