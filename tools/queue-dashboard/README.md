# Queue dashboard

A local, live view of the queue with authenticated controls for safe owner decisions.

```
node tools/queue-dashboard/server.mjs
# http://127.0.0.1:4317
```

The page is split into five tabs:

- **Next** is the generated Control Center: what to do next, what is blocked on you, what is in flight, and which sources were not readable.

- **Queue** shows only unanswered and unfinished work, including the PC and phone gates.
- **History** keeps answered and completed items available without crowding the working queue.
  It is ordered newest first on the date an item left the queue - its answer date, falling
  back to its newest dated log line - and anything older than `ARCHIVE_RECENT_DAYS` (7)
  collapses behind a disclosure rather than being dropped.
  Answers no agent has acted on yet lead the panel under **Answered, not picked up yet**,
  flagged so they can still be changed. An answer counts as picked up when the item has a
  `Log:` line dated on or after the answer that is not the answer's own echo; status is
  deliberately not used, because the queue holds `Status: done` items whose answer was
  never acted on and `Status: blocked` items whose answer was.
- **Reading list** contains the live `STUDY.md` checklist.
- **Jobs** contains the live `JOBS.md` recommendation board.

Items are hidden from the Queue tab, not deleted.
The Review inbox appears on Next and Queue. It groups open pull requests by feature and
puts the next decision above its PRs.

Run the browser regression check with `py tools/queue-dashboard/test_dashboard.py`.
Run the live phone-path check with `py tools/queue-dashboard/test_dashboard_phone.py`.
It reads the local dashboard token and Tailscale address, then renders at 390px without writing queue data.

## Run it from a pinned worktree, not the shared clone

The dashboard is a long-running service; the clone it runs from is also a working tree
that other sessions check branches out of. Those two facts collide. A concurrent session
switched `agent-agnostic-harness` from this branch to another mid-session, which silently
replaced `server.mjs` with a pre-auth version while a tailnet proxy was about to be
pointed at the port.

So give it its own checkout and point the hook there:

```
powershell -NoProfile -File ~/Repo/agent-agnostic-harness/tools/worktree-add.ps1 `
  -RepoRoot ~/Repo/agent-agnostic-harness `
  -Path ~/Repo/agent-agnostic-harness-dashboard `
  -Branch feature/queue-dashboard `
  -StartPoint origin/main `
  -Family agent-agnostic-harness
```

`start.ps1` also fails closed: it greps the server file for the token check and refuses
to start anything that lacks it, so a mispointed path degrades to "no dashboard" rather
than "unauthenticated dashboard".

## Starting it automatically

`start.ps1` starts the server only if nothing is already accepting on the port, so it is
safe to run on every Claude Code session. Wire it up as a `SessionStart` hook in
`~/.claude/settings.json` (a local file, deliberately not tracked here):

```json
"hooks": {
  "SessionStart": [
    { "hooks": [ {
      "type": "command",
      "shell": "powershell",
      "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"$env:USERPROFILE\\Repo\\agent-agnostic-harness-dashboard\\tools\\queue-dashboard\\start.ps1\"",
      "async": true,
      "timeout": 20
    } ] }
  ]
}
```

`async` keeps it off the startup path. If two sessions start at once and both find the
port free, the loser exits quietly on `EADDRINUSE`. Server output goes to
`%TEMP%\queue-dashboard.log`.

## The stale-checkout guard

A running dashboard looks identical whether it is serving current code or code from
months ago, so a checkout left on a merged branch is invisible until someone notices a
shipped feature missing from the page. That has now happened twice, most recently when
the pinned worktree sat on the branch from PR #23 and kept serving it after #25 and #26
merged - the study checklist was live in `main` and absent from the page for a day.

Before the up-check, the launcher resolves the **running server's** repository from the
listening process's command line - not its own `$PSScriptRoot`, which is a different
checkout by design and would audit the wrong `HEAD` in exactly this split - and asks
whether `origin/main` is contained in that `HEAD`. Two details matter:

- The question is `merge-base --is-ancestor origin/main HEAD`, not the other way round.
  The intuitive direction is wrong: a branch that was merged and then left behind is
  still an ancestor of `main`, so it reports healthy for the one case this catches.
- The staleness check runs **before** the "is the port already up" early exit. The whole
  failure mode is a healthy-looking port serving old code, so a guard placed after that
  exit would never run when it was needed.

`origin` is fetched at most once an hour, and an unanswerable check - no git, no network,
no `origin/main` - is treated as current rather than stale. A launcher that cries wolf
offline gets ignored, which costs more than the problem it reports.

It **warns** rather than killing, because submitted answers are on disk but text still
being typed into an answer box is not, and discarding that to fix a staleness problem the
user has not seen yet is the wrong trade. Pass `-Restart` to stop the old server and
relaunch from the current checkout:

```
git -C <serving-repo> pull --ff-only
powershell -NoProfile -ExecutionPolicy Bypass -File tools/queue-dashboard/start.ps1 -Restart
```

## Why it is a server and not an artifact

An artifact is a snapshot. It is published once, so it cannot see a queue file that
changed a minute later, and answers given inside it have to be hand-carried back into
the queue by a later session. This reads the real files on every request and writes
answers straight back, so there is no capture step and nothing to re-transcribe.

## What it shows

**Blocked on you** comes first and holds only unanswered items that the queue format marks
as waiting for a decision.
An item counts as blocked when it has a `Blocked reason` field, or a log line saying
`DECISION NEEDED` / `BLOCKED ON YOU` / `NEEDS YOUR DECISION`, **and** no local or
cross-channel answer is recorded for it yet.
Everything else is collapsed underneath.
PR check results come from `gh` and are cached for 60 seconds. The inbox shows the
source timestamp, incomplete repository coverage, and the timestamp of any saved snapshot.
Queue and answer-ledger reads continue on every poll.

### Feature review inbox

To group related open PRs, put this optional section in each PR body. Reuse one
stable feature slug and title across the group, including across repositories that the
dashboard reads.

```markdown
## Review inbox
Feature: example-rollout | Example rollout
Decision: Choose the rollout scope
Stewarding: 0123456789abcdef0123456789abcdef01234567
```

Add a decision when a human call is useful. Use wording appropriate for the
repository's audience. The first decision is prominent, and additional calls
remain visible under their PRs. Use the full current head SHA for `Stewarding` while
working on CI or review feedback, and remove it on handoff. The badge reports a
matching PR-body marker. Check the PR for the latest progress.

PRs without feature metadata appear individually. Each row shows the head when
available, summarizes check outcomes, and names failed checks. Ready for review
requires a clean GitHub merge state, at least one passing check, and no failed,
running, or unknown checks. Skipped and neutral checks are displayed separately.
Use the existing PR and Ship gates to decide when to merge.

Open queue items are ordered by downstream impact within each gate, with the highest
impact first.
An item declares a dependency by adding `Depends on: <exact queue item title>` to the
dependent item.
The dashboard resolves those declarations across both queue files on every poll, counts
both direct and transitive unfinished dependents, and shows the resulting `unblocks N
open items` label on the source card.
Answered and completed items do not inflate the count.
Exact-title matches must be unique; unresolved or ambiguous references are ignored rather
than guessed.
Items with no declared downstream dependents retain their source order as the tie-breaker.
The dashboard never rewrites queue-file order to apply this view.

## What a portal action does

Each queue card offers **Answer**, **Approve**, **Skip**, and **Unblock** controls.

Every control submits a durable action with an action id, exact queue target, owning project and repository, session/run reference, capability requirements, and an allowlisted payload.

The contract chooses one worker: cloud-first for connected remote repositories, the outbound desktop connector for local-only or freshest-sync work, or a deferred desktop queue when the required capability is unavailable.

The action log and audit log are append-only and keyed by the action id, so a retry returns the existing result instead of applying an approval twice.

The dashboard applies the safe queue decision once through the existing backup, mtime, and temp-file write guards.

When a live adapter is unavailable, the action remains durable for the next authorized session.

The browser cannot submit shell, merge, deploy, secret, credential, billing, or public-publishing actions.

See [docs/QUEUE-CONTROL.md](../../docs/QUEUE-CONTROL.md) for the contract, capability checks, encrypted offline snapshots, and host authorization boundary.

## Answers from another channel

The dashboard cannot read chat transcripts, so a direct-conversation answer needs one
small durable record before the conversation closes: append one JSON object to
`ANSWERS.jsonl` in the queue directory.

```json
{"file":"QUEUE-PHONE.md","title":"Exact queue item title","answer":"The decision in full","source":"direct conversation","recorded":"2026-08-24","state":"answered"}
```

The key is the exact queue filename plus exact `## ` title.
The newest record for that key wins, and `"state":"withdrawn"` or `"state":"open"`
reopens it.
The dashboard uses this ledger only when the queue item does not already contain its own
`DECIDED` or `ANSWERED` record, and shows the settled item in History.
It ignores malformed lines rather than taking the whole dashboard down.
This is the handoff for answers made in a direct conversation, a background run, or another
agent host; it is not an invitation to infer an answer from ordinary tracker prose.

## Reading list tab

`STUDY.md` in the queue directory is rendered as a live checklist under the Reading list tab.
It is a plain GitHub-flavoured Markdown task list: `## ` headings become tracks, and every
`- [ ]` / `- [x]` line becomes a row with a per-track and an overall count. Prose that is
not a track - a rationale note, a preamble - must sit under a `### ` or deeper heading, or
it renders as an empty `0/0` track.

Ticking a box rewrites that one line in the file. Nothing else about it is special: no
`DECIDED` line, no `Log:` entry, no `TRIAGE` row, and it never appears under **Blocked on
you**, because finishing a chapter is not a decision anyone is waiting on. Edit the file
by hand whenever you like; the page picks it up on the next 5s poll.

It lives here because this is the page already open on the phone, which is where the
studying actually happens. Delete the file and the tab just says so.

## Jobs tab

`JOBS.md` in the queue directory is rendered as a tiered application board under the Jobs tab.
Tier order is the recommendation priority.
Within each tier, postings are sorted by salary ceiling, Glassdoor culture score, then estimated fit likelihood.

Permanent full-time postings belong in the Tier S/A/B/C sections.
Contract postings that fit the Agent Operations Console ticket-to-PR and AI harness positioning belong under a final `## Contract - secondary priority` section, which the dashboard renders after the permanent tiers.

Each card links to the posting and to Glassdoor.
Glassdoor publishes no free ratings API, and scraping it is against their terms and actively blocked, so the dashboard never fetches a rating.
Set `Glassdoor: <url>` on a posting to link its employer page directly; without one the card falls back to a Glassdoor search for the company name, which is one click from the rating.

Ratings are entered by hand, for the employers worth the minute it takes.
Put the number in the `Culture:` field, as `Culture: 4.7/5 Glassdoor`.
Anything that is not a rating out of 5 - including the `Culture: not verified` placeholder that discovery writes - counts as unrated.
An unrated employer ranks as unknown, not as bad: culture only breaks a tie when both postings carry a real rating, so rating one company never pushes every unrated one below it.

The status selector writes `new`, `interested`, `applied`, or `pass` back to the matching job in `JOBS.md`.
Changing a status does not submit an application; it only records the tracking state.
Fit likelihood is an estimate based on resume overlap and the posting, not a hiring prediction.
Missing salary or culture data is shown as unverified rather than invented.

## Hosted sync for jobs and reading

The authenticated relay advertises `JOBS.md` and `STUDY.md` alongside the queue files
in its sync manifest. Both use the same revision checks as the queues, including after
a job status or reading checkbox is changed in the browser. Older relays still sync
their original files with the current client.

To seed one board from its real local file, run `node tools/queue-sync.mjs seed --file JOBS.md`
or select `STUDY.md`. Use `--queue-dir <path>` to select a different local queue directory.
Seed commits a file only when its hosted counterpart is absent or already matches.
For later changes, run `node tools/queue-sync.mjs sync --file JOBS.md` with the same
local directory so the client can compare against the last shared revision. Omit
`--file` to sync all files advertised by the relay.

## Safety of the write-back

The queue files are long and hand-written, so every write is guarded:

- a `.bak` copy is taken before the file is touched
- the write is temp-file-plus-rename, so a crash cannot leave a half-written queue
- the page sends the mtime it read; a newer mtime on disk returns 409 and refuses the
  write, so a concurrent session or dispatch run is never clobbered
- only the target item's block is rewritten; the rest of the file is passed through
  byte for byte

A job status or study tick also sends the SHA-256 revision shown in the browser so a change
by the sync client is detected even if the file modification time is the same.
A study tick also sends the text of the
task it thinks it is ticking, and a mismatch returns 409. The index alone would tick
whatever line happens to sit at that position if the file were reordered between the read
and the click.

Polling pauses while the answer box has focus, so a repaint cannot wipe half-typed text.

Action records are stored as `.queue-actions.jsonl` and audit evidence as
`.queue-action-audit.jsonl` in the queue directory.

These files are local handoff records, not a cloud connection or an execution permission.

## Unlocking

Every request needs a token, including loopback ones. That is deliberate rather than
paranoid: under `tailscale serve` the phone's requests arrive at the server *from*
127.0.0.1, so exempting loopback would exempt the phone too, and telling them apart
would mean trusting a request header the server cannot verify.

The token is generated on first run and stored in `.dashboard-token` inside the queue
directory (outside the repo, never committed). It is also printed at startup, so
`%TEMP%\queue-dashboard.log` has it. Set `QUEUE_TOKEN` to pin your own instead.

Visiting the dashboard shows an unlock form; the cookie it sets is `HttpOnly`,
`SameSite=Strict`, and good for a year, so it is a once-per-browser step. Deleting
`.dashboard-token` and restarting rotates the token and logs every browser out.

## Reaching it from a phone

The server stays bound to `127.0.0.1` and is never exposed to a network directly.
Tailscale puts your phone and PC on a private mesh and proxies into that loopback port:

There are two ways to do it. Both keep the dashboard off the public internet and off the
local network; they differ in whether Tailscale proxies for you or you bind its address
directly.

**Direct tailnet bind (no admin console needed).** Create the marker file and restart:

```
New-Item -ItemType File ~/.claude-harness/queue/.dashboard-tailnet
```

The server then listens on loopback *and* on the machine's `100.x` Tailscale address,
and nothing else. The address is validated against Tailscale's `100.64.0.0/10` range
before binding, so a misreported `0.0.0.0` or LAN address is refused rather than
exposing the queue to the local network. Traffic is WireGuard-encrypted end to end;
there is no TLS certificate, so the browser will call `http://100.x.y.z:4317` insecure
even though the transport is not. Delete the marker to go back to loopback-only.

**`tailscale serve` (HTTPS, needs Serve enabled once on the tailnet).** Gives a real
certificate and a `https://<machine>.<tailnet>.ts.net` name:

```
tailscale up                       # once, on the PC - opens a browser to sign in
tailscale serve --bg 4317          # publish to your tailnet over HTTPS
tailscale serve status             # prints the URL
```

If it answers "Serve is not enabled on your tailnet", that is a one-time toggle in the
Tailscale admin console, not something the CLI can turn on.

Install the Tailscale app on the phone, sign in to the same account, then open that URL
and unlock once. Nothing is exposed publicly, no router port is opened, and only devices
signed in to your own tailnet can reach the hostname at all. The token is the second
layer behind that.

To stop publishing: `tailscale serve --https=443 off`.

## Configuration

| Variable | Default |
|---|---|
| `QUEUE_DIR` | `~/.claude-harness/queue` |
| `PORT` | `4317` |
| `QUEUE_TOKEN` | generated into `.dashboard-token` on first run |
| `QUEUE_SNAPSHOT_KEY` | optional 32-byte base64url or 64-character hex key for encrypted offline snapshots |
| `QUEUE_CLOUD_CAPABILITIES` | optional JSON capability record for an authorized cloud adapter |
| `QUEUE_DESKTOP_CAPABILITIES` | optional JSON capability record for an authorized desktop connector |
| `QUEUE_OFFLINE` | `0`; set to `1` only when serving the encrypted snapshot intentionally |

It binds `127.0.0.1` only, and should stay that way. The queue holds private content, so
remote access belongs behind an identity-checked mesh like Tailscale, not behind a
`0.0.0.0` bind or a public tunnel.
