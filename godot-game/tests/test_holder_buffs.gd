extends Node
## Headless test for the Impz holder buffs (autoload/holder_buffs.gd, D-149). Run from the repo root:
##   godot --headless --path godot-game res://tests/test_holder_buffs.tscn
## Exits with the number of failed checks (0 = all passed). It never writes the player's save.

var _fails := 0


func _ready() -> void:
	Save.enabled = false
	_check_ladder()
	_check_xp()
	_check_prices()
	_check_menu()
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
	for spec in [[9, 0.0, 0.0, 0.0], [10, 3.75, 0.0, 0.0], [19, 3.75, 0.0, 0.0], [20, 3.75, 5.0, 0.0], [30, 3.75, 5.0, 5.0],
			[69, 7.5, 10.0, 10.0], [100, 15.0, 15.0, 15.0], [250, 15.0, 15.0, 15.0]]:
		_hold(spec[0])
		_ok(HolderBuffs.count() == spec[0], "%d Impz counted" % spec[0])
		_ok(is_equal_approx(HolderBuffs.total("xp"), spec[1]), "%d Impz: +%.2f%% skill XP (got %.2f)" % [spec[0], spec[1], HolderBuffs.total("xp")])
		_ok(is_equal_approx(HolderBuffs.total("sell"), spec[2]), "%d Impz: +%.2f%% sell" % [spec[0], spec[2]])
		_ok(is_equal_approx(HolderBuffs.total("buy"), spec[3]), "%d Impz: -%.2f%% buy" % [spec[0], spec[3]])
	_ok(HolderBuffs.LADDER.size() == 10, "one buff every 10 Impz up to 100")
	for kind in ["xp", "sell", "buy"]:
		_ok(is_equal_approx(HolderBuffs.most(kind), 15.0), "%s tops out at 15.00%%" % kind)


func _check_xp() -> void:
	Progress.apply({})
	_hold(100)                                    # 20 x 1.05 x 1.15 = 24.15 -> 24
	Progress.add_gather("mining", "coal_ore", 30.0, "", 1000)
	_ok(Progress.skill_xp.mining == 24, "100 Impz: 20 XP x 1.05 x 1.15 rounded down = 24 (got %d)" % Progress.skill_xp.mining)
	_ok(Progress.player_xp == 30, "the buffs never touch player XP")
	Progress.apply({})
	_hold(1)
	Progress.add_gather("mining", "coal_ore", 30.0, "", 1000)
	_ok(Progress.skill_xp.mining == 21, "1 Imp: only D-122's +5%")


func _check_prices() -> void:
	var id := ""
	for k in GameData.items:
		if GameData.sell_price(k) >= 20 and GameData.buy_price(k) > 0:
			id = k
			break
	_ok(id != "", "found an item the merchant trades both ways")
	var sell := GameData.sell_price(id)
	var buy := GameData.buy_price(id)
	Look.state = "none"
	_ok(HolderBuffs.sell_price(id) == sell and HolderBuffs.buy_price(id) == buy, "no wallet: the plain prices")
	_hold(100)
	_ok(HolderBuffs.sell_price(id) == roundi(sell * 1.15), "100 Impz: the merchant pays 15% more")
	_ok(HolderBuffs.buy_price(id) == roundi(buy * 0.85), "100 Impz: the merchant charges 15% less")
	_ok(HolderBuffs.buy_price(id) > HolderBuffs.sell_price(id), "still no buy-and-sell-back profit (D-124)")
	var coins := Inventory.coins
	Inventory.coins = 100000
	var had := Inventory.count(id)
	if Inventory.buy(id, 1):
		_ok(Inventory.coins == 100000 - HolderBuffs.buy_price(id), "buying charges the buffed price")
		Inventory.sell(id, 1)
		_ok(Inventory.coins == 100000 - HolderBuffs.buy_price(id) + HolderBuffs.sell_price(id), "selling pays the buffed price")
	_ok(Inventory.count(id) == had, "the item went back")
	Inventory.coins = coins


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
	_ok(active == 4 and dim == 7, "35 Impz: the +5%% and 3 ladder buffs in full, 7 greyed out (got %d, %d)" % [active, dim])
	HolderBuffsMenu.close()
