extends Modal
## The jester's menu (the user, 2026-12-12). E at the jester beside the princess by the castle opens it (his NPC
## in data/hub_npcs.json has menu "jester"; shop_keeper.gd).
##
## Post about Club Impz on X for a Daily Crate Key, once per reset (00:00 and 12:00 UTC, like quests and energy):
##   1. Link your X account: type your @handle. It's confirmed by your first accepted post, and from then on it
##      stays linked to this wallet (one X account per wallet).
##   2. Post on X: opens X with the post already written (POST_TEXT, with the game's link); you press Post.
##   3. Paste the post's link and claim. The game server checks the post with X's public lookup (it's by your
##      handle, made since the last reset, and has the game's link) and gives the key (game-server/promo.mjs).
## Only signed-in wallet accounts can claim, online: the server keeps the claim with the save.

const JESTER := Color("#b88cff")   # the jester's purple
const GAME_URL := "https://play.impz.club"
const POST_TEXT := "I'm playing Club Impz, a free voxel world where your Impz come to life! Come play with me: %s #ClubImpz"
const INTENT := "https://x.com/intent/post?text="
const WHY := {
	sign_in = "Connect your wallet and sign in (Profile, top right) to claim.",
	bad_handle = "That isn't an X handle. Type it like @yourname.",
	bad_link = "Paste the link to your post: x.com/yourname/status/…",
	wrong_account = "That post isn't from your linked X account.",
	old_post = "That post is from before the last reset. Make a new post.",
	not_found = "X can't find that post. Is it public, and not deleted?",
	no_link = "Your post needs the game's link (play.impz.club). Use the Post on X button.",
	claimed = "You've had your key this reset. Come back after the next one!",
	other_handle = "This wallet is linked to another X account: @%s.",
	handle_taken = "That X account is already linked to another wallet.",
	x_unavailable = "X didn't answer. Try again in a minute.",
	no_save = "Your save is still loading. Try again in a moment.",
	full = "Your inventory is full. Make room for the key, then claim.",
	busy = "Your game was saving. Try again.",
	unavailable = "The server couldn't save just now. Try again in a minute.",
}

var _handle_text := ""           # what's typed, kept while the menu redraws
var _post_text := ""
var _status := ""
var _status_good := false
var _waiting := false
var _net_state := ""             # redraw when going on or offline, not on every player count change (it drops typing focus)


func _init() -> void:
	kinds = ["jester"]


func _ready() -> void:
	super._ready()
	Net.promo_answered.connect(_on_answer)
	Net.status_changed.connect(func():
		if Net.state != _net_state:
			_net_state = Net.state
			_refresh())
	Save.profile_changed.connect(_refresh)


func open(station_kind: String) -> void:
	super.open(station_kind)
	_title.text = "The Jester"
	if _handle_text == "":
		_handle_text = "@" + Save.profile.x if Save.profile.x != "" else ""


func _signed_in() -> bool:
	var panel = ProfileUI.get("account")
	return panel != null and str(panel.wallet) != "" and str(panel.session) != ""


func _render() -> void:
	if not AgeGate.can_link_wallet():                                  # claiming needs a wallet account
		_note("The jester has nothing for you today. Try the princess's quests!")
		return
	var top := UIKit.label("\"A post for the court, and a key for your pocket! Tell the world of Club Impz, once every twelve hours.\"", JESTER, 15)
	top.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(top)
	var secs := Inventory.seconds_to_reset()
	_note("Reward: 1 Daily Crate Key, once per reset. The next reset is in %dh %02dm." % [secs / 3600, (secs / 60) % 60])
	if _status != "":                                         # the last answer, where it's seen without scrolling
		_line(_status, _status_good)

	_step("1. Link your X account")
	var linked: String = Save.profile.x
	if linked != "":
		_note("Linked: @%s%s" % [linked, "  ✓ confirmed" if Save.profile.x_confirmed != "" else "  (confirmed by your first accepted post)"])
	var r1 := UIKit.row(_list)
	var handle := _entry("@yourname", _handle_text, func(t): _handle_text = t)
	handle.editable = Save.profile.x_confirmed == ""          # a confirmed handle stays linked to this wallet
	r1.add_child(handle)
	if Save.profile.x_confirmed == "":
		r1.add_child(UIKit.button("Link", true, _link))

	_step("2. Post about Club Impz on X")
	_note("Opens X with the post written for you. Press Post there, then copy the post's link.")
	var r2 := UIKit.row(_list)
	r2.add_child(UIKit.button("  Post on X  ", linked != "", _post))

	_step("3. Paste your post's link and claim")
	var r3 := UIKit.row(_list)
	r3.add_child(_entry("https://x.com/yourname/status/…", _post_text, func(t): _post_text = t))
	var can := linked != "" and _signed_in() and Net.state == "online" and not _waiting
	r3.add_child(UIKit.button("  Claim key  ", can, _claim))
	if not _signed_in():
		_line(WHY.sign_in, false)
	elif Net.state != "online":
		_line("You're offline. Claiming needs the game server.", false)


func _step(text: String) -> void:
	_list.add_child(UIKit.divider())
	_list.add_child(UIKit.label(text, UIKit.KEY, 17))


func _line(text: String, good: bool) -> void:
	var l := UIKit.label(text, UIKit.GOOD if good else UIKit.SHORT, 14)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(l)


func _entry(hint: String, text: String, on_change: Callable) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = text
	e.max_length = 300
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.custom_minimum_size.y = 38
	e.add_theme_font_size_override("font_size", 15)
	e.add_theme_stylebox_override("normal", UIKit.slot(UIKit.SLOT, UIKit.OUTLINE, 1, 6.0))
	e.add_theme_stylebox_override("focus", UIKit.slot(UIKit.SLOT, UIKit.GOLD, 1, 6.0))
	e.text_changed.connect(on_change)
	return e


func _link() -> void:
	var h := _handle_text.strip_edges().trim_prefix("@").to_lower()
	var ok := h.length() >= 1 and h.length() <= 15
	for ch in h:
		ok = ok and (ch == "_" or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"))
	if not ok:
		_say(WHY.bad_handle, false)
		return
	_handle_text = "@" + h
	Save.profile.x = h
	_status = ""
	Save.profile_changed.emit()


func _post() -> void:
	OS.shell_open(INTENT + (POST_TEXT % GAME_URL).uri_encode())


func _claim() -> void:
	if _post_text.strip_edges() == "":
		_say(WHY.bad_link, false)
		return
	if Net.send_promo(Save.profile.x, _post_text.strip_edges()):
		_waiting = true
		_say("Checking your post with X…", true)


func _on_answer(msg: Dictionary) -> void:
	_waiting = false
	if msg.get("ok", false):
		Save.profile.x = str(msg.get("handle", Save.profile.x))
		Save.profile.x_confirmed = "yes"
		_post_text = ""
		_status = "Your post checks out! A Daily Crate Key is in your inventory. Open it at the Daily Crate."
		_status_good = true
		Save.profile_changed.emit()
		return
	var why := str(msg.get("why", ""))
	var text: String = WHY.get(why, "That didn't work (%s). Try again." % why)
	if why == "other_handle":
		text = text % str(msg.get("handle", ""))
	_say(text, false)


func _say(text: String, good: bool) -> void:
	_status = text
	_status_good = good
	_refresh()
