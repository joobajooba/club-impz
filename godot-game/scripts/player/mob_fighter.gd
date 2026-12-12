extends Node
## Fighting mobs with the sword (J00BA 2026-12-12, D-151). A child of the player (imp_player.gd), next to
## ore_miner.gd and tree_chopper.gd.
##
## With a sword in hand, left click or E swings it (imp_visual.gd). If a mob is close, the Imp turns to face it
## first. When the blade lands (imp_visual's `struck`), every living mob within REACH of the Imp and in front
## of it takes the sword's damage (scripts/world/mob.gd). The mob that dies drops its hunting tier's items on
## the ground around it (scripts/world/dropped_item.gd: walk over them to pick them up):
## - 1 to 2 hides (more for bigger mobs), the hunting tier's raw item, made into leather at the tanning rack;
## - its trophy, at the tier's trophy chance (D-033 by tier) with the usual boosts (Inventory.rare_boost).
## A kill costs the usual 5 energy (D-061) and gives hunting XP like gathering a hide (Progress.add_gather).
## With no energy left the mob still falls, but drops nothing.
## Damage (Proposed): 10 for the Stone sword, +5 for each tier above it.

const DROPPED := preload("res://scripts/world/dropped_item.gd")
const REACH := 1.9                 # metres from the Imp to the mob's body
const FACE_REACH := 3.5            # a mob this close is turned to before the swing
const ARC := 0.25                  # cos of the half-angle in front that a swing covers (about 75 degrees each side)
const HIT_SOUNDS := ["res://assets/sounds/pick_hit_1.wav", "res://assets/sounds/pick_hit_2.wav", "res://assets/sounds/pick_hit_3.wav"]

var player: CharacterBody3D
var visual: Node3D
var _hit_player: AudioStreamPlayer3D
var _hits: Array[AudioStream] = []


func _ready() -> void:
	player = get_parent()
	visual = player.get_node("visual")
	visual.struck.connect(_on_struck)
	for p in HIT_SOUNDS:
		if ResourceLoader.exists(p):
			_hits.append(load(p))
	_hit_player = AudioStreamPlayer3D.new()
	_hit_player.unit_size = 6.0
	_hit_player.max_distance = 40.0
	add_child(_hit_player)


## The sword's damage per hit.
static func damage(tool_id: String) -> int:
	return 10 + 5 * (int(GameData.tools.get(tool_id, {}).get("tier", 1)) - 1)


## E / left click with the sword: turn to the nearest mob in range, so the swing lands on it. Always returns
## false, so the swing itself still plays (imp_player.gd).
func use() -> bool:
	if Inventory.in_hand != "sword":
		return false
	var best: Node3D = null
	var best_d := FACE_REACH
	for m in get_tree().get_nodes_in_group("mob"):
		if m.dead or not m.is_visible_in_tree():
			continue
		var d := _gap(m)
		if d < best_d:
			best_d = d
			best = m
	if best:
		var to := best.global_position - player.global_position
		visual.rotation.y = atan2(-to.x, -to.z)
	return false


## Metres between the Imp and the mob's body, along the ground.
func _gap(m: Node3D) -> float:
	var c: Vector3 = m.body_centre()
	return Vector2(c.x - player.global_position.x, c.z - player.global_position.z).length() - m.body_radius()


func _on_struck(kind: String, _pos: Vector3) -> void:
	if kind != "sword":
		return
	var fwd := -visual.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var dmg := damage(Inventory.held.sword)
	var any := false
	for m in get_tree().get_nodes_in_group("mob"):
		if m.dead or not m.is_visible_in_tree() or _gap(m) > REACH:
			continue
		var to: Vector3 = m.body_centre() - player.global_position
		to.y = 0.0
		if to.length() > m.body_radius() and to.normalized().dot(fwd) < ARC:   # behind the Imp (unless inside it)
			continue
		any = true
		if m.hit(dmg, player.global_position):
			_loot(m)
	if any and not _hits.is_empty():
		_hit_player.global_position = player.global_position + fwd
		_hit_player.stream = _hits[randi() % _hits.size()]
		_hit_player.pitch_scale = randf_range(1.2, 1.35)
		_hit_player.play()


## A mob fell: take the energy, drop its items round it, give the hunting XP.
func _loot(m: Node3D) -> void:
	var row: Dictionary = GameData.tier_row("hunting", m.kind)
	if row.is_empty():
		return
	if Inventory.energy < GameData.GATHER_ENERGY:
		Inventory.message.emit("Not enough energy: it dropped nothing")
		return
	Inventory._set_energy(Inventory.energy - GameData.GATHER_ENERGY)
	var tier := int(row.tier)
	var hides := randi_range(1, 2 + tier / 4)
	var rare := ""
	if randf() < float(row.rare_chance) * Inventory.rare_boost("hunting", tier):
		rare = row.rare
	var at: Vector3 = m.global_position
	var spread := clampf(m.body_radius(), 0.6, 2.5)
	_drop(row.raw, hides, at, spread, 0)
	if rare != "":
		_drop(rare, 1, at, spread, 1)
	var secs: float = Progress.BASE_SECONDS[clampi(tier, 1, 10) - 1]
	for i in hides:
		Progress.add_gather("hunting", row.raw, secs, rare if i == 0 else "")


func _drop(id: String, n: int, at: Vector3, spread: float, k: int) -> void:
	var d: Node3D = DROPPED.new()
	d.id = id
	d.count = n
	var a := randf() * TAU + k * PI
	var p := at + Vector3(cos(a), 0, sin(a)) * spread * randf_range(0.6, 1.0)
	var main := get_tree().get_first_node_in_group("game_main")
	var world: Node = main.get("current_world") if main else null
	if world and world.has_method("ground_height"):
		p.y = world.ground_height(p.x, p.z)
	(world if world else get_tree().current_scene).add_child(d)
	d.global_position = p
