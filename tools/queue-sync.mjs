#!/usr/bin/env node

import { createHash, randomUUID } from "node:crypto";
import { mkdir, readFile, rename, rmdir, unlink, writeFile } from "node:fs/promises";
import { homedir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

const queueNames = ["QUEUE-PC.md", "QUEUE-PHONE.md", "ANSWERS.jsonl"];
const optionalNames = ["JOBS.md", "STUDY.md"];
const absent = "absent";
const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");
const utf8 = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

async function readOptional(path) {
  try {
    return await readFile(path);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
    return null;
  }
}

async function withLock(path, action) {
  try {
    await mkdir(path, { mode: 0o700 });
  } catch (error) {
    if (error.code !== "EEXIST") throw error;
    throw new Error(`Queue lock is held at ${path}. Retry after the current writer finishes.`);
  }
  try {
    return await action();
  } finally {
    await rmdir(path);
  }
}

async function replaceFile(path, bytes) {
  const temp = join(dirname(path), `.${basename(path)}.${randomUUID()}.tmp`);
  try {
    await writeFile(temp, bytes, { mode: 0o600, flag: "wx" });
    await rename(temp, path);
  } finally {
    await unlink(temp).catch((error) => {
      if (error.code !== "ENOENT") throw error;
    });
  }
}

async function readLocal(dir, name) {
  const bytes = await readOptional(join(dir, name));
  if (bytes === null) return { revision: absent };
  return { revision: sha256(bytes), bytes };
}

async function findQueueDir(explicit, mode) {
  if (explicit || process.env.CLAUDE_HARNESS_QUEUE_DIR) {
    return resolve(explicit || process.env.CLAUDE_HARNESS_QUEUE_DIR);
  }
  const candidates = [
    join(homedir(), ".claude-harness", "queue"),
    fileURLToPath(new URL("../queue/", import.meta.url)),
  ];
  for (const path of candidates) {
    const files = await Promise.all(queueNames.slice(0, 2).map((name) => readOptional(join(path, name))));
    if (files.some((bytes) => bytes !== null)) return path;
  }
  if (mode === "sync") return candidates[0];
  throw new Error("No local queue files found. Pass --queue-dir to select where to seed or download the queue.");
}

function getApiUrl() {
  const url = new URL(process.env.QUEUE_SYNC_URL || "https://queue.alazyengineer.com");
  const loopback = ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname);
  if ((url.protocol !== "https:" && !(loopback && url.protocol === "http:")) ||
      url.username || url.password || url.search || url.hash || url.pathname !== "/") {
    throw new Error("QUEUE_SYNC_URL must be an HTTPS origin, or an HTTP loopback origin for testing.");
  }
  return `${url.origin}/api/sync`;
}

async function getToken() {
  const path = process.env.QUEUE_SYNC_TOKEN_FILE;
  const token = (process.env.QUEUE_SYNC_TOKEN || (path ? await readFile(path, "utf8") : "")).trim();
  if (!token || !/^[\x21-\x7e]+$/.test(token)) {
    throw new Error("Set QUEUE_SYNC_TOKEN or QUEUE_SYNC_TOKEN_FILE to the queue unlock token.");
  }
  return token;
}

function relayClient(url, token) {
  async function request(path = "", options = {}) {
    const response = await fetch(url + path, {
      ...options,
      headers: { ...options.headers, Authorization: `Bearer ${token}` },
      redirect: "error",
      signal: AbortSignal.timeout(20_000),
    });
    if (!response.ok) {
      const hint = response.status === 412 ? " The website changed during sync. Rerun sync to compare revisions." : "";
      throw new Error(`Queue relay returned HTTP ${response.status}.${hint}`);
    }
    return response;
  }
  return {
    async files() {
      const { files } = await (await request()).json();
      const names = [...queueNames, ...optionalNames.filter((name) => Object.hasOwn(files ?? {}, name))];
      return Object.fromEntries(names.map((name) => {
        const entry = files?.[name];
        if (entry === null) return [name, { revision: absent }];
        if (typeof entry?.content !== "string" || typeof entry.sha256 !== "string") {
          throw new Error(`Queue relay did not return a revision for ${name}.`);
        }
        const bytes = Buffer.from(entry.content, "utf8");
        if (sha256(bytes) !== entry.sha256) {
          throw new Error(`Queue relay content does not match the revision for ${name}.`);
        }
        return [name, { revision: entry.sha256, bytes }];
      }));
    },
    async put(name, local, remote) {
      utf8.decode(local.bytes);
      const guard = remote.revision === absent ? { "If-None-Match": "*" } :
        { "If-Match": `"${remote.revision}"` };
      const response = await request(`/${name}`, {
        method: "PUT",
        headers: { "Content-Type": "text/plain; charset=utf-8", ...guard },
        body: local.bytes,
      });
      if (response.headers.get("etag") !== `"${local.revision}"`) {
        throw new Error(`Queue relay did not confirm the committed revision for ${name}.`);
      }
    },
  };
}

function actionFor(local, remote, baseline, mode) {
  if (local.revision === remote.revision) return "match";
  if (mode === "seed") {
    return remote.revision === absent && local.revision !== absent ? "push" : "conflict";
  }
  if (local.revision === absent && baseline === undefined) return "pull";
  if (local.revision === baseline && remote.revision !== absent) return "pull";
  if (remote.revision === baseline && local.revision !== absent) return "push";
  return "conflict";
}

async function synchronize(dir, mode, relay, selection) {
  const statePath = join(dir, ".queue-sync-state.json");
  const stored = await readOptional(statePath);
  const revisions = stored ? JSON.parse(utf8.decode(stored)) : {};
  const remote = await relay.files();
  const names = selection ?? Object.keys(remote);
  const unsupported = names.filter((name) => !Object.hasOwn(remote, name));
  if (unsupported.length) {
    throw new Error(`Queue relay does not support syncing ${unsupported.join(", ")}.`);
  }
  const local = Object.fromEntries(await Promise.all(names.map(async (name) => [name, await readLocal(dir, name)])));
  const missing = (selection ?? queueNames.slice(0, 2)).filter((name) => local[name].revision === absent);
  if (mode === "seed" && missing.length) {
    throw new Error(`Seed requires the real local files: ${missing.join(", ")}.`);
  }
  const plans = names.map((name) => ({ name, action: actionFor(local[name], remote[name], revisions[name], mode) }));
  if (mode === "status") {
    for (const { name, action } of plans) console.log(`${name}: ${action}`);
    return;
  }
  const conflicts = plans.filter(({ action }) => action === "conflict");
  if (conflicts.length) {
    throw new Error(`Queue versions differ without a safe merge for ${conflicts.map(({ name }) => name).join(", ")}. Compare and reconcile both copies before retrying.`);
  }
  for (const { name, action } of plans) {
    const path = join(dir, name);
    if (action === "pull") {
      await withLock(`${path}.sync-lock`, async () => {
        if ((await readLocal(dir, name)).revision !== local[name].revision) {
          throw new Error(`${name} changed locally during sync. Retry sync.`);
        }
        await replaceFile(path, remote[name].bytes);
      });
    }
    if (action === "push") {
      if ((await readLocal(dir, name)).revision !== local[name].revision) {
        throw new Error(`${name} changed locally during sync. Retry sync.`);
      }
      await relay.put(name, local[name], remote[name]);
    }
    // Keep a checkpoint after each successful operation. A retry can distinguish
    // a later edit from an already committed file if a different file fails.
    revisions[name] = action === "pull" ? remote[name].revision : local[name].revision;
    await replaceFile(statePath, Buffer.from(`${JSON.stringify(revisions, null, 2)}\n`));
  }

  const readback = await relay.files();
  for (const name of names) {
    if (readback[name]?.revision !== revisions[name] || (await readLocal(dir, name)).revision !== revisions[name]) {
      throw new Error(`${name} changed before verification. Retry sync to compare the latest revisions.`);
    }
    console.log(`${name}: verified${revisions[name] === absent ? " (absent on both)" : ""}`);
  }
}

async function main() {
  const { values, positionals } = parseArgs({
    options: { "queue-dir": { type: "string" }, file: { type: "string", multiple: true } },
    allowPositionals: true,
  });
  if (positionals.length !== 1 || !["seed", "sync", "status"].includes(positionals[0])) {
    throw new Error("Usage: node tools/queue-sync.mjs <seed|sync|status> [--queue-dir <path>] [--file <name>]...");
  }
  const mode = positionals[0];
  const selection = values.file && [...new Set(values.file)];
  for (const name of selection ?? []) {
    if (!queueNames.includes(name) && !optionalNames.includes(name)) throw new Error(`Unsupported queue file: ${name}.`);
  }
  const relay = relayClient(getApiUrl(), await getToken());
  const dir = await findQueueDir(values["queue-dir"], mode);
  if (mode === "sync") await mkdir(dir, { recursive: true, mode: 0o700 });
  await withLock(join(dir, ".queue-sync.lock"), () => synchronize(dir, mode, relay, selection));
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
