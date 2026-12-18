---
name: research
description: "Investigate a question against high-trust primary sources and capture the findings as a Markdown file. Use when the user wants a topic researched, docs or API facts gathered, claims verified, or a named archive or documentation set reviewed."
user-invocable: true
---

# Research Skill

## Workflow

### 1. Go to Primary Sources
- Investigate against **primary sources** — official docs, source code, specs, first-party APIs — not a secondary write-up of them.
- Use an available webpage or document-retrieval tool for official documentation and specs, an available repository-search tool for source-of-truth external code, and `semantic_search`/`grep_search`/`read_file` for facts that live in this workspace.
- If the needed external retrieval or repository-search tool is unavailable, report that limitation and request a source or access path instead of substituting an unsupported tool.
- Follow every claim back to the source that owns it. If a secondary source (blog post, forum answer, Stack Overflow) is the only thing available, say so explicitly and try to corroborate it against the primary source before trusting it.
- For a narrow fact check, prefer a few authoritative sources over many shallow ones. Use the archive coverage workflow below when the breadth of a named collection matters.

### Archive Coverage (a named archive or documentation set)

1. **Bound the snapshot before drawing conclusions.** Record the collection, official index or versioned manifest, date/version checked, inclusion bounds, and exclusions. Follow official pages, cursors, or load-more results through the end of that scope, and record the last page or manifest revision. Search hits, excerpts, and a recent-only feed are discovery aids, not evidence that the inventory is complete.
2. **Reconcile the denominator.** Deduplicate by canonical URL or stable source ID so aliases do not count twice, and keep distinct versions if they are in scope. Compare the unique inventory against any independently verified in-scope count. If an index lists 30 posts but the first view shows 24, trace the other six to their source or report them as missing. If no reliable total exists and listing is unfinished, use “total unknown; N inventoried.”
3. **Track every inventoried item.** Classify each one once as `body-read` (read the full primary content), `screened` (index, title, abstract, or excerpt only), `inaccessible` (body access failed; note why), or `pending` (not finished). Keep the source reference and any blocker with the row. Don't change an item's status to body-read because its title or snippet looks conclusive.
4. **Match the stop rule to the ask.** For a broad overview, state the screening or sampling rule and label findings as applying to the bodies read. “All posts,” “every page,” and other exhaustive requests require reading every in-scope body; keep going through remaining pages and bodies until done or a real access/tool/time limit stops you. At a limit, report partial coverage, the missing/inaccessible/pending scope, and the next index page or batch to resume.
5. **Check coverage before reporting.** Build the inventory JSON with `snapshot` (source and bounds), `indexComplete` (true only after reaching the official end of scope), `expectedCount` (verified unique total or null), and `items` (`id` and `status` for each row). Run `python3 <research-skill>/scripts/check_archive_coverage.py <inventory.json>` and add `--require-complete` before making an archive-wide completion claim. Use `python` instead of `python3` if that is the Python 3 command on this host. If Python is unavailable, reconcile the same counts manually and say the check was manual.

Lead the answer with the bounds and `body-read / total`, then show screened, inaccessible, pending, and unenumerated counts as applicable. An inventoried or screened archive is not a read archive. Claim a complete archive review only with a verified complete inventory and every in-scope body read; neither a few strong citations nor a full index meets that bar. Keep the inventory separate from the claim evidence ledger below.

### 2. Cite Every Claim
- Each finding must carry a citation: a link/path and line number for in-repo files, or the exact doc/spec title and section for external sources.
- Never state a fact without a source attached to it. If you can't find a source, mark the claim as unverified rather than dropping the caveat.
- Quote sparingly and precisely; paraphrase the rest, but keep the citation pointing at the exact section that supports the paraphrase.

### 3. Keep an Evidence Ledger
- While researching, track each claim as a row: **claim → source → confidence (confirmed / inferred / unverified)**.
- Confirmed: directly stated in a primary source you read.
- Inferred: derived by combining multiple confirmed facts or by reading code behavior rather than an explicit statement.
- Unverified: could not be traced to a primary source in the time available.
- Carry this ledger into the final Markdown output as a "Sources" or "Evidence" section so the reader can audit it.

### 4. Surface Uncertainty
- Do not smooth over conflicting sources — report the conflict and which source you weighted higher, and why.
- Flag anything time-sensitive (version-specific behavior, pricing, API limits) with the date you checked it.
- If a question can't be answered with available tools (paywalled docs, private APIs, no network access to a required host), say so plainly instead of guessing.

### 5. Capture Findings in Markdown
- Write the findings to a single Markdown file with a clear title, a short summary/answer up top, then supporting detail with citations, then the evidence ledger.
- Save it where the repo already keeps such notes; match the existing convention. If there is none, put it somewhere sensible under `docs/` (or the most relevant project folder) and say where you put it.
- Do not create a new Markdown file for research the user only wants as a chat answer — only write one when the user wants it captured for later reference or the investigation is substantial enough to be worth preserving.
