class_name Collectible3D
extends Area3D
## World pickup (ported from the 2D collectible.gd). Walking over it calls QuestLog.record_collect(collect_type).
## Only collectable while a quest wants it (then it vanishes, or respawns after respawn_time); otherwise it just
## sits there. Drops onto the first floor below its placed position at startup (place outdoor ones high). Shows a small glowing marker and a label.

@export var collect_type := ""
@export var display_name := "Item"
@export var respawn_time := 0.0
@export var color := Color(0.4, 0.95, 0.6)

var _visual: Node3D
var _label: Label3D
var _t := 0.0
var _taken := false


func _ready() -> void:
	monitorable = false
	collision_mask = 2       # the player's own layer (test_player_3d.gd PLAYER_LAYER)
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.7
	cs.shape = sphere
	cs.position.y = 0.6
	add_child(cs)
	_visual = Node3D.new()
	add_child(_visual)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.22, 0.22)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	box.material = mat
	mi.mesh = box
	mi.position.y = 0.45
	mi.rotation_degrees = Vector3(35, 0, 35)
	_visual.add_child(mi)
	_label = Label3D.new()
	_label.no_depth_test = true          # (over the world: never cut by the wall or rock next to it...)
	_label.render_priority = 10
	_label.visibility_range_end = 12.0   # (...so only up close, never across the map through walls)
	_label.text = display_name
	_label.position.y = 0.95
	_label.font_size = 28
	_label.outline_size = 10
	_label.pixel_size = 0.004
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = color.lightened(0.3)
	add_child(_label)
	body_entered.connect(_on_body_entered)
	await get_tree().physics_frame
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.5, global_position + Vector3.DOWN * 60.0))
	if not hit.is_empty():
		global_position = hit.position


func _process(delta: float) -> void:
	_t += delta
	_visual.rotation.y = _t * 1.5
	_visual.position.y = 0.06 * sin(_t * 2.0)


func _on_body_entered(body: Node3D) -> void:
	if _taken or not body.is_in_group(&"player"):
		return
	if not QuestLog.instance().record_collect(collect_type):
		return
	QuestLog.instance().notify.emit("You pick up %s." % display_name, "loot")
	_taken = true
	if respawn_time > 0.0:
		visible = false
		await get_tree().create_timer(respawn_time).timeout
		_taken = false
		visible = true
	else:
		queue_free()
