class_name O42Walker
extends Node3D
## One of Outpost-42's crowd (O42People): a citizen in a POLYGON Sci-Fi Worlds outfit who walks a baked route
## (assets/models/zones/outpost42/city/routes.json: tools/bake_o42_nav.gd) from stop to stop -- sits on a bench or a
## bar stool (the seat's Sittable taken while there), browses a stall, plays an arcade cabinet, looks through a
## telescope -- or sits where it was put (a sitter), or walks security's beat (a patrol). No physics, no navigation
## queries: it follows the baked polylines and finds the floor with a ray now and then. Not interactable.
## Animation is throttled by distance (every frame near, every few frames further, frozen out of sight past FAR).

const WALK_SPEED := 1.35
const PATROL_SPEED := 1.25
const FAR := 55.0
const MID := 18.0

var mode := "route"            # route / sit / patrol / stand (put somewhere, watching: the ceremony's crowd)
var route := {}                # {stops, legs}
var patrol: PackedVector3Array
var seat_marker := ""
var city: Outpost42City
var appearance := {}
var chunk := ""

var _model: Node3D
var _anim: AnimationPlayer
var _sit: SitPoseModifier
var _seat: Sittable
var _seat_anchor: Node3D
var _leg := 0
var _pt := 0
var _state := "walk"           # walk / dwell
var _dwell := 0.0
var _floor_t := 0.0
var _floor_y := 0.0
var _have_floor := false
var _anim_acc := 0.0
var _frame := 0
var _stride := 1
var _rng := RandomNumberGenerator.new()


func setup(app: Dictionary, seed_value: int) -> bool:
	appearance = app
	_rng.seed = seed_value
	_model = CharacterBuilder.build(CharacterAppearance.from_dict(app), float(CharacterCatalog.get_value("defaults", "height", 1.8)) * _rng.randf_range(0.95, 1.04))
	if _model == null:
		return false
	_model.name = "Model"
	add_child(_model)
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	add_child(_anim)
	_anim.root_node = _anim.get_path_to(_model)
	_anim.add_animation_library(&"", CharacterCatalog.animation_library())
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for g in _model.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = FAR + 10.0
	return true


## O42People's pool: built once (behind the loading), then activate()d with a job and park()ed when its district goes.
var pooled := false


func _ready() -> void:
	add_to_group(&"o42_crowd")
	if not pooled:
		_start()


## A pooled walker's job: `kind` route / sit / patrol, its data, its chunk.
func activate(kind: String, data: Variant, k: String) -> void:
	mode = kind
	chunk = k
	route = data if kind == "route" else {}
	seat_marker = String(data) if kind == "sit" else ""
	if kind == "patrol":
		var pts := PackedVector3Array()
		for pp: Array in data:
			pts.append(_v(pp))
		patrol = pts
	_have_floor = false
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	_start()


## Back to the pool: off its seat, hidden, not processing.
func park() -> void:
	_stand_up()
	_state = "walk"
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	position = Vector3(0.0, -400.0, 0.0)


func _start() -> void:
	match mode:
		"route":
			var stops: Array = route.stops
			_leg = _rng.randi() % stops.size()
			var pts: Array = route.legs[_leg]
			_pt = _rng.randi() % maxi(pts.size() - 1, 1)
			position = _v(pts[_pt])
			_walk()
		"sit":
			if not _sit_on_marker(seat_marker, INF):
				_state = "stand"                 # (the seat's taken: just stands there)
				_play("Idle", 1.0)
		"patrol":
			_pt = _rng.randi() % maxi(patrol.size() - 1, 1)
			position = patrol[_pt]
			_walk()
		"stand":
			_state = "stand"
			_play("Idle_Neutral" if _rng.randf() < 0.5 else "Idle", 1.0)


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _walk() -> void:
	_state = "walk"
	_play("Walk", 1.0)


func _play(clip: String, speed: float, blend := 0.3) -> void:
	if _anim.has_animation(clip) and _anim.current_animation != clip:
		_anim.play(clip, blend)
	_anim.speed_scale = speed


## A talking gesture (O42Life's chatter): `clip` once, then back to standing.
func gesture(clip := "Interact") -> void:
	if _anim.has_animation(clip):
		_anim.play(clip, 0.25)
		_anim.queue("Idle_Neutral" if _anim.has_animation("Idle_Neutral") else "Idle")


## O42Life's events: walk to `target` (city space) at `speed`, then stand there facing `face` (a yaw) and call `done`.
var _goto := Vector3.INF
var _goto_speed := 1.4
var _goto_face := INF
var _goto_done := Callable()


func go_to(target: Vector3, speed := 1.4, face := INF, done := Callable()) -> void:
	_stand_up()
	mode = "stand"
	_goto = target
	_goto_speed = speed
	_goto_face = face
	_goto_done = done
	_have_floor = false
	_state = "goto"
	_play("Run" if speed > 2.5 else "Walk", clampf(speed / 1.4, 0.7, 1.6))


## Stands at `at` (city space) facing yaw `face` (chatter groups, the busker).
func stand_at(at: Vector3, face: float) -> void:
	_stand_up()
	mode = "stand"
	position = at
	rotation = Vector3(0.0, face, 0.0)
	_state = "stand"
	_have_floor = false
	_play("Idle_Neutral" if _rng.randf() < 0.5 else "Idle", 1.0)


## Wave / cheer (the ceremony's applause).
func cheer() -> void:
	if _anim.has_animation("Wave"):
		_anim.play("Wave", 0.2)
		_anim.queue("Idle" if _state != "sit" else _anim.current_animation)


func _process(delta: float) -> void:
	var player := Interaction.instance().get_player()
	var d := global_position.distance_to(player.global_position) if player else 0.0
	visible = d < FAR
	match _state:
		"walk":
			if mode == "route" or mode == "patrol":
				_advance(delta)
		"goto":
			_step(_goto, delta, _goto_speed, func() -> void:
				_state = "stand"
				if _goto_face != INF:
					rotation.y = _goto_face
				_play("Idle_Neutral", 1.0)
				var cb := _goto_done
				_goto_done = Callable()
				if cb.is_valid():
					cb.call())
		"dwell", "sit":
			_dwell -= delta
			if _dwell <= 0.0 and mode == "route":
				_stand_up()
				_leg = (_leg + 1) % (route.stops as Array).size()
				_pt = 0
				_walk()
	if not visible:
		return
	_frame += 1
	_stride = 1 if d < MID else 3
	_anim_acc += delta
	if _frame % _stride == 0:
		_anim.advance(_anim_acc)
		_anim_acc = 0.0
	_floor_t -= delta
	if _floor_t <= 0.0 and _state in ["walk", "goto"]:
		_floor_t = 0.4
		var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.2, global_position + Vector3.DOWN * 2.5, 1))
		if not hit.is_empty():
			_floor_y = city.to_local(hit.position).y
			_have_floor = true


func _advance(delta: float) -> void:
	var pts: Array
	if mode == "patrol":
		pts = []
		var next := (_pt + 1) % patrol.size()
		var target := patrol[next]
		_step(target, delta, PATROL_SPEED, func() -> void: _pt = next)
		return
	pts = route.legs[_leg]
	if _pt + 1 >= pts.size():
		_arrive()
		return
	_step(_v(pts[_pt + 1]), delta, WALK_SPEED, func() -> void: _pt += 1)


func _step(target: Vector3, delta: float, speed: float, reached: Callable) -> void:
	var here := position
	var flat := Vector3(target.x - here.x, 0.0, target.z - here.z)
	var dist := flat.length()
	if dist < 0.15:
		reached.call()
		return
	var move := flat / dist * minf(speed * delta, dist)
	var y := _floor_y if _have_floor else target.y - 0.4
	position = Vector3(here.x + move.x, lerpf(here.y, y, 0.25), here.z + move.z)
	rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-8.0 * delta))


func _arrive() -> void:
	var stops: Array = route.stops
	var stop: Dictionary = stops[(_leg + 1) % stops.size()]
	var dwell: Array = stop.get("dwell", [8.0, 16.0])
	var t := _rng.randf_range(float(dwell[0]), float(dwell[1]))
	if String(stop.act) == "sit" and _sit_on_marker(String(stop.marker), t):
		return
	_state = "dwell"
	_dwell = t
	rotation.y = float(stop.get("face", rotation.y))
	_play("Interact" if String(stop.act) in ["arcade", "shop"] and _rng.randf() < 0.6 else ("Idle_Neutral" if _rng.randf() < 0.5 else "Idle"), 1.0)


## Sits on the seat at marker `n` (its Sittable taken if it's loaded and free) for `t` s. False if it's taken.
func _sit_on_marker(n: String, t: float) -> bool:
	if not city.has_marker(n):
		return false
	var places: Node = city.places
	_seat = places.seat(n) if places else null
	if _seat and not _seat.is_free():
		_seat = null
		return false
	if _seat:
		_seat.take(self)
	var xf: Transform3D = city.markers[n].xform
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized()
	position = xf.origin
	rotation = Vector3(0.0, atan2(-f.x, -f.z), 0.0)
	_sit = SitPoseModifier.new()
	_sit.name = "SitPose"
	_sit.anchor = self
	_model.get_node("%GeneralSkeleton").add_child(_sit)
	var post := PostureModifier.of(_model)
	if post:
		post.set_target(0.6)
	_play("Idle", 1.0)
	_state = "sit"
	_dwell = t
	return true


func _stand_up() -> void:
	if _sit:
		_sit.queue_free()
		_sit = null
		var post := PostureModifier.of(_model)
		if post:
			post.set_target(0.0)
		position += -basis.z * 0.55
	if _seat and is_instance_valid(_seat):
		_seat.release(self)
	_seat = null


func _exit_tree() -> void:
	if _seat and is_instance_valid(_seat):
		_seat.release(self)
