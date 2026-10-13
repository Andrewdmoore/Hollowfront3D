class_name FloatingText3D
extends Label3D
## Floating combat text (ported from the 2D floating_text.gd / floating_text_spawner.gd): drifts up, fades out.
## FloatingText3D.spawn_damage(node, world_pos, amount, crit) etc.

const FLOAT_SPEED := 1.1          # m/s upward (2D: 40 px/s)
const LIFETIME := 0.9
const FONT_SIZE := 64
const CRIT_FONT_SIZE := 96
const HORIZONTAL_JITTER := 0.35
const DAMAGE_COLOR := Color(1.0, 0.35, 0.3)
const PLAYER_HIT_COLOR := Color(1.0, 0.15, 0.15)
const HEAL_COLOR := Color(0.35, 0.95, 0.4)
const CRIT_COLOR := Color(1.0, 0.85, 0.2)

## Total spawned since start (for checks; individual labels only live LIFETIME seconds).
static var spawned_total := 0

var _time := 0.0


static func spawn_damage(caller: Node, world_position: Vector3, amount: float, is_crit := false) -> FloatingText3D:
	return _spawn(caller, world_position, "%.0f" % amount, CRIT_COLOR if is_crit else DAMAGE_COLOR, is_crit)


static func spawn_player_hit(caller: Node, world_position: Vector3, amount: float) -> FloatingText3D:
	return _spawn(caller, world_position, "-%.0f" % amount, PLAYER_HIT_COLOR, false)


static func spawn_heal(caller: Node, world_position: Vector3, amount: float, is_crit := false) -> FloatingText3D:
	return _spawn(caller, world_position, "+%.0f" % amount, CRIT_COLOR if is_crit else HEAL_COLOR, is_crit)


static func spawn_text(caller: Node, world_position: Vector3, text: String, color: Color) -> FloatingText3D:
	return _spawn(caller, world_position, text, color, false)


static func _spawn(caller: Node, world_position: Vector3, text: String, color: Color, is_crit: bool) -> FloatingText3D:
	var tree := caller.get_tree()
	if tree == null or tree.current_scene == null:
		return null
	var t := FloatingText3D.new()
	t.text = text
	t.modulate = color
	t.font_size = CRIT_FONT_SIZE if is_crit else FONT_SIZE
	t.outline_size = 14
	t.pixel_size = 0.006
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	t.no_depth_test = true
	t.fixed_size = false
	tree.current_scene.add_child(t)
	t.global_position = world_position + Vector3(randf_range(-HORIZONTAL_JITTER, HORIZONTAL_JITTER), 0, 0)
	t.add_to_group(&"floating_text")
	spawned_total += 1
	return t


func _process(delta: float) -> void:
	_time += delta
	position.y += FLOAT_SPEED * delta
	modulate.a = clampf(1.0 - _time / LIFETIME, 0.0, 1.0)
	if _time >= LIFETIME:
		queue_free()
