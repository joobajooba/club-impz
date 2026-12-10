class_name HolderBuffs
## Impz holder buffs by how many Impz the connected wallet holds (D-149, the user on 2026-12-10). Every 10 Impz
## unlocks one preset buff, up to 100 Impz; the buffs add up. At 100 Impz: +15.00% skill XP, +15.00% on what
## the merchant pays, -15.00% on what the merchant charges. These come on top of D-122's flat +5% skill XP for
## holding any Imp (Progress.HOLDER_BONUS), which stays as Chundle recorded it.
##
## The count is Look.imps: the token ids impz.club reads from the Imp contract on chain for the wallet the
## Profile panel connected (Look.load_wallet). No wallet, still loading or an error: 0 Impz, no buffs.
## The merchant can't be played for a profit with them: it charges 2x what it pays (D-124), so with every buff
## it still charges 2 x 0.85 = 1.7x and pays 1.15x.
##
## TEST: applied on this computer from what Look read, like the +5% (xp_system.md section 3.3). The server will
## check the wallet's Impz for real when it grants XP and coins.

const STEP := 10                                 # Impz per buff
## [Impz needed, kind, percent]. kind: "xp" skill XP, "sell" what the merchant pays, "buy" off what it charges.
const LADDER := [
	[10, "xp", 3.75], [20, "sell", 5.0], [30, "buy", 5.0],
	[40, "xp", 3.75], [50, "sell", 5.0], [60, "buy", 5.0],
	[70, "xp", 3.75], [80, "sell", 5.0], [90, "buy", 5.0],
	[100, "xp", 3.75],
]
const LABELS := {
	"xp": "Skill XP",
	"sell": "Merchant pays more",
	"buy": "Merchant charges less",
}


## How many Impz the connected wallet holds (0 without one).
static func count() -> int:
	var look := _look()
	if look == null or look.state != "ready":
		return 0
	return (look.imps as Array).size()


## Has the wallet unlocked this step of the ladder?
static func has_step(i: int, impz := -1) -> bool:
	return (count() if impz < 0 else impz) >= int(LADDER[i][0])


## The total percent of one kind of buff the wallet has, e.g. 7.5 for two skill XP steps.
static func total(kind: String, impz := -1) -> float:
	var n := count() if impz < 0 else impz
	var sum := 0.0
	for step in LADDER:
		if step[1] == kind and n >= int(step[0]):
			sum += float(step[2])
	return sum


## The total percent of a kind at 100 Impz (the most there is).
static func most(kind: String) -> float:
	return total(kind, int(LADDER[-1][0]))


## Skill XP multiplier from the ladder (Progress multiplies it after the +5%).
static func xp_mult() -> float:
	return 1.0 + total("xp") / 100.0


## What the merchant pays for one, with the sell buff (GameData.sell_price is the price without it).
static func sell_price(id: String) -> int:
	var base := GameData.sell_price(id)
	if base <= 0:
		return 0
	return roundi(base * (1.0 + total("sell") / 100.0))


## What the merchant charges for one, with the buy buff (GameData.buy_price is the price without it).
static func buy_price(id: String) -> int:
	var base := GameData.buy_price(id)
	if base <= 0:
		return 0
	return maxi(1, roundi(base * (1.0 - total("buy") / 100.0)))


static func pct(v: float) -> String:
	return "%.2f%%" % v


static func _look() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Look") if tree else null
