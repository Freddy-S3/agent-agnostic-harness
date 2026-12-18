---
name: ship-reflect
description: "Run Closing and draft the Ship coordination and learning handoff. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-reflect

Use [Closing](../closing/SKILL.md) for analysis and drafts only in `/ship`. Return the proposed writes, coordination summary and intentional omissions; the orchestrator applies allowed writes, sends or archives after the relevant approval.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Draft the Closing handoff for an outcome in a repository with `AGENTS.md`. Do not apply proposed harness changes or send the coordination summary yourself.

Return: Proposed durable updates, what not to capture, coordination summary, and remaining next actions.
