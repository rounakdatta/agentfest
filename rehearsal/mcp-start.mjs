// Starts one tool server exactly as its .mcp.json says, and counts its tools.   node mcp-start.mjs <dir> <name>
import { spawn } from "node:child_process"; import { readFileSync } from "node:fs";
const [dir, name] = process.argv.slice(2), s = JSON.parse(readFileSync(`${dir}/.mcp.json`)).mcpServers[name], t0 = Date.now();
const p = spawn(s.command, s.args ?? [], { cwd: dir, env: { ...process.env, ...s.env }, stdio: ["pipe", "pipe", "pipe"] });
let out = "", err = ""; const send = (o) => p.stdin.write(JSON.stringify({ jsonrpc: "2.0", ...o }) + "\n"), took = () => ((Date.now() - t0) / 1000).toFixed(0) + " s";
const end = (text) => { console.log(`${name}: ${text}`); p.kill(); process.exit(); };
p.on("error", (e) => end(String(e))); p.on("exit", (c) => end(`exited with ${c} after ${took()}: ${err.slice(-300)}`)); p.stderr.on("data", (d) => (err += d)); p.stdin.on("error", () => {});
p.stdout.on("data", (d) => { out += d; for (let i; (i = out.indexOf("\n")) >= 0; out = out.slice(i + 1)) { let m; try { m = JSON.parse(out.slice(0, i)); } catch { continue; }
  if (m.id === 1) { console.log(`${name}: up after ${took()} ${JSON.stringify(m.result?.serverInfo ?? m.error)}`); send({ method: "notifications/initialized" }); send({ id: 2, method: "tools/list" }); }
  if (m.id === 2) end(`${m.result?.tools?.length} tools`); } });
send({ id: 1, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "rehearsal", version: "1" } } });
setTimeout(() => end(`NO ANSWER after ${took()}: ${err.slice(-300)}`), 90000);
