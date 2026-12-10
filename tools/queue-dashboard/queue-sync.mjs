import { createHash, randomUUID } from "node:crypto";
import { open, rm } from "node:fs/promises";
import { join } from "node:path";

const PREFIX = "/api/sync";
const MAX_BYTES = 4 * 1024 * 1024;
const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });

export function queueFileHash(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}

function httpError(status, message) {
  return Object.assign(new Error(message), { status });
}

function sendJson(res, status, payload, headers = {}) {
  res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store", ...headers });
  res.end(JSON.stringify(payload));
}

function decode(bytes) {
  try {
    return decoder.decode(bytes);
  } catch {
    throw httpError(400, "queue files must be valid UTF-8");
  }
}

function checkSize(size) {
  if (size > MAX_BYTES) throw httpError(413, "queue files are limited to 4 MiB");
}

async function readQueueFile(path) {
  let file;
  try {
    file = await open(path, "r");
  } catch (err) {
    if (err.code === "ENOENT") return null;
    throw err;
  }
  try {
    const stat = await file.stat();
    if (!stat.isFile()) throw httpError(409, "queue source must be a regular file");
    checkSize(stat.size);
    const bytes = await file.readFile();
    checkSize(bytes.length);
    return { sha256: queueFileHash(bytes), content: decode(bytes) };
  } finally {
    await file.close();
  }
}

async function readUpload(req) {
  checkSize(Number(req.headers["content-length"]));
  const chunks = [];
  let size = 0;
  // Keep the connection usable for the 413 response when an upload is chunked.
  const stream = req.iterator?.({ destroyOnReturn: false }) ?? req;
  for await (const chunk of stream) {
    const bytes = Buffer.from(chunk);
    size += bytes.length;
    checkSize(size);
    chunks.push(bytes);
  }
  const bytes = Buffer.concat(chunks, size);
  decode(bytes);
  return bytes;
}

function expectedRevision(headers) {
  const match = headers["if-match"];
  const absent = headers["if-none-match"];
  if (match === undefined && absent === undefined) {
    throw httpError(428, "send If-Match with the last known SHA-256, or If-None-Match: * to create a file");
  }
  if (match === undefined && absent === "*") return null;
  if (absent === undefined && /^"[a-f0-9]{64}"$/.test(match)) return match.slice(1, -1);
  throw httpError(400, "invalid queue file precondition");
}

async function replaceQueueFile(directory, path, bytes, atomicRename) {
  const temporary = `${path}.sync-${randomUUID()}`;
  try {
    const file = await open(temporary, "wx", 0o600);
    try {
      await file.writeFile(bytes);
      await file.sync();
    } finally {
      await file.close();
    }
    await atomicRename(temporary, path);
    if (process.platform !== "win32") {
      const folder = await open(directory, "r");
      try {
        await folder.sync();
      } finally {
        await folder.close();
      }
    }
  } finally {
    await rm(temporary, { force: true });
  }
}

export function createQueueSync({ directory, files, atomicRename }) {
  const pending = new Map();

  async function withWriteLock(file, work) {
    const previous = pending.get(file) ?? Promise.resolve();
    const write = previous.then(work, work);
    pending.set(file, write);
    try {
      return await write;
    } finally {
      if (pending.get(file) === write) pending.delete(file);
    }
  }

  async function serve(req, res, authorized) {
    if (!authorized) {
      return sendJson(res, 401, { error: "queue bearer token required" }, { "www-authenticate": "Bearer" });
    }
    if (req.method === "GET" && req.url === PREFIX) {
      const entries = await Promise.all(files.map(async (file) => [file, await readQueueFile(join(directory, file))]));
      return sendJson(res, 200, { files: Object.fromEntries(entries) });
    }
    const file = req.url.slice(PREFIX.length + 1);
    if (req.method !== "PUT" || !files.includes(file)) {
      return sendJson(res, 404, { error: "queue sync route not found" });
    }

    const expected = expectedRevision(req.headers);
    const bytes = await readUpload(req);
    const sha256 = queueFileHash(bytes);
    const path = join(directory, file);
    const result = await withWriteLock(file, async () => {
      const current = await readQueueFile(path);
      if ((current?.sha256 ?? null) !== expected) return { status: 412, sha256: current?.sha256 ?? null };
      if (current?.sha256 !== sha256) await replaceQueueFile(directory, path, bytes, atomicRename);
      return { status: current ? 200 : 201, sha256 };
    });
    const etag = result.sha256 ? { etag: `"${result.sha256}"` } : {};
    const payload = result.status === 412 ? { error: "queue file changed", sha256: result.sha256 } : { sha256 };
    return sendJson(res, result.status, payload, etag);
  }

  return { serve, withWriteLock };
}
