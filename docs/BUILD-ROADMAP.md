# IMPLINGZ: build roadmap

> Claude: read `docs/CLAUDE.md` before working from this file. Code changes still follow the root `CLAUDE.md`: a `staging/` branch and a draft PR for every change.

This file tracks the **playable game** in this repo: what is built, what is in review, and what comes next. The design docs are tracked in [ROADMAP.md](ROADMAP.md).

> **Engine change (D-037, 2026-10-20).** The game is now built in **Godot**. M0 to M5 below were built in the Three.js test and stay as the record of what was proved. The Three.js test itself was removed on 2026-10-22 (D-113); it is in the git history before that date. The Godot rebuild is planned as milestones G0 to G8 in [GODOT.md](GODOT.md#4-what-carries-over-from-the-threejs-test-proposed-order) (**Proposed**). M6 and M7 become G6 and G7, and their design is now in [ACCOUNTS-AND-DATA.md](ACCOUNTS-AND-DATA.md).

## Rules

- **Build only what is decided.** A step can use a rule only if it is in `DECISIONS.md`. If a step needs something that isn't decided, it is **Blocked**, and the blocking question goes to the design roadmap. Test values are fine, but label them as test values in the code and the PR, as the energy refill was.
- **The design wins over the prototype.** If the game and a design doc disagree, the doc is right, and the gap is listed under [Gaps](#gaps-between-the-game-and-the-design).
- **One milestone at a time.** Finish or park the current one before starting the next.
- Update this file in the same PR as the change it describes.

**Statuses:** `Done` (merged to `main`) · `In review` (open PR) · `Next` · `Blocked` (waiting on a decision) · `Later`.

The milestone order below is **Proposed**. You can reorder it.

---

## Milestones

| # | Milestone | Status | Waiting on |
|---|---|---|---|
| M0 | Walk scene | Done | n/a |
| M1 | First mining loop | Done | n/a |
| M2 | Inventory and energy | Done | n/a |
| M3 | All ten ores in the scene | Done | Drawn sprites for pickaxes 4–10 (veins 3–10 built in Godot, 2026-10-22) |
| M4 | Gems | Done | n/a |
| M5 | Smelting and pickaxe crafting | Done, on test values | Superseded: G2–G5 rebuilt it in Godot on the decided rules (D-054 to D-060), and wood hilts come from planks (D-107). |
| G2–G5 | Godot: mining, energy, inventory, furnace and blacksmith | Done | PR #36, merged 2026-10-22. Built on the decided rules (D-054 to D-060), not the D-013 test values. See GODOT.md section 4. |
| Gathering | Godot: foraging, hunting (taming, stable, tracking), lumbering, fishing | Done | PR #38, merged 2026-10-22. Decided rules (D-022 to D-035, D-061 to D-072, D-105 to D-112). |
| TEST systems | Godot: merchant, battles, treasure dig | Done, on TEST values | PR #38, merged 2026-10-22. Built from Proposed rules with TEST numbers at the user's request (2026-10-22). Not decisions. |
| Wild nodes | Godot: ore veins and plants spread across the open world | In review, TEST layout | Asked for on 2026-10-30. Where wild nodes grow, how many, and which tiers grow where are not decided. |
| Tool parts | Godot: parts, workbench, re-haft, take apart, inlays | In review, TEST layout | PR #113 (2026-11-22). Built from D-125 to D-136, which J00BA hasn't agreed yet; E1, the part ids and the merchant not selling parts are Proposed. The workbench stood only in the test landscape until the hub's worked (TOOL-CRAFTING-ROADMAP B2). |
| Hub stations | Godot: the hub's anvil, workbench, furnace, sawbench, tanning rack and drying rack open the crafting menu (E) | In review | Stacked on PR #115 (2026-11-22). The props were already placed in the crafters' yard (`data/hub_town.json`); `hub_town.gd` STATIONS gives each one a marker for `shop_keeper.gd`. Test: `tests/test_hub_stations.tscn`. The tool rack (D-136) isn't built yet. |
| Skill and player XP | Godot: XP from gathering, processing and first crafts; skill levels gate tools; prestige; rested XP | In review, TEST | `autoload/progress.gd`, built from `xp_system.md` (D-121 to D-123, D-141, D-143). Saved on the device until the server grants XP (M6). Rested time counts pauses of 10 minutes or more (D-148). UI (stacked PR): XP drops, the HUD level and XP bar, level-up toasts and sounds, the profile's Stats tab with a Prestige button (`xp_system.md` section 6). Test: `tests/test_progress.tscn`. |
| Live fishing | Godot: fishing spots on the resource world's water, cast, nibble, bite and land | In review | Stacked on PR #116 (2026-11-22). 24 spots on the five waters with the fish of `resource_gathering.md` 7.3 (Proposed), the section 7.2 catch times, the reel's bite window (D-135, W = 1.5 s, Proposed) and the pearl roll under the ×2.5 cap. E or F (D-147). Test: `tests/test_fishing.tscn`. Not built: shoal events (tiers 9 and 10), fishing XP, the campfire in the live world, other players seeing the line. |
| Jester's promo | Godot and game server: post about Club Impz on X for a Daily Crate Key, once per reset | In review | D-150 (2026-12-12), stacked on PR #136. `ui/jester_menu.gd` (link the @handle, Post on X, paste the link, claim); `game-server/promo.mjs` checks the post with X's public oEmbed lookup and follows its t.co links, and `server.mjs` puts the key in the server save (or, with no save store, the game adds it and the claim is kept in memory until the server restarts). Test: `game-server/test/promo.mjs`. Needs server saving on in Render for claims to survive restarts. |
| Imp animation | Godot: walk, run, idle, jumps, smoother swings with hit-stop, fishing poses | In review | Stacked on PR #117 (2026-11-22). All in code on the shared rig (`imp_visual.gd`); other players' Imps get the same motion. Hit-stop and Reduce motion are D-137; the gait, idle and follow-through are Proposed. J00BA, who built the animations, hasn't agreed yet. Test: `tests/test_imp_animation.tscn`; pose sheet: `tests/anim_sheet.tscn`. Not built: blinks (no lid art), the bow, station loops (D-138), other players seeing swings (D-140). |
| M6 | Saving and accounts (Godot G6) | In review | Step 1 built (2026-12-11, `server_saving.md`): the game server keeps a signed-in wallet's save, refuses stale saves and gains faster than play allows. Off until the `game_saves` table and Render's Supabase settings are added. Next: gathers decided on the server (step 2), then the merchant and crafting (step 3). |
| M7 | Imps and the NFT (Godot G7) | Later | Upload the Imp `.glb` files somewhere the game can load them; the basic Imp's texture (ACCOUNTS-AND-DATA, questions 5–6) |
| Later | Skirmish, games, trade, shared chat | Later | Design docs 03–05 |

---

### M0: Walk scene: Done
- [x] Platform, character, walk cycle, third-person camera (drag to look, scroll to zoom)
- [x] Ore rocks with collision (PR #4)
- [x] Jump, and an emote panel with six emotes (PR #5)

### M1: First mining loop: Done
- [x] Pickaxe model from Blender, with Stone, Bronze and Iron sprite skins (PR #7)
- [x] Mine a rock with F: three swings, then the rock breaks (PR #7)
- [x] Game HUD: coins and energy display, profile, global chat panel, settings, menus moved to the centre (PR #8)
- [x] 48×48 item art for all ores, ingots, gems and prestige icons (PR #9, D-005)
- [x] Copper ore vein placed in the scene (PR #11)
- [x] Copper vein gives 1 copper ore and costs 5 energy. Veins grow back after 10 seconds (PR #12, D-007)

### M2: Inventory and energy: Done
- [x] Inventory menu: a 6×8 grid. Pickaxes first (click one to hold it), then mined items with counts. The top-left slots show only the held tool. (PR #13, D-008)
- [x] Every mine costs 5 energy. Energy resets to 100 at 00:00 and 12:00, with no slow refill. Saved in the browser. (PR #13, D-008, D-009)
- [x] Soil floor texture, square profile picture, chat width lined up with the HUD (PR #13)
- **Decided since (D-057):** the reset is at 00:00 and 12:00 UTC for every player. The Godot build resets at UTC (G4).

### M3: All ten ores in the scene: Done
Decided: the ten tiers and the ore each gives (D-005, D-010), and which pickaxe mines which ore (D-006, D-011).
- [x] Tin gives 1 tin ore, the same as copper (D-010).
- [x] A vein for each of tiers 3–10 (Iron to Stellarite), with a name tag that shows as you walk up. **Test art:** each is the copper vein, with its rock and crystals recoloured from the ore's picture. Drawn models for each tier can replace them later.
- [x] The floor is now 16 m across (was 10 m) to fit them. Low tiers sit near the start, high tiers around the edge. Copper has a second vein. **Test layout.**
- [x] A pickaxe mines its named ore and every ore below (D-011). The prompt says which pickaxe you need, for example "Needs a Bronze pickaxe".
- [x] Skins for all ten pickaxes. Steel to Stellarite are **placeholders**: their sprites are the iron sprite recoloured with each ingot's colours.
- [x] Every pickup shows a short "+1 Iron ore" line.

### M4: Gems: Done
- [x] Mining an ore sometimes also gives its gem: 10% for Tin, down to 1% for Stellarite (D-012). Gem pickups are highlighted.

### M5: Smelting and pickaxe crafting: Done, on test values
Decided: what each crafted pickaxe costs in ingots (D-006). Test values until you decide the rest (D-013).
- [x] Furnace in the scene: F opens it. **Test recipe:** 2 ore make 1 ingot. Coal can't be smelted.
- [x] Blacksmith's anvil in the scene: F opens it. Crafts each pickaxe for the D-006 ingots exactly. Shows what you have and what you need. **Test:** the blacksmith supplies the hilt.
- [x] Players start with only the Stone pickaxe. Crafting adds a pickaxe and puts it in your hand. Q cycles the pickaxes you own.
- [x] **Test tools** in Settings, so reviewers can try every tier quickly: refill energy, +20 of every ore, unlock all pickaxes. Removed from the inventory on 2026-12-12 (the functions stay in `inventory.gd` for the automated tests).
- [x] Replace the test values with the decided rules (done in Godot, G5): ore per ingot by tier (D-054), Coal as fuel (D-055), Void and Cosmic hilts from ingots and a gem (D-058), double gem chance with the Stellarite pickaxe (D-059), Titanite ingots for the Titanite pickaxe (D-060). Wood hilts stay free as a test until lumbering exists.

### Mining: what's left after M5
Everything decided for mining is built in Godot: D-054 to D-060 (G5), wood hilts from planks (D-107), and every vein but Copper drawn in code (`godot-game/gathering/vein_art.gd`). What's left:
- Drawn sprites for the Steel to Stellarite pickaxes.
- The energy reset at 00:00 and 12:00 UTC (D-057) is checked on the device; the server should check it (M6).
- Saving on the server rather than the device (M6).

### M6: Saving and accounts: In review, offline
- [x] Keep the inventory between visits: items, tools, coins, rows and the stable are saved on this device by the `Save` autoload (**TEST**: the player can edit the file; the server keeps the real copy once connected).
- [x] `Api` autoload: Supabase sign-up, log-in, session refresh and server function calls over HTTPS. Offline while `godot-game/config/supabase.cfg` is empty. Tested against a local mock of Supabase.
- [x] Account section in the Profile menu (email and password, D-041).
- [x] `supabase/migrations/…_game_schema.sql`: the section 8 tables with read-own-rows RLS, a player row made at sign-up, `load_state()` and `username_free()`. **Not applied.**
- [ ] Connect the Supabase project (expose the `game` schema, put the URL and anon key in the config).
- [x] **Step 1 (`server_saving.md`, Proposed):** a signed-in player's save is kept by the game server under their checked wallet (`game-server/saves.mjs`, Supabase `game_saves` or a local folder). Stale saves and saves that grow faster than play allows (skill XP, player XP, worth) are refused. `Save.on_server` picks which copy wins. Tests: `game-server/test/saves.mjs`, `tests/test_cloud_save.tscn`. **Off** until `03_game_saves.txt` is run and Render has `SUPABASE_URL` and `SUPABASE_SERVICE_KEY`.
- [ ] Steps 2 and 3, server functions for every write: gather (drops and mint tokens rolled on the server), sell, craft, refill, the energy reset. Then the game stops trusting its own save.
- [x] Coins on the HUD: earned and spent at the TEST merchant, battle board and dig, saved on the device.
- **Decided since (D-041 to D-043):** player data lives in the shared Supabase database, with email accounts and a linked wallet. Saving is done by server functions (ACCOUNTS-AND-DATA, sections 7–8).
- **No longer blocked on design.** The current tables are recorded in ACCOUNTS-AND-DATA, section 3. The claim is saved by Supabase and staking is finished (D-050). It waits for the Godot rebuild.

### M7: Imps and the NFT: Blocked
- [ ] Use the player's Imp as their character, and anything else the NFT does in the game.
- **Decided since (D-038):** holders play as their Imp. The model is loaded at runtime (ACCOUNTS-AND-DATA, section 4).
- **Decided since (D-048):** Robinhood Chain now, ApeChain later. The ownership check reads both during the move.
- **Decided since (D-049, D-050):** non-holders play as a basic Imp. The Robinhood Chain contract is known.
- **Since:** Imp models are referenced in the metadata (MML) and kept locally as `.glb`. The basic Imp needs only its texture.
- **Waiting on:** uploading the `.glb` files to Supabase Storage (D-051) and the basic Imp's texture. Not a design blocker any more.

### Later
- Skirmish, games and trade: drafted in 03–05 on 2026-10-21. Their smallest first versions are the starting points: wild battles (05), the daily treasure dig (D-096) and the market board (04). Everything new is built in Godot (D-087).
- Shared chat and emotes: built in the Three.js test, not rebuilt in Godot yet. Chat needs the server.
- Potions and farming: not decided enough to build (D-065, D-066). The other gathering skills are built.

---

## Gaps between the game and the design

These are known differences. They don't need a fix until their milestone comes up.

| Game today | Design | Milestone |
|---|---|---|
| Items, tools, coins and the stable are saved on the device (TEST), not on the server | The server keeps them and decides every change (ACCOUNTS-AND-DATA, section 9) | M6 |

---

## Log

| Date | Change |
|---|---|
| 2026-10-12 | Build roadmap created from `main` at `da2a51a` and open PR #13. |
| 2026-10-12 | PR #13 merged: M2 marked Done. Energy gap rows removed. |
| 2026-10-13 | PR #16: M3, M4 and M5 built from D-010 to D-013 and moved to In review. Mining's remaining open items listed. |
| 2026-10-13 | PR #16 merged: M3, M4 and M5 marked Done (M5 still on the D-013 test values). |
| 2026-10-20 | Engine moves to Godot (D-037). Godot milestones G0–G8 proposed in GODOT.md. M6 and M7 now wait on specific questions in ACCOUNTS-AND-DATA instead of the overview. Later: browser game (D-046), so the Godot project must switch to the Compatibility renderer; chain recorded (D-048). |
| 2026-10-21 | Mining rules decided (D-054 to D-060): M5's test values can now be replaced, except wood hilts. Gaps updated. |
| 2026-10-21 | Design session: skirmish, games, trade, lumbering and fishing decided. New rules are built in Godot, not the Three.js test (D-087). |
| 2026-10-22 | Godot G2–G5 built in `game/`: the mining loop, energy (UTC reset, D-057), inventory, and the furnace and blacksmith on the decided rules. In review. |
| 2026-10-22 | Three.js web test removed (D-113). The game is only the Godot project in `game/`. |
| 2026-10-22 | Foraging, hunting, lumbering and fishing built in Godot on the decided rules; wood hilts now from planks (D-107). The user asked for playable TEST versions of the merchant, battles and treasure dig too; their rules are Proposed and their numbers TEST. In review. |
| 2026-10-22 | PRs #36 (G2–G5), #37 (remove Three.js) and #38 (gathering and TEST systems) merged to `main` (backup tag `backup/main-20261022-1152`). G2–G5, Gathering and TEST systems marked Done. |
| 2026-10-22 | Renderer switched to Compatibility (D-046). Sun 1.2 → 0.5 and exposure 0.8 so the scene doesn't clip to white. Water shader remaps depth for Compatibility. |
| 2026-10-22 | First web export (no threads): it runs in Chrome on WebGL 2. 138 MB (about 65 MB gzipped), mostly 2048 px textures. Shrinking it is Proposed in GODOT.md section 3. |
| 2026-10-22 | Poses retuned from side and back captures. The pickaxe and axe now rise beside the head on the right (overhead, the big head hid them). The bow stays upright when raised and is held out to the left. |
| 2026-10-22 | Art: veins for tiers 3–10 built in code in the Stylized Ore look, each tier with its own shape (`gathering/vein_art.gd`). 48×48 icons for all sickles, axes, bows and rods and the four hilts (`sprites/build_tool_icons.py`). Plants, trees, animals and the 3D tool models are still TEST art. |
| 2026-10-22 | G6 built offline-ready: `Api` (Supabase Auth and server function calls), a TEST device save, the Profile menu's account section, and the `game` schema SQL (not applied). Typing in a text box no longer moves the Imp. |
| 2026-10-30 | Wild nodes (**TEST layout**): about 150 ore veins in outcrops of 2–4 and 350 plants in patches of 3–6 across the open world, outside the gathering sites. The same world on every load (seeded from the world seed). Tiers rise with distance from the middle: tiers 1–2 near the start, every tier by the map edge, and each tier up rarer. Ores stay out of the flat plains; ferns, leafy plants and mushrooms grow only in the woods. Each vein is one of four shapes of its ore, and every node has its own size and turn. Gathering, energy and respawn are the decided rules. |
| 2026-10-30 | The repo moved to **club-impz** (D-117): the game is now in `godot-game/`, the source art in `godot-game/assets/*/source/`. The Tin vein is drawn in code, because the old Tin model's source is unconfirmed and this repo is public. Earlier PR numbers in this log are COLLAB_IMPZ's. |
| 2026-10-30 | Pass 5 review: stale lines about the Three.js test, test values and wood hilts brought up to date; three Gaps rows removed because the Godot build closed them. |
| 2026-10-30 | Menus and HUD redrawn as pixel art (D-015): every window, slot, button and bar is a small pixel picture drawn in code (`ui/ui_kit.gd`) at 3 screen pixels per art pixel: a bevelled gold frame with corner studs, recessed slots (gold for the held tool), raised buttons with a lip, shaded bars, key caps, gold titles over a rule. Coin and energy icons on the HUD. The font is Pixelify Sans (SIL Open Font Licence, `ui/fonts/`), and 2D textures default to nearest filtering so the pixels stay sharp. The style choices are **Proposed**. |
| 2026-11-22 | Tool parts built (PR #113, stacked on #112): 57 part items made at their stations, the workbench with one Craft button and a shopping list, re-haft, take apart, gem and pearl inlays, and one x2.5 cap on rare-drop boosts (D-125 to D-136). First headless test in the repo: `tests/test_tool_parts.tscn`. |
| 2026-11-22 | The hub's crafting stations work: E at the anvil, workbench, furnace, sawbench, tanning rack or drying rack opens the station menu, from any side of the prop (`hub_town.gd` STATIONS, `shop_keeper.gd` metas). The furnace, sawbench and racks are included so the anvil has ingots and planks to work in the live world. Headless test `tests/test_hub_stations.tscn` passes. |
| 2026-11-22 | Fishing in the live world (it was only in the test landscape). `resource_landmarks.gd` places 24 spots a short way out from flat shore: 4 each on the river, the swan pond, the frost pool and the watering hole, 8 in the swamp. With a rod in hand, E or F casts (D-147); the bar fills over the section 7.2 time (30 s for a minnow, give or take 15% so bites don't feel mechanical), the float twitches twice as a warning, then dips. E or F inside the window (D-135) lands the fish and the Imp casts again; a miss drops the bar to half. The user left the catch times to Claude ("chill and natural"): the doc's times, the same pace as the live mining, with `--fish_time=5` for quick tries. Like live mining, fishing spends no energy yet. New sounds (`build scripts/make_fishing_sounds.py`). Headless test `tests/test_fishing.tscn` passes. |
| 2026-11-22 | The Imp moves more fluidly (`imp_visual.gd`, at the user's request). Before, only the thighs, arms and chest moved, the bounce ran on its own clock, and swings snapped in and out. Now: one gait clock drives the hips, knees, arms, elbows, bounce, squash and footstep sounds, and blends a walk into a run (longer strides, pumping arms, a lean; the hips sink so the feet stay planted). Standing, the Imp breathes, glances around and sways its tail. The head leads into turns, the body banks and the tail follows through on springs. Jumps tuck the legs; landings squash. Swings start from the current pose, follow a smooth curve through their keys, hold 50 ms on each strike (D-137, off with the new Reduce motion setting) and blend back into the walk. Fishing gets held poses. The bob moved from `imp_player.gd` and `remote_imp.gd` into `imp_visual.gd`, so other players' Imps get all of it. Headless test `tests/test_imp_animation.tscn` passes, and so do the fishing, hub station and tool part tests. |
| 2026-12-05 | Skill and player XP built (`autoload/progress.gd`, TEST). Mining, chopping, fishing and the gathering spots call `Progress.add_gather`, processing calls `add_processing`, crafting calls `add_first_craft`. `GameData.skill_level()` now reads `Progress`, so the tool gates use real levels (`--levels=N` sets them for testing). Ores, gems and logs take their XP tier from the world's tables (`Mining.ORES`, `Lumbering.TREES`), because GameData's item tiers use the older ladder (Coal is tier 4 there). Rested time ignores pauses under 10 minutes (D-148). Without that, continuous gathering banked a little time between gathers and every gather was doubled. Headless test `tests/test_progress.tscn` passes, along with the four other tests. |
| 2026-12-05 | XP UI (`xp_system.md` section 6, TEST). The HUD's player card shows the prestige icon, "Lv 12" and a thin player XP bar (hover for the XP and any rested time). Every gather drops "+32 Mining XP" above the pickup lines, with "rested x2" while rested time lasts. Level-ups show a toast at the top centre that fades on its own: "Mining level 5" with "New recipe at the Blacksmith: Bronze pickaxe", a bigger one for a player level, level 50 and prestige, each with its own sound (`build scripts/make_level_sounds.py`). The profile's Stats tab now reads `Progress`: the player level and its bar, prestige, lifetime player XP, rested time, total level, the five skills, and a Prestige button at level 50 that takes two clicks. Not built: the `level_up_burst` effect, the level on name tags and the global chat milestone lines (they need the server). |
| 2026-12-11 | M6 step 1, saving on the server (`server_saving.md`, Proposed, at Chundle's request). The game server keeps a signed-in wallet's save. After sign-in it sends the save, and the game sends its save back after changes, one at a time. The server refuses a save made from an older copy (`rev`) or one that gained more skill XP, player XP or worth (coins plus items at `prices.json` prices) than real time since the last save allows. A guest's device progress is claimed by the first wallet that signs in with no save; another wallet's is never copied. The inventory's TEST buttons hide while the server keeps the save. Off until the Supabase table and Render settings are added. Tests `game-server/test/saves.mjs` (34 checks) and `tests/test_cloud_save.tscn` pass, with the other seven Godot tests and `npm test`. |
| 2026-12-11 | Holder progress, Claude's proposal in place of D-149's ladder (`holder_progress.md`, Proposed, at Chundle's request; D-149 stands until both agree). D-122's +5% stays. Steps by **settled** Impz: rested bank +20 min at 3, 10 and 50; skill XP +2.5% at 5, 25 and 100; no merchant steps. An Imp settles once the server has seen it in the wallet for 24 hours, so a set of Impz can't be passed between wallets. The game server reads the wallet's Impz after sign-in and every 10 minutes, keeps first-seen times in the save record and sends the count (`{t: "buffs"}`). The B menu shows held and settled Impz. Tests `tests/test_holder_buffs.tscn` and `game-server/test/saves.mjs` pass. |
| 2026-12-12 | Sword fighting and mob drops (D-151). With a sword in hand, a swing that lands hurts the mobs in front of the Imp (`scripts/player/mob_fighter.gd`): they flash red, are knocked back a little and show a health bar. At 0 they fall over and drop their hides and sometimes their trophy on the ground (5 energy, hunting XP), and come back after 45 s. Mobs have a solid body the player bumps into, the camera doesn't (layer 16). The hunting ladder is now the nine world mobs, so every hub recipe uses their items. Old saves convert (`GameData.current_id`). TEST icons recoloured from the old animals' (`build scripts/make_mob_item_icons.py`). `prices.json` rewritten. Hits are each player's own until the server keeps mobs. All seven Godot tests pass. |
| 2026-12-12 | Hunting by kills (D-152). `Progress.add_kill` counts each kill per mob kind (saved as `progress.kills`). The Hunting level comes from total kills (6 to level 2, 126 to 10), and the total is kept as Hunting's XP for the server's checks. A kill gives 5 player XP per tier, with no rested time or holder bonus. Hides no longer give Hunting XP. The HUD says "+1 Hunting kill" and the profile shows kills for Hunting. Tests: `test_progress` has 9 new kill checks. All seven Godot tests pass. |
