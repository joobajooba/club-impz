extends Modal
## The Impz Buffs menu (D-149, the user on 2026-12-10), the HolderBuffsMenu autoload. B opens and closes it, Esc
## closes it. It counts the Impz in the connected wallet (Look.imps, read from impz.club) and lists the holder
## buffs: D-122's +5% skill XP for any Imp, then one preset buff every 10 Impz up to 100 (HolderBuffs.LADDER).
## A buff the wallet hasn't reached is greyed out; one it has is shown in full, marked Active.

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
			status = "No wallet connected. Connect one in your Profile (P) to count your Impz."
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
	top.add_child(UIKit.label("%d Impz" % n, UIKit.RARE, 22))
	# what's active now
	var totals := HBoxContainer.new()
	totals.add_theme_constant_override("separation", 18)
	_list.add_child(totals)
	var xp_now := HolderBuffs.total("xp") + (5.0 if n > 0 else 0.0)
	for t in [["Skill XP", "+" + HolderBuffs.pct(xp_now)], ["Merchant pays", "+" + HolderBuffs.pct(HolderBuffs.total("sell"))],
			["Merchant charges", "-" + HolderBuffs.pct(HolderBuffs.total("buy"))]]:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.add_child(UIKit.label(t[0], UIKit.MUTED, 13))
		box.add_child(UIKit.label(t[1], UIKit.GOOD, 20))
		totals.add_child(box)
	var next := _next_step(n)
	if next >= 0:
		var need: int = HolderBuffs.LADDER[next][0]
		_note("%d more Impz for the next buff (%d Impz)." % [need - n, need])
	else:
		_note("Every buff unlocked.")
	_list.add_child(UIKit.divider())
	# the ladder
	_row("1 Imp", "Skill XP", "+5.00%", n >= 1, "Any Imp holder (D-122)")
	for i in HolderBuffs.LADDER.size():
		var s: Array = HolderBuffs.LADDER[i]
		var sign := "-" if s[1] == "buy" else "+"
		_row("%d Impz" % s[0], HolderBuffs.LABELS[s[1]], sign + HolderBuffs.pct(s[2]), HolderBuffs.has_step(i, n), _total_line(s[1], int(s[0])))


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
	var sign := "-" if kind == "buy" else "+"
	return "Total at %d Impz: %s%s" % [at, sign, HolderBuffs.pct(HolderBuffs.total(kind, at))]


func _next_step(n: int) -> int:
	for i in HolderBuffs.LADDER.size():
		if n < int(HolderBuffs.LADDER[i][0]):
			return i
	return -1


func _short(address: String) -> String:
	return address if address.length() < 12 else address.substr(0, 6) + "…" + address.substr(address.length() - 4)
