// Server saving (saves.mjs, docs/server_saving.md): the budget rules, the Supabase REST store against a
// stand-in PostgREST, and a whole sign-in, save, refuse and reload run against a stand-in impz.club.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, rmSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { WebSocket } from "ws";
import { writeFileSync } from "node:fs";
import { BUDGETS, CLAIM_BUDGETS, FIRST_CRAFT_MAX, SETTLE_SECS, checkSave, restStore, settle } from "../saves.mjs";

let failed = 0;
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) failed++; };
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
const cap = (kind) => BUDGETS[kind].rate * BUDGETS[kind].hours * 3600;
const prices = { coal_ore: 2, diamond: 20 };
const save = ({ coins = 0, coal = 0, xp = 0, pxp = 0, crafts = [] } = {}) => ({
  version: 1,
  inventory: { coins, items: coal ? { coal_ore: coal } : {} },
  progress: { skill_xp: { mining: xp, lumbering: 0 }, player_xp: pxp, lifetime_player_xp: pxp, first_crafts: crafts },
});

// --- the rules ------------------------------------------------------------------------------------
const T = 1_800_000_000;
let r = checkSave(null, save({ coins: 500, xp: 1000 }), T, prices);
check(r.ok && r.meta.claimed?.worth === 500, "a first save brings the device's progress (claim recorded)");
check(r.ok && r.meta.budget.worth === cap("worth"), "after the claim the budgets start full, not at the claim allowance");
const claimTooBig = save({ coins: cap("worth") * CLAIM_BUDGETS + 10 });
check(checkSave(null, claimTooBig, T, prices).why === "too_fast_worth", "a claim above the allowance is refused");
let rec = { rev: 1, data: save({ coins: 500, xp: 1000 }), meta: r.meta };
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5, xp: 1000 }), T + 1, prices);
check(r.ok, "a gain within the full budget is accepted");
rec = { rev: 2, data: save({ coins: 500 + cap("worth") - 5, xp: 1000 }), meta: r.meta };
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5 + 1000, xp: 1000 }), T + 2, prices);
check(r.why === "too_fast_worth", "with the budget spent, another big gain is refused");
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5 + 1000, xp: 1000 }), T + 2 + 300, prices);
check(r.ok, "five minutes later the budget has refilled enough");
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5 - 200, coal: 100, xp: 1000 }), T + 3, prices);
check(r.ok, "selling or buying moves worth between coins and items: no gain");
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5, xp: 1000 + cap("skill_xp") + 10 }), T + 3, prices);
check(r.why === "too_fast_skill_xp", "skill XP beyond its budget is refused");
r = checkSave(rec, save({ coins: 500 + cap("worth") - 5, xp: 1000, pxp: 2 * FIRST_CRAFT_MAX, crafts: ["a", "b"] }), T + 3, prices);
check(r.ok && r.meta.budget.player_xp === cap("player_xp"), "two new first crafts bring their own player XP allowance");
r = checkSave(rec, save({ coins: -1 }), T + 3, prices);
check(r.why === "bad_coins", "negative coins are malformed");
check(checkSave(rec, { version: 2 }, T + 3, prices).why === "bad_version", "another save version is refused");
check(checkSave(rec, { ...save(), pad: "x".repeat(50 * 1024) }, T + 3, prices).why === "too_big", "a save over 48 KB is refused");
check(checkSave(rec, save({ coins: 1, xp: 0 }), T + 3, prices).ok, "losing progress is allowed (it only hurts the player)");

// --- settled Impz ----------------------------------------------------------------------------------
let s = settle({}, ["1", "2", 2], T);
check(s.impz === 2 && s.settled === 0 && s.next_in === SETTLE_SECS, "new Impz (duplicates counted once) wait a day");
s = settle({ 1: T - SETTLE_SECS - 5, 2: T - 3600, 9: T - 5 * SETTLE_SECS }, ["1", "2"], T);
check(s.settled === 1 && s.next_in === SETTLE_SECS - 3600 && !("9" in s.seen), "a day-old Imp counts, the next settles in 23 h, a sold one is forgotten");
s = settle({ 1: T + 999 }, ["1"], T);
check(s.seen["1"] === T, "a first-seen time in the future is clamped to now");

// --- the Supabase store, against a stand-in PostgREST ----------------------------------------------
const rows = new Map();
const seen = [];
const rest = createServer((req, res) => {
  let body = "";
  req.on("data", (d) => (body += d));
  req.on("end", () => {
    const url = new URL(req.url, "http://x");
    seen.push({ method: req.method, apikey: req.headers.apikey, auth: req.headers.authorization, prefer: req.headers.prefer, path: url.pathname });
    const wallet = (url.searchParams.get("wallet") || "").replace(/^eq\./, "");
    const json = (code, data) => { res.writeHead(code, { "Content-Type": "application/json" }); res.end(data === undefined ? "" : JSON.stringify(data)); };
    if (req.method === "GET") return json(200, rows.has(wallet) ? [rows.get(wallet)] : []);
    const b = JSON.parse(body || "{}");
    if (req.method === "POST") {
      if (rows.has(b.wallet)) return json(409, { message: "duplicate key" });
      rows.set(b.wallet, { rev: b.rev, data: b.data, meta: b.meta });
      return json(201);
    }
    if (req.method === "PATCH") {
      const want = Number((url.searchParams.get("rev") || "").replace(/^eq\./, ""));
      const row = rows.get(wallet);
      if (!row || row.rev !== want) return json(200, []);
      Object.assign(row, { rev: b.rev, data: b.data, meta: b.meta });
      return json(200, [row]);
    }
    json(405, {});
  });
});
await new Promise((ok) => rest.listen(18097, ok));
const W = "0x" + "ab".repeat(20);
const db = restStore("http://localhost:18097/", "sb_secret_test", "game_saves");
check((await db.get(W)) === null, "REST: no row yet");
check(await db.put(W, { rev: 1, data: { a: 1 }, meta: {} }, 0), "REST: first save inserts");
check(!(await db.put(W, { rev: 1, data: { a: 2 }, meta: {} }, 0)), "REST: a second insert is a conflict");
check(await db.put(W, { rev: 2, data: { a: 3 }, meta: {} }, 1), "REST: update from the right rev");
check(!(await db.put(W, { rev: 2, data: { a: 4 }, meta: {} }, 1)), "REST: update from a stale rev is refused");
check((await db.get(W))?.data.a === 3, "REST: reads the latest");
check(seen.every((s) => s.apikey === "sb_secret_test" && !s.auth && s.path === "/rest/v1/game_saves"), "REST: key in apikey only (sb_secret_ keys aren't JWTs), right table");
let threw = false;
try { await db.get("0xnot-a-wallet&or=(rev.gt.0)"); } catch { threw = true; }
check(threw, "REST: a malformed wallet never reaches a query");
rest.close();

// --- the whole run, against a stand-in impz.club ------------------------------------------------------
const WALLET = "0x" + "12".repeat(20);
const W3 = "0x" + "56".repeat(20);
const HOLDS = { [WALLET]: ["1", "2", "3"], [W3]: ["7", "8"] };
const site = createServer((req, res) => {
  const url = new URL(req.url, "http://x");
  res.setHeader("Content-Type", "application/json");
  if (url.pathname === "/api/profile") {
    const ok = req.headers["x-impz-session"] === "good" && HOLDS[url.searchParams.get("wallet")];
    res.writeHead(ok ? 200 : 401);
    return res.end(JSON.stringify(ok ? { profile: { username: "saver" } } : { error: "sign in" }));
  }
  res.end(JSON.stringify({ imps: HOLDS[url.searchParams.get("wallet")] || [], traits: {} }));
});
await new Promise((ok) => site.listen(18098, ok));
const dir = mkdtempSync(join(tmpdir(), "impz-saves-"));
const PORT = 18096;
const server = spawn(process.execPath, ["server.mjs"], {
  env: { ...process.env, PORT: String(PORT), SITE: "http://localhost:18098", SAVE_DIR: dir },
  stdio: ["ignore", "pipe", "inherit"],
});
let out = "";
server.stdout.on("data", (d) => (out += d));
await new Promise((ok) => server.stdout.on("data", (d) => String(d).includes("Club Impz beta") && ok()));

function player(extra = {}) {
  const ws = new WebSocket(`ws://localhost:${PORT}/ws`);
  const got = [];
  ws.on("message", (d) => got.push(JSON.parse(String(d))));
  const opened = new Promise((ok) => ws.on("open", ok));
  const next = async (t, ms = 3000) => {
    for (let i = 0; i < ms / 50; i++) {
      const k = got.findIndex((m) => m.t === t);
      if (k >= 0) return got.splice(k, 1)[0];
      await wait(50);
    }
    return null;
  };
  return { ws, got, opened, next, send: (m) => ws.send(JSON.stringify(m)),
    hello: () => ws.send(JSON.stringify({ t: "hello", age: "18_plus", world: "hub", p: [0, 0, 0], y: 0, m: 0, look: {}, ...extra })) };
}

const g = player();
await g.opened; g.hello();
await g.next("welcome");
await wait(300);
check(!g.got.some((m) => m.t === "cloud"), "guests get no server save");

const a = player({ wallet: WALLET, session: "good", device: "a".repeat(32) });
await a.opened; a.hello();
let c = await a.next("cloud");
check(c && c.wallet === WALLET && c.rev === 0 && c.data === null, "signed in: told there is no save yet");
let bf = await a.next("buffs");
check(bf?.impz === 3 && bf.settled === 0 && bf.next_in === SETTLE_SECS, `the server counts the wallet's Impz: 3 held, none settled yet (${JSON.stringify(bf)})`);
a.send({ t: "save", rev: 0, data: save({ coins: 40, xp: 500 }) });
let m = await a.next("saved");
check(m?.rev === 1, "the first save is kept (rev 1)");
const file = JSON.parse(readFileSync(join(dir, `${WALLET}.json`), "utf8"));
check(file.rev === 1 && file.data.inventory.coins === 40 && file.meta.claimed, "written to the folder with its claim record");
check(Object.keys(file.meta.imps || {}).length === 3, "the Impz' first-seen times go into the record with the save");
a.send({ t: "save", rev: 1, data: save({ coins: 60, xp: 600 }) });
m = await a.next("saved");
check(m?.rev === 2, "the next save waits its turn and is kept (rev 2)");
a.send({ t: "save", rev: 1, data: save({ coins: 9999, xp: 600 }) });
m = await a.next("save_refused");
check(m?.why === "stale" && m.rev === 2 && m.data?.inventory.coins === 60, "a save from an old copy is refused, with the server's copy");
a.send({ t: "save", rev: 2, data: save({ coins: 60 + cap("worth") + 100, xp: 600 }) });
m = await a.next("save_refused", 4000);
check(m?.why === "too_fast_worth" && m.data?.inventory.coins === 60, "an edited save (coins out of nowhere) is refused");
a.send({ t: "save", rev: 2, data: save({ coins: 75, xp: 650 }) });
a.ws.close();
await wait(400);
check(JSON.parse(readFileSync(join(dir, `${WALLET}.json`), "utf8")).data.inventory.coins === 75, "closing the game writes the save still waiting its turn");

const b = player({ wallet: WALLET, session: "good", device: "b".repeat(32) });
await b.opened; b.hello();
c = await b.next("cloud");
check(c?.rev === 3 && c.data?.inventory.coins === 75, "another device signs in and gets the save");
b.send({ t: "auth", wallet: "", session: "", look: {} });
c = await b.next("cloud", 5000);
check(c?.off === true, "signing out closes the server save");
const bad = player({ wallet: WALLET, session: "forged", device: "c".repeat(32) });
await bad.opened; bad.hello();
await bad.next("welcome");
await wait(300);
check(!bad.got.some((x) => x.t === "cloud"), "a forged session gets no save");
check(/save refused \(stale\)/.test(out) && !out.includes(WALLET), "refusals are logged without the wallet");

const now = Math.floor(Date.now() / 1000);
writeFileSync(join(dir, `${W3}.json`), JSON.stringify({ rev: 1, data: save({ coins: 5 }), meta: { imps: { 7: now - SETTLE_SECS - 60, 8: now - 3600, 99: now - 9 * SETTLE_SECS } } }));
const h = player({ wallet: W3, session: "good", device: "d".repeat(32) });
await h.opened; h.hello();
bf = await h.next("buffs");
check(bf?.impz === 2 && bf.settled === 1 && Math.abs(bf.next_in - (SETTLE_SECS - 3600)) < 5, `held a day: 1 of 2 settled, the other in 23 h (${JSON.stringify(bf)})`);
await wait(200);
const f3 = JSON.parse(readFileSync(join(dir, `${W3}.json`), "utf8"));
check(f3.rev === 1 && !("99" in f3.meta.imps) && f3.meta.imps["7"] === now - SETTLE_SECS - 60, "the sold Imp is dropped from the record straight away, its save untouched");

for (const p of [g, b, bad, h]) p.ws.close();
server.kill();
site.close();
rmSync(dir, { recursive: true, force: true });
console.log(failed ? `${failed} failed` : "all passed");
process.exit(failed ? 1 : 0);
