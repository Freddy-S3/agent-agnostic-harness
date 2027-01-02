# Queue

`/queue` is the backlog for ideas too large to run inline — see `skills/queue/SKILL.md`
for the full contract. This directory documents one design decision worth calling out:
the queue is split in two, by what gates the work.

## Why two queues

The user gets limited PC time per day but plenty of phone time. A single queue means a
phone-doable item (research, drafting, a PR waiting on review) sits behind whatever's
next in line even when it needs nothing but a thumbs-up, and a PC-bound item (a local
install, a build he needs to watch) can't jump ahead just because he happens to be at
his desk. Splitting by gate — not by project, not by priority — lets each queue move at
the pace its own approval channel actually allows:

- **`QUEUE-PC.md`** — needs local toolchain, software installs, folder-access
  approvals, or eyes on a running build.
- **`QUEUE-PHONE.md`** — research, drafting, review, PR merges, anything an agent can
  drive to completion with only phone-based approval.

Items move between the two when reality doesn't match the original classification — a
blocked PC item can have a phone-doable half worth splitting out. See either file's
header for the move mechanic; it's just cut-and-paste of a self-contained `## ` entry
plus a one-line log note explaining why.

`/status-report` reads both files and reports them as separate groups (NEEDS PC /
NEEDS PHONE) so a phone check-in surfaces exactly what a thumbs-up can unblock, without
mixing in items that need the desk.

## Declaring answer options on a blocker

Any item that needs a decision from Faruk carries an `Options:` field: a bullet list of the
answers that actually fit the question it is asking.

```
Status: pending
Options:
- Branch, commit, push, PR
- Show me the diff first
- Leave it
```

`tools/queue-dashboard` renders those as one-click choices. Without them a blocker offers
only a free-text box, because a generic approve/reject is not an answer to "which resume
rendition is the default" and pretending otherwise wastes the decision.

The field belongs next to `Status:` and above `Log:`. Writing it is the job of whichever run
logs the blocker, because that run is the one that knows what the alternatives are; a later
reader has to reconstruct them from prose. Options are also the cheapest handoff to the next
agent: they record which paths were considered, not just which was chosen.

## Recording an answer from another channel

When Faruk settles an existing queue item in a direct conversation or on another agent host,
update the queue entry with `DECIDED` and `ANSWERED` in the same turn whenever possible.
If that file is unavailable, append one JSON object to `ANSWERS.jsonl` in this directory so
the dashboard can remove the stale blocker:

```json
{"file":"QUEUE-PHONE.md","title":"Exact queue item title","answer":"The full decision","source":"direct conversation","recorded":"2026-08-24","state":"answered"}
```

The exact queue filename and exact `## ` title are required.
The newest record for that key wins; `state` values `open` and `withdrawn` reopen it.
Use `tools/queue-cas.ps1 fingerprint` and `append` for the write because this file is shared
mutable state.
This is an explicit handoff, not an inference from `status/TRACKER.md` or chat prose.

## Declaring downstream impact

When one queue item must be answered or completed before another can move, add a
`Depends on: <exact queue item title>` line to the dependent item.
The dashboard reads both queue files on every poll, follows these dependency edges, and
puts the item with the largest unfinished direct and transitive fan-out first.
It shows the count on the source card without changing the hand-authored file order.
Use one `Depends on:` line per prerequisite.
Keep the title exact and unique; unresolved or ambiguous references are ignored rather
than guessed.

```
## Choose the deployment target
Status: blocked
Blocked reason: Pick the hosting target.
Options:
- Use Cloudflare Pages
- Use Vercel

## Deploy the dashboard
Status: pending
Depends on: Choose the deployment target
```

## Routing metadata for interactive decisions

The interactive dashboard binds every action to exactly one project, repository, session, and run.

Add `Project:`, `Repo:`, `Session:`, and `Run:` fields to an item when a connected session should receive its decision directly.

Use `Requires local files: true`, `Requires local credentials: true`, `Requires freshest sync: true`, or `Required tools: tool-name` to make worker selection leave the item for the desktop connector when cloud capability is insufficient.

Cloud delivery is first for connected remote repositories.

The desktop connector is the single worker for local-only or freshest-sync work, and unavailable capabilities remain queued rather than being duplicated across workers.

The browser action allowlist is limited to answering, approving, skipping, and unblocking.

See `docs/QUEUE-CONTROL.md` for the action/session contract, encrypted offline snapshots, adapter boundary, and required host authorization.

## Write the decision, not its history

`Blocked reason:` and `Options:` are read cold, on a phone, by someone who has never seen the
session that wrote them. They must state the whole decision on their own: what is being asked,
what it affects, and what happens either way. `Log:` is the other audience - dates, measurements,
what a previous run concluded, what changed. Keep them apart. Audit prose written into the
decision field is why the dashboard filled with items nobody could action.

Do not write into `Blocked reason:` or `Options:`: back-references with no referent (`the four
fixes`, `see above`, `as previously noted`), continuity claims (`unchanged since`, `restating the
earlier answer`), bare dates pointing at earlier prose (`the 2026-08-11 partial answer`), or any
narration of why the item was rewritten. Each option is a complete sentence describing what it
does, because the button label is all the reader gets - `Apply all four fixes` names nothing.

The dashboard renders `blockedReason || asks[0] || ''`, so a good `Blocked reason:` is what
reaches the card. Do not leave a question in a log line and expect it to be seen.

Two format rules, because the parser drops what it cannot match and never says so:

- Write options as `- ` bullets, one line each. A numbered list produces no buttons at all,
  and a bullet that wraps onto a second line silently truncates every option after it.
- Keep `Blocked reason:`, `Options:`, `Repo:` and `Added:` contiguous, with no free prose
  between them. `Blocked reason:` runs until the next `Field:` line, so prose placed under it
  is swallowed into the description and lands on the card.

The full rule, with a worked good/bad example taken from a real item, is in
`instructions/AGENTS.md` under the unpersisted-decision rule.

## One-item software-factory runs

`tools/queue-runner.ps1` is the durable boundary for unattended product work.
It chooses one highest-impact `in-progress` item before `pending` work, requires exactly
one existing Git repository in `Repo:`, and uses `tools/queue-cas.ps1` for queue mutations.

The `start` action writes a checkpoint before marking the item `in-progress`.
The `checkpoint` action records write-ahead intents and runnable discriminators.
The `stop` action leaves the item resumable after usage, permission, network, or tool
failure.
The `finish` action requires bounded verification and a PR handoff before it marks code
work done.
It never merges, publishes, pays, sends external messages, or deploys production.

With approval and access to the real phone queue, use one low-frequency queue-runner task
that exits before model work when no actionable item exists. Follow the
[proactive workflow rule](../instructions/rules/proactive-workflows.md) for schedule proposals and setup.

## Where the real queue files live

`QUEUE-PC.md` and `QUEUE-PHONE.md` are gitignored and not tracked in this repo. Real
backlog content — project names, notes on real incidents, anything specific to one
person's actual work — has no business in a public git history. The skills
(`skills/queue/SKILL.md`, `skills/status-report/SKILL.md`) read from a configurable
path: an env var if set, falling back to `~/.claude-harness/queue/` outside any git
repo, falling back to this directory (`queue/`) if files exist here — gitignored either
way, so an accidental `queue/QUEUE-PC.md` in this directory never gets committed, it
just isn't the primary location.

What *is* tracked here, because it's the actual portfolio artifact:

- The `/queue` and `/status-report` skill mechanics that know about the PC/phone split.
- `QUEUE-PC.example.md` / `QUEUE-PHONE.example.md` — invented illustrative items
  showing the pattern in use, safe to publish.
- This file.

## Import and synchronize the private website

Use Node.js 20 or newer.
From the machine holding the real queue files, give the queue sync client the website unlock token via `QUEUE_SYNC_TOKEN` or a private file named by `QUEUE_SYNC_TOKEN_FILE`.
Keep the token and real queue data outside Git.

```powershell
node tools/queue-sync.mjs seed --queue-dir <local-queue-directory>
node tools/queue-sync.mjs sync --queue-dir <local-queue-directory>
node tools/queue-sync.mjs status --queue-dir <local-queue-directory>
```

`seed` needs both local queue files and creates only missing website files.
`sync` compares local and website revisions with the last shared revision.
It pushes local-only changes, pulls website-only changes, and stops on conflicting edits or deletions.
It verifies the resulting revisions against a fresh response.
The files are `QUEUE-PC.md`, `QUEUE-PHONE.md`, and `ANSWERS.jsonl` when present.

Queue agents write locally first and delegate the website update and verification to a subagent.
Website edits stay on the relay when the PC is offline and download the next time a local queue run syncs.
On a new Cloud host, set `CLAUDE_HARNESS_QUEUE_DIR` to a writable local directory so sync and the queue runner use the same path.
