// The http side: security headers on every response, files only from inside WEB_ROOT, and the
// per-address limit keyed on an address the client can't make up.
import { spawn } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { WebSocket } from "ws";

const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
let failed = 0;
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) failed++; };

// A web root with a sibling whose name starts the same (web2), which must stay out of reach.
const tmp = mkdtempSync(join(tmpdir(), "impz-http-"));
mkdirSync(join(tmp, "web"));
mkdirSync(join(tmp, "web2"));
writeFileSync(join(tmp, "web", "index.html"), "<!doctype html><title>impz</title>");
writeFileSync(join(tmp, "web2", "secret.txt"), "secret");

async function start(port, env) {
  const base = { ...process.env };
  delete base.RENDER;
  delete base.IP_HEADER;
  const server = spawn(process.execPath, ["server.mjs"], {
    env: { ...base, PORT: String(port), WEB_ROOT: join(tmp, "web"), MAX_PER_IP: "1", ...env },
    stdio: ["ignore", "pipe", "inherit"],
  });
  let out = "";
  server.stdout.on("data", (d) => { out += d; });
  await new Promise((ok) => server.stdout.on("data", (d) => String(d).includes("Club Impz beta") && ok()));
  return { server, log: () => out };
}

// Opens a connection with these headers; resolves to the close code if it is closed within 400 ms, else 0.
function connect(port, headers) {
  const ws = new WebSocket(`ws://localhost:${port}/ws`, { headers });
  return new Promise((ok) => {
    ws.on("close", (code) => ok({ ws, code }));
    ws.on("open", () => setTimeout(() => ok({ ws, code: 0 }), 400));
  });
}

// --- no proxy (local runs, and anywhere IP_HEADER isn't set) ---
const A = 18096;
const a = await start(A, {});

const home = await fetch(`http://localhost:${A}/`);
const csp = home.headers.get("content-security-policy") || "";
check(home.status === 200, `index served (${home.status})`);
check(csp.includes("frame-ancestors 'self' https://impz.club https://www.impz.club"), `frame-ancestors (${csp})`);
check(csp.includes("object-src 'none'") && csp.includes("base-uri 'self'"), "object-src and base-uri locked");
check(home.headers.get("x-content-type-options") === "nosniff", "nosniff");
check(home.headers.get("referrer-policy") === "strict-origin-when-cross-origin", "referrer policy");

const health = await fetch(`http://localhost:${A}/healthz`);
check(health.headers.get("x-content-type-options") === "nosniff", "headers on /healthz too");

const sibling = await fetch(`http://localhost:${A}/..%2fweb2%2fsecret.txt`);
const siblingText = await sibling.text();
check(sibling.status === 404 && !siblingText.includes("secret"), `sibling folder web2 not served (${sibling.status})`);
const outside = await fetch(`http://localhost:${A}/..%2f..%2f..%2fetc%2fpasswd`);
check(outside.status === 404, `outside the root not served (${outside.status})`);
const broken = await fetch(`http://localhost:${A}/%E0%A4%A`);
check(broken.status === 400, `broken %-escape is a 400, not a 502 (${broken.status})`);
const nul = await fetch(`http://localhost:${A}/index.html%00.png`);
check(nul.status === 400, `NUL in the path is a 400 (${nul.status})`);

// X-Forwarded-For isn't trusted without a proxy: two "different" addresses are one socket address.
const a1 = await connect(A, { "X-Forwarded-For": "203.0.113.1" });
const a2 = await connect(A, { "X-Forwarded-For": "203.0.113.2" });
check(a1.code === 0 && a2.code === 1008, `made-up X-Forwarded-For can't dodge the per-address limit (${a1.code}, ${a2.code})`);
check(a.log().includes("client address from: socket"), "logs the source: socket");
for (const c of [a1, a2]) c.ws.terminate();
a.server.kill();

// --- behind Cloudflare (Render): CF-Connecting-IP decides, X-Forwarded-For is ignored ---
const B = 18097;
const b = await start(B, { IP_HEADER: "cf-connecting-ip" });
const b1 = await connect(B, { "CF-Connecting-IP": "203.0.113.1" });
const b2 = await connect(B, { "CF-Connecting-IP": "203.0.113.2" });
check(b1.code === 0 && b2.code === 0, `two real addresses both get in (${b1.code}, ${b2.code})`);
const b3 = await connect(B, { "CF-Connecting-IP": "203.0.113.1", "X-Forwarded-For": "198.51.100.9" });
check(b3.code === 1008, `same CF-Connecting-IP with a made-up X-Forwarded-For is still the same address (${b3.code})`);
const b4 = await connect(B, { "X-Forwarded-For": "198.51.100.7" });
check(b4.code === 0, `without the header, X-Forwarded-For is the fallback (${b4.code})`);
const log = b.log();
check(log.includes("client address from: cf-connecting-ip") && log.includes("client address from: x-forwarded-for (no cf-connecting-ip)"), "logs each source once");
check(!log.includes("203.0.113") && !log.includes("198.51.100"), "addresses themselves are never logged");
for (const c of [b1, b2, b3, b4]) c.ws.terminate();
b.server.kill();

await wait(100);
rmSync(tmp, { recursive: true, force: true });
console.log(failed ? `${failed} FAILED` : "all ok");
process.exit(failed ? 1 : 0);
