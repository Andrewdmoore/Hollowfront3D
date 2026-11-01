class_name BroodMatronFight
extends BossEncounter
## Boss 2 of The Underdeep: The Brood Matron, in the side cavern off the second gallery chamber (optional).
##   Egg Sacs     her egg sacs stand round the cavern (BroodSac_n markers: "ud_egg_sac", inert, targetable). Every
##                SAC_EVERY s she calls sac_call() of them (one for a solo player, two for a party): each pulses, a ring
##                round it filling for SAC_HATCH s -- destroy it in time or it bursts into HATCH_COUNT Skitter hatchlings;
##                when too few are left for a call she lays fresh ones on the empty spots first (the waves keep coming)
##   Acid Spray   every SPRAY_EVERY s: a cone in front of her (telegraphed, SPRAY_WIND s), acid and a burn
##   Brood Tunnel every TUNNEL_EVERY s: she burrows, a circle marks where she'll come up (near one of you, TUNNEL_WIND
##                s); she bursts out there, spraying acid -- a pool stays at the exit for POOL_LIFE s
##   Frenzy       every egg sac destroyed makes her attack FRENZY faster (stacks): kill the sacs you must, not all

const SAC_EVERY := 20.0
const SAC_HATCH := 10.0
const HATCH_COUNT := 3
const SPRAY_EVERY := 13.0
const SPRAY_WIND := 2.0
const SPRAY_HALF := deg_to_rad(32.0)
const SPRAY_REACH := 12.0
const TUNNEL_EVERY := 32.0
const TUNNEL_WIND := 3.0
const TUNNEL_RADIUS := 5.0
const POOL_LIFE := 12.0
const FRENZY := 0.15

var sac_spots: Array[Vector3] = []
var sacs: Array[EnemyDrone] = []
var frenzy := 0
var hatched := 0
var _base_interval := 0.0
var _sac_cd := 0.0
var _spray_cd := 0.0
var _tunnel_cd := 0.0
var _hatching := {}         # sac instance id -> its Telegraph
var _busy := 0.0


func _init() -> void:
	title = "Mother of the Galleries"
	phases = []
	intro_line = "The cavern walls are crusted with eggs. Something enormous shifts in the middle of them, and every egg in the room twitches at once."
	aggro_line = "The Brood Matron rears up and shrieks. The eggs answer."
	death_line = "The Brood Matron shudders and slumps. All round the cavern, the eggs go still."


func _ready() -> void:
	super()
	_base_interval = boss.attack_interval
	_spawn_sacs()


func _spawn_sacs() -> void:
	for s in sacs:
		if is_instance_valid(s) and not s.is_dead():
			s.queue_free()
	sacs.clear()
	_hatching.clear()
	for k in sac_spots.size():
		_make_sac(k)


func _make_sac(k: int) -> EnemyDrone:
	var e := EnemySpawnPoint.create_enemy("ud_egg_sac")
	e.name = "EggSac_%d" % (k + 1)
	e.level = level - 1
	e.nav_map_rid = boss.nav_map_rid
	dungeon.add_child(e)
	e.global_position = sac_spots[k]
	e.spawn_position = sac_spots[k]
	e.rotation.y = randf() * TAU
	e.scale_stats(health_mult, 1.0)
	e.loot_roll = func() -> Dictionary: return {}
	e.died.connect(_on_sac_died)
	sacs.append(e)
	return e


## Fresh sacs on `n` of the spots no sac stands on (the call wants more than are left).
func _lay_sacs(n: int) -> void:
	var free: Array[int] = []
	for k in sac_spots.size():
		if not intact_sacs().any(func(s: EnemyDrone) -> bool: return s.global_position.distance_to(sac_spots[k]) < 1.0):
			free.append(k)
	free.shuffle()
	for k in free.slice(0, n):
		_make_sac(k)
		mark("egg_laid")
		CombatFX.sparks(dungeon, sac_spots[k] + Vector3.UP * 0.6, 16, Color(0.65, 0.95, 0.25), 2.0, 0.5)


func _engaged() -> void:
	_sac_cd = 8.0
	_spray_cd = 9.0
	_tunnel_cd = 22.0
	frenzy = 0
	hatched = 0
	_busy = 0.0
	boss.attack_interval = _base_interval


func _reset() -> void:
	boss.attack_interval = _base_interval
	frenzy = 0
	_busy = 0.0
	_spawn_sacs()


func _defeated() -> void:
	for t in _hatching.values():
		if is_instance_valid(t):
			t.queue_free()
	_hatching.clear()


## How many sacs a call wakes: one solo, two for a party (the instance's health scaling says which).
func sac_call() -> int:
	return 1 if health_mult < 1.5 else 2


func intact_sacs() -> Array[EnemyDrone]:
	var out: Array[EnemyDrone] = []
	for s in sacs:                                       # (a burst sac is freed: no typed lambda over this list)
		if is_instance_valid(s) and not s.is_dead():
			out.append(s)
	return out


## The egg sacs about to hatch: burst them first (AI companions).
func priority_targets() -> Array[EnemyDrone]:
	var out: Array[EnemyDrone] = []
	for s in intact_sacs():
		if _hatching.has(s.get_instance_id()):
			out.append(s)
	return out


func _fight(delta: float) -> void:
	if _busy > 0.0:
		_busy -= delta
		boss.steer_to(boss.global_position, 0.0)
		return
	_sac_cd -= delta
	_spray_cd -= delta
	_tunnel_cd -= delta
	if _tunnel_cd <= 0.0:
		_tunnel_cd = TUNNEL_EVERY
		_brood_tunnel()
	elif _spray_cd <= 0.0 and boss.current_target():
		_spray_cd = SPRAY_EVERY
		_acid_spray()
	elif _sac_cd <= 0.0:
		_sac_cd = SAC_EVERY
		_call_sacs()


# ------------------------------------------------------------------ egg sacs

func _call_sacs() -> void:
	var idle := intact_sacs().filter(func(s: EnemyDrone) -> bool: return not _hatching.has(s.get_instance_id()))
	if idle.size() < sac_call():
		_lay_sacs(sac_call() - idle.size())
		idle = intact_sacs().filter(func(s: EnemyDrone) -> bool: return not _hatching.has(s.get_instance_id()))
	if idle.is_empty():
		return
	idle.shuffle()
	mark("egg_sacs")
	emote("The Brood Matron shrieks -- her egg sacs begin to pulse!", "EGG SACS HATCHING -- destroy them!", SAC_HATCH)
	for s in idle.slice(0, sac_call()):
		var t := circle(s.global_position, 1.9, SAC_HATCH, Telegraph.ACID)
		t.harmless = true                                 # (the hatch timer: burst the sac, don't run from it)
		_hatching[s.get_instance_id()] = t
		t.fired.connect(_hatch.bind(s))


func _hatch(_t: Telegraph, sac: EnemyDrone) -> void:
	if not is_instance_valid(sac) or sac.is_dead():
		return
	mark("hatch")
	hatched += 1
	_hatching.erase(sac.get_instance_id())
	var at := sac.global_position
	sac.died.disconnect(_on_sac_died)
	sac.remove_from_group(&"enemies")
	sacs.erase(sac)
	sac.queue_free()
	CombatFX.sparks(dungeon, at + Vector3.UP * 0.6, 30, Color(0.65, 0.95, 0.25), 4.0, 0.6)
	Chat.instance().combat("An egg sac bursts -- Skitters pour out!")
	for i in HATCH_COUNT:
		var a := TAU * i / HATCH_COUNT
		spawn_add("ud_skitter_hatchling", snap(at + Vector3(cos(a), 0.0, sin(a)) * 1.2), level - 2)


func _on_sac_died(sac: EnemyDrone) -> void:
	sacs.erase(sac)
	var t: Telegraph = _hatching.get(sac.get_instance_id())
	if t and is_instance_valid(t):
		t.queue_free()
	_hatching.erase(sac.get_instance_id())
	if stage != Stage.FIGHTING:
		return
	frenzy += 1
	mark("frenzy")
	boss.attack_interval = _base_interval / (1.0 + FRENZY * frenzy)
	emote("The Brood Matron screams as her brood dies -- she lashes out faster! (Frenzy x%d)" % frenzy)
	FloatingText3D.spawn_text(boss, boss.aim_point() + Vector3.UP * 2.0, "Frenzy x%d" % frenzy, Color(1.0, 0.35, 0.2))


# ------------------------------------------------------------------ acid spray

func _acid_spray() -> void:
	mark("acid_spray")
	var target := boss.current_target()
	var dir := target.global_position - boss.global_position
	dir.y = 0.0
	boss.held = true
	_busy = SPRAY_WIND + 0.2
	boss.rotation.y = atan2(-dir.x, -dir.z)
	var t := cone(boss.global_position, dir, SPRAY_HALF, SPRAY_REACH, SPRAY_WIND, Telegraph.ACID)
	t.fired.connect(_spray_lands)
	emote("The Brood Matron rears back, her throat sacs swelling...")


func _spray_lands(t: Telegraph) -> void:
	boss.held = false
	boss.play_clip("Attack")
	CombatFX.sparks(dungeon, t.global_position + (-t.global_basis.z) * 5.0 + Vector3.UP, 40, Telegraph.ACID, 7.0, 0.7)
	for p in hit(t, 1.8, "acid", "Acid Spray"):
		mark("acid_spray_hit")
		var ab = p.get("abilities")
		if ab is AbilitySystem:
			(ab as AbilitySystem).apply_debuff_dot("Matron's Acid", "poison", boss.attack_damage * 0.2, 1.0, 6.0)


# ------------------------------------------------------------------ brood tunnel

func _brood_tunnel() -> void:
	mark("brood_tunnel")
	var party := in_arena()
	var where := random_spot(arena_radius - 3.0)
	if not party.is_empty():
		var p: Node3D = party[randi() % party.size()]
		var a := randf() * TAU
		where = snap(p.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 2.5))
	emote("The Brood Matron burrows into the floor of the cavern!", "BROOD TUNNEL -- watch the ground!", 0.8 + TUNNEL_WIND)
	sink(0.8)
	_busy = 0.8 + TUNNEL_WIND + 0.4
	get_tree().create_timer(0.8, false, true).timeout.connect(func() -> void:
		if stage != Stage.FIGHTING:
			return
		var t := circle(where, TUNNEL_RADIUS, TUNNEL_WIND)
		t.fired.connect(_resurface))


func _resurface(t: Telegraph) -> void:
	if stage != Stage.FIGHTING:
		return
	var face := boss.current_target().global_position if boss.current_target() else arena_center
	surface(t.global_position - Vector3.UP * Telegraph.LIFT, face)
	mark("brood_tunnel_surface")
	for p in hit(t, 1.6, "physical", "Brood Tunnel"):
		knock(p, t.global_position, 7.0, 4.0)
	zone(t.global_position, TUNNEL_RADIUS * 0.7, Telegraph.ACID, POOL_LIFE)
	CombatFX.sparks(dungeon, t.global_position + Vector3.UP * 0.5, 30, Telegraph.ACID, 6.0, 0.7)


## The egg sac's model: a glistening, veined egg on a bed of resin (no glb: built here).
static func egg_sac_model() -> Node3D:
	var root := Node3D.new()
	var egg := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.75
	sm.height = 1.9
	egg.mesh = sm
	egg.position.y = 0.85
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.55, 0.28)
	m.roughness = 0.25
	m.emission_enabled = true
	m.emission = Color(0.35, 0.85, 0.3) * 0.35
	m.rim_enabled = true
	m.rim = 0.6
	egg.material_override = m
	root.add_child(egg)
	var bed := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.25
	cm.height = 0.25
	bed.mesh = cm
	bed.position.y = 0.1
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.28, 0.3, 0.14)
	bm.roughness = 0.4
	bed.material_override = bm
	root.add_child(bed)
	return root
