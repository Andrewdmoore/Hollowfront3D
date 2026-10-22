class_name Guard3D
extends Npc3D
## Ashfall Security: a station guard (data/npc_roster.cfg [Guard_*] sections, spawned by NpcSpawner). Built like any
## roster NPC -- the shared uniform ([uniform.security]: armour, duty belt, helmet) under each guard's own face, helmet
## visor and kit -- and holding the security carbine (HoldPoseModifier).
##   post     stands at its GuardPost_* marker, the carbine slung; salutes when you walk up (once per approach), turns
##            its head after you
##   patrol   walks its wall's GuardPatrol_<wall>_01.. markers back and forth along the walkway (pausing at each end,
##            looking out), the carbine at low ready; nods as you pass
## Any of them opens fire on a hostile mob (group "enemies", not evading) that comes within GATE_ZONE of a gate
## (the GuardPost_*_Gate markers) and is in range and sight: the carbine shouldered, a shot every SHOT_INTERVAL. The
## mob turns on the guard (threat), which can't be killed (wounds heal). Kills by guards give no loot or XP.
## Talk (F) for a line from the shared "Guard" dialogue. stand_down (tests): nobody shoots.

static var stand_down := false

const GREET_RANGE := 4.5
const GREET_RESET := 9.0
const LOOK_RANGE := 7.0
const ENGAGE_RANGE := 34.0
const GATE_ZONE := 26.0
const SCAN_INTERVAL := 0.35
const SHOT_INTERVAL := 1.4
const DRAW_TIME := 0.45
const WALK_SPEED := 1.3
const END_PAUSE := 4.0
## The Walk clip's stride speed (m/s) at speed_scale 1.
const WALK_CLIP_SPEED := 1.35
const SHOT_COLOR := Color(1.0, 0.72, 0.3)
## Roughly the station's middle (Godot): patrols look away from it at the ends of their walk.
const STATION_CENTRE := Vector3(-4.5, 0.0, 1.0)

enum Mode { POST, PATROL }

var mode := Mode.POST
var greeting := "salute"
## Patrol path (global points) and where along it the guard is.
var patrol: Array[Vector3] = []
var gates: Array[Vector3] = []
var shots_fired := 0
var target: Node3D
var _seg := 1
var _dir := 1
var _pause := 0.0
var _scan := 0.0
var _shot_cd := 0.0
var _draw := 0.0
var _greeted := false
var _idle_hold := "rifle_slung"
var _ray_skip: Array[RID] = []


func _ready() -> void:
	super()
	waves = false
	add_to_group(&"guards")
	greeting = String(CharacterCatalog.get_value(npc_id, "greeting", "salute" if mode == Mode.POST else "nod"))
	_idle_hold = "rifle_slung" if mode == Mode.POST else "rifle_ready"
	if hold_pose:
		hold_pose.set_hold(_idle_hold)
	if _body:
		_ray_skip.append(_body.get_rid())


## Called by the spawner before the guard enters the tree.
func configure(guard_mode: Mode, path: Array[Vector3], gate_points: Array[Vector3]) -> void:
	mode = guard_mode
	patrol = path
	gates = gate_points


func in_combat() -> bool:
	return target != null


func current_hold() -> String:
	return hold_pose.hold if hold_pose else ""


## Is it on its patrol walk right now (moving, not paused / talking / fighting)?
func walking() -> bool:
	return mode == Mode.PATROL and target == null and _pause <= 0.0 and Interaction.instance().current != self


func _behave(delta: float, player: Node3D, d: float) -> void:
	_scan -= delta
	if _scan <= 0.0:
		_scan = SCAN_INTERVAL
		target = _find_target()
	if target:
		_fight(delta)
		return
	if hold_pose and hold_pose.hold != _idle_hold:
		hold_pose.set_hold(_idle_hold)
	_draw = 0.0
	var talking := Interaction.instance().current == self
	if d > GREET_RESET:
		_greeted = false
	var near := d <= LOOK_RANGE or talking
	if hold_pose:
		hold_pose.look_target = player.global_position + Vector3.UP * 1.5 if near else Vector3.INF
	if not _greeted and d <= GREET_RANGE and not talking:
		_greeted = true
		if hold_pose:
			hold_pose.gesture(greeting if greeting == "nod" or _idle_hold == "rifle_slung" else "nod")
	if mode == Mode.PATROL and not talking:
		_walk(delta)
		return
	var yaw := 0.0
	if talking or (d <= GREET_RANGE and greeting == "salute"):
		yaw = _yaw_to(player.global_position)
	play_loop(idle_animation)
	turn_visual(yaw, delta)


func _walk(delta: float) -> void:
	if patrol.size() < 2:
		play_loop(idle_animation)
		return
	if _pause > 0.0:
		_pause -= delta
		play_loop(idle_animation)
		var out := global_position - STATION_CENTRE
		out.y = 0.0
		var axis := Vector3(signf(out.x), 0, 0) if absf(out.x) > absf(out.z) * 1.2 else Vector3(0, 0, signf(out.z))
		turn_visual(_yaw_to(global_position + axis), delta)
		return
	var goal := patrol[_seg]
	var to := goal - global_position
	to.y = 0.0
	var step := WALK_SPEED * delta
	if to.length() <= step:
		global_position = Vector3(goal.x, global_position.y, goal.z)
		if _seg + _dir < 0 or _seg + _dir >= patrol.size():
			_dir = -_dir
			_pause = END_PAUSE
		_seg += _dir
	else:
		global_position += to.normalized() * step
		turn_visual(_yaw_to(goal), delta)
	_settle()
	play_loop(&"Walk", 0.3, WALK_SPEED / WALK_CLIP_SPEED)


## Feet on the walkway (a ray down onto the world).
func _settle() -> void:
	var from := global_position + Vector3.UP * 1.2
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1)
	q.exclude = _ray_skip
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		global_position.y = hit.position.y


func _yaw_to(p: Vector3) -> float:
	var local := global_basis.inverse() * (p - global_position)
	return atan2(-local.x, -local.z)


# ------------------------------------------------------------------ the gates' defence

func _find_target() -> Node3D:
	if stand_down:
		return null
	var best: Node3D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not e is EnemyDrone:
			continue
		var m := e as EnemyDrone
		if m.is_dead() or m.is_evading():
			continue
		var dd := global_position.distance_to(m.global_position)
		if dd > ENGAGE_RANGE or dd >= best_d:
			continue
		if not (_near_gate(m.global_position) or m.has_threat_on(self)):
			continue
		if not _sees(m):
			continue
		best = m
		best_d = dd
	return best


func _near_gate(p: Vector3) -> bool:
	for g in gates:
		if Vector2(p.x - g.x, p.z - g.z).length() <= GATE_ZONE:
			return true
	return false


func _eye() -> Vector3:
	return global_position + Vector3.UP * 1.6


func _sees(m: EnemyDrone) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_eye(), m.aim_point(), 1)
	var skip := _ray_skip.duplicate()
	skip.append(m.get_rid())
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _fight(delta: float) -> void:
	if not is_instance_valid(target) or (target as EnemyDrone).is_dead():
		target = null
		return
	var aim := (target as EnemyDrone).aim_point()
	if hold_pose:
		hold_pose.set_hold("rifle_aim")
		hold_pose.aim_at = aim
		hold_pose.look_target = aim
	play_loop(idle_animation)
	turn_visual(_yaw_to(target.global_position), delta)
	_draw += delta
	_shot_cd -= delta
	if _draw >= DRAW_TIME and _shot_cd <= 0.0:
		_shot_cd = SHOT_INTERVAL
		_shoot(target as EnemyDrone, aim)


func _shoot(m: EnemyDrone, aim: Vector3) -> void:
	var muzzle := hold_pose.socket_global("Socket_Muzzle") if hold_pose else Vector3.INF
	if muzzle == Vector3.INF:
		muzzle = _eye()
	var scene := get_tree().current_scene
	CombatFX.tracer(scene, muzzle, aim, SHOT_COLOR, 0.03)
	CombatFX.sparks(scene, aim, 8, SHOT_COLOR, 2.5, 0.35)
	shots_fired += 1
	m.take_damage(maxf(12.0, m.max_health * 0.2), false, self)


## Mobs fight back; a guard is never put down (a wound, then it heals).
func take_damage(amount: float, _attacker := "", _source: Node = null, _type := "") -> void:
	health = maxf(health - amount * 0.5, max_health * 0.25)


func is_dead() -> bool:
	return false


func _process(delta: float) -> void:
	super(delta)
	if health < max_health:
		health = minf(health + max_health * 0.05 * delta, max_health)
