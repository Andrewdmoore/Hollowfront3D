class_name Rested
extends RefCounted
## Rested XP (WoW's): time spent resting -- logged out, or standing about -- in an inn or a city banks XP that doubles
## kill XP until it's used up. It builds RATE of a level per 8 real hours (the level you're in when it's counted), up to
## CAP levels' worth. Rest areas: all of Outpost-42 (a sanctuary city: the Concierge, the residential rooms), Ashfall's
## Last Light cantina, and wherever your Recall Beacon is keyed (Tamsin's galley at Ashfall, the Concierge in the city).
## State: QuestLog.mmo.rested {"pool", "at", "resting"} (Mmo). Logging out saves "at" and "resting"; the next load
## counts the hours in between (on_load()).

## Of a level per HOURS hours.
const RATE := 0.05
const HOURS := 8.0
## Levels' worth at most.
const CAP := 1.5
## Rest areas at Ashfall: NPC node name under the scene's Npcs -> radius (m).
const ASHFALL_SPOTS := {"NPC_Bartender": 13.0, "NPC_Tamsin": 9.0}

## Tests: force the rest-area answer (-1 = look, 0 = no, 1 = yes).
static var force_resting := -1


static func _s() -> Dictionary:
	return Mmo.section("rested")


## XP banked now.
static func pool() -> float:
	return float(_s().get("pool", 0.0))


static func is_rested() -> bool:
	return pool() > 0.0


## The cap at the character's level (CAP levels of that level's XP).
static func cap() -> float:
	var ql := QuestLog.instance()
	var lvl := PlayerStats.level_for_xp(ql.xp)
	if lvl >= PlayerStats.max_level():
		return 0.0
	return PlayerStats.xp_to_next(lvl) * CAP


## XP per real second resting at the character's level.
static func per_second() -> float:
	var lvl := PlayerStats.level_for_xp(QuestLog.instance().xp)
	return PlayerStats.xp_to_next(lvl) * RATE / (HOURS * 3600.0)


static func set_pool(v: float) -> void:
	var s := _s()
	var before := pool()
	s["pool"] = clampf(v, 0.0, cap())
	if (before > 0.0) != (float(s["pool"]) > 0.0):
		QuestLog.instance().stats_changed.emit()
	QuestLog.instance().mark_changed()


## Is the player in a rest area now?
static func in_rest_area(tree: SceneTree) -> bool:
	if force_resting >= 0:
		return force_resting == 1
	if tree == null or tree.current_scene == null:
		return false
	var player := tree.get_first_node_in_group(&"player") as Node3D
	if player == null or (player.has_method("is_dead") and player.is_dead()):
		return false
	var city := Outpost42City.current(tree)
	if city and city.inside:
		return true
	if Underdeep.current(tree):
		return false
	for id: String in ASHFALL_SPOTS:
		var n := tree.current_scene.get_node_or_null("Npcs/" + id) as Node3D
		if n and n.global_position.distance_to(player.global_position) <= float(ASHFALL_SPOTS[id]):
			return true
	return false


## Banks the time since the last count if the character was resting, and notes whether it is now (Mmo ticks this once a
## second; save_game() stamps it).
static func update(tree: SceneTree) -> void:
	var resting := in_rest_area(tree)
	_accrue()
	var s := _s()
	if bool(s.get("resting", false)) != resting:
		s["resting"] = resting
		QuestLog.instance().notify.emit("You feel rested." if resting else "You are no longer resting.", "system")
		QuestLog.instance().stats_changed.emit()


static func _accrue() -> void:
	var s := _s()
	var t := Mmo.now()
	var at := float(s.get("at", t))
	if bool(s.get("resting", false)) and t > at:
		var gain := (t - at) * per_second()
		var room := cap() - pool()
		if room > 0.0:
			s["pool"] = pool() + minf(gain, room)
	s["at"] = t


## Before writing the save: the clock up to now (whether resting is kept: that's what logging out "here" means).
static func stamp() -> void:
	_accrue()


## After loading a save: the hours since it was written count if you logged out resting.
static func on_load() -> void:
	var s := _s()
	if not s.has("at"):
		s["at"] = Mmo.now()
		return
	var before := pool()
	_accrue()
	if pool() > before + 0.5:
		QuestLog.instance().notify.emit("You feel well rested (+%.0f rested XP)." % (pool() - before), "system")


## A kill worth `xp`: the rested bonus it gets (as much again, out of the pool), taken from the pool.
static func kill_bonus(xp: float) -> float:
	var b := minf(pool(), xp)
	if b > 0.0:
		set_pool(pool() - b)
	return roundf(b)


static func is_resting() -> bool:
	return bool(_s().get("resting", false))
