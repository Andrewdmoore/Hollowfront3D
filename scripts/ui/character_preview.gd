class_name CharacterPreview
extends SubViewportContainer
## A small 3D turntable of a character (character sheet, character select): its own world with lights and a camera,
## the model playing Idle and slowly turning (turn_speed; 0 = still). draggable: drag with the left mouse button to turn
## it (the character sheet's paper doll). show_appearance() builds a creator look (with gear layers and the class's
## starter weapon in hand); show_model() takes any ready model.

@export var turn_speed := 0.35
@export var draggable := false
var model: Node3D

var _vp: SubViewport
var _holder: Node3D
var _anim: AnimationPlayer
var _dragging := false
var _cam: Camera3D


func _init() -> void:
	stretch = true
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 30, 0)
	key.light_energy = 1.3
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -150, 0)
	rim.light_color = Color(0.55, 0.8, 1.0)
	rim.light_energy = 0.7
	_vp.add_child(rim)
	_cam = Camera3D.new()
	_cam.fov = 28.0
	_vp.add_child(_cam)
	set_camera_distance(4.4)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_anim = AnimationPlayer.new()
	_holder.add_child(_anim)
	_anim.add_animation_library(&"", CharacterCatalog.animation_library())


## Shows a creator look with `equipment` (an Equipment or {slot: Item}; null = none) and `class_id`'s starter weapon.
func show_appearance(app: CharacterAppearance, equipment: Variant = null, class_id := "") -> void:
	var m := CharacterBuilder.build(app)
	if m == null:
		return
	if equipment == null and class_id != "":       # (a look without a save yet: the class's starter set)
		var outfit := {}
		for it in PlayerStats.starter_outfit(class_id):
			outfit[it.slot_type] = it
		equipment = outfit
	if equipment != null:
		CharacterGear.apply(m, equipment)
	if class_id != "":
		var sw: Dictionary = PlayerStats.class_table().get(class_id, {}).get("starter_weapon", {})
		var gid := String(sw.get("gear_id", ""))
		if GearCatalog.has_model(gid):
			GearCatalog.attach(m, gid, "standard_issue")
		elif GearCatalog.has(gid) and GearCatalog.item(gid).has("held_prop"):
			CharacterCatalog.attach_held_item(m, String(GearCatalog.item(gid).held_prop))
	show_model(m)


func show_model(m: Node3D) -> void:
	if model and is_instance_valid(model):
		_holder.remove_child(model)
		model.queue_free()
	model = m
	if m == null:
		return
	_holder.add_child(m)
	_anim.root_node = _anim.get_path_to(m)
	_anim.play(&"Idle")


## How far the camera stands from the character (m): 4.4 shows the whole figure with room around it.
func set_camera_distance(d: float) -> void:
	_cam.position = Vector3(0, 0.96 + d * 0.01, d)
	_cam.look_at_from_position(_cam.position, Vector3(0, 0.92, 0))


func _process(delta: float) -> void:
	if not _dragging:
		_holder.rotate_y(turn_speed * delta)


func _gui_input(event: InputEvent) -> void:
	if not draggable:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		turn(event.relative.x * 0.012)
		accept_event()


## Turns the model by `radians` about its vertical axis (dragging; tests).
func turn(radians: float) -> void:
	_holder.rotate_y(radians)


## The model's turn (radians), for tests.
func yaw() -> float:
	return _holder.rotation.y
