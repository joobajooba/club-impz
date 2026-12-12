class_name HubTown
extends Node3D
## The hub town (J00BA, 2026-11-09): a flat square of castle walls with the castle, gardens, town square, market,
## crafters' yard, houses, orchard and the portal plaza. The plan is data/hub_town.json, made by
## `build scripts/build_hub_town.py` (also the terrain bake's streets). This script builds it:
##   - every model type is merged into one mesh and drawn as one MultiMesh (one or two draw calls per type),
##     cubes named *_glow on a second, emissive surface
##   - box colliders from each model's ground footprint (overhangs and awnings don't block)
##   - warm OmniLights on the lamps, faded in with the night (BiomeEnvironment.night); lamp glass glows brighter
##   - Marker3D nodes under npc_spots/ where vendor and crafter NPCs can stand (meta "role"), and the NPCs of
##     data/hub_npcs.json standing on them, idle looping
## The castle keeps its own scene (hub_castle.tscn, with its colliders) and the portal is scenes/shared/portal.tscn.

const PLAN := "res://data/hub_town.json"
const NPCS := "res://data/hub_npcs.json"   # the NPCs at the stores (J00BA, 2026-11-14)
## npc spots that are shop counters: spot name -> [menu kind, prompt label] (J00BA, 2026-11-15)
const SHOPS := {"vendor_merchant": ["merchant", "Merchant"]}
## crafting stations in the crafters' yard that work: placement alias -> [station kind (ui/station_menu.gd), label].
## E next to the prop opens it, from any side. The anvil makes hilts, heads, blades and reels; the workbench puts
## every tool together (D-127); the others turn raw items into made ones, so the anvil has ingots to work.
const STATIONS := {"furnace": ["furnace", "Furnace"], "anvil": ["blacksmith", "Anvil"], "workbench": ["workbench", "Workbench"],
		"sawbench": ["sawbench", "Sawbench"], "tanning_rack": ["tanning_rack", "Tanning rack"], "drying_rack": ["drying_rack", "Drying rack"]}
const STATION_REACH := 2.4       # metres from the prop's centre to the Imp
const GLOW_DAY := 0.25           # lamp glass emission by day
const GLOW_NIGHT := 0.9          # and at full night
const LIGHT_ENERGY := 3.0
const LIGHT_RANGE := 9.0
const LIGHT_COLOR := Color("#ffc878")
const LIGHT_FADE_BEGIN := 38.0   # lights further than this from the camera fade out (Compatibility renderer budget)
const ARCANE_COLOR := Color("#b48cff")   # the wizard's garden: violet light from the arcane lamps and the rune circle
const ARCANE := ["arcane_lamp", "arcane_circle"]

var world: GameWorld
var glow_mats: Array[StandardMaterial3D] = []
var lamp_lights: Array[OmniLight3D] = []
var _night := -1.0
var birds: Array[Node3D] = []
var _rects: Array = []          # placement footprints (plan "no_scatter"): birds don't land on them
var _walls := 75.0

## Birds round the spawn (scripts/world/bird.gd, clock driven so every player sees the same flock):
## [kind, home x, home z, how many, range scale]. Soarers circle over the portal plaza and the avenue; pigeons
## potter about the plaza, crows along the avenue, robins by the plaza hedges.
const BIRDS := [
	["eagle", 0.0, 40.0, 1, 0.8], ["seagull", 0.0, 60.0, 2, 0.6], ["seagull", 10.0, 48.0, 1, 0.7],
	["pigeon", 0.0, 62.0, 6, 0.5], ["crow", 0.0, 42.0, 2, 0.6], ["robin", -12.0, 60.0, 1, 0.5], ["robin", 12.0, 60.0, 1, 0.5],
]


func populate(w: GameWorld) -> void:
	world = w
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	var t0 := Time.get_ticks_msec()
	var by_alias := {}
	for p in plan["placements"]:
		if p[0] == "castle":
			_place_castle(p)
			continue
		if plan["models"][p[0]].get("animated", false):   # the wizard tower, the rune circle: their own scene, idle looping
			_place_animated(plan["models"][p[0]]["path"], p)
			continue
		if not by_alias.has(p[0]):
			by_alias[p[0]] = []
		by_alias[p[0]].append(p)
	var models_root := Node3D.new()
	models_root.name = "models"
	add_child(models_root)
	for alias in by_alias:
		var mesh := _merged_mesh(plan["models"][alias]["path"])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = by_alias[alias].size()
		for i in by_alias[alias].size():
			mm.set_instance_transform(i, _xf(by_alias[alias][i]))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = alias
		mmi.multimesh = mm
		models_root.add_child(mmi)
	_make_colliders(plan["colliders"])
	_make_lights(plan["lights"])
	_make_npc_spots(plan["npc_spots"])
	_make_station_spots(plan["placements"])
	_place_npcs(plan["npc_spots"])
	_place_portal(plan["landmarks"]["portal"])
	_place_welcome(plan["spawn_point"])
	_rects = plan["no_scatter"]
	_walls = float(plan["walls"])
	_place_birds()
	print("hub town: %d placements, %d types, %d colliders, %d lights in %d ms" % [plan["placements"].size(), by_alias.size(),
		plan["colliders"].size(), lamp_lights.size(), Time.get_ticks_msec() - t0])


func _xf(p: Array) -> Transform3D:
	var x: float = p[1]
	var z: float = p[3]
	var basis := Basis(Vector3.UP, deg_to_rad(p[4])).scaled(Vector3.ONE * float(p[5]))
	return Transform3D(basis, Vector3(x, world.ground_height(x, z) + float(p[2]), z))


## A Blockbench glb is one mesh per cube: merge them into one ArrayMesh, with a plain surface and (when the model
## has *_glow cubes) an emissive one. Hard alpha and no culling everywhere, for the cards (leaves, flowers, ivy).
func _merged_mesh(path: String) -> ArrayMesh:
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	var tools := [null, null]
	var tex: Texture2D = null
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var xf := _local_xf(inst, m)
		var k := 1 if _is_glow(m, inst) else 0
		for si in m.mesh.get_surface_count():
			var src := m.get_active_material(si) as BaseMaterial3D
			if tex == null and src != null:
				tex = src.albedo_texture
			if tools[k] == null:
				tools[k] = SurfaceTool.new()
				(tools[k] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			(tools[k] as SurfaceTool).append_from(m.mesh, si, xf)
	inst.free()
	var mesh := ArrayMesh.new()
	for k in 2:
		if tools[k] == null:
			continue
		var st := tools[k] as SurfaceTool
		st.set_material(_material(tex, k == 1))
		mesh = st.commit(mesh)
	return mesh


func _material(tex: Texture2D, glow: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if glow:
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission = Color("#ffd9a0")  # warm the pale glass texture
		mat.emission_energy_multiplier = GLOW_DAY
		glow_mats.append(mat)
	return mat


static func _local_xf(root: Node3D, n: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


static func _is_glow(n: Node, root: Node) -> bool:
	while n != null and n != root:
		if String(n.name).ends_with("_glow"):
			return true
		n = n.get_parent()
	return false


func _make_colliders(list: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "colliders"
	body.collision_layer = 4
	body.collision_mask = 0
	add_child(body)
	for c in list:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(c[3], c[4], c[5])
		cs.shape = box
		var x: float = c[0]
		var z: float = c[2]
		cs.position = Vector3(x, world.ground_height(x, z) + float(c[1]), z)
		cs.rotation.y = deg_to_rad(c[6])
		body.add_child(cs)


func _make_lights(list: Array) -> void:
	var root := Node3D.new()
	root.name = "lamp_lights"
	add_child(root)
	for l in list:
		var light := OmniLight3D.new()
		var x: float = l[0]
		var z: float = l[2]
		light.position = Vector3(x, world.ground_height(x, z) + float(l[1]), z)
		var many: int = l[3]
		light.omni_range = LIGHT_RANGE * (1.35 if many > 1 else 1.0)
		light.light_color = ARCANE_COLOR if ARCANE.has(l[4]) else LIGHT_COLOR
		light.light_energy = 0.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = LIGHT_FADE_BEGIN
		light.distance_fade_length = 10.0
		light.visible = false
		light.set_meta("energy", LIGHT_ENERGY * (1.3 if many > 1 else 1.0))
		root.add_child(light)
		lamp_lights.append(light)


func _make_npc_spots(list: Array) -> void:
	var root := Node3D.new()
	root.name = "npc_spots"
	add_child(root)
	for n in list:
		var m := Marker3D.new()
		m.name = n["name"]
		var x: float = n["pos"][0]
		var z: float = n["pos"][2]
		m.position = Vector3(x, world.ground_height(x, z), z)
		m.rotation.y = deg_to_rad(n["yaw"])
		m.set_meta("role", n["role"])
		if SHOPS.has(n["name"]):                    # a shop counter: E here opens its menu (shop_keeper.gd)
			m.add_to_group("shop")
			m.set_meta("kind", SHOPS[n["name"]][0])
			m.set_meta("label", SHOPS[n["name"]][1])
		root.add_child(m)


## A "shop" marker on each working station (STATIONS), so shop_keeper.gd shows "E  Use: Anvil" and opens the
## station menu. Reached from any side: the stalls open to the street, and the Imp walks round the prop.
func _make_station_spots(placements: Array) -> void:
	var root := Node3D.new()
	root.name = "station_spots"
	add_child(root)
	for p in placements:
		if not STATIONS.has(p[0]):
			continue
		var m := Marker3D.new()
		m.name = String(p[0])
		m.transform = _xf(p)
		m.add_to_group("shop")
		m.set_meta("kind", STATIONS[p[0]][0])
		m.set_meta("label", STATIONS[p[0]][1])
		m.set_meta("verb", "Use")
		m.set_meta("any_side", true)
		m.set_meta("reach", STATION_REACH)
		root.add_child(m)


## The store NPCs: each glb at its spot (offset in the spot's frame) or at its own pos inside a stall, with the hub's hard-alpha materials, *_glow parts
## emissive, "idle" looping, and a body-sized collider so players walk round them.
func _place_npcs(spots: Array) -> void:
	var by_name := {}
	for s in spots:
		by_name[s["name"]] = s
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NPCS))
	var root := Node3D.new()
	root.name = "npcs"
	add_child(root)
	var body := StaticBody3D.new()
	body.name = "npc_colliders"
	body.collision_layer = 4
	body.collision_mask = 0
	root.add_child(body)
	for n in data["npcs"]:
		if not by_name.has(n["spot"]) or not ResourceLoader.exists(n["model"]):
			push_warning("hub npc skipped: %s at %s" % [n["model"], n["spot"]])
			continue
		var spot: Dictionary = by_name[n["spot"]]
		var yaw := deg_to_rad(float(spot["yaw"]))
		var o: Array = n.get("offset", [0, 0])
		var off := Vector3(o[0], 0, o[1]).rotated(Vector3.UP, yaw)
		var x: float = spot["pos"][0] + off.x
		var z: float = spot["pos"][2] + off.z
		var face := yaw + deg_to_rad(float(n.get("turn", 0)))
		if n.has("pos"):   # inside a stall: world x, z and facing yaw instead of the spot's frame
			x = n["pos"][0]
			z = n["pos"][1]
			face = deg_to_rad(float(n["yaw"]))
		var y: float = world.ground_height(x, z) + float(n.get("lift", 0.0))   # lift: stand on a stall's plinth
		var inst := (load(n["model"]) as PackedScene).instantiate() as Node3D
		inst.name = String(n["model"]).get_file().get_basename()
		root.add_child(inst)
		inst.transform = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * float(n["scale"])), Vector3(x, y, z))
		if n.has("menu"):                        # E at this NPC opens a menu (the princess: ui/quest_menu.gd)
			inst.add_to_group("shop")
			inst.set_meta("kind", n["menu"])
			inst.set_meta("label", n.get("label", "NPC"))
			inst.set_meta("verb", n.get("verb", "Talk"))
			inst.set_meta("any_side", true)
			inst.set_meta("reach", STATION_REACH)
		var cache := {}
		for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
			var glow := _is_glow(mi, inst)
			for si in mi.mesh.get_surface_count():
				var src := mi.get_active_material(si) as BaseMaterial3D
				if src == null:
					continue
				var key := [src.albedo_texture, glow]
				if not cache.has(key):
					cache[key] = _material(src.albedo_texture, glow)
				mi.set_surface_override_material(si, cache[key])
		var players := inst.find_children("*", "AnimationPlayer", true, false)
		if not players.is_empty():
			var ap := players[0] as AnimationPlayer
			if ap.has_animation("idle"):
				ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
				ap.play("idle")
				ap.seek(randf() * ap.current_animation_length, true)   # not all breathing in step
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.6
		cs.shape = cap
		cs.position = Vector3(x, world.ground_height(x, z) + 0.8, z)
		body.add_child(cs)


## A model with a Blockbench animation: instanced as its own scene (a MultiMesh can't animate), with the same
## hard-alpha materials as the merged models, *_glow parts emissive and following the night, and "idle" looping.
func _place_animated(path: String, p: Array) -> void:
	var inst := (load(path) as PackedScene).instantiate() as Node3D
	inst.name = String(p[0])
	add_child(inst)
	inst.transform = _xf(p)
	var cache := {}
	for mi: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		var glow := _is_glow(mi, inst)
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as BaseMaterial3D
			if src == null:
				continue
			var key := [src.albedo_texture, glow]
			if not cache.has(key):
				cache[key] = _material(src.albedo_texture, glow)
			mi.set_surface_override_material(si, cache[key])
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if GameData.CRATES.has(p[0]):                # a crate chest: E opens its menu (shop_keeper.gd, ui/crate_menu.gd)
		inst.add_to_group("shop")
		inst.set_meta("kind", "crate")
		inst.set_meta("crate", p[0])
		inst.set_meta("label", GameData.CRATES[p[0]].label)
		inst.set_meta("prompt", "Open " + GameData.CRATES[p[0]].label)
		if not players.is_empty():
			inst.set_meta("anim", players[0])     # the menu plays "open" and "close" on the lid
		var holo := preload("res://scripts/world/crate_hologram.gd").new()   # the crate's name and the player's keys over it
		holo.crate = p[0]
		inst.add_child(holo)
	if not players.is_empty():
		var ap := players[0] as AnimationPlayer
		if ap.has_animation("idle"):
			ap.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			ap.play("idle")


func _place_castle(p: Array) -> void:
	var castle := (load("res://scenes/hub/hub_castle.tscn") as PackedScene).instantiate() as Node3D
	castle.name = "castle"
	add_child(castle)
	castle.transform = _xf(p)


func _place_portal(xz: Array) -> void:
	var portal := (load("res://scenes/shared/portal.tscn") as PackedScene).instantiate() as Node3D
	portal.name = "portal_to_resource_world"
	portal.set("target_world", "resource")
	portal.set("target_spawn", "spawn_point")
	add_child(portal)
	var x: float = xz[0]
	var z: float = xz[1]
	portal.global_position = Vector3(x, world.ground_height(x, z), z)


## The welcome hologram a few metres in front of the spawn, where a new player looks when they load in (the user,
## 2026-12-12). Two lines, facing the camera, bobbing and flickering softly like the crate holograms.
const WELCOME_AHEAD := 7.0       # metres in front of the spawn (the player faces -z, up the avenue to the castle)
const WELCOME_HEIGHT := 3.8      # metres over the ground to the title


func _place_welcome(xz: Array) -> void:
	var x: float = xz[0]
	var z: float = float(xz[1]) - WELCOME_AHEAD
	var holo := Node3D.new()
	holo.name = "welcome_hologram"
	add_child(holo)
	holo.global_position = Vector3(x, world.ground_height(x, z) + WELCOME_HEIGHT, z)
	var title := _holo_label("Welcome to Club Impz!", Color("#ffc94a"), 64, 0.0)
	holo.add_child(title)
	var key := _holo_label("Press C to customize your Imp", Color("#7fe8ff"), 38, -0.75)
	holo.add_child(key)
	var bob := holo.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(holo, "position:y", holo.position.y + 0.08, 1.9)
	bob.tween_property(holo, "position:y", holo.position.y - 0.08, 1.9)
	for l in [title, key]:
		var glow := (l as Label3D).create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		glow.tween_property(l, "modulate:a", 0.75, 1.0)
		glow.tween_property(l, "modulate:a", 1.0, 1.0)


func _holo_label(text: String, tint: Color, size: int, y: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Settings.font()
	l.font_size = size
	l.pixel_size = 0.012
	l.modulate = tint
	l.outline_size = 12
	l.outline_modulate = Color(0.04, 0.04, 0.08, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.shaded = false
	l.position = Vector3(0, y, 0)
	return l


func _place_birds() -> void:
	var root := Node3D.new()
	root.name = "birds"
	add_child(root)
	var n := 0
	for spec in BIRDS:
		for i in int(spec[3]):
			n += 1
			var b: Node3D = load("res://scripts/world/bird.gd").new()
			var x: float = spec[1] + (i % 3 - 1) * 1.5
			var z: float = spec[2] + (i / 3) * 1.5
			b.set("kind", spec[0])
			b.set("home", Vector3(x, world.ground_height(x, z), z))
			b.set("bird_seed", 7000 + n)
			b.set("data", world.data())
			b.set("view", world.player)
			b.set("range_scale", spec[4])
			b.set("spot_ok", _bird_spot_ok)
			b.name = "%s_%d" % [spec[0], n]
			root.add_child(b)
			birds.append(b)


## Open ground inside the walls, not on a building, stall, hedge or planter.
func _bird_spot_ok(x: float, z: float) -> bool:
	if absf(x) > _walls - 3.0 or absf(z) > _walls - 3.0:
		return false
	for r in _rects:
		if x > r[0] - 0.5 and x < r[2] + 0.5 and z > r[1] - 0.5 and z < r[3] + 0.5:
			return false
	return true


func set_player(p: Node3D) -> void:
	for b in birds:
		b.set("view", p)


func _process(_delta: float) -> void:
	if world == null or world.environment == null:
		return
	var n := clampf(world.environment.night, 0.0, 1.0)
	if absf(n - _night) < 0.005:
		return
	_night = n
	var e := lerpf(GLOW_DAY, GLOW_NIGHT, n)
	for m in glow_mats:
		m.emission_energy_multiplier = e
	var on := n > 0.02
	for l in lamp_lights:
		l.visible = on
		l.light_energy = float(l.get_meta("energy")) * n
