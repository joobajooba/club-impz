# Holder progress: Claude's proposal

| Status | Last pass | Depends on |
|---|---|---|
| Draft | Claude, at Chundle's request, 2026-12-11 | holder_bonuses.md (D-122, D-149), xp_system sections 3.3 and 3.5 (D-141, D-148), server_saving.md |

> Labels: **Decided** (in `DECISIONS.md`) · **Proposed** (Claude's suggestion) · **Open question**.
>
> **Everything here is Proposed.** It would replace D-149's ladder (`holder_bonuses.md` section 2). J00BA decided D-149 on 2026-12-10; Chundle hasn't agreed to it. D-149 stands until you both agree on one or the other. If you pick this one, it becomes a new decision that supersedes D-149's ladder. D-122's +5% stays either way.

**Purpose:** what holding more Impz should give, so most holders feel it, the economy doesn't tilt towards the biggest wallets, and a set of Impz can't be shared between accounts.

## 1. What I'd change about D-149, and why

1. **Most holders get nothing new.** There are 2,222 Impz (`game_direction.md`). D-149's first step is at 10, so every wallet with 1 to 9 Impz gets only D-122's +5%. In most collections that is the large majority of holders. The new value goes to the few big wallets.
2. **It changes the coin supply by wallet size.** At 100 Impz the merchant pays 15% more and charges 15% less, so the biggest wallets mint more coins and spend fewer. Coins carry over from impz.club (D-042) and will matter more as the economy grows. Coin income that scales with wallet size is the "more power" D-085 rules out. D-124's no-buy-back-profit rule still holds; that isn't the problem.
3. **It can be shared.** The count is live, and moving an NFT costs next to nothing, so a group can pass one set of 100 Impz from wallet to wallet. Each wallet gets the top buffs while it holds them.
4. **It's trusted from the device.** `server_saving.md` starts fixing that; this proposal uses the server's count.

## 2. The proposal

D-122 stays: **+5% skill XP for holding any Imp**, on the live count. On top, steps by **settled** Impz (section 2.2):

| Settled Impz | Step | With every step up to here |
|---|---|---|
| 3 | Rested bank +20 min | 2 h 20 min bank |
| 5 | Skill XP +2.5% | +7.63% skill XP (1.05 × 1.025), 2 h 20 min |
| 10 | Rested bank +20 min | +7.63%, 2 h 40 min |
| 25 | Skill XP +2.5% | +10.25% (1.05 × 1.05), 2 h 40 min |
| 50 | Rested bank +20 min | +10.25%, 3 h |
| 100 | Skill XP +2.5% | +12.88% (1.05 × 1.075), 3 h |

- **Skill XP:** the steps add up (2.5%, 5%, 7.5%) and multiply after D-122's 1.05, rounded down once, the same order as today. At 100 a coal ore gives 20 × 1.05 × 1.075 = 22.575, so 22. Never player XP.
- **Rested bank:** D-141's two hours, plus 20 minutes per rested step. It fills at D-141's pace (10 minutes per hour away), so 18 hours away fills three hours.

### 2.1 Why this shape

- **Close together at the start, wide apart at the end.** Three of the six steps come within 10 Impz, where most holders are. Each extra Imp still counts, but the 3rd matters more than the 100th. Big collectors are still rewarded (section 5) without pulling far ahead.
- **Rested time instead of more raw speed.** Rested time only builds while you're away (D-141), and only after a 10-minute pause (D-148). A bigger bank helps the player who plays one evening and comes back the next day. It does nothing for someone, or a bot, gathering nonstop. It's the one buff that is stronger for casual play than for farming, which fits "Fair to free players" and "Steady progress" (D-085).
- **No merchant steps.** Prices are the same for everyone. Holder steps change how fast you level, never how many coins enter the game.
- **A smaller top.** At 100 Impz: +12.88% skill XP and an extra hour of rested time. D-149 gives +20.75% skill XP (1.05 × 1.15) and ±15% prices.

### 2.2 Settled Impz

An Imp counts toward the steps once the game server has seen it in the wallet for **24 hours**. Moving it resets its clock. So one set of Impz buffs one wallet at a time, and passing it on costs a day each time.

- The server reads the wallet's Impz from impz.club (which reads the Imp contract) after sign-in and every 10 minutes, and keeps when it first saw each one in the wallet's save record. An Imp that leaves the wallet is forgotten.
- D-122's +5% stays on the live count, as D-122 says: it's flat, so sharing one Imp gains little.
- At launch every holder waits a day for the steps; the +5% is immediate.

### 2.3 How it compares

| Impz | D-149 (decided by J00BA) | This proposal |
|---|---|---|
| 1 | +5% skill XP | +5% skill XP |
| 3 | +5% | +5%, rested +20 min |
| 5 | +5% | +7.63%, rested +20 min |
| 10 | +8.94% | +7.63%, rested +40 min |
| 25 | +8.94%, merchant pays +5% | +10.25%, rested +40 min |
| 50 | +12.88%, pays +10%, charges −5% | +10.25%, rested +60 min |
| 100 | +20.75%, pays +15%, charges −15% | +12.88%, rested +60 min |

## 3. In the build (branch `staging/holder-progress`)

- `autoload/holder_buffs.gd`: the ladder, the settled count (`HolderBuffs.checked`, from the server), `rested_bonus()`. The merchant price functions stay: they would apply "sell" and "buy" steps if a ladder had them. This one doesn't, so prices are `GameData`'s.
- `autoload/progress.gd`: `rested_cap()` is two hours plus the rested steps. `is_holder()` goes by the server's count when there is one.
- `ui/holder_buffs_menu.gd` (B): Impz held and settled, when the next one settles, the totals for skill XP and the rested bank, and every step.
- `game-server/server.mjs` and `saves.mjs` (`settle`): the holdings check, first-seen times in `meta.imps`, and `{t: "buffs", impz, settled, next_in}`.
- It needs server saving (`server_saving.md`) to remember first-seen times. Without it (guests, offline, or a server without a store) the count is what impz.club told the game, as before (**TEST**).
- Tests: `tests/test_holder_buffs.tscn` (the ladder, XP, rested bank, prices, the server's count, the menu) and `game-server/test/saves.mjs` (the settle rule and the `buffs` message).

## 4. Limits

- The game still works out XP itself (`server_saving.md` section 4), so the server's count only becomes binding once XP is granted on the server (step 2). Until then the save budgets cap what an edited save can claim.

## 5. Later (ideas, not built)

- **Holder titles** on the profile at 1, 10, 50 and 100 Impz, once titles are real (the profile reads TEST data today). Status, not power.
- **Imp bond:** progress that belongs to each Imp rather than the wallet. Time played as an Imp (D-038) builds its bond, shown on its name tag, and the bond stays with the token when it's sold. It gives each Imp its own history, and a reason to play as your Imp rather than only collect them.

## 6. What I need from you

1. **Chundle:** this ladder, or D-149's?
2. **J00BA's agreement** either way. Whichever you pick goes into `DECISIONS.md`.
3. **The settle time:** 24 hours, or another length?

## Pass history
| Pass | Change |
|---|---|
| Claude, 2026-12-11 | Doc created at Chundle's request ("develop your own progress/buffs based on your own insight"). Built on `staging/holder-progress`, stacked on server saving step 1. Status Draft. |
