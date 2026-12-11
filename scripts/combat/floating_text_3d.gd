class_name FloatingText3D
extends Label3D
## Floating combat text (ported from the 2D floating_text.gd / floating_text_spawner.gd).
## FloatingText3D.spawn_damage(node, world_pos, amount, crit) etc.
## Combat juice (game-feel): a number pops in (scale overshoot: POP, crits CRIT_POP and a white flash into their
## gold), arcs up and out to one side (rising fast then easing), and fades over the last FADE of its life; crits live
## longer and draw over normal numbers. Labels are pooled (POOL, per scene): a fight makes no new nodes; the oldest
## live number is reused when all are out.

const FLOAT_SPEED := 1.1          # m/s upward (2D: 40 px/s)
const LIFETIME := 0.9
const CRIT_LIFETIME := 1.25
const POP := 1.35
const CRIT_POP := 1.9
const POP_TIME := 0.12
const FADE := 0.35                 # share of the life spent fading
const DRIFT := 0.55                # m/s sideways
const POOL := 48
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
var _life := LIFETIME
var _crit := false
var _color := Color.WHITE
var _side := 0.0
var _base_px := 0.006
## Its own random numbers (jitter, drift side): cosmetics never move the game's seeded rolls (dodges, crits).
static var _rng := RandomNumberGenerator.new()
static var _pool: Array[FloatingText3D] = []
static var _live: Array[FloatingText3D] = []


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
	var t: FloatingText3D = null
	while not _pool.is_empty() and t == null:
		var c: FloatingText3D = _pool.pop_back()
		if is_instance_valid(c) and c.get_parent() == tree.current_scene:
			t = c
		elif is_instance_valid(c):
			c.queue_free()
	if t == null and _live.size() >= POOL:
		while not _live.is_empty() and t == null:
			var c: FloatingText3D = _live.pop_front()
			if is_instance_valid(c) and c.get_parent() == tree.current_scene:
				t = c
	if t == null:
		t = FloatingText3D.new()
		t.outline_size = 14
		t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		t.no_depth_test = true
		t.fixed_size = false
		t.outline_modulate = Color(0.05, 0.03, 0.02, 0.9)
		tree.current_scene.add_child(t)
	_live.erase(t)
	_live.append(t)
	t.text = text
	t._color = color
	t._crit = is_crit
	t._life = CRIT_LIFETIME if is_crit else LIFETIME
	t._time = 0.0
	t._side = _rng.randf_range(-1.0, 1.0)
	t.font_size = CRIT_FONT_SIZE if is_crit else FONT_SIZE
	t.render_priority = 2 if is_crit else 1
	t.outline_render_priority = t.render_priority - 1
	t._base_px = 0.006
	t.pixel_size = t._base_px * (CRIT_POP if is_crit else POP)
	t.modulate = Color(1, 1, 1) if is_crit else color
	t.visible = true
	t.set_process(true)
	t.global_position = world_position + Vector3(_rng.randf_range(-HORIZONTAL_JITTER, HORIZONTAL_JITTER), 0, 0)
	t.add_to_group(&"floating_text")
	spawned_total += 1
	return t


func _process(delta: float) -> void:
	_time += delta
	var k := _time / _life
	# rise fast, then ease; drift out to the side (camera-relative: billboards share the view's right)
	position.y += FLOAT_SPEED * (1.8 - 1.4 * clampf(k, 0.0, 1.0)) * delta
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		position += cam.global_basis.x * (_side * DRIFT * (1.0 - k)) * delta
	var pop := CRIT_POP if _crit else POP
	var pk := clampf(_time / POP_TIME, 0.0, 1.0)
	pixel_size = _base_px * lerpf(pop, 1.0, 1.0 - pow(1.0 - pk, 3.0))
	var c := _color
	if _crit and pk < 1.0:
		c = Color.WHITE.lerp(_color, pk)              # the crit's flash
	c.a = clampf((1.0 - k) / FADE, 0.0, 1.0)
	modulate = c
	if _time >= _life:
		_recycle()


func _recycle() -> void:
	visible = false
	set_process(false)
	remove_from_group(&"floating_text")
	_live.erase(self)
	if _pool.size() < POOL:
		_pool.append(self)
	else:
		queue_free()
