class_name WardenK7Fight
extends BossEncounter
## Boss 1 of The Underdeep: Containment Warden K-7, a Kessler security mech in the survey annex's containment hall,
## still enforcing a quarantine nobody lifted. The hall's floor is a GRID x GRID grid of TILE m steam grates
## (underdeep.blend: BossArena_Warden `tile`, `grid`).
##   Quarantine Sweep  every SWEEP_EVERY s: it stops and a red line marks where its beam starts (fill timer); then
##                     the beam -- ankle high -- turns once round the hall (SWEEP_TIME s). Jump it or take
##                     SWEEP_MULT x its damage and a shove
##   Lockdown Field    every LOCK_EVERY s: a circle under each party member and LOCK_EXTRA more, filling over
##                     LOCK_WIND s; whoever is still inside is caged -- rooted (Caged) and burned
##   Repair Drones     every DRONE_EVERY s: two maintenance drones drop from the ceiling hatches (WardenDock_n) and
##                     channel Repair Beams at it (RepairDrone): kill them or interrupt them
##   Purge Protocol    below 30%: every PURGE_EVERY s a pattern of grates vents steam -- the venting tiles fill red,
##                     the safe ones are marked green -- PURGE_MULT x its damage to whoever stands on a vent

const SWEEP_EVERY := 24.0
const SWEEP_WIND := 2.5
const SWEEP_TIME := 6.0
const SWEEP_MULT := 2.4
## Feet this far above the floor clear the beam (a jump).
const SWEEP_CLEAR := 0.45
const BEAM_HEIGHT := 0.4
const LOCK_EVERY := 17.0
const LOCK_WIND := 3.0
const LOCK_RADIUS := 3.0
const LOCK_EXTRA := 2
const CAGE_TIME := 4.0
const DRONE_EVERY := 45.0
const PURGE_EVERY := 7.5
const PURGE_WIND := 2.5
const PURGE_MULT := 2.0
const PATTERNS := ["checker", "rows", "checker_odd", "cols", "ring", "core"]

var tile := 4.0
var grid := 6
var docks: Array[Vector3] = []
var purging := false
var drones: Array[RepairDrone] = []
var _sweep_cd := 0.0
var _lock_cd := 0.0
var _drone_cd := 0.0
var _purge_cd := 0.0
var _purge_n := 0
var _sweep_t := -1.0
var _sweep_angle := 0.0
var _sweep_hit := {}
var _beam: Node3D


func _init() -> void:
	title = "Kessler Security -- Quarantine Protocol 7"
	phases = [0.3]
	intro_line = "Containment Warden K-7 grinds upright on its cradle: \"QUARANTINE IN EFFECT. THIS SECTOR IS SEALED. REMAIN WHERE YOU ARE.\""
	aggro_line = "Containment Warden K-7: \"UNAUTHORIZED PERSONNEL. CONTAINMENT RESPONSE AUTHORIZED.\""
	death_line = "Containment Warden K-7: \"QUARANTINE... PROTOCOL... LIFTED.\" Its lights die. Somewhere down the corridor, a shutter grinds open."


func _engaged() -> void:
	_sweep_cd = 11.0
	_lock_cd = 6.0
	_drone_cd = 25.0
	_purge_cd = 2.0
	purging = false
	_purge_n = 0


func _reset() -> void:
	_end_sweep()
	purging = false
	drones.clear()


func _defeated() -> void:
	_end_sweep()


## The hall is square (GRID x TILE m a side): all of it, out to the walls and the doorway, is the arena -- a circle
## would leave its corners outside, and backing into one would reset the fight.
func covers(p: Vector3) -> bool:
	var half := tile * grid * 0.5 + 2.0
	return absf(p.x - arena_center.x) <= half and absf(p.z - arena_center.z) <= half and absf(p.y - arena_center.y) < 6.0


## The centres of the hall's floor tiles (GRID x GRID, TILE m).
func tiles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in grid:
		for j in grid:
			out.append(arena_center + Vector3(tile * (i - (grid - 1) * 0.5), 0.0, tile * (j - (grid - 1) * 0.5)))
	return out


## Does pattern `p` vent tile (i, j)?
func vents(p: String, i: int, j: int) -> bool:
	var edge := mini(mini(i, j), mini(grid - 1 - i, grid - 1 - j))
	match p:
		"checker":
			return (i + j) % 2 == 0
		"checker_odd":
			return (i + j) % 2 == 1
		"rows":
			return i % 2 == 0
		"cols":
			return j % 2 == 0
		"ring":
			return edge == 0
		"core":
			return edge >= 1
	return false


func _phase(k: int) -> void:
	if k == 1:
		purging = true
		_purge_cd = 3.0
		emote("Containment Warden K-7: \"CONTAINMENT FAILING. INITIATING PURGE PROTOCOL.\" Steam hisses in the floor grates.",
			"PURGE PROTOCOL -- stand on the green grates!", 3.0)


func _fight(delta: float) -> void:
	if _sweep_t >= 0.0:
		_tick_sweep(delta)
		return
	_sweep_cd -= delta
	_lock_cd -= delta
	_drone_cd -= delta
	if purging:
		_purge_cd -= delta
		if _purge_cd <= 0.0:
			_purge_cd = PURGE_EVERY
			_purge()
			return
	if _sweep_cd <= 0.0 and (not purging or _purge_cd > PURGE_WIND + 1.0):
		_sweep_cd = SWEEP_EVERY
		_start_sweep()
	elif _lock_cd <= 0.0 and not purging:
		_lock_cd = LOCK_EVERY
		_lockdown()
	elif _drone_cd <= 0.0:
		_drone_cd = DRONE_EVERY
		_call_drones()


# ------------------------------------------------------------------ Quarantine Sweep

func _start_sweep() -> void:
	mark("quarantine_sweep")
	boss.held = true
	boss.steer_to(boss.global_position, 0.0)
	var target := boss.current_target()
	var a := randf() * TAU
	if target:                      # it starts a quarter turn away from its target, so the beam comes round to them
		a = atan2(target.global_position.z - boss.global_position.z, target.global_position.x - boss.global_position.x) - PI * 0.5
	_sweep_angle = a
	var reach := beam_reach()
	var from := boss.global_position
	line(from, from + Vector3(cos(a), 0.0, sin(a)) * reach, 1.2, SWEEP_WIND)
	emote("Containment Warden K-7: \"QUARANTINE SWEEP. REMAIN STILL.\"", "QUARANTINE SWEEP -- jump the beam!", SWEEP_WIND)
	_sweep_t = 0.0
	_sweep_hit.clear()


## Seconds until the sweep's beam passes over `p` (INF when there's no sweep, or `p` is out of its reach): when to jump.
func sweep_eta(p: Vector3) -> float:
	if _sweep_t < 0.0 or not is_instance_valid(boss):
		return INF
	var d := p - boss.global_position
	if Vector2(d.x, d.z).length() > beam_reach():
		return INF
	var omega := TAU / SWEEP_TIME
	var ahead := wrapf(atan2(d.z, d.x) - _sweep_angle, 0.0, TAU) / omega
	if _sweep_t < SWEEP_WIND:
		return SWEEP_WIND - _sweep_t + ahead
	return ahead if _sweep_t + ahead <= SWEEP_WIND + SWEEP_TIME else INF


## The repair drones still flying: kill them first (AI companions).
func priority_targets() -> Array[EnemyDrone]:
	var out: Array[EnemyDrone] = []
	for d in drones:
		if is_instance_valid(d) and not d.is_dead():
			out.append(d)
	return out


func beam_reach() -> float:
	return tile * grid * 0.75


func _tick_sweep(delta: float) -> void:
	_sweep_t += delta
	boss.steer_to(boss.global_position, 0.0)
	if _sweep_t < SWEEP_WIND:
		return
	if _beam == null:
		_beam = _make_beam()
	var a0 := _sweep_angle
	var omega := TAU / SWEEP_TIME
	_sweep_angle += omega * delta
	_beam.global_position = Vector3(boss.global_position.x, arena_center.y + BEAM_HEIGHT, boss.global_position.z)
	_beam.rotation.y = -_sweep_angle
	var reach := beam_reach()
	for p in Party.alive(get_tree()):
		var d := p.global_position - boss.global_position
		if Vector2(d.x, d.z).length() > reach or _sweep_hit.has(p.get_instance_id()):
			continue
		var pa := atan2(d.z, d.x)
		if wrapf(pa - a0, 0.0, TAU) <= omega * delta + 0.0001:
			_sweep_hit[p.get_instance_id()] = true
			if p.global_position.y - arena_center.y > SWEEP_CLEAR:
				mark("sweep_jumped")
				continue
			mark("sweep_hit")
			p.take_damage(boss.attack_damage * SWEEP_MULT, "Quarantine Sweep", boss, "energy")
			knock(p, boss.global_position, 6.0, 2.5)
			CombatFX.sparks(dungeon, p.global_position + Vector3.UP * 0.4, 18, Color(1.0, 0.3, 0.2), 4.0, 0.4)
	if _sweep_t >= SWEEP_WIND + SWEEP_TIME:
		_end_sweep()


func _end_sweep() -> void:
	_sweep_t = -1.0
	if _beam and is_instance_valid(_beam):
		_beam.queue_free()
	_beam = null
	if is_instance_valid(boss) and not boss.is_dead():
		boss.held = false


func _make_beam() -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "QuarantineBeam"
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var reach := beam_reach()
	bm.size = Vector3(reach, 0.14, 0.14)
	mi.mesh = bm
	mi.position.x = reach * 0.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.2, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.2, 0.1)
	mat.emission_energy_multiplier = 3.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.25, 0.15)
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	glow.position.x = reach * 0.5
	pivot.add_child(glow)
	own(pivot)
	dungeon.add_child(pivot)
	return pivot


# ------------------------------------------------------------------ Lockdown Field

func _lockdown() -> void:
	mark("lockdown_field")
	emote("Containment Warden K-7: \"LOCKDOWN FIELD DEPLOYED.\"", "LOCKDOWN FIELD -- get out of the marked zones!", LOCK_WIND)
	var spots: Array[Vector3] = []
	for p in in_arena():
		spots.append(p.global_position)
	for i in LOCK_EXTRA:
		spots.append(random_spot(arena_radius - 2.0))
	for at in spots:
		var t := circle(at, LOCK_RADIUS, LOCK_WIND, Telegraph.ENERGY)
		t.fired.connect(_cage)


func _cage(t: Telegraph) -> void:
	mark("lockdown_closed")
	var cage := MeshInstance3D.new()
	cage.name = "LockdownCage"
	var cm := CylinderMesh.new()
	cm.top_radius = LOCK_RADIUS
	cm.bottom_radius = LOCK_RADIUS
	cm.height = 3.2
	cm.cap_top = false
	cm.cap_bottom = false
	cage.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(Telegraph.ENERGY, 0.28)
	cage.material_override = mat
	own(cage)
	dungeon.add_child(cage)
	cage.global_position = t.global_position + Vector3.UP * 1.6
	get_tree().create_timer(CAGE_TIME).timeout.connect(func() -> void:
		if is_instance_valid(cage):
			cage.queue_free())
	for p in hit(t, 0.8, "energy", "Lockdown Field"):
		mark("caged")
		var ab = p.get("abilities")
		if ab is AbilitySystem:
			(ab as AbilitySystem).apply_slow_debuff(0.95, CAGE_TIME, "Caged")


# ------------------------------------------------------------------ Repair Drones

func _call_drones() -> void:
	mark("repair_drones")
	emote("Containment Warden K-7: \"UNIT DAMAGED. REQUESTING MAINTENANCE.\" Hatches clank open in the ceiling.",
		"REPAIR DRONES -- kill or interrupt them!", 2.5)
	var picks := docks.duplicate()
	picks.shuffle()
	for k in mini(2, picks.size()):
		var d := RepairDrone.new()
		d.enemy_type = "ud_repair_drone"
		d.name = "RepairDrone_%d" % k
		d.level = level - 1
		d.warden = boss
		d.nav_map_rid = boss.nav_map_rid
		dungeon.add_child(d)
		d.global_position = picks[k]
		d.spawn_position = picks[k]
		d.scale_stats(health_mult, damage_mult)
		own(d)
		drones.append(d)


# ------------------------------------------------------------------ Purge Protocol

func _purge() -> void:
	var p: String = PATTERNS[_purge_n % PATTERNS.size()]
	_purge_n += 1
	mark("purge_protocol")
	emote("Steam shrieks up through the grates!", "PURGE -- move to a green grate!", PURGE_WIND)
	var centres := tiles()
	for i in grid:
		for j in grid:
			var at: Vector3 = centres[i * grid + j]
			if vents(p, i, j):
				var t := own(Telegraph.square(dungeon, at, tile * 0.5 - 0.06, PURGE_WIND)) as Telegraph
				t.fired.connect(_vent)
			else:
				var s := own(Telegraph.square(dungeon, at, tile * 0.5 - 0.3, 0.0, Telegraph.SAFE)) as Telegraph
				s.life = PURGE_WIND + 0.3


func _vent(t: Telegraph) -> void:
	CombatFX.smoke(dungeon, t.global_position + Vector3.UP * 0.2, 6, 1.4)
	for p in hit(t, PURGE_MULT, "fire", "Purge Protocol"):
		mark("purge_hit")
