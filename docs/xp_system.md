# XP System

> Status: draft v1 · Owner: xpelicious · Last updated: 2026-11-22 (D-141 to D-144 folded in)
>
> How players earn XP, how it turns into skill levels, the player level and prestige, how levelling is shown, and how XP is kept safe on the server. This doc must agree with `game_direction.md`. Where the two differ, `game_direction.md` wins until it is updated.
>
> Every rule here is labelled. **Decided** means it is already in `game_direction.md`, `resource_gathering.md` or `DECISIONS.md`. **Proposed** is Claude's suggestion, waiting for the collaborators. **Open question** is not settled.

---

## 1. What is already decided

| Rule | Where it is decided |
| --- | --- |
| Every action earns **XP**, for the player level and for the matching skill. | `game_direction.md` section 5, step 5 |
| There are **two tracks**: the **player level** (1 to 50, with prestige) and five **skill levels** (1 to 100 each). | `game_direction.md` section 6 |
| The five skills are **Mining, Lumbering, Foraging, Hunting and Fishing**. | `game_direction.md` section 6.2 |
| At player level 50 a player **can choose to prestige**: the player level goes back to 1, the prestige icon goes up by one, and an **exclusive prestige badge** is awarded. Prestige resets **only the player level**. Skills, items and cosmetics are kept. | `game_direction.md` section 6.1 |
| Six prestige icons, `prestige_0.png` (new player) to `prestige_5.png` (max prestige), drawn by J00BA. | `game_direction.md` section 6.1 |
| Every skill uses the **same XP curve**: the RuneScape curve extended to level 100 (14,391,160 XP for level 100). | `resource_gathering.md` section 3 |
| Target pace: **level 100 in about 2.5 months of nonstop gathering**. | `resource_gathering.md` section 3.1 |
| XP per ore, per gem (double its ore) and per log. | `resource_gathering.md` sections 4 and 5 |
| Skill levels **unlock tool recipes** (bronze at 5, iron at 15 … stellarite at 90) through the skill tree. Resources have no level requirement; the tool is the only gate. | `resource_gathering.md` sections 2.1 and 2.2 |
| Battle animals have **their own XP and levels**, separate from the player. | D-091, `05-skirmish.md` |
| **Rested XP**: 10 minutes banked per hour away, up to 2 hours; double skill XP while it lasts (section 3.5). | D-141 |
| Skill-tree nodes from level 50 add **yield and drops, not speed** (section 4). | D-142 |
| First-craft XP counts the tool's **place in its tree** (section 3.2). | D-143 |
| This doc stays the XP doc; `XP-INTERPRETATION.md` holds the reasoning behind D-141 to D-143. | D-144 |

**What is built today (TEST, PR in review):** `godot-game/autoload/progress.gd` as section 8 describes, saved on the device until the server grants XP. Ores, gems and logs take their tier from the world's tables (`Mining.ORES`, `Lumbering.TREES`), not GameData's item tiers. D-141's "while away" means pauses of 10 minutes or more, not counting the gather's own seconds (D-148). Read literally, a nonstop gatherer banked a little time between every two gathers, so every gather was doubled. Section 6 is built (TEST) except the `level_up_burst` effect, the level on name tags and the global chat milestone lines, which need the server. Battle animals have XP on TEST numbers (`Stable.xp_to_next` is `50 × level`). The profile menu prompt (PR #57) shows player level, prestige and skill levels as TEST data only, because this system was not designed yet.

**Still open in the decided docs:** `resource_gathering.md` open question 1 asks how much **player level XP** each gather gives. Section 3.2 answers it (Decided, D-121).

---

## 2. What other games do

From Claude's knowledge of these games, not sources checked in this pass.

| Game | How XP works | Take for Club Impz |
| --- | --- | --- |
| Old School RuneScape | Every skill has its own XP and the same curve. XP drops float up as it is earned. **Total level** (all skills added up) is the main boast. Skill XP keeps counting past the max level, up to 200 million. | Per-skill XP with one curve (already decided). XP drops. Total level on the profile. XP that keeps counting at max level. |
| Call of Duty | A player level with **prestige**: reset to 1 for a new icon. Prestige gives looks, not power. | Prestige gives looks only (already decided). The prestige moment needs to feel big. |
| Stardew Valley | Few levels, each one shown with a full-screen "level up" card that lists what it unlocked. | Every level-up says **what it unlocked** ("New recipe: Iron pickaxe"). |
| Valheim | Skills lose XP when the player dies. | Never take XP away. Club Impz has no losing state for skills. |
| Minecraft | XP is a currency spent on enchanting. | **Don't.** XP is progress, never spent. Spending XP would make levels go down and blur the show-off value. |

---

## 3. Where XP comes from

### 3.1 Skill XP (Proposed)

- **Only gathering gives skill XP.** Mining a rock gives Mining XP, chopping gives Lumbering XP, and so on, using the per-resource values in `resource_gathering.md`. A gem gives its own XP on top (Decided, `resource_gathering.md` section 4.2).
- **Processing and crafting give no skill XP.** The 2.5-month pace in `resource_gathering.md` section 3.2 is worked out from gathering alone. Adding XP for smelting or sawing would make every skill faster than its target and the table would need redoing. Open question: whether that is wanted later.
- **A cancelled gather gives nothing** (walking away, starting another action).
- Foraging, Fishing and Hunting XP values wait for their tables (`resource_gathering.md` sections 6 to 8), and are set with the same method as section 3.2 there.

### 3.2 Player XP (Decided, D-121)

The sources and amounts in this section were accepted by the user on 2026-11-08.

The player level is the "how much have you played" track. Skills already show "how far have you progressed". So player XP is based on **time spent playing**, not on resource tier.

| Source | Player XP | Why |
| --- | --- | --- |
| A finished gather | **1 per second the gather took**, after tool and skill tree speed bonuses | About **3,600 per hour** for everyone, at every tier |
| A gem from that gather | The same amount again | A lucky moment should feel lucky on both bars |
| Processing (furnace, sawbench, any station) | **10% of the base gather seconds** of the raw items used, rounded down | Small, and capped by what was gathered, so it can't be farmed on its own |
| Crafting a tool for the **first time** | **500 × the tool tier** (bronze 1 … stellarite 8). Read by D-143: the tier is the tool's place in its tree (Bronze 1 to Stellarite 9, Ash Rod 1 to Voidwood Rod 9, Fox Bow 1 to Eclipse Dragon Bow 15). Once per tool per account, by Craft or Re-haft; remaking a tool you took apart pays nothing, and parts pay nothing | A milestone reward. Only the first craft of each tool counts, so crafting and selling tools can't be farmed |
| A challenge | Set per challenge in `challenges.md`. Suggested bands: easy 1,000, medium 5,000, hard 20,000 | Challenges pay once each |
| A battle (later update) | 100 for a win, 30 for a loss, for the **first 10 battles per energy reset** | Matches the 10-win coin cap (D-092) so battles can't replace gathering |

**Why seconds and not the resource's base time.** If player XP used the resource's base gather time, a stellarite pickaxe on coal (30s cut to 18s) would earn 6,120 player XP an hour, against 3,840 for mining stellarite itself. Top players would farm coal for their player level. Paying by real seconds makes every tier worth the same per hour, so players gather what's best for their skills.

**Nothing else gives XP.** No XP for chatting, emotes, logging in, walking, buying, selling or trading. Each of these can be spammed or bought. Coins never buy XP.

### 3.3 Holder XP bonus (Decided, D-122)

- **Imp holders get +5% skill XP.** Every skill XP gain from a gather, gems included, is multiplied by 1.05 and rounded down (coal 20 → 21, diamond 40 → 42).
- **Skill XP only.** Player XP, the player level and prestige are the same for everyone, so the main show-off track can't be bought.
- **Flat.** Holding one Imp gives the full 5%. More Impz, or a higher imp tier, add nothing.
- **Checked on the server**, from the wallet's held Impz (`owned_imps`, `ACCOUNTS-AND-DATA.md`) at the moment the gather is accepted. If the wallet no longer holds an Imp, the bonus stops. XP already earned is kept.
- Effect: Mining 100 takes about 71 days of nonstop play instead of 75.
- This supersedes D-085's "never more power" for this one bonus. The rest of D-085 stands.
- **D-149 (2026-12-10) adds Impz buffs on top:** +3.75% skill XP at 10, 40, 70 and 100 Impz, multiplied after the 5% (`holder_bonuses.md`). The 5% itself is unchanged.

### 3.5 Rested XP (Decided, D-141)

- **While away, a player banks rested time:** 10 minutes for every hour since their last gather, up to **2 hours** (full after 12 hours away).
- **Time away means a pause of 10 minutes or more** between gathers, not counting the gather's own seconds (D-148). Shorter pauses are play and bank nothing.
- **While rested time lasts, every gather gives double skill XP**, gems included. The gather's seconds come off the bank. One bank for all five skills.
- **Skill XP only.** Player XP stays at 1 per second (section 3.2).
- **Order:** base XP × 2 (rested) × 1.05 (holder, section 3.3), rounded down once.
- **Why:** a bot that never stops never banks anything, so the nonstop pace and the decided target don't move. A player on 2 hours a day gets all of them at double. The numbers are in `XP-INTERPRETATION.md` X1.
- **On the server:** the bank is worked out from the time of the last accepted gather, so the game never sends it.

### 3.4 Energy and XP (Decided, D-123)

- **Energy no longer limits gathering or XP.** A player can gather for as long as they like. Gather times (`resource_gathering.md`) set the pace.
- **Energy limits mint token rolls.** Energy stays at 100, resets at 00:00 and 12:00 UTC (D-057), and a gather spends 5 while there is energy left. Only a gather that spends energy can roll a mint token. That is at most 40 rolls a day, the same as before. At 0 energy, gathering still gives items and XP, with no mint token roll.
- **Why:** mint tokens claim real NFT mints, so they are the reward bots would farm. XP and items have no value outside the game.
- **Open question:** energy refills (D-075, D-076). Refilled energy never rolls mint tokens (D-076), and energy no longer limits gathering, so a refill now does nothing. It needs a new use, or it is removed from the merchant.

---

## 4. Skill levels (Proposed on top of the decided curve)

- **The curve is decided** (`resource_gathering.md` section 3). The full table is **generated in code from the formula**, once, and the game and the server use the same function.
- **Store XP, never the level.** The level is worked out from XP. That way a level can never drift from its XP, and changing the pace later (the "× 0.8" note in `resource_gathering.md` section 3.2) only changes the XP values per gather.
- **XP keeps counting after level 100.** It is shown on the profile and can be ranked on later. The level stays at 100.
- **Total level**: the five skill levels added up, 5 to 500. Shown on the profile next to the player level.
- **Skill tree unlocks** come from the skill level (Decided). Which node sits at which level goes in `skill_trees.md`. This doc only promises that every tool recipe level (5, 15, 25, 35, 45, 55, 70, 90) is a node.
- **From level 50, nodes add yield and drops, not speed** (Decided, D-142): a chance at a second raw item (no XP, never a mint token roll) and rare-drop boosts inside the ×2.5 cap (D-133). Speed comes only from the tool ladder, so the pace above holds. `XP-INTERPRETATION.md` X2 has a template; its numbers are placeholders for `skill_trees.md`.

---

## 5. Player level and prestige (Proposed on top of the decided rules)

### 5.1 The player level curve

XP to go from level L to L + 1 = **100 × L + 5 × L²**. Level 50 takes **324,625 player XP** in total.

| Reach level | Total player XP | Hours of gathering (about 3,700 XP an hour) |
| --- | --- | --- |
| 2 | 105 | 2 minutes |
| 5 | 1,150 | 20 minutes |
| 10 | 5,925 | 1.6 |
| 20 | 31,350 | 8.5 |
| 30 | 86,275 | 23 |
| 40 | 180,700 | 49 |
| **50** | **324,625** | **about 88** |

- **Why this shape:** the first levels come within minutes, so a new player sees the bar move in their first session. The later ones take a few hours each, so level 50 means something.
- **Why 88 hours:** a player who plays 2 hours a day reaches their first prestige in about 6 weeks. Six full runs (level 50 at prestige 5) take about **530 hours**, roughly 9 months at 2 hours a day. That is slower than a first prestige but faster than one skill to 100 (about 15 months at 4 hours a day, `resource_gathering.md` section 3.2). Prestige stays a long goal without being out of reach.
- It uses its own curve, not the skill curve. The RuneScape curve gets about 10% steeper every level, so on it levels 43 to 50 cost as much XP as levels 1 to 43 together. That is a wall at the end of every run, on a track the player resets five times.

### 5.2 Prestige

- **At level 50 the player XP bar stops.** Extra player XP still counts toward a **lifetime player XP** total on the profile, but not toward the next run. Holding off on prestige gives no head start.
- **Prestiging is a button on the profile**, with one confirm ("Your level goes back to 1. Your skills, items and cosmetics are kept."). It can't be undone.
- **Prestige n** shows `prestige_n.png` next to the player level everywhere it appears, and gives **prestige badge n** in the Collection tab. A new player shows `prestige_0.png` (Decided).
- **After prestige 5**, reaching level 50 again is the end of the track: the profile says **Max prestige**, and player XP keeps counting only in the lifetime total.
- **Prestige gives no power.** No XP boost, no extra energy, no better drops. Only the icon and the badge (Decided that those are the rewards; the "no power" part is Proposed).

---

## 6. How XP is shown (Proposed)

These follow `game_menus.md` (HUD section 3.1, profile section 3) where it already covers them.

| Moment | What the player sees |
| --- | --- |
| Every gather | An **XP drop** above the pickup line: "+32 Mining XP" (`game_menus.md` section 3.1). Player XP is not dropped, to keep the drops short. |
| Always, on the HUD | **Lv 12** and the prestige icon in the top-left box, with a thin player XP bar under it. Hovering it shows "4,210 / 6,620 XP". |
| Skill level-up | A toast: "Mining level 15", a short sound, and the `level_up_burst` effect over the Imp (`blockbench_detailed_prompts.md`), which nearby players see too. If the level unlocked a recipe, a second line: "New recipe at the anvil: Iron pickaxe". |
| Player level-up | A bigger toast, a different sound, the burst, and the level on the name tag updates. |
| Level 50 | A toast that points to the profile: "Level 50! You can prestige from your profile (P)." |
| Big milestones | A line in **global chat** (PR #56) for skill levels 50, 90 and 100, every prestige, and the **first player on the server** to reach 100 in a skill. This is a social game, so showing off is the point. |
| Profile, Stats tab | The five skills with level, XP, XP to next level and a bar; total level; lifetime player XP (`game_direction.md` section 9). |

- **Level-ups never stop play.** No pop-up that has to be closed, no pause. A player mid-gather keeps gathering.
- **Name tags** show the player level and prestige icon, so other players can see them in the hub.

---

## 7. Keeping XP safe (Proposed)

The pace target is "nonstop, 24 hours a day". **Only bots play nonstop.** So the players who actually reach the decided pace will be scripts unless the server stops them. Fixing this later means resetting progress, which players hate, so it has to be in from the start.

- **The server grants all XP.** The game asks; the server checks and answers. This is the same check the mint token roll already needs: "every gathering action the server accepts" (D-078, `ACCOUNTS-AND-DATA.md`).
- **A gather is accepted only if:** it was started at a real node, the player was in reach, the tool is good enough for the tier, and at least the gather time has passed (with a small allowance for lag). Anything faster is refused and logged.
- **Each gather is started by the player.** No auto-repeat. Pressing F once per gather keeps idle macros from running for hours unnoticed.
- **Flag, don't ban automatically.** An account that gathers more than about 16 hours in any 24 is put on a list for a person to look at. Real players do play long sessions, so a human decides.
- **The browser can only read XP.** Every write goes through a server function, as `ACCOUNTS-AND-DATA.md` already proposes for every game table.

### 7.1 Data (Proposed)

Columns only. Table names follow the lowercase rule (`game_direction.md` section 11).

| Table | One row per | Columns |
| --- | --- | --- |
| `player_progress` | Account | `account_id`, `player_xp`, `prestige` (0 to 5), `lifetime_player_xp`, `updated_at` |
| `skill_xp` | Account and skill | `account_id`, `skill` (`mining`, `lumbering`, `foraging`, `hunting`, `fishing`), `xp`, `updated_at` |
| `tool_first_crafts` | Account and tool | `account_id`, `tool_id`, `crafted_at`. Stops the first-craft bonus paying twice |

- XP columns are **bigint** (whole numbers, no decimals).
- Levels are never stored (section 4).
- **Until the server exists**, the game saves XP in `user://save.json` like everything else, labelled **TEST** in the code and the UI.

---

## 8. Building it (Proposed)

For whoever builds it in Godot. Only decided or approved rules get built (`BUILD-ROADMAP.md`); until then anything built from this doc is labelled TEST.

- One autoload, `godot-game/autoload/progress.gd`, holding `skill_xp`, `player_xp`, `prestige` and `lifetime_player_xp`, saved by `Save`.
- Static functions `skill_level(xp)` and `player_level(xp)`, using tables built once at start from the formulas in sections 4 and 5.1.
- One entry point per source: `add_gather(skill, item_id, seconds, gem)`, `add_processing(...)`, `add_first_craft(tool_id)`. No other code changes XP.
- Signals `xp_gained(skill, amount)`, `skill_level_up(skill, level)`, `player_level_up(level)` and `prestiged(n)`. The HUD, toasts, chat lines and effects listen to them. The XP logic knows nothing about the UI.
- A headless test that checks the curve against the decided table (`resource_gathering.md` section 3: level 2 is 83 XP, level 100 is 14,391,160).
- Rested XP (D-141) needs one more saved value, the time of the last gather, and the test checks its arithmetic too.

---

## 9. Open questions

1. ~~**Player XP amounts.**~~ *Answered (D-121): the sources and amounts in section 3.2 are accepted.*
2. **Processing XP.** Should processing ever give skill XP? Today the pace is worked out from gathering only.
3. ~~**Holder bonuses.**~~ *Answered (D-122): holders get a flat +5% on skill XP only (section 3.3).*
4. **XP events.** Can a world event (like the ore events in PR #50) give bonus XP? If yes, only to players who join it in the world, never to everyone online.
5. **Leaderboards.** Are XP leaderboards wanted (per skill, total level, lifetime player XP)? This doc stores what they would need.
6. **The other doc set.** The IMPLINGZ docs say "there are no skill levels". See section 10. *Energy is answered for this doc (D-123, section 3.4); J00BA still needs to agree.*
7. **Energy refills.** What are they for now that energy only limits mint token rolls (section 3.4)?

---

## 10. Where the two doc sets disagree

Not fixed here. Which set wins is an Open question for the two collaborators (`docs/README.md`).

| Topic | J00BA's docs | IMPLINGZ docs | Effect on XP |
| --- | --- | --- | --- |
| Skill levels | Five skills, 1 to 100, with skill trees (`game_direction.md` section 6.2) | "There are no skill levels" (`01-activities.md` question 3) | This doc only works with J00BA's set |
| Energy | Not mentioned. The pace is worked out for nonstop play | 100 energy, 5 per gather, reset twice a day (D-008, D-061); sessions of 10 to 20 minutes twice a day (D-084) | **Answered by the user (D-123):** energy limits mint token rolls only, not gathering or XP (section 3.4). Why: with energy limiting gathering, a player gets 40 gathers a day. Claude's model of that (best tier at each level, every gather used) put Mining 100 at about 180 days, not 75, and at the top tiers 20 gathers of 1,000 seconds take over 5 hours, so the "10 to 20 minute session" couldn't hold either. J00BA has not agreed yet. The other IMPLINGZ docs still describe energy as a limit on gathering and are not changed here |
| Resource tables | Coal to Stellarite, Pine to Worldbark, 10 tiers each | Different trees (Ash, Oak, D-105), 10 plants (D-062), 16 animals (D-068), 10 fish (D-109) | Foraging, Fishing and Hunting XP can't be set until one table is chosen per skill |
