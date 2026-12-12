// The jester's promo (the user, 2026-12-12): a signed-in player posts about Club Impz on X and pastes the
// post's link in the jester's menu (godot-game/ui/jester_menu.gd); the server checks it and gives one Daily
// Crate Key, once per reset (00:00 and 12:00 UTC, like quests and energy).
//
// No X developer app or API key: the post is read through X's public oEmbed lookup (publish.x.com/oembed),
// which answers the author and the text of a public post. A claim needs a post that
//   - is by the X handle the player typed (the first good claim links that handle to the wallet for good,
//     and a handle can only ever be linked to one wallet, so one X account can't farm keys on many wallets),
//   - was posted since the last reset (its id carries the time it was posted),
//   - has the game's link (PROMO_LINK) in its text.
// Each wallet gets one claim per reset slot.

export const SLOT_SECS = 12 * 3600;                  // resets at 00:00 and 12:00 UTC
export const PROMO_LINK = (process.env.PROMO_LINK || "play.impz.club").toLowerCase();
export const PROMO_KEY = "rare_key";                 // the Daily Crate Key (godot-game/autoload/game_data.gd)
const OEMBED = process.env.PROMO_OEMBED || "https://publish.x.com/oembed";   // tests point this at a stand-in
const HANDLE = /^[a-z0-9_]{1,15}$/;
const X_EPOCH_MS = 1288834974657n;                   // X post ids carry ms since this in their top bits

export const slotOf = (now) => Math.floor(now / SLOT_SECS);
export const nextReset = (now) => (slotOf(now) + 1) * SLOT_SECS - now;

// "@Name" or "name" -> "name", or "" if it can't be an X handle.
export function cleanHandle(text) {
  const h = String(text ?? "").trim().replace(/^@/, "").toLowerCase();
  return HANDLE.test(h) ? h : "";
}

// https://x.com/<handle>/status/<id> (twitter.com, mobile., query strings fine) -> { handle, id } or null.
export function parsePostUrl(url) {
  const m = String(url ?? "").trim().match(/^https?:\/\/(?:www\.|mobile\.)?(?:x|twitter)\.com\/([A-Za-z0-9_]{1,15})\/status(?:es)?\/(\d{6,25})(?:[/?#].*)?$/i);
  return m ? { handle: m[1].toLowerCase(), id: m[2] } : null;
}

// When a post was made, in unix seconds, from its id.
export function postTime(id) {
  return Number((BigInt(id) >> 22n) + X_EPOCH_MS) / 1000;
}

// Asks X's public oEmbed lookup for a post: { handle, html }, null if X says there is no such post, or throws
// if X couldn't be asked.
export async function lookupPost(handle, id, fetchImpl = fetch) {
  const post = `https://x.com/${handle}/status/${id}`;
  const res = await fetchImpl(`${OEMBED}?url=${encodeURIComponent(post)}&omit_script=1&dnt=true`, {
    headers: { Accept: "application/json" },
    signal: AbortSignal.timeout(10000),
  });
  if (res.status === 404 || res.status === 403) return null;          // deleted, private or never existed
  if (!res.ok) throw new Error(`X answered ${res.status}`);
  const data = await res.json();
  const author = String(data?.author_url ?? "").replace(/\/+$/, "").split("/").pop().toLowerCase();
  return { handle: author, html: String(data?.html ?? "") };
}

// Where a t.co short link leads (X wraps every link in a post in one), or "" if it can't be told.
export async function resolveShort(link, fetchImpl = fetch) {
  try {
    const res = await fetchImpl(link, { method: "HEAD", redirect: "manual", signal: AbortSignal.timeout(8000) });
    return String(res.headers.get("location") || "");
  } catch {
    return "";
  }
}

// Does the post's text carry the game's link? Either written out, or behind one of its t.co links.
export async function hasGameLink(html, resolve = resolveShort) {
  const text = String(html).toLowerCase();
  if (text.includes(PROMO_LINK)) return true;
  const shorts = [...new Set(String(html).match(/https:\/\/t\.co\/[A-Za-z0-9]{4,20}/g) || [])].slice(0, 4);
  for (const link of shorts) {
    const to = (await resolve(link)).toLowerCase();
    if (to.replace(/^https?:\/\//, "").startsWith(PROMO_LINK)) return true;
  }
  return false;
}

// Checks a claim's post. Answers { ok: true, handle, id } or { ok: false, why }:
// bad_handle, bad_link (not a post link), wrong_account, old_post (made before this reset), not_found, no_link.
export async function checkPost(handleText, url, now, lookup = lookupPost, resolve = resolveShort) {
  const handle = cleanHandle(handleText);
  if (!handle) return { ok: false, why: "bad_handle" };
  const post = parsePostUrl(url);
  if (!post) return { ok: false, why: "bad_link" };
  if (post.handle !== handle) return { ok: false, why: "wrong_account" };
  const at = postTime(post.id);
  if (at < slotOf(now) * SLOT_SECS || at > now + 120) return { ok: false, why: "old_post" };
  const found = await lookup(handle, post.id);
  if (!found) return { ok: false, why: "not_found" };
  if (found.handle !== handle) return { ok: false, why: "wrong_account" };
  if (!(await hasGameLink(found.html, resolve))) return { ok: false, why: "no_link" };
  return { ok: true, handle, id: post.id };
}

// Is there room for the key? A new kind of item needs a free slot: (8 rows + bought rows) x 6, as
// Inventory.slots() in the game.
export function hasRoom(data) {
  const items = data?.inventory?.items ?? {};
  if (Number(items[PROMO_KEY]) > 0) return true;
  const rows = 8 + Math.max(0, Math.min(4, Number(data?.inventory?.extra_rows) || 0));
  return Object.keys(items).length < rows * 6;
}

// Adds the key to a save's inventory (a copy). The game's save keeps items as { id: count } in pickup order.
export function withKey(data) {
  const next = structuredClone(data);
  next.inventory ??= {};
  next.inventory.items ??= {};
  next.inventory.items[PROMO_KEY] = (Number(next.inventory.items[PROMO_KEY]) || 0) + 1;
  return next;
}
