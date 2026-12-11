# Holder bonuses

What holding Impz gives a player, by how many Impz the connected wallet holds (`game_direction.md` section 8).
Bonuses by imp tier are not decided yet.

## 1. Any Imp (Decided, D-122)

- **+5% skill XP** on every gather, gems included (`xp_system.md` section 3.3). Player XP, the player level and prestige are the same for everyone.

## 2. Impz buffs: one every 10 Impz (Decided, D-149)

> **Proposed replacement:** `holder_progress.md` (Claude, at Chundle's request, 2026-12-11) suggests a different ladder: steps at 3 to 100 settled Impz, skill XP and rested time only, no merchant steps. Branch `staging/holder-progress` builds it. D-149 stands until both of you agree.

Every 10 Impz in the connected wallet unlocks the next buff, up to 100 Impz. The buffs add up.

| Impz held | Buff | Total of that kind |
| --- | --- | --- |
| 10 | Skill XP +3.75% | +3.75% |
| 20 | Merchant pays +5.00% | +5.00% |
| 30 | Merchant charges −5.00% | −5.00% |
| 40 | Skill XP +3.75% | +7.50% |
| 50 | Merchant pays +5.00% | +10.00% |
| 60 | Merchant charges −5.00% | −10.00% |
| 70 | Skill XP +3.75% | +11.25% |
| 80 | Merchant pays +5.00% | +15.00% |
| 90 | Merchant charges −5.00% | −15.00% |
| 100 | Skill XP +3.75% | +15.00% |

- **Skill XP:** multiplied after the +5% from section 1, rounded down once. At 100 Impz a coal ore gives 20 × 1.05 × 1.15 = 24.15, so 24.
- **Merchant pays:** what the merchant pays for an item you sell, rounded to whole coins.
- **Merchant charges:** what the merchant charges for an item you buy, rounded to whole coins, at least 1.
- **No buy-and-sell-back profit.** The merchant charges 2× what it pays (D-124). With every buff it still charges 1.7× and pays 1.15×.
- **Counting:** the Impz the wallet holds right now, read from the Imp contract through impz.club (`/api/imps`). With no wallet connected, or while it loads, the count is 0. Selling Impz takes the buffs away at once. Coins and XP already earned are kept.

## 3. The Impz Buffs menu (B)

**B** opens and closes it, and Esc closes it. It shows:

- the connected wallet and how many Impz it holds;
- the totals active right now;
- how many more Impz the next buff needs;
- every buff, from the +5% for any Imp to the 100 Impz step. Buffs not reached yet are greyed out and marked Locked. Reached ones are shown in full, with a gold edge, marked Active.

## 4. In the build

- `godot-game/autoload/holder_buffs.gd`: the ladder and the maths (`HolderBuffs`).
- `godot-game/ui/holder_buffs_menu.gd`: the menu (the `HolderBuffsMenu` autoload, action `holder_buffs` on B).
- Skill XP: `Progress.add_gather`. Prices: `Inventory.buy` / `Inventory.sell` and the merchant menu.
- **TEST:** applied in the game from what impz.club returned, like the +5%. The server must check the wallet's Impz for real when it grants XP and coins (`xp_system.md` section 7).
- Test: `godot --headless --path godot-game res://tests/test_holder_buffs.tscn`.

## 5. Mint tokens

Imp holders have an extremely rare chance to find a mint token on any gather (`game_direction.md` section 5). The chance is not decided yet.
