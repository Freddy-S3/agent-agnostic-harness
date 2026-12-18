---
name: ship-explore
description: "Check a Ship task’s premise and gather just the evidence planning needs. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-explore

Read the preflight packet and scoped instructions. Read and test only; do not change the project.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Interrogate the premise BEFORE planning, per `instructions/rules/premise-interrogation.md`.
Planning takes the task's framing as given and optimises inside it, so a premise that is false survives planning intact.
Name what must be true, say how it was established, run the cheapest check that would falsify it, and name what scope could be dropped.
If the premise is large or cannot be checked cheaply, route to `/grilling` instead of proceeding on the assumption.

Return: Verified or unresolved premise, code map, closest reference, and scoped open questions.
