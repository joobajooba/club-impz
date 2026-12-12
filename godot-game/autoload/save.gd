extends Node
## Keeps the player's progress between visits, as the Save autoload: items, tools, coins, bought
## rows, the stable, the Imp's look (Look.worn) and the title and emblem equipped on the profile
## (ui/profile/profile_menu.gd; whether those also save to the account is an Open question). Energy already keeps itself (Inventory.ENERGY_FILE).
##
## TEST, on this device only: the file is user://save.json (the browser's storage in the web
## build), so a player can edit it. That is fine while nothing is worth anything. Once the server
## is connected (Api, ACCOUNTS-AND-DATA section 9), the server keeps the real copy and every change
## goes through a server function; this file is then only for playing offline.
## Ids the game no longer knows are dropped on load, so an old save never breaks a newer build.
##
## Saving on the server, step 1 (docs/server_saving.md, Proposed; BUILD-ROADMAP M6): when the player signs in
## and the game server keeps saves, Net passes on the server's copy (on_server) and every write is sent
## there too, one at a time. The file remembers which wallet and which server copy (`cloud.rev`) it was last
## in step with, so: offline play on that wallet goes up next time; a guest's progress is claimed by the
## first wallet that signs in with no save yet; another wallet's progress is never copied across. Before
## the server's copy replaces this one, the old file is kept as user://save_backup.json.

const FILE := "user://save.json"
const BACKUP := "user://save_backup.json"
const VERSION := 1
const DELAY := 1.0           # seconds of quiet before writing, so a burst of changes is one write

signal cloud_changed                     # cloud_on turned on or off
var cloud := {wallet = "", rev = 0}      # the server copy this save was last in step with
var cloud_on := false                    # the server keeps this player's save right now
## How a save goes to the server: (rev, data). Net.send_save; the test swaps it.
var send_cloud: Callable = func(rev: int, data: Dictionary) -> void: Net.send_save(rev, data)
var _cloud_json := ""                    # the state the server has ("" = unknown: send the next write)
var _sent_json := ""                     # the state waiting for the server's answer ("" = none)
var _resend := false                     # something changed while waiting

## The title and emblem equipped on the player profile (ids, "" = none). Kept here rather than in the
## ProfileMenu autoload so they are loaded before any menu or the HUD reads them.
signal profile_changed
var profile := {title = "", emblem = "", x = "", x_confirmed = ""}   # x: the X handle linked in the jester's menu

var _timer := Timer.new()


func _ready() -> void:
	_timer.one_shot = true
	_timer.wait_time = DELAY
	_timer.timeout.connect(write)
	add_child(_timer)
	read()
	for s in [Inventory.changed, Inventory.coins_changed, Inventory.held_changed, Stable.changed, Look.changed, profile_changed, Progress.changed]:
		s.connect(func(_a = null): _timer.start())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if not _timer.is_stopped():
			write()


func state() -> Dictionary:
	return {
		version = VERSION,
		inventory = {
			items = Inventory.items, owned = Inventory.owned, held = Inventory.held,
			in_hand = Inventory.in_hand, coins = Inventory.coins, extra_rows = Inventory.extra_rows,
			refill_period = Inventory.refill_period, sockets = Inventory.sockets, unfolded = Inventory.unfolded,
			quests_done = Inventory.quests_done,
		},
		stable = {
			animals = Stable.animals, follower = Stable.follower, team = Stable.team,
			extra_slots = Stable.extra_slots, wins_period = Stable.wins_period,
			paid_wins = Stable.paid_wins, next_uid = Stable._next_uid,
		},
		look = Look.worn,
		profile = profile,
		progress = Progress.state(),
	}


## Equip a title or an emblem on the profile ("title" or "emblem", "" = none).
func equip(kind: String, id: String) -> void:
	if not profile.has(kind) or profile[kind] == id:
		return
	profile[kind] = id
	profile_changed.emit()


## Off while a headless test runs (tests/), so it never overwrites the player's save.
var enabled := true


func write() -> void:
	_timer.stop()
	var data := state()
	if enabled:
		_write_file(FILE, data)
	_send_cloud(data)


func _write_file(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		var file := data.duplicate()
		file.cloud = cloud
		f.store_string(JSON.stringify(file))


func read() -> void:
	if not FileAccess.file_exists(FILE):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(FILE)) != OK:
		return
	var data = json.data
	if not data is Dictionary or int(data.get("version", 0)) != VERSION:
		return
	_apply(data)
	var c = data.get("cloud", {})
	if c is Dictionary:
		cloud = {wallet = str(c.get("wallet", "")).to_lower(), rev = maxi(0, int(c.get("rev", 0)))}


# --- the server's copy (Net calls on_server) -------------------------------------------------------

func on_server(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"cloud":
			_sent_json = ""
			_resend = false
			if msg.get("off", false):
				_set_cloud(false)
				return
			var wallet := str(msg.get("wallet", "")).to_lower()
			var rev := int(msg.get("rev", 0))
			var data = msg.get("data")
			var in_step: bool = cloud.wallet == wallet and int(cloud.rev) == rev
			_cloud_json = ""                          # send this game's state next, unless the server's is loaded
			if data is Dictionary and not in_step:    # the server's copy is newer, or this file is another wallet's
				_replace(data)
			elif data == null and cloud.wallet != "" and cloud.wallet != wallet:
				_replace({version = VERSION})         # another wallet's progress: this wallet starts fresh
			cloud = {wallet = wallet, rev = rev}
			_set_cloud(true)
			write()
		"saved":
			cloud.rev = int(msg.get("rev", cloud.rev))
			_cloud_json = _sent_json
			_sent_json = ""
			_resend = false
			write()                                   # keeps the new rev in the file; sends again if it changed meanwhile
		"save_refused":
			_sent_json = ""
			_resend = false
			var data = msg.get("data")
			_replace(data if data is Dictionary else {version = VERSION})
			cloud.rev = int(msg.get("rev", 0))
			Inventory.message.emit("Loaded your saved progress from the server." if str(msg.get("why", "")) == "stale"
					else "The server couldn't accept that save, so its last copy is loaded.")
			write()
		"save_failed":                                # the server couldn't reach its store: try with the next change
			_sent_json = ""
			if _resend:
				_resend = false
				write()


func _send_cloud(data: Dictionary) -> void:
	if not cloud_on:
		return
	var text := JSON.stringify(data)
	if text == _cloud_json:
		return
	if _sent_json != "":
		_resend = true                                # one at a time: goes when the answer comes
		return
	_sent_json = text
	send_cloud.call(int(cloud.rev), data)


func _set_cloud(on: bool) -> void:
	if cloud_on != on:
		cloud_on = on
		cloud_changed.emit()


## Loads a save over the one in play, keeping the old one in BACKUP first. The menus and the HUD redraw.
func _replace(data: Dictionary) -> void:
	if enabled:
		_write_file(BACKUP, state())
	_apply(data)
	_cloud_json = JSON.stringify(state())
	Inventory.coins_changed.emit(Inventory.coins)
	Inventory.held_changed.emit(Inventory.held[Inventory.in_hand])
	Stable.changed.emit()
	Progress.changed.emit()
	profile_changed.emit()


func _apply(data: Dictionary) -> void:
	_apply_inventory(data.get("inventory", {}))
	_apply_stable(data.get("stable", {}))
	var prog = data.get("progress", {})
	if prog is Dictionary:
		Progress.apply(prog)              # skill XP, player XP, prestige (TEST until the server grants XP)
	var look = data.get("look", {})
	if look is Dictionary:
		Look.wear(look)               # trait ids the build no longer has fall back to the base imp (Look.shown)
	var prof = data.get("profile", {})
	if prof is Dictionary:            # ids the build doesn't know are hidden by the profile menu, not dropped
		for kind in profile:
			profile[kind] = str(prof.get(kind, ""))


func _apply_inventory(inv: Dictionary) -> void:
	for kind in GameData.TOOL_KINDS:                      # from the starting tools, as on a new game
		Inventory.owned[kind] = [GameData.tools_of[kind][0].id]
		Inventory.held[kind] = Inventory.owned[kind][0]
	var items := {}
	for old in inv.get("items", {}):
		var id := GameData.current_id(str(old))           # an older build's id (D-151: the old hunting animals)
		if (GameData.items.has(id) or GameData.tools.has(id)) and int(inv.items[old]) > 0:   # tools: the unequipped ones
			items[id] = int(items.get(id, 0)) + int(inv.items[old])
	Inventory.items = items
	for kind in GameData.TOOL_KINDS:
		var list: Array = Inventory.owned[kind]          # always keeps the free tier 1 tool
		for old in inv.get("owned", {}).get(kind, []):
			var id := GameData.current_id(str(old))
			if GameData.tools.has(id) and GameData.tools[id].kind == kind and not id in list:
				list.append(id)
		list.sort_custom(func(a, b): return GameData.tools[a].tier < GameData.tools[b].tier)
		var held: String = GameData.current_id(str(inv.get("held", {}).get(kind, "")))
		if held in list:
			Inventory.held[kind] = held
	var sockets := {}                                     # inlays (D-130, D-134); sync_tools drops those of tools not owned
	for old in inv.get("sockets", {}):
		var id := GameData.current_id(str(old))
		var gem := GameData.current_id(str(inv.sockets[old]))
		if GameData.tools.has(id) and GameData.items.has(gem):
			sockets[id] = gem
	Inventory.sockets = sockets
	Inventory.unfolded = {}
	for flag in inv.get("unfolded", {}):
		Inventory.unfolded[str(flag)] = true
	Inventory.sync_tools()                                # one equipped per kind, the rest in the grid
	if inv.get("in_hand", "") in GameData.TOOL_KINDS:
		Inventory.in_hand = inv.in_hand
	Inventory.coins = maxi(0, int(inv.get("coins", 0)))
	Inventory.extra_rows = clampi(int(inv.get("extra_rows", 0)), 0, GameData.EXTRA_ROWS_MAX)
	Inventory.refill_period = int(inv.get("refill_period", -1))
	Inventory.quests_done = {}
	var done = inv.get("quests_done", {})
	if done is Dictionary:
		for id in done:
			if GameData.quest(str(id)) != {}:
				Inventory.quests_done[str(id)] = int(done[id])


func _apply_stable(st: Dictionary) -> void:
	var animals := []
	for a in st.get("animals", []):
		if a is Dictionary and GameData.tier_row("hunting", GameData.current_id(str(a.get("id", "")))) != {}:
			animals.append({uid = int(a.uid), id = GameData.current_id(str(a.id)), level = int(a.get("level", 1)), xp = int(a.get("xp", 0))})
	Stable.animals = animals
	var uids := animals.map(func(a): return a.uid)
	Stable.follower = int(st.get("follower", -1)) if int(st.get("follower", -1)) in uids else -1
	Stable.team = st.get("team", []).map(func(u): return int(u)).filter(func(u): return u in uids)
	Stable.extra_slots = clampi(int(st.get("extra_slots", 0)), 0, GameData.EXTRA_SLOTS_MAX)
	Stable.wins_period = int(st.get("wins_period", -1))
	Stable.paid_wins = int(st.get("paid_wins", 0))
	Stable._next_uid = maxi(int(st.get("next_uid", 1)), (uids.max() if not uids.is_empty() else 0) + 1)
