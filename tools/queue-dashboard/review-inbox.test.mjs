import assert from "node:assert/strict";
import { test } from "node:test";
import { groupReviewPrs, normalizeReviewPr } from "./review-inbox.mjs";

const head = "a".repeat(40);
const base = {
  number: 12,
  title: "Improve the experience",
  headRefOid: head,
  mergeStateStatus: "CLEAN",
  statusCheckRollup: [{ name: "Harness tests", status: "COMPLETED", conclusion: "SUCCESS" }],
};

test("groups feature PRs across repositories and leads with the explicit decision", () => {
  const feature = "## Review inbox\nFeature: new-flow | New flow";
  const ready = normalizeReviewPr("agent-agnostic-harness", { ...base, body: feature });
  const decision = normalizeReviewPr("Portfolio-Website", {
    ...base, isDraft: true, body: feature + "\nDecision: Choose the scope.\n## Notes\nDecision: Ignore this.",
  });
  const legacy = normalizeReviewPr("Portfolio-Website", { ...base, number: 13 });

  const groups = groupReviewPrs([ready, decision, legacy]);
  assert.equal(groups.length, 2);
  assert.equal(groups[0].title, "New flow");
  assert.equal(groups[0].state, "decision");
  assert.equal(groups[0].decision, "Choose the scope.");
  assert.equal(groups[0].decisionUrl, decision.url);
  assert.equal(groups[0].prs.length, 2);
  assert.equal(groups[1].state, "ready");
  assert.equal(groups[1].prs[0].number, 13);
});

test("head-bound stewardship never hides check failures or inherits onto a new head", () => {
  const pr = {
    ...base,
    body: "## Review inbox\nStewarding: " + head,
    statusCheckRollup: [
      { name: "Lint", conclusion: "FAILURE", status: "COMPLETED" },
      { context: "Build", state: "PENDING" },
      { context: "Lint adjunct", state: "SUCCESS" },
      { name: "Unknown" },
    ],
  };
  const active = normalizeReviewPr("agent-agnostic-harness", pr);
  assert.equal(active.state, "stewarding");
  assert.deepEqual(active.checks, { passed: 1, failed: 1, running: 1, unknown: 1, neutralOrSkipped: 0, failures: ["Lint"] });
  assert.equal(normalizeReviewPr("agent-agnostic-harness", { ...pr, headRefOid: "b".repeat(40) }).state, "blocked");
  assert.equal(normalizeReviewPr("agent-agnostic-harness", { ...pr, mergeStateStatus: "DIRTY" }).state, "blocked");
  assert.equal(normalizeReviewPr("agent-agnostic-harness", { ...base, statusCheckRollup: [] }).state, "unknown");
  assert.equal(normalizeReviewPr("agent-agnostic-harness", {
    ...base, statusCheckRollup: [{ name: "Lint", status: "IN_PROGRESS" }],
  }).state, "running");
  assert.equal(normalizeReviewPr("agent-agnostic-harness", { ...base, reviewDecision: "REVIEW_REQUIRED" }).state, "decision");
  const skipped = normalizeReviewPr("agent-agnostic-harness", {
    ...base, statusCheckRollup: [{ name: "Conditional build", conclusion: "SKIPPED" }],
  });
  assert.equal(skipped.state, "unknown");
  assert.equal(skipped.checks.passed, 0);
  assert.equal(skipped.checks.neutralOrSkipped, 1);
  const readyWithSkipped = normalizeReviewPr("agent-agnostic-harness", {
    ...base, statusCheckRollup: [...base.statusCheckRollup, { name: "Conditional build", conclusion: "SKIPPED" }],
  });
  assert.equal(readyWithSkipped.state, "ready");
  assert.equal(readyWithSkipped.checks.passed, 1);
  assert.equal(readyWithSkipped.checks.neutralOrSkipped, 1);
});

test("ignores code examples and duplicate fields, never propagates provider URL or body", () => {
  const pr = normalizeReviewPr("agent-agnostic-harness", {
    ...base, url: "javascript:alert(1)",
    body: [
      "```md", "## Review inbox", "Feature: example | Example", "```",
      "## Review inbox", "Decision: option 1", "Decision: option 2",
    ].join("\r\n"),
  });
  assert.equal(pr.featureKey, null);
  assert.equal(pr.decision, null);
  assert.equal(pr.url, "https://github.com/Freddy-S3/agent-agnostic-harness/pull/12");
  assert.ok(!Object.hasOwn(pr, "body"));
});
