import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { once } from "node:events";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import { promisify } from "node:util";

const run = promisify(execFile);
const cli = fileURLToPath(new URL("./queue-sync.mjs", import.meta.url));
const digest = (content) => createHash("sha256").update(content).digest("hex");

test("sync supports legacy manifests and can seed an individual board", async () => {
  const directory = await mkdtemp(join(tmpdir(), "queue-sync-selection-"));
  const queue = "## Existing queue item\nStatus: pending\n";
  const files = {
    "QUEUE-PC.md": { content: queue, sha256: digest(queue) },
    "QUEUE-PHONE.md": null,
    "ANSWERS.jsonl": null,
  };
  const writes = [];
  const server = createServer(async (req, res) => {
    if (req.headers.authorization !== "Bearer test-sync-token") return res.writeHead(401).end();
    if (req.url === "/api/sync" && req.method === "GET") return res.end(JSON.stringify({ files }));
    if (req.url !== "/api/sync/JOBS.md" || req.method !== "PUT") return res.writeHead(404).end();
    if (files["JOBS.md"] !== null || req.headers["if-none-match"] !== "*") return res.writeHead(412).end();
    const chunks = [];
    for await (const chunk of req) chunks.push(chunk);
    const content = Buffer.concat(chunks).toString("utf8");
    const sha256 = digest(content);
    files["JOBS.md"] = { content, sha256 };
    writes.push(req.url);
    res.writeHead(201, { etag: `"${sha256}"` }).end();
  });
  server.listen(0, "127.0.0.1");
  try {
    await once(server, "listening");
    const sync = (...args) => run(process.execPath, [cli, ...args, "--queue-dir", directory], {
      env: { ...process.env, QUEUE_SYNC_URL: `http://127.0.0.1:${server.address().port}`, QUEUE_SYNC_TOKEN: "test-sync-token" },
    });
    const jobs = "\uFEFF## Tier S - apply this week\r\n";
    await writeFile(join(directory, "JOBS.md"), jobs);
    const legacy = await sync("sync");
    assert.match(legacy.stdout, /^QUEUE-PC\.md: verified/m);
    assert.doesNotMatch(legacy.stdout, /JOBS\.md|STUDY\.md/);
    await assert.rejects(sync("seed", "--file", "JOBS.md"), { stderr: /does not support syncing JOBS\.md/ });

    files["JOBS.md"] = null;
    files["STUDY.md"] = null;
    const seed = await sync("seed", "--file", "JOBS.md");
    assert.equal(seed.stdout, "JOBS.md: verified\n");
    assert.deepEqual(writes, ["/api/sync/JOBS.md"]);
    assert.deepEqual(files["JOBS.md"], { content: jobs, sha256: digest(jobs) });
    assert.equal(await readFile(join(directory, "QUEUE-PC.md"), "utf8"), queue);
    const baseline = JSON.parse(await readFile(join(directory, ".queue-sync-state.json"), "utf8"));
    assert.equal(baseline["QUEUE-PC.md"], digest(queue));
    assert.equal(baseline["JOBS.md"], digest(jobs));
    assert.equal(Object.hasOwn(baseline, "STUDY.md"), false);

    await writeFile(join(directory, "JOBS.md"), `${jobs}\r\nLocal change`);
    await assert.rejects(sync("seed", "--file", "JOBS.md"), { stderr: /versions differ without a safe merge/ });
    assert.deepEqual(writes, ["/api/sync/JOBS.md"]);
  } finally {
    server.close();
    await rm(directory, { force: true, recursive: true });
  }
});
