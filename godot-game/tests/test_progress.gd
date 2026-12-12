extends Node
## Headless test for skill XP, player XP and prestige (autoload/progress.gd, xp_system.md section 8). Run from
## the repo root:
##   godot --headless --path godot-game res://tests/test_progress.tscn
## Exits with the number of failed checks (0 = all passed). It never writes the player's save (Save.enabled).
## The numbers are written out again from the docs, so the check doesn't just read back the code.

var _fails := 0


func _ready() -> void:
	Save.enabled = false
	_check_curves()
	_check_item_xp()
	_check_gather()
	_check_rested()
	_check_processing_and_crafts()
	_check_prestige()
	_check_save()
	_check_levels()
	_check_kills()
	print("progress: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
	get_tree().quit(_fails)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("FAIL ", what)


func _reset() -> void:
	Progress.apply({})
	Look.imps = []


## resource_gathering.md section 3 and xp_system.md section 5.1.
func _check_curves() -> void:
	var skill := {1: 0, 2: 83, 10: 1154, 50: 101333, 92: 6517253, 99: 13034431, 100: 14391160}
	for l in skill:
		_ok(Progress.skill_xp_for(l) == skill[l], "skill level %d needs %d XP (got %d)" % [l, skill[l], Progress.skill_xp_for(l)])
	var player := {2: 105, 5: 1150, 10: 5925, 20: 31350, 30: 86275, 40: 180700, 50: 324625}
	for l in player:
		_ok(Progress.player_xp_for(l) == player[l], "player level %d needs %d XP (got %d)" % [l, player[l], Progress.player_xp_for(l)])
	_ok(Progress.level_for(82, Progress._skill_table) == 1 and Progress.level_for(83, Progress._skill_table) == 2, "83 XP is level 2")
	_ok(Progress.level_for(999999999, Progress._skill_table) == 100, "XP past level 100 stays level 100")


## Sections 4.1, 4.2, 5, 6.2, 7.2, 8.2: raw items, and double for the tier's rare drop.
func _check_item_xp() -> void:
	# ores, gems and logs by the world's ladder (Mining.ORES, Lumbering.TREES), not GameData's item tiers
	var want := {coal_ore = 20, diamond = 40, tin_ore = 32, ruby = 300, stellarite_ore = 2100, pine_log = 22, maple_log = 75,
			worldbark_log = 2160, nettle = 17,
			starmoss = 2114, minnow = 17, starfin_koi = 2114, pig_hide = 17, ember_dragon_hide = 1076, tin_ingot = 0}
	for id in want:
		_ok(GameData.items.has(id), "%s is an item" % id)
		_ok(Progress.item_xp(id) == want[id], "%s gives %d skill XP (got %d)" % [id, want[id], Progress.item_xp(id)])


func _check_gather() -> void:
	_reset()
	var got := []
	var up := []
	var on_xp := func(s, n): got.append([s, n])
	var on_up := func(s, l): up.append([s, l])
	Progress.xp_gained.connect(on_xp)
	Progress.skill_level_up.connect(on_up)
	Progress.add_gather("mining", "coal_ore", 30.0, "", 1000)
	_ok(Progress.skill_xp.mining == 20, "a coal ore gives 20 Mining XP")
	_ok(Progress.player_xp == 30, "a 30 s gather gives 30 player XP (D-121)")
	_ok(got == [["mining", 20]], "xp_gained says how much")
	Progress.add_gather("mining", "coal_ore", 18.0, "diamond", 1000)
	_ok(Progress.skill_xp.mining == 80, "a diamond gives double its ore on top")
	_ok(Progress.player_xp == 30 + 36, "the gem gives the gather's seconds again")
	_ok(up.is_empty(), "80 XP is still Mining 1")
	Look.imps = [1]
	Look.state = "ready"
	Progress.add_gather("mining", "coal_ore", 30.0, "diamond", 1000)
	_ok(Progress.skill_xp.mining == 80 + 21 + 42, "holders get +5% skill XP, rounded down (D-122: 20 -> 21, 40 -> 42)")
	_ok(up == [["mining", 2]], "passing 83 XP is a level-up to Mining 2")
	_ok(Progress.player_xp == 66 + 60, "the holder bonus never touches player XP")
	Progress.xp_gained.disconnect(on_xp)
	Progress.skill_level_up.disconnect(on_up)
	Look.state = "none"


## D-141: 10 minutes per hour away, up to 2 hours; double skill XP while it lasts; seconds come off the bank.
## D-148: a pause under 10 minutes isn't time away.
func _check_rested() -> void:
	_reset()
	Progress.add_gather("lumbering", "pine_log", 30.0, "", 1000)
	_ok(Progress.skill_xp.lumbering == 22, "a first gather ever isn't rested")
	_ok(is_equal_approx(Progress.rested_now(1000 + 3600), 600.0), "an hour away banks 10 minutes")
	_ok(is_equal_approx(Progress.rested_now(1000 + 3600 * 24), 7200.0), "the bank stops at 2 hours")
	_ok(is_equal_approx(Progress.rested_now(1000 + 540), 0.0), "a 9 minute pause isn't time away")
	Progress.add_gather("lumbering", "pine_log", 30.0, "", 1000 + 30)          # chopping straight on
	_ok(Progress.skill_xp.lumbering == 44 and Progress.rested == 0.0, "gathering on and on never banks rested time")
	Progress.add_gather("lumbering", "pine_log", 60.0, "", 1030 + 60 + 720)    # 12 minutes away: 120 s banked
	_ok(Progress.skill_xp.lumbering == 44 + 44, "rested gathers give double skill XP")
	_ok(is_equal_approx(Progress.rested, 60.0), "the gather's seconds come off the bank")
	_ok(Progress.player_xp == 120, "rested never doubles player XP")
	Progress.add_gather("lumbering", "pine_log", 60.0, "", 1810 + 60)
	_ok(Progress.skill_xp.lumbering == 88 + 44, "the last of the bank still doubles")
	Progress.add_gather("lumbering", "pine_log", 60.0, "", 1870 + 60)
	_ok(Progress.skill_xp.lumbering == 132 + 22, "an empty bank is back to normal")
	Look.imps = [1]
	Look.state = "ready"
	Progress.add_gather("lumbering", "pine_log", 30.0, "", 1930 + 3600 * 12)
	_ok(Progress.skill_xp.lumbering == 154 + 46, "rested and holder: 22 x 2 x 1.05 rounded down once")
	Look.state = "none"


func _check_processing_and_crafts() -> void:
	_reset()
	Progress.add_processing("iron_ore", 4)
	_ok(Progress.player_xp == 24, "processing 4 iron ore gives 10% of 4 x 60 s")
	_ok(Progress.skill_xp.mining == 0, "processing gives no skill XP")
	Progress.add_processing("coal_ore", 1)
	_ok(Progress.player_xp == 27, "10% of 30 s rounds down to 3")
	_reset()
	Progress.add_first_craft("stone_pickaxe")
	_ok(Progress.player_xp == 0, "a starter tool pays nothing (D-143)")
	Progress.add_first_craft("bronze_pickaxe")
	_ok(Progress.player_xp == 500, "the Bronze pickaxe is tier 1: 500")
	Progress.add_first_craft("bronze_pickaxe")
	_ok(Progress.player_xp == 500, "a second craft of the same tool pays nothing")
	_ok(Progress.craft_tier("stellarite_pickaxe") == 9, "the Stellarite pickaxe is tier 9")
	_ok(Progress.craft_tier("ash_rod") == 1 and Progress.craft_tier("voidwood_rod") == 9, "Ash Rod 1 to Voidwood Rod 9")
	_ok(Progress.craft_tier("cow_bow") == 1 and Progress.craft_tier("ember_dragon_bow") == 8, "Cow Bow 1 to Ember Dragon Bow 8")


func _check_prestige() -> void:
	_reset()
	_ok(not Progress.can_prestige(), "no prestige below level 50")
	var ups := []
	var on_up := func(l): ups.append(l)
	Progress.player_level_up.connect(on_up)
	Progress._add_player(324625 + 5000)
	Progress.player_level_up.disconnect(on_up)
	_ok(Progress.player_level() == 50 and Progress.player_xp == 324625, "the run's bar stops at level 50")
	_ok(Progress.lifetime_player_xp == 329625, "the extra still counts in the lifetime total")
	_ok(ups.size() == 49 and ups[-1] == 50, "a level-up signal for every level passed")
	_ok(Progress.do_prestige() and Progress.prestige == 1 and Progress.player_level() == 1, "prestige: back to level 1")
	Progress.prestige = 5
	Progress._add_player(400000)
	_ok(not Progress.do_prestige(), "no prestige past 5")


func _check_save() -> void:
	_reset()
	Progress.add_gather("fishing", "minnow", 30.0, "", 5000)
	Progress.add_first_craft("ash_rod")
	var copy = JSON.parse_string(JSON.stringify(Save.state()))
	_reset()
	Progress.apply(copy.progress)
	_ok(Progress.skill_xp.fishing == 17, "skill XP survives a save")
	_ok(Progress.first_crafts.has("ash_rod"), "first crafts survive a save")
	_ok(Progress.last_gather == 5000 and Progress.player_xp == 530, "player XP and the last gather survive a save")
	Progress.apply({skill_xp = {mining = -5}, prestige = 9, first_crafts = ["not_a_tool"]})
	_ok(Progress.skill_xp.mining == 0 and Progress.prestige == 5 and Progress.first_crafts.is_empty(), "bad save values are cleaned")


## Recipe locks read the real levels now (GameData.skill_level).
func _check_levels() -> void:
	_reset()
	var bronze: Dictionary = GameData.tools.bronze_pickaxe
	_ok(GameData.skill_level("mining") == 1, "a new player is Mining 1")
	_ok(Inventory.recipe_lock(bronze) == "Unlocks at Mining 5", "the Bronze pickaxe waits for Mining 5")
	Progress.skill_xp.mining = Progress.skill_xp_for(5)
	_ok(Inventory.recipe_lock(bronze) == "", "Mining 5 unlocks it")
	_reset()


## Hunting goes by kills, not XP (D-152).
func _check_kills() -> void:
	_reset()
	_ok(Progress.kills_for(2) == 6 and Progress.kills_for(10) == 126 and Progress.kills_for(100) == 10296, "kills to reach Hunting 2, 10, 100: 6, 126, 10296")
	for i in 5:
		Progress.add_kill("pig")
	_ok(Progress.skill_level("hunting") == 1, "5 kills is still Hunting 1")
	var ups := []
	var on_up := func(skill, l): ups.append([skill, l])
	Progress.skill_level_up.connect(on_up)
	Progress.add_kill("cow")
	Progress.skill_level_up.disconnect(on_up)
	_ok(Progress.skill_level("hunting") == 2 and ups == [["hunting", 2]], "the 6th kill is Hunting 2")
	_ok(Progress.kills == {pig = 5, cow = 1} and Progress.skill_xp.hunting == 6, "kills are counted per mob, and the total kept as Hunting's XP")
	_ok(Progress.player_xp == 5 * 5 + 10, "a kill gives 5 player XP per hunting tier (pig 5, cow 10)")
	var bar := Progress.skill_bar("hunting")
	_ok(bar.kills and bar.xp == 0 and bar.need == 8, "the bar counts kills: 0 of the 8 to Hunting 3")
	Progress.add_gather("hunting", "pig_hide", 30.0)
	_ok(Progress.skill_xp.hunting == 6, "gathering a hide gives no Hunting XP")
	Progress.apply({skill_xp = {hunting = 5000}, kills = {pig = 3, hare = 9}})
	_ok(Progress.skill_xp.hunting == 3 and Progress.skill_level("hunting") == 1, "a save's old Hunting XP doesn't count, its kills do (unknown mobs dropped)")
	var st := Progress.state()
	_reset()
	Progress.apply(st)
	_ok(Progress.kills == {pig = 3}, "kills survive a save")
	_reset()
