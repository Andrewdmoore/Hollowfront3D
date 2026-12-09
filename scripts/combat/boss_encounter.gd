class_name BossEncounter
extends Node3D
## A dungeon boss fight (The Underdeep: WardenK7Fight, BroodMatronFight, MawFight), one per arena. It spawns the boss
## (an EnemyDrone of boss_type: its own melee AI fights between abilities), then runs the fight:
##   intro     the first time the party walks into the arena: the title card (BossBar.intro) and an emote
##   pull      the boss only notices someone inside the room itself (inside(): the room side of its doors -- never from
##             the doorway or the corridor); a hit from anywhere pulls it
##   engage    the fight starts (the boss bar: name, title, health, phase markers; the subclass's abilities, _fight per
##             physics tick); the doors seal (ArenaSeal) as soon as every living party member near the arena is inside
##             and nobody is in a doorway, with the boss inside too -- so a door never shuts on anyone or between the
##             party and its fight (a pull from the corridor keeps them open until the puller and the boss are in). Once sealed, anyone outside (a leap, a
##             respawn) is out of the fight: the boss drops them
##   abilities each one telegraphed on the floor (Telegraph: the decal fills to the moment it lands) and the big ones
##             announced -- an emote in chat (Chat.boss) and a raid warning with a timer (BossBar.warn); while one
##             needs the boss (a sweep, a burrow) it's `held`: its own AI stands aside
##   phases    health fractions (`phases`) where the fight changes (_phase(k)): markers on the boss bar
##   wipe      nobody of the party left fighting it (fighters(): inside, or -- before the doors seal -- on its threat
##             table), or the boss evading: everything it made goes (telegraphs, zones, adds), the seals open, the boss
##             resets to full (_reset), the intro can't play again
##   defeated  the boss dead: seals open, the bar goes, its corpse holds its themed loot (DungeonLoot)
## counts[ability] counts what fired, for the checks (tools/verify_underdeep.gd).

signal engaged
signal defeated
signal wiped

## How far past a door's plane counts as through it (the wall's half-thickness and a body).
const DOOR_CLEAR := 0.8
## Party members this far beyond the arena's edge are still on their way in: the doors wait for them.
const ARRIVE_RANGE := 30.0

enum Stage { WAITING, FIGHTING, DEFEATED }

var dungeon: Node3D            # the Underdeep instance (spawn_add puts adds on its navigation map)
var boss_type := ""
var level := 13
var title := ""
var intro_line := ""
var aggro_line := ""
var death_line := ""
var phases: Array = []
var arena_center := Vector3.ZERO
var arena_radius := 12.0
var seals: Array[ArenaSeal] = []
var health_mult := 1.0
var damage_mult := 1.0
var boss: EnemyDrone
var stage := Stage.WAITING
var fight_time := 0.0
var counts := {}
var intro_done := false
var _phase_index := 0
## The doors are shut for this fight (they shut once the party is in: _try_seal()).
var sealed := false
## Door changes this encounter made (tests: no flicker).
var seal_changes := 0
var _owned: Array[Node] = []        # telegraphs, zones, adds: cleared on a wipe or a kill
var _zones: Array[Telegraph] = []    # standing hazards that hurt while you stand in them (acid pools)
var _zone_tick := 0.0


## The party's size changed (Underdeep): the boss takes the new scaling now unless it's fighting -- never mid-fight;
## then on its next tick out of the fight (a wipe, the doors open). Its adds keep what they were made with.
func rescale(s: Vector2) -> bool:
	if stage == Stage.FIGHTING or boss == null or not is_instance_valid(boss) or boss.is_dead():
		return false
	health_mult = s.x
	damage_mult = s.y
	boss.rescale_party(s)
	return true


## Call before adding to the tree.
func setup(dungeon_node: Node3D, type: String, boss_level: int, center: Vector3, radius: float, seal_list: Array[ArenaSeal], hp_mult: float, dmg_mult: float) -> void:
	dungeon = dungeon_node
	boss_type = type
	level = boss_level
	arena_center = center
	arena_radius = radius
	seals = seal_list
	health_mult = hp_mult
	damage_mult = dmg_mult


func _ready() -> void:
	add_to_group(&"boss_encounter")
	_spawn_boss()


func _spawn_boss() -> void:
	boss = EnemySpawnPoint.create_enemy(boss_type)
	boss.name = "Boss_" + boss_type
	boss.level = level
	boss.position = _spawn_point()
	boss.nav_map_rid = dungeon.call("nav_map") if dungeon.has_method("nav_map") else RID()
	dungeon.add_child(boss)
	boss.global_position = _spawn_point()
	boss.spawn_position = boss.global_position
	boss.rotation.y = _spawn_yaw()
	boss.rescale_party(Vector2(health_mult, damage_mult))
	boss.leash_range = arena_radius + 30.0
	boss.no_stuck_evade = true
	boss.aggro_gate = func(n: Node3D) -> bool: return inside(n.global_position)
	boss.wander_radius = 0.5
	boss.loot_roll = DungeonLoot.boss_roll.bind(boss_type, level)
	boss.died.connect(_on_boss_died)


## Where the boss waits (the arena's centre unless a fight says otherwise).
func _spawn_point() -> Vector3:
	return arena_center


func _spawn_yaw() -> float:
	return 0.0


func display_name() -> String:
	return String(EnemyTypes.get_enemy_data(boss_type).get("display_name", boss_type))


func _physics_process(delta: float) -> void:
	if stage == Stage.DEFEATED or boss == null or not is_instance_valid(boss):
		return
	var party := in_arena()
	if not intro_done and not party.is_empty():
		intro_done = true
		BossBar.instance(get_tree()).intro(display_name(), title)
		if intro_line != "":
			emote(intro_line)
	match stage:
		Stage.WAITING:
			if boss.state == EnemyDrone.State.AGGRO:
				_engage()
		Stage.FIGHTING:
			if sealed:
				_drop_leavers()
			if fighters().is_empty() or boss.state == EnemyDrone.State.RETURNING or boss.state == EnemyDrone.State.IDLE:
				_wipe()
				return
			if not sealed:
				_try_seal()
			fight_time += delta
			BossBar.instance(get_tree()).set_health(boss.get_health_fraction())
			while _phase_index < phases.size() and boss.get_health_fraction() <= float(phases[_phase_index]):
				_phase_index += 1
				_phase(_phase_index)
			_tick_zones(delta)
			_fight(delta)


## The party members standing in the arena (inside the room: not in a doorway, not beyond one).
func in_arena() -> Array[Node3D]:
	return Party.alive(get_tree()).filter(func(n: Node3D) -> bool: return inside(n.global_position))


## Who is in the fight: alive party members inside the room -- and, until the doors seal, anyone the boss is after
## (a pull from the doorway or the corridor).
func fighters() -> Array[Node3D]:
	return Party.alive(get_tree()).filter(func(n: Node3D) -> bool:
		return inside(n.global_position) or (not sealed and is_instance_valid(boss) and boss.has_threat_on(n)))


## Is `p` in the room itself: in the arena's area (covers()) and on the room side of every door, clear of it.
func inside(p: Vector3) -> bool:
	if not covers(p):
		return false
	for s in seals:
		if s == null or not is_instance_valid(s):
			continue
		var room := signf(s.to_local(arena_center).z)
		if s.to_local(p).z * room < DOOR_CLEAR:
			return false
	return true


## Is `p` in one of the arena's doorways (where a door shutting would land on it)?
func in_doorway(p: Vector3) -> bool:
	for s in seals:
		if s and is_instance_valid(s) and s.in_doorway(p, DOOR_CLEAR):
			return true
	return false


## Shuts the doors if it's safe: the boss in its room (it may have chased a puller out), every living party member near
## the arena inside, nobody in a doorway.
func _try_seal() -> void:
	if not inside(boss.global_position):
		return
	for m in Party.alive(get_tree()):
		if in_doorway(m.global_position):
			return
		if m.global_position.distance_to(arena_center) <= arena_radius + ARRIVE_RANGE and not inside(m.global_position):
			return
	sealed = true
	for s in seals:
		if not s.closed:
			s.close()
			seal_changes += 1


## Sealed in: anyone outside the room has left the fight (the boss forgets them; with nobody left, that's a wipe).
func _drop_leavers() -> void:
	for m in Party.members(get_tree()):
		if is_instance_valid(boss) and boss.has_threat_on(m) and not inside(m.global_position):
			boss.drop_aggro_on(m)


func _open_seals() -> void:
	sealed = false
	for s in seals:
		if s.closed:
			s.open()
			seal_changes += 1


## Is `p` in the arena (the fight's room, its doorway included)? A circle round the centre; a square room overrides it
## (K-7's hall: its corners are further out than any circle that stays inside it).
func covers(p: Vector3) -> bool:
	return Vector2(p.x - arena_center.x, p.z - arena_center.z).length() <= arena_radius + 3.0 and absf(p.y - arena_center.y) < 6.0


func _engage() -> void:
	stage = Stage.FIGHTING
	fight_time = 0.0
	_phase_index = 0
	sealed = false
	BossBar.instance(get_tree()).show_boss(display_name(), title, phases)
	if aggro_line != "":
		emote(aggro_line)
	for p in Party.alive(get_tree()):               # everyone in (or right by) the room is in it
		if inside(p.global_position) or p.global_position.distance_to(arena_center) <= arena_radius + 4.0:
			boss.add_threat(p, 0.5)
	_try_seal()
	_engaged()
	engaged.emit()


func _wipe() -> void:
	stage = Stage.WAITING
	_clear()
	_open_seals()
	BossBar.instance(get_tree()).hide_boss()
	if is_instance_valid(boss) and not boss.is_dead():
		boss.held = false
		boss.immune = false
		boss.collision_layer = EnemyDrone.ENEMY_LAYER
		boss.model().visible = true
		boss.model().position.y = 0.0
		boss.set_plate_visible(true)
		if boss.state == EnemyDrone.State.AGGRO:
			boss.call("_enter_returning")
	_reset()
	wiped.emit()


func _on_boss_died(_b: EnemyDrone) -> void:
	stage = Stage.DEFEATED
	_clear()
	_open_seals()
	BossBar.instance(get_tree()).hide_boss()
	if death_line != "":
		emote(death_line)
	_defeated()
	defeated.emit()


## Everything the fight made goes: telegraphs, zones, adds.
func _clear() -> void:
	for n in _owned:
		if is_instance_valid(n):
			if n is EnemyDrone and not (n as EnemyDrone).is_dead():
				(n as EnemyDrone).remove_from_group(&"enemies")
			n.queue_free()
	_owned.clear()
	_zones.clear()


# ------------------------------------------------------------------ for the fights

## Per physics tick while fighting.
func _fight(_delta: float) -> void:
	pass


## The boss has crossed phases[k - 1].
func _phase(_k: int) -> void:
	pass


func _engaged() -> void:
	pass


func _reset() -> void:
	pass


func _defeated() -> void:
	pass


## Adds the party should kill before the boss (repair drones, hatching egg sacs): AI companions switch to them.
func priority_targets() -> Array[EnemyDrone]:
	return []


## The encounter (not yet beaten) whose room holds `p` (null if none).
static func room_at(tree: SceneTree, p: Vector3) -> BossEncounter:
	for e in tree.get_nodes_in_group(&"boss_encounter"):
		var f := e as BossEncounter
		if f.stage != Stage.DEFEATED and f.inside(p):
			return f
	return null


## The encounter whose arena holds `p` and whose fight is on (null if none).
static func fighting_at(tree: SceneTree, p: Vector3) -> BossEncounter:
	for e in tree.get_nodes_in_group(&"boss_encounter"):
		var f := e as BossEncounter
		if f.stage == Stage.FIGHTING and (f.covers(p) or f.in_doorway(p)):
			return f
	return null


## An emote in chat ("The Maw inhales deeply..."); with `warning`, the raid warning too, its timer `seconds`.
func emote(text: String, warning := "", seconds := 0.0) -> void:
	Chat.instance().boss(text)
	if text in [intro_line, aggro_line, death_line]:          # (the narrator reads these out: VoiceOver)
		VoiceOver.instance().say(VoiceCast.NARRATOR, text)
	if warning != "":
		BossBar.instance(get_tree()).warn(warning, seconds)


## Counts an ability firing (the checks read counts).
func mark(ability: String) -> void:
	counts[ability] = int(counts.get(ability, 0)) + 1


## Keeps `n` (a telegraph, a zone, an add) to be cleared with the fight.
func own(n: Node) -> Node:
	_owned.append(n)
	return n


## A telegraph on the arena floor (Telegraph puts it on the floor under `at`), owned by the fight.
func circle(at: Vector3, r: float, wind_up: float, c := Telegraph.DANGER) -> Telegraph:
	return own(Telegraph.circle(dungeon, at, r, wind_up, c)) as Telegraph


func cone(tip: Vector3, dir: Vector3, half: float, reach: float, wind_up: float, c := Telegraph.DANGER) -> Telegraph:
	return own(Telegraph.cone(dungeon, tip, dir, half, reach, wind_up, c)) as Telegraph


func line(from: Vector3, to: Vector3, w: float, wind_up: float, c := Telegraph.DANGER) -> Telegraph:
	return own(Telegraph.line(dungeon, from, to, w, wind_up, c)) as Telegraph


## A standing hazard: `per_second` x the boss's damage while you stand in it, until the fight ends (or `life` s).
func zone(at: Vector3, r: float, c := Telegraph.ACID, life := -1.0) -> Telegraph:
	var t := own(Telegraph.circle(dungeon, at, r, 0.0, c)) as Telegraph
	t.life = life
	_zones.append(t)
	return t


## The standing hazards on the floor now (acid pools): where nobody should choose to stand (AI companions).
func standing_zones() -> Array[Telegraph]:
	var out: Array[Telegraph] = []
	for z in _zones:
		if is_instance_valid(z) and not z.is_queued_for_deletion():
			out.append(z)
	return out


func _tick_zones(delta: float) -> void:
	_zone_tick -= delta
	if _zone_tick > 0.0:
		return
	_zone_tick = 1.0
	var live: Array[Telegraph] = []
	for z in _zones:                                     # (an expired pool is freed: no typed lambda over this list)
		if is_instance_valid(z) and not z.is_queued_for_deletion():
			live.append(z)
	_zones = live
	for p in Party.alive(get_tree()):
		for z in _zones:
			if z.contains(p.global_position):
				p.take_damage(zone_damage(), "Acid", boss, "acid")
				break


func zone_damage() -> float:
	return boss.attack_damage * 0.45


## Who is inside `t` now (alive party members).
func caught(t: Telegraph) -> Array[Node3D]:
	return Party.alive(get_tree()).filter(func(p: Node3D) -> bool: return t.contains(p.global_position))


## Hits everyone inside `t` for `mult` x the boss's damage; returns who was hit.
func hit(t: Telegraph, mult: float, damage_type := "physical", what := "") -> Array[Node3D]:
	var who := caught(t)
	for p in who:
		p.take_damage(boss.attack_damage * mult, what if what != "" else boss.enemy_name, boss, damage_type)
	return who


## An add on the dungeon's navigation map, scaled for the party, owned by the fight, already after the party.
func spawn_add(type: String, at: Vector3, add_level := -1) -> EnemyDrone:
	var e := EnemySpawnPoint.create_enemy(type)
	e.name = "%s_Add_%d" % [type, _owned.size()]
	e.level = add_level if add_level > 0 else level - 1
	e.nav_map_rid = boss.nav_map_rid
	dungeon.add_child(e)
	e.global_position = at
	e.spawn_position = at
	e.rescale_party(Vector2(health_mult, damage_mult))
	e.leash_range = arena_radius + 30.0
	own(e)
	var party := Party.alive(get_tree())
	if not party.is_empty():
		e.add_threat(party[0], 1.0)
		e.notice(party[0])
	return e


## A random spot on the arena floor (on the dungeon's navmesh), `within` of the centre.
func random_spot(within: float) -> Vector3:
	var a := randf() * TAU
	var p := arena_center + Vector3(cos(a), 0.0, sin(a)) * sqrt(randf()) * within
	return snap(p)


## `p` on the navmesh (the floor the boss can stand on).
func snap(p: Vector3) -> Vector3:
	var map: RID = boss.nav_map_rid
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0:
		var q := NavigationServer3D.map_get_closest_point(map, p)
		if q != Vector3.ZERO:
			return q
	return Vector3(p.x, arena_center.y, p.z)


## Sinks the boss under the floor (a burrow): held, immune, untargetable, unseen.
func sink(seconds := 0.6) -> void:
	boss.held = true
	boss.immune = true
	boss.collision_layer = 0
	boss.set_plate_visible(false)
	if Targeting.instance().current_target == boss:
		Targeting.instance().clear_target()
	var m := boss.model()
	var tw := m.create_tween()
	tw.tween_property(m, "position:y", -boss.body_height * 2.2, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: m.visible = false)
	CombatFX.smoke(dungeon, boss.global_position + Vector3.UP * 0.3, 14, 1.6)


## Brings it up at `at` (facing `face`), back in the fight.
func surface(at: Vector3, face: Vector3) -> void:
	boss.global_position = at
	boss.velocity = Vector3.ZERO
	var flat := face - at
	flat.y = 0.0
	if flat.length() > 0.1:
		boss.rotation.y = atan2(-flat.x, -flat.z)
	var m := boss.model()
	m.visible = true
	m.position.y = -boss.body_height * 2.2
	m.create_tween().tween_property(m, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	boss.immune = false
	boss.collision_layer = EnemyDrone.ENEMY_LAYER
	boss.set_plate_visible(true)
	boss.held = false
	CombatFX.sparks(dungeon, at + Vector3.UP * 0.6, 40, Color(0.5, 0.42, 0.3), 6.0, 0.8)
	CombatFX.shockwave(dungeon, at, 5.0, Color(0.7, 0.6, 0.4))


## A shove away from `from` (and up), for a knockback.
static func knock(p: Node3D, from: Vector3, strength: float, up := 3.5) -> void:
	if not "velocity" in p:
		return
	var d := p.global_position - from
	d.y = 0.0
	d = d.normalized() if d.length() > 0.01 else Vector3.FORWARD
	p.velocity = d * strength + Vector3.UP * up
