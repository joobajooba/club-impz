extends Node
## Skill XP, player XP and prestige, as the Progress autoload (xp_system.md, built from its section 8).
##
## Decided rules it follows: the skill curve (resource_gathering.md section 3), skill XP per gather by
## resource (sections 4 to 8: a gem, sap, seed, pearl or trophy gives double its raw item's XP), player XP
## (D-121: 1 per second the gather took, the same again for the rare drop, 10% of the base gather seconds
## when processing, 500 x the tool's place in its tree for a first craft, D-143), the holder bonus (D-122:
## +5% skill XP while the wallet holds an Imp, plus the holder steps of holder_progress.md: up to +7.5% more at 100 settled Impz) and rested XP (D-141: 10 minutes banked per hour away, up to
## 2 hours, or up to 3 with the holder steps, double skill XP while it lasts). The player curve and prestige (sections 5.1, 5.2) are Proposed.
##
## TEST: saved in user://save.json by Save until the server grants XP (xp_system.md section 7). Only XP is
## stored; levels are worked out from it (section 4). Nothing else changes XP: one entry point per source.

signal changed                                   # any XP, the rested bank or prestige changed (Save listens)
signal xp_gained(skill: String, amount: int)     # skill XP from one gather, after the bonuses
signal skill_level_up(skill: String, level: int)
signal player_level_up(level: int)
signal prestiged(n: int)

const MAX_SKILL := 100
const MAX_PLAYER := 50
const MAX_PRESTIGE := 5
const HOLDER_BONUS := 1.05                       # D-122
const RESTED_PER_HOUR := 600.0                   # D-141: seconds banked per hour away
const RESTED_CAP := 7200.0                       # D-141: two hours (the holder steps add to it: rested_cap)
const AWAY_MIN := 600.0                          # D-148: pauses under 10 minutes (walking on, a station trip) aren't time away
const PROCESS_SHARE := 0.1                       # D-121: 10% of the base gather seconds of the raw items used
const FIRST_CRAFT := 500                         # D-121, read by D-143

## Base gather seconds by tier, the same ladder for every skill (resource_gathering.md 4.1, 5, 6.2, 7.2, 8.2).
const BASE_SECONDS := [30, 45, 45, 60, 120, 240, 300, 300, 600, 1000]
## Skill XP for one raw item, by skill and tier (the same sections). The rare drop of a tier gives double.
const RAW_XP := {
	mining = [20, 32, 40, 65, 150, 330, 450, 520, 1150, 2100],
	lumbering = [22, 38, 48, 75, 165, 355, 480, 540, 1190, 2160],
	foraging = [17, 33, 40, 65, 147, 324, 444, 510, 1143, 2114],
	fishing = [17, 33, 40, 65, 147, 324, 444, 510, 1143, 2114],
	hunting = [17, 32, 40, 63, 143, 313, 426, 485, 1076, 1974],
}

var skill_xp := {}                 # skill -> total XP (keeps counting past level 100); hunting: total kills
var kills := {}                    # mob kind -> how many this player has killed (D-152: Hunting goes by kills)
var player_xp := 0                 # this prestige run, stops at level 50
var lifetime_player_xp := 0
var prestige := 0
var first_crafts := {}             # tool id -> true: the first-craft XP was paid (D-143)
var rested := 0.0                  # seconds of rested time banked (D-141)
var last_gather := 0               # unix time of the last gather, 0 = never
var last_rested := false           # the last gather was doubled by rested time (the HUD's XP drop says so; not saved)

static var _skill_table: Array = []    # _skill_table[L] = total XP to reach level L (index 0 unused)
static var _player_table: Array = []


func _init() -> void:
	_build_tables()
	for s in RAW_XP:
		skill_xp[s] = 0


static func _build_tables() -> void:
	if not _skill_table.is_empty():
		return
	_kill_table = [0, 0]
	for l in range(2, MAX_SKILL + 1):
		_kill_table.append(5 * (l - 1) + (l - 1) * (l - 1))
	_skill_table = [0, 0]
	var points := 0
	for n in range(1, MAX_SKILL):
		points += int(floor(n + 300.0 * pow(2.0, n / 7.0)))
		_skill_table.append(points / 4)
	_player_table = [0, 0]
	var total := 0
	for l in range(1, MAX_PLAYER):
		total += 100 * l + 5 * l * l
		_player_table.append(total)


## Total skill XP needed to reach a level (1 to 100).
static func skill_xp_for(level: int) -> int:
	_build_tables()
	return _skill_table[clampi(level, 1, MAX_SKILL)]


## Total player XP (in one prestige run) needed to reach a level (1 to 50).
static func player_xp_for(level: int) -> int:
	_build_tables()
	return _player_table[clampi(level, 1, MAX_PLAYER)]


static func level_for(xp: int, table: Array) -> int:
	var lo := 1
	for l in range(table.size() - 1, 0, -1):
		if xp >= table[l]:
			lo = l
			break
	return lo


func skill_level(skill: String) -> int:
	_build_tables()
	if skill == "hunting":
		return level_for(total_kills(), _kill_table)
	return level_for(int(skill_xp.get(skill, 0)), _skill_table)


# --- Hunting by kills (J00BA 2026-12-12, D-152) -------------------------------------------------------------
## Hunting isn't levelled like gathering (XP for the time a gather takes): its level comes from how many mobs the
## player has killed. Every kill counts 1, whatever the mob. Total kills to reach level L (Proposed):
## 5 x (L - 1) + (L - 1)^2, so level 2 at 6 kills, 10 at 126, 50 at 2,646, 100 at 10,296. A kill also gives
## KILL_PLAYER_XP x the mob's hunting tier in player XP. No rested time or holder bonus on kills.
const KILL_PLAYER_XP := 5
static var _kill_table: Array = []


static func kills_for(level: int) -> int:
	_build_tables()
	return _kill_table[clampi(level, 1, MAX_SKILL)]


func total_kills() -> int:
	var n := 0
	for k in kills:
		n += int(kills[k])
	return n


## One mob killed (scripts/player/mob_fighter.gd).
func add_kill(kind: String) -> void:
	var before := skill_level("hunting")
	kills[kind] = int(kills.get(kind, 0)) + 1
	skill_xp["hunting"] = total_kills()
	xp_gained.emit("hunting", 1)
	var after := skill_level("hunting")
	for l in range(before + 1, after + 1):
		skill_level_up.emit("hunting", l)
	_add_player(KILL_PLAYER_XP * int(GameData.tier_row("hunting", kind).get("tier", 1)))
	changed.emit()


func player_level() -> int:
	_build_tables()
	return level_for(player_xp, _player_table)


## For the bars (section 6): the level, the XP into it and the XP it spans (`need`). At the top level
## `max` is true, `need` is 0 and `xp` is the total.
## Hunting's bar counts kills (`kills` is true).
func skill_bar(skill: String) -> Dictionary:
	var hunt := skill == "hunting"
	var total := total_kills() if hunt else int(skill_xp.get(skill, 0))
	var level := skill_level(skill)
	if level >= MAX_SKILL:
		return {level = level, xp = total, need = 0, max = true, kills = hunt}
	var from := kills_for(level) if hunt else skill_xp_for(level)
	var to := kills_for(level + 1) if hunt else skill_xp_for(level + 1)
	return {level = level, xp = total - from, need = to - from, max = false, kills = hunt}


func player_bar() -> Dictionary:
	var level := player_level()
	if level >= MAX_PLAYER:
		return {level = level, xp = player_xp, need = 0, max = true}
	var from := player_xp_for(level)
	return {level = level, xp = player_xp - from, need = player_xp_for(level + 1) - from, max = false}


## The five skill levels added up, 5 to 500 (section 4).
func total_level() -> int:
	var t := 0
	for s in RAW_XP:
		t += skill_level(s)
	return t


## The tier an item is gathered at, 1 to 10. Ores, gems and logs go by the world's own tables (Mining.ORES in
## tier order, Lumbering.TREES: sections 4 and 5), whose ladder differs from GameData's item tiers (Coal is
## tier 1 in the world and 4 in GameData; Diamond is Coal's gem). Everything else by the item's tier.
static func gather_tier(id: String) -> int:
	var i := 0
	for o in Mining.ORES.values():
		i += 1
		if o.item == id or o.gem == id:
			return i
	for t in Lumbering.TREES.values():
		if t.log == id:
			return int(t.tier)
	return clampi(int(GameData.items.get(id, {}).get("tier", 1)), 1, 10)


## Skill XP for one of this item, before any bonus: a raw item from the tables, its tier's rare drop double.
static func item_xp(id: String) -> int:
	var it: Dictionary = GameData.items.get(id, {})
	if not RAW_XP.has(it.get("skill", "")) or not it.get("kind", "") in ["raw", "rare"]:
		return 0
	var base: int = RAW_XP[it.skill][gather_tier(id) - 1]
	return base * 2 if it.kind == "rare" else base


## Whether the holder bonus applies (D-122): the linked wallet holds at least one Imp, by the game server's count
## when it keeps one (HolderBuffs.held), else by what Look read from impz.club (section 3.3).
func is_holder() -> bool:
	return HolderBuffs.held() > 0


## How much rested time the bank holds: D-141's two hours plus the holder steps (holder_progress.md).
func rested_cap() -> float:
	return RESTED_CAP + HolderBuffs.rested_bonus()


## The rested bank right now, with the time away since the last gather added (D-141). `busy` is the gather
## being finished: its own seconds aren't time away. A pause shorter than AWAY_MIN is play, not time away
## (D-148), so gathering on and on never banks anything.
func rested_now(now := -1, busy := 0.0) -> float:
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	if last_gather <= 0:
		return rested
	var away := maxf(0.0, now - last_gather - busy)
	if away < AWAY_MIN:
		return rested
	return minf(rested_cap(), rested + away * RESTED_PER_HOUR / 3600.0)


# --- the entry points: nothing else changes XP ------------------------------------------------------

## A finished gather (sections 3.2, 3.3, 3.5): skill XP for the raw item and the rare drop if one came with
## it, doubled while rested and +5% for holders, rounded down once each; player XP is the seconds the gather
## took, the same again for the rare drop. `now` is for the test.
func add_gather(skill: String, item_id: String, seconds: float, rare_id := "", now := -1) -> void:
	if not RAW_XP.has(skill) or skill == "hunting":     # Hunting goes by kills (add_kill, D-152)
		return
	if now < 0:
		now = int(Time.get_unix_time_from_system())
	rested = rested_now(now, seconds)
	last_gather = now
	var mult := 1.0
	last_rested = rested > 0.0
	if last_rested:
		mult *= 2.0
		rested = maxf(0.0, rested - seconds)
	if is_holder():
		mult *= HOLDER_BONUS
		mult *= HolderBuffs.xp_mult()                # the holder steps: +2.5% at 5, 25 and 100 settled Impz, on top of the +5%
	var secs := maxi(0, int(round(seconds)))
	for id in [item_id, rare_id]:
		if id == "":
			continue
		var xp := int(floor(item_xp(id) * mult + 0.0001))
		if xp > 0:
			_add_skill(skill, xp)
		_add_player(secs)
	changed.emit()


## Processing at a station (D-121): 10% of the base gather seconds of the raw items used, rounded down.
## Player XP only; processing gives no skill XP (section 3.1).
func add_processing(raw_id: String, count: int) -> void:
	var it: Dictionary = GameData.items.get(raw_id, {})
	if it.is_empty() or count <= 0:
		return
	var base: int = BASE_SECONDS[gather_tier(raw_id) - 1]
	var xp := int(floor(PROCESS_SHARE * base * count + 0.0001))
	if xp > 0:
		_add_player(xp)
		changed.emit()


## The tool's place in its tree (D-143): Bronze pickaxe 1 to Stellarite 9, Ash Rod 1, Fox Bow 1; starter
## tools are 0 and give nothing.
static func craft_tier(tool_id: String) -> int:
	var t: Dictionary = GameData.tools.get(tool_id, {})
	if t.is_empty():
		return 0
	var list: Array = GameData.tools_of.get(t.kind, [])
	for i in list.size():
		if list[i].id == tool_id:
			return i
	return 0


## First craft of a tool (D-121, D-143): 500 x its place in its tree, once per tool, by Craft or Re-haft.
## Taking it apart and making it again pays nothing. Player XP only.
func add_first_craft(tool_id: String) -> void:
	if first_crafts.has(tool_id) or craft_tier(tool_id) <= 0:
		return
	first_crafts[tool_id] = true
	_add_player(FIRST_CRAFT * craft_tier(tool_id))
	changed.emit()


## Prestige (section 5.2, Proposed): only at level 50, up to 5 times. The level goes back to 1; skills, items
## and cosmetics are kept. False if it can't.
func can_prestige() -> bool:
	return player_level() >= MAX_PLAYER and prestige < MAX_PRESTIGE


func do_prestige() -> bool:
	if not can_prestige():
		return false
	prestige += 1
	player_xp = 0
	prestiged.emit(prestige)
	changed.emit()
	return true


func _add_skill(skill: String, xp: int) -> void:
	var before := skill_level(skill)
	skill_xp[skill] = int(skill_xp.get(skill, 0)) + xp
	xp_gained.emit(skill, xp)
	var after := skill_level(skill)
	for l in range(before + 1, after + 1):
		skill_level_up.emit(skill, l)


## Player XP counts toward the lifetime total always, and toward this run until level 50 (section 5.2).
func _add_player(xp: int) -> void:
	if xp <= 0:
		return
	lifetime_player_xp += xp
	var before := player_level()
	player_xp = mini(player_xp + xp, player_xp_for(MAX_PLAYER))
	var after := player_level()
	for l in range(before + 1, after + 1):
		player_level_up.emit(l)


# --- saving (Save calls these) ----------------------------------------------------------------------

func state() -> Dictionary:
	return {skill_xp = skill_xp, kills = kills, player_xp = player_xp, lifetime_player_xp = lifetime_player_xp,
			prestige = prestige, first_crafts = first_crafts.keys(), rested = rested, last_gather = last_gather}


func apply(d: Dictionary) -> void:
	for s in RAW_XP:
		skill_xp[s] = maxi(0, int(d.get("skill_xp", {}).get(s, 0)))
	kills = {}
	var k = d.get("kills", {})
	if k is Dictionary:
		for kind in k:
			if GameData.tier_row("hunting", str(kind)) != {} and int(k[kind]) > 0:
				kills[str(kind)] = int(k[kind])
	skill_xp["hunting"] = total_kills()          # D-152: the old per-hide Hunting XP doesn't count, kills do
	prestige = clampi(int(d.get("prestige", 0)), 0, MAX_PRESTIGE)
	player_xp = clampi(int(d.get("player_xp", 0)), 0, player_xp_for(MAX_PLAYER))
	lifetime_player_xp = maxi(player_xp, int(d.get("lifetime_player_xp", 0)))
	first_crafts = {}
	for id in d.get("first_crafts", []):
		if GameData.tools.has(str(id)):
			first_crafts[str(id)] = true
	rested = clampf(float(d.get("rested", 0.0)), 0.0, RESTED_CAP + HolderBuffs.most("rested") * 60.0)   # the count may not be in yet
	last_gather = maxi(0, int(d.get("last_gather", 0)))


## Testing (--levels=N): every skill at level N.
func test_set_levels(level: int) -> void:
	for s in RAW_XP:
		skill_xp[s] = skill_xp_for(level)
	kills = {pig = kills_for(level)}
	skill_xp["hunting"] = total_kills()
	changed.emit()
