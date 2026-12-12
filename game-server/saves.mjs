// Saving on the server, step 1 (docs/server_saving.md, Proposed; BUILD-ROADMAP M6).
//
// A signed-in player's save is kept here, under the wallet impz.club checked (server.mjs identify), not
// only on their device. The game sends its whole save; the server keeps the copy and refuses one that
// is stale (another window saved since) or that gained more than play could earn in the real time since
// the last accepted save (BUDGETS). Step 2 moves the drops themselves here (ACCOUNTS-AND-DATA section 9).
//
// Where saves live (environment):
//   SUPABASE_URL + SUPABASE_SERVICE_KEY: the game_saves table (supabase/scripts_to_run/03_game_saves.txt).
//     The key is a server secret, set in Render's environment: never in the repo, the game or the website.
//   SAVE_DIR: one JSON file per wallet in that folder (local testing).
//   Neither: server saving is off and the game keeps its save on the device, as before.
import { mkdir, readdir, readFile, rename, writeFile } from "node:fs/promises";
import { readFileSync } from "node:fs";
import { join } from "node:path";

export const SAVE_VERSION = 1;               // Save.VERSION in the game
export const MAX_SAVE_BYTES = 48 * 1024;
const WALLET = /^0x[0-9a-f]{40}$/;
const BIG = 1e12;                            // no count, XP or coin total in a real save comes near this

// How much one save may gain, refilled by real time since the last accepted save (a token bucket), so
// stockpiling and selling later, or playing offline a while, are fine, but an edited save isn't.
// rate is per second; hours is how much it holds when full. Each rate is a few times the most a
// player could earn with every bonus (docs/server_saving.md section 3 has the sums).
export const BUDGETS = {
  skill_xp: { rate: 25, hours: 6 },          // the five skills added up
  player_xp: { rate: 3, hours: 24 },         // lifetime player XP, first crafts aside
  worth: { rate: 5, hours: 24 },             // coins plus items at the merchant's price
};
export const FIRST_CRAFT_MAX = 4500;         // D-143: 500 x the tool's place in its tree, 9 at most
// A wallet's first save may bring the device's TEST progress with it: this many full budgets. It is
// marked (meta.claimed) so it can be checked or reset before coins are worth anything.
export const CLAIM_BUDGETS = 20;

const cap = (kind) => BUDGETS[kind].rate * BUDGETS[kind].hours * 3600;
const isCount = (v) => Number.isSafeInteger(v) && v >= 0 && v <= BIG;
const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);

// The merchant's price per item id (godot-game/data/prices.json, written by tests/test_prices.tscn).
export function loadPrices(path) {
  try {
    const prices = JSON.parse(readFileSync(path, "utf8"));
    if (isObj(prices)) return prices;
  } catch (error) {
    console.warn(`No price table at ${path}: a save's worth counts coins only. (${error.message})`);
  }
  return {};
}

// The numbers the budgets look at, or a reason the save is malformed.
export function measure(data, prices) {
  if (!isObj(data) || data.version !== SAVE_VERSION) return { why: "bad_version" };
  const inv = data.inventory, prog = data.progress;
  if (!isObj(inv) || !isObj(prog)) return { why: "bad_save" };
  if (!isCount(inv.coins ?? 0)) return { why: "bad_coins" };
  let worth = inv.coins ?? 0;
  const items = inv.items ?? {};
  if (!isObj(items) || Object.keys(items).length > 2000) return { why: "bad_items" };
  for (const [id, n] of Object.entries(items)) {
    if (!isCount(n)) return { why: "bad_items" };
    worth += n * (Number(prices[id]) || 0);
  }
  const xp = prog.skill_xp ?? {};
  if (!isObj(xp) || Object.keys(xp).length > 20) return { why: "bad_xp" };
  let skill = 0;
  for (const v of Object.values(xp)) {
    if (!isCount(v)) return { why: "bad_xp" };
    skill += v;
  }
  const player = prog.lifetime_player_xp ?? 0;
  if (!isCount(player) || !isCount(prog.player_xp ?? 0)) return { why: "bad_xp" };
  const crafts = prog.first_crafts ?? [];
  if (!Array.isArray(crafts) || crafts.length > 500) return { why: "bad_xp" };
  return { skill_xp: skill, player_xp: player, worth, crafts: new Set(crafts.map(String)) };
}

// Can `data` replace the stored record `rec` (null: the wallet's first save)? `now` is unix seconds.
// Answers { ok: true, meta } (meta to store with it) or { ok: false, why }.
export function checkSave(rec, data, now, prices) {
  const size = Buffer.byteLength(JSON.stringify(data ?? null));
  if (size > MAX_SAVE_BYTES) return { ok: false, why: "too_big" };
  const next = measure(data, prices);
  if (next.why) return { ok: false, why: next.why };
  const meta = structuredClone(isObj(rec?.meta) ? rec.meta : {});
  const prev = rec ? measure(rec.data, prices) : null;
  // A first save (or a record without budgets) is checked against the claim allowance; after it the
  // budgets start full, as if the player had been away a day. Otherwise they refill by the time since.
  const first = !rec || !prev || Boolean(prev.why) || !isObj(meta.budget);
  const budget = { at: now };
  if (first) {
    for (const kind in BUDGETS) budget[kind] = cap(kind) * CLAIM_BUDGETS;
    if (!rec) meta.claimed = { at: now, skill_xp: next.skill_xp, player_xp: next.player_xp, worth: next.worth };
  } else {
    const secs = Math.max(0, now - (Number(meta.budget.at) || now));
    for (const kind in BUDGETS) budget[kind] = Math.min(cap(kind), (Number(meta.budget[kind]) || 0) + BUDGETS[kind].rate * secs);
  }
  const base = prev && !prev.why ? prev : { skill_xp: 0, player_xp: 0, worth: 0, crafts: new Set() };
  let newCrafts = 0;
  for (const id of next.crafts) if (!base.crafts.has(id)) newCrafts++;
  const gain = {
    skill_xp: Math.max(0, next.skill_xp - base.skill_xp),
    player_xp: Math.max(0, next.player_xp - base.player_xp - newCrafts * FIRST_CRAFT_MAX),
    worth: Math.max(0, next.worth - base.worth),
  };
  for (const kind in BUDGETS) {
    if (gain[kind] > budget[kind] + 0.5) return { ok: false, why: `too_fast_${kind}` };
  }
  for (const kind in BUDGETS) budget[kind] = first ? cap(kind) : budget[kind] - gain[kind];
  meta.budget = budget;
  return { ok: true, meta };
}

// --- settled Impz (docs/holder_progress.md, Proposed) ------------------------------------------------
// An Imp counts toward the holder steps once the server has seen it in the wallet for SETTLE_SECS, so one
// set of Impz can't be passed from wallet to wallet to buff each in turn. `seen` is {token id: first seen,
// unix seconds} from the record (meta.imps); `held` the token ids impz.club reads now. A token that left
// the wallet is forgotten, so it starts again if it comes back.
export const SETTLE_SECS = 24 * 3600;

export function settle(seen, held, now) {
  const next = {};
  for (const id of new Set((held || []).map(String))) {
    const at = Number(seen?.[id]);
    next[id] = Number.isFinite(at) && at > 0 ? Math.min(at, now) : now;
  }
  let settled = 0, nextIn = 0;
  for (const at of Object.values(next)) {
    const left = at + SETTLE_SECS - now;
    if (left <= 0) settled++;
    else nextIn = nextIn ? Math.min(nextIn, left) : left;
  }
  return { seen: next, impz: Object.keys(next).length, settled, next_in: nextIn };
}

// --- where the records live ---------------------------------------------------------------------
// A record is { rev, data, meta }. rev counts accepted saves (0 = none yet). put() writes only if the
// stored rev is still `expect`, so two servers (or two windows) can't overwrite each other's saves.

export function openStore(env = process.env) {
  if (env.SUPABASE_URL && env.SUPABASE_SERVICE_KEY) return restStore(env.SUPABASE_URL, env.SUPABASE_SERVICE_KEY, env.SAVE_TABLE || "game_saves");
  if (env.SAVE_DIR) return fileStore(env.SAVE_DIR);
  return null;
}

function checkWallet(wallet) {
  if (!WALLET.test(wallet)) throw new Error("bad wallet");
}

export function fileStore(dir) {
  const path = (w) => join(dir, `${w}.json`);
  const get = async (wallet) => {
    checkWallet(wallet);
    try {
      return JSON.parse(await readFile(path(wallet), "utf8"));
    } catch (error) {
      if (error.code === "ENOENT") return null;
      throw error;
    }
  };
  return {
    kind: `folder ${dir}`,
    get,
    // The wallet an X handle is linked to by the jester's promo (promo.mjs), or "".
    async walletOfHandle(handle) {
      let names = [];
      try {
        names = await readdir(dir);
      } catch {
        return "";
      }
      for (const name of names) {
        if (!/^0x[0-9a-f]{40}\.json$/.test(name)) continue;
        const rec = await get(name.slice(0, -5)).catch(() => null);
        if (rec?.meta?.promo?.handle === handle) return name.slice(0, -5);
      }
      return "";
    },
    async put(wallet, rec, expect) {
      checkWallet(wallet);
      if (((await get(wallet))?.rev ?? 0) !== expect) return false;
      await mkdir(dir, { recursive: true });
      const tmp = `${path(wallet)}.${process.pid}.tmp`;
      await writeFile(tmp, JSON.stringify(rec));
      await rename(tmp, path(wallet));
      return true;
    },
  };
}

// Supabase's REST API (PostgREST) with the service key. The table has row level security on and no
// policies, so the website's and the game's public keys can't read or write it; only this key can.
export function restStore(url, key, table) {
  const base = `${String(url).replace(/\/$/, "")}/rest/v1/${table}`;
  async function call(method, query, body, prefer) {
    const headers = { apikey: key, Accept: "application/json", "Content-Type": "application/json" };
    if (key.startsWith("eyJ")) headers.Authorization = `Bearer ${key}`;   // legacy JWT keys; sb_secret_ keys go in apikey only
    if (prefer) headers.Prefer = prefer;
    const res = await fetch(`${base}?${query}`, { method, headers, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(10000) });
    const text = await res.text();
    let data = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch {}
    return { status: res.status, data };
  }
  const fail = (what, r) => new Error(`${what}: Supabase answered ${r.status}${r.data?.message ? ` (${r.data.message})` : ""}`);
  return {
    kind: "supabase",
    async get(wallet) {
      checkWallet(wallet);
      const r = await call("GET", `wallet=eq.${wallet}&select=rev,data,meta`);
      if (r.status !== 200 || !Array.isArray(r.data)) throw fail("load", r);
      return r.data[0] ?? null;
    },
    // The wallet an X handle is linked to by the jester's promo (promo.mjs), or "".
    async walletOfHandle(handle) {
      if (!/^[a-z0-9_]{1,15}$/.test(handle)) return "";
      const r = await call("GET", `meta->promo->>handle=eq.${handle}&select=wallet&limit=1`);
      if (r.status !== 200 || !Array.isArray(r.data)) throw fail("handle lookup", r);
      return r.data[0]?.wallet ?? "";
    },
    async put(wallet, rec, expect) {
      checkWallet(wallet);
      if (!Number.isSafeInteger(expect) || expect < 0) throw new Error("bad rev");
      if (expect === 0) {
        const r = await call("POST", "select=rev", { wallet, rev: rec.rev, data: rec.data, meta: rec.meta }, "return=minimal");
        if (r.status === 201) return true;
        if (r.status === 409) return false;
        throw fail("save", r);
      }
      const r = await call("PATCH", `wallet=eq.${wallet}&rev=eq.${expect}`,
        { rev: rec.rev, data: rec.data, meta: rec.meta, updated_at: new Date().toISOString() }, "return=representation");
      if (r.status !== 200 || !Array.isArray(r.data)) throw fail("save", r);
      return r.data.length === 1;
    },
  };
}
