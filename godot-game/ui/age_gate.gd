extends CanvasLayer
## Asks "How old are you?" before the game joins the server (autoload "AgeGate", D-153). Everyone can play, but:
## - 13 or under: no chat and no list of other players;
## - under 18: no wallet, so they are guests (and the jester's promo needs a wallet).
## The server decides this too (game-server/server.mjs): Net sends the answer in its hello.
##
## - The answer is saved only on this device (user://age_group, the browser's storage on the web). It isn't in the save, on
##   the account or in the server's records. Only the group is kept, never an age or a birthday.
## - The question is asked plainly, without saying what depends on it, so there's no nudge to pick an older one.
## - It can't be changed in the game. An answer under 18 is asked again after a year, because players grow up.
## - Desktop testing: `--age=13_under`, `--age=14_17` or `--age=18_plus` answers it. Bots count as 18 or over.

signal answered

const FILE := "user://age_group"
const CHILD := "13_under"
const TEEN := "14_17"
const ADULT := "18_plus"
const GROUPS := {CHILD: "13 or under", TEEN: "14 to 17", ADULT: "18 or over"}
const ASK_AGAIN := 365 * 24 * 3600      # seconds

var group := ""                         # "" until answered
var file := FILE                        # the test keeps its answers elsewhere
var _picked := ""
var _choices := {}                      # group -> its button
var _go: Button


func _ready() -> void:
	layer = 30                          # over everything, the loading screen too
	add_to_group("modal")               # the Imp stands still while it's open
	group = _from_args()
	if group == "":
		group = read_answer(file, Time.get_unix_time_from_system())
	visible = group == "" and DisplayServer.get_name() != "headless"
	if visible:
		_build()


func known() -> bool:
	return group != ""


## May this player chat and see the list of players? False until they've answered.
func can_chat() -> bool:
	return group in [TEEN, ADULT]


## May this player connect a wallet and sign in with it? False until they've answered.
func can_link_wallet() -> bool:
	return group == ADULT


func answer(value: String) -> void:
	group = value
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_string("%s %d" % [value, int(Time.get_unix_time_from_system())])
	visible = false
	answered.emit()


## The stored answer: "" when there is none, it's unreadable, or it's an under 18 one from over a year ago.
static func read_answer(path: String, now: float) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var parts := FileAccess.get_file_as_string(path).strip_edges().split(" ")
	if parts[0] == ADULT:
		return ADULT
	if parts[0] in [CHILD, TEEN] and parts.size() == 2 and now - parts[1].to_float() < ASK_AGAIN:
		return parts[0]
	return ""


static func _from_args() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot"):
			return ADULT
		if a.begins_with("--age=") and GROUPS.has(a.trim_prefix("--age=")):
			return a.trim_prefix("--age=")
	return ""


## Menus close whatever else is open; this one only goes away when it's answered.
func close() -> void:
	pass


func _unhandled_key_input(_event: InputEvent) -> void:
	if visible:
		get_viewport().set_input_as_handled()   # no menu or chat opens behind the question


func _pick(value: String) -> void:
	_picked = value
	for g in _choices:
		_choices[g].set_pressed_no_signal(g == value)
	_go.disabled = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.065, 0.08, 0.96)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	panel.add_theme_stylebox_override("panel", UIKit.panel())
	centre.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := UIKit.title("How old are you?", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(UIKit.divider())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	for g in GROUPS:
		var b := UIKit.button(GROUPS[g], true, _pick.bind(g))
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		_choices[g] = b
	var note := UIKit.label("Your answer is only saved on this device.", UIKit.MUTED, 14)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	_go = UIKit.button("Continue", false, func(): answer(_picked))
	_go.custom_minimum_size = Vector2(0, 50)
	box.add_child(_go)
	_choices[CHILD].grab_focus.call_deferred()
