class_name EliteMechanic
extends Node
## A bounty elite's signature move (data/enemy_types.json `mechanic`), a child of its EnemyDrone:
##   slam        every `every` s with its target within `radius`: plants itself, a red ring grows for `windup` s, then
##               everything still inside takes damage_mult x its damage
##   rebuild     once, below `below` of its health: pulls itself back together up to `to` over `time` s
##   unison      every member of `group` (The Choir) keeps one shared swing clock: they fire together
##   charge      every `every` s, a target further than `min_range`: rushes it at `speed` m/s and hits for damage_mult
##   web         its hits slow you (slow_on_hit for slow_time); every `every` s a target within web_range is webbed
##               (web_slow for web_time)
##   brood_call  once, below `below` of its health: `count` of `spawn` crawl out and join the fight
## While busy() (a charge or a slam) the drone's own AI stands aside (EnemyDrone._process_aggro).

## group -> shared beat time (seconds of game time) for unison
static var _beats: Dictionary = {}
## Game time for the beats: advanced once per physics frame by whichever mechanic ticks first.
static var _game_time := 0.0
static var _time_frame := -1

var drone: EnemyDrone
var spec: Dictionary = {}
var kind := ""
var _cd := 0.0
var _used := false
var _busy := 0.0
var _rebuild_left := 0.0
var _rebuild_rate := 0.0
var _charge_to := Vector3.INF
var _ring: MeshInstance3D


func setup(owner_drone: EnemyDrone, mechanic: Dictionary) -> void:
	drone = owner_drone
	spec = mechanic
	kind = String(mechanic.get("type", ""))
	_cd = float(spec.get("every", 8.0)) * 0.5
	name = "EliteMechanic"
	if kind == "web":
		drone.struck.connect(_on_struck)


## A charge or a slam is under way: the drone's AI waits.
func busy() -> bool:
	return _busy > 0.0


func _physics_process(delta: float) -> void:
	if drone == null or drone.is_dead():
		return
	if Engine.get_physics_frames() != _time_frame:
		_time_frame = Engine.get_physics_frames()
		_game_time += delta
	match kind:
		"rebuild":
			_tick_rebuild(delta)
		"brood_call":
			if not _used and drone.state == EnemyDrone.State.AGGRO and drone.get_health_fraction() < float(spec.get("below", 0.5)):
				_used = true
				_brood_call()
		"unison":
			_tick_unison()
	if drone.state != EnemyDrone.State.AGGRO:
		_busy = 0.0
		_charge_to = Vector3.INF
		_clear_ring()
		return
	var target := drone.current_target()
	if target == null:
		return
	if _busy > 0.0:
		_busy -= delta
		match kind:
			"charge":
				_tick_charge(delta, target)
			"slam":
				_tick_slam(target)
		return
	_cd -= delta
	if _cd > 0.0:
		return
	var d := _flat(drone.global_position, target.global_position)
	match kind:
		"slam":
			if d <= float(spec.get("radius", 6.0)):
				_start_slam()
		"charge":
			if d >= float(spec.get("min_range", 7.0)) and d < 30.0:
				_start_charge(target)
		"web":
			if d <= float(spec.get("web_range", 18.0)):
				_cd = float(spec.get("every", 11.0))
				CombatFX.tracer(drone.get_tree().current_scene, drone.aim_point(), target.global_position + Vector3.UP, Color(0.85, 0.85, 0.8), 0.06)
				_slow(target, float(spec.get("web_slow", 0.5)), float(spec.get("web_time", 4.0)), "%s webs you!" % drone.enemy_name)


# ------------------------------------------------------------------ slam

func _start_slam() -> void:
	_busy = float(spec.get("windup", 1.2))
	_cd = float(spec.get("every", 9.0))
	_ring = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = float(spec.get("radius", 6.0))
	disc.bottom_radius = disc.top_radius
	disc.height = 0.05
	_ring.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.15, 0.1, 0.25)
	_ring.material_override = mat
	drone.get_tree().current_scene.add_child(_ring)
	_ring.global_position = drone.global_position - Vector3.UP * (drone.hover_height - 0.05)
	_ring.scale = Vector3(0.1, 1, 0.1)
	FloatingText3D.spawn_text(drone, drone.aim_point() + Vector3.UP * 1.2, "%s winds up a slam!" % drone.enemy_name, Color(1.0, 0.4, 0.3))


func _tick_slam(target: Node3D) -> void:
	var total := float(spec.get("windup", 1.2))
	if _ring:
		var f := clampf(1.0 - _busy / total, 0.1, 1.0)
		_ring.scale = Vector3(f, 1, f)
	if _busy > 0.0:
		return
	_clear_ring()
	var r := float(spec.get("radius", 6.0))
	CombatFX.shockwave(drone.get_tree().current_scene, drone.global_position, r, Color(1.0, 0.3, 0.2))
	if _flat(drone.global_position, target.global_position) <= r and target.has_method("take_damage"):
		target.take_damage(drone.attack_damage * float(spec.get("damage_mult", 1.6)), drone.enemy_name, drone, "physical")


func _clear_ring() -> void:
	if _ring and is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null


# ------------------------------------------------------------------ charge

func _start_charge(target: Node3D) -> void:
	_busy = 2.5
	_cd = float(spec.get("every", 10.0))
	_charge_to = target.global_position
	FloatingText3D.spawn_text(drone, drone.aim_point() + Vector3.UP * 1.5, "%s charges!" % drone.enemy_name, Color(1.0, 0.5, 0.2))


func _tick_charge(delta: float, target: Node3D) -> void:
	var to := target.global_position
	var flat := Vector3(to.x - drone.global_position.x, 0.0, to.z - drone.global_position.z)
	var reach := drone.attack_range + 0.5
	if flat.length() <= reach or _busy <= 0.0:
		if flat.length() <= reach + 0.5 and target.has_method("take_damage"):
			target.take_damage(drone.attack_damage * float(spec.get("damage_mult", 1.5)), drone.enemy_name, drone, "physical")
			CombatFX.sparks(drone.get_tree().current_scene, to + Vector3.UP, 16, Color(1.0, 0.5, 0.2), 4.0, 0.5)
		_busy = 0.0
		_charge_to = Vector3.INF
		return
	drone.look_at(Vector3(to.x, drone.global_position.y, to.z), Vector3.UP, true)
	drone.velocity = flat.normalized() * float(spec.get("speed", 14.0)) + Vector3.DOWN * 4.0
	drone.move_and_slide()


# ------------------------------------------------------------------ rebuild

func _tick_rebuild(delta: float) -> void:
	if _rebuild_left > 0.0:
		_rebuild_left -= delta
		drone.health = minf(drone.health + _rebuild_rate * delta, drone.max_health)
		drone.call("_update_bar")
		return
	if _used or drone.state != EnemyDrone.State.AGGRO or drone.get_health_fraction() >= float(spec.get("below", 0.3)):
		return
	_used = true
	var t := float(spec.get("time", 2.5))
	_rebuild_left = t
	_rebuild_rate = (drone.max_health * float(spec.get("to", 0.65)) - drone.health) / t
	CombatFX.sparks(drone.get_tree().current_scene, drone.aim_point(), 40, Color(1.0, 0.75, 0.3), 5.0, 0.8)
	FloatingText3D.spawn_text(drone, drone.aim_point() + Vector3.UP * 1.5, "%s rebuilds itself from the wrecks!" % drone.enemy_name, Color(1.0, 0.8, 0.3))
	Chat.instance().combat("%s rebuilds itself from the wrecks!" % drone.enemy_name)


# ------------------------------------------------------------------ unison

## Every member of the group keeps the same swing clock: when one is ready they all are.
func _tick_unison() -> void:
	var group := String(spec.get("group", "choir"))
	var interval := drone.attack_interval
	var now := _game_time
	var beat := float(_beats.get(group, now + interval))
	if now >= beat:
		beat += interval * ceilf((now - beat) / interval + 0.0001)
	_beats[group] = beat
	if drone.state == EnemyDrone.State.AGGRO:
		drone.set("_swing_cd", maxf(beat - now, 0.0))


## Seconds until the group's next shared beat (tests).
static func next_beat(group: String) -> float:
	return float(_beats.get(group, 0.0))


# ------------------------------------------------------------------ web

func _on_struck(target: Node3D, _info: Dictionary) -> void:
	_slow(target, float(spec.get("slow_on_hit", 0.3)), float(spec.get("slow_time", 3.0)), "")


func _slow(target: Node3D, amount: float, time: float, text: String) -> void:
	var ab = target.get("abilities")
	if ab is AbilitySystem:
		(ab as AbilitySystem).apply_slow_debuff(amount, time, "Webbed")
	if text != "":
		Chat.instance().combat(text)


# ------------------------------------------------------------------ brood call

func _brood_call() -> void:
	var t := String(spec.get("spawn", "skitter"))
	var n := int(spec.get("count", 3))
	var target := drone.current_target()
	FloatingText3D.spawn_text(drone, drone.aim_point() + Vector3.UP * 1.2, "%s shrieks -- something answers!" % drone.enemy_name, Color(0.7, 1.0, 0.4))
	Chat.instance().combat("%s shrieks. Something answers from the dark." % drone.enemy_name)
	for i in n:
		var e := EnemySpawnPoint.create_enemy(t)
		e.name = "%s_Kin_%d" % [drone.name, i + 1]
		e.level = maxi(drone.level - 2, 1)
		var a := TAU * i / n
		e.position = drone.global_position + Vector3(cos(a), 0.0, sin(a)) * 3.0
		drone.get_parent().add_child(e)
		if target:
			e.add_threat(target, 1.0)
			e.notice(target)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
