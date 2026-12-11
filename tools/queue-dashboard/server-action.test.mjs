import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtemp, readFile, rm, unlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { writeEncryptedSnapshot } from "./action-contract.mjs";

async function request(handler, { method = "GET", url, headers = {}, body = "" }) {
  const req = {
    method,
    url,
    headers,
    async *[Symbol.asyncIterator]() {
      if (body) yield body;
    },
  };
  const response = {
    status: 200,
    headers: {},
    body: "",
    writeHead(status, responseHeaders = {}) {
      this.status = status;
      this.headers = responseHeaders;
      return this;
    },
    end(value = "") {
      this.body += value;
      return this;
    },
  };
  await handler(req, response);
  return { ...response, json: () => JSON.parse(response.body || "{}") };
}

test("authenticated actions are durable, forged actions are rejected, and offline reads are encrypted", async () => {
  const directory = await mkdtemp(join(tmpdir(), "queue-server-actions-"));
  const envNames = {
    queueDir: "QUEUE_DIR",
    token: "QUEUE_TOKEN",
    noListen: "QUEUE_DASHBOARD_NO_LISTEN",
    offline: "QUEUE_OFFLINE",
    snapshotKey: "QUEUE_SNAPSHOT_KEY",
    syncEnabled: "QUEUE_SYNC_ENABLED",
  };
  const previous = Object.fromEntries(Object.entries(envNames).map(([key, name]) => [key, process.env[name]]));
  const queue = `## Synthetic queue item\nStatus: blocked\nProject: harness\nRepo: C:/Users/example/Repo/harness\nSession: session-1\nRun: run-1\nBlocked reason: Choose a safe action.\nOptions:\n- Approve the item\nLog:\n- 2026-11-19: waiting for the owner.\n`;
  await writeFile(join(directory, "QUEUE-PC.md"), queue, "utf8");
  await writeFile(join(directory, "QUEUE-PHONE.md"), "", "utf8");
  process.env.QUEUE_DIR = directory;
  process.env.QUEUE_TOKEN = "synthetic-token";
  process.env.QUEUE_DASHBOARD_NO_LISTEN = "1";
  process.env.QUEUE_SYNC_ENABLED = "1";
  delete process.env.QUEUE_OFFLINE;
  try {
    const { handler, initializeDashboardForTests } = await import(`./server.mjs?test=${Date.now()}`);
    await initializeDashboardForTests();
    const unauthenticated = await request(handler, { url: "/api/queue" });
    assert.equal(unauthenticated.status, 401);
    const unauthenticatedAction = await request(handler, {
      method: "POST", url: "/api/action", body: "{}",
    });
    assert.equal(unauthenticatedAction.status, 401);

    const context = {
        target: { file: "QUEUE-PC.md", title: "Synthetic queue item" },
        owner: { project: "harness", repository: "C:/Users/example/Repo/harness" },
        sessionRef: { sessionId: "session-1", runId: "run-1" },
        requirements: { localFiles: false, localCredentials: false, freshestSync: false, requiredTools: [] },
    };
    const post = (body) => request(handler, {
      method: "POST", url: "/api/action",
      headers: { "content-type": "application/json", cookie: "qd=synthetic-token" },
      body: JSON.stringify(body),
    });

    const forged = await post({
        actionId: "forged-action",
        kind: "approve",
        ...context,
        owner: { project: "harness", repository: "C:/Users/other/repo" },
        payload: { note: "forged owner" },
    });
    assert.equal(forged.status, 403);

    const forbidden = await post({
        actionId: "forbidden-action",
        kind: "deploy",
        ...context,
        payload: { command: "publish" },
    });
    assert.equal(forbidden.status, 403);

    const body = {
        actionId: "synthetic-action",
        kind: "approve",
        ...context,
        payload: { note: "Approved from synthetic data" },
    };
    const first = await post(body);
    const firstJson = first.json();
    assert.equal(first.status, 200);
    assert.equal(firstJson.applied, true);
    assert.equal(firstJson.status, "deferred");
    const second = await post(body);
    const secondJson = second.json();
    assert.equal(second.status, 200);
    assert.equal(secondJson.duplicate, true);
    const updated = await readFile(join(directory, "QUEUE-PC.md"), "utf8");
    assert.equal((updated.match(/\[action:synthetic-action\]/g) || []).length, 2);
    const sync = await request(handler, { url: "/api/sync", headers: { authorization: "Bearer synthetic-token" } });
    assert.equal(sync.json().files["QUEUE-PC.md"].content, updated);
    const audit = await readFile(join(directory, ".queue-action-audit.jsonl"), "utf8");
    assert.match(audit, /"event":"duplicate"/);

    const key = Buffer.alloc(32, 9).toString("base64url");
    const snapshot = {
        groups: [{ file: "QUEUE-PHONE.md", gate: "On your phone", hint: "browser", items: [{ title: "Offline item" }], mtime: 1, error: null }],
        study: { sections: [], total: 0, done: 0, error: null },
        jobs: { sections: [], total: 0, error: null },
        prs: [], triage: [], answerLedger: "ANSWERS.jsonl", archiveRecentDays: 7,
        readAt: 123, queueDir: "hidden-local-path", control: { actions: [] }, offline: false,
    };
    await writeEncryptedSnapshot(join(directory, ".queue-snapshot.enc"), snapshot, key);
    await unlink(join(directory, "QUEUE-PC.md"));
    await unlink(join(directory, "QUEUE-PHONE.md"));
    process.env.QUEUE_OFFLINE = "1";
    process.env.QUEUE_SNAPSHOT_KEY = key;
    const offlineResponse = await request(handler, {
      url: "/api/queue", headers: { cookie: "qd=synthetic-token" },
    });
    const offlineBody = offlineResponse.json();
    assert.equal(offlineResponse.status, 200);
    assert.equal(offlineBody.offline, true);
    assert.equal(offlineBody.groups[0].items[0].title, "Offline item");
  } finally {
    for (const [key, value] of Object.entries(previous)) {
      const name = envNames[key];
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
    await rm(directory, { recursive: true, force: true });
  }
});

test("queue sync enforces bearer credentials and compare-and-swap across durable UTF-8 files", async () => {
  const directory = await mkdtemp(join(tmpdir(), "queue-server-sync-"));
  const env = { QUEUE_DIR: directory, QUEUE_TOKEN: "sync-test-token", QUEUE_DASHBOARD_NO_LISTEN: "1", QUEUE_SYNC_ENABLED: "1" };
  const previous = Object.fromEntries(Object.keys(env).map((key) => [key, process.env[key]]));
  Object.assign(process.env, env);
  try {
    const { handler, initializeDashboardForTests } = await import(`./server.mjs?sync=${Date.now()}`);
    await initializeDashboardForTests();
    const auth = { authorization: "Bearer sync-test-token" };
    const read = () => request(handler, { url: "/api/sync", headers: auth });
    const put = (file, body, headers) => request(handler, {
      method: "PUT", url: `/api/sync/${file}`, headers: { ...auth, ...headers }, body,
    });
    const create = { "if-none-match": "*" };
    const match = (revision) => ({ "if-match": `"${revision}"` });
    const digest = (body) => createHash("sha256").update(body).digest("hex");
    assert.equal((await request(handler, { url: "/api/sync" })).status, 401);
    assert.equal((await request(handler, { url: "/api/sync", headers: { cookie: "qd=sync-test-token" } })).status, 401);
    assert.equal((await request(handler, { url: "/api/queue", headers: auth })).status, 401);
    assert.deepEqual((await read()).json().files, {
      "QUEUE-PC.md": null, "QUEUE-PHONE.md": null, "ANSWERS.jsonl": null, "JOBS.md": null, "STUDY.md": null,
    });
    assert.equal((await put("QUEUE-PC.md", "unconditional", {})).status, 428);
    assert.equal((await put("QUEUE-PC.md", "ambiguous", { ...match("0".repeat(64)), ...create })).status, 400);
    assert.equal((await put("QUEUE-PC.md", Buffer.from([0xff]), create)).status, 400);
    assert.equal((await put("QUEUE-PC.md", Buffer.alloc(4 * 1024 * 1024 + 1), create)).status, 413);
    assert.equal((await put("%2e%2e/.dashboard-token", "path traversal", create)).status, 404);

    const initial = "\uFEFF# Queue\r\n\r\n## Synthetic résumé 📋\r\nStatus: blocked\r\n";
    const seeded = await put("QUEUE-PC.md", initial, create);
    assert.equal(seeded.status, 201);
    assert.equal(seeded.headers.etag, `"${digest(initial)}"`);
    assert.equal((await put("QUEUE-PC.md", "overwritten seed", create)).status, 412);
    assert.deepEqual((await read()).json().files["QUEUE-PC.md"], { sha256: digest(initial), content: initial });
    assert.deepEqual(await readFile(join(directory, "QUEUE-PC.md")), Buffer.from(initial));
    assert.equal((await put("ANSWERS.jsonl", "", create)).status, 201);
    assert.equal((await read()).json().files["ANSWERS.jsonl"].content, "");

    const updates = [initial + "first decision\r\n", initial + "second decision\r\n"];
    const writes = await Promise.all(updates.map((content) => put("QUEUE-PC.md", content, match(digest(initial)))));
    assert.deepEqual(writes.map(({ status }) => status).sort(), [200, 412]);
    const winner = updates[writes.findIndex(({ status }) => status === 200)];
    const live = await read();
    assert.equal(live.headers["cache-control"], "no-store");
    assert.deepEqual(live.json().files["QUEUE-PC.md"], { sha256: digest(winner), content: winner });
    assert.equal(writes.find(({ status }) => status === 412).json().sha256, digest(winner));
    assert.deepEqual(await readFile(join(directory, "QUEUE-PC.md")), Buffer.from(winner));

    const jobs = "## Discoveries - tiered by rule, review before applying\n\n### Sample role\nCompany: Sample company\nTier: S\nStatus: new\n";
    const study = "## Track\r\n\r\n- [ ] Sample reading\r\n";
    assert.equal((await put("JOBS.md", jobs, {})).status, 428);
    assert.equal((await put("JOBS.md", jobs, create)).status, 201);
    assert.equal((await put("STUDY.md", study, create)).status, 201);
    assert.equal((await put("JOBS.md", jobs, create)).status, 412);
    assert.equal((await put("STUDY.md", study, create)).status, 412);

    const cookie = { cookie: "qd=sync-test-token" };
    const snapshot = (await request(handler, { url: "/api/queue", headers: cookie })).json();
    assert.equal(snapshot.jobs.total, 1);
    assert.deepEqual(snapshot.jobs.sections.map(({ title }) => title), ["Tier S - apply this week"]);
    assert.equal(snapshot.jobs.sections[0].jobs[0].title, "Sample role");
    assert.equal(snapshot.jobs.revision, digest(jobs));
    assert.equal(snapshot.study.sections[0].tasks[0].text, "Sample reading");
    assert.equal(snapshot.study.revision, digest(study));
    const post = (url, body) => request(handler, { method: "POST", url, headers: cookie, body: JSON.stringify(body) });
    const jobEdit = { title: "Sample role", status: "applied", revision: snapshot.jobs.revision };
    const studyEdit = { index: 0, done: true, text: "Sample reading", revision: snapshot.study.revision };
    assert.equal((await post("/api/job-status", jobEdit)).status, 200);
    assert.equal((await post("/api/study", studyEdit)).status, 200);
    assert.equal((await post("/api/job-status", { ...jobEdit, status: "pass" })).status, 409);
    assert.equal((await post("/api/study", { ...studyEdit, done: false })).status, 409);
    assert.equal((await put("JOBS.md", jobs, match(digest(jobs)))).status, 412);
    assert.equal((await put("STUDY.md", study, match(digest(study)))).status, 412);
    const boards = (await read()).json().files;
    assert.equal(boards["JOBS.md"].content, jobs.replace("Status: new", "Status: applied"));
    assert.equal(boards["STUDY.md"].content, study.replace("[ ]", "[x]"));
  } finally {
    for (const [key, value] of Object.entries(previous)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
    await rm(directory, { recursive: true, force: true });
  }
});
