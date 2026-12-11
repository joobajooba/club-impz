extends Node
## Headless test for the Impz holder steps (autoload/holder_buffs.gd, holder_progress.md). Run from the repo root:
##   godot --headless --path godot-game res://tests/test_holder_buffs.tscn
## Exits with the number of failed checks (0 = all passed). It never writes the player's save.

var _fails := 0


func _ready() -> void:
	Save.enabled = false
	HolderBuffs.checked = {}
	_check_ladder()
	_check_xp()
	_check_rested()
	_check_prices()
	_check_server_count()
	_check_menu()
	HolderBuffs.checked = {}
	Look.imps = []
	Look.state = "none"
	print("holder buffs: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
	get_tree().quit(_fails)


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("FAIL ", what)


func _hold(n: int) -> void:
	Look.imps = range(1, n + 1)
	Look.state = "ready"


func _check_ladder() -> void:
	Look.imps = []
	Look.state = "none"
	_ok(HolderBuffs.count() == 0, "no wallet: 0 Impz")
	_hold(250)
	Look.state = "loading"
	_ok(HolderBuffs.count() == 0, "still loading: 0 Impz")
	# [Impz, skill XP %, rested minutes]
	for spec in [[2, 0.0, 0.0], [3, 0.0, 20.0], [5, 2.5, 20.0], [10, 2.5, 40.0], [24, 2.5, 40.0], [25, 5.0, 40.0],
			[50, 5.0, 60.0], [99, 5.0, 60.0], [100, 7.5, 60.0], [250, 7.5, 60.0]]:
		_hold(spec[0])
		_ok(HolderBuffs.count() == spec[0], "%d Impz counted" % spec[0])
		_ok(is_equal_approx(HolderBuffs.total("xp"), spec[1]), "%d Impz: +%.2f%% skill XP (got %.2f)" % [spec[0], spec[1], HolderBuffs.total("xp")])
		_ok(is_equal_approx(HolderBuffs.total("rested"), spec[2]), "%d Impz: +%d min rested (got %.0f)" % [spec[0], spec[2], HolderBuffs.total("rested")])
	_ok(HolderBuffs.LADDER.size() == 6, "six steps, at 3, 5, 10, 25, 50 and 100 Impz")
	_ok(is_equal_approx(HolderBuffs.most("xp"), 7.5) and is_equal_approx(HolderBuffs.most("rested"), 60.0), "at most +7.50% skill XP and +60 min rested")
	_ok(HolderBuffs.most("sell") == 0.0 and HolderBuffs.most("buy") == 0.0, "no merchant steps")
	_ok(HolderBuffs.kinds() == ["rested", "xp"], "the ladder's kinds")


func _check_xp() -> void:
	Progress.apply({})
	_hold(100)                                    # 20 x 1.05 x 1.075 = 22.575 -> 22
	Progress.add_gather("mining", "coal_ore", 30.0, "", 1000)
	_ok(Progress.skill_xp.mining == 22, "100 Impz: 20 XP x 1.05 x 1.075 rounded down = 22 (got %d)" % Progress.skill_xp.mining)
	_ok(Progress.player_xp == 30, "the steps never touch player XP")
	Progress.apply({})
	_hold(1)
	Progress.add_gather("mining", "coal_ore", 30.0, "", 1000)
	_ok(Progress.skill_xp.mining == 21, "1 Imp: only D-122's +5%")


func _check_rested() -> void:
	Progress.apply({})
	Look.state = "none"
	_ok(Progress.rested_cap() == Progress.RESTED_CAP, "no Impz: D-141's two hours")
	Progress.last_gather = 1000
	_ok(Progress.rested_now(1000 + 48 * 3600) == 7200.0, "two days away fills two hours")
	_hold(50)
	_ok(Progress.rested_cap() == 10800.0, "50 Impz: a three-hour bank")
	_ok(Progress.rested_now(1000 + 48 * 3600) == 10800.0, "50 Impz: two days away fills three hours")
	_ok(Progress.rested_now(1000 + 6 * 3600) == 3600.0, "the bank fills at D-141's pace: 6 hours away is 1 hour")
	Progress.apply({rested = 10800.0})
	_ok(Progress.rested == 10800.0, "a full three-hour bank survives loading before the wallet is counted")
	Progress.apply({})


func _check_prices() -> void:
	var id := ""
	for k in GameData.items:
		if GameData.sell_price(k) >= 20 and GameData.buy_price(k) > 0:
			id = k
			break
	_ok(id != "", "found an item the merchant trades both ways")
	_hold(100)
	_ok(HolderBuffs.sell_price(id) == GameData.sell_price(id) and HolderBuffs.buy_price(id) == GameData.buy_price(id),
			"100 Impz: the merchant's prices are the same as for everyone")
	var coins := Inventory.coins
	Inventory.coins = 100000
	var had := Inventory.count(id)
	if Inventory.buy(id, 1):
		_ok(Inventory.coins == 100000 - GameData.buy_price(id), "buying charges the plain price")
		Inventory.sell(id, 1)
		_ok(Inventory.coins == 100000 - GameData.buy_price(id) + GameData.sell_price(id), "selling pays the plain price")
	_ok(Inventory.count(id) == had, "the item went back")
	Inventory.coins = coins


func _check_server_count() -> void:
	_hold(250)                                    # what impz.club told the game
	HolderBuffs.checked = {impz = 30, settled = 4, next_in = 3600, at = Time.get_unix_time_from_system()}
	_ok(HolderBuffs.held() == 30 and HolderBuffs.count() == 4, "the server's count wins: 30 held, 4 settled")
	_ok(HolderBuffs.total("rested") == 20.0 and HolderBuffs.total("xp") == 0.0, "only settled Impz reach steps (4: the 3 Impz step)")
	_ok(HolderBuffs.next_settle() > 3590 and HolderBuffs.next_settle() <= 3600, "the next Imp settles in about an hour")
	_ok(Progress.is_holder(), "the +5% goes by Impz held, settled or not")
	HolderBuffs.checked = {impz = 0, settled = 0, next_in = 0, at = 0}
	_ok(not Progress.is_holder() and HolderBuffs.count() == 0, "the server says none: no bonus, whatever impz.club said here")
	HolderBuffs.checked = {}
	_ok(HolderBuffs.count() == 250, "no server count: back to impz.club's (TEST)")


func _check_menu() -> void:
	_hold(35)
	HolderBuffsMenu.visible = true
	HolderBuffsMenu._refresh()
	var active := 0
	var dim := 0
	for c in HolderBuffsMenu._list.get_children():
		if c is PanelContainer:
			if c.modulate.a > 0.99:
				active += 1
			else:
				dim += 1
	_ok(active == 5 and dim == 2, "35 Impz: the +5%% and 4 steps in full, 2 greyed out (got %d, %d)" % [active, dim])
	HolderBuffsMenu.close()
