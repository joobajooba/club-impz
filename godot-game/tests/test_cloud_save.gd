extends Node
## Headless test for saving on the server, the game's side (autoload/save.gd on_server; docs/server_saving.md).
## The server's messages are fed in by hand and what the game would send is caught. Run from the repo root:
##   godot --headless --path godot-game res://tests/test_cloud_save.tscn
## Exits with the number of failed checks (0 = all passed). It never writes the player's save.

const W := "0x1212121212121212121212121212121212121212"
const W2 := "0x3434343434343434343434343434343434343434"

var _fails := 0
var _sent: Array = []                  # [rev, coins] per save the game sent


func _ready() -> void:
	Save.enabled = false
	Save.send_cloud = func(rev: int, data: Dictionary) -> void: _sent.append([rev, int(data.inventory.coins)])
	Save.cloud = {wallet = "", rev = 0}
	Inventory.coins = 0
	Inventory.earn(50)

	_msg({t = "cloud", wallet = W, rev = 0, data = null})
	_ok(Save.cloud_on and Save.cloud.wallet == W, "signed in: the server keeps the save")
	_ok(_sent == [[0, 50]], "no save on the server yet: this device's progress is claimed (%s)" % str(_sent))
	Inventory.earn(10)
	Save.write()
	_ok(_sent.size() == 1, "one save at a time: a change while waiting isn't sent yet")
	_msg({t = "saved", rev = 1})
	_ok(Save.cloud.rev == 1 and _sent.size() == 2 and _sent[1] == [1, 60], "after the answer the change goes, from the new copy (%s)" % str(_sent))
	_msg({t = "saved", rev = 2})
	Save.write()
	_ok(_sent.size() == 2, "nothing new: nothing sent")

	var tool: String = GameData.tools_of.pickaxe[1].id
	Inventory.owned.pickaxe.append(tool)
	Inventory.sync_tools()
	_msg({t = "save_refused", why = "too_fast_worth", rev = 5, data = _data(7)})
	_ok(Inventory.coins == 7 and Save.cloud.rev == 5, "refused: the server's copy is loaded (%d coins, rev %d)" % [Inventory.coins, Save.cloud.rev])
	_ok(Inventory.owned.pickaxe.size() == 1 and not Inventory.items.has(tool), "a loaded copy replaces the tools too, not adds to them")
	_ok(_sent.size() == 2, "the loaded copy isn't sent back")

	_msg({t = "cloud", off = true})
	Inventory.earn(3)
	Save.write()
	_ok(not Save.cloud_on and _sent.size() == 2, "offline: saves stay on the device")
	_msg({t = "cloud", wallet = W, rev = 5, data = _data(7)})
	_ok(_sent.size() == 3 and _sent[2] == [5, 10], "back online, in step with the server: the offline play goes up (%s)" % str(_sent))
	_msg({t = "saved", rev = 6})

	_msg({t = "cloud", off = true})
	_msg({t = "cloud", wallet = W, rev = 9, data = _data(99)})
	_ok(Inventory.coins == 99 and Save.cloud.rev == 9 and _sent.size() == 3, "another device saved since: its copy is loaded, not overwritten")

	_msg({t = "cloud", off = true})
	_msg({t = "cloud", wallet = W2, rev = 0, data = null})
	_ok(Inventory.coins == 0 and Save.cloud.wallet == W2 and _sent.size() == 3, "another wallet with no save starts fresh: no copying progress across")
	Inventory.earn(4)
	Save.write()
	_ok(_sent.size() == 4 and _sent[3] == [0, 4], "and its own progress is saved from there")

	_msg({t = "cloud", off = true})
	Save.cloud = {wallet = "", rev = 0}
	Inventory.coins = 0
	print("cloud save: %s" % ("all passed" if _fails == 0 else "%d failed" % _fails))
	get_tree().quit(_fails)


func _msg(m: Dictionary) -> void:
	Save.on_server(m)


func _data(coins: int) -> Dictionary:
	var d := Save.state().duplicate(true)
	d.inventory.coins = coins
	d.inventory.items = {}
	d.inventory.owned = {}
	return d


func _ok(cond: bool, what: String) -> void:
	if not cond:
		_fails += 1
		print("FAIL ", what)
