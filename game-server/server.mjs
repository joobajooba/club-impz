// Club Impz live beta server. One small Node program that does three things on one address:
//   1. Serves the Godot web build (index.html, .wasm, .pck, glyph-wallet.js) from WEB_ROOT.
//   2. Forwards /api/imps and /api/profile to impz.club, which sends no CORS header, so the game asks its
//      own site (autoload/look.gd, ui/profile/account_panel.gd).
//   3. Runs the multiplayer room on /ws (WebSocket): everyone who opens the page joins the same game and
//      sees the other Imps move around (autoload/net.gd in the game).
//
// The room is a relay with rules, not a physics server: each game moves its own Imp and sends where it
// is ~10 times a second; the server checks the numbers and passes them on to players in the same world.
// It decides who is who: a name only comes from a signed-in impz.club account (checked with impz.club),
// and traits only from Impz that account's wallet holds. Everyone else plays as "Guest 1234" in the
// base Imp (game_direction.md section 2).
//   4. Keeps a signed-in player's save (saves.mjs, docs/server_saving.md) when a store is set up below.
//      That store's key is the only secret here, and it stays in the environment.
//
// Settings (environment): PORT (8080), WEB_ROOT (../godot-game/export/web), SITE (https://www.impz.club),
// MAX_PLAYERS (100), IP_HEADER (cf-connecting-ip on Render, else none: see addressOf),
// FRAME_ANCESTORS (who may frame the game: 'self' and impz.club),
// SUPABASE_URL + SUPABASE_SERVICE_KEY or SAVE_DIR (where saves live; neither = saves stay on the device),
// PRICES (../godot-game/data/prices.json, the merchant's prices the save checks use).
import { createReadStream, existsSync, readFileSync, statSync } from "node:fs";
import { createServer } from "node:http";
import { dirname, extname, join, normalize, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { WebSocketServer } from "ws";
import { cleanChat, checkChat } from "./chat_filter.mjs";
import { checkSave, loadPrices, openStore, settle } from "./saves.mjs";
import { checkPost, cleanHandle, hasRoom, nextReset, slotOf, withKey } from "./promo.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || process.argv[2] || 8080);   // `node server.mjs 8060` works too
const WEB_ROOT = resolve(process.env.WEB_ROOT || join(here, "../godot-game/export/web"));
const SITE = (process.env.SITE || "https://www.impz.club").replace(/\/$/, "");
const MAX_PLAYERS = Number(process.env.MAX_PLAYERS || 100);
const MANIFEST = process.env.MANIFEST || join(here, "../godot-game/data/impz/manifest.json");

// Ore events (voidstone and stellarite veins don't grow in the world, they appear as events): every
// EVENT_CHECK_MS each ore with no event running rolls its chance; a hit puts a vein on one of the game's
// EVENT_SPOTS spots (godot-game/scripts/world/resource_landmarks.gd) for its duration, and every player
// is told. EVENT_SCALE (env) speeds the clock up for testing: 60 makes a minute last a second.
const EVENT_SCALE = Number(process.env.EVENT_SCALE || 1);
const EVENT_CHECK_MS = 60 * 1000 / EVENT_SCALE;
const EVENT_SPOTS = 48;
const ORE_EVENTS = {
  void: { chance: 1 / 45, minutes: 15 },        // about once every 45 minutes
  stellarite: { chance: 1 / 120, minutes: 15 }, // about once every 2 hours
};

const TICK_MS = 100;                 // states go out 10 times a second
const MAX_MSGS_PER_SEC = 40;         // a game sends ~10; more than this is closed

// Anti-cheat and abuse limits. The game in the browser can be changed by whoever runs it, so the server
// never takes its word for anything that other players see without checking it first.
const MAX_SPEED = 10;                // m/s along the ground: sprint is 6.5, so a little slack for lag
const MAX_RISE = 12;                 // m/s upwards (a jump starts at 4.6)
const MAX_FALL = 60;                 // m/s downwards
const MOVE_SLACK = 3;                // metres a burst of late packets may catch up by
const MAX_PER_IP = Number(process.env.MAX_PER_IP || 4);   // open connections from one address
const CONNECTS_PER_MIN = Number(process.env.CONNECTS_PER_MIN || 20);   // new connections from one address per minute
const HELLO_WITHIN_MS = 20000;       // a connection that never says hello is closed
const TP_EVERY_MS = 3000;            // the teleport menu (T): a jump to a biome or a player, never faster
const WORLD_EVERY_MS = 3000;         // world changes (they take a loading screen, so never faster)
const CHECK_EVERY_MS = 3000;         // sign-in / look checks that ask impz.club: at most this often
const SAVE_EVERY_MS = 2000;          // a player's saves are written at most this often (the game waits for each answer)
const API_PER_MIN = 60;              // /api/imps and /api/profile requests from one address per minute
const WORLDS = new Set(["hub", "resource", "test", "wilds_forest", "wilds_mountain", "wilds_frost", "wilds_plains", "wilds_swamp"]);
const SLOTS = ["body", "head", "eyes", "clothing", "back"];
// The base Imp: the White body, which every player has (J00BA, 2026-11-14). Green is a held trait like the others.
const BASE_LOOK = { body: "body_white", head: "", eyes: "", clothing: "", back: "" };
const WALLET = /^0x[0-9a-f]{40}$/;
const TYPES = {
  ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8", ".wasm": "application/wasm",
  ".pck": "application/octet-stream", ".png": "image/png", ".svg": "image/svg+xml", ".json": "application/json",
  ".ico": "image/x-icon", ".css": "text/css; charset=utf-8", ".mjs": "text/javascript; charset=utf-8",
  ".webmanifest": "application/manifest+json", ".txt": "text/plain; charset=utf-8",
};

// Trait ids the game knows (built by build scripts/export_imp_customizer.py), to refuse made-up ones.
const KNOWN = {};
try {
  const manifest = JSON.parse(readFileSync(MANIFEST, "utf8"));
  for (const slot of SLOTS) KNOWN[slot] = new Set((manifest[slot] || []).map((e) => e.id));
} catch (error) {
  console.warn(`No trait manifest at ${MANIFEST}: every player shows the base Imp. (${error.message})`);
  for (const slot of SLOTS) KNOWN[slot] = new Set([BASE_LOOK[slot]].filter(Boolean));
}

const store = openStore();
const PRICES = loadPrices(process.env.PRICES || join(here, "../godot-game/data/prices.json"));

// --- impz.club checks ---------------------------------------------------------------------------

// A signed-in account: the impz.club session the game got from the wallet signature. Answers
// { wallet, username } or null. Needs impz-club PR #8 (?me=1); before that every player is a guest.
async function checkAccount(wallet, session) {
  wallet = String(wallet || "").toLowerCase();
  if (!WALLET.test(wallet) || !session || String(session).length > 1000) return null;
  try {
    const res = await fetch(`${SITE}/api/profile?me=1&wallet=${wallet}`, {
      headers: { Accept: "application/json", "x-impz-session": String(session) },
      signal: AbortSignal.timeout(8000),
    });
    const data = await res.json().catch(() => null);
    if (!res.ok || !data || !Object.hasOwn(data, "profile")) return null;
    return { wallet, username: String(data.profile?.username || "").trim() };
  } catch {
    return null;
  }
}

// What a wallet holds, from impz.club (it reads the Imp contract): { at, traits, imps } with imps the token
// ids, or null if impz.club didn't answer with a list. Kept 5 minutes.
const walletCache = new Map();         // wallet -> { at, traits, imps }
async function walletData(wallet) {
  const hit = walletCache.get(wallet);
  if (hit && Date.now() - hit.at < 5 * 60 * 1000) return hit;
  try {
    const res = await fetch(`${SITE}/api/imps?wallet=${wallet}`, { signal: AbortSignal.timeout(15000) });
    const data = await res.json();
    const ok = res.ok && data && typeof data === "object";
    const entry = {
      at: Date.now(),
      traits: ok && data.traits && typeof data.traits === "object" ? data.traits : {},
      imps: ok && Array.isArray(data.imps) ? data.imps.map(String) : null,
    };
    walletCache.set(wallet, entry);
    return entry;
  } catch {
    return { at: 0, traits: {}, imps: null };
  }
}

async function walletTraits(wallet) {
  return (await walletData(wallet)).traits;
}

// The look other players see: each trait must exist and be held by the player's checked wallet.
async function allowedLook(look, wallet) {
  const out = { ...BASE_LOOK };
  if (!look || typeof look !== "object") return out;
  const traits = wallet ? await walletTraits(wallet) : {};
  for (const slot of SLOTS) {
    const id = String(look[slot] ?? "");
    if (id === "") {
      if (slot !== "body") out[slot] = "";
      continue;
    }
    if (!KNOWN[slot].has(id)) continue;
    if (id === BASE_LOOK[slot] || traits?.[slot]?.[id]) out[slot] = id;
  }
  return out;
}

// --- the room -----------------------------------------------------------------------------------

const events = new Map();              // event id -> { id, ore, spot, until }
let nextEvent = 1;

function eventInfo(e) {
  return { id: e.id, ore: e.ore, spot: e.spot, left: Math.max(0, e.until - Date.now()) };
}

function startEvent(ore) {
  const taken = new Set([...events.values()].map((e) => e.spot));
  let spot = Math.floor(Math.random() * EVENT_SPOTS);
  for (let i = 0; i < EVENT_SPOTS && taken.has(spot); i++) spot = (spot + 1) % EVENT_SPOTS;
  const e = { id: nextEvent++, ore, spot, until: Date.now() + ORE_EVENTS[ore].minutes * 60 * 1000 / EVENT_SCALE };
  events.set(e.id, e);
  broadcast({ t: "ore_event", ev: eventInfo(e) });
  console.log(`ore event #${e.id}: ${ore} at spot ${spot} (${countReady()} online)`);
  return e;
}

setInterval(() => {
  const now = Date.now();
  for (const e of [...events.values()]) {
    if (now >= e.until) {
      events.delete(e.id);
      broadcast({ t: "ore_event_end", id: e.id });
    }
  }
  if (countReady() === 0) return;      // nobody to see it: don't waste the event
  for (const [ore, rule] of Object.entries(ORE_EVENTS)) {
    const running = [...events.values()].some((e) => e.ore === ore);
    if (!running && Math.random() < rule.chance * Math.min(EVENT_CHECK_MS, 1000) / EVENT_CHECK_MS) startEvent(ore);
  }
}, Math.min(EVENT_CHECK_MS, 1000));

const players = new Map();             // id -> player

// Global chat: everyone aged 14 or over, in every world, sees it. Each message is cleaned (at most 100 characters), checked by
// chat_filter.mjs (slurs and abuse are refused, swearing starred out) and rate limited; the last CHAT_KEEP go to
// new players in the welcome.
const CHAT_KEEP = 30;
const chatLog = [];
let nextId = 1;

function publicInfo(p) {
  return { id: p.id, name: p.name, guest: p.guest, look: p.look, world: p.world, s: stateRow(p) };
}

function stateRow(p) {
  return [p.id, round(p.pos[0]), round(p.pos[1]), round(p.pos[2]), round(p.yaw, 1000), p.moving];
}

function round(n, k = 100) {
  return Math.round(n * k) / k;
}

function send(p, msg) {
  if (p.ws.readyState === 1) p.ws.send(typeof msg === "string" ? msg : JSON.stringify(msg));
}

function broadcast(msg, except = null) {
  const text = JSON.stringify(msg);
  for (const p of players.values()) if (p !== except && p.ready) send(p, text);
}

function guestName(id) {
  return `Guest ${String(1000 + ((id * 7919) % 9000))}`;
}

function finite(v, limit) {
  const n = Number(v);
  return Number.isFinite(n) ? Math.max(-limit, Math.min(limit, n)) : 0;
}

// A new position, as far as the player could really have got: a speed or teleport cheat is pulled back
// to the most an Imp can move since the last one, so other players only ever see an Imp moving normally.
// `jump` (hello, world change) takes the position as it is: that is where the player spawned.
function readState(p, msg, jump = false) {
  const now = Date.now();
  if (Array.isArray(msg.p) && msg.p.length === 3) {
    const want = msg.p.map((v) => finite(v, 20000));
    if (jump || !p.movedAt) {
      p.pos = want;
    } else {
      const dt = Math.min((now - p.movedAt) / 1000, 1);
      const dx = want[0] - p.pos[0], dz = want[2] - p.pos[2];
      const flat = Math.hypot(dx, dz);
      const most = MAX_SPEED * dt + MOVE_SLACK;
      const k = flat > most ? most / flat : 1;
      const dy = Math.max(-(MAX_FALL * dt + MOVE_SLACK), Math.min(MAX_RISE * dt + MOVE_SLACK, want[1] - p.pos[1]));
      if (k < 1 || dy !== want[1] - p.pos[1]) p.strikes = (p.strikes || 0) + 1;
      p.pos = [p.pos[0] + dx * k, p.pos[1] + dy, p.pos[2] + dz * k];
    }
    p.movedAt = now;
  }
  if (msg.y != null) p.yaw = finite(msg.y, 1000);
  p.moving = [0, 1, 2].includes(msg.m) ? msg.m : 0;
  p.dirty = true;
}

// Runs a check that asks impz.club (sign-in, look) at most every CHECK_EVERY_MS per player: a burst
// keeps only the last request and runs it when the wait is over, so a quick click through traits still
// ends on the right look, but nobody can make the server hammer impz.club.
function throttled(p, key, run) {
  p.waits ??= {};
  const w = (p.waits[key] ??= { last: 0, next: null, timer: null });
  w.next = run;
  if (w.timer) return;
  const go = () => {
    w.timer = null;
    if (!players.has(p.id) || !w.next) return;
    const fn = w.next;
    w.next = null;
    w.last = Date.now();
    fn().catch((error) => console.error(error));
  };
  const wait = w.last + CHECK_EVERY_MS - Date.now();
  if (wait <= 0) go();
  else w.timer = setTimeout(go, wait);
}

// Ages (D-153): chat is for 14 and over, signing in with a wallet for 18 and over, and everyone can play. The game
// asks before it joins (ui/age_gate.gd) and says the group in its hello: "13_under", "14_17" or "18_plus". Anything
// else is treated as the youngest, so a game that doesn't say gets neither. What a player may do is set once per
// connection, kept in memory only, never saved, and never sent to other players.
const MAY_CHAT = new Set(["14_17", "18_plus"]);
const MAY_SIGN_IN = new Set(["18_plus"]);

// Who the player is: a checked account's username and wallet, or a guest.
async function identify(p, wallet, session) {
  const account = p.maySignIn ? await checkAccount(wallet, session) : null;
  if (!players.has(p.id)) return;
  p.wallet = account?.wallet || "";
  p.guest = !account?.username;
  p.name = account?.username || guestName(p.id);
}

// One game per player: a newer game from the same browser (device id) or the same signed-in wallet
// replaces the older one, which is told and closed with code 4001 and doesn't reconnect by itself.
function replaceOthers(p) {
  for (const o of players.values()) {
    if (o === p) continue;
    if ((p.device && o.device === p.device) || (p.wallet && o.wallet === p.wallet)) {
      send(o, { t: "replaced" });
      o.ws.close(4001, "replaced");
      console.log(`#${o.id} ${o.name} replaced by #${p.id} (another window)`);
    }
  }
}

// --- saves (saves.mjs) ----------------------------------------------------------------------------
// After sign-in the game is sent its wallet's save ({t: "cloud", wallet, rev, data}; data null = none yet)
// and from then on sends {t: "save", rev, data} after changes, one at a time: it waits for "saved" (the
// new rev) or "save_refused" (why, and the server's copy, which it loads). rev is the server copy the save
// was made from, so an older window can't overwrite a newer one.

const walletQueues = new Map();        // wallet -> the last queued job: one load or save at a time per wallet
function withWallet(wallet, job) {
  const run = (walletQueues.get(wallet) || Promise.resolve()).then(job, job);
  const tail = run.catch(() => {});
  walletQueues.set(wallet, tail);
  tail.then(() => walletQueues.get(wallet) === tail && walletQueues.delete(wallet));
  return run;
}

// Called after every sign-in check: opens the signed-in wallet's save, or closes it on sign-out.
async function openCloud(p) {
  if (!store || p.cloud?.wallet === p.wallet) return;
  if (p.cloud) {
    await flushSave(p);
    p.cloud = null;
    if (!p.wallet) send(p, { t: "cloud", off: true });
  }
  if (!p.wallet) return;
  const wallet = p.wallet;
  try {
    const rec = await withWallet(wallet, () => store.get(wallet));
    if (!players.has(p.id) || p.wallet !== wallet) return;
    p.cloud = { wallet, pending: null, last: 0, timer: null, imps: rec?.meta?.imps || {} };
    send(p, { t: "cloud", wallet, rev: rec?.rev ?? 0, data: rec?.data ?? null });
  } catch (error) {
    console.error(`save load failed for ${wallet.slice(0, 8)}: ${error.message}`);
    send(p, { t: "cloud", off: true, why: "unavailable" });
    return;
  }
  await checkHoldings(p);
}

// The holder steps (docs/holder_progress.md): how many Impz the wallet holds and how many have settled,
// sent as {t: "buffs", impz, settled, next_in} after sign-in and every HOLDINGS_EVERY_MS. The first-seen times
// go into the record (meta.imps) with the next save, or straight away if the record exists.
const HOLDINGS_EVERY_MS = 10 * 60 * 1000;
async function checkHoldings(p) {
  const c = p.cloud;
  if (!c) return;
  const w = await walletData(c.wallet);
  if (!players.has(p.id) || p.cloud !== c || !w.imps) return;   // impz.club didn't answer: keep what we had
  const h = settle(c.imps, w.imps, Math.floor(Date.now() / 1000));
  const changed = JSON.stringify(h.seen) !== JSON.stringify(c.imps);
  c.imps = h.seen;
  send(p, { t: "buffs", impz: h.impz, settled: h.settled, next_in: h.next_in });
  if (!changed) return;
  await withWallet(c.wallet, async () => {
    const rec = await store.get(c.wallet);
    if (rec) await store.put(c.wallet, { ...rec, meta: { ...rec.meta, imps: c.imps } }, rec.rev);
  }).catch((error) => console.error(`holdings save failed for ${c.wallet.slice(0, 8)}: ${error.message}`));
}

setInterval(() => {
  for (const p of players.values()) if (p.cloud) checkHoldings(p).catch((error) => console.error(error));
}, HOLDINGS_EVERY_MS).unref();

function queueSave(p, rev, data) {
  const c = p.cloud;
  c.pending = { rev, data };
  if (c.timer) return;
  const wait = c.last + SAVE_EVERY_MS - Date.now();
  c.timer = setTimeout(() => {
    c.timer = null;
    flushSave(p).catch((error) => console.error(error));
  }, Math.max(0, wait));
}

async function flushSave(p) {
  const c = p.cloud;
  if (!c?.pending) return;
  clearTimeout(c.timer);
  c.timer = null;
  const job = c.pending;
  c.pending = null;
  c.last = Date.now();
  let out;
  try {
    out = await withWallet(c.wallet, async () => {
      const rec = await store.get(c.wallet);
      const have = rec?.rev ?? 0;
      if (job.rev !== have) return { why: "stale", rec };
      const res = checkSave(rec, job.data, Math.floor(Date.now() / 1000), PRICES);
      if (!res.ok) return { why: res.why, rec };
      res.meta.imps = c.imps;                                     // the settled Impz' first-seen times
      if (!(await store.put(c.wallet, { rev: have + 1, data: job.data, meta: res.meta }, have))) {
        return { why: "stale", rec: await store.get(c.wallet) };
      }
      return { rev: have + 1 };
    });
  } catch (error) {
    console.error(`save failed for ${c.wallet.slice(0, 8)}: ${error.message}`);
    out = { error: true };
  }
  if (!players.has(p.id)) return;
  if (out.error) send(p, { t: "save_failed" });
  else if (out.why) {
    send(p, { t: "save_refused", why: out.why, rev: out.rec?.rev ?? 0, data: out.rec?.data ?? null });
    console.log(`#${p.id} ${p.name}: save refused (${out.why})`);
  } else send(p, { t: "saved", rev: out.rev });
}

// --- the jester's promo (promo.mjs) ----------------------------------------------------------------
// {t: "promo", handle, url}: a signed-in player claims the Daily Crate Key for a post about the game. The
// answer is {t: "promo", ok, why, next_in, handle, granted}. With a save store the key goes straight into the
// server's copy of the save (sent back as {t: "cloud"}), granted "server"; without one, claims are kept in
// memory and the game adds the key itself, granted "device".
const memPromo = new Map();            // wallet -> { slot, handle } when there is no save store
async function claimPromo(p, handleText, url) {
  const now = Math.floor(Date.now() / 1000);
  const reply = (fields) => players.has(p.id) && send(p, { t: "promo", next_in: nextReset(now), ...fields });
  const wallet = p.wallet;
  if (!wallet) return reply({ ok: false, why: "sign_in" });
  const handle = cleanHandle(handleText);
  if (!handle) return reply({ ok: false, why: "bad_handle" });
  // cheap checks first, so a claimed slot or a taken handle doesn't ask X at all
  const before = store ? (await store.get(wallet).catch(() => null))?.meta?.promo : memPromo.get(wallet);
  if (before?.slot === slotOf(now)) return reply({ ok: false, why: "claimed" });
  if (before?.handle && before.handle !== handle) return reply({ ok: false, why: "other_handle", handle: before.handle });
  const owner = store?.walletOfHandle ? await store.walletOfHandle(handle).catch(() => "")
    : [...memPromo].find(([, c]) => c.handle === handle)?.[0] ?? "";
  if (owner && owner !== wallet) return reply({ ok: false, why: "handle_taken" });
  let post;
  try {
    post = await checkPost(handle, url, now);
  } catch (error) {
    console.error(`promo: X lookup failed (${error.message})`);
    return reply({ ok: false, why: "x_unavailable" });
  }
  if (!post.ok) return reply({ ok: false, why: post.why });
  const promo = { slot: slotOf(now), handle, post: post.id, at: now };
  if (!store) {
    memPromo.set(wallet, promo);
    console.log(`#${p.id} ${p.name}: promo key (device) for @${handle}`);
    return reply({ ok: true, granted: "device", handle });
  }
  if (!p.cloud || p.cloud.wallet !== wallet) return reply({ ok: false, why: "no_save" });
  await flushSave(p);                                 // the game's last changes first, so none are lost
  const out = await withWallet(wallet, async () => {
    const rec = await store.get(wallet);
    if (!rec) return { why: "no_save" };
    if (rec.meta?.promo?.slot === promo.slot) return { why: "claimed" };
    if (!hasRoom(rec.data)) return { why: "full" };
    const data = withKey(rec.data);
    const ok = await store.put(wallet, { rev: rec.rev + 1, data, meta: { ...rec.meta, promo } }, rec.rev);
    return ok ? { rev: rec.rev + 1, data } : { why: "busy" };
  }).catch((error) => {
    console.error(`promo save failed for ${wallet.slice(0, 8)}: ${error.message}`);
    return { why: "unavailable" };
  });
  if (out.why) return reply({ ok: false, why: out.why });
  if (players.has(p.id)) send(p, { t: "cloud", wallet, rev: out.rev, data: out.data });
  console.log(`#${p.id} ${p.name}: promo key (server) for @${handle}`);
  return reply({ ok: true, granted: "server", handle });
}

async function setLook(p, look) {
  const shown = await allowedLook(look, p.wallet);
  if (players.has(p.id)) p.look = shown;
}

async function onMessage(p, msg) {
  switch (msg.t) {
    case "hello": {
      if (p.ready || p.greeting) return;
      p.greeting = true;
      p.mayChat = MAY_CHAT.has(msg.age);
      p.maySignIn = MAY_SIGN_IN.has(msg.age);
      p.world = WORLDS.has(msg.world) ? msg.world : "hub";
      readState(p, msg, true);
      p.device = /^[0-9a-f]{32}$/.test(String(msg.device || "")) ? String(msg.device) : "";
      await identify(p, msg.wallet, msg.session);
      if (!players.has(p.id)) return;
      replaceOthers(p);
      await setLook(p, msg.look);
      if (!players.has(p.id)) return;
      p.ready = true;
      const others = [...players.values()].filter((o) => o !== p && o.ready).map(publicInfo);
      send(p, { t: "welcome", id: p.id, name: p.name, guest: p.guest, look: p.look, players: others, online: others.length + 1,
        events: [...events.values()].map(eventInfo), chat: p.mayChat ? chatLog : [] });
      broadcast({ t: "join", player: publicInfo(p) }, p);
      broadcast({ t: "online", n: countReady() });
      console.log(`join #${p.id} ${p.name}${p.wallet ? " " + p.wallet.slice(0, 8) : ""} (${countReady()} online)`);
      const now = process.env.ORE_EVENT_NOW;
      if (now && ORE_EVENTS[now] && ![...events.values()].some((e) => e.ore === now)) startEvent(now);
      await openCloud(p);
      return;
    }
    case "s":
      if (p.ready) readState(p, msg);
      return;
    case "world":
      if (!p.ready || !WORLDS.has(msg.world) || msg.world === p.world) return;
      if (Date.now() - (p.worldAt || 0) < WORLD_EVERY_MS) return;   // world hopping is a teleport
      p.worldAt = Date.now();
      p.world = msg.world;
      readState(p, msg, true);
      broadcast({ t: "update", id: p.id, world: p.world, s: stateRow(p) }, p);
      return;
    case "tp":
      // The teleport menu: the game moves the Imp to a biome or beside another player. Taken as given, like a
      // world change, but at most every TP_EVERY_MS, so it can't be used to skip the move check.
      if (!p.ready || Date.now() - (p.tpAt || 0) < TP_EVERY_MS) return;
      p.tpAt = Date.now();
      readState(p, msg, true);
      return;
    case "look":
      if (!p.ready) return;
      throttled(p, "look", async () => {
        await setLook(p, msg.look);
        if (players.has(p.id)) broadcast({ t: "update", id: p.id, look: p.look });
      });
      return;
    case "chat": {
      if (!p.ready) return;
      if (!p.mayChat) {
        send(p, { t: "chat_blocked", why: "age" });
        return;
      }
      const now = Date.now();
      p.chatTimes = (p.chatTimes || []).filter((t) => now - t < 5000);
      if (p.chatTimes.length >= 3 || now - (p.chatTimes.at(-1) || 0) < 700) {
        send(p, { t: "chat_blocked", why: "slow" });          // 3 messages per 5 s at most
        return;
      }
      const text = cleanChat(msg.text);
      if (!text) return;
      const res = checkChat(text);
      if (!res.ok) {
        send(p, { t: "chat_blocked", why: res.why });
        console.log(`chat refused from #${p.id} ${p.name}`);
        return;
      }
      p.chatTimes.push(now);
      const line = { t: "chat", id: p.id, name: p.name, guest: p.guest, text: res.text };
      chatLog.push(line);
      if (chatLog.length > CHAT_KEEP) chatLog.shift();
      const out = JSON.stringify(line);
      for (const o of players.values()) if (o.ready && o.mayChat) send(o, out);
      return;
    }
    case "auth": {
      // signed in or out in the Profile menu: the name and the traits follow
      if (!p.ready) return;
      throttled(p, "auth", async () => {
        await identify(p, msg.wallet, msg.session);
        if (players.has(p.id)) replaceOthers(p);
        await setLook(p, msg.look);
        if (players.has(p.id)) broadcast({ t: "update", id: p.id, name: p.name, guest: p.guest, look: p.look });
        if (players.has(p.id)) await openCloud(p);
      });
      return;
    }
    case "promo": {
      // the jester's promo: a post on X for a Daily Crate Key (claimPromo)
      if (!p.ready) return;
      const handle = String(msg.handle ?? "").slice(0, 32), url = String(msg.url ?? "").slice(0, 300);
      throttled(p, "promo", () => claimPromo(p, handle, url));
      return;
    }
    case "save": {
      // the game's whole save, made from server copy `rev` (see openCloud)
      const rev = Number(msg.rev);
      if (!p.ready || !p.cloud || p.cloud.wallet !== p.wallet || !Number.isSafeInteger(rev) || rev < 0) return;
      queueSave(p, rev, msg.data);
      return;
    }
  }
}

function countReady() {
  let n = 0;
  for (const p of players.values()) if (p.ready) n++;
  return n;
}

// Every tick, each world's new moves are written once and the same message goes to everyone in that
// world (their own row included: the game skips it). One JSON per world, not one per player, so 100
// players cost about the same as 10.
setInterval(() => {
  const byWorld = new Map();
  for (const p of players.values()) {
    if (!p.ready || !p.dirty) continue;
    p.dirty = false;
    if (!byWorld.has(p.world)) byWorld.set(p.world, []);
    byWorld.get(p.world).push(stateRow(p));
  }
  const text = new Map([...byWorld].map(([world, rows]) => [world, JSON.stringify({ t: "states", s: rows })]));
  for (const p of players.values()) {
    if (p.ready && text.has(p.world)) send(p, text.get(p.world));
  }
}, TICK_MS);

// --- http ---------------------------------------------------------------------------------------

// The player's address, for the per-address limits. X-Forwarded-For can't be trusted on its own: Render
// only appends to it, so its first entry is whatever the client wrote. On Render, Cloudflare sits in
// front and sets CF-Connecting-IP to the address it saw, replacing anything the client sent, so that is
// used (IP_HEADER names another header for another host). If it is ever missing there, the first
// X-Forwarded-For entry is the fallback, so a change on Render's side can't put every player behind one
// address. Without a proxy (local runs) it is the socket's own. The first use of each source is logged
// (the source, never the address) so the setup can be checked in Render's logs.
const IP_HEADER = (process.env.IP_HEADER || (process.env.RENDER ? "cf-connecting-ip" : "")).toLowerCase();
const ipSources = new Set();
function addressOf(req) {
  let ip = "", source = "socket";
  if (IP_HEADER) {
    ip = String(req.headers[IP_HEADER] || "").trim();
    source = IP_HEADER;
    if (!ip) {
      ip = String(req.headers["x-forwarded-for"] || "").split(",")[0].trim();
      source = `x-forwarded-for (no ${IP_HEADER})`;
    }
  }
  if (!ip) {
    ip = req.socket.remoteAddress || "?";
    source = "socket";
  }
  if (!ipSources.has(source)) {
    ipSources.add(source);
    console.log(`client address from: ${source}`);
  }
  return ip;
}

// Counts per address in a rolling minute (connections, API calls).
const perMinute = new Map();           // "kind address" -> { start, n }
function overLimit(kind, ip, limit) {
  const key = kind + " " + ip;
  const now = Date.now();
  const c = perMinute.get(key);
  if (!c || now - c.start > 60000) {
    perMinute.set(key, { start: now, n: 1 });
    return false;
  }
  return ++c.n > limit;
}
setInterval(() => {
  const now = Date.now();
  for (const [k, c] of perMinute) if (now - c.start > 60000) perMinute.delete(k);
}, 60000);

const PROXY_BODY_MAX = 16 * 1024;     // a username save, sign-in or claim is well under 1 KB

// The request body, read whole (at most PROXY_BODY_MAX bytes; null if it's bigger).
async function readBody(req) {
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > PROXY_BODY_MAX) return null;
    chunks.push(chunk);
  }
  return Buffer.concat(chunks);
}

// The body is read first and sent whole, not streamed: fetch can't send a streamed body again after a
// redirect, and impz.club redirects to www.impz.club, so every POST (username save, sign-in, claim) failed
// with "fetch failed" when SITE had no www (fixed 2026-12-12).
async function proxy(req, res, url) {
  const headers = { Accept: "application/json", "Content-Type": "application/json" };
  if (req.headers["x-impz-session"]) headers["x-impz-session"] = req.headers["x-impz-session"];
  let body;
  if (req.method !== "GET" && req.method !== "HEAD") {
    body = await readBody(req);
    if (body === null) {
      res.writeHead(413, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "request too large" }));
      return;
    }
  }
  const upstream = await fetch(SITE + url.pathname + url.search, {
    method: req.method,
    headers,
    body,
    signal: AbortSignal.timeout(30000),
  });
  res.writeHead(upstream.status, {
    "Content-Type": upstream.headers.get("content-type") || "application/json",
    "Cache-Control": "no-store",
  });
  res.end(Buffer.from(await upstream.arrayBuffer()));
}

// Static files. A ready-made .gz next to a file (made by the Dockerfile) is sent when the browser
// accepts gzip; ETags let a returning player skip the big download when nothing changed.
function serveFile(req, res, url) {
  let path;
  try {
    path = decodeURIComponent(url.pathname === "/" ? "/index.html" : url.pathname);
  } catch {
    path = "";                         // a broken %-escape
  }
  if (!path || path.includes("\0")) {
    res.writeHead(400, { "Content-Type": "text/plain" }).end("Bad request");
    return;
  }
  // Inside WEB_ROOT only: the separator matters, or /app/web would also let through /app/web2.
  const file = normalize(join(WEB_ROOT, path));
  if (!file.startsWith(WEB_ROOT + sep) || !existsSync(file) || !statSync(file).isFile() || file.endsWith(".gz")) {
    res.writeHead(404, { "Content-Type": "text/plain" }).end("Not found");
    return;
  }
  const gz = /\bgzip\b/.test(req.headers["accept-encoding"] || "") && existsSync(file + ".gz") ? file + ".gz" : "";
  const stat = statSync(gz || file);
  const etag = `"${stat.size.toString(36)}-${Math.floor(stat.mtimeMs).toString(36)}${gz ? "-gz" : ""}"`;
  const headers = {
    "Content-Type": TYPES[extname(file)] || "application/octet-stream",
    "Cache-Control": "no-cache",
    ETag: etag,
    Vary: "Accept-Encoding",
  };
  if (req.headers["if-none-match"] === etag) {
    res.writeHead(304, headers).end();
    return;
  }
  if (gz) headers["Content-Encoding"] = "gzip";
  headers["Content-Length"] = stat.size;
  res.writeHead(200, headers);
  if (req.method === "HEAD") res.end();
  else createReadStream(gz || file).pipe(res);
}

// Sent with every response. The CSP doesn't limit where scripts and connections come from: the Glyph
// wallet (glyph-wallet.js) loads and talks to its own services, and a tighter list can't be checked
// without a real wallet sign-in. It does stop other sites framing the game (only FRAME_ANCESTORS may:
// this server and impz.club by default), plugins, and a page-injected <base> redirecting the files.
const FRAME_ANCESTORS = process.env.FRAME_ANCESTORS || "'self' https://impz.club https://www.impz.club";
const SECURITY_HEADERS = {
  "Content-Security-Policy": `frame-ancestors ${FRAME_ANCESTORS}; object-src 'none'; base-uri 'self'`,
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "strict-origin-when-cross-origin",
};

const server = createServer(async (req, res) => {
  for (const [name, value] of Object.entries(SECURITY_HEADERS)) res.setHeader(name, value);
  const url = new URL(req.url, "http://localhost");
  try {
    if (url.pathname === "/healthz") {
      res.writeHead(200, { "Content-Type": "application/json" }).end(JSON.stringify({ ok: true, online: countReady() }));
    } else if (url.pathname === "/api/imps" || url.pathname === "/api/profile") {
      if (overLimit("api", addressOf(req), API_PER_MIN)) {
        res.writeHead(429, { "Content-Type": "application/json", "Retry-After": "60" }).end(JSON.stringify({ error: "too many requests" }));
        return;
      }
      await proxy(req, res, url);
    } else {
      serveFile(req, res, url);
    }
  } catch (error) {
    console.error(error);
    if (!res.headersSent) res.writeHead(502, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ error: String(error.message || error) }));
  }
});

const wss = new WebSocketServer({ server, path: "/ws", maxPayload: 64 * 1024 });   // a save is the biggest message

wss.on("connection", (ws, req) => {
  if (players.size >= MAX_PLAYERS) {
    ws.send(JSON.stringify({ t: "full", max: MAX_PLAYERS }));
    ws.close(1013, "full");
    return;
  }
  // One person can't fill the room or flood it with reconnects.
  const ip = addressOf(req);
  let fromHere = 0;
  for (const o of players.values()) if (o.ip === ip) fromHere++;
  if (fromHere >= MAX_PER_IP || overLimit("ws", ip, CONNECTS_PER_MIN)) {
    ws.close(1008, "too many connections");
    return;
  }
  const p = {
    ip, ws, id: nextId++, ready: false, mayChat: false, maySignIn: false, name: "", guest: true, wallet: "", look: { ...BASE_LOOK },
    world: "hub", pos: [0, 0, 0], yaw: 0, moving: 0, dirty: false, alive: true, window: Date.now(), count: 0,
  };
  p.name = guestName(p.id);
  players.set(p.id, p);
  setTimeout(() => {
    if (!p.ready && !p.greeting && players.has(p.id)) ws.close(1008, "no hello");
  }, HELLO_WITHIN_MS);
  ws.on("pong", () => (p.alive = true));
  ws.on("message", (data) => {
    const now = Date.now();
    if (now - p.window > 1000) {
      p.window = now;
      p.count = 0;
    }
    if (++p.count > MAX_MSGS_PER_SEC) {
      ws.close(1008, "too many messages");
      return;
    }
    let msg;
    try {
      msg = JSON.parse(String(data));
    } catch {
      return;
    }
    if (msg && typeof msg === "object") onMessage(p, msg).catch((error) => console.error(error));
  });
  ws.on("close", () => {
    players.delete(p.id);
    for (const w of Object.values(p.waits || {})) clearTimeout(w.timer);
    flushSave(p).catch((error) => console.error(error));          // a save still waiting its turn is written now
    if (p.strikes) console.log(`#${p.id} ${p.name}: ${p.strikes} moves pulled back (too fast)`);
    if (p.ready) {
      broadcast({ t: "leave", id: p.id });
      broadcast({ t: "online", n: countReady() });
      console.log(`leave #${p.id} ${p.name} (${countReady()} online)`);
    }
  });
});

// Drops players whose connection died without saying goodbye (closed laptop, lost Wi-Fi).
setInterval(() => {
  for (const p of players.values()) {
    if (!p.alive) {
      p.ws.terminate();
      continue;
    }
    p.alive = false;
    p.ws.ping();
  }
}, 20000);

server.listen(PORT, () => {
  console.log(`Club Impz beta on http://localhost:${PORT} (multiplayer on /ws)`);
  console.log(store ? `Saves of signed-in players are kept in ${store.kind}.` : "Server saving is off: games keep their saves on the device.");
  if (!existsSync(join(WEB_ROOT, "index.html"))) console.warn(`No web build at ${WEB_ROOT} yet: run \`npm run export\` in web-wallet.`);
});
