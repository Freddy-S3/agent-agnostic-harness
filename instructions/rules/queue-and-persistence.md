# Queue and Persistence Formats

Read this before asking a blocking question or writing or updating any queue item, `status/TRACKER.md` entry, or blocked decision.

## Continue while awaiting input

1. Identify the decision, the work that depends on it, and any independent work already authorized. Include shared files, mutable state, and downstream queue dependencies when deciding what can proceed. Pause the dependent work and keep required approval gates in force.
2. Give the user the decision and its impact in the active conversation. When the host supports asking without ending the turn, use that capability and continue the independent work. When asking ends the turn, finish safe independent work before asking if the question can wait. For an urgent question, ask promptly and record remaining work for resumption.
3. Delegate an independent slice only when delegation is authorized and its inputs, write ownership, and verification are clear. Keep the decision in the active conversation. If a queue item owns the question, record it on that item and use the queue's answer flow for a reply from another surface.
4. Before ending the turn, persist unresolved decisions using the queue format below and record the next dependent action in the task ledger when one exists. When an answer arrives, verify it applies to the current decision and state, record it, and resume the dependent work. If independent work is exhausted, stop at the outstanding question with the completed work and the blocked next action.

For example, when a schema decision blocks a migration, a baseline test run against the current revision can continue if it uses independent fixtures and its result is identified as baseline evidence. Migration edits and tests that require the selected schema wait for the answer.
It carries the field contracts, the parser traps, and the worked example behind the core persistence rule.

- For every queue write, update the local copy with the queue CAS tool and assign the website write and verification to a subagent.
  Use the `/queue` skill's local and website copy workflow, including its read-back and conflict handling.
  Keep a local write pending until its website revision has been verified.

- **Write to the queue files, not to `status/TRACKER.md`, when only one is possible.** `TRACKER.md` remains the right place for assumptions and skips, and `/status-report` still reads it, but it is not on the dashboard's path. Keep writing both; if a session can only manage one, the queue file is the one that reaches him.
- **Reconcile settled queue decisions before replying.** When Faruk answers, says an item is already done, or otherwise settles a question that matches an existing `## ` queue entry in any conversation, update that entry in the same turn: record `DECIDED` and `ANSWERED`, mark it `done` only after verifying the work landed, or create a new self-contained item for remaining work. Read the changed entry back. If the queue file cannot be updated in that turn, append the exact `file` and `title` plus the full answer to `ANSWERS.jsonl` in the resolved queue directory, then reconcile the queue entry on the next run. The dashboard has no transcript watcher; `ANSWERS.jsonl` is the explicit cross-channel handoff, not a place to infer decisions from ordinary prose.
- **A queue item must be self-contained.** The description is read cold, on a phone, by someone who has never seen the session that wrote it. Write it so that reader can decide without opening a repo, scrolling the log, or remembering a previous conversation. State the actual decision in full: what is being asked, what it affects, and what happens either way. An item that requires context to interpret is an item Faruk cannot action, which makes it identical to one that was never persisted - the failure this whole rule exists to prevent, arriving one step later.
	- **The fields have different readers. Do not conflate them.** `Blocked reason:` and `Options:` are for Faruk deciding now; they carry the question and the choices, in full, in the present tense. `Log:` is the audit trail, for an agent or a future session reconstructing history; it carries dates, what changed, what was measured, and what a prior session concluded. Same item, two audiences. Writing history into the decision field is the root cause of every unreadable item on that dashboard.
	- **Banned in `Blocked reason:` and `Options:`:** back-references with no referent (`the four fixes`, `see above`, `as previously noted`, `the item below`), continuity claims (`unchanged since`, `still outstanding from`, `restating the earlier answer`), bare dates pointing at earlier prose (`the 2026-08-11 partial answer`), and any meta-commentary about why the item was rewritten or reformatted. That last one is process narration; it belongs in `Log:` or nowhere. If a phrase only makes sense to someone who read the log, it is a log line.
	- **Options must be complete, self-describing sentences.** They render as the only labels on the answer buttons, so each one has to state what it does on its own terms. `Apply all four fixes` is not an option, it is a pointer to a list the reader cannot see.
	- **Worked example.** This item was live on the dashboard on 2026-08-14 and is the reason this rule exists.

		Bad, as it actually rendered - every sentence is about the item rather than about the decision:

		> 2026-08-14: DECISION NEEDED FROM FARUK. Restating the 2026-08-11 partial answer as an actual blocker, because "not yet authorised" recorded in prose kept the item reading as ordinary pending work and it never surfaced as something waiting on him. The four fixes are unchanged and still unauthorised. `Options:` added above.

		It names no fix, points at another date's answer, and spends its last clause narrating its own edit. The reader learns that a decision exists and nothing about what it is.

		Good - the same decision, stated so it can be answered cold:

		> Blocked reason: The Google-targeted resume rendition (`resume/renditions/google-concorde`) has two content defects left. Its Projects section lists only one project, Agentic Engineering Harness, which looks thin for a Google application; The Compounding Engineer was there previously and can be restored from PR #7. And the Santoku VR bullet trails off with "...launch, and five and a half years of production maintenance", where the date range already conveys the duration. Both need your sign-off because you asked to be consulted before content changes to this rendition.
		>
		> Options:
		> - Restore The Compounding Engineer and cut the Santoku maintenance tail
		> - Restore The Compounding Engineer only, leave the Santoku bullet as it is
		> - Cut the Santoku maintenance tail only, leave Projects with one entry
		> - Leave both as they are

	- **Two format traps, both of which fail silently.** The parser drops what it cannot match, and nothing warns you - the item simply renders wrong. First, `Options:` must be a run of `- ` bullets with **each option on exactly one line**; the match is `((?:[ \t]*-[^\n]*\n?)+)`, so a numbered list (`1.`) yields no options at all, and a wrapped bullet ends the run there and silently truncates every option after it. Five items on 2026-08-15 had written good options as numbered lists and had been rendering with no buttons at all. Second, `Blocked reason:` runs until the next line matching `^[A-Z][a-z]+ ?[a-z]*:`, so **the field block must be contiguous**: put `Options:`, `Repo:` and `Added:` directly under it, before any free prose. With prose in between, the whole body is absorbed into the description - one item was rendering 2164 characters of margin measurements onto a phone card.
	- **The renderer takes the field, not the log.** `tools/queue-dashboard/server.mjs` renders `blockedReason || asks[0] || ''`, so a well-written `Blocked reason:` is what Faruk sees. Before 2026-08-15 the precedence was reversed and any log line matching `DECISION NEEDED` shadowed the field entirely, which is how audit prose reached the card in the first place. Do not rely on a log line to carry a question.
- **Confirm the write landed by reading it back.** A session on 2026-08-14 had a `TRACKER.md` append refused by a permission classifier and carried on as though the record existed. The file is writable in the ordinary case - verified by probe - so the block was situational, most likely a session whose working directory was a different repo writing to a path outside it, which is precisely the shape of every parallel run. A blocked write must be reported as a blocked write, naming the exact path and the actual error, so the parent session can persist it instead. Silence after a failed write is the failure mode this whole rule exists to end.
