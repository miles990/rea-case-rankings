// Runs Claude Code headless with no tools and a single turn, so text scraped from
// the web can only influence the JSON it returns, never run commands or reach the
// network. In GitHub Actions the CLI reads CLAUDE_CODE_OAUTH_TOKEN from the env.
//
// --safe-mode (when the installed CLI has it) leaves out the machine's own
// CLAUDE.md, skills, plugins, hooks and MCP servers: on a personal machine those
// made every call ~130k tokens and could break a headless run. Sign-in still works.
//
// With --output-format json the CLI reports failures such as "Not logged in" in
// the JSON on stdout and leaves stderr empty, so errors here are read from stdout.
import "./retire-windows.mjs"; // must stay first: stops the retired Windows schedule
import { execFileSync, execFile } from "node:child_process";

const TIMEOUT = 300000;
let safeMode;
let probe; // { ok, reason } after the first claudeAvailable() in this process

function args() {
  if (safeMode === undefined) {
    try { safeMode = execFileSync("claude", ["--help"], { encoding: "utf8", timeout: 30000 }).includes("--safe-mode"); }
    catch { safeMode = false; }
  }
  const a = ["-p", "--output-format", "json", "--max-turns", "1", "--tools", "", "--no-session-persistence"];
  if (safeMode) a.push("--safe-mode");
  if (process.env.CLAUDE_MODEL) a.push("--model", process.env.CLAUDE_MODEL);
  return a;
}

// The reason a call failed, in the CLI's own words when it gave any.
function reasonOf(err, stdout, stderr) {
  let r;
  try { r = JSON.parse(stdout); } catch {}
  if (r && (r.is_error || err)) {
    const status = r.api_error_status ? ` (HTTP ${r.api_error_status})` : "";
    return `claude: ${String(r.result || r.subtype || r.terminal_reason || "error").trim()}${status}`;
  }
  if (err) {
    if (err.code === "ENOENT") return "claude: CLI not found on PATH";
    if (err.killed || err.signal) return `claude: timed out or killed (${err.signal || "timeout"})`;
    const tail = String(stderr || stdout || "").trim().split("\n").slice(-3).join(" ").slice(0, 300);
    return `claude: exit ${err.code ?? "?"}${tail ? ": " + tail : ""}`;
  }
  return null;
}

function parseReply(stdout) {
  return firstJSON(JSON.parse(stdout).result || "");
}

// One real (tiny) call per process: a CLI that is installed but signed out, out of
// quota or misconfigured counts as unavailable, and claudeProblem() says why.
export function claudeAvailable() {
  if (process.env.SKIP_CLAUDE) return false;
  if (!probe) {
    try {
      const out = askClaudeJSON('Reply with exactly this JSON and nothing else: {"ok":true}', 60000);
      probe = out?.ok === true ? { ok: true } : { ok: false, reason: "claude: unexpected reply to the health check" };
    } catch (e) {
      probe = { ok: false, reason: e.message };
    }
    if (!probe.ok) console.error(`Claude unavailable: ${probe.reason}`);
  }
  return probe.ok;
}

export function claudeProblem() {
  return probe && !probe.ok ? probe.reason : null;
}

// The first complete JSON object in the reply. The model sometimes adds a note or
// a second object after the answer, which a first-"{"-to-last-"}" slice can't parse.
export function firstJSON(text) {
  const start = text.indexOf("{");
  if (start < 0) throw new Error("no JSON object in reply");
  let depth = 0, str = false, esc = false;
  for (let i = start; i < text.length; i++) {
    const c = text[i];
    if (str) { if (esc) esc = false; else if (c === "\\") esc = true; else if (c === '"') str = false; continue; }
    if (c === '"') str = true;
    else if (c === "{") depth++;
    else if (c === "}" && --depth === 0) return JSON.parse(text.slice(start, i + 1));
  }
  throw new Error("unterminated JSON object in reply");
}

export function askClaudeJSON(prompt, timeout = TIMEOUT) {
  let stdout = "";
  try {
    stdout = execFileSync("claude", args(), { input: prompt, encoding: "utf8", timeout, maxBuffer: 16 << 20, stdio: ["pipe", "pipe", "pipe"] });
  } catch (e) {
    throw new Error(reasonOf(e, e.stdout, e.stderr));
  }
  const bad = reasonOf(null, stdout);
  if (bad) throw new Error(bad);
  return parseReply(stdout);
}

export function askClaudeJSONAsync(prompt) {
  return new Promise((resolve, reject) => {
    const child = execFile("claude", args(), { encoding: "utf8", timeout: TIMEOUT, maxBuffer: 16 << 20 }, (err, stdout, stderr) => {
      const bad = reasonOf(err, stdout, stderr);
      if (bad) return reject(new Error(bad));
      try { resolve(parseReply(stdout)); } catch (e) { reject(e); }
    });
    child.stdin.end(prompt);
  });
}

// Model output is untrusted: keep plain strings only, trimmed to a sane length.
export function clean(value, max = 400) {
  return typeof value === "string" ? value.replace(/[\u0000-\u001f]/g, " ").trim().slice(0, max) : "";
}
