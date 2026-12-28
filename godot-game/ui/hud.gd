extends CanvasLayer
## The game HUD.
## - Top left, the player card: the Imp's head (drawn from the look it wears), the impz.club username
##   and Imp Coin balance (the account in the Profile menu, ui/profile/account_panel.gd), the player level
##   with its prestige icon and a thin player XP bar (xp_system.md section 6; hover for the XP and any
##   rested time), and the energy bar. Clicking it opens the Profile menu.
## - Under it, the tool bar: five square slots (pickaxe, sword, axe, sickle, rod), each showing the tool of
##   that kind the player uses; everyone starts with the stone ones (and a driftwood rod). The one in hand
##   is lit and held in the Imp's right fist; 1 to 5 or a click takes one out; tools are swapped in the inventory (I)
##   and left click or E swings it (imp_visual.gd ACTIONS).
## - At the bottom, the "F Mine Tin" prompt, a short "+1 Tin ore" line for every pickup (rare drops and
##   new tools are highlighted) and short notices such as "Inventory full". Above them, an XP drop for every
##   gather ("+32 Mining XP", with "rested x2" while rested time lasts).
## - Top centre, level-up toasts (Progress signals): "Mining level 15" with any recipe it unlocked, a bigger
##   one for a player level, prestige and level 50. They never stop play: nothing to close, they fade.
## Colours from UIKit.

const LINE_TIME := 2.6
const XP_TIME := 3.0                          # game_menus.md section 3.1: XP drops fade after 3 seconds
const TOAST_TIME := 4.0
const SKILL_SOUND := "res://assets/sounds/level_up_skill.wav"
const PLAYER_SOUND := "res://assets/sounds/level_up_player.wav"
const ImpVisual := preload("res://scripts/player/imp_visual.gd")
const AccountPanel := preload("res://ui/profile/account_panel.gd")
const WalletBridge := preload("res://ui/profile/wallet_bridge.gd")
const PORTRAIT := 108                         # px on screen (62, then 72, then x1.5 on 2026-12-12)
const PORTRAIT_FOV := 31.0
const PORTRAIT_EYE := Vector3(0, 1.02, -1.6)  # the Imp faces -z
const PORTRAIT_AIM := Vector3(0, 0.95, 0)
const SLOT_SIZE := 87                         # 50, then 58, then x1.5 on 2026-12-12
const TOOLBAR := ["pickaxe", "sword", "axe", "sickle", "rod"]   # keys 1 to 5
const SLOT_GAP := 10
const CARD_WIDTH := 5 * SLOT_SIZE + 4 * SLOT_GAP   # the card is as wide as the tool bar

var _card: PanelContainer
var _energy_bar: ProgressBar
var _energy_text: Label
var _name: Label
var _title: Label
var _coins: Label
var _portrait: SubViewport
var _slots := {}             # tool kind -> {box, icon, key}
var _tool_name: Label
var _prompt: PanelContainer
var _keys: Array = []        # [key label, text label] x 2
var _loot: VBoxContainer
var _level_row: HBoxContainer
var _prestige_icon: TextureRect
var _level_text: Label
var _xp_bar: ProgressBar
var _xp_box: VBoxContainer
var _toasts: VBoxContainer
var _xp_pending := {}        # skill -> XP this frame (a gather and its rare drop make one line)
var _levels_pending := {}    # skill ("" = the player level) -> {level, recipes}: one toast per skill a frame
var _sounds := {}            # "skill" / "player" -> AudioStreamPlayer


func _ready() -> void:
	layer = 5
	add_to_group("hud")
	_build()
	_on_energy(Inventory.energy)
	_on_held("")
	_on_account()
	Inventory.energy_changed.connect(_on_energy)
	Inventory.held_changed.connect(_on_held)
	Inventory.changed.connect(_on_held.bind(""))
	Inventory.looted.connect(_on_looted)
	Inventory.message.connect(_on_message)
	Look.changed.connect(_redraw_portrait)
	Settings.changed.connect(_redraw_portrait)     # a new text size or font resizes the card, which clears the portrait
	if ProfileUI.account:
		ProfileUI.account.changed.connect(_on_account)
	AgeGate.answered.connect(_on_account)
	Net.status_changed.connect(_on_account)
	Save.profile_changed.connect(_on_title)
	_on_title()
	_on_progress()
	Progress.changed.connect(_on_progress)
	Progress.xp_gained.connect(_on_xp)
	Progress.skill_level_up.connect(_queue_level)
	Progress.player_level_up.connect(func(l: int): _queue_level("", l))
	Progress.prestiged.connect(_on_prestiged)


func _process(_delta: float) -> void:
	var s := Inventory.seconds_to_reset()
	_energy_bar.tooltip_text = "Energy %d / %d. Refills in %dh %dm (00:00 and 12:00 UTC)" % [
		Inventory.energy, GameData.ENERGY_MAX, s / 3600, s / 60 % 60]
	_level_row.tooltip_text = _level_tip()          # the rested time grows while away


## 1 to 5: take out the tool in that slot of the tool bar.
func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or k.alt_pressed or k.ctrl_pressed or k.meta_pressed:
		return
	var n := int(k.physical_keycode) - KEY_1
	if n >= 0 and n < TOOLBAR.size():
		Inventory.take_out(TOOLBAR[n])
		get_viewport().set_input_as_handled()


## A key and its text; a second pair for a second action (T Tame). `key` "" shows the text alone
## (for "Needs a Bronze pickaxe"); `text` "" hides the prompt.
func set_prompt(key: String, text: String, key2 := "", text2 := "") -> void:
	_prompt.visible = text != ""
	for i in 2:
		var k: String = [key, key2][i]
		var t: String = [text, text2][i]
		_keys[i][0].visible = k != ""
		_keys[i][0].text = k
		_keys[i][1].visible = t != ""
		_keys[i][1].text = t


func _build() -> void:
	var corner := VBoxContainer.new()
	corner.position = Vector2(16, 16)
	corner.add_theme_constant_override("separation", 8)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(corner)
	corner.add_child(_build_card())
	corner.add_child(_build_toolbar())

	var bottom := VBoxContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -40
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_xp_box = VBoxContainer.new()
	_xp_box.alignment = BoxContainer.ALIGNMENT_END
	_xp_box.add_theme_constant_override("separation", 0)
	_xp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_xp_box)
	_loot = VBoxContainer.new()
	_loot.alignment = BoxContainer.ALIGNMENT_END
	_loot.add_theme_constant_override("separation", 4)
	_loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_loot)
	_prompt = PanelContainer.new()
	_prompt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt.add_theme_stylebox_override("panel", UIKit.panel(UIKit.BG, UIKit.GOLD, 14.0, true))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_prompt)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	_prompt.add_child(prow)
	for i in 2:
		var key := UIKit.label("", Color.BLACK, 15)
		key.add_theme_stylebox_override("normal", UIKit.key_cap())
		var text := UIKit.label("", Color.WHITE, 16)
		prow.add_child(key)
		prow.add_child(text)
		_keys.append([key, text])
	_prompt.visible = false

	_toasts = VBoxContainer.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toasts.offset_top = 90
	_toasts.add_theme_constant_override("separation", 8)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	for k in ["skill", "player"]:
		var p := AudioStreamPlayer.new()
		p.stream = load(SKILL_SOUND if k == "skill" else PLAYER_SOUND)
		p.bus = "Interface"
		p.volume_db = -6.0
		add_child(p)
		_sounds[k] = p


# --- the player card --------------------------------------------------------------------

func _build_card() -> Control:
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UIKit.panel(UIKit.BG, UIKit.GOLD, 10.0, true))
	_card.custom_minimum_size.x = CARD_WIDTH
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_card.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			ProfileMenu.toggle()          # the player profile (P); the Profile icon top right opens the account menu
			_card.accept_event())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 15)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(row)
	row.add_child(_build_portrait())

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	_name = UIKit.label("", Color.WHITE, 27)
	_name.add_theme_color_override("font_shadow_color", UIKit.OUTLINE)
	_name.add_theme_constant_override("shadow_offset_x", 1)
	_name.add_theme_constant_override("shadow_offset_y", 1)
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.clip_text = true
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_name)
	_title = UIKit.label("", UIKit.RARE, 20)             # the title equipped on the profile, if any
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.clip_text = true
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.visible = false
	col.add_child(_title)

	_level_row = HBoxContainer.new()                     # Lv 12, the prestige icon and a thin player XP bar
	_level_row.add_theme_constant_override("separation", 5)
	_level_row.mouse_filter = Control.MOUSE_FILTER_PASS  # its own tooltip; the click still opens the profile
	col.add_child(_level_row)
	_prestige_icon = UIKit.icon(null, 27)
	_prestige_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_row.add_child(_prestige_icon)
	_level_text = UIKit.label("", UIKit.RARE, 22)
	_level_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_row.add_child(_level_text)
	_xp_bar = ProgressBar.new()
	_xp_bar.custom_minimum_size = Vector2(0, 14)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.add_theme_stylebox_override("background", UIKit.bar_track())
	_xp_bar.add_theme_stylebox_override("fill", UIKit.bar(Color.WHITE))
	_level_row.add_child(_xp_bar)

	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 6)
	coin_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(coin_row)
	var coin := UIKit.pixel_icon(UIKit.COIN, UIKit.ENERGY)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin.custom_minimum_size *= 1.5
	coin_row.add_child(coin)
	_coins = UIKit.label("", UIKit.RARE, 24)
	_coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_row.add_child(_coins)

	var energy_row := HBoxContainer.new()
	energy_row.add_theme_constant_override("separation", 6)
	energy_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(energy_row)
	var bolt := UIKit.pixel_icon(UIKit.BOLT, UIKit.ENERGY)
	bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bolt.custom_minimum_size *= 1.5
	energy_row.add_child(bolt)
	_energy_bar = ProgressBar.new()
	_energy_bar.custom_minimum_size = Vector2(0, 24)
	_energy_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_energy_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_energy_bar.max_value = GameData.ENERGY_MAX
	_energy_bar.show_percentage = false
	_energy_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_energy_bar.add_theme_stylebox_override("background", UIKit.bar_track())
	_energy_bar.add_theme_stylebox_override("fill", UIKit.bar(UIKit.ENERGY))
	energy_row.add_child(_energy_bar)
	_energy_text = UIKit.label("", Color.WHITE, 21)
	_energy_text.custom_minimum_size.x = 45
	_energy_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_energy_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	energy_row.add_child(_energy_text)
	return _card


## The Imp's head: the player's own Imp, built from the look it wears, in a little 3D scene of its
## own, drawn again only when the look changes (so it costs nothing in between).
func _build_portrait() -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UIKit.slot(Color("#2a2d36"), UIKit.GOLD.darkened(0.2), 2, 2.0))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewportContainer.new()
	view.stretch = true
	view.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(view)
	_portrait = SubViewport.new()
	_portrait.own_world_3d = true
	_portrait.transparent_bg = true
	_portrait.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.add_child(_portrait)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.55
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_portrait.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 160, 0)     # from the front, above and to one side
	sun.light_energy = 1.1
	_portrait.add_child(sun)
	var imp := ImpVisual.new()                    # the player's own look: it rebuilds on Look.changed
	imp.rotation.y = deg_to_rad(-18)              # a three-quarter view
	_portrait.add_child(imp)
	var cam := Camera3D.new()
	cam.fov = PORTRAIT_FOV
	_portrait.add_child(cam)
	cam.look_at_from_position(PORTRAIT_EYE, PORTRAIT_AIM)
	_redraw_portrait()
	return frame


func _redraw_portrait() -> void:
	# a couple of frames later, once ImpVisual has rebuilt the model for the new look
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_portrait):
		_portrait.render_target_update_mode = SubViewport.UPDATE_ONCE


## The username and Imp Coins of the impz.club account in the Profile menu.
func _on_account() -> void:
	var acct = ProfileUI.account
	var wallet: String = str(acct.wallet) if acct else ""
	var nick: String = acct.saved_name() if acct else ""
	if nick != "":
		_name.text = nick
	elif wallet != "":
		_name.text = WalletBridge.short_address(wallet)
	elif Net.my_name != "":
		_name.text = Net.my_name
	else:
		_name.text = "Guest"
	var tip := "Your profile (P): click to open it"
	if not AgeGate.can_link_wallet():
		_coins.text = "Playing as a guest"
		_coins.add_theme_color_override("font_color", UIKit.MUTED)
	elif wallet == "":
		_coins.text = "Connect a wallet"
		_coins.add_theme_color_override("font_color", UIKit.MUTED)
		tip += "\nConnect your wallet to use your impz.club account and Imp Coins"
	elif acct.session == "":
		_coins.text = "Sign in to see coins"
		_coins.add_theme_color_override("font_color", UIKit.MUTED)
		tip += "\nSign in with your wallet in the Profile menu to see your account"
	else:
		_coins.text = AccountPanel.format_coins(acct.coin_balance())
		_coins.add_theme_color_override("font_color", UIKit.RARE)
		tip += "\nImp Coins on your impz.club account"
		if acct.unclaimed > 0.0:
			tip += "\n%s more to claim in the Profile menu" % AccountPanel.format_coins(acct.unclaimed)
		if nick == "":
			tip += "\nNo username yet: pick one in the Profile menu"
	_card.tooltip_text = tip


func _on_title() -> void:
	var t: String = ProfileMenu.title_name(Save.profile.title)
	_title.text = t
	_title.visible = t != ""
	_redraw_portrait()                                # the card's height changed: draw the head again


func _on_energy(value: int) -> void:
	_energy_bar.value = value
	_energy_text.text = str(value)


# --- the player level and XP (Progress, TEST: saved on this computer) ------------------------------

func _on_progress() -> void:
	var p := Progress.player_bar()
	_prestige_icon.texture = load("res://sprites/items/prestige_%d.png" % clampi(Progress.prestige, 0, 5)) as Texture2D
	_level_text.text = "Lv %d" % p.level
	_xp_bar.max_value = maxf(1.0, p.need)
	_xp_bar.value = _xp_bar.max_value if p.max else p.xp


## "Player level 12 · prestige 0", the XP ("4,210 / 6,620 XP") and any rested time.
func _level_tip() -> String:
	var p := Progress.player_bar()
	var lines := ["Player level %d · prestige %d" % [p.level, Progress.prestige]]
	if not p.max:
		lines.append("%s / %s XP" % [_n(p.xp), _n(p.need)])
	elif Progress.can_prestige():
		lines.append("Level 50! You can prestige from your profile (P)")
	else:
		lines.append("Max prestige")
	var r := Progress.rested_now()
	if r > 0.0:
		lines.append("Rested: %s of double skill XP" % _duration(r))
	lines.append("TEST: saved on this computer")
	return "\n".join(lines)


static func _n(v: int) -> String:
	return AccountPanel.format_coins(v)     # 4,210


static func _duration(seconds: float) -> String:
	var m := int(ceil(seconds / 60.0))
	return "%dh %dm" % [m / 60, m % 60] if m >= 60 else "%dm" % m


## Skill XP comes as it is gained; one line per skill a frame, so a gather and its rare drop add up.
func _on_xp(skill: String, amount: int) -> void:
	if _xp_pending.is_empty():
		_flush_xp.call_deferred()
	_xp_pending[skill] = int(_xp_pending.get(skill, 0)) + amount


func _flush_xp() -> void:
	for skill in _xp_pending:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if skill == "hunting":                       # Hunting goes by kills (D-152)
			var n := int(_xp_pending[skill])
			row.add_child(_outlined("+%d Hunting kill%s" % [n, "" if n == 1 else "s"], Color.WHITE, 15))
		else:
			row.add_child(_outlined("+%s %s XP" % [_n(_xp_pending[skill]), GameData.SKILLS[skill].label], Color.WHITE, 15))
		if Progress.last_rested and skill != "hunting":
			row.add_child(_outlined("rested x2", UIKit.GOOD, 13))
		_xp_box.add_child(row)
		var shown := _xp_box.get_children().filter(func(c): return not c.is_queued_for_deletion())
		for i in shown.size() - 3:          # the newest three
			shown[i].queue_free()
		var tw := row.create_tween()
		tw.tween_interval(XP_TIME - 0.6)
		tw.tween_property(row, "modulate:a", 0.0, 0.6)
		tw.tween_callback(row.queue_free)
	_xp_pending.clear()


func _outlined(text: String, color: Color, size: int) -> Label:
	var l := UIKit.label(text, color, size)
	l.add_theme_color_override("font_outline_color", UIKit.OUTLINE)
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Level-ups: several in one go (a big first craft, a rare drop) make one toast per skill, at the highest
## level, listing every recipe they unlocked.
func _queue_level(skill: String, level: int) -> void:
	if _levels_pending.is_empty():
		_flush_levels.call_deferred()
	var e: Dictionary = _levels_pending.get(skill, {level = 0, recipes = []})
	e.level = maxi(e.level, level)
	if skill != "":
		var t := GameData.recipe_at(skill, level)
		if not t.is_empty():
			e.recipes.append(t)
	_levels_pending[skill] = e


func _flush_levels() -> void:
	var player := false
	for skill in _levels_pending:
		var e: Dictionary = _levels_pending[skill]
		if skill == "":
			player = true
			if e.level >= Progress.MAX_PLAYER:
				_toast("Level %d!" % e.level, "You can prestige from your profile (P)" if Progress.can_prestige() else "Max prestige: the end of the track", true)
			else:
				_toast("Level %d" % e.level, "Player level up", true)
			continue
		var lines := []
		for t in e.recipes:
			var station: String = GameData.PARTS_OF.get(t.kind, {}).get("station", "workbench")
			lines.append("New recipe at the %s: %s" % [GameData.STATIONS[station].label, t.label])
		_toast("%s level %d" % [GameData.SKILLS[skill].label, e.level], "\n".join(lines), false)
	_levels_pending.clear()
	_sounds["player" if player else "skill"].play()


func _on_prestiged(n: int) -> void:
	_toast("Prestige %d!" % n, "Your player level starts again at 1. Skills, items and looks are kept.", true)
	_sounds.player.play()


## A toast at the top centre: a heading and an optional line under it. It fades in, stays, fades out;
## the newest three stay on screen.
func _toast(head: String, sub: String, big: bool) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_theme_stylebox_override("panel", UIKit.panel(UIKit.BG, UIKit.RARE if big else UIKit.GOLD, 14.0, true))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var h := _outlined(head, UIKit.RARE if big else Color.WHITE, 26 if big else 19)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(h)
	if sub != "":
		var s := UIKit.label(sub, UIKit.MUTED, 14)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(s)
	_toasts.add_child(panel)
	var shown := _toasts.get_children().filter(func(c): return not c.is_queued_for_deletion())
	for i in shown.size() - 3:
		shown[i].queue_free()
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.25)
	tw.tween_interval(TOAST_TIME)
	tw.tween_property(panel, "modulate:a", 0.0, 0.6)
	tw.tween_callback(panel.queue_free)


# --- the tool bar --------------------------------------------------------------------------

func _build_toolbar() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", SLOT_GAP)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	var n := 0
	for kind in TOOLBAR:
		n += 1
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				Inventory.take_out(kind)
				slot.accept_event())
		bar.add_child(slot)
		var icon := UIKit.icon(null, SLOT_SIZE - 21)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		var key := UIKit.label(str(n), UIKit.MUTED, 18)       # the slot's key, in its top-left corner
		key.add_theme_color_override("font_outline_color", UIKit.OUTLINE)
		key.add_theme_constant_override("outline_size", 4)
		key.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var key_box := Control.new()                          # lets the number sit over the icon
		key_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		key_box.add_child(key)
		key.position = Vector2(2, -3)
		slot.add_child(key_box)
		_slots[kind] = {box = slot, icon = icon, key = key}

	_tool_name = UIKit.label("", Color.WHITE, 21)
	_tool_name.add_theme_color_override("font_outline_color", UIKit.OUTLINE)
	_tool_name.add_theme_constant_override("outline_size", 4)
	_tool_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_tool_name)
	return box


func _on_held(_id: String) -> void:
	for kind in _slots:
		var s: Dictionary = _slots[kind]
		var id: String = Inventory.held[kind]
		var lit: bool = kind == Inventory.in_hand
		s.icon.texture = GameData.tool_icon(id)
		s.icon.modulate = Color.WHITE if lit else Color(1, 1, 1, 0.7)
		s.box.add_theme_stylebox_override("panel", UIKit.slot(Color("#3a3526") if lit else UIKit.SLOT,
				UIKit.RARE if lit else UIKit.OUTLINE, 1, 5.0))   # same rim as the rest: highlighted, not shrunk
		s.key.add_theme_color_override("font_color", UIKit.RARE if lit else UIKit.MUTED)
		s.box.tooltip_text = "%s  (key %s)" % [GameData.tools[id].label, s.key.text]
	_tool_name.text = GameData.tools[Inventory.held[Inventory.in_hand]].label


# --- pickups and notices ----------------------------------------------------------------------

func _line(content: Control, rare: bool) -> void:
	var line := PanelContainer.new()
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.add_theme_stylebox_override("panel", UIKit.panel(UIKit.BG, UIKit.RARE if rare else UIKit.GOLD.darkened(0.25), 12.0, true))
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(content)
	_loot.add_child(line)
	var shown := _loot.get_children().filter(func(c): return c.visible)
	for i in shown.size() - 6:   # keep the newest six; each frees itself when its time is up
		shown[i].visible = false
	get_tree().create_timer(LINE_TIME).timeout.connect(line.queue_free)


## `id` is an item id or a tool id (a newly crafted tool).
func _on_looted(id: String, count: int, rare: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var tex := GameData.item_icon(id)
	if tex:
		row.add_child(UIKit.icon(tex, 28))
	row.add_child(UIKit.label("+%d %s" % [count, GameData.item_label(id)], UIKit.RARE if rare else Color.WHITE, 15))
	_line(row, rare)


func _on_message(text: String) -> void:
	_line(UIKit.label(text, UIKit.MUTED, 15), false)
