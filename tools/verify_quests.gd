extends SceneTree
## Quest system end-to-end check (headless): godot --headless --path . -s res://tools/verify_quests.gd
## Uses its own save file and deletes it afterwards; your real save is untouched.
##  1. Mira's "Welcome to Ashfall", through the real dialogue UI: "!" marker, talk, accept, tracker, in-progress
##     talk, 5 Sentry Drone kills (QuestLog.record_kill, what combat will call), "?" marker, turn in, XP / Credits +
##     HUD, save file, restart (fresh load from the file).
##  2. Other objective types: reach-location (walk into the Perimeter's Edge Area3D, alias frontier_far_edge), collect (walk over Tamsin's
##     sporeleaf pickups, turn in to Tamsin), talk-to and deliver (test-only quests).

const SAVE := "user://test_runs/verify_quests/save.json"

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _box
var _hud
var _ql: QuestLog


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_quests"):
		return
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 15:
		await physics_frame
	_ql = QuestLog.instance()
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_box = _scene.get_node("DialogueBox")
	_hud = _scene.get_node("QuestHud")
	var npcs: NpcSpawner = _scene.get_node("Npcs")
	var mira: Npc3D = npcs.spawned["NPC_Mira"]
	var q := "welcome_to_ashfall"
	var data := QuestData.get_quest_data(q)

	print("[quest] ---- Mira: Welcome to Ashfall")
	await _settle()
	_check(mira.quest_marker() == "available", "Mira shows '!' before the quest (got %s)" % mira.quest_marker())
	var seen := await _talk(mira, "accept")
	_check(seen[0] == data.dialogue.available[0], "offer starts with the 2D 'available' line")
	_check(seen.size() == data.dialogue.available.size(), "all %d offer lines shown" % data.dialogue.available.size())
	_check(_ql.get_state(q) == QuestLog.STATE_ACTIVE, "accepting creates an active quest")
	await _settle()
	var tracker: PackedStringArray = _hud.tracker_lines()
	print("[quest] tracker: ", " | ".join(tracker))
	_check("Welcome to Ashfall" in tracker and "  Sentry Drones destroyed: 0/5" in tracker, "tracker shows the quest and 0/5")
	_check(mira.quest_marker() == "none", "no marker while the quest is in progress")
	seen = await _talk(mira, "close")
	_check(seen.back() == "Progress: Sentry Drones destroyed: 0/5", "in-progress talk reports progress (got '%s')" % seen.back())

	_ql.record_kill("gun_drone")
	_check(_ql.get_progress(q) == 0, "a Gun Drone doesn't count")
	for i in 5:
		_ql.record_kill("sentry_drone")
	await _settle()
	_check(_ql.get_state(q) == QuestLog.STATE_COMPLETE, "5 Sentry Drone kills complete the objective")
	_check(mira.quest_marker() == "ready", "Mira shows '?' when it's ready (got %s)" % mira.quest_marker())
	_check("Welcome to Ashfall - Ready!" in _hud.tracker_lines(), "tracker shows Ready!")

	seen = await _talk(mira, "turn_in")
	_check(seen[0] == data.dialogue.ready[0], "turn-in talk uses the 2D 'ready' lines")
	await _settle()
	_check(_ql.get_state(q) == QuestLog.STATE_TURNED_IN, "quest turned in")
	var reward_xp := int(data.rewards.xp)
	_check(int(_ql.xp) == reward_xp and _ql.credits == 50, "rewards granted: XP %d (quest data %d), Credits %d" % [int(_ql.xp), reward_xp, _ql.credits])
	print("[quest] HUD readout: '%s'" % _hud.readout_text())
	_check(_hud.readout_text().contains(str(reward_xp)) and _hud.readout_text().contains("50"), "HUD shows XP / Credits")
	_ql.grant(maxf(PlayerStats.xp_for_level(3) - _ql.xp, 0.0), 0)      # (her next one, the breadcrumb out west, from level 3)
	await _settle()
	mira.call("_refresh_marker")
	_check(mira.quest_marker() == "available", "Mira offers the next quest at level 3 ('!' for Out to the Yard)")
	reward_xp = int(_ql.xp)

	_ql.save_game()
	var restarted := QuestLog.new()
	restarted.load_game()
	_check(restarted.get_state(q) == QuestLog.STATE_TURNED_IN and int(restarted.xp) == reward_xp and restarted.credits == 50
			and restarted.is_available("out_to_the_yard"), "progress survives a restart (fresh load of %s)" % SAVE)
	print("[quest] save file: %s" % ProjectSettings.globalize_path(SAVE))
	restarted.free()

	print("[quest] ---- reach-location: What the Drones Saw")
	_ql.accept_quest("what_the_drones_saw")
	var trigger: QuestTrigger3D = _scene.get_node("QuestWorld/Trigger_perimeter_edge")
	_check(trigger.matches("frontier_far_edge"), "Perimeter's Edge answers to the 2D id frontier_far_edge")
	_player.global_position = trigger.global_position + Vector3.UP * 3.0
	for i in 60:
		await physics_frame
	_check(_ql.get_state("what_the_drones_saw") == QuestLog.STATE_COMPLETE, "walking into the Area3D completes it (player y %.1f)" % _player.global_position.y)

	print("[quest] ---- collect: Comfort Food")
	var tamsin: Npc3D = npcs.spawned["NPC_Tamsin"]
	_check(tamsin.quest_marker() == "available", "Tamsin shows '!'")
	await _talk(tamsin, "accept")
	var picks := _scene.get_node("QuestWorld").get_children().filter(func(n: Node) -> bool: return n is Gatherable and n.collect_type == "sporeleaf")
	for p: Node3D in picks:                   # gathered: walk up, right-click (gather()), the cast bar, the bundle
		_player.global_position = p.global_position + Vector3(1.0, 0.3, 0.0)
		for i in 15:
			await physics_frame
		_player.gather(p)
		for i in 150:
			await physics_frame
	print("[quest] after %d gathers: %s" % [picks.size(), _ql.get_objective_text("comfort_food")])
	_check(_ql.get_state("comfort_food") == QuestLog.STATE_COMPLETE and int(_ql.quest_items.get("Sporeleaf Bundle", 0)) == 5,
		"5 Sporeleaf gathered complete it (5 Sporeleaf Bundles in the quest items)")
	var xp_before := _ql.xp
	await _talk(tamsin, "turn_in")
	var food_xp := float(QuestData.get_quest_data("comfort_food").rewards.xp)
	_check(_ql.get_state("comfort_food") == QuestLog.STATE_TURNED_IN and _ql.xp == xp_before + food_xp and not _ql.quest_items.has("Sporeleaf Bundle"),
		"turned in to Tamsin (+%.0f XP), the bundles handed over" % food_xp)
	var stew: Item = _ql.bags.get_item(_ql.bags.slots.find_custom(func(it: Variant) -> bool: return it != null and it.item_name == "Tamsin's Stew"))
	_check(_ql.bags.used_slots() == 1 and stew != null and stew.slot_type == "augment" and stew.vitality == 5.0, "item reward goes into the bags (%s)" % [stew.to_dict() if stew else "missing"])
	var saved: Dictionary = _ql.to_save_dict()
	var reloaded := QuestLog.new()
	reloaded.apply_save_dict(saved)
	_check(reloaded.bags.count_of("Tamsin's Stew") == 1, "the bags are saved with the progress")
	reloaded.free()

	print("[quest] ---- talk-to and deliver (test-only quests)")
	QuestData.register({"id": "verify_talk", "title": "Verify: Talk", "giver": "Tech-Adept Mira Sennit", "prerequisite": "",
		"objective": {"type": "talk", "npc": "Pip", "label": "Speak to Pip.", "lines": ["(verify) Pip heard you."]},
		"rewards": {"xp": 1.0}, "dialogue": {"available": ["(verify) talk to Pip"], "ready": ["(verify) done"]}})
	QuestData.register({"id": "verify_deliver", "title": "Verify: Deliver", "giver": "Tech-Adept Mira Sennit", "prerequisite": "",
		"objective": {"type": "deliver", "item": "Sealed Message", "count": 1, "npc": "Trader Sol",
			"give_on_accept": {"item": "Sealed Message", "count": 1}},
		"rewards": {"credits": 1}, "dialogue": {"available": ["(verify) deliver to Sol"], "ready": ["(verify) done"]}})
	_ql.accept_quest("verify_talk")
	_ql.accept_quest("verify_deliver")
	_check(int(_ql.quest_items.get("Sealed Message", 0)) == 1, "deliver item handed over on accept")
	seen = await _talk(npcs.spawned["NPC_Pip"], "close")
	_check(seen[0] == "(verify) Pip heard you." and _ql.get_state("verify_talk") == QuestLog.STATE_COMPLETE, "talking to Pip completes the talk-to objective")
	seen = await _talk(npcs.spawned["NPC_Vendor"], "close")
	_check(seen[0] == "(You hand over Sealed Message.)" and _ql.get_state("verify_deliver") == QuestLog.STATE_COMPLETE
			and not _ql.quest_items.has("Sealed Message"), "talking to Trader Sol delivers the item")
	QuestData.unregister("verify_talk")
	QuestData.unregister("verify_deliver")

	_ql.reset()
	print("[quest] all ok: ", _ok)
	quit()


## Walks up to the NPC, presses F, reads every line (Space), then ends with `finish`:
## "accept" / "turn_in" (Space on the last line) or "close" (Esc). Returns the lines shown.
func _talk(npc: Npc3D, finish: String) -> Array[String]:
	var fwd := -npc.global_basis.z
	for a in [0.0, PI / 2, -PI / 2, PI]:
		var d := fwd.rotated(Vector3.UP, a)
		_player.global_position = npc.global_position + d * 1.8 + Vector3.UP * 0.1
		for i in 8:
			await physics_frame
		if Interaction.flat_distance(_player, npc) < 2.6:
			break
	Input.parse_input_event(_action("interact", true))
	await process_frame
	Input.parse_input_event(_action("interact", false))
	await process_frame
	var lines: Array[String] = []
	if not _box.is_open():
		_check(false, "dialogue opened with %s" % npc.display_name)
		return lines
	lines.append(_box.current_text())
	for i in 20:
		if not _box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
			break
		_key(KEY_SPACE)
		await process_frame
		lines.append(_box.current_text())
	var buttons: Node = _box.get_node("Root/Panel/Info/Buttons")
	match finish:
		"accept":
			_check(buttons.get_node("AcceptButton").visible, "%s: Accept offered" % npc.display_name)
			_key(KEY_SPACE)
		"turn_in":
			_check(buttons.get_node("TurnInButton").visible, "%s: Turn In offered" % npc.display_name)
			_key(KEY_SPACE)
		_:
			_key(KEY_ESCAPE)
	await process_frame
	print("[quest] talked to %s (%s): %d lines, first \"%s\"" % [npc.display_name, finish, lines.size(), lines[0].left(70)])
	return lines


func _settle() -> void:
	for i in 3:
		await process_frame


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _action(action: String, pressed: bool) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	return ev


func _check(cond: bool, what: String) -> void:
	print("[quest]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
