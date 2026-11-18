extends SceneTree
## Cinder Rats faction check (headless): godot --headless --path . -s res://tools/verify_faction.gd
## Runs in the test sandbox (tools/test_env.gd). Covers: the four Cinder Rat types, Vex Harrow and the rare elite in
## data; the camps in the Workers' Block (levels 5-7) and the Pump Station (6-8), the roaming patrols (3-4 near the
## station, 8-9 out west), Vex in his office (level 9 elite) and Ashjaw in its lair at the dead end of the NW canyon
## (far from Kassius' rig and the secret canyon cave, which keeps only its cache, echo log and verse); every Rat a
## character-system human (skeleton, ragged gear worn -- on v7 a Scavenger / Strider outfit under it --, war stripe, a weapon in hand, the AI clips); then, in a test
## arena by the gate: patrols walk their route, an aggro call pulls idle Rats beyond social range, the Bruiser's
## armor, fleeing at low health, Gunners shooting from cover with a clear line, the Torchman's telegraphed fire
## grenade (hurts inside the ring, not outside), Vex's smoke-bomb reposition and guards at half health (sent away on a
## reset); loot (credits, junk, ragged gear; Vex always drops reclaimed+); kill credit and the quest chain
## (Rats in the Walls -> Who's Buying? with Vex's ledger: "K." and the Relay Station dead-drop -> Wanted: Vex Harrow,
## accepted at Waystation Four's Wanted Board; Vex drops the Kessler acquisitions token; it's handed to Lieutenant Cole,
## who raises Warden Kael on the radio -- and Kael knows the
## chevron: "Kessler. Thought we'd seen the last of them." -- docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md).

const GATE := Vector3(33.5, 0.05, 8.0)
const ARENA := Vector3(46.0, 0.0, 34.0)
const RAT_TYPES := ["cinder_scavenger", "cinder_gunner", "cinder_torchman", "cinder_bruiser"]

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _arena: Node3D
var _messages: Array[String] = []

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_faction"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	for i in 40:
		await physics_frame
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	var zone := _scene.get_node("Zone") as Node3D
	var map := _scene.get_world_3d().navigation_map
	var t0 := Time.get_ticks_msec()
	while NavigationServer3D.map_get_closest_point(map, Vector3(150, 0, 4)).distance_to(Vector3(150, 0, 4)) > 5.0 \
			and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame

	print("[faction] ---- data")
	var missing := (RAT_TYPES + ["cinder_vex", "ashjaw"]).filter(func(t: String) -> bool: return EnemyTypes.get_enemy_data(t).is_empty())
	_check(missing.is_empty(), "the four Cinder Rats, Vex Harrow and Ashjaw are in enemy_types.json (missing %s)" % [missing])
	var vex_data := EnemyTypes.get_enemy_data("cinder_vex")
	_check(int(vex_data.level) == 9 and vex_data.elite and vex_data.get("mechanic") == "vex", "Vex Harrow: level 9 elite with his mechanic")

	print("[faction] ---- placement")
	var rats: Array[CinderRat] = []
	for n in _scene.get_node("Enemies").get_children():
		if n is CinderRat:
			rats.append(n)
	var groups := {}
	for r in rats:
		var camp := String(r.camp.name) if r.camp else ""
		var area := "WB" if camp.begins_with("Rats_WB") else "PS" if camp.begins_with("Rats_PS") else "near" if camp.begins_with("Roam_EastRoad") \
			else "far" if camp.begins_with("Roam_EastFlats") else "vex" if r.enemy_type == "cinder_vex" else "?"
		groups[area] = (groups.get(area, []) as Array) + [r.level]
	print("   levels by area: ", groups)
	var in_range := func(area: String, lo: int, hi: int) -> bool:
		var l: Array = groups.get(area, [])
		return not l.is_empty() and l.min() >= lo and l.max() <= hi
	_check(in_range.call("WB", 9, 10) and groups.WB.size() >= 6, "Workers' Block Rats, levels 9-10, its area's band (%s)" % [groups.get("WB")])
	_check(in_range.call("PS", 6, 7) and groups.PS.size() >= 6, "Pump Station Rats, levels 6-7 (%s)" % [groups.get("PS")])
	_check(in_range.call("near", 1, 4) and in_range.call("far", 9, 12), "roaming groups: 1-4 near the Worker Camp, 9-12 out east on the flats by the Workers' Block (%s / %s)" % [groups.get("near"), groups.get("far")])
	_check(not groups.has("?"), "every Rat belongs to a camp, a patrol or is Vex")
	var vex := _scene.find_child("Special_CinderVex_cinder_vex_1", true, false) as CinderRat
	var office := (zone.get_node("BossSpawn_Vex") as Node3D).position
	_check(vex != null and vex.level == Leveling.levels("workers_block").x + 2 and vex.elite and vex.global_position.distance_to(office) < 2.0,
		"Vex Harrow in the Workers' Block office, level %d: 2 above his area (%s)" % [vex.level if vex else 0, vex.global_position if vex else "missing"])
	var ashjaw := _scene.find_child("Special_Ashjaw_ashjaw_1", true, false) as EnemyDrone
	var cave := (zone.get_node("RareSpawn_1") as Node3D).position
	var rig := (zone.get_node("POI_KassiusRig") as Node3D).position
	var secret := (zone.get_node("Secret_CanyonCave") as Node3D).position
	_check(ashjaw != null and ashjaw.elite and ashjaw.level == 11 and ashjaw.global_position.distance_to(cave) < 2.5
		and cave.distance_to(rig) > 100.0 and cave.distance_to(secret) > 100.0,
		"Ashjaw the Hollow, the rare elite, in its lair in the NW canyon (%.0f m from Kassius' rig, %.0f m from the secret cave)" % [
			cave.distance_to(rig), cave.distance_to(secret)])
	var roam := _scene.find_child("Roam_EastRoad_Scavenger", true, false)
	_check(roam != null and (roam.get("patrol_points") as Array).size() == 4, "the roaming groups have patrol routes")

	print("[faction] ---- the Rats are people")
	var looks := {"skeleton": 0, "ragged": 0, "war_stripe": 0, "weapon": 0, "clips": 0}
	var bodies := {}
	for r in rats:
		var model := r.get_node("Model") as Node3D
		looks.skeleton += int(model.get_node_or_null("%GeneralSkeleton") != null)
		# (the ragged line's chest -- or, on a library with the type's pack_outfits (v7), one of those outfits, under the
		# ragged helmet / gloves / pauldrons)
		var torso := CharacterBuilder.shown_part(model, "torso")
		var outfit := String(CharacterParts.part(torso).get("outfit", ""))
		looks.ragged += int(torso.contains("ragged_torso") or (outfit != "" and outfit in EnemyTypes.get_enemy_data(r.enemy_type).get("pack_outfits", [])))
		looks.war_stripe += int(CharacterBuilder.shown_part(model, "face_paint").contains("war_stripe"))
		var weapon := String(EnemyTypes.get_enemy_data(r.enemy_type).get("weapon", ""))
		looks.weapon += int(weapon == "" or not model.find_children("*", "BoneAttachment3D", true, false).is_empty())
		looks.clips += int(["Idle", "Walk", "Run", "Attack", "Hit", "Death"].all(func(c: String) -> bool: return r._anim.has_animation(c)))
		var fa := CharacterBuilder.appearance_of(model)       # (a face as worn: v7 has one human face type per frame)
		bodies["%s|%s|%s|%s|%s" % [fa.head, fa.hair, fa.facial_hair, fa.scar, fa.skin_tone]] = true
	_check(looks.values().all(func(v: int) -> bool: return v == rats.size()), "every Rat (%d): a character skeleton, ragged gear, a war stripe, its weapon, the AI clips (%s)" % [rats.size(), looks])
	_check(bodies.size() >= 3, "faces vary (%d faces as worn: face type, hair, beard, scar, skin)" % bodies.size())
	var bruiser := rats.filter(func(r: CinderRat) -> bool: return r.enemy_type == "cinder_bruiser")
	var scav := rats.filter(func(r: CinderRat) -> bool: return r.enemy_type == "cinder_scavenger")
	_check(not bruiser.is_empty() and bruiser[0].get_node("Model").scale.y > scav[0].get_node("Model").scale.y * 1.15,
		"the Bruiser is bigger than a Scavenger")

	# the arena: everything placed holds still, test Rats near the gate
	for n in _scene.get_node("Enemies").get_children():
		n.process_mode = Node.PROCESS_MODE_DISABLED
	_arena = Node3D.new()
	_arena.name = "Arena"
	_scene.add_child(_arena)
	var ground := NavigationServer3D.map_get_closest_point(map, ARENA)
	var nearest := INF
	for n in get_nodes_in_group(&"enemies"):
		nearest = minf(nearest, (n as Node3D).global_position.distance_to(ground))
	print("   arena at %s, nearest placed enemy %.0f m" % [ground, nearest])
	_player.global_position = ground + Vector3(0, 0.5, 60.0)

	print("[faction] ---- patrol")
	var route: Array[Vector3] = [ground + Vector3(-8, 0, 0), ground + Vector3(8, 0, 0), ground + Vector3(8, 0, 10)]
	for i in route.size():
		route[i] = NavigationServer3D.map_get_closest_point(map, route[i])
	var walker := await _spawn("cinder_scavenger", route[0], 5)
	walker.patrol_points = route
	walker._pick_new_wander_target()
	var p0 := walker.global_position
	for i in 360:
		await physics_frame
	_check(walker.global_position.distance_to(p0) > 4.0 and route.has(walker._wander_target), "an idle Rat walks its patrol route (moved %.1f m)" % walker.global_position.distance_to(p0))
	walker.queue_free()

	print("[faction] ---- calling for help")
	_player.global_position = ground + Vector3(0, 0.5, 40.0)     # (near enough that the PerfManager keeps them awake, out of aggro range)
	await physics_frame
	var a := await _spawn("cinder_gunner", ground, 5)
	var b := await _spawn("cinder_scavenger", ground + Vector3(12, 0, 0), 5)
	var c := await _spawn("cinder_scavenger", ground + Vector3(0, 0, -26), 5)
	a._enter_aggro(_player)
	_check(a.state == EnemyDrone.State.AGGRO and b.state == EnemyDrone.State.AGGRO and c.state == EnemyDrone.State.IDLE,
		"an aggroed Rat calls the one 12 m away (beyond social range %.1f) but not one 26 m away (states %s; player %.0f m away)" % [float(EnemyTypes.get_value("social_aggro_radius", 8.3)),
			[a, b, c].map(func(r: EnemyDrone) -> String: return EnemyDrone.State.keys()[r.state]), _player.global_position.distance_to(ground)])
	for n in [a, b, c]:
		n.queue_free()
	await physics_frame

	print("[faction] ---- armor, fleeing")
	var br := await _spawn("cinder_bruiser", ground, 7)
	var h0 := br.health
	br.take_damage(100.0, false, _player)
	_check(is_equal_approx(h0 - br.health, 65.0), "the Bruiser's scrap plate takes 35%% off a hit (100 -> %.0f)" % (h0 - br.health))
	br.queue_free()
	var runner := await _spawn("cinder_scavenger", ground, 5)
	runner.flee_chance = 1.0
	_player.global_position = ground + Vector3(0, 0.5, 4.0)
	runner.take_damage(runner.max_health * 0.75, false, _player)
	var d0 := runner.global_position.distance_to(_player.global_position)
	for i in 60:
		await physics_frame
	var d1 := runner.global_position.distance_to(_player.global_position)
	_check(runner.fled and d1 > d0 + 1.5, "under 30%% health a Rat can flee (%.1f m -> %.1f m away)" % [d0, d1])
	for i in 200:
		await physics_frame
	_check(not runner.is_fleeing() and runner.state == EnemyDrone.State.AGGRO, "and comes back into the fight after a few seconds")
	runner.queue_free()
	_player.global_position = ground + Vector3(0, 0.5, 60.0)
	await physics_frame

	print("[faction] ---- cover")
	var gunner := await _spawn("cinder_gunner", ground, 5)
	_player.global_position = ground + Vector3(0, 0.5, 14.0)
	_player.set("health", _player.get("max_health"))
	gunner._enter_aggro(_player)
	var spot := gunner.pick_cover(_player)
	_check(gunner.has_line_of_fire(spot, _player), "a Gunner's firing spot has a clear line to the target (%s, cover %d/8)" % [spot, gunner.cover_at(spot)])
	var hp0: float = _player.get("health")
	var at_spot := false
	var spots := {}
	for i in 600:                         # (10 s: the first spot can take most of a cover pick to reach)
		await physics_frame
		at_spot = at_spot or MapMarkers.flat(gunner.global_position).distance_to(MapMarkers.flat(gunner._cover_point)) < 1.0
		spots[gunner._cover_point] = true
	_check(at_spot and float(_player.get("health")) < hp0 and spots.size() >= 2, "it takes up its spot, shoots from there and moves on (player %.0f -> %.0f; %d spots in 10 s)" % [
		hp0, float(_player.get("health")), spots.size()])
	gunner.queue_free()

	print("[faction] ---- fire grenade")
	var torch := await _spawn("cinder_torchman", ground, 6)
	_player.global_position = ground + Vector3(0, 0.5, 10.0)
	for i in 5:
		await physics_frame
	_player.set("health", _player.get("max_health"))
	torch._strike(_player)
	var g := get_first_node_in_group(&"enemy_aoe") as FireGrenade
	_check(g != null and g.covers(_player.global_position) and g.radius > 2.5, "the Torchman's grenade marks a ring where the player stands")
	hp0 = _player.get("health")
	for i in 60:
		await physics_frame
	_check(is_instance_valid(g) and is_equal_approx(float(_player.get("health")), hp0), "nothing happens during the telegraph")
	for i in 40:
		await physics_frame
	_check(not is_instance_valid(g) and float(_player.get("health")) < hp0, "then it blows: fire damage inside the ring (%.0f -> %.0f)" % [hp0, float(_player.get("health"))])
	torch._strike(_player)
	g = get_first_node_in_group(&"enemy_aoe") as FireGrenade
	_player.global_position += Vector3(6.0, 0, 0)
	hp0 = _player.get("health")
	for i in 110:
		await physics_frame
	_check(not is_instance_valid(g) and is_equal_approx(float(_player.get("health")), hp0), "step out of the ring and it misses")
	torch.queue_free()

	print("[faction] ---- Vex Harrow")
	_player.global_position = ground + Vector3(0, 0.5, 9.0)
	_player.set("health", 100000.0)
	var boss := await _spawn("cinder_vex", ground, 9)
	boss._enter_aggro(_player)
	var before := boss.global_position
	boss._smoke_timer = 0.0
	for i in 3:
		await physics_frame
	_check(boss.global_position.distance_to(before) >= 4.0, "smoke bomb: he's somewhere else (%.1f m away)" % boss.global_position.distance_to(before))
	boss.take_damage(boss.max_health * 0.6 / (1.0 - boss.armor), false, _player)
	await physics_frame
	await physics_frame
	var guards := boss.guards.filter(func(gd: EnemyDrone) -> bool: return is_instance_valid(gd))
	_check(boss.guards_called and guards.size() == 2 and guards.all(func(gd: EnemyDrone) -> bool: return gd.state == EnemyDrone.State.AGGRO),
		"at half health he calls two guards, straight into the fight (%d)" % guards.size())
	boss._enter_idle()
	await physics_frame
	_check(boss.guards.is_empty() and guards.all(func(gd: Variant) -> bool: return not is_instance_valid(gd) or (gd as Node).is_queued_for_deletion()),
		"a reset sends the guards away")
	boss.queue_free()
	_player.set("health", _player.get("max_health"))

	print("[faction] ---- loot")
	var vex_gear := 0
	var reclaimed := Item.rarity_from("reclaimed")
	for i in 30:
		var l := LootGenerator.roll("cinder_vex", 9)
		var gear: Array = (l.items as Array).filter(func(it: Item) -> bool: return it.slot_type not in ["material", "junk"])
		vex_gear += int(not gear.is_empty() and gear.all(func(it: Item) -> bool: return it.rarity >= reclaimed))
	_check(vex_gear == 30, "Vex always drops reclaimed or better gear (%d/30)" % vex_gear)
	var n_gear := 0
	var n_junk := 0
	var ragged := 0
	var credits := 0
	for i in 300:
		var l := LootGenerator.roll("cinder_scavenger", 5)
		credits += int(l.credits)
		for it: Item in l.items:
			if it.slot_type in ["material", "junk"]:
				n_junk += 1
			else:
				n_gear += 1
				ragged += int(String(GearCatalog.item(it.gear_id).get("family", "")) == "cinder_rat")     # (their own gear family)
	_check(n_gear > 130 and n_gear < 200 and n_junk > 200 and ragged > n_gear * 0.5 and credits > 900,
		"Scavenger loot: gear about 55%% of kills (%d/300, %d of it Cinder Rat gear), junk (%d), credits (%d)" % [n_gear, ragged, n_junk, credits])

	print("[faction] ---- kill credit and the quest chain")
	_ql.grant(PlayerStats.xp_for_level(11), 0)        # (the chain runs levels 9-11)
	_ql.accept_quest("rats_in_the_walls")
	# (the quest counts kills in the Workers' Block's area only: this one dies just outside its door)
	var block := NavigationServer3D.map_get_closest_point(map, Leveling.centre("workers_block") + Vector3(4.0, 7.0, 16.0))
	var victim := await _spawn("cinder_torchman", block, 9)
	victim.take_damage(99999.0, false, _player)
	await physics_frame
	var corpse := _scene.find_child("Corpse_*", true, false)
	_check(_ql.get_progress("rats_in_the_walls") == 1 and corpse is LootCorpse, "a Cinder Rat kill counts for Rats in the Walls and leaves a lootable body")
	for i in 7:
		_ql.record_kill(RAT_TYPES[i % 4])
	_check(_ql.get_state("rats_in_the_walls") == QuestLog.STATE_COMPLETE, "eight Rats clear the Workers' Block")
	_ql.turn_in("rats_in_the_walls")
	_check(_ql.is_available("whos_buying"), "Who's Buying? opens next, from %s" % QuestData.get_quest_data("whos_buying").giver)
	_ql.accept_quest("whos_buying")
	var ledger := _scene.find_child("VexLedger", true, false) as Inspectable
	ledger.interact()
	ReaderPanel.instance().close()
	_check(_ql.get_state("whos_buying") == QuestLog.STATE_COMPLETE and ReaderPanel.instance().text().contains("K.") \
		and ReaderPanel.instance().text().contains("Relay Station"), "Vex's ledger completes it -- \"K.\" buys drone cores, dropped at the Relay Station")
	_ql.turn_in("whos_buying")
	var board := _scene.get_node("DialogueBox")
	board.refresh_board()
	var row := board.find_child("Bounty_wanted_vex_harrow", true, false)
	var btn := row.find_child("Action", true, false) as Button if row else null
	_check(btn != null and btn.text == "Accept", "the bounty is posted on the Wanted Board")
	if btn:
		btn.pressed.emit()
	await process_frame
	_check(_ql.get_state("wanted_vex_harrow") == QuestLog.STATE_ACTIVE, "accepted at the board")
	const TOKEN := "Kessler Acquisitions Token"
	_check(_ql.quest_drops("cinder_vex") == [TOKEN], "Vex drops the token into his loot (quest_drops: %s)" % [_ql.quest_drops("cinder_vex")])
	_ql.record_kill("cinder_vex")
	_ql.loot_quest_item(TOKEN)
	_check(_ql.get_state("wanted_vex_harrow") == QuestLog.STATE_COMPLETE and int(_ql.quest_items.get(TOKEN, 0)) == 1,
		"looting Vex's body completes it: the Kessler acquisitions token (quest item)")
	board.refresh_board()
	row = board.find_child("Bounty_wanted_vex_harrow", true, false)
	btn = row.find_child("Action", true, false) as Button if row else null
	_check(btn != null and btn.disabled and btn.text == "Report in", "the board sends you to Lieutenant Cole with it (%s)" % [btn.text if btn else "no row"])
	const COLE := "Lieutenant Arden Cole"
	_check(_ql.get_giver_marker(COLE) == "ready" and _ql.get_objective_target("wanted_vex_harrow").get("npc") == COLE, "Cole shows the turn-in mark")
	var cole := _scene.get_node("Npcs").find_child("NPC_WaystationLieutenant", true, false)
	board._on_npc_interacted(cole)
	var said: Array = board._lines.duplicate()
	var cr0 := _ql.credits
	board._on_turn_in()
	_check(not said.is_empty() and said[-1].ends_with("Kessler. Thought we'd seen the last of them.\"") and " ".join(said).contains("grey-and-amber"),
		"Kael, on Cole's radio, knows the chevron: %s" % (said[-1] if not said.is_empty() else ""))
	_check(_ql.get_state("wanted_vex_harrow") == QuestLog.STATE_TURNED_IN and _ql.credits - cr0 == 400 and not _ql.quest_items.has(TOKEN),
		"turned in to Cole: the bounty paid (+%d Credits), the token handed over" % (_ql.credits - cr0))

	print("[faction] all ok: ", _ok)
	quit(0 if _ok else 1)


## A test Rat of `type` at `pos` (dropped to the ground), ready after a frame.
func _spawn(type: String, pos: Vector3, lvl: int) -> CinderRat:
	var r := EnemySpawnPoint.create_enemy(type) as CinderRat
	r.name = "Test_%s_%d" % [type, _arena.get_child_count()]
	r.level = lvl
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 3.0, pos + Vector3.DOWN * 10.0, 1))
	r.position = hit.position if not hit.is_empty() else pos
	_arena.add_child(r)
	await physics_frame
	return r


func _check(cond: bool, what: String) -> void:
	if what == "":
		return
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
