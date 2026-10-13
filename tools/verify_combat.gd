extends SceneTree
## Combat end-to-end check (headless): godot --headless --path . -s res://tools/verify_combat.gd
## Runs at 3x game speed with its own save file (deleted afterwards). Covers: drone camps spawn / patrol on the
## navigation map, Tab targeting, right-click select + auto-attack, Rail Shot (key 1) + cooldown, aggro + social
## aggro, chase on a nav path, drone attacks + player damage, floating numbers, shoot animation, kills ->
## Mira's "Welcome to Ashfall" credit + XP / Credits, drone respawn, leash + reset, player death -> respawn at gate.

const SAVE := "user://verify_combat_save.json"
const SPEED := 3.0

var _ok := true
var _scene: Node3D
var _player  # the player (dynamic: health, abilities, stats...)
var _ql: QuestLog
var _tgt: Targeting


func _initialize() -> void:
	QuestLog.save_path = SAVE
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	# quick respawns for the test
	for sp in _scene.get_node("Enemies").get_children():
		sp.set("respawn_time", 4.0)      # (only spawn points exist before the scene runs)
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	_tgt = Targeting.instance()
	for i in 30:
		await physics_frame
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	Engine.time_scale = SPEED

	print("[combat] ---- setup")
	var drones := _drones().filter(func(d: EnemyDrone) -> bool: return not d.ground)    # the cavern's Brood: verify_cave.gd
	var counts := {}
	for d in drones:
		counts[d.enemy_type] = int(counts.get(d.enemy_type, 0)) + 1
	_check(drones.size() == 33 and counts.get("sentry_drone", 0) == 19 and counts.get("gun_drone", 0) == 13 and counts.get("heavy_drone", 0) == 1,
		"33 drones spawned (3 starter camps + 15 zone camps): %s" % counts)
	var map := _scene.get_world_3d().navigation_map
	_check(NavigationServer3D.map_get_iteration_id(map) > 0, "navigation map active (NavigationRegion3D)")
	_check(_player.get_node("Visual/Model").find_child("Held_pistol", true, false) != null, "player holds the pistol (BoneAttachment3D)")
	var north := _camp("Camp_NorthWreck_Sentries")
	var start := {}
	for d in north:
		start[d] = d.global_position
	await _wait(4.0)
	var moved := north.filter(func(d: EnemyDrone) -> bool: return d.global_position.distance_to(start[d]) > 0.3).size()
	_check(north.all(func(d: EnemyDrone) -> bool: return d.state == EnemyDrone.State.IDLE) and moved >= 2,
		"camp idles and patrols (%d/3 moved)" % moved)

	_ql.accept_quest("welcome_to_ashfall")

	print("[combat] ---- targeting")
	# pin the north camp at its spawn points for the targeting / attack checks (wandering drones drift into aggro range
	# of the road, behind the wreck, or out of each other's social-aggro radius), then stand clear of aggro range
	for d: EnemyDrone in north:
		d.set("_wander_target", d.spawn_position)
		d.set("_wander_timer", 1e6)
	await _wait(3.0)
	var stand := Vector3(60, 0, 6)
	while north.any(func(d: EnemyDrone) -> bool: return MapMarkers.flat(d.global_position).distance_to(MapMarkers.flat(stand)) < d.aggro_radius + 1.5):
		stand.z -= 0.5
	_teleport(stand)
	await _wait(0.5)
	var nearest: EnemyDrone = null           # at the moment of the key press (camp drones keep wandering)
	for d in _drones():
		if nearest == null or d.global_position.distance_to(_player.global_position) < nearest.global_position.distance_to(_player.global_position):
			nearest = d
	_key(KEY_TAB)
	await _wait(0.1)
	var first: Node = _tgt.current_target
	_check(first != null and first == nearest, "Tab selects the nearest drone (%s)" % (first.name if first else "none"))
	_key(KEY_TAB)
	await _wait(0.1)
	_check(_tgt.current_target != null and _tgt.current_target != first, "Tab again cycles to another drone")
	var hud = _scene.get_node("CombatHud")
	var frame_text: String = hud.target_frame_text()
	_check(frame_text.begins_with("Sentry Drone [L1]"), "target frame: '%s'" % frame_text)
	_check(hud._t_level.get_theme_color("font_color") == DifficultyColors.COLOR_EVEN, "level 1 vs level 1 shows the even (yellow) colour")

	print("[combat] ---- right-click attack")
	# a pinned camp drone in line of sight from the road (the wreck hides some of them)
	var victim: EnemyDrone = null
	var social := float(EnemyTypes.get_value("social_aggro_radius", 8.3))
	for d: EnemyDrone in north:
		if _player.abilities.has_line_of_sight(d):
			victim = d
			break
	_check(victim != null, "a north-camp drone in line of sight from the road")
	if victim == null:
		victim = north[0]
	_tgt.clear_target()
	await _aim_camera_at(victim)
	var cam: Camera3D = _player.get_node("CameraPivot/SpringArm3D/Camera3D")
	var screen := cam.unproject_position(victim.aim_point())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var under_cursor := _tgt.pick(cam, screen)      # a wandering camp mate can drift into the line of fire
	var at_click := {}                                # camp positions when the attack starts (they keep wandering)
	for d: EnemyDrone in north:
		at_click[d] = d.global_position
	_mouse(MOUSE_BUTTON_RIGHT, root.get_final_transform() * screen)     # viewport -> window pixels (canvas_items stretch)
	await _wait(0.1)
	_check(under_cursor != null and _tgt.current_target == under_cursor and _player.abilities.auto_attack_enabled,
		"right-click on a drone selects it and starts auto-attack (clicked %s -> %s)" % [screen.round(), under_cursor.name if under_cursor else "nothing"])
	if under_cursor is EnemyDrone:
		victim = under_cursor
	if _tgt.current_target != victim:
		_tgt.select_target(victim)
		_player.abilities.start_auto_attack()
	var hp0: float = _player.health
	# the camp mates well inside the social-aggro radius when the attack started are the ones that must join
	var in_range: Array[EnemyDrone] = []
	for d: EnemyDrone in north:
		if d != victim and at_click.has(victim) and (at_click[d] as Vector3).distance_to(at_click[victim]) <= social:
			in_range.append(d)
	await _wait(1.0)
	_check(victim.state == EnemyDrone.State.AGGRO, "the hit drone aggros")
	var joined := not in_range.is_empty()
	var report := PackedStringArray()
	for d: EnemyDrone in north:
		report.append("%s %.1fm" % [EnemyDrone.State.keys()[d.state], d.global_position.distance_to(victim.global_position)])
	for d in in_range:
		joined = joined and d.state == EnemyDrone.State.AGGRO
	_check(joined, "camp mates within %.1f m join (social aggro): %s" % [social, ", ".join(report)])
	_check(FloatingText3D.spawned_total > 0, "floating damage numbers spawn (%d so far)" % FloatingText3D.spawned_total)
	_key(KEY_1)                                   # Rail Shot
	await _wait(0.15)
	_check(_player.abilities.cooldowns[0] > 0.0, "Rail Shot fired, %.1f s cooldown" % _player.abilities.cooldowns[0])
	_check(bool(_player.get_node("Visual/AnimationTree").get("parameters/shoot/active")), "shoot animation playing (Gun_Shoot / Run_Shoot one-shot)")
	var path_len := 0
	for t in 40:
		await _wait(0.1)
		for d in north:
			if is_instance_valid(d) and d.state == EnemyDrone.State.AGGRO:
				path_len = maxi(path_len, d.nav_path.size())
	_check(path_len >= 2, "drones chase on a navigation path (%d points)" % path_len)
	for i in 50:                                   # sentries close 11 m at 2.1 m/s before they can strike
		if _player.health < hp0:
			break
		await _wait(0.2)
	_check(_player.health < hp0, "drones close in and hit the player (%.0f -> %.0f)" % [hp0, _player.health])

	print("[combat] ---- kills -> quest credit")
	_player.max_health = 5000.0                    # test buff: survive the whole camp
	_player.heal(5000.0)
	var killed := 0
	var xp0: float = _ql.xp
	var credits0: int = _ql.credits
	for attempt in 120:
		if killed >= 5:
			break
		if _tgt.current_target == null:
			_key(KEY_TAB)
			await _wait(0.05)
			var t: Node = _tgt.current_target
			if t == null or t.enemy_type != "sentry_drone":
				_teleport(_nearest_sentry_spot())
				await _wait(0.5)
				continue
			_player.abilities.start_auto_attack()
		if killed >= 1:
			_player.abilities.weapon["weapon_damage"] = 400.0    # first kill is legit; speed up the rest
		var before := _ql.get_progress("welcome_to_ashfall")
		await _wait(0.5)
		killed = _ql.get_progress("welcome_to_ashfall")
		if killed > before:
			print("[combat]   kill %d/5" % killed)
	_check(_ql.get_state("welcome_to_ashfall") == QuestLog.STATE_COMPLETE, "5 Sentry kills complete Welcome to Ashfall (%d/5)" % killed)
	_check(_ql.xp > xp0 and _ql.credits > credits0, "kills grant XP (+%.0f) and Credits (+%d)" % [_ql.xp - xp0, _ql.credits - credits0])
	_player.abilities.weapon["weapon_damage"] = 7.0
	_player.abilities.stop_auto_attack()
	_tgt.clear_target()

	print("[combat] ---- respawn of dead drones")
	_teleport(Vector3(33.5, 0, 8))
	for d in _drones():
		d.drop_aggro_on(_player)
	await _wait(6.0)
	var alive := 0
	var slots := 0
	for sp in _scene.get_node("Enemies").get_children():
		if sp is EnemySpawnPoint:
			alive += sp.alive_count()
			slots += sp.count
	_check(alive == slots and slots == 38, "all camps refilled after respawn_time (%d/%d alive; 33 drones + 5 Brood)" % [alive, slots])

	print("[combat] ---- leash + reset")
	var supply: Array = _camp("Camp_SupplyCamp_1_Gun")
	var gun: EnemyDrone = supply[0]
	_player.max_health = 100000.0           # the whole Supply Camp joins in (social aggro); this part tests the leash
	_player.health = 100000.0
	_teleport(gun.spawn_position + Vector3(-18, 0, 0))
	await _wait(0.3)
	_tgt.select_target(gun)
	_player.abilities.start_auto_attack()
	await _wait(3.5)
	_check(gun.state == EnemyDrone.State.AGGRO and gun.health < gun.max_health, "Gun Drone engaged and damaged (%.0f/%.0f)" % [gun.health, gun.max_health])
	_player.abilities.stop_auto_attack()
	_tgt.clear_target()
	for d in _drones():
		if d != gun:
			d.drop_aggro_on(_player)
	_teleport(gun.spawn_position + Vector3(-10, 0, 60))    # beyond its 41.7 m leash, away from other camps
	var reset := false
	for i in 80:
		await _wait(0.25)
		if gun.state == EnemyDrone.State.IDLE:
			reset = true
			break
	_check(reset and gun.health == gun.max_health and gun.threat_table.is_empty(),
		"pulled past the leash: it returns home, heals to full and resets (state %s, %.0f/%.0f)" % [EnemyDrone.State.keys()[gun.state], gun.health, gun.max_health])

	print("[combat] ---- player death -> respawn at gate")
	_player.max_health = _player.stats.max_health
	_player.health = 3.0
	var heavy: EnemyDrone = _camp("Camp_Foundry_1_Heavy")[0]
	_teleport(heavy.global_position + Vector3(-3, 0, 0))
	var died := false
	for i in 60:
		await _wait(0.1)
		if _player.is_dead():
			died = true
			break
	_check(died, "the Heavy Drone kills a 3 HP player")
	await _wait(0.4)
	_check(heavy.state != EnemyDrone.State.AGGRO, "drones drop aggro on a dead player")
	await _wait(_player.respawn_delay + 0.5)
	var gate := _scene.get_node("PlayerSpawn_Gate") as Node3D
	_check(not _player.is_dead() and _player.global_position.distance_to(gate.global_position) < 1.5 and _player.health == _player.max_health,
		"respawned at the gate with full health (%.1f m from the marker, %.0f HP)" % [_player.global_position.distance_to(gate.global_position), _player.health])

	Engine.time_scale = 1.0
	_ql.reset()
	print("[combat] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ helpers

func _drones() -> Array:
	return get_nodes_in_group(&"enemies").filter(func(n: Node) -> bool: return n is EnemyDrone)


func _camp(camp_name: String) -> Array:
	var sp = _scene.get_node("Enemies/" + camp_name)
	return sp.drones.filter(func(d: Variant) -> bool: return d != null and is_instance_valid(d))


func _nearest_sentry_spot() -> Vector3:
	var best: EnemyDrone = null
	for d in _drones():
		if d.enemy_type == "sentry_drone" and (best == null or d.global_position.distance_to(_player.global_position) < best.global_position.distance_to(_player.global_position)):
			best = d
	return best.global_position + Vector3(-8, 0, 0) if best else Vector3(60, 0, 6)


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -20, p.z), 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO


func _aim_camera_at(target: Node3D) -> void:
	var to: Vector3 = (target.global_position - _player.global_position) * Vector3(1, 0, 1)
	(_player.get_node("CameraPivot") as Node3D).global_rotation.y = atan2(-to.x, -to.z)
	(_player.get_node("CameraPivot/SpringArm3D") as Node3D).rotation.x = deg_to_rad(-8.0)
	await _wait(0.1)


func _floating_count() -> int:
	return get_nodes_in_group(&"floating_text").size()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout     # scaled by Engine.time_scale


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _mouse(button: MouseButton, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = pos
	ev.global_position = pos
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)


func _check(cond: bool, what: String) -> void:
	print("[combat]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
