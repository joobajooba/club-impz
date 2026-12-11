extends Node
## The merchant's prices for the server (docs/server_saving.md section 3): res://data/prices.json is
## GameData.sell_price for every item, which game-server/saves.mjs reads to work out what a save is worth.
## Run from the repo root:
##   godot --headless --path godot-game res://tests/test_prices.tscn             (checks the file is current)
##   godot --headless --path godot-game res://tests/test_prices.tscn -- --write  (writes it)
## Exits with the number of failed checks (0 = all passed). It never writes the player's save.

const FILE := "res://data/prices.json"


func _ready() -> void:
	Save.enabled = false
	var want := {}
	var ids: Array = GameData.items.keys()
	ids.sort()
	for id in ids:
		var p := GameData.sell_price(id)
		if p > 0:
			want[id] = p
	var fails := 0
	if "--write" in OS.get_cmdline_user_args():
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify(want, "\t", false) + "\n")
		f.close()
		print("prices: wrote %d items to %s" % [want.size(), FILE])
	else:
		var have = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		if not have is Dictionary:
			fails += 1
			print("FAIL %s is missing: run this test with -- --write" % FILE)
		else:
			for id in want:
				if int(have.get(id, -1)) != want[id]:
					fails += 1
					print("FAIL %s: file says %s, GameData %d" % [id, str(have.get(id)), want[id]])
			for id in have:
				if not want.has(id):
					fails += 1
					print("FAIL %s is in the file but has no price" % id)
			if fails > 0:
				print("prices changed: run this test with -- --write and commit %s" % FILE)
		print("prices: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	get_tree().quit(fails)
