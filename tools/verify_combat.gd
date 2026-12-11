extends SceneTree
## Combat end-to-end check (headless): godot --headless --path . -s res://tools/verify_combat.gd
## Runs at 3x game speed with its own save file (deleted afterwards). Covers: drone camps spawn / patrol on the
## navigation map, Tab targeting, right-click select + auto-attack, Rail Shot (key 1) + cooldown, aggro + social
## aggro, chase on a nav path, drone attacks + player damage, floating numbers, shoot animation, kills ->
## Mira's "Welcome to Ashfall" credit + XP, lootable corpses (sparkle, right-click -> loot window, Loot all -> Credits
## and items in the bags, the emptied corpse fades), the bags (B), drone respawn, leash + reset, player death ->
## release to the nearest med-station, the medic's resurrection. Also the free cursor: right-button drag turns camera + character, left-button drag orbits the
## camera alone, both buttons run forward, the cursor comes back.

const SAVE := "user://test_runs/verify_combat/save.json"
const SPEED := 3.0

var _ok := true
var _scene: Node3D
var _player  # the player (dynamic: health, abilities, stats...)
var _ql: QuestLog
var _tgt: Targeting


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_combat"):
		return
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
	# the quest + starter camps (the cavern's Brood: verify_cave.gd; the wild mobs: verify_zone.gd)
	var drones := _drones().filter(func(d: EnemyDrone) -> bool: return not d.ground and not String(d.name).begins_with("Wild_") 			and not EnemyTypes.get_enemy_data(d.enemy_type).get("bounty", false))
	var counts := {}
	for d in drones:
		counts[d.enemy_type] = int(counts.get(d.enemy_type, 0)) + 1
	_check(drones.size() == 57 and counts.get("sentry_drone", 0) == 32 and counts.get("gun_drone", 0) == 24 and counts.get("heavy_drone", 0) == 1,
		"57 drones spawned (3 starter camps, 15 zone camps, the quests' camps; data/zone_content.json): %s" % counts)
	var map := _scene.get_world_3d().navigation_map
	_check(NavigationServer3D.map_get_iteration_id(map) > 0, "navigation map active (NavigationRegion3D)")
	_drone_rigs()
	_check(_player.get_node("Visual/Model").find_child("Held_scrap_pistol", true, false) != null, "player holds the Scrap Pistol (gear catalog model on a BoneAttachment3D)")
	var north := _camp("Camp_NorthWreck_Sentries")
	var start := {}
	for d in north:
		start[d] = d.global_position
	await _wait(4.0)
	var moved := north.filter(func(d: EnemyDrone) -> bool: return d.global_position.distance_to(start[d]) > 0.3).size()
	_check(north.all(func(d: EnemyDrone) -> bool: return d.state == EnemyDrone.State.IDLE) and moved >= 2,
		"camp idles and patrols (%d/3 moved)" % moved)

	print("[combat] ---- free cursor (WoW-style mouse)")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the cursor is free by default")
	var pivot: Node3D = _player.get_node("CameraPivot")
	var visual: Node3D = _player.get_node("Visual")
	var spot := Vector2(700, 400)
	_tgt.clear_target()
	var yaw0 := pivot.global_rotation.y
	_button(MOUSE_BUTTON_RIGHT, true, spot)
	for i in 4:
		_motion(Vector2(60, 0))
	await _wait(0.6)
	var turning: bool = _player.is_mouse_turning()
	var yaw1 := pivot.global_rotation.y
	var face_err := rad_to_deg(absf(angle_difference(visual.global_rotation.y, yaw1)))
	_button(MOUSE_BUTTON_RIGHT, false, spot)
	await _wait(0.1)
	_check(turning and absf(angle_difference(yaw0, yaw1)) > 0.3 and face_err < 12.0 and not _player.is_mouse_turning()
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and _tgt.current_target == null,
		"right-button drag turns the camera (%.0f deg) and the character with it (%.0f deg off), then frees the cursor; a drag is no click"
			% [rad_to_deg(angle_difference(yaw0, yaw1)), face_err])
	var heading := -visual.global_basis.z * Vector3(1, 0, 1)
	_button(MOUSE_BUTTON_LEFT, true, spot)
	for i in 6:
		_motion(Vector2(60, 0))
	await _wait(0.3)
	var orbited := absf(angle_difference(yaw1, pivot.global_rotation.y))
	var p0: Vector3 = _player.global_position
	Input.action_press("move_up")
	await _wait(0.8)
	Input.action_release("move_up")
	var walked: Vector3 = (_player.global_position - p0) * Vector3(1, 0, 1)
	_button(MOUSE_BUTTON_LEFT, false, spot)
	await _wait(0.3)
	_check(orbited > 0.3 and walked.length() > 0.5 and walked.normalized().dot(heading.normalized()) > 0.9,
		"left-button drag orbits the camera (%.0f deg) without turning the character: W still runs along its heading (dot %.2f)"
			% [rad_to_deg(orbited), walked.normalized().dot(heading.normalized())])
	var cam_fwd := -pivot.global_basis.z * Vector3(1, 0, 1)
	p0 = _player.global_position
	_button(MOUSE_BUTTON_RIGHT, true, spot)
	_button(MOUSE_BUTTON_LEFT, true, spot)
	await _wait(0.8)
	walked = (_player.global_position - p0) * Vector3(1, 0, 1)
	_button(MOUSE_BUTTON_LEFT, false, spot)
	_button(MOUSE_BUTTON_RIGHT, false, spot)
	await _wait(0.3)
	_check(walked.length() > 0.5 and walked.normalized().dot(cam_fwd.normalized()) > 0.9 and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
		"both buttons held run forward (%.1f m, dot %.2f)" % [walked.length(), walked.normalized().dot(cam_fwd.normalized())])
	_teleport(Vector3(33.5, 0, 8))

	_ql.accept_quest("welcome_to_ashfall")

	print("[combat] ---- targeting")
	# pin the north camp at its spawn points for the targeting / attack checks (wandering drones drift into aggro range
	# of the road, behind the wreck, or out of each other's social-aggro radius), then stand clear of aggro range
	for d: EnemyDrone in north:
		d.set("_wander_target", d.spawn_position)
		d.set("_wander_timer", 1e6)
	await _wait(3.0)
	var camp_c := (_scene.get_node("Enemies/Camp_NorthWreck_Sentries") as Node3D).global_position * Vector3(1, 0, 1)
	var away := (Vector3(camp_c.x, 0, 7.0) - camp_c).normalized()       # from the camp towards the main road
	var stand := camp_c + away * 12.0
	while north.any(func(d: EnemyDrone) -> bool: return MapMarkers.flat(d.global_position).distance_to(MapMarkers.flat(stand)) < d.aggro_radius + 1.5):
		stand += away * 0.5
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
	# Rail Shot has a 1 s cast that damage interrupts: hold the camp still for it (casting: verify_abilities.gd)
	for d: EnemyDrone in north:
		if is_instance_valid(d):
			d.apply_freeze(1.6)
	await _wait(0.2)
	var why: Array[String] = []
	var warn_cb := func(t: String) -> void: why.append("warning '%s'" % t)
	var int_cb := func(_a: Ability, r: String) -> void: why.append("interrupted '%s'" % r)
	_player.abilities.combat_warning.connect(warn_cb)
	_player.abilities.cast_interrupted.connect(int_cb)
	var hp_cast: float = _player.health
	var pos_cast: Vector3 = _player.global_position
	_key(KEY_2)                                   # Rail Shot
	await _wait(0.1)
	var casting: bool = _player.abilities.is_casting()
	await _wait(1.05)
	_player.abilities.combat_warning.disconnect(warn_cb)
	_player.abilities.cast_interrupted.disconnect(int_cb)
	var aggro := PackedStringArray()
	for e in get_nodes_in_group(&"enemies"):
		if e.state == EnemyDrone.State.AGGRO:
			aggro.append("%s%s frz %.1f" % [e.name, "(north)" if e in north else "", e.control_state().freeze])
	_check(casting and _player.abilities.cooldowns[1] > 0.0, "Rail Shot cast (1 s) and fired, %.1f s cooldown%s" % [_player.abilities.cooldowns[1],
		"" if casting and _player.abilities.cooldowns[1] > 0.0 else " [%s; took %.0f damage, moved %.2f m; aggro: %s]" % [
			", ".join(why), hp_cast - _player.health, pos_cast.distance_to(_player.global_position), ", ".join(aggro)]])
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
			var w: Item = _player.abilities.weapon()             # first kill is legit; speed up the rest
			w.weapon_damage = 400.0
			w.weapon_damage_min = 400.0
			w.weapon_damage_max = 400.0
		var before := _ql.get_progress("welcome_to_ashfall")
		await _wait(0.5)
		killed = _ql.get_progress("welcome_to_ashfall")
		if killed > before:
			print("[combat]   kill %d/5" % killed)
	_check(_ql.get_state("welcome_to_ashfall") == QuestLog.STATE_COMPLETE, "5 Sentry kills complete Welcome to Ashfall (%d/5)" % killed)
	_player.abilities.weapon().apply_catalog_stats()      # (undo the speed-up: back to the pistol's own damage)
	_check(_ql.xp > xp0 and _ql.credits == credits0, "kills grant XP (+%.0f); the Credits wait in the corpses (+%d so far)" % [_ql.xp - xp0, _ql.credits - credits0])
	_player.abilities.weapon().weapon_damage = 7.0
	_player.abilities.stop_auto_attack()
	_tgt.clear_target()

	print("[combat] ---- looting")
	var corpses := get_nodes_in_group(&"loot").filter(func(c: Node) -> bool: return c is LootCorpse and not c.is_fading())
	var lootable := 0
	for c: LootCorpse in corpses:
		if c.credits > 0 and c.has_node("Sparkle") and (c.get_node("Sparkle") as GPUParticles3D).emitting and c.has_node("Pick"):
			lootable += 1
	_check(corpses.size() >= 5 and lootable == corpses.size(),
		"every Sentry kill left a lootable corpse with Credits and a sparkle (%d/%d)" % [lootable, corpses.size()])
	for d in _drones():
		d.drop_aggro_on(_player)
	var corpse: LootCorpse = corpses[0]
	var window = _scene.get_node("LootWindow")
	# from too far away: a message, no window
	_teleport(corpse.global_position + Vector3(9, 0, 0))
	await _aim_camera_at(corpse)
	var cam2: Camera3D = _player.get_node("CameraPivot/SpringArm3D/Camera3D")
	var msgs: Array[String] = []
	var on_msg := func(t: String, _k: String) -> void: msgs.append(t)
	_ql.notify.connect(on_msg)
	_mouse(MOUSE_BUTTON_RIGHT, root.get_final_transform() * cam2.unproject_position(corpse.global_position + Vector3.UP * 0.6))
	await _wait(0.1)
	_check(not window.is_open() and msgs.any(func(t: String) -> bool: return t.contains("too far")), "right-click from 9 m: 'too far away' (%s)" % [msgs])
	# in reach: the loot window opens with its rows
	_teleport(corpse.global_position + Vector3(2.5, 0, 0))
	await _aim_camera_at(corpse)
	_mouse(MOUSE_BUTTON_RIGHT, root.get_final_transform() * cam2.unproject_position(corpse.global_position + Vector3.UP * 0.6))
	await _wait(0.1)
	var rows: PackedStringArray = window.row_texts()
	var expect_credits := corpse.credits
	var expect_items := corpse.items.size()
	_check(window.is_open() and window.corpse == corpse and rows.size() == 1 + expect_items and rows[0] == "%d Credits" % expect_credits,
		"right-click on the corpse opens the loot window: %s" % [rows])
	var c0 := _ql.credits
	var used0 := _ql.bags.used_slots()
	(window.get_node("Panel").find_child("LootAll", true, false) as Button).pressed.emit()
	await _wait(0.1)
	_check(_ql.credits == c0 + expect_credits and _ql.bags.used_slots() >= used0 + mini(expect_items, 1) and not window.is_open() and corpse.is_fading(),
		"Loot all: +%d Credits, %d item(s) into the bags, window closed, corpse fading" % [_ql.credits - c0, _ql.bags.used_slots() - used0])
	await _wait(LootCorpse.FADE_TIME + 0.3)
	_check(not is_instance_valid(corpse), "the emptied corpse fades away")
	# a corpse with an item: take it from its row (seed one so the check doesn't depend on drop luck)
	var other: LootCorpse = corpses[1]
	var gear := LootGenerator.generate_item(3)
	other.items.append(gear)
	_teleport(other.global_position + Vector3(2.5, 0, 0))
	await _wait(0.2)
	window.open(other)
	var row_btn: Button = window.get_node("Panel").find_child("Rows", true, false).get_child(window.row_texts().size() - 1)
	row_btn.pressed.emit()
	await _wait(0.1)
	_check(_ql.bags.slots.has(gear) and not other.items.has(gear) and window.is_open() == other.has_loot(),
		"clicking an item row moves %s (%s) into the bags" % [gear.item_name, gear.get_rarity_name()])
	window.close()
	_ql.notify.disconnect(on_msg)
	# the bags show it, with the rarity colour and a tooltip
	var bags = _scene.get_node("Bags")
	_key(KEY_B)
	await _wait(0.1)
	var slot_i := _ql.bags.slots.find(gear)
	var shown: ItemSlot = bags.slot(slot_i)
	var tip: Control = shown._make_custom_tooltip("")
	var tip_title: Label = tip.find_children("*", "Label", true, false)[0]      # (the title, beside the icon if it has one)
	_check(bags.is_open() and shown.item == gear and tip_title.text == gear.item_name
			and tip_title.get_theme_color("font_color") == gear.get_rarity_color(),
		"B opens the bags: %s in slot %d, tooltip title in its rarity colour" % [gear.item_name, slot_i + 1])
	_key(KEY_B)
	await _wait(0.1)
	_check(not bags.is_open(), "B closes the bags")

	print("[combat] ---- respawn of dead drones")
	_teleport(Vector3(33.5, 0, 8))
	for d in _drones():
		d.drop_aggro_on(_player)
	await _wait(6.0)
	var alive := 0
	var slots := 0
	var by_kind := {}        # drones / brood (the cavern's) / cinder rats / special (bosses, rare elites) / wild
	for sp in _scene.get_node("Enemies").get_children():
		if sp is EnemySpawnPoint:
			alive += sp.alive_count()
			slots += sp.count
			var data := EnemyTypes.get_enemy_data(sp.enemy_type)
			var kind := "wild" if String(sp.name).begins_with("Wild_") else "special" if data.get("boss", false) or data.get("rare", false) \
				else String(data.get("category", "drone"))
			by_kind[kind] = int(by_kind.get(kind, 0)) + sp.count
	_check(alive == slots and by_kind.get("drone", 0) == 57 and by_kind.get("brood", 0) == 5 and by_kind.get("cinder_rat", 0) > 0
			and by_kind.get("special", 0) >= 2 and by_kind.get("wild", 0) > 0,
		"all camps refilled after respawn_time (%d/%d alive; 57 drones + 5 Brood + the Cinder Rats, the specials and the wild: %s)" % [alive, slots, by_kind])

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

	print("[combat] ---- player death -> release -> med-station")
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
	# (since the MMO systems: no automatic respawn -- release the spirit to the nearest med-station, then the medic or a
	# run back to the body: GhostRun, verify_death)
	var body: Vector3 = _player.global_position
	await _wait(_player.respawn_delay + 0.5)
	_check(_player.is_dead() and not _player.ghost and _player.global_position.distance_to(body) < 1.0, "no automatic respawn: still lying there")
	GhostRun.release(self)
	await _wait(0.2)
	var med: Transform3D = GhostRun.graveyard_for(self, body)
	_check(_player.ghost and _player.global_position.distance_to(med.origin) < 1.5, "released: a ghost at the nearest med-station (%.1f m)" % _player.global_position.distance_to(med.origin))
	GhostRun.res_by_medic(self)
	await _wait(0.2)
	_check(not _player.is_dead() and is_equal_approx(_player.health, _player.max_health),
		"the medic brings you back with full health (%.0f HP)" % _player.health)
	_player.abilities.buffs.clear()                # (any Resurrection Sickness)

	Engine.time_scale = 1.0
	_ql.reset()
	print("[combat] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ helpers

## Every drone type's turret carries its glows (EnemyDrone.rig_turret: the muzzles are the turret's children), so
## swinging the turret -- pitch or yaw -- swings them with it; a Sentry has no turret (its body turns whole).
func _drone_rigs() -> void:
	var rows := PackedStringArray()
	var ok := true
	for type: String in ["sentry_drone", "gun_drone", "heavy_drone", "warden_7", "scrapjaw", "the_choir", "ud_warden_k7", "ud_repair_drone"]:
		var parts: Dictionary = EnemyTypes.get_enemy_data(type).get("parts", {})
		var e := EnemySpawnPoint.create_enemy(type)
		_scene.add_child(e)
		e.global_position = Vector3(0, -200, 0)
		var model := e.get_node("Model") as Node3D
		var turret := model.find_child(String(parts.get("aim", "-")), true, false) as Node3D
		var extra := model.find_child(String(parts.get("aim_extra", "-")), true, false) as Node3D
		if turret == null:
			rows.append("%s: no turret" % type)
			ok = ok and not parts.has("aim")
		else:
			var rel := turret.global_transform.affine_inverse() * extra.global_transform
			var mesh := extra as MeshInstance3D                       # (its glow's middle: the muzzle shares the turret's pivot)
			var before := mesh.global_transform * mesh.get_aabb().get_center()
			turret.rotation += Vector3(0.4, 0.7, 0.0)
			var after := turret.global_transform.affine_inverse() * extra.global_transform
			var rides := extra.get_parent() == turret and after.is_equal_approx(rel) and (mesh.global_transform * mesh.get_aabb().get_center()).distance_to(before) > 0.01
			rows.append("%s: %s on %s %s" % [type, extra.name, turret.name, "rides" if rides else "LEFT BEHIND"])
			ok = ok and rides
		e.free()
	_check(ok, "every drone's glows turn with its turret: %s" % ", ".join(rows))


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


## One mouse button event at viewport point `pos` (press or release).
func _button(button: MouseButton, pressed: bool, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = root.get_final_transform() * pos
	ev.global_position = ev.position
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _motion(relative: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.relative = relative
	ev.screen_relative = relative
	Input.parse_input_event(ev)


func _check(cond: bool, what: String) -> void:
	print("[combat]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
