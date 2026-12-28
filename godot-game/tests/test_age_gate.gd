extends Node
## Headless test for the age question (ui/age_gate.gd, D-153) and for shortened wallet addresses on screen.
## Run from the repo root:  godot --headless --path godot-game res://tests/test_age_gate.tscn
## Exits with the number of failed checks (0 = all passed). It never touches the player's stored answer.

const W := "0x71c7000000000000000000000000000000d8976f"
const TMP := "user://test_age_group"

var _fails := 0


func _ready() -> void:
	Save.enabled = false
	_stored()
	_question()
	_screens("", false, false)
	_screens(AgeGate.CHILD, false, false)
	_screens(AgeGate.TEEN, true, false)
	_screens(AgeGate.ADULT, true, true)
	_addresses()
	print("all passed" if _fails == 0 else "%d failed" % _fails)
	get_tree().quit(_fails)


func _stored() -> void:
	var now := 2_000_000_000.0
	_ok(AgeGate.read_answer("user://no_such_file", now) == "", "no answer yet: ask")
	_ok(_read("18_plus 1", now) == AgeGate.ADULT, "18 or over is remembered")
	for g in [AgeGate.CHILD, AgeGate.TEEN]:
		_ok(_read("%s %d" % [g, int(now - 1000)], now) == g, "%s is remembered" % g)
		_ok(_read("%s %d" % [g, int(now - AgeGate.ASK_AGAIN - 1)], now) == "", "%s is asked again after a year" % g)
	_ok(_read("grown_up 1", now) == "" and _read("", now) == "" and _read("14_17", now) == "", "anything else: ask")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _read(text: String, now: float) -> String:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return AgeGate.read_answer(TMP, now)


## The window itself: nothing to continue with until a choice is made, then the answer is kept and it closes.
func _question() -> void:
	AgeGate.file = TMP
	AgeGate.group = ""
	AgeGate._build()
	AgeGate.visible = true
	_ok(AgeGate._go.disabled and not AgeGate.known(), "nothing is chosen for the player")
	AgeGate.close()
	_ok(AgeGate.visible, "other menus can't close the question")
	AgeGate._choices[AgeGate.ADULT].pressed.emit()
	AgeGate._choices[AgeGate.CHILD].pressed.emit()
	_ok(not AgeGate._go.disabled and not AgeGate.known() and not AgeGate._choices[AgeGate.ADULT].button_pressed, "a wrong click can be changed before Continue")
	AgeGate._go.pressed.emit()
	_ok(AgeGate.group == AgeGate.CHILD and not AgeGate.visible, "Continue answers and closes it")
	_ok(AgeGate.read_answer(TMP, Time.get_unix_time_from_system()) == AgeGate.CHILD, "the answer is kept for next time")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


## What each answer shows: whether chat and the wallet should be there.
func _screens(group: String, chat: bool, wallet: bool) -> void:
	var who := group if group != "" else "not answered"
	AgeGate.group = group
	AgeGate.answered.emit()
	ProfileUI.account.wallet = W                      # as if a wallet had been linked before
	ProfileUI.account.session = "s"
	_ok(Net._account() == ([W, "s"] if wallet else ["", ""]), "%s: the server is %s the sign-in" % [who, "sent" if wallet else "never sent"])
	ProfileUI.account.wallet = ""
	ProfileUI.account.session = ""
	_ok(ProfileUI.connect_button.visible == wallet and ProfileUI.account.visible == wallet, "%s: connecting a wallet is %s" % [who, "offered" if wallet else "not offered"])
	_ok(Chat._tabs.global.visible == chat and Chat._input_row.visible == chat, "%s: global chat is %s" % [who, "there" if chat else "hidden"])
	Chat._lines.global.clear()
	Chat.add_chat("Someone", "hello")
	_ok(Chat._lines.global.size() == (1 if chat else 0), "%s: a chat line is %s" % [who, "shown" if chat else "dropped"])


func _addresses() -> void:
	ProfileUI._on_connected(W, 4663)
	ProfileUI.open_menu()
	for menu in [HolderBuffsMenu, Customizer, ProfileMenu]:
		_ok(menu._short(W) == "0x71c7…8976f", "%s shortens it like the website" % menu.name)
	Look.wallet = W
	ProfileMenu.tab = "information"
	ProfileMenu.open()
	var texts := []
	_texts(get_tree().root, texts)
	_ok(texts.any(func(t): return "0x71c7…8976f" in t), "the short address is on screen")
	_ok(not texts.any(func(t): return W in t.to_lower()), "the full address is nowhere, tooltips included")


func _texts(n: Node, out: Array) -> void:
	for key in ["text", "tooltip_text", "placeholder_text"]:
		if key in n:
			out.append(str(n.get(key)))
	for c in n.get_children():
		_texts(c, out)


func _ok(good: bool, what: String) -> void:
	print("ok   " if good else "FAIL ", what)
	if not good:
		_fails += 1
