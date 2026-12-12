extends Modal
## The jester's menu (the user, 2026-12-12). E at the jester beside the princess by the castle opens it (his NPC
## in data/hub_npcs.json has menu "jester"; shop_keeper.gd). Blank for now: what it offers isn't decided yet.


func _init() -> void:
	kinds = ["jester"]


func open(station_kind: String) -> void:
	super.open(station_kind)
	_title.text = "The Jester"


func _render() -> void:
	pass
