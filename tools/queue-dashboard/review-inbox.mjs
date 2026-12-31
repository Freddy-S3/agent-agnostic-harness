// Interpret a narrow, opt-in section of a PR body. Keep raw provider text out of snapshots.
function metadata(body = "") {
  const lines = String(body || "").split(/\r?\n/);
  let inSection = false;
  let fence = null;
  const values = new Map();
  for (const line of lines) {
    const marker = /^ {0,3}(`{3,}|~{3,})(.*)$/.exec(line);
    if (marker) {
      if (!fence) fence = marker[1];
      else if (marker[1][0] === fence[0] && marker[1].length >= fence.length && !marker[2].trim()) fence = null;
      continue;
    }
    if (fence) continue;
    if (/^ {0,3}#{1,2}\s/.test(line)) {
      if (inSection) break;
      inSection = /^ {0,3}##\s+Review inbox\s*$/i.test(line);
      continue;
    }
    if (!inSection) continue;
    const match = /^(Feature|Decision|Stewarding):\s*(.*)$/.exec(line);
    if (!match) continue;
    // Duplicate fields are ambiguous and should never claim ownership or a decision.
    values.set(match[1], values.has(match[1]) ? null : match[2].trim());
  }

  const feature = /^([a-z0-9]+(?:-[a-z0-9]+)*)\s+\|\s+(.+)$/.exec(values.get("Feature") || "");
  return {
    featureKey: feature && feature[1].length <= 80 ? feature[1] : null,
    featureTitle: feature && feature[1].length <= 80 ? feature[2].slice(0, 120) : null,
    decision: values.get("Decision")?.slice(0, 300) || null,
    stewardingHead: values.get("Stewarding") || null,
  };
}

const failed = new Set(["FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STALE", "STARTUP_FAILURE"]);
const nonBlocking = new Set(["SKIPPED", "NEUTRAL"]);
const running = new Set(["IN_PROGRESS", "QUEUED", "PENDING", "WAITING", "REQUESTED", "EXPECTED"]);

function checkSummary(entries) {
  const counts = { passed: 0, failed: 0, running: 0, unknown: 0, neutralOrSkipped: 0 };
  const failures = [];
  for (const entry of Array.isArray(entries) ? entries : []) {
    const name = String(entry?.name || entry?.context || "Unnamed check").slice(0, 110);
    const value = entry?.conclusion || entry?.state || entry?.status;
    if (value === "SUCCESS") counts.passed += 1;
    else if (nonBlocking.has(value)) counts.neutralOrSkipped += 1;
    else if (failed.has(value)) {
      counts.failed += 1;
      failures.push(name);
    } else if (running.has(value)) counts.running += 1;
    else counts.unknown += 1;
  }
  return { ...counts, failures };
}

function prState(pr, checks, decision, stewarding) {
  if (pr.isDraft) return "draft";
  if (pr.mergeStateStatus === "DIRTY") return "blocked";
  if (checks.failed || pr.reviewDecision === "CHANGES_REQUESTED" || pr.mergeStateStatus === "BEHIND") {
    return stewarding ? "stewarding" : "blocked";
  }
  if (checks.running) return stewarding ? "stewarding" : "running";
  if (decision || pr.reviewDecision === "REVIEW_REQUIRED") return "decision";
  if (checks.passed && !checks.unknown && pr.mergeStateStatus === "CLEAN") return "ready";
  return "unknown";
}

export function normalizeReviewPr(repo, pr) {
  if (!Number.isSafeInteger(pr?.number) || pr.number < 1 || !/^[a-z0-9_.-]+$/i.test(repo)) return null;
  const { featureKey, featureTitle, decision, stewardingHead } = metadata(pr.body);
  const checks = checkSummary(pr.statusCheckRollup);
  const head = /^[0-9a-f]{40}$/i.test(pr.headRefOid || "") ? pr.headRefOid.toLowerCase() : null;
  return {
    repo,
    number: pr.number,
    title: String(pr.title || "Untitled pull request"),
    url: `https://github.com/Freddy-S3/${repo}/pull/${pr.number}`,
    head,
    featureKey,
    featureTitle,
    decision,
    checks,
    state: prState(pr, checks, decision, !!head && stewardingHead?.toLowerCase() === head),
  };
}

const order = ["decision", "ready", "blocked", "stewarding", "running", "draft", "unknown"];
const rank = (state) => order.includes(state) ? order.indexOf(state) : order.length;

export function groupReviewPrs(prs) {
  const groups = new Map();
  for (const pr of prs) {
    // Ungrouped legacy PRs stay discoverable without inferring feature relationships.
    const key = pr.featureKey ? `feature:${pr.featureKey}` : `pr:${pr.repo}:${pr.number}`;
    const group = groups.get(key) || { id: key, title: pr.featureTitle || pr.title, prs: [] };
    group.prs.push(pr);
    groups.set(key, group);
  }

  return [...groups.values()].map((group) => {
    const prs = [...group.prs].sort((a, b) =>
      rank(a.state) - rank(b.state) || a.repo.localeCompare(b.repo) || a.number - b.number);
    const next = prs.find((pr) => pr.decision) || prs.find((pr) => pr.state === "decision" || pr.state === "ready");
    return {
      ...group,
      prs,
      state: next?.decision ? "decision" : next?.state || prs[0].state,
      decision: next?.decision || (
        next?.state === "decision" ? "Review the pull request on GitHub." :
        next?.state === "ready" ? "Review the pull request and its checks on GitHub." : null
      ),
      decisionUrl: next?.url || null,
    };
  }).sort((a, b) => rank(a.state) - rank(b.state) || a.title.localeCompare(b.title) || a.id.localeCompare(b.id));
}
