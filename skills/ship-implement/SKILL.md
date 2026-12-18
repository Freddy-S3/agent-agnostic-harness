---
name: ship-implement
description: "Implement an approved Ship plan and capture the project-context update. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-implement

Use the approved packet and write only within claimed paths. The orchestrator owns repository initialization and gates.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Load [New Feature](../newfeature/SKILL.md) or [Debugging](../debugging/SKILL.md) based on task type.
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
If a blocking decision arises mid-implementation that was not in Gate 1, follow `instructions/rules/queue-and-persistence.md` under Continue while awaiting input. Pause the affected slice and return its blocker and next action for the orchestrator to record and ask. Continue authorized independent slices when available; do not resume the paused slice until given the answer.

Return: Changed paths, context result, test evidence, and incomplete slices; identify the base and resulting revision.
