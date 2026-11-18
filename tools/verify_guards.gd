extends SceneTree
## Ashfall Security (scripts/npc/guard_3d.gd) in outpost_test.tscn:
##  - every [Guard_*] roster section spawned as a Guard3D: posts at their GuardPost_* empties, patrols on their wall's
##    walkway; all in the shared uniform ([uniform.security]: the security armour, trousers, duty belt; on v7 the pack's
##    Rifleman fatigues and pouches) with a helmet, holding the security
##    carbine (a HoldPoseModifier prop: slung at a post, low ready on patrol), the "<Ashfall Security>" subtitle;
##    small variations: both body types, several faces (as worn: face type, beard, scar, eyewear, skin), both helmets,
##    some with the radio pack
##  - patrols walk: a few seconds later each has moved along its route, still on the walkway line at deck height
##  - greetings: walking up to a post guard gets a salute, passing a patrol a nod; talking (F) gives a line from the
##    shared Guard dialogue
##  - gate defence: a hostile mob outside the east gate is shot at (the carbine shouldered, tracer shots, the mob loses
##    health and turns on the guard; killed without loot), a mob far from every gate is left alone, and with
##    Guard3D.stand_down nobody fires
## Run: godot --headless --path . -s res://tools/verify_guards.gd

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _spawner: NpcSpawner


func _initialize() -> void:
	if not TestEnv.start(self, "verify_guards"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 15:
		await physics_frame
	_player = _scene.get_node("TestPlayer3D")
	_spawner = _scene.get_node("Npcs")
	var outpost := _scene.get_node("Outpost")
	var cfg := CharacterCatalog.config()
	var ids: Array[String] = []
	for s in cfg.get_sections():
		if s.begins_with("Guard_"):
			ids.append(s)
	_check(ids.size() >= 10, "the roster has %d guards" % ids.size())
	var guards: Array[Guard3D] = []
	var bodies := {}
	var heads := {}
	var helmets := {}
	var radios := 0
	for id in ids:
		var g := _spawner.spawned.get(id) as Guard3D
		if g == null:
			_check(false, "%s spawned as a Guard3D" % id)
			continue
		guards.append(g)
		var app := CharacterBuilder.appearance_of(g.get_node("Visual/Model"))
		var b := app.body_type
		var p := b.substr(0, 1)
		bodies[b] = true
		# (a face as worn: the face type, beard, scar, eyewear and skin -- v7 has one human face type per frame)
		heads["%s|%s|%s|%s|%s" % [app.head, app.facial_hair, app.scar, app.eyewear, app.skin_tone]] = true
		var acc: Array = app.accessories
		var helmet := ""
		for a in acc:
			if String(a).contains("npc_guard_helmet"):
				helmet = String(a).trim_prefix(p + "_")
		helmets[helmet] = true
		if acc.has(p + "_npc_guard_radio"):
			radios += 1
		# (the uniform as the roster gives it for the bodies in use: [uniform.security] <body>, or <body>_v7 on v7 -- the
		# pack's Rifleman fatigues and pouches)
		var kit: Dictionary = cfg.get_value("uniform.security", app.body_type + "_" + CharacterParts.version(),
			cfg.get_value("uniform.security", app.body_type, {}))
		var uniform: bool = app.torso == String(kit.get("torso", "")) and app.legs == String(kit.get("legs", "")) 			and (kit.get("accessories", []) as Array).all(func(a: String) -> bool: return acc.has(a)) 			and (not kit.has("waist") or app.waist == String(kit.waist))
		var prop := g.hold_pose != null and g.hold_pose.prop != null and g.hold_pose.socket_global("Socket_Muzzle") != Vector3.INF
		var sub := g.get_node_or_null("Plates/Subtitle") as Label3D
		var where := ""
		var placed := false
		if g.mode == Guard3D.Mode.POST:
			var m := outpost.find_child(String(cfg.get_value(id, "post")), true, false) as Node3D
			if m == null:                                    # (the field hubs' gate posts are in the zone)
				m = _scene.get_node("Zone").find_child(String(cfg.get_value(id, "post")), true, false) as Node3D
			placed = m != null and g.global_position.distance_to(m.global_position) < 0.05
			where = "post"
		else:
			placed = g.patrol.size() >= 2 and absf(g.global_position.y - 3.2) < 0.4
			where = "patrol (%d points)" % g.patrol.size()
		var hold := g.current_hold()
		var hold_ok := hold == ("rifle_slung" if g.mode == Guard3D.Mode.POST else "rifle_ready")
		_check(uniform and helmet != "" and prop and placed and hold_ok and sub != null and sub.text == String(cfg.get_value(id, "subtitle", "<Ashfall Security>")),
			"%s (%s): %s, uniform=%s helmet=%s carbine=%s hold=%s placed=%s" % [id, g.display_name, where, uniform, helmet, prop, hold, placed])
	_check(bodies.size() == 2 and heads.size() >= 4 and helmets.size() == 2 and radios >= 2 and radios < guards.size(),
		"variations: body types %s, %d faces, helmets %s, %d with the radio pack" % [bodies.keys(), heads.size(), helmets.keys(), radios])

	# ---- patrols walk the walkway
	_player.global_position = Vector3(-3, 0.1, -3)       # (in the plaza, away from every guard)
	var start := {}
	for g in guards:
		if g.mode == Guard3D.Mode.PATROL:
			start[g] = g.global_position
	for i in 300:
		await physics_frame
	for g: Guard3D in start:
		var moved: float = (g.global_position - start[g] as Vector3).length()
		var off := _off_route(g)
		_check(moved > 4.0 and off < 0.3 and absf(g.global_position.y - 3.2) < 0.4 and g.current_animation() == "Walk",
			"%s walked %.1f m along its route (off the line %.2f m, y %.2f, clip %s)" % [g.npc_id, moved, off, g.global_position.y, g.current_animation()])

	# ---- greetings
	var post := _spawner.spawned.get("Guard_East_Gate") as Guard3D
	var front := -post.global_basis.z
	_player.global_position = post.global_position + front * 3.2 + Vector3.UP * 0.05
	var saluted := false
	for i in 40:
		await physics_frame
		saluted = saluted or post.hold_pose.current_gesture() == "salute"
	_check(saluted, "walking up to %s gets a salute" % post.display_name)
	var pat := _spawner.spawned.get("Guard_Patrol_East") as Guard3D
	_player.global_position = Vector3(-3, 0.1, -3)
	for i in 5:
		await physics_frame
	var nodded := false
	for i in 60:
		_player.global_position = pat.global_position + Vector3(0, 0, -2.5) + Vector3.UP * 0.05
		_player.velocity = Vector3.ZERO
		await physics_frame
		nodded = nodded or pat.hold_pose.current_gesture() == "nod"
	_check(nodded, "passing %s on the walkway gets a nod" % pat.display_name)

	# ---- flavour lines
	var box = _scene.get_node("DialogueBox")
	_player.global_position = post.global_position + front * 2.0 + Vector3.UP * 0.05
	for i in 5:
		await physics_frame
	post.interact()
	for i in 5:
		await process_frame
	var pool: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/npc_dialogue.json")) as Dictionary).Guard.repeat_one_of
	_check(box.is_open() and pool.has(box.current_text()) and box.get_node("Root/Panel/Info/NameLabel").text == post.display_name,
		"talking to a guard: \"%s\"" % box.current_text())
	box._close()
	_player.global_position = Vector3(-3, 0.1, -3)

	# ---- gate defence
	var gate := outpost.find_child("GuardPost_East_Gate", true, false) as Node3D
	var mob := await _spawn("sentry_drone", Vector3(40, 0, 6.5))
	var hp0 := mob.health
	var fired0 := post.shots_fired + pat.shots_fired
	var aimed := false
	var threat := false
	var dead := false
	for i in 900:
		await physics_frame
		if not is_instance_valid(mob) or mob.is_dead():
			dead = true
			break
		aimed = aimed or post.current_hold() == "rifle_aim" or pat.current_hold() == "rifle_aim"
		threat = threat or mob.has_threat_on(post) or mob.has_threat_on(pat)
	var fired := post.shots_fired + pat.shots_fired - fired0
	var loot := get_nodes_in_group(&"loot").filter(func(c: Node) -> bool: return c.has_method("has_loot") and c.has_loot())
	_check(fired > 0 and aimed and threat and dead and loot.is_empty(),
		"a sentry %.0f m outside the east gate: %d shots, shouldered=%s, it turned on the guards=%s, down=%s (hp %.0f at first), no loot=%s" % [
		Vector2(40 - gate.global_position.x, 6.5 - gate.global_position.z).length(), fired, aimed, threat, dead, hp0, loot.is_empty()])
	await _wait(120)
	var calm := guards.all(func(g: Guard3D) -> bool: return not g.in_combat())
	_check(calm and post.current_hold() == "rifle_slung" and pat.current_hold() == "rifle_ready", "afterwards the guards stand down (holds back to slung / low ready)")

	var far_mob := await _spawn("sentry_drone", Vector3(-60, 0, -30))
	var shots := _total_shots(guards)
	await _wait(240)
	_check(_total_shots(guards) == shots and is_instance_valid(far_mob) and far_mob.health == far_mob.max_health,
		"a mob far from every gate is left alone")
	far_mob.queue_free()

	Guard3D.stand_down = true
	var mob2 := await _spawn("sentry_drone", Vector3(40, 0, 6.5))
	shots = _total_shots(guards)
	await _wait(240)
	_check(_total_shots(guards) == shots and is_instance_valid(mob2) and mob2.health == mob2.max_health, "with stand_down nobody fires")
	Guard3D.stand_down = false
	mob2.queue_free()

	print("[guards] all ok: ", _ok)
	QuestLog.instance().reset()
	quit(0 if _ok else 1)


func _total_shots(guards: Array[Guard3D]) -> int:
	var n := 0
	for g in guards:
		n += g.shots_fired
	return n


## Distance from the guard to the nearest segment of its route (flat).
func _off_route(g: Guard3D) -> float:
	var best := INF
	var p := Vector2(g.global_position.x, g.global_position.z)
	for i in g.patrol.size() - 1:
		var a := Vector2(g.patrol[i].x, g.patrol[i].z)
		var b := Vector2(g.patrol[i + 1].x, g.patrol[i + 1].z)
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


func _spawn(type: String, at: Vector3) -> EnemyDrone:
	var e := EnemySpawnPoint.create_enemy(type)
	e.name = "Guards_%s_%d" % [type, randi() % 100000]
	e.level = int(EnemyTypes.get_enemy_data(type).get("level", 1))
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 40, at + Vector3.DOWN * 40, 1)
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(q)
	e.position = hit.position if not hit.is_empty() else at
	_scene.get_node("Enemies").add_child(e)
	await physics_frame
	return e


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _check(cond: bool, what: String) -> void:
	print("[guards]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
