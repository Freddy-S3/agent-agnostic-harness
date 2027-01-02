---
name: ship-review
description: "Challenge a revision and return a complete, read-only review verdict. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-review

Use the exact settled diff and validation results. Do not change the worktree or negotiate approval.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Run an **adversarial** review of the complete diff using [Code Review](../codereview/SKILL.md) and hold its findings for synthesis before publishing a verdict.
`/codereview` owns the reviewer mindset, review checklist, finding labels, Standards and Spec-Fidelity axes, smell baseline, and debugging-change filter.
`/ship` owns the gate presentation, approval timing, and the post-approval remediation sequence below.
Return the complete `/codereview` verdict and findings so the orchestrator can render Gate 2.

Use the evidence and handoff requirements in the [proactive workflow rule](../../instructions/rules/proactive-workflows.md). Scope an independent reviewer to the exact revision, acceptance and sources, and prioritize the behavior with the greatest rollback cost. Reconcile checks against the final revision.

When the change has multiple material risk markers, run up to three independent read-only review lenses in parallel - behavior and spec fidelity, integration and security, and tests and operability - then give their reports to one synthesis owner.
Do not launch review lenses merely to increase the worker count, and do not let them edit the worktree.
The synthesis owner must reconcile duplicate findings against the settled diff and required checks before presenting Gate 2.
Before finalizing the `/codereview` verdict, run [Ship rubber duck](../ship-rubber-duck/SKILL.md) in review mode against the settled diff and validation evidence.
Return its result for the orchestrator's ledger and reconcile material findings into the existing `/codereview` verdict and remediation path.
Treat unresolved material findings as review blockers.
Require a current review rubber-duck result to publish a verdict or leave Evaluate, including after a review rerun or resume.
Personal mode and the trivial/config-only `skip review` shortcut still require the check.

Return: Full verdict, all findings with labels, review rubber-duck result, and the exact reviewed revision.
