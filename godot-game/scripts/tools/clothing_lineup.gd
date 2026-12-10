extends Node3D
## Test scene: a green Imp in every Clothing trait (plus None), in two rows with name labels, to review the
## Clothing models in the game's own renderer. Built with ImpBuilder, exactly as the player and customizer are.
## Run it with F6 in the editor, or: Godot --path godot-game res://scenes/test/clothing_lineup.tscn
## Add -- --shot=out.png to save one frame and quit. Add -- --slot=back to line up the Back traits instead, Imps turned away. Mouse wheel zooms, right-drag orbits, A/D or arrow keys slide along the rows.

const SCALE := 1.15 / 101.0          # the player's Imp scale (scripts/player/imp_visual.gd)
const PER_ROW := 5
const STEP_X := 1.5
const STEP_Z := 3.0

@onready var cam: Camera3D = $"../camera"

var _yaw := 0.0
var _pitch := -34.0
var _dist := 10.5
var _focus := Vector3(0, 0.4, -3.9)
var _drag := false


func _ready() -> void:
	var slope := get_node_or_null("../slope")      # the test world's ramp would stand in the way
	if slope:
		slope.queue_free()
	# the test world is lit for scale checks and washes colours out; light this review closer to neutral
	var env: Environment = $"../world_environment".environment.duplicate()
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = false
	$"../world_environment".environment = env
	$"../sun".light_energy = 0.75
	var slot := "clothing"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--slot="):
			slot = arg.substr(7)
	var looks: Array = [""]
	for e in ImpBuilder.manifest().get(slot, []):
		looks.append(e.id)
	for i in looks.size():
		var row := i / PER_ROW
		var col := i % PER_ROW
		var count: int = min(PER_ROW, looks.size() - row * PER_ROW)
		var spot := Vector3((col - (count - 1) / 2.0) * STEP_X, 0, -row * STEP_Z)
		var look := {body = "body_green"}
		look[slot] = looks[i]
		var imp := ImpBuilder.build(look)
		imp.scale = Vector3.ONE * SCALE
		if slot == "back":
			imp.rotation.y = PI * 0.85      # turned away, a little to the side, so the backs and their depth show
		add_child(imp)
		# centre the Imp on its spot: the body's cubes don't sit around the model's origin
		var box := _bounds(imp)
		imp.position = spot - Vector3(box.get_center().x, 0, box.get_center().z)
		var label := Label3D.new()
		label.text = "None" if looks[i] == "" else ImpBuilder.name_of(slot, looks[i])
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 36
		label.outline_size = 10
		label.pixel_size = 0.004
		label.position = spot + Vector3(0, 0.12, 0.55)      # on the ground at its feet, so it can't be read as the next row's
		add_child(label)
	_place_camera()
	# --shot=/path.png saves one frame and quits (to check the lineup without opening a window by hand)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(arg.substr(7))
			get_tree().quit()


func _bounds(root: Node3D) -> AABB:
	"""The model's box in this node's space, from every mesh under it."""
	var box := AABB()
	var first := true
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var b := (global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist = max(1.5, _dist * 0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist = min(20.0, _dist * 1.1)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_drag = event.pressed
		_place_camera()
	elif event is InputEventMouseMotion and _drag:
		_yaw -= event.relative.x * 0.3
		_pitch = clamp(_pitch - event.relative.y * 0.3, -80.0, 10.0)
		_place_camera()


func _process(delta: float) -> void:
	var dx := Input.get_axis("ui_left", "ui_right")
	if Input.is_physical_key_pressed(KEY_A):
		dx -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		dx += 1.0
	if dx != 0.0:
		_focus.x = clamp(_focus.x + dx * delta * 4.0, -4.0, 4.0)
		_place_camera()


func _place_camera() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(_pitch), deg_to_rad(_yaw), 0))
	cam.position = _focus + b * Vector3(0, 0, _dist)
	cam.look_at(_focus)
