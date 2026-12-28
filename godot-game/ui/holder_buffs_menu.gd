extends Modal
## The Impz Buffs menu (D-149's B menu, the user on 2026-12-10), the HolderBuffsMenu autoload. B opens and closes
## it, Esc closes it. It counts the Impz in the connected wallet (the server's count when it keeps one, else
## Look.imps from impz.club), how many have settled, and lists the holder buffs: D-122's +5% skill XP for any Imp,
## then the steps of HolderBuffs.LADDER (holder_progress.md). A buff the wallet hasn't reached is greyed out; one
## it has is shown in full, marked Active.

const DIM := Color(1, 1, 1, 0.38)                # a buff not reached yet


func _ready() -> void:
	super._ready()
	_title.text = "Impz Buffs"
	Look.wallet_changed.connect(_refresh)


func open_menu() -> void:
	Look.sync_wallet()                           # the wallet the Profile panel has linked right now
	visible = true
	_refresh()


func _can_open() -> bool:
	var main := get_tree().get_first_node_in_group("game_main")
	if main == null or main.get("free_cam") != null or main.get("busy"):
		return false
	if Chat and Chat.is_typing():
		return false
	for n in get_tree().get_nodes_in_group("modal"):   # another menu is open
		if n != self and n.visible:
			return false
	return true


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.alt_pressed or k.ctrl_pressed:
		return
	if visible:
		if k.keycode == KEY_ESCAPE or k.is_action("holder_buffs"):
			close()
			get_viewport().set_input_as_handled()
	elif k.is_action("holder_buffs") and _can_open():
		open_menu()
		get_viewport().set_input_as_handled()


func _render() -> void:
	var n := HolderBuffs.count()
	# the wallet and its count
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	_list.add_child(top)
	var status := ""
	match Look.state:
		"none":
			status = "No wallet connected. Connect one in your Profile (P) to count your Impz." if AgeGate.can_link_wallet() else "You're playing as a guest."
		"loading":
			status = "Counting the Impz in your wallet…"
		"error":
			status = "Couldn't count your Impz: %s" % Look.error
		_:
			status = "Wallet %s" % _short(Look.wallet)
	var sl := UIKit.label(status, UIKit.MUTED, 14)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sl)
	var held := HolderBuffs.held()
	top.add_child(UIKit.label("%d Impz" % held, UIKit.RARE, 22))
	if HolderBuffs.checked.has("settled"):
		var wait := HolderBuffs.next_settle()
		_note("%d of them settled: an Imp counts toward the steps once it has been in your wallet for %d hours, so a set of Impz can't be passed around.%s"
				% [n, HolderBuffs.SETTLE_HOURS, (" The next settles in %s." % _hours(wait)) if wait > 0 else ""])
	# what's active now
	var totals := HBoxContainer.new()
	totals.add_theme_constant_override("separation", 18)
	_list.add_child(totals)
	for kind in ["xp"] + HolderBuffs.kinds().filter(func(k): return k != "xp"):
		var value := ""
		match kind:
			"xp":                                    # the +5% and the steps multiply, as Progress.add_gather does
				value = "+" + HolderBuffs.pct(_xp_with_bonus(HolderBuffs.total("xp")) if held > 0 else 0.0)
			"rested":
				value = _hours(int(Progress.RESTED_CAP + HolderBuffs.rested_bonus()))
			_:
				value = HolderBuffs.amount(kind, HolderBuffs.total(kind))
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.add_child(UIKit.label(HolderBuffs.LABELS[kind], UIKit.MUTED, 13))
		box.add_child(UIKit.label(value, UIKit.GOOD, 20))
		totals.add_child(box)
	var next := _next_step(n)
	if next >= 0:
		var need: int = HolderBuffs.LADDER[next][0]
		_note("%d more%s Impz for the next buff (%d Impz)." % [need - n, " settled" if HolderBuffs.checked.has("settled") else "", need])
	else:
		_note("Every buff unlocked.")
	_list.add_child(UIKit.divider())
	# the ladder
	_row("1 Imp", "Skill XP", "+5.00%", held >= 1, "Any Imp holder (D-122)")
	for i in HolderBuffs.LADDER.size():
		var s: Array = HolderBuffs.LADDER[i]
		_row("%d Impz" % s[0], HolderBuffs.LABELS[s[1]], HolderBuffs.amount(s[1], s[2]), HolderBuffs.has_step(i, n), _total_line(s[1], int(s[0])))


## One buff: how many Impz it takes, what it gives, and Active or the Impz still needed.
func _row(need: String, what: String, amount: String, active: bool, sub: String) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.slot(UIKit.SLOT, UIKit.GOLD if active else UIKit.OUTLINE, 1, 10.0))
	card.modulate = Color.WHITE if active else DIM
	_list.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	card.add_child(line)
	var nl := UIKit.label(need, UIKit.RARE if active else UIKit.MUTED, 17)
	nl.custom_minimum_size = Vector2(96, 0)
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(nl)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_child(UIKit.label("%s %s" % [what, amount], Color.WHITE, 17))
	mid.add_child(UIKit.label(sub, UIKit.MUTED, 12))
	line.add_child(mid)
	var state := UIKit.label("Active" if active else "Locked", UIKit.GOOD if active else UIKit.MUTED, 15)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(state)


func _total_line(kind: String, at: int) -> String:
	if kind == "rested":
		return "Rested bank at %d Impz: %s (2 h for everyone, D-141)" % [at, _hours(int(Progress.RESTED_CAP + HolderBuffs.total(kind, at) * 60.0))]
	if kind == "xp":
		return "Skill XP at %d Impz, with the +5%%: +%s" % [at, HolderBuffs.pct(_xp_with_bonus(HolderBuffs.total(kind, at)))]
	return "Total at %d Impz: %s" % [at, HolderBuffs.amount(kind, HolderBuffs.total(kind, at))]


## The skill XP percent with D-122's +5% and `steps` percent from the ladder, multiplied: 5.0 -> 10.25.
func _xp_with_bonus(steps: float) -> float:
	return (Progress.HOLDER_BONUS * (1.0 + steps / 100.0) - 1.0) * 100.0 + 0.000001   # 7.625 shows as 7.63, not 7.62


## 9000 -> "2 h 30 min", 3600 -> "1 h", 600 -> "10 min".
func _hours(secs: int) -> String:
	var h := secs / 3600
	var m := (secs % 3600 + 59) / 60
	if m == 60:
		h += 1
		m = 0
	if h > 0 and m > 0:
		return "%d h %d min" % [h, m]
	return ("%d h" % h) if h > 0 else ("%d min" % maxi(1, m))


func _next_step(n: int) -> int:
	for i in HolderBuffs.LADDER.size():
		if n < int(HolderBuffs.LADDER[i][0]):
			return i
	return -1


func _short(address: String) -> String:
	return ProfileUI.WalletBridge.short_address(address)
