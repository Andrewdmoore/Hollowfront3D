class_name GhostRun
extends RefCounted
## Death and resurrection, friendly rather than punishing (WoW's corpse run without the durability bill):
##  - You die: your body stays where it fell; the death panel offers RELEASE SPIRIT. A party member (an AI companion
##    now, other players later) who's up and out of combat offers to resurrect you on the spot after a moment.
##  - Released, you're a ghost at the nearest med-station (graveyard): MedStation kiosks round the Ashen Reaches, at
##    the Underdeep entrance (and inside, at the instance's entrance) and Outpost-42's Med Bay. The world turns grey,
##    you run faster, nothing attacks you, and a pillar of light marks your body.
##  - Reach your body: RESURRECT, back on your feet at half health. Or ask the station medic (the kiosk) to bring you
##    back where you stand: full health, but Resurrection Sickness for a while (-25% max health, Might, Reflex and
##    Synapse; none
##    below level SICK_FROM_LEVEL).
## State: QuestLog.mmo.death {"ghost", "corpse" [x, y, z], "dead" (dead, not yet released), "sick_until"}.

const RES_RADIUS := 5.0
const GHOST_SPEED := 1.5
const PARTY_RES_DELAY := 3.0
const SICK_FROM_LEVEL := 6
const SICK_NAME := "Resurrection Sickness"
## Graveyards (med-stations) of the Ashen Reaches: [name, x, z] (y found on the ground when placed).
const GRAVEYARDS := [
	["Ashfall Gate Med-Station", 39.0, 13.0], ["Worker Camp Med-Station", 86.0, 66.0],
	["Supply Camp Med-Station", -150.0, -12.0], ["Breaker's Yard Med-Station", -224.0, -2.0],
	["Dry Reservoir Med-Station", -288.0, 90.0], ["Sensor Array Med-Station", -326.0, -20.0],
	["Foundry Med-Station", 140.0, -50.0], ["Underdeep Entrance Med-Station", 236.0, 72.0],
	["Waystation Four Med-Station", 325.0, -60.0], ["Quarantine Clinic Med-Station", 346.0, 60.0],
]

static var _party_wait := 0.0
static var _offer: Node3D


static func _s() -> Dictionary:
	return Mmo.section("death")


static func is_ghost() -> bool:
	return bool(_s().get("ghost", false))


static func corpse() -> Vector3:
	var c: Array = _s().get("corpse", [])
	return Vector3(c[0], c[1], c[2]) if c.size() == 3 else Vector3.INF


static func player(tree: SceneTree) -> Node3D:
	return tree.get_first_node_in_group(&"player") as Node3D if tree else null


## The player just died (test_player_3d._die): the body stays, the panel comes up.
static func on_death(p: Node3D) -> void:
	var s := _s()
	s["dead"] = true
	s["ghost"] = false
	s["corpse"] = [p.global_position.x, p.global_position.y, p.global_position.z]
	_party_wait = 0.0
	_offer = null
	Mmo.count("deaths")
	DeathPanel.ensure(p.get_tree()).show_dead()


## The graveyard a released spirit goes to from `at`: a dungeon's / the city's own spot (respawn_override), else the
## nearest med-station of the Reaches.
static func graveyard_for(tree: SceneTree, at: Vector3) -> Transform3D:
	var override := tree.get_first_node_in_group(&"respawn_override")
	if override and override.has_method("respawn_transform"):
		return override.respawn_transform(player(tree))
	var best: MedStation = null
	var best_d := INF
	for m in tree.get_nodes_in_group(&"med_stations"):
		var ms := m as MedStation
		if ms == null or ms.indoor:
			continue
		var d := Vector2(ms.global_position.x - at.x, ms.global_position.z - at.z).length()
		if d < best_d:
			best = ms
			best_d = d
	if best:
		return best.spawn_transform()
	var gate := tree.current_scene.find_child("PlayerSpawn_Gate", true, false) as Node3D if tree.current_scene else null
	return gate.global_transform if gate else Transform3D()


## RELEASE SPIRIT: a ghost at the nearest graveyard.
static func release(tree: SceneTree) -> void:
	var p := player(tree)
	if p == null or not p.has_method("become_ghost"):
		return
	var s := _s()
	s["dead"] = false
	s["ghost"] = true
	_offer = null
	var at := corpse()
	var xf := graveyard_for(tree, at if at != Vector3.INF else p.global_position)
	MedStation.ensure_near(tree, xf)
	p.become_ghost(xf)
	CorpseMarker.place(tree, at)
	GhostScreen.set_on(tree, true)
	QuestLog.instance().notify.emit("You are a spirit. Run back to your body to come back to life, or speak to the med-station here.", "system")
	DeathPanel.ensure(tree).show_ghost()
	QuestLog.instance().mark_changed()


static func distance_to_body(tree: SceneTree) -> float:
	var p := player(tree)
	var c := corpse()
	if p == null or c == Vector3.INF:
		return INF
	return Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length()


static func can_res_at_body(tree: SceneTree) -> bool:
	return is_ghost() and distance_to_body(tree) <= RES_RADIUS


## RESURRECT at your body (half health, no penalty).
static func res_at_body(tree: SceneTree) -> bool:
	if not can_res_at_body(tree):
		return false
	Mmo.count("corpse_runs")
	_revive(tree, corpse(), 0.5)
	QuestLog.instance().notify.emit("You return to your body.", "system")
	return true


## The medic's resurrection where you stand (full health, Resurrection Sickness from SICK_FROM_LEVEL).
static func res_by_medic(tree: SceneTree) -> void:
	var p := player(tree)
	if p == null or not (is_ghost() or bool(_s().get("dead", false))):
		return
	var secs := sickness_seconds(QuestLog.instance().player_level())
	_revive(tree, p.global_position, 1.0)
	if secs > 0.0:
		_s()["sick_until"] = Mmo.now() + secs
		apply_sickness(p, secs)
		QuestLog.instance().notify.emit("The medic patches you up. Resurrection Sickness: %d min." % ceili(secs / 60.0), "system")
	else:
		QuestLog.instance().notify.emit("The medic patches you up. (No sickness below level %d.)" % SICK_FROM_LEVEL, "system")


## A party member brings you back where your body lies.
static func res_by_party(tree: SceneTree, who: Node3D) -> void:
	Mmo.count("res_by_party")
	_revive(tree, corpse(), 0.6)
	QuestLog.instance().notify.emit("%s resurrects you." % String(who.get("display_name") if who else "Your companion"), "system")


## How long the medic's sickness lasts at `level` (s): none below SICK_FROM_LEVEL, then 1-5 minutes.
static func sickness_seconds(level: int) -> float:
	if level < SICK_FROM_LEVEL:
		return 0.0
	return clampf(60.0 + 8.0 * level, 60.0, 300.0)


static func apply_sickness(p: Node3D, secs: float) -> void:
	if p.get("abilities") == null:
		return
	var a := Ability.new()
	a.ability_name = SICK_NAME
	a.type = "buff"
	a.debuff_kind = "sickness"
	a.duration = secs
	a.max_health_pct = -0.25
	var bonus := {}
	if p.get("stats"):
		for st in ["power", "precision", "synapse"]:          # (vitality spared: max health takes its 25% once)
			var v := float(p.stats.get(st))
			if v > 0.0:
				bonus[st] = -roundf(v * 0.25)
	a.stat_bonus = bonus
	a.icon_color = Color(0.6, 0.65, 0.75)
	a.icon_texture = UIIcons.aura("Slowed")
	p.abilities.add_buff(a)


static func is_sick(p: Node3D) -> bool:
	return p != null and p.get("abilities") != null and p.abilities.buffs.any(func(b: Dictionary) -> bool: return b.ability.ability_name == SICK_NAME)


## Forgets the death (a respawn() from elsewhere: tests, the dev tools): no ghost, no marker, no grey, no panel.
static func clear(tree: SceneTree) -> void:
	var s := _s()
	s["dead"] = false
	s["ghost"] = false
	s.erase("corpse")
	_offer = null
	if tree:
		CorpseMarker.clear(tree)
		GhostScreen.set_on(tree, false)
		var d := tree.get_first_node_in_group(&"death_panel")
		if d:
			d.hide_all()


static func _revive(tree: SceneTree, at: Vector3, fraction: float) -> void:
	var p := player(tree)
	var s := _s()
	s["dead"] = false
	s["ghost"] = false
	s.erase("corpse")
	_offer = null
	CorpseMarker.clear(tree)
	GhostScreen.set_on(tree, false)
	DeathPanel.ensure(tree).hide_all()
	if p and p.has_method("revive_at"):
		p.revive_at(at, fraction)
	QuestLog.instance().mark_changed()


## Once a second (Mmo): a companion's offer, the sickness after a reload, the ghost state after a reload.
static func tick(tree: SceneTree) -> void:
	var p := player(tree)
	if p == null or not p.has_method("become_ghost"):
		return
	var s := _s()
	if float(s.get("sick_until", 0.0)) > Mmo.now() and not is_sick(p) and not p.is_dead():
		apply_sickness(p, float(s.sick_until) - Mmo.now())
	if (is_ghost() or bool(s.get("dead", false))) and not p.is_dead():
		# a save from mid-run: back as a ghost at the graveyard nearest the body
		if is_ghost() or bool(s.get("dead", false)):
			_s()["ghost"] = false
			_s()["dead"] = true
			release(tree)
		return
	if not bool(s.get("dead", false)) and not is_ghost():
		return
	var c := companion_offer(tree)
	if c == null:
		_party_wait = 0.0
		return
	_party_wait += 1.0
	if _party_wait >= PARTY_RES_DELAY and _offer != c:
		_offer = c
		DeathPanel.ensure(tree).show_offer(c)


## A companion standing who can bring you back: alive, out of combat.
static func companion_offer(tree: SceneTree) -> Node3D:
	for c in tree.get_nodes_in_group(&"companions"):
		if c is Node3D and not (c.has_method("is_dead") and c.is_dead()):
			if c.get("abilities") and c.abilities.in_combat():
				continue
			return c as Node3D
	return null


static func pending_offer() -> Node3D:
	return _offer if is_instance_valid(_offer) else null


static func accept_offer(tree: SceneTree) -> bool:
	var c := pending_offer()
	if c == null:
		return false
	res_by_party(tree, c)
	return true
