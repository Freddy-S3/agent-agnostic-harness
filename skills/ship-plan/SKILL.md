---
name: ship-plan
description: "Build a Ship plan and get it challenged before implementation. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-plan

Use the exploration report and preflight packet. Return a plan, not implementation or a user-facing gate.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Then apply [Plan](../plan/SKILL.md) with the preflight packet and selected mode.
Fast mode uses the narrow path described above; Standard and Deep may fan out independent, read-only exploration before the parent synthesizes the plan.
Use no more than three workers in a wave, start them together, wait for all reports, and keep writes serialized.
The completion predicate is: affected files and why, observable done condition, reference or an explicit reason none exists, blockers, and an ordered implementation plan appropriate to the selected mode.
Stop when that predicate is satisfied.
Return any blockers for the orchestrator to show at Gate 1.

For UI or workflow-visible work, include a compact verification map in the plan: feature, entry point, user action, expected state, and proof artifact.
Reuse an existing map when one is present; do not replace it with a vague claim that the page or workflow was checked.

Before returning a plan for Gate 1 or personal-mode implementation, run [Ship rubber duck](../ship-rubber-duck/SKILL.md) in planning mode.
Return its result for the orchestrator's ledger, address requested revisions, and carry any blocker into the existing blocker path.
This step applies to every planning mode and after resuming an expired planning window.

When a parallel wave runs, show compact status so the user can see the swarm without exposing hidden reasoning:

```
[parallel] Wave 1 started: ticket | project context | code map
[parallel] Wave 1 complete: ticket ✓ | project context ✓ | code map ✓
```

If the host cannot delegate, state `Parallel delegation unavailable` and continue sequentially.

Choose a parallel wave only when the expected wall-time saving exceeds worker startup and merge overhead.
The default preflight wave may combine independent reads such as ticket retrieval, project-context lookup, code mapping, and baseline validation; branch/worktree writes remain serialized.

Return: Ordered plan, approval blockers, risks, verification map, and planning rubber-duck result tied to the plan revision.
