extends SceneTree
## Kassius Vol's day / night schedule in outpost_test.tscn (NpcSpawner schedule, the DayNightCycle's signal):
##  - his look: the mane of curls, the full beard, the long coat with its tails, the signal harness with its antennae,
##    the strange instrument (a held prop)
##  - by day he is at his rig in the SW canyon (NPC_Kassius_Day, the zone's empty) with the instrument slung on his
##    back; by night on the Last Light's band corner (NPC_Kassius_Night) playing it -- the instrument held, his hands
##    on it and the strumming hand moving (or the Guitar_Playing clip, when that Mixamo clip is in the library), the
##    amp set down beside him -- facing the room (he turns his head to you, not his body)
##  - the switch happens at dusk and at dawn: stepping the clock through the day, the night section appears exactly
##    when the phase turns dusk and goes when it turns dawn (and the day one the other way round)
##  - his talk: verse-like lines (data/npc_dialogue.json NPC_Kassius, by day / by night), and he gives "Static": the
##    quest offer (Accept), the Sensor Array reached, Kassius takes it in
## Run: godot --headless --path . -s res://tools/verify_kassius.gd

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true


func _initialize() -> void:
	if not TestEnv.start(self, "verify_kassius"):
		return
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 15:
		await physics_frame
	var spawner: NpcSpawner = scene.get_node("Npcs")
	var sun: DayNightCycle = scene.get_node("Sun")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var box = scene.get_node("DialogueBox")
	sun.paused = true
	var day := spawner.spawned.get("NPC_Kassius_Day") as Npc3D
	var night := spawner.spawned.get("NPC_Kassius_Night") as Npc3D
	_check(day != null and night != null, "both sections spawned")
	if day == null or night == null:
		quit(1)
		return

	# ---- the look
	for n in [day, night]:
		var app := CharacterBuilder.appearance_of(n.get_node("Visual/Model"))
		var acc: Array = app.accessories
		var ok: bool = acc.has("m_npc_kassius_mane") and acc.has("m_npc_kassius_harness") and acc.has("m_npc_kassius_coat_tails") \
			and app.torso == "m_npc_kassius_coat" and app.facial_hair.begins_with("m_facial_hair_full") \
			and n.hold_pose != null and n.hold_pose.prop != null and n.hold_pose.socket_skel(null, "Socket_Neck") != Vector3.INF
		_check(ok, "%s: mane, beard, long coat + tails, signal harness, the instrument (%s)" % [n.npc_id, ", ".join(PackedStringArray(acc))])

	# ---- by day
	sun.set_hour(12.0)
	await _frames(5)
	var rig := scene.get_node("Zone").find_child("NPC_Kassius_Day", true, false) as Node3D
	_check(spawner.is_present("NPC_Kassius_Day") and not spawner.is_present("NPC_Kassius_Night") and rig != null
		and day.global_position.distance_to(rig.global_position) < 0.05 and day.hold_pose.hold == "instrument_slung",
		"noon: at his rig in the SW canyon %s, the instrument slung" % [day.global_position.snapped(Vector3.ONE * 0.1)])

	# ---- by night
	sun.set_hour(22.0)
	await _frames(5)
	var stage := scene.get_node("Outpost").find_child("LastLight_Stage_PerformerSpot", true, false) as Node3D
	var on_stage := stage != null and MapMarkers.flat(night.global_position).distance_to(MapMarkers.flat(stage.global_position)) < 0.3
	var amp := night.find_children("*", "Node3D", false, false).filter(func(c: Node) -> bool: return String(c.name).to_lower().contains("amp"))
	var clip := night.idle_animation == "Guitar_Playing"
	var path := PackedVector3Array()
	for i in 30:
		await process_frame
		path.append(night.hold_pose.hands.Right)
	var travel := 0.0
	for i in path.size() - 1:
		travel += path[i].distance_to(path[i + 1])
	var neck := night.hold_pose.socket_global("Socket_Neck")
	var lhand: Vector3 = night.hold_pose.hands.Left
	_check(spawner.is_present("NPC_Kassius_Night") and not spawner.is_present("NPC_Kassius_Day") and on_stage and night.hold_pose.hold == "instrument"
		and not amp.is_empty() and (clip or (travel > 0.05 and lhand.distance_to(neck) < 0.25)),
		"22:00: on the Last Light's band corner, playing (clip %s, strumming hand travelled %.2f m in 0.5 s, fretting hand %.2f m from the neck), amp beside him=%s" % [
		night.idle_animation, travel, lhand.distance_to(neck), not amp.is_empty()])
	player.global_position = night.global_position + (-night.global_basis.z).rotated(Vector3.UP, 1.2) * 2.0 + Vector3.UP * 0.05
	var yaw0 := night.visual_yaw()
	await _frames(40)
	_check(not night.faces_player and absf(night.visual_yaw() - yaw0) < 0.01 and night.hold_pose.look_target != Vector3.INF,
		"he plays to the room: his body keeps its facing, his head turns to you")

	# ---- the switch at dusk and dawn
	var flips := []
	var was := spawner.is_present("NPC_Kassius_Night")
	var h := 0.0
	while h < 24.0:
		sun.set_hour(h)
		await physics_frame
		var now := spawner.is_present("NPC_Kassius_Night")
		if now != was:
			flips.append([h, now, String(sun.phase_for_hour(h)), spawner.is_present("NPC_Kassius_Day") != now])
			was = now
		h += 0.25
	var ok_flips := flips.size() == 2
	for f in flips:
		ok_flips = ok_flips and f[3] and (f[2] == ("dusk" if f[1] else "dawn"))
		ok_flips = ok_flips and String(sun.phase_for_hour(f[0] - 0.25)) != f[2]
	_check(ok_flips, "the switch: %s (hour, night section there, phase, the day one the other way)" % [flips])

	# ---- talk + the Static hook
	var ql := QuestLog.instance()
	ql.grant(PlayerStats.xp_for_level(int(QuestData.get_quest_data("static").get("min_level", 1))), 0)     # (Static opens at level 6)
	sun.set_hour(12.0)
	await _frames(3)
	player.global_position = day.global_position + (-day.global_basis.z) * 2.0 + Vector3.UP * 0.2
	await _frames(5)
	var offered: bool = ql.is_available("static") and QuestData.get_quest_data("static").get("giver") == "Kassius Vol"
	day.interact()
	await _frames(4)
	var lines: Array[String] = []
	lines.append(box.current_text())
	while box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
		box._advance()
		lines.append(box.current_text())
	var accept_shown: bool = box.get_node("Root/Panel/Info/Buttons/AcceptButton").visible
	box._on_accept()
	await _frames(2)
	_check(offered and accept_shown and ql.get_state("static") == QuestLog.STATE_ACTIVE,
		"he offers Static (\"%s\" ...), Accept takes it" % lines[0].left(60))
	ql.record_location("static_ridge")
	var complete := ql.get_state("static") == QuestLog.STATE_COMPLETE
	day.interact()
	await _frames(4)
	while box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
		box._advance()
	var turn_in: bool = box.get_node("Root/Panel/Info/Buttons/TurnInButton").visible
	box._on_turn_in()
	await _frames(2)
	_check(complete and turn_in and ql.get_state("static") == QuestLog.STATE_TURNED_IN, "the Sensor Array reached, he takes it in")
	var entry: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/npc_dialogue.json")) as Dictionary).NPC_Kassius
	ql._set_state("song_beneath_the_ash", QuestLog.STATE_TURNED_IN, 3)    # (his next quest out of the way: verify_zone_quests walks the verse chain)
	day.interact()
	await _frames(4)
	var said_day: String = box.current_text()
	box._close()
	sun.set_hour(22.0)
	await _frames(3)
	player.global_position = night.global_position + (-night.global_basis.z) * 1.5 + Vector3.UP * 0.05
	await _frames(5)
	night.interact()
	await _frames(4)
	var said_night: String = box.current_text()
	box._close()
	_check((entry.lines_day as Array).has(said_day) and (entry.lines_night as Array).has(said_night),
		"his lines by day (\"%s\") and by night (\"%s\")" % [said_day.left(50), said_night.left(50)])

	print("[kassius] all ok: ", _ok)
	QuestLog.instance().reset()
	quit(0 if _ok else 1)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(cond: bool, what: String) -> void:
	print("[kassius]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
