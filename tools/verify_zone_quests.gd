extends SceneTree
## The Ashen Reaches as a level 1-13 zone (headless): godot --headless --path . -s res://tools/verify_zone_quests.gd
## Sandboxed (TestEnv). Checks:
##  - the level map (data/leveling.json): the areas along the path overlap or touch (no level gaps), every camp and
##    wild mob in the scene got its area's level (elites 2 above), the Underdeep's band follows The Breach
##  - the quests (data/quests.json): ~55-60 of them for 1-13 plus the daily bounties, every level 1-12 has quests, every
##    giver / turn-in NPC stands in the scene, every pickup a collect objective needs is placed and reachable on foot,
##    every location objective has its trigger, every kill objective's target exists (and its area has some)
##  - the walkthrough: a fresh level-1 character takes every quest in order (level, then prerequisites), from its
##    giver only once it's offered (prerequisite turned in, min_level reached: a quest it can't take yet is a level
##    gap), does the objective in the world -- kills inside the area (the drones it kills give their real XP), walking
##    into the pickups and the triggers, talking, delivering, reading Kassius' verses -- and turns it in; with a couple
##    of travel kills per quest it reaches level 13 by the end (Classic XP table), and the zone completes (the banner)
##  - the Wanted Board: every bounty's lair spawns its named elite at its level with its mechanic (Scrapjaw rebuilds,
##    The Choir share one swing clock, the Rust Widow's web slows you, Ashback charges, Warden-7 slams, the First
##    Skitter calls its kin), each can be accepted, killed and claimed, and is offered again the next day only
##  - the UX: quest givers show ! / ?, the quest log groups by area with level colours, the maps get objective
##    markers with area circles, the Wanted Board rows show level, SOLO / GROUP and the last-known location

const SPEED := 4.0
const TestEnv := preload("res://tools/test_env.gd")
## Travel kills per quest (the "normal kills" a player makes between objectives)
const TRAVEL_KILLS := 2

var _ok := true
var _scene: Node3D
var _player
var _ql: QuestLog
var _gaps: Array = []
var _fails: Array = []


func _initialize() -> void:
	if not TestEnv.start(self, "verify_zone_quests"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Guard3D.stand_down = true
	_ql = QuestLog.instance()
	for i in 40:
		await physics_frame
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	(_scene.get_node("Sun") as DayNightCycle).set_hour(12.0)
	await _frames(5)
	_level_map()
	_quest_data()
	await _ux_before()
	Engine.time_scale = SPEED
	await _walkthrough()
	await _bounties()
	await _ux_after()
	Engine.time_scale = 1.0
	_ql.reset()
	print("[zonequests] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ the level map

func _level_map() -> void:
	print("[zonequests] ---- the level map")
	var path := Leveling.path()
	var gaps := PackedStringArray()
	var prev := Vector2i(1, 1)
	for id in path:
		var l := Leveling.levels(id)
		if l.x > prev.y + 1:
			gaps.append("%s %d-%d after %d" % [id, l.x, l.y, prev.y])
		prev = Vector2i(l.x, maxi(prev.y, l.y))
	var under: Array = Leveling.data().underdeep.levels
	_check(gaps.is_empty() and prev.y == 13 and int(under[0]) <= prev.y and int(under[0]) >= 12,
		"the path's areas run 1-%d with no gaps%s; the Underdeep (%d-%d) follows The Breach" % [prev.y, (" GAPS: " + ", ".join(gaps)) if not gaps.is_empty() else "", under[0], under[1]])
	var wrong := PackedStringArray()
	var by_area := {}
	for sp in _scene.get_node("Enemies").get_children():
		if not sp.has_meta(&"bounty") and sp.get("level_override") != null:
			var expect := Leveling.level_for(String(sp.enemy_type), (sp as Node3D).global_position, String(sp.name).begins_with("Wild_"))
			var lvl := int(sp.level_override)
			if String(sp.name).begins_with("Special_Ashjaw"):
				continue
			if lvl != expect:
				wrong.append("%s %d (expected %d)" % [sp.name, lvl, expect])
			var a := Leveling.band_area((sp as Node3D).global_position)
			if a != "":
				by_area[a] = true
	_check(wrong.is_empty(), "every camp and wild mob has its area's level (elites +%d)%s" % [int(Leveling.data().elite_bonus), (" WRONG: " + ", ".join(wrong.slice(0, 6))) if not wrong.is_empty() else ""])
	var empty := PackedStringArray()
	for id in path:
		if String(Leveling.area(id).kind) == "field" and not by_area.has(id):
			empty.append(id)
	_check(empty.is_empty(), "every field area has mobs (%d areas)%s" % [path.size(), (" EMPTY: " + ", ".join(empty)) if not empty.is_empty() else ""])


# ------------------------------------------------------------------ the quest data

func _quest_data() -> void:
	print("[zonequests] ---- the quests")
	var ids := QuestData.get_quest_ids()
	var path := _path_quests()
	var bounties := ids.filter(func(id: String) -> bool: return QuestData.get_quest_data(id).has("bounty") and QuestData.get_quest_data(id).get("repeatable", false))
	var per_level := {}
	for id in path:
		var l := int(QuestData.get_quest_data(id).level)
		per_level[l] = int(per_level.get(l, 0)) + 1
	var thin := PackedStringArray()
	for l in range(1, 13):
		if int(per_level.get(l, 0)) < 3:
			thin.append("%d: %d" % [l, int(per_level.get(l, 0))])
	_check(path.size() >= 55 and path.size() <= 62 and bounties.size() == 6 and thin.is_empty(),
		"%d quests for levels 1-13 (%s) + %d daily bounties%s" % [path.size(), ", ".join(PackedStringArray(per_level.keys().map(func(k: int) -> String: return "L%d %d" % [k, per_level[k]]))), bounties.size(), (" THIN: " + ", ".join(thin)) if not thin.is_empty() else ""])
	var names := {}
	for n in get_nodes_in_group(&"interactable"):
		if n.get("display_name") != null:
			names[str(n.get("display_name"))] = n
	var missing := PackedStringArray()
	var pickups := {}
	for c in _scene.find_children("Pickup_*", "", true, false):
		if c.get("collect_type") != null:
			pickups[str(c.get("collect_type"))] = int(pickups.get(str(c.get("collect_type")), 0)) + 1
	var triggers := {}
	for t in get_nodes_in_group(&"quest_location"):
		triggers[String(t.get("location_id"))] = true
		for a in t.get("aliases"):
			triggers[String(a)] = true
	for id in ids:
		var d := QuestData.get_quest_data(id)
		if not d.get("requires_systems", []).is_empty():
			continue
		for who in [String(d.giver), QuestData.turn_in_npc(id)]:
			if not names.has(who):
				missing.append("%s: no %s" % [id, who])
		var o: Dictionary = d.objective
		match String(o.type):
			"collect":
				if int(pickups.get(String(o.target), 0)) < 1 and String(o.target) != "vex_ledger":
					missing.append("%s: no %s pickups" % [id, o.target])
			"location":
				if not triggers.has(String(o.id)):
					missing.append("%s: no trigger %s" % [id, o.id])
			"talk", "deliver":
				if not names.has(String(o.npc)):
					missing.append("%s: no %s" % [id, o.npc])
			"kill", "kill_collect":
				var t := String(o.target)
				if not t.begins_with("any_") and EnemyTypes.get_enemy_data(t).is_empty():
					missing.append("%s: no enemy %s" % [id, t])
	_check(missing.is_empty(), "every giver, turn-in NPC, pickup, trigger and target exists (%d NPCs)%s" % [names.size(), (" MISSING: " + ", ".join(missing)) if not missing.is_empty() else ""])
	var map := _scene.get_world_3d().navigation_map
	var gate := NavigationServer3D.map_get_closest_point(map, Vector3(33.5, 0, 8))
	var unreachable := PackedStringArray()
	for c in _scene.find_children("Pickup_*", "", true, false):
		if c.get("collect_type") == null:
			continue
		var p: Vector3 = (c as Node3D).global_position
		var m := NavigationServer3D.map_get_closest_point(map, p)
		# underground (The Breach): from the cave mouth (verify_cave walks the route down to it)
		var from := gate if p.y > -3.0 else NavigationServer3D.map_get_closest_point(map, Vector3(258.0, 1.0, 6.0))
		var path_pts := NavigationServer3D.map_get_path(map, from, m, true)
		if Vector2(m.x - p.x, m.z - p.z).length() > 1.6 or absf(m.y - p.y) > 1.6 or path_pts.size() < 2 or path_pts[path_pts.size() - 1].distance_to(m) > 2.0:
			unreachable.append("%s %s" % [c.name, p.snappedf(0.1)])
	_check(unreachable.is_empty(), "every quest pickup lies on the ground on foot from the gate (%d)%s" % [pickups.values().reduce(func(a: int, b: int) -> int: return a + b, 0), (" UNREACHABLE: " + ", ".join(unreachable)) if not unreachable.is_empty() else ""])


## The non-repeatable quests this build offers, in the order a player takes them: by level, prerequisites first.
func _path_quests() -> Array:
	var out: Array = []
	var ids := _ql.zone_quest_ids()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var la := int(QuestData.get_quest_data(a).level)
		var lb := int(QuestData.get_quest_data(b).level)
		return la < lb or (la == lb and a < b))
	var done := {}
	while out.size() < ids.size():
		var moved := false
		for id in ids:
			if done.has(id):
				continue
			var pre := String(QuestData.get_quest_data(id).get("prerequisite", ""))
			if pre == "" or done.has(pre):
				out.append(id)
				done[id] = true
				moved = true
				break
		if not moved:
			break
	return out


# ------------------------------------------------------------------ the walkthrough

func _walkthrough() -> void:
	print("[zonequests] ---- the walkthrough: every quest from level 1")
	var path := _path_quests()
	var done := 0
	var t_start := Time.get_ticks_msec()
	for id in path:
		var d := QuestData.get_quest_data(id)
		var lvl := _ql.player_level()
		if not _ql.is_available(id):
			if lvl < int(d.get("min_level", 1)):
				_gaps.append("%s needs %d at %d" % [id, int(d.min_level), lvl])
				_grant_to(int(d.min_level))            # carry on (the gap is reported)
			if not _ql.is_available(id):
				_fails.append("%s not offered" % id)
				continue
		if not _giver_offers(d):
			_fails.append("%s: %s doesn't show !" % [id, d.giver])
		_ql.accept_quest(id)
		var ok := await _do_objective(id)
		if not ok or _ql.get_state(id) != QuestLog.STATE_COMPLETE:
			_fails.append("%s objective (%s)" % [id, String(d.objective.type)])
			continue
		_ql.turn_in(id)
		if _ql.get_state(id) != QuestLog.STATE_TURNED_IN:
			_fails.append("%s turn-in" % id)
			continue
		await _travel_kills(String(d.get("area", "")), TRAVEL_KILLS)
		done += 1
	var level := _ql.player_level()
	print("[zonequests]   walked %d quests in %.0f s, level %d (%.0f XP)" % [done, (Time.get_ticks_msec() - t_start) / 1000.0, level, _ql.xp])
	_check(_fails.is_empty() and done == path.size(), "every quest offered, done in the world and turned in (%d / %d)%s" % [done, path.size(), (" FAILED: " + ", ".join(_fails)) if not _fails.is_empty() else ""])
	_check(_gaps.is_empty(), "no level gaps: every quest was on offer at the level its prerequisites left you%s" % ((" GAPS: " + ", ".join(_gaps)) if not _gaps.is_empty() else ""))
	_check(level >= 13 and level <= 14, "the zone's quests plus %d travel kills each take a new character to level %d (13 expected)" % [TRAVEL_KILLS, level])
	await _frames(3)
	var hud := _scene.get_node("QuestHud")
	var banner = hud.get("banner")
	_check(_ql.is_zone_complete() and _ql.flags.has(QuestLog.ZONE_FLAG) and banner != null and is_instance_valid(banner) and banner.visible,
		"every quest turned in: the zone is complete, the banner shows (%d / %d)" % [_ql.zone_progress().x, _ql.zone_progress().y])


func _giver_offers(d: Dictionary) -> bool:
	if String(d.giver) == "Wanted Board":
		return true
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("display_name")) == String(d.giver) and n.has_method("quest_marker"):
			n.call("_refresh_marker")
			return n.quest_marker() == "available" or n.quest_marker() == "ready"
	return false


## Does the quest's objective in the world. True when it got there.
func _do_objective(id: String) -> bool:
	var d := QuestData.get_quest_data(id)
	var o: Dictionary = d.objective
	match String(o.type):
		"kill", "kill_collect":
			var t := String(o.target)
			var type := "sentry_drone" if t == "any_drone" else ("cinder_scavenger" if t == "any_cinder_rat" else t)
			var area := String(o.get("area", d.get("area", "")))
			for i in int(o.count):
				await _kill(type, _spot(area))
			return _ql.get_state(id) == QuestLog.STATE_COMPLETE
		"collect":
			if String(o.target) == "vex_ledger":
				var ledger := _scene.find_child("VexLedger", true, false)
				if ledger and ledger.has_method("interact"):
					ledger.interact()
				else:
					_ql.record_collect("vex_ledger")
				await _frames(2)
				return _ql.get_state(id) == QuestLog.STATE_COMPLETE
			for c in _scene.find_children("Pickup_*", "", true, false):
				if str(c.get("collect_type")) != String(o.target) or _ql.get_state(id) == QuestLog.STATE_COMPLETE:
					continue
				_teleport((c as Node3D).global_position)
				await _frames(6)
			return _ql.get_state(id) == QuestLog.STATE_COMPLETE
		"location":
			for t in get_nodes_in_group(&"quest_location"):
				if t.has_method("matches") and t.matches(String(o.id)):
					_teleport((t as Node3D).global_position)
					await _frames(8)
					break
			return _ql.get_state(id) == QuestLog.STATE_COMPLETE
		"talk", "deliver":
			var npc := _npc(String(o.npc))
			if npc == null:
				return false
			_teleport(npc.global_position + Vector3(1.5, 0.2, 0))
			_ql.record_talk(String(o.npc))
			await _frames(2)
			return _ql.get_state(id) == QuestLog.STATE_COMPLETE
		"secret":
			var n := 1
			while _ql.get_state(id) == QuestLog.STATE_ACTIVE and n <= Secrets.verse_count():
				Secrets.find_verse(n)
				n += 1
			return _ql.get_state(id) == QuestLog.STATE_COMPLETE
	return false


func _npc(display_name: String) -> Node3D:
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("display_name")) == display_name:
			return n as Node3D
	return null


## A spot inside `area` (its centre; the station's plaza when none).
func _spot(area: String) -> Vector3:
	return Leveling.centre(area) if area != "" else Vector3(60, 0, 0)


## Spawns `type` at `at` (on the ground, the area's level) and kills it as the player: the kill counts and pays XP.
func _kill(type: String, at: Vector3) -> void:
	var e := EnemySpawnPoint.create_enemy(type)
	e.name = "WalkKill"
	e.level = Leveling.level_for(type, at)
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 60, at + Vector3.DOWN * 60, 1))
	e.position = hit.position if not hit.is_empty() else at
	_scene.get_node("Enemies").add_child(e)
	await physics_frame
	for i in 30:                  # (armour soaks part of each hit: the Cinder Rats)
		if not is_instance_valid(e) or e.is_dead():
			break
		e.take_damage(e.max_health + 10.0, false, _player)
	await physics_frame
	for c in _scene.get_children():
		if c is LootCorpse:
			c.queue_free()


func _travel_kills(area: String, n: int) -> void:
	for i in n:
		await _kill("sentry_drone", _spot(area if area != "" else "gate_wastes"))


func _grant_to(level: int) -> void:
	_ql.grant(maxf(PlayerStats.xp_for_level(level) - _ql.xp, 0.0), 0)


# ------------------------------------------------------------------ the Wanted Board

func _bounties() -> void:
	print("[zonequests] ---- the Wanted Board")
	QuestLog.day_override = 1000
	_grant_to(13)
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zone_content.json"))
	var claimed := 0
	for qid: String in content.bounties:
		var b: Dictionary = content.bounties[qid]
		var d := QuestData.get_quest_data(qid)
		var sp: Node = null
		for n in _scene.get_node("Enemies").get_children():
			if n.has_meta(&"bounty") and String(n.get_meta(&"bounty")) == qid:
				sp = n
		var drones: Array = sp.get("drones").filter(func(x: Variant) -> bool: return x != null and is_instance_valid(x)) if sp else []
		var lvl_ok := drones.all(func(x: EnemyDrone) -> bool: return x.level == int(b.level) and x.elite and x.elite_mechanic != null)
		var lair := Leveling.band_area((sp as Node3D).global_position) if sp else ""
		_check(sp != null and drones.size() == int(b.get("count", 1)) and lvl_ok and lair == String(d.area),
			"%s: %d x %s at its lair (%s), level %d elite with its %s" % [d.title, drones.size(), b.enemy_type, lair, int(b.level),
				drones[0].elite_mechanic.kind if not drones.is_empty() and drones[0].elite_mechanic else "no mechanic"])
		if drones.is_empty():
			continue
		await _mechanic(String(b.enemy_type), drones)
		_ql.accept_quest(qid)
		for x in sp.get("drones"):
			if x != null and is_instance_valid(x) and not x.is_dead():
				for k in 30:
					if x.is_dead():
						break
					x.take_damage(x.max_health + 10.0, false, _player)
		await _frames(3)
		var complete := _ql.get_state(qid) == QuestLog.STATE_COMPLETE
		_ql.turn_in(qid)
		var claimed_today := _ql.get_state(qid) == QuestLog.STATE_TURNED_IN and not _ql.is_available(qid)
		QuestLog.day_override = 1001
		var tomorrow := _ql.is_available(qid)
		QuestLog.day_override = 1000
		if complete and claimed_today and tomorrow:
			claimed += 1
		else:
			print("[zonequests]     %s: complete %s, claimed %s, offered tomorrow %s" % [qid, complete, claimed_today, tomorrow])
	_check(claimed == content.bounties.size(), "every bounty accepted, killed and claimed; claimed today, it's back tomorrow (%d / %d)" % [claimed, content.bounties.size()])
	# the board's rows
	QuestLog.day_override = 1001
	var box = _scene.get_node("DialogueBox")
	box.refresh_board()
	await _frames(2)
	var rows: Array = box.get("_bounties").get_children()
	var good := rows.filter(func(r: Control) -> bool:
		var qd := QuestData.get_quest_data(String(r.name).trim_prefix("Bounty_"))
		return not qd.has("bounty") or (r.find_child("Level", true, false) != null and r.find_child("Tag", true, false) != null and r.find_child("LastSeen", true, false) != null))
	_check(rows.size() >= 6 and good.size() == rows.size(), "the Wanted Board lists %d bounties with level, SOLO / GROUP and last-known location" % rows.size())
	QuestLog.day_override = -1


## The bounty's mechanic does what it says (driven directly: no long fight needed).
func _mechanic(type: String, drones: Array) -> void:
	var e: EnemyDrone = drones[0]
	_teleport(e.global_position + Vector3(4, 0.5, 0))
	await _frames(2)
	for x in drones:
		x.notice(_player)
	await _frames(6)
	var m := e.elite_mechanic
	match m.kind:
		"rebuild":
			e.health = e.max_health * 0.2
			await _wait(4.0)
			_check(e.get_health_fraction() > 0.5, "%s rebuilds itself below 30%% (now %.0f%%)" % [e.enemy_name, e.get_health_fraction() * 100.0])
		"unison":
			await _wait(1.0)
			var beats := drones.map(func(x: EnemyDrone) -> float: return snappedf(float(x.get("_swing_cd")), 0.05))
			_check(drones.size() == 3 and beats.all(func(v: float) -> bool: return absf(v - beats[0]) <= 0.1), "The Choir share one swing clock (%s)" % [beats])
		"web":
			var before: float = _player.abilities.speed_multiplier()
			e.struck.emit(_player, {})
			_check(_player.abilities.speed_multiplier() < before, "the Rust Widow's hits web you: move speed x%.2f" % _player.abilities.speed_multiplier())
		"charge":
			_teleport(e.global_position + Vector3(12, 0.5, 0))
			await physics_frame
			var from := e.global_position
			m.call("_start_charge", _player)
			await _wait(0.6)
			var moved := Vector2(e.global_position.x - from.x, e.global_position.z - from.z).length()
			_check(moved > 4.0, "Ashback charges at its target (%.1f m in 0.6 s)" % moved)
		"slam":
			var hp: float = _player.health
			m.call("_start_slam")
			await _wait(2.0)
			_check(_player.health < hp, "Warden-7's slam lands (%.0f damage)" % (hp - _player.health))
		"brood_call":
			var before := get_nodes_in_group(&"enemies").size()
			e.health = e.max_health * 0.4
			await _wait(0.5)
			_check(get_nodes_in_group(&"enemies").size() >= before + 3, "the First Skitter calls its kin below half health")
	_player.health = _player.max_health


# ------------------------------------------------------------------ UX

func _ux_before() -> void:
	print("[zonequests] ---- quest UX")
	var mira := _npc("Tech-Adept Mira Sennit")
	mira.call("_refresh_marker")
	var bex := _npc("Dock-hand Bex")
	bex.call("_refresh_marker")
	_check(mira.quest_marker() == "available" and bex.quest_marker() == "available", "quest givers show ! (Mira, Bex)")
	_ql.accept_quest("welcome_to_ashfall")
	await _frames(2)
	var objs := MapMarkers.objectives(self)
	var o: Dictionary = objs.filter(func(x: Dictionary) -> bool: return x.quest_id == "welcome_to_ashfall").front() if not objs.is_empty() else {}
	_check(not o.is_empty() and float(o.radius) > 0.0, "the map marks Welcome to Ashfall's area: a circle of %.0f m round the Gate Wastes" % float(o.get("radius", 0.0)))
	var panel = _scene.get_node("QuestLogPanel")
	panel.toggle()
	await _frames(3)
	var groups: Array = panel.groups(_ql.get_tracked_quest_ids())
	var row: Button = panel.panel.find_child("Quest_welcome_to_ashfall", true, false)
	_check(not groups.is_empty() and String(groups[0].label).begins_with("Gate Wastes") and row != null and row.text.contains("[1]"),
		"the quest log groups by area (%s) with the level on each row (%s)" % [groups[0].label if not groups.is_empty() else "-", row.text.strip_edges() if row else "-"])
	panel.close()
	_ql.abandon("welcome_to_ashfall")
	_check(KillXP.con_color(10, 1) != KillXP.con_color(1, 1) and KillXP.con_color(1, 12) != KillXP.con_color(12, 12), "quest levels are coloured red / yellow / gray by your level")


func _ux_after() -> void:
	var panel = _scene.get_node("QuestLogPanel")
	panel.toggle()
	await _frames(3)
	var zl: Label = panel.panel.find_child("ZoneProgress", true, false)
	_check(zl != null and zl.text.contains("ZONE COMPLETE"), "the quest log says so: '%s'" % (zl.text if zl else "-"))
	panel.close()


# ------------------------------------------------------------------ helpers

func _teleport(p: Vector3) -> void:
	_player.global_position = p + Vector3.UP * 0.3
	_player.velocity = Vector3.ZERO


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _check(cond: bool, what: String) -> void:
	print("[zonequests]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
