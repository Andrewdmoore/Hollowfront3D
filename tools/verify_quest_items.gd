extends SceneTree
## Quest items as real objects (headless):
##   godot --headless --path . -s res://tools/verify_quest_items.gd
##   godot --path . --resolution 1920x1080 -s res://tools/verify_quest_items.gd -- --shots   (also saves every quest
##                                                  item in the world to assets/renders/quest_items/world_<id>.png)
## Runs in the test sandbox (tools/test_env.gd). Covers: the audit (every quest that gathers, loots or carries an item
## has it in data/quest_items.json with its model and 64x64 icon; every gather / use / story item lies in the world,
## and no old walk-over pickup is left); gathering -- only while a quest needs it (sparkle, light, name; otherwise F
## skips it and a right-click says so), the gather cursor over it, right-click walks over, the kneel pose and the
## "Gathering..." cast bar (1.5 s), moving or taking damage interrupts it (nothing gathered, still there), finishing
## puts the item in your quest items and counts for the quest, the object goes and respawns, walking over one does
## nothing; a "use" object (a road beacon) relights instead of vanishing and gives no item; mob drops -- a quest's
## drone kill drops its item into the corpse (shown in the loot window, picked out as quest loot), looting counts
## it, nothing drops once the objective is met; a story drop (the Heavy Drone's memory core) lies on the wreck as
## itself until looted; the quest items show their icons and a "Quest Item" tooltip (not sellable or destroyable:
## they never enter the bags) in the bags' quest row and the quest log; turning in hands them over, abandoning drops
## them; Vex's ledger lies on his desk as itself.

const TestEnv := preload("res://tools/test_env.gd")
const SHOT_DIR := "res://assets/renders/quest_items"

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []
var _shots := false


func _initialize() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	if not TestEnv.start(self, "verify_quest_items"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	await _frames(30)
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	_scene.get_node("Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	_player.god_mode = false
	await _audit()
	await _gathering()
	await _use_object()
	await _drops()
	await _ui_and_abandon()
	if _shots:
		await _world_shots()
	print("[qitems] %s" % ("ALL PASS" if _ok else "SOME CHECKS FAILED"))
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ the audit
func _audit() -> void:
	print("[qitems] ---- the audit")
	var missing: Array[String] = []
	var needs := {}
	for quest_id in QuestData.get_quest_ids():
		var o: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		match String(o.get("type", "")):
			"collect":
				if QuestItems.for_collect(String(o.target)) == "":
					missing.append("%s: %s" % [quest_id, o.target])
				else:
					needs[String(o.target)] = quest_id
			"kill_collect":
				if QuestItems.id_named(String(o.item.item_name)) == "":
					missing.append("%s: %s" % [quest_id, o.item.item_name])
			"deliver":
				if QuestItems.id_named(String(o.item)) == "":
					missing.append("%s: %s" % [quest_id, o.item])
		var give := String(o.get("give_on_accept", {}).get("item", ""))
		if give != "" and QuestItems.id_named(give) == "":
			missing.append("%s: %s (handed over)" % [quest_id, give])
	_check(missing.is_empty(), "every quest that gathers, loots or carries an item has it in the registry (%d items; missing %s)" % [QuestItems.ids().size(), missing])
	var no_model := QuestItems.ids().filter(func(id: String) -> bool: return not ResourceLoader.exists(QuestItems.model_path(id)))
	var no_icon := QuestItems.ids().filter(func(id: String) -> bool:
		var t := QuestItems.icon(id)
		return t == null or t.get_width() != 64 or t.get_height() != 64)
	_check(no_model.is_empty() and no_icon.is_empty(), "each has its world model and a 64x64 icon (no model %s, no icon %s)" % [no_model, no_icon])
	var placed := {}
	for g: Gatherable in get_nodes_in_group(&"gatherables"):
		placed[g.collect_type] = int(placed.get(g.collect_type, 0)) + 1
	var unplaced: Array[String] = []
	for t: String in needs:
		if t != "vex_ledger" and not placed.has(t):
			unplaced.append(t)
	_check(unplaced.is_empty() and placed.size() >= 24, "every gathered / used / story item lies in the world (%d kinds, %d objects; unplaced %s)" % [placed.size(), get_nodes_in_group(&"gatherables").size(), unplaced])
	var old := _scene.find_children("Pickup_*", "", true, false).size()
	_check(old == 0 and not ResourceLoader.exists("res://scripts/quests/collectible_3d.gd"), "no old walk-over pickups left")
	var ledger := _scene.find_child("VexLedger", true, false)
	_check(ledger != null and ledger.find_child("Model", false, false) != null, "Vex's ledger lies on his desk as itself")


# ------------------------------------------------------------------ gathering
func _gathering() -> void:
	print("[qitems] ---- gathering (Comfort Food: Sporeleaf)")
	var leaves := _gatherables("sporeleaf")
	var g: Gatherable = leaves[0]
	await _stand_near(g, 1.0)
	_check(not g.can_interact() and Interaction.instance().nearest_in_range() != g, "no quest: it's just a plant (F skips it)")
	_check(not _player.gather(g) and _messages[-1].contains("don't need"), "right-click without the quest: \"%s\"" % _messages[-1])
	var sparkle := g.find_children("*", "GPUParticles3D", true, false)
	_check(not sparkle.is_empty() and not (sparkle[0] as GPUParticles3D).emitting, "no sparkle while nobody needs it")
	_ql.accept_quest("comfort_food")
	await _frames(3)
	_check(g.can_interact() and (sparkle[0] as GPUParticles3D).emitting and (g.get_node("NameLabel") as Label3D).visible,
		"with the quest: it sparkles, a light picks it out, its name shows")
	_check(Interaction.instance().nearest_in_range() == g, "F reaches it")
	var cam := _player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	_player.face_point(g.global_position)
	await _frames(5)
	_player.call("_hover_cursor", cam.unproject_position(g.global_position + Vector3.UP * 0.25))
	var on: bool = _player.gather_cursor_on()
	_player.call("_hover_cursor", Vector2(5, 5))
	_check(on and not _player.gather_cursor_on(), "the cursor turns into the gather hand over it, and back")
	# from further away: right-click walks over, then kneels and casts
	await _stand_near(g, 5.0)
	_player.gather(g)
	await _until(func() -> bool: return _player.is_gathering(), 400)
	var ab: AbilitySystem = _player.abilities
	var a: Ability = ab.active_cast.get("ability") if ab.is_casting() else null
	_check(a != null and a.ability_name == "Gathering..." and is_equal_approx(ab.cast_duration(a), 1.5) and _player.emote == "gather"
		and Vector2(g.global_position.x - _player.global_position.x, g.global_position.z - _player.global_position.z).length() < 1.4,
		"right-click from 5 m: walks over, kneels (the gather pose) with a \"Gathering...\" cast bar of 1.5 s")
	var hud := _scene.get_node_or_null("CombatHud")
	await _frames(10)
	var bar_text := ""
	for l: Label in (hud.find_children("*", "Label", true, false) if hud else []):
		if l.text == "Gathering..." and l.is_visible_in_tree():
			bar_text = l.text
	_check(bar_text == "Gathering...", "the cast bar shows it")
	# interrupted by moving
	var have := int(_ql.quest_items.get("Sporeleaf Bundle", 0))
	Input.action_press(&"move_up")
	await _frames(8)
	Input.action_release(&"move_up")
	await _frames(100)
	_check(not _player.is_gathering() and int(_ql.quest_items.get("Sporeleaf Bundle", 0)) == have and g.can_interact() and _player.emote != "gather",
		"moving interrupts it: nothing gathered, still there")
	# interrupted by damage
	await _stand_near(g, 1.0)
	_player.gather(g)
	await _frames(30)
	_player.take_damage(3.0, "Test")
	await _frames(100)
	_check(not _player.is_gathering() and int(_ql.quest_items.get("Sporeleaf Bundle", 0)) == have and g.can_interact(), "taking damage interrupts it too")
	_player.heal(100.0)
	# finished
	await _stand_near(g, 1.0)
	_player.gather(g)
	await _frames(60)
	_check(_player.is_gathering(), "(gathering: half way)")
	await _frames(45)
	_check(int(_ql.quest_items.get("Sporeleaf Bundle", 0)) == have + 1 and _ql.get_progress("comfort_food") == 1 and _messages[-1].contains("Sporeleaf Bundle"),
		"1.5 s later: the Sporeleaf Bundle in your quest items, 1/5 for Comfort Food (\"%s\")" % _messages[-1])
	var model := g.get_node("Model") as Node3D
	_check(g.taken and not model.visible and not g.can_interact() and Interaction.instance().nearest_in_range() != g, "the plant is gone")
	g.respawn_time = 2.0
	g.set("_respawn_left", 2.0)
	await _frames(140)
	_check(not g.taken and model.visible and g.can_interact(), "and grows back after its respawn time")
	# walking over one does nothing (no walk-over pickups)
	var g2: Gatherable = leaves[1]
	_player.global_position = g2.global_position + Vector3.UP * 0.2
	await _frames(30)
	_check(not g2.taken and _ql.get_progress("comfort_food") == 1, "walking over one doesn't pick it up")
	# the rest: quest credit to completion and the hand-in
	for k in range(1, leaves.size()):
		var gk: Gatherable = leaves[k]
		await _stand_near(gk, 1.0)
		_player.gather(gk)
		await _frames(110)
	if _ql.get_progress("comfort_food") < 5:
		await _stand_near(g, 1.0)
		_player.gather(g)
		await _frames(110)
	_check(_ql.get_state("comfort_food") == QuestLog.STATE_COMPLETE and int(_ql.quest_items.get("Sporeleaf Bundle", 0)) == 5,
		"five gathered: Comfort Food complete (%s)" % _ql.get_objective_text("comfort_food"))
	_check(not leaves.any(func(x: Gatherable) -> bool: return x.can_interact()), "done: no more Sporeleaf to gather (none sparkle)")
	_ql.turn_in("comfort_food")
	_check(not _ql.quest_items.has("Sporeleaf Bundle"), "turned in: the bundles go to Tamsin")


func _use_object() -> void:
	print("[qitems] ---- a use object (Light the Way: the road beacons)")
	_ql.accept_quest("light_the_way")
	var b: Gatherable = _gatherables("dead_beacon")[0]
	await _stand_near(b, 1.0)
	_player.gather(b)
	await _until(func() -> bool: return _player.is_gathering(), 60)
	var label: String = (_player.abilities.active_cast.get("ability") as Ability).ability_name if _player.abilities.is_casting() else ""
	await _frames(110)
	var lit := b.find_children("*", "OmniLight3D", false, false).filter(func(l: OmniLight3D) -> bool: return l.visible and l.light_energy > 1.0)
	_check(label == "Swapping the cell..." and _ql.get_progress("light_the_way") == 1 and (b.get_node("Model") as Node3D).visible and not lit.is_empty()
		and not _ql.quest_items.has("Road Beacon"), "\"Swapping the cell...\": the beacon stays and lights up, 1/4, no item")


# ------------------------------------------------------------------ mob drops
func _drops() -> void:
	print("[qitems] ---- mob drops")
	_ql.accept_quest("drinks_on_the_drone")
	var at := Leveling.centre("supply_camp")
	var corpse := await _kill("sentry_drone", at)
	var qi := corpse.items.filter(func(it: Item) -> bool: return it.slot_type == "quest") if corpse else []
	_check(qi.size() == 1 and qi[0].item_name == "Intact Power Cell", "a Supply Camp drone drops an Intact Power Cell into its loot")
	var lw := _scene.get_node("LootWindow")
	_player.global_position = corpse.global_position + Vector3(1.0, 0.5, 0.0)
	await _frames(10)
	lw.open(corpse)
	await _frames(3)
	var texts: PackedStringArray = lw.row_texts()
	var qrow := lw.find_children("*", "Button", true, false).filter(func(r: Node) -> bool: return r.has_meta(&"quest"))
	_check(texts.has("Intact Power Cell  (Quest)") and qrow.size() == 1, "the loot window shows it, picked out as quest loot (%s)" % [texts])
	if _shots:
		await _shot("loot_window_quest_item")
	corpse.take_item(corpse.items.find(qi[0]))
	lw.close()
	_check(_ql.get_progress("drinks_on_the_drone") == 1 and int(_ql.quest_items.get("Intact Power Cell", 0)) == 1, "looted: 1/6, in your quest items")
	var kill_only := await _kill("sentry_drone", at)
	_check(_ql.get_progress("drinks_on_the_drone") == 1, "a kill alone doesn't count: the loot does")
	_ql.loot_quest_item("Intact Power Cell")
	for i in 4:
		_ql.loot_quest_item("Intact Power Cell")
	var after := await _kill("sentry_drone", at)
	var more := after.items.filter(func(it: Item) -> bool: return it.slot_type == "quest") if after else []
	_check(_ql.get_state("drinks_on_the_drone") == QuestLog.STATE_COMPLETE and more.is_empty(), "six looted: complete, and no more drop")
	if kill_only:
		kill_only.queue_free()
	print("[qitems] ---- a story drop on the body (Ghosts in the Machine)")
	_ql.accept_quest("ghosts_in_the_machine")
	var wreck := await _kill("heavy_drone", Leveling.centre("foundry"))
	var on_body := wreck.get_node_or_null("QuestDrop_drone_memory_core") if wreck else null
	_check(on_body != null and (on_body as Node3D).visible, "the Heavy Drone's memory core lies on the wreck as itself")
	if _shots and wreck:
		var wc := Camera3D.new()
		_scene.add_child(wc)
		wc.current = true
		_player.global_position = wreck.global_position + Vector3(4.0, 0.5, 0.0)
		wc.global_position = wreck.global_position + Vector3(1.8, 1.5, 1.6)
		wc.look_at(wreck.global_position + Vector3(0.3, 0.2, 0.2), Vector3.UP)
		await _frames(15)
		await _shot("world_drone_memory_core_on_wreck")
		wc.queue_free()
		(_player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).current = true
	wreck.take_item(wreck.items.find_custom(func(it: Item) -> bool: return it.item_name == "Drone Memory Core"))
	await _frames(3)
	_check(_ql.get_state("ghosts_in_the_machine") == QuestLog.STATE_COMPLETE and wreck.get_node_or_null("QuestDrop_drone_memory_core") == null,
		"looted: the quest complete, the core off the wreck")


# ------------------------------------------------------------------ the UI, selling, abandoning
func _ui_and_abandon() -> void:
	print("[qitems] ---- bags, quest log, abandon")
	var bags := _scene.get_node("Bags")
	bags.toggle()
	await _frames(3)
	var qslots := bags.find_children("*", "Panel", true, false).filter(func(s: Node) -> bool: return s is ItemSlot and s.get("_quest_name") != "")
	var with_icon := qslots.filter(func(s: ItemSlot) -> bool: return s.icon_texture() != null)
	_check(not qslots.is_empty() and with_icon.size() == qslots.size(), "the bags' quest row: %d quest items, each with its icon" % qslots.size())
	var tip := (qslots[0] as ItemSlot)._make_custom_tooltip("") as Control if not qslots.is_empty() else null
	var tip_text := " ".join(tip.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)) if tip else ""
	_check(tip_text.contains("Quest Item") and tip_text.contains("Can't be sold or destroyed"), "its tooltip: Quest Item, can't be sold or destroyed")
	if _shots:
		await _shot("bags_quest_row")
	bags.toggle()
	_check(not _ql.bags.slots.any(func(it: Variant) -> bool: return it != null and (it as Item).slot_type == "quest"),
		"quest items never enter the bags (nothing to sell or destroy)")
	var log_panel := _scene.get_node("QuestLogPanel")
	log_panel.toggle()
	log_panel.call("_select_quest", "drinks_on_the_drone")
	await _frames(3)
	var row := log_panel.find_child("QuestItem", true, false)
	_check(row != null and (row.find_children("*", "Panel", true, false)[0] as ItemSlot).icon_texture() != null, "the quest log shows the quest's item with its icon")
	if _shots:
		await _shot("quest_log_quest_item")
	log_panel.toggle()
	_ql.accept_quest("stone_eggs")
	_ql.record_collect("egg_fragment")
	_check(int(_ql.quest_items.get("Egg Fragment", 0)) == 1, "(an Egg Fragment gathered)")
	_ql.abandon("stone_eggs")
	_check(not _ql.quest_items.has("Egg Fragment"), "abandoning a quest drops its items")


# ------------------------------------------------------------------ the screenshots
## Every gather / use / story item where it lies (its quest active: sparkling), one close-up each from a shot camera
## (the player hidden), pulled in when a wall is between it and the item.
func _world_shots() -> void:
	print("[qitems] ---- world shots")
	var cam := Camera3D.new()
	cam.fov = 55.0
	_scene.add_child(cam)
	cam.current = true
	(_player.get_node("Visual") as Node3D).visible = false
	var done := {}
	for g: Gatherable in get_nodes_in_group(&"gatherables"):
		if done.has(g.collect_type):
			continue
		done[g.collect_type] = true
		for quest_id in QuestData.get_quest_ids():
			var o: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
			if String(o.get("type", "")) == "collect" and String(o.target) == g.collect_type and _ql.get_state(quest_id) == QuestLog.STATE_NOT_STARTED:
				_ql.accept_quest(quest_id)
		g.taken = false
		g.call("_refresh")
		_player.global_position = g.global_position + Vector3(0, 0.3, 4.0)      # (near, for the lights and LOD)
		await _frames(10)
		var big := g.collect_type in ["dead_beacon", "array_fuse", "hangar_crate", "supply_crate"]
		var focus := g.global_position + Vector3.UP * (0.45 if big else 0.12)
		var best := Vector3.ZERO
		for k in 8:                                 # the clearest of eight directions round it
			var dir := Vector3(cos(k * TAU / 8.0), 0.0, sin(k * TAU / 8.0))
			var want := focus + dir * (1.9 if big else 1.0) + Vector3.UP * (1.0 if big else 0.7)
			var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(focus, want, 1))
			var at := want if hit.is_empty() else focus.lerp(hit.position, 0.85)
			if at.distance_to(focus) > best.distance_to(focus) or best == Vector3.ZERO:
				best = at
		cam.global_position = best
		cam.look_at(focus, Vector3.UP)
		await _frames(12)
		await _shot("world_" + g.item_id)
	(_player.get_node("Visual") as Node3D).visible = true
	cam.queue_free()


# ------------------------------------------------------------------ helpers
func _gatherables(collect_type: String) -> Array:
	return get_nodes_in_group(&"gatherables").filter(func(g: Gatherable) -> bool: return g.collect_type == collect_type)


func _stand_near(g: Node3D, dist: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = g.global_position + Vector3(dist, 0.4, 0.0)
	await _frames(20)


## Kills `type` at `at` (by the player): its corpse (null if none).
func _kill(type: String, at: Vector3) -> LootCorpse:
	var e := EnemySpawnPoint.create_enemy(type)
	e.level = Leveling.level_for(type, at)
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 60, at + Vector3.DOWN * 60, 1))
	e.position = hit.position if not hit.is_empty() else at
	var before := _scene.get_children().filter(func(c: Node) -> bool: return c is LootCorpse)
	_scene.get_node("Enemies").add_child(e)
	await physics_frame
	for i in 30:
		if not is_instance_valid(e) or e.is_dead():
			break
		e.take_damage(e.max_health + 10.0, false, _player)
	await _frames(5)
	for c in _scene.get_children():
		if c is LootCorpse and not before.has(c):
			return c
	return null


## Points the camera (and the body) at `p`.
func _aim_at(p: Vector3) -> void:
	_player.face_point(p)
	var piv := _player.get("_pivot") as Node3D
	var d := p - _player.global_position
	if piv:
		piv.global_rotation.y = atan2(-d.x, -d.z)
		var arm := _player.get("_arm") as Node3D
		if arm:
			arm.rotation.x = deg_to_rad(-22.0)
			arm.set("spring_length", 3.2)


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call():
			return
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(4)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var img := root.get_texture().get_image()
	if img:
		img.save_png(ProjectSettings.globalize_path(SHOT_DIR.path_join(name + ".png")))
		print("[qitems]   shot %s" % name)


func _check(ok: bool, what: String) -> void:
	print("[qitems] %s %s" % ["PASS" if ok else "FAIL", what])
	_ok = _ok and ok
