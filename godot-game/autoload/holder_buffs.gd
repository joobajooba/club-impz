class_name HolderBuffs
## Impz holder progress (docs/holder_progress.md: Proposed by Claude at Chundle's request on 2026-12-11, in place
## of D-149's ladder; it needs J00BA's yes too). D-122's flat +5% skill XP for any Imp stays as it is
## (Progress.HOLDER_BONUS). On top, steps by how many SETTLED Impz the wallet holds, close together at the start so
## most holders reach one, then wider apart up to 100:
##   3 Impz rested bank +20 min, 5 skill XP +2.5%, 10 rested +20 min, 25 skill XP +2.5%, 50 rested +20 min,
##   100 skill XP +2.5%.
## At 100 that is skill XP x1.05 x1.075 (+12.9% in all) and a 3-hour rested bank. Rested time only builds while
## away (D-141, D-148), so half the steps reward stepping away rather than grinding. The merchant's prices stay
## the same for everyone (no "sell" or "buy" steps), so the buffs never change how many coins enter the game.
##
## Settled: an Imp counts toward the steps once the game server has seen it in the wallet for 24 hours, so one set
## of Impz can't be passed from wallet to wallet to buff each in turn. The server sends the count after sign-in and
## every 10 minutes ({t: "buffs"}, kept in `checked` by Net). Without it (a guest, offline, or a server that isn't
## keeping saves) the count is what impz.club told this game (Look.imps): TEST, as before.

const SETTLE_HOURS := 24
## [Impz needed, kind, amount]. kind: "xp" skill XP (percent), "rested" rested bank (minutes), and the merchant
## kinds D-149 used, "sell" what it pays and "buy" off what it charges (percent): none in this ladder.
const LADDER := [
	[3, "rested", 20.0], [5, "xp", 2.5], [10, "rested", 20.0],
	[25, "xp", 2.5], [50, "rested", 20.0], [100, "xp", 2.5],
]
const LABELS := {
	"xp": "Skill XP",
	"rested": "Rested bank",
	"sell": "Merchant pays more",
	"buy": "Merchant charges less",
}

## What the game server last said about this wallet: {impz, settled, next_in (seconds), at (unix time)}. {} = nothing.
static var checked := {}


## How many Impz the wallet holds right now: the server's count when there is one, else impz.club's (0 without a wallet).
static func held() -> int:
	if checked.has("impz"):
		return int(checked.impz)
	var look := _look()
	if look == null or look.state != "ready":
		return 0
	return (look.imps as Array).size()


## How many count toward the steps: the settled ones when the server keeps count, else all held (TEST).
static func count() -> int:
	if checked.has("settled"):
		return int(checked.settled)
	return held()


## Seconds until the next held Imp settles (0 = none waiting, or no server count).
static func next_settle() -> int:
	if not checked.has("next_in") or int(checked.next_in) <= 0:
		return 0
	return maxi(1, int(checked.next_in) - int(Time.get_unix_time_from_system() - float(checked.get("at", 0))))


## Has the wallet unlocked this step of the ladder?
static func has_step(i: int, impz := -1) -> bool:
	return (count() if impz < 0 else impz) >= int(LADDER[i][0])


## The total of one kind of buff the wallet has, e.g. 5.0 (percent) for two skill XP steps or 40.0 (minutes) for two
## rested steps.
static func total(kind: String, impz := -1) -> float:
	var n := count() if impz < 0 else impz
	var sum := 0.0
	for step in LADDER:
		if step[1] == kind and n >= int(step[0]):
			sum += float(step[2])
	return sum


## The total of a kind at the top of the ladder (the most there is).
static func most(kind: String) -> float:
	return total(kind, int(LADDER[-1][0]))


## The kinds this ladder uses, in the order they first appear.
static func kinds() -> Array:
	var out := []
	for step in LADDER:
		if not step[1] in out:
			out.append(step[1])
	return out


## Skill XP multiplier from the ladder (Progress multiplies it after the +5%).
static func xp_mult() -> float:
	return 1.0 + total("xp") / 100.0


## Seconds the rested bank may hold on top of D-141's two hours.
static func rested_bonus() -> float:
	return total("rested") * 60.0


## What the merchant pays for one (GameData.sell_price, with any "sell" steps; this ladder has none).
static func sell_price(id: String) -> int:
	var base := GameData.sell_price(id)
	if base <= 0:
		return 0
	return roundi(base * (1.0 + total("sell") / 100.0))


## What the merchant charges for one (GameData.buy_price, less any "buy" steps; this ladder has none).
static func buy_price(id: String) -> int:
	var base := GameData.buy_price(id)
	if base <= 0:
		return 0
	return maxi(1, roundi(base * (1.0 - total("buy") / 100.0)))


## One buff's amount for the menu: "+2.50%", "-5.00%" or "+20 min".
static func amount(kind: String, v: float) -> String:
	if kind == "rested":
		return "+%d min" % roundi(v)
	return ("-" if kind == "buy" else "+") + pct(v)


static func pct(v: float) -> String:
	return "%.2f%%" % v


static func _look() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Look") if tree else null
