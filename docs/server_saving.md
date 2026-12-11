# Saving on the server

| Status | Last pass | Depends on |
|---|---|---|
| Draft | Claude, at Chundle's request, 2026-12-11 | ACCOUNTS-AND-DATA (sections 8–10), BUILD-ROADMAP M6, xp_system section 7 |

> Labels: **Decided** (in `DECISIONS.md`) · **Proposed** (Claude's suggestion) · **Open question**. Everything here is **Proposed** unless it cites a D-number.
>
> **This repo is public.** Never paste wallet addresses, usernames or real save rows into it.

**Purpose:** move a signed-in player's progress off their device and onto the server, in steps, so it follows them to any device and can't be edited at will. This is BUILD-ROADMAP milestone M6. Step 1 is built.

## 1. Where it fits

- **Accounts.** The game signs players in with the website's account: Glyph, then "Sign in with your wallet" (impz.club `profiles`, keyed by wallet). The game server already checks that session with impz.club (`checkAccount` in `game-server/server.mjs`). So a save is keyed by the **checked wallet**. The email accounts in ACCOUNTS-AND-DATA sections 4 and 8 (D-041) aren't used; see section 6.
- **One database (D-043).** Saves live in the existing Supabase project, in a new `game_saves` table. Only the game server touches it, with the project's secret key, kept in Render's environment. Row-level security is on and there are no policies, so the public keys the website and the game use can't read or write it.
- **Guests** (not signed in) keep saving on their device, as before.

## 2. Step 1: the server keeps the copy (built)

The game still works out its own drops, XP and prices. What changes is who keeps the save and what it may claim.

**The flow.**
1. After sign-in the server sends the wallet's save: `{t: "cloud", wallet, rev, data}`. `rev` counts accepted saves; `data: null` means there's none yet.
2. The game decides which copy wins (`autoload/save.gd`, `on_server`). The save file remembers which wallet and which `rev` it was last in step with:
   - **Same wallet, same rev:** this device has the latest copy, plus any play since (offline, or while the server was away). It's sent up.
   - **Server has a newer copy, or this file is another wallet's:** the server's copy is loaded. The old file is kept as `user://save_backup.json`.
   - **No save on the server, and this file is a guest's:** this device's progress is **claimed** by the wallet.
   - **No save on the server, and this file is another wallet's:** the new wallet starts fresh. Progress never copies from one wallet to another.
3. After changes the game sends its whole save, `{t: "save", rev, data}`, **one at a time**: it waits for `saved` (the new rev) or `save_refused` (why, plus the server's copy, which it loads and says so). The server writes at most one save every 2 s per player, and writes a waiting one when the game closes.
4. Signing out, or losing the connection, turns server saving off until the next sign-in. The device file keeps working throughout as the offline copy.

**What the server refuses.**
- **Stale:** `rev` isn't the copy the server has, so an older window can't overwrite a newer one. With one game per player (the server closes the older window), this only happens when two devices play offline.
- **Too fast:** a save that gained more than play could earn in the real time since the last accepted one (section 3).
- **Malformed:** a different save version, negative or huge counts, or over 48 KB.

**TEST buttons.** The inventory's TEST row (+1000 coins, unlock all tools…) is hidden while the server keeps the save, because the server would refuse the jump. Guests still have it.

## 3. The budgets

Each kind of progress has a **budget**: it refills with real time since the last accepted save, up to a ceiling, and every gain spends it. Stockpiling and selling later is fine, and so is playing a while offline. An edited save can't jump far.

| Budget | Refills | Holds (full) | Why that rate |
|---|---|---|---|
| Skill XP (the five skills added up) | 25 a second | 6 hours (540,000) | The fastest gather is about 2.2 XP a second (Stellarite logs: 2,160 XP over 1,000 s; Voidstone with a Stellarite pickaxe: 2.0). Even if every gather also gave its rare drop (×3), rested (×2) and every holder bonus (×1.21 under D-149), that is about 16 a second. |
| Player XP (lifetime) | 3 a second | 24 hours (259,200) | 1 a second gathered and 1 more for a rare drop (D-121) is 2. Processing pays in a burst but its items took ten times as long to gather. Each **new first craft** brings its own 4,500 (D-143's most: 500 × 9). |
| Worth | 5 a second | 24 hours (432,000) | **Worth = coins + every item at the merchant's price** (`godot-game/data/prices.json`). Selling only moves worth from items to coins; buying loses some. New worth comes from gathering (the merchant pays 2 × tier for a raw item, TEST), smelting (+25%), battles (at most 100 a win) and the dig (at most 60 a reset). |

- **First save:** a wallet's first save may bring 20 full budgets of progress (the device's TEST progress from the beta). It is marked in the record (`meta.claimed`, with its totals), so it can be checked or reset before coins are worth anything. After it the budgets start full, as if the player had been away a day.
- **Losses** are always allowed. They only hurt the player.
- **Prices** come from the game: `tests/test_prices.tscn -- --write` writes `prices.json` from `GameData.sell_price`, and the test fails without the flag if the file is out of date.

## 4. What step 1 doesn't do yet

Honestly, step 1 stops casual save editing, not a determined cheater.

- **The server doesn't decide drops.** Inside the budgets an edited save can still gain up to a budget's worth a day: a few times what a player who never stops could earn.
- **Items aren't checked one by one,** only their total worth. Tools, quests, the stable and looks aren't checked.
- **Energy** is still kept on the device (`Inventory.ENERGY_FILE`), and the 00:00 and 12:00 UTC reset is checked there.
- **Holder bonuses** are still worked out by the game from what impz.club returned (`holder_progress.md` moves the count to the server).

Because of that, coins and items saved this way are still **TEST**. They shouldn't be tied to anything worth money (impz.club coins, mint tokens) until step 3.

## 5. The next steps

1. **Step 2, the server decides gathers.** The game says "I gathered at node X with tool Y". The server checks that the tool can, the node's timer and the player's position (it already has positions from multiplayer), then rolls the drop, gives the XP and keeps both. That needs the ore, tree, fish, plant and animal tables on the server, exported from `GameData` like `prices.json`. Energy and its reset move to the server here too.
2. **Step 3, the merchant, crafting and the stable on the server.** Selling, buying, smelting and crafting become server calls. Then the save the game sends no longer carries items, coins or XP, only settings and looks, and the budgets retire.
3. **Then** mint tokens (D-040, D-045) can be rolled on the server.

## 6. Mismatches with other docs

- **ACCOUNTS-AND-DATA sections 4, 8 and 10** describe email accounts (D-041) and a `game` schema with tables per item, tool and coin. The game now signs in with the website's wallet account instead (`supabase/scripts_to_run/README.txt`: "don't run" the game schema). This doc keys saves by wallet and keeps one JSON save per wallet for step 1. Whether D-041 still stands is for the user to say; this doc doesn't change it.
- **ACCOUNTS-AND-DATA section 9** says the server decides every drop. Step 1 doesn't yet; step 2 does.

## 7. Open questions

1. **The beta's TEST progress at launch:** keep what players claimed from their devices, or reset everyone (the claim marks make either easy)?
2. **The budget rates** are set high on purpose so honest play is never refused. Watch the server log for `save refused (too_fast_…)` after launch and tighten them.

## Turning it on

1. Run `supabase/scripts_to_run/03_game_saves.txt` once in the Supabase SQL editor.
2. In Render, open the game server's **Environment** and add `SUPABASE_URL` (the project URL) and `SUPABASE_SERVICE_KEY` (the project's **secret** key). Never put that key anywhere else.
3. Redeploy. The log says `Saves of signed-in players are kept in supabase.`

Until then the server logs `Server saving is off` and nothing changes for players.

## Pass history
| Pass | Change |
|---|---|
| Claude, 2026-12-11 | Doc created at Chundle's request ("begin server side saving"). Step 1 built: `game-server/saves.mjs`, `autoload/save.gd` (`on_server`), the `game_saves` table script, tests `game-server/test/saves.mjs` and `tests/test_cloud_save.tscn`. Status Draft. |
