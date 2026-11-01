class_name MawFight
extends BossEncounter
## Boss 3 of The Underdeep, the final boss: The Maw, in THE NEST. Eight stone pillars ring the floor
## (UD_Nest_Pillar_<n>, underdeep.blend): they are what keeps you alive.
##   Devouring Roar  every ROAR_EVERY s: "The Maw inhales deeply..." -- a big warning, ROAR_WIND s to get behind a
##                   pillar (shown: a green spot in each pillar's shadow). Then it roars: anyone it can see takes
##                   ROAR_HEALTH of their health. Each roar cracks every pillar that hid someone; a pillar's second roar
##                   shatters it (PILLAR_HITS) -- the safe spots run out as the fight goes on
##   Burrow & Erupt  every BURROW_EVERY s: it goes under; a circle marks where it erupts (under one of you)
##   Charge          every CHARGE_EVERY s: a line marked from it through its target, then it runs it
##   Bite            a cone in front of it, often
##   Acid pools      where it erupts and where a charge ends, a pool of acid stays for the rest of the fight
##   50%             the ceiling gives: falling rocks, each a shadow on the floor that grows until it lands
##   25%             enraged: every telegraph faster (ENRAGE_WIND; the roar's no shorter than ROAR_WIND_MIN), it swings
##                   faster, and the roars come back to back
## roars_for() / pillar_uses() size the pillars against a fight's length (tools/verify_underdeep.gd).

const ROAR_FIRST := 22.0
const ROAR_EVERY := 45.0
const ROAR_EVERY_ENRAGED := 32.0
const ROAR_PAIR_GAP := 8.0
const ROAR_WIND := 5.0
const ROAR_HEALTH := 0.7
const PILLAR_HITS := 2
const BURROW_EVERY := 30.0
const BURROW_WIND := 3.0
const BURROW_RADIUS := 6.0
const CHARGE_EVERY := 23.0
const CHARGE_WIND := 2.2
const CHARGE_WIDTH := 4.5
const CHARGE_SPEED := 26.0
const BITE_EVERY := 8.0
const BITE_WIND := 1.4
const BITE_HALF := deg_to_rad(40.0)
const BITE_REACH := 8.5
const ROCK_EVERY := 2.6
const ROCK_WIND := 2.6
const ROCK_RADIUS := 2.4
const POOL_RADIUS := 3.4
const MAX_POOLS := 9
const ENRAGE_WIND := 0.6
## The roar's warning never shrinks below this (s), enraged or not: time to cross to a pillar through the rockfall.
const ROAR_WIND_MIN := 4.2
const SHADOW := Telegraph.SHADOW

## [MeshInstance3D, resin MeshInstance3D, StaticBody3D, hits]
var pillars: Array = []
var enraged := false
var collapsing := false
var pools := 0
var _roar_cd := 0.0
var _roar_pair := false
var _burrow_cd := 0.0
var _charge_cd := 0.0
var _bite_cd := 0.0
var _rock_cd := 0.0
var _busy := 0.0
var _charging := 0.0
var _charge_end := Vector3.ZERO
var _base_interval := 0.0
var _rubble: Array[Node3D] = []


func _init() -> void:
	title = "That Which Waits in the Nest"
	phases = [0.5, 0.25]
	intro_line = "The Nest is too regular -- ridges like ribs, eggs in perfect rings. In the middle of it, something the size of a crawler opens one eye."
	aggro_line = "The Maw unfolds its jaw. The whole Nest hums."
	death_line = "The Maw crashes down across its nest and is still. In the silence, you can hear something else."


func _ready() -> void:
	super()
	_base_interval = boss.attack_interval
	for k in range(1, 33):
		var mi := dungeon.find_child("UD_Nest_Pillar_%d" % k, true, false) as MeshInstance3D
		if mi == null:
			break
		var resin := dungeon.find_child("UD_Nest_Pillar_%d_Resin_NoCol" % k, true, false) as MeshInstance3D
		var bodies := mi.find_children("*", "StaticBody3D", true, false)
		pillars.append([mi, resin, bodies[0] if not bodies.is_empty() else null, 0])


func _engaged() -> void:
	_roar_cd = ROAR_FIRST
	_roar_pair = false
	_burrow_cd = 13.0
	_charge_cd = 17.0
	_bite_cd = 5.0
	_rock_cd = 0.0
	_busy = 0.0
	_charging = 0.0
	enraged = false
	collapsing = false
	pools = 0
	boss.attack_interval = _base_interval


func _reset() -> void:
	boss.attack_interval = _base_interval
	enraged = false
	collapsing = false
	_busy = 0.0
	_charging = 0.0
	for p in pillars:                 # the Nest knits itself back together
		p[3] = 0
		(p[0] as MeshInstance3D).visible = true
		(p[0] as MeshInstance3D).material_overlay = null
		if p[1]:
			(p[1] as MeshInstance3D).visible = true
		if p[2]:
			(p[2] as StaticBody3D).collision_layer = 1
	for r in _rubble:
		if is_instance_valid(r):
			r.queue_free()
	_rubble.clear()


func wind(t: float) -> float:
	return t * (ENRAGE_WIND if enraged else 1.0)


func standing_pillars() -> Array:
	return pillars.filter(func(p: Array) -> bool: return int(p[3]) < PILLAR_HITS)


func _phase(k: int) -> void:
	match k:
		1:
			collapsing = true
			_rock_cd = 2.0
			mark("ceiling_collapse")
			emote("The Maw slams into the wall of the Nest. The ceiling groans -- rocks begin to fall!", "THE CEILING IS COLLAPSING -- watch for shadows!", 3.0)
		2:
			enraged = true
			boss.attack_interval = _base_interval * 0.75
			_roar_cd = minf(_roar_cd, 6.0)
			_roar_pair = false
			mark("enrage")
			emote("The Maw shrieks and thrashes -- it's frenzied!", "THE MAW IS ENRAGED!", 3.0)


func _fight(delta: float) -> void:
	if collapsing:
		_rock_cd -= delta
		if _rock_cd <= 0.0:
			_rock_cd = ROCK_EVERY * (0.7 if enraged else 1.0)
			_falling_rocks()
	if _charging > 0.0:
		_tick_charge(delta)
		return
	if _busy > 0.0:
		_busy -= delta
		boss.steer_to(boss.global_position, 0.0)
		return
	_roar_cd -= delta
	_burrow_cd -= delta
	_charge_cd -= delta
	_bite_cd -= delta
	var target := boss.current_target()
	if _roar_cd <= 0.0:
		if enraged and not _roar_pair:          # enraged: roars come in pairs, ROAR_PAIR_GAP apart
			_roar_pair = true
			_roar_cd = ROAR_PAIR_GAP
		else:
			_roar_pair = false
			_roar_cd = ROAR_EVERY_ENRAGED if enraged else ROAR_EVERY
		_devouring_roar()
	elif _burrow_cd <= 0.0 and _roar_cd > wind(BURROW_WIND) + 3.0:
		_burrow_cd = BURROW_EVERY
		_burrow()
	elif _charge_cd <= 0.0 and target and _roar_cd > wind(CHARGE_WIND) + 3.0:
		_charge_cd = CHARGE_EVERY
		_charge(target)
	elif _bite_cd <= 0.0 and target and _in_front(target, BITE_REACH + 1.0):
		_bite_cd = BITE_EVERY
		_bite(target)


func _in_front(t: Node3D, reach: float) -> bool:
	var d := t.global_position - boss.global_position
	d.y = 0.0
	return d.length() <= reach and (-boss.global_basis.z).angle_to(d) < BITE_HALF * 1.2


# ------------------------------------------------------------------ Devouring Roar

func _devouring_roar() -> void:
	mark("devouring_roar")
	var w := maxf(wind(ROAR_WIND), ROAR_WIND_MIN)
	boss.held = true
	_busy = w + 0.6
	emote("The Maw inhales deeply...", "DEVOURING ROAR -- get behind a pillar!", w)
	own(Telegraph.circle(dungeon, arena_center, arena_radius + 1.0, w, Color(1.0, 0.1, 0.05, 0.45))).fired.connect(_roar)
	for p in standing_pillars():                     # the safe spots: in each standing pillar's shadow
		var c: Vector3 = (p[0] as MeshInstance3D).global_transform * (p[0] as MeshInstance3D).get_aabb().get_center()
		var away := c - boss.global_position
		away.y = 0.0
		var spot := Vector3(c.x, arena_center.y, c.z) + away.normalized() * 3.0
		var s := own(Telegraph.circle(dungeon, spot, 1.4, 0.0, Telegraph.SAFE)) as Telegraph
		s.life = w
		s.set_meta(&"shared", true)                  # the party hides together: one pillar cracks a roar, not five


func _roar(_t: Telegraph) -> void:
	boss.held = false
	boss.play_clip("Attack", 0.8)
	CombatFX.shockwave(dungeon, boss.global_position, arena_radius + 2.0, Color(1.0, 0.35, 0.2))
	var space := boss.get_world_3d().direct_space_state
	var mouth := boss.aim_point() + Vector3.UP * 0.8
	var used := {}
	for p in Party.alive(get_tree()):
		var to: Vector3 = p.call("aim_point") if p.has_method("aim_point") else p.global_position + Vector3.UP
		var q := PhysicsRayQueryParameters3D.create(mouth, to, 1, [boss.get_rid()])
		var h := space.intersect_ray(q)
		if not h.is_empty():
			mark("roar_blocked")
			var k := pillar_of(h.collider)
			if k >= 0:
				used[k] = true
			continue
		mark("roar_hit")
		p.take_damage(float(p.get("max_health")) * ROAR_HEALTH, "Devouring Roar", boss, "sonic")
		knock(p, boss.global_position, 8.0, 3.0)
	for k in used:
		_crack(int(k))


## Which pillar (index) `collider` belongs to, -1 if none.
func pillar_of(collider: Object) -> int:
	for k in pillars.size():
		if pillars[k][2] == collider:
			return k
	return -1


func _crack(k: int) -> void:
	var p: Array = pillars[k]
	p[3] = int(p[3]) + 1
	var mi := p[0] as MeshInstance3D
	var c := mi.global_transform * mi.get_aabb().get_center()
	if int(p[3]) < PILLAR_HITS:
		mark("pillar_cracked")
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.05, 0.03, 0.45)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_overlay = m
		CombatFX.sparks(dungeon, c, 26, Color(0.55, 0.5, 0.42), 5.0, 0.7)
		Chat.instance().combat("A pillar cracks under the roar.")
		return
	mark("pillar_shattered")
	mi.visible = false
	if p[1]:
		(p[1] as MeshInstance3D).visible = false
	if p[2]:
		(p[2] as StaticBody3D).collision_layer = 0
	var floor_c := Vector3(c.x, arena_center.y, c.z)
	CombatFX.smoke(dungeon, floor_c + Vector3.UP * 1.5, 22, 3.0)
	CombatFX.sparks(dungeon, floor_c + Vector3.UP * 2.0, 50, Color(0.55, 0.5, 0.42), 7.0, 1.0)
	_rubble.append(_rubble_pile(floor_c, 2.2, 7))
	emote("A pillar shatters and comes down across the Nest!")


func _rubble_pile(at: Vector3, spread: float, n: int) -> Node3D:
	var pile := Node3D.new()
	pile.name = "Rubble"
	dungeon.add_child(pile)
	pile.global_position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.27, 0.24)
	mat.roughness = 0.95
	for i in n:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.5, 1.2), randf_range(0.3, 0.8), randf_range(0.5, 1.1))
		mi.mesh = bm
		mi.material_override = mat
		mi.position = Vector3(randf_range(-spread, spread), bm.size.y * 0.4, randf_range(-spread, spread))
		mi.rotation = Vector3(randf() * 0.6, randf() * TAU, randf() * 0.6)
		pile.add_child(mi)
	return pile


# ------------------------------------------------------------------ Burrow & Erupt

func _burrow() -> void:
	mark("burrow")
	var party := in_arena()
	if party.is_empty():
		return
	var p: Node3D = party[randi() % party.size()]
	var where := snap(p.global_position)
	emote("The Maw dives into the floor of the Nest!", "BURROW -- move out of the circle!", 0.7 + wind(BURROW_WIND))
	sink(0.7)
	_busy = 0.7 + wind(BURROW_WIND) + 0.5
	get_tree().create_timer(0.7, false, true).timeout.connect(func() -> void:
		if stage != Stage.FIGHTING:
			return
		circle(where, BURROW_RADIUS, wind(BURROW_WIND)).fired.connect(_erupt))


func _erupt(t: Telegraph) -> void:
	if stage != Stage.FIGHTING:
		return
	mark("erupt")
	var face := boss.current_target().global_position if boss.current_target() else arena_center
	surface(t.global_position - Vector3.UP * Telegraph.LIFT, face)
	for p in hit(t, 1.5, "physical", "Erupt"):
		knock(p, t.global_position, 5.0, 6.0)
	_pool(t.global_position)


func _pool(at: Vector3) -> void:
	if pools >= MAX_POOLS:
		return
	pools += 1
	mark("acid_pool")
	zone(at, POOL_RADIUS, Telegraph.ACID)


# ------------------------------------------------------------------ Charge

func _charge(target: Node3D) -> void:
	mark("charge")
	var from := boss.global_position
	var d := target.global_position - from
	d.y = 0.0
	if d.length() < 1.0:
		d = -boss.global_basis.z
	var end := snap(from + d.normalized() * minf(d.length() + 6.0, arena_radius * 1.6))
	_charge_end = end
	boss.held = true
	boss.rotation.y = atan2(-d.x, -d.z)
	_busy = wind(CHARGE_WIND) + 0.1
	emote("The Maw lowers its head and digs in its claws...", "CHARGE -- get off the line!", wind(CHARGE_WIND))
	line(from, end, CHARGE_WIDTH, wind(CHARGE_WIND)).fired.connect(_charge_go)


func _charge_go(t: Telegraph) -> void:
	if stage != Stage.FIGHTING:
		return
	mark("charge_run")
	for p in hit(t, 1.4, "physical", "Charge"):
		knock(p, boss.global_position, 9.0, 3.0)
	_busy = 0.0
	_charging = 0.6


func _tick_charge(delta: float) -> void:
	_charging -= delta
	var to := _charge_end - boss.global_position
	to.y = 0.0
	if to.length() < 0.8 or _charging <= 0.0:
		_charging = 0.0
		boss.held = false
		_pool(_charge_end)
		return
	# along the telegraphed line itself (it was snapped onto the floor): nothing on the way -- an egg, a ridge -- stops it
	var step := minf(CHARGE_SPEED * delta, to.length())
	boss.global_position += to.normalized() * step
	boss.velocity = Vector3.ZERO


# ------------------------------------------------------------------ Bite

func _bite(target: Node3D) -> void:
	mark("bite")
	var d := target.global_position - boss.global_position
	d.y = 0.0
	boss.held = true
	_busy = wind(BITE_WIND) + 0.15
	cone(boss.global_position, d, BITE_HALF, BITE_REACH, wind(BITE_WIND)).fired.connect(_bite_lands)


func _bite_lands(t: Telegraph) -> void:
	boss.held = false
	boss.play_clip("Attack", 1.4)
	for p in hit(t, 1.9, "physical", "Bite"):
		mark("bite_hit")


# ------------------------------------------------------------------ the ceiling comes down

func _falling_rocks() -> void:
	var spots: Array[Vector3] = [random_spot(arena_radius - 2.0)]
	var party := in_arena()
	if not party.is_empty():
		var p: Node3D = party[randi() % party.size()]
		var a := randf() * TAU
		spots.append(snap(p.global_position + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.0, 3.5)))
	for at in spots:
		mark("falling_rock")
		circle(at, ROCK_RADIUS, wind(ROCK_WIND), SHADOW).fired.connect(_rock_lands)


func _rock_lands(t: Telegraph) -> void:
	var rock := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = ROCK_RADIUS * 0.55
	sm.height = ROCK_RADIUS * 0.9
	sm.radial_segments = 8
	sm.rings = 4
	rock.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.28, 0.24)
	rock.material_override = mat
	dungeon.add_child(rock)
	own(rock)
	rock.global_position = t.global_position + Vector3.UP * 12.0
	var tw := rock.create_tween()
	tw.tween_property(rock, "global_position:y", t.global_position.y + sm.height * 0.3, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: CombatFX.smoke(dungeon, t.global_position + Vector3.UP * 0.5, 8, 1.4))
	for p in hit(t, 1.0, "physical", "Falling Rock"):
		mark("rock_hit")


# ------------------------------------------------------------------ sizing the pillars

## How many roars a fight of `seconds` sees, the last `enraged_seconds` of it enraged (back-to-back pairs).
static func roars_for(seconds: float, enraged_seconds: float) -> int:
	var n := 0
	var t := ROAR_FIRST
	var calm := seconds - enraged_seconds
	while t < calm:
		n += 1
		t += ROAR_EVERY
	t = maxf(t - ROAR_EVERY, calm) + 6.0 if n > 0 else calm + 6.0
	while t < seconds:
		n += 2
		t += ROAR_EVERY_ENRAGED + ROAR_PAIR_GAP
	return n


## Roars the pillars can stop: every pillar hides a party PILLAR_HITS times.
func pillar_uses() -> int:
	return pillars.size() * PILLAR_HITS
