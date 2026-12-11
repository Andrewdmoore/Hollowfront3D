class_name CompanionBrain
extends RefCounted
## What an AI companion (Companion) does, by role. Every frame, first: never stand in a telegraph (Telegraph: a boss's
## or an elite's blow that hasn't landed; standing acid pools; a Torchman's grenade ring) -- when there are marked safe
## spots (The Maw's roar: behind the standing pillars; K-7's purge: the green grates) it runs to the nearest, else to
## the nearest clear floor; and it jumps K-7's sweep beam as it comes round. Then, every THINK seconds:
##   follow   out of a fight: a slot behind its leader (the player), catching up when far behind -- never into a boss's
##            room the leader hasn't entered (it would pull the boss)
##   tank     takes whatever hits someone else (Taunt when it's ready, else its strongest blows), stands on the far side
##            of the boss from the rest of the party so the boss turns away from them, its rotation and defensive
##            cooldowns (verify_specs' rotations)
##   healer   cleanses poison and disease (Purge), heals the lowest member (a fast heal when it's urgent, a heal over
##            time first, a shield on the tank, a group heal when three are hurt), keeps to the side 16-20 m off the
##            boss, out of the fight's way; spare energy goes into damage
##   dps      the party's focus (CompanionParty.focus(): /party focus, else your target, else the boss), switching to a
##            boss's priority adds (repair drones, hatching egg sacs), interrupting any cast it can reach; ranged ones
##            stand behind the boss 14-20 m off, melee ones at its back; they hold off near the tank's threat
## counts[] counts what it did (tests): casts by ability, "interrupt", "taunt", "cleanse", "dodge", "jump", "safe_spot".

const THINK := 0.2
## verify_specs' rotations: [single-target priority, cooldowns].
const ROTATIONS := {
	"vanguard": [["Taunt", "Plasma Bash", "Crush", "Magnetic Grasp"], ["Shield Wall", "Shockwave", "Bulwark", "Second Wind"]],
	"starblade": [["Execute", "Blade Rush", "Plasma Bash", "Crush"], ["Whirlblade", "Bladestorm", "Shockwave"]],
	"marksman": [["Killshot", "Aimed Shot", "Piercing Shot", "Rail Shot", "Hotshot"], ["Frag Grenade", "Target Acquired"]],
	"suppressor": [["Cryo Round", "Rimeshot", "Hotshot", "Rail Shot"], ["Flash Freeze", "EMP Burst", "Target Acquired"]],
	"biosmith": [["Pulse"], []],
	"plaguebringer": [["Blight", "Wasting", "Parasite", "Pulse"], ["Outbreak"]],
}
## Ability types a fighter never uses on its own (they need a person's judgement or aren't for fights).
const SKIP_TYPES := ["escape", "movement", "create_item", "revive", "trap"]
const RANGED_BAND := Vector2(12.0, 20.0)
const HEALER_BAND := 17.0
const MELEE_GAP := 1.2
## Follow slots behind the leader: [angle off straight behind (radians), distance].
const FOLLOW := {"tank": [0.0, 2.5], "healer": [0.7, 3.5], "dps0": [-0.7, 3.5], "dps1": [1.4, 4.5], "dps2": [-1.4, 4.5]}
## A tank keeps a boss within this fraction of its arena's radius of the middle (the Nest's pillars, K-7's walls).
const TANK_ROOM := 0.45
## A damage dealer holds off at this share of the tank's threat on its target.
const THREAT_CAP := 0.9
const HEAL_AT := 0.9
const URGENT := 0.5
const SHIELD_KINDS := ["poison", "disease"]
## How much further (m) it'll run to a shared safe spot someone's already making for than to its nearest.
const SHARE_PULL := 8.0

var me: Companion
var counts := {}
var _think := 0.0
var _anchor := Vector3.INF
var _slot := "dps0"


func _init(c: Companion) -> void:
	me = c


func set_slot(s: String) -> void:
	_slot = s


func mark(what: String) -> void:
	counts[what] = int(counts.get(what, 0)) + 1


func tick(delta: float) -> void:
	var tree := me.get_tree()
	_jump_sweep(tree)
	me.pinned = false
	var esc := _escape(tree)
	if esc != Vector3.INF:
		if esc.distance_to(me.global_position) <= 0.6:
			me.stop()
			me.pinned = true                       # on cover: stay put (it can still shoot from here)
		else:
			me.move_to(esc, 1.15)
			return
	_think -= delta
	if _think > 0.0:
		return
	_think = THINK
	var fighting := CompanionParty.engaged(tree)
	var focus := CompanionParty.focus(tree)
	if fighting.is_empty() and focus == null:
		me.target = null
		if me.role == "healer" and _heal(tree, false):
			return
		_follow()
		return
	match me.role:
		"tank":
			_tank(tree, fighting, focus)
		"healer":
			_healer(tree, focus)
		_:
			_dps(tree, fighting, focus)


# ------------------------------------------------------------------ danger

## Telegraphs that will hurt (not the marked safe spots, not a harmless timer), and grenades on their way.
static func dangers(tree: SceneTree) -> Array:
	var out: Array = []
	for t in tree.get_nodes_in_group(&"telegraph"):
		var tg := t as Telegraph
		if tg and not tg.done and not tg.harmless and tg.color != Telegraph.SAFE and not tg.is_queued_for_deletion():
			out.append(tg)
	for g in tree.get_nodes_in_group(&"enemy_aoe"):
		out.append(g)
	return out


static func _covers(d: Variant, p: Vector3) -> bool:
	if d is Telegraph:
		return (d as Telegraph).contains(p)
	return d.has_method("covers") and d.covers(p)


## How many of `list` reach `p`, counting a body's width round it.
static func _hits(list: Array, p: Vector3) -> int:
	var n := 0
	for d in list:
		if is_instance_valid(d) and (_covers(d, p) or _covers(d, p + Vector3(0.55, 0, 0)) or _covers(d, p - Vector3(0.55, 0, 0))
				or _covers(d, p + Vector3(0, 0, 0.55)) or _covers(d, p - Vector3(0, 0, 0.55))):
			n += 1
	return n


## Where to run to now (INF: it's standing somewhere safe).
func _escape(tree: SceneTree) -> Vector3:
	var list := dangers(tree)
	if list.is_empty():
		return Vector3.INF
	var p := me.global_position
	var here := _hits(list, p)
	if here == 0:
		return Vector3.INF
	# marked safe spots first: the one fewest blows reach (a roar reaches them all: the pillar's shadow is the point);
	# a shared one (The Maw's pillars: every one that hides someone cracks) where someone's already going, if it's near
	var best := Vector3.INF
	var best_key := INF
	var best_t: Telegraph = null
	var f := BossEncounter.fighting_at(tree, p)
	for t in tree.get_nodes_in_group(&"telegraph"):
		var s := t as Telegraph
		if s == null or s.color != Telegraph.SAFE or s.is_queued_for_deletion() or absf(s.global_position.y - p.y) > 4.0:
			continue
		var shared := s.has_meta(&"shared")
		var key := _hits(list, s.global_position) * 1000.0 + s.global_position.distance_to(p)
		if f and is_instance_valid(f.boss) and not _shielded(f.boss, s.global_position):
			key += 500.0                         # the boss can see it: something's moved, it's no cover now
		if shared and int(s.get_meta(&"claimed", 0)) not in [0, me.get_instance_id()]:
			key -= SHARE_PULL
		if key < best_key:
			best_key = key
			best = s.global_position
			best_t = s
	if best != Vector3.INF and _hits(list, best) <= here:     # (a roar reaches the spot too: the pillar shields it)
		if best_t.has_meta(&"shared") and int(best_t.get_meta(&"claimed", 0)) == 0:
			best_t.set_meta(&"claimed", me.get_instance_id())
		if best.distance_to(p) > 0.6 and not me.moving():
			mark("safe_spot")
		return best
	# else the nearest clear floor (ties: nearest where it wants to be)
	for r in [2.0, 3.5, 5.0, 7.0, 9.5, 12.5]:
		var found := Vector3.INF
		var found_d := INF
		for k in 16:
			var a := TAU * k / 16.0
			var c := me.on_mesh(p + Vector3(cos(a), 0.0, sin(a)) * r, 1.5)
			if c.distance_to(p) < r * 0.6 or _hits(list, c) > 0 or me.off_limits(c):
				continue
			var d := c.distance_to(_anchor) if _anchor != Vector3.INF else 0.0
			if d < found_d:
				found_d = d
				found = c
		if found != Vector3.INF:
			if not me.moving():
				mark("dodge")
			return found
	return Vector3.INF


## Is something solid between `boss`'s head and someone standing at `p` (a pillar's shadow)?
func _shielded(boss: EnemyDrone, p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(boss.aim_point() + Vector3.UP * 0.8, p + Vector3.UP * 1.25, 1, [boss.get_rid()])
	return not me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## K-7's Quarantine Sweep: up as the beam comes round.
func _jump_sweep(tree: SceneTree) -> void:
	var f := BossEncounter.fighting_at(tree, me.global_position) as WardenK7Fight
	if f == null:
		return
	var eta := f.sweep_eta(me.global_position)
	if eta > 0.05 and eta < 0.3 and me.is_on_floor():
		me.jump()
		mark("jump")


# ------------------------------------------------------------------ roles

func _follow() -> void:
	var leader := me.leader
	if leader == null or not is_instance_valid(leader):
		me.stop()
		return
	var vis := leader.get_node_or_null(^"Visual") as Node3D
	var fwd := -(vis.global_basis.z if vis else leader.global_basis.z)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var slot: Array = FOLLOW.get(_slot, [0.0, 3.0])
	var spot := leader.global_position + (-fwd).rotated(Vector3.UP, float(slot[0])) * float(slot[1])
	var room := BossEncounter.room_at(me.get_tree(), spot)
	if room and room.stage == BossEncounter.Stage.WAITING and not room.inside(leader.global_position):
		# never into a boss's room you haven't gone into (it would pull it): your side of the door, away from the room
		var away := leader.global_position - room.arena_center
		away.y = 0.0
		spot = leader.global_position + away.normalized().rotated(Vector3.UP, float(slot[0])) * float(slot[1])
	# the leader's inside a boss fight's room: the slot inside it too (a slot behind someone just past the door is out in
	# the doorway -- and the door waits for everyone, so nobody may linger there); anyone still outside comes in
	var lroom := BossEncounter.room_at(me.get_tree(), leader.global_position)
	var come_in := false
	if lroom and lroom.stage == BossEncounter.Stage.FIGHTING:
		for k in 12:
			if lroom.inside(spot):
				break
			spot = me.on_mesh(spot.lerp(lroom.arena_center, 0.25))
		come_in = not lroom.inside(me.global_position)
	_anchor = spot
	var d := me.global_position.distance_to(spot)
	if d > 2.5 or (come_in and d > 0.5):
		me.move_to(me.on_mesh(spot), 1.25 if d > 10.0 else 1.0)
	elif not me.moving():
		me.stop()
		me.face(leader.global_position + fwd * 10.0)


func _tank(tree: SceneTree, fighting: Array[EnemyDrone], focus: Node3D) -> void:
	var loose: EnemyDrone = null
	var loose_d := INF
	for e in fighting:
		var t := e.current_target()
		if t and t != me:
			var d := e.global_position.distance_to(me.global_position) - (8.0 if t is Companion and (t as Companion).role == "healer" else 0.0) 				- (10.0 if e.elite else 0.0)            # an elite loose on someone first: it's the one that kills
			if d < loose_d:
				loose_d = d
				loose = e
	var t: Node3D = loose if loose else (focus if focus else _nearest(fighting))
	if t == null:
		_follow()
		return
	me.target = t
	if t is EnemyDrone and (t as EnemyDrone).current_target() != me and _use("Taunt", t):
		mark("taunt")
	_place_tank(tree, t)
	if me.abilities.is_casting():
		return
	me.abilities.start_auto_attack()
	var hp := me.get_health_fraction()
	if hp < 0.5 and (_use("Shield Wall", null) or _use("Bulwark", null)):
		return
	if hp < 0.35 and _use("Second Wind", null):
		return
	if _near_count(fighting, me.global_position, 6.0) >= 2 and _use("Shockwave", t):
		return
	if _interrupt(fighting):
		return
	for n in ROTATIONS.vanguard[0]:
		if n != "Taunt" and _use(n, t):
			return


## The tank's spot: at the boss's side away from everyone else, so it turns its back (and its cone attacks) on them.
func _place_tank(tree: SceneTree, t: Node3D) -> void:
	var reach := _reach(t)
	var others := Party.alive(tree).filter(func(n: Node3D) -> bool: return n != me)
	var away := t.global_position - _centroid(others, t.global_position)
	away.y = 0.0
	if away.length() < 0.5:
		away = t.global_position - me.global_position
		away.y = 0.0
	var want := t.global_position + away.normalized() * reach
	var f := BossEncounter.fighting_at(tree, t.global_position)
	if f:                                    # in an arena: the open middle, where the boss can always reach it
		var off := want - f.arena_center
		off.y = 0.0
		want = f.arena_center + off.limit_length(f.arena_radius * TANK_ROOM) + Vector3.UP * (want.y - f.arena_center.y)
	var spot := _in_room(tree, me.on_mesh(want))
	_anchor = spot
	var flat := Vector2(me.global_position.x - t.global_position.x, me.global_position.z - t.global_position.z).length()
	if me.global_position.distance_to(spot) > 1.6 or flat > reach + 0.8:
		me.move_to(spot)
	else:
		me.stop()
		me.face(t.global_position)


func _healer(tree: SceneTree, focus: Node3D) -> void:
	if me.abilities.is_casting():
		me.stop()                                  # (moving would break the cast)
		return
	if _heal(tree, true):
		return
	var boss := focus if focus else me.leader
	_place_ranged(tree, boss, HEALER_BAND, 1.2)
	if focus and focus is EnemyDrone and me.resource.current > me.resource.maximum * 0.7:
		me.target = focus
		for n in ROTATIONS.biosmith[0]:
			if _use(n, focus):
				return


## A heal for whoever needs one; true if it cast one.
func _heal(tree: SceneTree, in_fight: bool) -> bool:
	if me.abilities.is_casting():
		return true
	var members := Party.alive(tree)
	# cleanse
	var purge := _best_of(["cleanse"])
	if purge:
		for m in members:
			var ab = m.get("abilities")
			if ab is AbilitySystem and SHIELD_KINDS.any(func(k: String) -> bool: return (ab as AbilitySystem).has_debuff(k)) and _cast_on(purge, m):
				mark("cleanse")
				return true
	var low: Node3D = null
	var low_f := HEAL_AT
	var hurt := 0
	for m in members:
		var f := float(m.get("health")) / maxf(float(m.get("max_health")), 1.0)
		if f < 0.6:
			hurt += 1
		if f < low_f:
			low_f = f
			low = m
	if hurt >= 3:
		var group := _best_of(["chain_heal"])
		if group and _cast_on(group, me):
			return true
	var tank := _tank_member(members)
	if in_fight and tank and float(tank.get("health")) < float(tank.get("max_health")) * 0.85:
		var ward := _best_of(["absorb_shield"])
		if ward and not (tank.get("shield") is AbsorbShield and (tank.shield as AbsorbShield).is_active()) and _cast_on(ward, tank):
			return true
	if low == null:
		return false
	if low_f < URGENT:
		for a in _ready_of(["heal"]).filter(func(a: Ability) -> bool: return a.cast_time <= 0.0) + _ready_of(["heal"]):
			if _cast_on(a, low):
				return true
	var hot := _best_of(["heal_over_time"])
	if hot and me.abilities.get_hots_on_target(low).is_empty() and _cast_on(hot, low):
		return true
	if low_f < 0.8:
		for a in _ready_of(["heal"]):
			if _cast_on(a, low):
				return true
	return false


func _dps(tree: SceneTree, fighting: Array[EnemyDrone], focus: Node3D) -> void:
	var t: Node3D = _priority(tree)
	if t == null:
		t = focus if focus else _nearest(fighting)
	if t == null:
		_follow()
		return
	me.target = t
	if me.abilities.is_casting():
		me.stop()
		return
	if _interrupt(fighting):
		return
	var melee := String(me.stats.class_data.get("attack_animation", "shoot")) == "melee"
	if melee and me.off_limits(t.global_position):
		var other := _nearest(fighting.filter(func(e: EnemyDrone) -> bool: return not me.off_limits(e.global_position)))
		if other:
			t = other                                 # it's where a blade can't follow (a waiting boss's room): another
			me.target = t
	if melee:
		_place_melee(tree, t)
	else:
		_place_ranged(tree, t, (RANGED_BAND.x + RANGED_BAND.y) * 0.5, 0.0)
	if me.abilities.is_casting():
		return
	if _too_much_threat(tree, t):
		me.abilities.stop_auto_attack()          # let the tank keep it: hold until it's well ahead again
		mark("threat_hold")
		return
	me.abilities.start_auto_attack()
	var rot: Array = ROTATIONS.get(me.spec, [[], []])
	var big: bool = t is EnemyDrone and (EnemyTypes.get_enemy_data((t as EnemyDrone).enemy_type).get("boss", false) or _near_count(fighting, t.global_position, 8.0) >= 3)
	if big:
		for n in rot[1]:
			if _use(n, t):
				return
	for n in rot[0]:
		if _use(n, t):
			return


## `spot`, kept inside the room of the boss fight it's in (never a doorway: the doors wait for everyone to be in,
## and shut on nobody), pulled towards the arena's middle until it is, and off its acid (_off_zones); out of a fight
## with a boss, never inside the room of one still waiting there (trash fought by its door: standing in the room would
## pull the boss too) -- pulled towards where it stands, or out past the room's edge.
func _in_room(tree: SceneTree, spot: Vector3) -> Vector3:
	var f := BossEncounter.fighting_at(tree, spot)
	if f == null:
		f = BossEncounter.fighting_at(tree, me.global_position)
	if f == null:
		var room := BossEncounter.room_at(tree, spot)
		if room and room.stage == BossEncounter.Stage.WAITING and not room.inside(me.leader.global_position):
			var from := me.global_position if not room.inside(me.global_position) else room.arena_center
			var out := spot - room.arena_center
			out.y = 0.0
			for k in 12:
				spot = me.on_mesh(spot.lerp(from, 0.25) if from != room.arena_center else spot + out.normalized() * 2.0)
				if not room.inside(spot):
					break
		return spot
	if f.inside(spot):
		return _off_zones(f, spot)
	for k in 12:
		spot = me.on_mesh(spot.lerp(f.arena_center, 0.2))
		if f.inside(spot):
			break
	return _off_zones(f, spot)


## `spot`, or the nearest floor round it out of the fight's standing hazards (acid pools): a spot it picks to fight
## from is never in one (else it walks back in as soon as it has dodged out).
func _off_zones(f: BossEncounter, spot: Vector3) -> Vector3:
	var zones := f.standing_zones()
	if not zones.any(func(z: Telegraph) -> bool: return z.contains(spot)):
		return spot
	for r in [1.5, 3.0, 4.5, 6.0, 8.0]:
		for k in 12:
			var a := TAU * k / 12.0
			var c := me.on_mesh(spot + Vector3(cos(a), 0.0, sin(a)) * r, 1.5)
			if not zones.any(func(z: Telegraph) -> bool: return z.contains(c)) and f.inside(c):
				return c
	return spot


## Is it close to pulling `t` off the tank (THREAT_CAP of the tank's threat), or has it already? Only with a tank in the
## party and `t` a mob that keeps a threat table.
func _too_much_threat(tree: SceneTree, t: Node3D) -> bool:
	var e := t as EnemyDrone
	var tank := _tank_member(Party.alive(tree))
	if e == null or tank == null or tank == me:
		return false
	if e.current_target() == me:
		return true
	var mine := float(e.threat_table.get(me.get_instance_id(), 0.0))
	var theirs := float(e.threat_table.get(tank.get_instance_id(), 0.0))
	return theirs > 0.0 and mine >= theirs * THREAT_CAP


## A boss's adds to kill first (BossEncounter.priority_targets()), nearest.
func _priority(tree: SceneTree) -> Node3D:
	var f := BossEncounter.fighting_at(tree, me.global_position)
	if f == null:
		return null
	var best: Node3D = null
	var best_d := INF
	var melee := String(me.stats.class_data.get("attack_animation", "shoot")) == "melee"
	for e in f.priority_targets():
		if melee and absf(e.global_position.y - me.global_position.y) > 2.5:
			continue                                  # out of a blade's reach (still coming down)
		var d := e.global_position.distance_to(me.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


## Kicks a cast it can reach: an interrupting ability that's ready, on any enemy fighting the party that's casting.
func _interrupt(fighting: Array[EnemyDrone]) -> bool:
	var kicks: Array[Ability] = []
	for a in _known():
		if a.interrupts:
			kicks.append(a)
	if kicks.is_empty():
		return false
	var casters := fighting.duplicate()
	var f := BossEncounter.fighting_at(me.get_tree(), me.global_position)
	if f:
		for e in f.priority_targets():
			if not casters.has(e):
				casters.append(e)
	for e in casters:
		if not is_instance_valid(e) or not e.is_casting():
			continue
		for a in kicks:
			var was := me.target
			if _use(a.ability_name, e):
				mark("interrupt")
				return true
			me.target = was
	return false


func _place_ranged(tree: SceneTree, t: Node3D, dist: float, side: float) -> void:
	if t == null:
		return
	var tank := _tank_member(Party.alive(tree))
	var back := t.global_position - (tank.global_position if tank and tank != t else me.leader.global_position)
	back.y = 0.0
	if back.length() < 0.5:
		back = me.global_position - t.global_position
		back.y = 0.0
	var spread := {"dps0": -0.45, "dps1": 0.45, "dps2": 0.0, "healer": 0.0, "tank": 0.0}
	var dir := back.normalized().rotated(Vector3.UP, float(spread.get(_slot, 0.0)) + side)
	if me.path_clipped():                         # the way round runs through a waiting boss's room: from its own side
		dir = Vector3(me.global_position.x - t.global_position.x, 0.0, me.global_position.z - t.global_position.z).normalized()
	var base := Vector3(t.global_position.x, me.global_position.y, t.global_position.z)      # (a flier: from under it)
	var spot := _in_room(tree, me.on_mesh(base + dir * dist, 8.0))
	_anchor = spot
	var d := Vector2(me.global_position.x - t.global_position.x, me.global_position.z - t.global_position.z).length()
	var los := me.abilities.has_line_of_sight(t) if t is EnemyDrone else true
	# a boss fight on, and me still outside its room (in range from the doorway): in, or its door never shuts
	var room := BossEncounter.room_at(tree, t.global_position)
	var shut_out := room != null and room.stage == BossEncounter.Stage.FIGHTING and not room.inside(me.global_position)
	if d > RANGED_BAND.y + 4.0 or d < RANGED_BAND.x - 6.0 or not los or shut_out:
		me.move_to(spot)
	elif not me.moving():
		me.stop()
		me.face(t.global_position)


func _place_melee(tree: SceneTree, t: Node3D) -> void:
	var tank := _tank_member(Party.alive(tree))
	var back := t.global_position - (tank.global_position if tank and tank != t else me.global_position)
	back.y = 0.0
	if back.length() < 0.3:
		back = me.global_position - t.global_position
		back.y = 0.0
	if me.path_clipped():                         # (as _place_ranged: its own side)
		back = Vector3(me.global_position.x - t.global_position.x, 0.0, me.global_position.z - t.global_position.z)
	var spot := _in_room(tree, me.on_mesh(t.global_position + back.normalized() * _reach(t)))
	_anchor = spot
	var flat := Vector2(me.global_position.x - t.global_position.x, me.global_position.z - t.global_position.z).length()
	if flat > _reach(t) + 0.6 or me.global_position.distance_to(spot) > 2.5:
		me.move_to(spot)
	else:
		me.stop()
		me.face(t.global_position)


# ------------------------------------------------------------------ abilities

## Uses its highest learned rank of `ability_name` on `t` (null: itself / no target) if it's ready, affordable and in
## reach. True if it fired or started casting.
func _use(ability_name: String, t: Node3D) -> bool:
	var a := me.abilities.find_ability(ability_name)
	if a == null or a.type in SKIP_TYPES or not _ready(a):
		return false
	if a.dash_to_target and t and me.off_limits(t.global_position):
		return false                                  # (a dash onto a mob in a waiting boss's room would pull the boss)
	if t and a.target_type == "enemy" and not (a.type == "aoe_damage" and a.aoe_around_self):
		var reach := a.cast_range if a.cast_range > 0.0 else 30.0
		if me.global_position.distance_to(t.global_position) > reach - 0.3 or not me.abilities.has_line_of_sight(t):
			return false
	if a.aoe_around_self and t and me.global_position.distance_to(t.global_position) > maxf(a.aoe_radius, 5.0):
		return false
	if t:
		me.target = t
	if me.abilities.use(a):
		mark(ability_name)
		if me.abilities.is_casting():
			me.stop()
		return true
	return false


## Casts `a` (a heal, a shield, a cleanse) on ally `m`; true if it fired or started.
func _cast_on(a: Ability, m: Node3D) -> bool:
	if not _ready(a):
		return false
	if m != me and a.cast_range > 0.0 and me.global_position.distance_to(m.global_position) > a.cast_range - 1.0:
		me.move_to(_in_room(me.get_tree(), me.on_mesh(m.global_position + (me.global_position - m.global_position).normalized() * (a.cast_range * 0.6))))
		return false
	me.target = m
	if me.abilities.use(a):
		mark(a.ability_name)
		me.stop()
		return true
	return false


func _ready(a: Ability) -> bool:
	var ab := me.abilities
	var e := ab.effective(a)
	return not ab.is_casting() and ab.gcd_remaining <= 0.0 and ab.cooldown_left(a) <= 0.0 and me.resource.has(e.cost) \
		and a.is_unlocked(me.stats.level) and not (a.out_of_combat and ab.in_combat())


## Its learned abilities, the highest rank of each.
func _known() -> Array[Ability]:
	var out: Array[Ability] = []
	var seen := {}
	for a in me.abilities.known:
		if seen.has(a.ability_name):
			continue
		seen[a.ability_name] = true
		out.append(me.abilities.find_ability(a.ability_name))
	return out


## Its ready abilities of these types, the biggest first.
func _ready_of(types: Array) -> Array[Ability]:
	var out: Array[Ability] = []
	for a in _known():
		if a.type in types and _ready(a):
			out.append(a)
	out.sort_custom(func(x: Ability, y: Ability) -> bool: return x.amount > y.amount)
	return out


func _best_of(types: Array) -> Ability:
	var r := _ready_of(types)
	return r[0] if not r.is_empty() else null


# ------------------------------------------------------------------ helpers

func _tank_member(members: Array[Node3D]) -> Node3D:
	for m in members:
		if m is Companion and (m as Companion).role == "tank":
			return m
	return null


func _centroid(list: Array, fallback: Vector3) -> Vector3:
	if list.is_empty():
		return fallback
	var c := Vector3.ZERO
	for n in list:
		c += (n as Node3D).global_position
	return c / list.size()


func _nearest(list: Array[EnemyDrone]) -> EnemyDrone:
	var best: EnemyDrone = null
	var best_d := INF
	for e in list:
		var d := e.global_position.distance_to(me.global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func _near_count(list: Array[EnemyDrone], at: Vector3, r: float) -> int:
	var n := 0
	for e in list:
		if e.global_position.distance_to(at) <= r:
			n += 1
	return n


## How close it stands to `t` to hit it: its body and an arm's length.
func _reach(t: Node3D) -> float:
	var r := (t as EnemyDrone).body_radius() if t is EnemyDrone else 0.5
	var aa := float(me.stats.class_data.get("auto_attack_range", 5.0))
	return clampf(r + MELEE_GAP, 1.4, aa - 0.4)
