---
name: ship-synthesize
description: "Integrate a settled Ship diff and produce verification evidence. Use for the corresponding /ship phase, not to start the full workflow."
user-invocable: true
disable-model-invocation: false
---

# ship-synthesize

Use the settled implementation and only make mechanical, behavior-preserving corrections within the claimed write paths. Any changed revision invalidates prior evidence for that revision.
When invoked independently, keep the same scope and permission checks; never infer approval from a standalone invocation.
When delegated by Ship, return evidence via its [phase handoff contract](../ship/SKILL.md#factory-handoff-contract).

Before forming the validation packet for a code change, scan the implementation diff for duplicated logic, needless indirection, and avoidable work on the changed path.
Apply only behavior-preserving fixes within the approved scope. Carry uncertain or broader findings into Evaluate for disposition.
Form the validation packet from the resulting changed paths, risk markers, and acceptance criteria.
When a project has a factory manifest, invoke `/replay` for its representative cases and return the JSON report and tested changes for the orchestrator to record in the ledger so Closing can reuse the result.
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

Return: Final changed paths, exact revision, validation per lane, proof paths, and blockers.
