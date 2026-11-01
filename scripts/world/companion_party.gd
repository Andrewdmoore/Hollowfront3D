class_name CompanionParty
extends Node
## The AI party: four Companions that make a full five-person group with the player -- a dev tool for testing dungeons
## solo (/party in debug builds: Chat), built so it can become an optional "solo dungeon" feature later (nothing here is
## dev-only but the chat command).
##   who       a Vanguard tank and a Biosmith healer unless you're one, the rest damage: Marksman, Starblade, Suppressor,
##             Plaguebringer in that order, never your own spec (composition())
##   level     yours, with their spec's talents and gear for that level (Companion.setup())
##   fight     they join whatever is fighting the party (engaged()); focus() is who the damage goes on: /party focus
##             <name>, else your target, else the boss of the fight you're in, else the nearest
##   keep up   anyone far from you (a portal, the dungeon's way in and out, your respawn once the fight is over) is put
##             beside you; the fallen get up when the fight is over
##   frames    PartyFrames: each one's name, spec, health and resource
## Dungeons size themselves for the party (Underdeep.party_count: Party.members()), so summon before going in.

const DPS_ORDER := ["marksman", "starblade", "suppressor", "plaguebringer"]
const FAR := 45.0
const REVIVE_AFTER := 5.0
## Seconds a companion's way may stay stopped at a waiting boss's room (Companion.off_limits) before it catches up
## beside its leader instead (the only way round runs through the room).
const CLIPPED_CATCH_UP := 3.0
const ENGAGE_RANGE := 55.0
const REFRESH := 0.25

var members: Array[Companion] = []
var leader: Node3D
var frames: PartyFrames
## /party focus: the enemy the damage goes on (null: the usual pick).
var focus_target: Node3D
var _engaged: Array = []          # (untyped: an enemy in it can be freed before the next refresh)
var _refresh := 0.0
var _calm := 0.0


static func instance(tree: SceneTree) -> CompanionParty:
	return tree.get_first_node_in_group(&"companion_party") as CompanionParty


## The party's spec ids for a player of spec `player_spec` (role from it; "" = no spec yet: a damage dealer).
static func composition(player_spec: String) -> Array[String]:
	var out: Array[String] = []
	if player_spec != "vanguard":
		out.append("vanguard")
	if player_spec != "biosmith":
		out.append("biosmith")
	for s in DPS_ORDER:
		if out.size() >= 4:
			break
		if s != player_spec:
			out.append(s)
	return out


## The player's spec: the tree with the most points in it ("" before any).
static func spec_of(player: Node) -> String:
	var t: Talents = player.stats.talents() if player and player.get("stats") and player.stats.has_method("talents") else null
	if t == null:
		return ""
	var best := ""
	var most := 0
	for s in Talents.trees_for(String(player.stats.class_id)):
		if t.spent(s) > most:
			most = t.spent(s)
			best = s
	return best


## Fills the party (replacing any there was) around the player; returns it.
static func summon(tree: SceneTree) -> CompanionParty:
	dismiss(tree)
	var player := tree.get_first_node_in_group(&"player") as Node3D
	if player == null:
		return null
	var p := CompanionParty.new()
	p.name = "CompanionParty"
	p.leader = player
	tree.current_scene.add_child(p)
	var level := int(player.stats.level)
	var specs := composition(spec_of(player))
	var dps := 0
	for i in specs.size():
		var c := Companion.new()
		c.setup(specs[i], level, player, 1000 + i * 7919)
		p.add_child(c)
		var slot := "tank" if c.role == "tank" else ("healer" if c.role == "healer" else "dps%d" % dps)
		if c.role == "dps":
			dps += 1
		c.brain.set_slot(slot)
		c.teleport(p._beside(i))
		p.members.append(c)
	p.frames = PartyFrames.new()
	p.frames.party = p
	tree.current_scene.add_child(p.frames)
	return p


## Sends the party away.
static func dismiss(tree: SceneTree) -> bool:
	var p := instance(tree)
	if p == null:
		return false
	for c in p.members:
		if is_instance_valid(c):
			for e in tree.get_nodes_in_group(&"enemies"):
				if e.has_method("drop_aggro_on"):
					e.drop_aggro_on(c)
			c.remove_from_group(&"companions")
	if p.frames and is_instance_valid(p.frames):
		p.frames.queue_free()
	p.remove_from_group(&"companion_party")
	p.queue_free()
	return true


## The enemies fighting the party (in a fight with any member, not too far off).
static func engaged(tree: SceneTree) -> Array[EnemyDrone]:
	var out: Array[EnemyDrone] = []
	var p := instance(tree)
	if p:
		for e in p._engaged:
			if is_instance_valid(e) and not (e as EnemyDrone).is_dead():
				out.append(e as EnemyDrone)
	return out


## Who the party's damage goes on: /party focus, else the player's hostile target (once it's in the fight, or they're
## shooting it), else a boss in the fight, else the nearest fighting enemy.
static func focus(tree: SceneTree) -> Node3D:
	var p := instance(tree)
	if p == null:
		return null
	if p.focus_target and is_instance_valid(p.focus_target) and not p.focus_target.is_dead() and Targeting.is_hostile(p.focus_target):
		return p.focus_target
	var fighting := engaged(tree)
	var t := Targeting.instance().current_target as Node3D
	if Targeting.is_hostile(t) and not (t.has_method("is_dead") and t.is_dead()):
		var ab = p.leader.get("abilities") if p.leader else null
		if fighting.has(t) or (ab is AbilitySystem and (ab as AbilitySystem).auto_attack_enabled):
			return t
	for e in fighting:
		if bool(EnemyTypes.get_enemy_data(e.enemy_type).get("boss", false)):
			return e
	var best: EnemyDrone = null
	var best_d := INF
	for e in fighting:
		var d := e.global_position.distance_to(p.leader.global_position) if p.leader else 0.0
		if d < best_d:
			best_d = d
			best = e
	return best


## /party focus <name>: the nearest enemy whose name holds `text` (case-insensitive); "" clears it. Its name, or "".
func set_focus(text: String) -> String:
	focus_target = null
	if text.strip_edges() == "":
		return ""
	var best: EnemyDrone = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var d := e as EnemyDrone
		if d == null or d.is_dead() or not d.enemy_name.to_lower().contains(text.to_lower()):
			continue
		var dist := d.global_position.distance_to(leader.global_position)
		if dist < best_d:
			best_d = dist
			best = d
	focus_target = best
	return best.enemy_name if best else ""


func _ready() -> void:
	add_to_group(&"companion_party")


func _process(delta: float) -> void:
	if leader == null or not is_instance_valid(leader):
		queue_free()
		return
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = REFRESH
		_engaged = _fighting()
	_calm = _calm + delta if _engaged.is_empty() else 0.0
	var leader_dead: bool = leader.has_method("is_dead") and leader.is_dead()
	for i in members.size():
		var c := members[i]
		if not is_instance_valid(c):
			continue
		var far := c.global_position.distance_to(leader.global_position)
		if not leader_dead and not c.is_dead() and c.clipped_for > CLIPPED_CATCH_UP:
			c.teleport(_beside(i))                      # the only way round is through a boss's room: it catches up
			c.clipped_for = 0.0
		elif not leader_dead and far > FAR and (_engaged.is_empty() or far > Underdeep.EXTENT * 0.5):
			c.teleport(_beside(i))                      # a portal, a respawn: they come with you
			if c.is_dead() and _calm > 0.5:
				c.revive(1.0)
		elif c.is_dead() and _calm > REVIVE_AFTER and not leader_dead:
			c.revive(0.6)
			Chat.instance().notify("%s is back on their feet." % c.display_name, "system")


## A spot beside the leader for member `i` (on the floor there).
func _beside(i: int) -> Vector3:
	var a := TAU * (i + 0.5) / 4.0
	var p := leader.global_position + Vector3(cos(a), 0.0, sin(a)) * 2.2
	var hit := leader.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 6.0, 1, [leader.get_rid()]))
	return (hit.position if not hit.is_empty() else leader.global_position) + Vector3.UP * 0.1


func _fighting() -> Array:
	var out: Array = []
	var party := Party.alive(get_tree())
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var d := e as EnemyDrone
		if d == null or d.is_dead() or d.state != EnemyDrone.State.AGGRO or d.global_position.distance_to(leader.global_position) > ENGAGE_RANGE:
			continue
		for m in party:
			if d.has_threat_on(m):
				out.append(d)
				break
	return out
