// The jester's promo (promo.mjs): the post checks, and a whole claim against a stand-in impz.club and a
// stand-in X oEmbed lookup, with and without a save store.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { WebSocket } from "ws";
import { SLOT_SECS, checkPost, cleanHandle, hasGameLink, hasRoom, parsePostUrl, postTime, slotOf, withKey } from "../promo.mjs";

let failed = 0;
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) failed++; };
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
const idAt = (secs) => String((BigInt(Math.round(secs * 1000)) - 1288834974657n) << 22n);   // an X post id made at `secs`

// --- the checks ---------------------------------------------------------------------------------------
check(cleanHandle("@Club_Impz") === "club_impz" && cleanHandle("bad handle!") === "" && cleanHandle("x".repeat(16)) === "", "handles: @ and case dropped, bad ones refused");
check(parsePostUrl("https://x.com/Someone/status/1799999999999999999?s=20")?.handle === "someone", "x.com post links parse, query and case aside");
check(parsePostUrl("https://twitter.com/a_b/status/1799999999999999999")?.id === "1799999999999999999", "twitter.com links parse too");
check(parsePostUrl("https://x.com/someone") === null && parsePostUrl("https://evil.com/a/status/1799999999999999999") === null, "profile pages and other sites aren't posts");
check(Math.abs(postTime(idAt(1_800_000_000)) - 1_800_000_000) < 1, "a post id made now reads back as now");
const T = 1_800_003_600;                                    // 1 h into a slot
const slotStart = slotOf(T) * SLOT_SECS;
const good = async () => ({ handle: "fan", html: "<p>Come play Club Impz https://t.co/x <a>play.impz.club</a></p>" });
const url = (h, at) => `https://x.com/${h}/status/${idAt(at)}`;
check((await checkPost("@fan", url("fan", T - 60), T, good)).ok, "a fresh post by the linked handle with the link is accepted");
check((await checkPost("fan", url("fan", slotStart - 60), T, good)).why === "old_post", "a post from before this reset is refused");
check((await checkPost("fan", url("other", T - 60), T, good)).why === "wrong_account", "someone else's post is refused");
check((await checkPost("fan", url("fan", T - 60), T, async () => ({ handle: "fan", html: "<p>hello</p>" }))).why === "no_link", "a post without the game's link is refused");
check((await checkPost("fan", url("fan", T - 60), T, async () => null)).why === "not_found", "a deleted or private post is refused");
check((await checkPost("fan", url("fan", T - 60), T, async () => ({ handle: "renamed", html: "play.impz.club" }))).why === "wrong_account", "X saying another author is refused");
check((await checkPost("fan", "not a link", T, good)).why === "bad_link", "a non-link is refused");
const short = async (l) => (l === "https://t.co/Abc123" ? "https://play.impz.club/" : "https://elsewhere.com/");
check(await hasGameLink('<p>Play! <a href="https://t.co/Abc123">https://t.co/Abc123</a></p>', short), "a t.co link that leads to the game counts");
check(!(await hasGameLink('<p>Play! <a href="https://t.co/Zzz999">https://t.co/Zzz999</a></p>', short)), "a t.co link to somewhere else doesn't");
check(!(await hasGameLink("<p>play.impz.club.evil.com is not it</p>".replace("play.impz.club.evil.com", "impz-club.evil.com"), short)), "a look-alike site doesn't");
const full = { inventory: { items: Object.fromEntries(Array.from({ length: 48 }, (_, i) => [`i${i}`, 1])) } };
check(!hasRoom(full) && hasRoom({ inventory: { ...full.inventory, extra_rows: 1 } }) && hasRoom({ inventory: { items: { ...full.inventory.items, rare_key: 2 } } }), "room: 48 slots plus bought rows; a held key always fits");
const given = withKey({ inventory: { items: { rare_key: 2 } } });
check(given.inventory.items.rare_key === 3 && withKey({}).inventory.items.rare_key === 1, "the key is added to the save's items");

// --- the whole claim -----------------------------------------------------------------------------------
const WALLET = "0x" + "34".repeat(20), W2 = "0x" + "78".repeat(20);
const site = createServer((req, res) => {
  const u = new URL(req.url, "http://x");
  res.setHeader("Content-Type", "application/json");
  if (u.pathname === "/api/profile") {
    const ok = req.headers["x-impz-session"] === "good";
    res.writeHead(ok ? 200 : 401);
    return res.end(JSON.stringify(ok ? { profile: { username: "fan" } } : { error: "sign in" }));
  }
  res.end(JSON.stringify({ imps: [], traits: {} }));
});
const xPosts = new Map();                                    // "handle/id" -> html
let xAsked = 0;
const xServer = createServer((req, res) => {
  xAsked++;
  const post = new URL(new URL(req.url, "http://x").searchParams.get("url"));
  const [, handle, , id] = post.pathname.split("/");
  const html = xPosts.get(`${handle}/${id}`);
  if (html === undefined) return res.writeHead(404).end("not found");
  res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify({ author_url: `https://x.com/${handle}`, html }));
});
await new Promise((ok) => site.listen(18101, ok));
await new Promise((ok) => xServer.listen(18102, ok));

async function run(port, extraEnv) {
  const server = spawn(process.execPath, ["server.mjs"], {
    env: { ...process.env, PORT: String(port), SITE: "http://localhost:18101", PROMO_OEMBED: "http://localhost:18102/oembed", ...extraEnv },
    stdio: ["ignore", "pipe", "inherit"],
  });
  await new Promise((ok) => server.stdout.on("data", (d) => String(d).includes("Club Impz beta") && ok()));
  return server;
}
function player(port, extra = {}) {
  const ws = new WebSocket(`ws://localhost:${port}/ws`);
  const got = [];
  ws.on("message", (d) => got.push(JSON.parse(String(d))));
  const opened = new Promise((ok) => ws.on("open", ok));
  const next = async (t, ms = 6000) => {
    for (let i = 0; i < ms / 50; i++) {
      const k = got.findIndex((m) => m.t === t);
      if (k >= 0) return got.splice(k, 1)[0];
      await wait(50);
    }
    return null;
  };
  return { ws, next, opened, send: (m) => ws.send(JSON.stringify(m)),
    hello: () => ws.send(JSON.stringify({ t: "hello", age: "18_plus", world: "hub", p: [0, 0, 0], y: 0, m: 0, look: {}, ...extra })) };
}
const now = () => Date.now() / 1000;
const post = (handle, html = "Playing Club Impz! play.impz.club") => {
  const id = idAt(now() - 5);
  xPosts.set(`${handle}/${id}`, html);
  return `https://x.com/${handle}/status/${id}`;
};

// with a save store: the key goes into the server's copy
const dir = mkdtempSync(join(tmpdir(), "impz-promo-"));
writeFileSync(join(dir, `${WALLET}.json`), JSON.stringify({ rev: 4, data: { version: 1, inventory: { coins: 0, items: { coal_ore: 3 } }, progress: {} }, meta: {} }));
let server = await run(18100, { SAVE_DIR: dir });
const guest = player(18100);
await guest.opened; guest.hello(); await guest.next("welcome");
guest.send({ t: "promo", handle: "fan", url: post("fan") });
check((await guest.next("promo"))?.why === "sign_in", "guests can't claim");
const a = player(18100, { wallet: WALLET, session: "good", device: "a".repeat(32) });
await a.opened; a.hello(); await a.next("cloud");
a.send({ t: "promo", handle: "@Fan", url: post("fan", "no link here") });
check((await a.next("promo"))?.why === "no_link", "a post without the link is refused by the server");
await wait(3100);                                                       // one claim try every 3 s
a.send({ t: "promo", handle: "@Fan", url: post("fan") });
let r = await a.next("promo");
let c = await a.next("cloud");
check(r?.ok && r.granted === "server" && r.next_in > 0, `a good post is accepted (${JSON.stringify(r)})`);
check(c?.rev === 5 && c.data.inventory.items.rare_key === 1 && c.data.inventory.items.coal_ore === 3, "the key is in the server's copy, sent back to the game (rev 5)");
const rec = JSON.parse(readFileSync(join(dir, `${WALLET}.json`), "utf8"));
check(rec.meta.promo?.handle === "fan" && rec.meta.promo.slot === slotOf(Math.floor(now())), "the claim and the linked handle are kept with the save");
await wait(3100);
const before = xAsked;
a.send({ t: "promo", handle: "fan", url: post("fan") });
check((await a.next("promo"))?.why === "claimed" && xAsked === before, "a second claim in the same reset is refused, without asking X");
a.ws.close();
writeFileSync(join(dir, `${W2}.json`), JSON.stringify({ rev: 1, data: { version: 1, inventory: { items: {} }, progress: {} }, meta: {} }));
const b = player(18100, { wallet: W2, session: "good", device: "b".repeat(32) });
await b.opened; b.hello(); await b.next("cloud");
b.send({ t: "promo", handle: "fan", url: post("fan") });
check((await b.next("promo"))?.why === "handle_taken", "the same X account can't claim on another wallet");
b.ws.close();
server.kill();

// without a save store: claims in memory, the game adds the key
server = await run(18103, {});
const d = player(18103, { wallet: WALLET, session: "good", device: "d".repeat(32) });
await d.opened; d.hello(); await d.next("welcome");
d.send({ t: "promo", handle: "fan", url: post("fan") });
r = await d.next("promo");
check(r?.ok && r.granted === "device", "with no save store the game is told to add the key itself");
await wait(3100);
d.send({ t: "promo", handle: "fan", url: post("fan") });
check((await d.next("promo"))?.why === "claimed", "and the same reset is still refused");
d.ws.close();
server.kill();
site.close(); xServer.close();
console.log(failed ? `${failed} failed` : "all passed");
process.exit(failed ? 1 : 0);
