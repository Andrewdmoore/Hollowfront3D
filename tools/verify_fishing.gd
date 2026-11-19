extends SceneTree
## Angling at Pip's pool (Batch 7b):
##   godot --headless --path . -s res://tools/verify_fishing.gd
##   godot --path . --resolution 1920x1080 -s res://tools/verify_fishing.gd -- --shots   (also saves the screenshots
##                                                                                         to assets/renders/fishing/)
## Runs in the test sandbox (tools/test_env.gd). Covers: the data (the 2D catch table and log, each catch's icon,
## Tamsin's dishes); the pool (found on its water mesh, an interactable with a pick area, F reaches it from the rim);
## no fishing before Pip teaches it; Pip's first meeting teaches Angling and hands over the Rusty Fishing Rod on its
## line (a catalog Tool with a model; required level 1), and a spare when it's lost; fishing needs the rod in the Tool
## slot; a cast (the rod in the hand, the cast pose, the bobber out on its line in the water) -> the wait -> a bite (the
## bobber dips, a splash, a sound) -> the minigame (a HUD overlay; Space doesn't jump) -> a win (the catch in the bags,
## Angling XP, a new log entry, the chat line, Pip's reaction over his head) and a loss (nothing; it got away); moving
## breaks the line off; Angling levels (2D 25 + 15 x level), the catch zone growing with level, difficulty by rarity,
## level-gated and level-weighted rolls; full bags; the character sheet's Proficiencies (Angling level and XP) and the
## Collections Fishing tab (found entries readable, the rest "???"); selling to Sol; Tamsin's Cook button; the Tank
## Wraith line (not offered below Angling 20; Pip offers it at 20 -> the First Skitter -> Writhing Bait -> She Rises:
## the Wraith encounter at the pool, an escape keeps the bait, the catch -> Credits, Pip's Lucky Lure (a Relic Tool,
## level 1, a wider zone) and the legendary log entry); Pip's line isn't part of the zone's completion; the save keeps it.

const TestEnv := preload("res://tools/test_env.gd")
const SHOT_DIR := "res://assets/renders/fishing"

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _spot: FishingSpot
var _pip: Node3D
var _box: Node
var _messages: Array[String] = []
var _shots := false


func _initialize() -> void:
	_shots = OS.get_cmdline_user_args().has("--shots")
	if not TestEnv.start(self, "verify_fishing"):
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
	_box = _scene.get_node("DialogueBox")
	_spot = _scene.find_child("FishingSpot_PipsPool", true, false) as FishingSpot
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == "NPC_Pip":
			_pip = n
	await _data()
	await _pool()
	await _teach()
	await _fish_win()
	await _fish_lose()
	await _breaks_off()
	await _levels_and_rolls()
	await _ui()
	await _sell_and_cook()
	await _wraith()
	await _save()
	print("[fish] %s" % ("ALL PASS" if _ok else "SOME CHECKS FAILED"))
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ the data
func _data() -> void:
	print("[fish] ---- the data")
	var names := Angling.catches().map(func(c: Dictionary) -> String: return String(c.name))
	var two_d := ["Filter-Eel", "Rust-Carp", "Coolant-Shrimp", "Old Boot", "Void-Angler", "Circuit Jellyfish", "Thermal Slug", "Memory Leech", "Tank Wraith"]
	var missing := two_d.filter(func(n: String) -> bool: return not names.has(n))
	var pond := Angling.catches().filter(func(c: Dictionary) -> bool: return String(c.get("pool", "pips_pool")) == "arboretum_pond").size()
	_check(missing.is_empty() and names.size() == 12 + pond and pond == 7, "the catch table: the 2D catches and log, and Outpost-42's pond (%d entries, %d from the pond; missing %s)" % [names.size(), pond, missing])
	var kinds := {}
	for c: Dictionary in Angling.catches():
		kinds[String(c.kind)] = true
	_check(kinds.has("fish") and kinds.has("salvage") and kinds.has("lore") and kinds.has("junk") and kinds.has("legendary"),
		"fish, salvage, lore finds, junk and the legendary Tank Wraith (%s)" % [kinds.keys()])
	var no_icon := names.filter(func(n: String) -> bool: return UIIcons.ui(n) == null)
	_check(no_icon.is_empty(), "every catch has its icon (missing %s)" % [no_icon])
	var bad_tier := Angling.catches().filter(func(c: Dictionary) -> bool: return not Item.RARITY_IDS.values().has(String(c.rarity)))
	_check(bad_tier.is_empty() and float(Angling.catch_entry(Angling.WRAITH).weight) == 0.0,
		"rarities are Hollowfront tiers; the Wraith never comes to normal bait (weight 0)")
	var dish := Angling.dish_for("Filter-Eel")
	_check(dish != null and dish.is_consumable() and GearCatalog.icon(dish) != null, "Tamsin's dishes are consumables with icons (%s)" % (dish.item_name if dish else "-"))


# ------------------------------------------------------------------ the pool
func _pool() -> void:
	print("[fish] ---- the pool")
	_check(_spot != null and _spot.is_in_group(&"interactable"), "the pool is fishable: FishingSpot_PipsPool, an interactable")
	if _spot == null:
		_finish_early()
		return
	_check(absf(_spot.centre.x - -26.4) < 0.3 and absf(_spot.centre.z - -23.0) < 0.3 and absf(_spot.radius - 2.0) < 0.2,
		"it sits on Pip's pool, the north-west corner (centre %s, radius %.2f)" % [_spot.centre, _spot.radius])
	var area := _spot.get_node("PickArea") as Area3D
	_check(area != null and (area.collision_layer & Targeting.PICK_LAYER) != 0, "a right-click on the water picks it (its pick area)")
	_check(_pip != null and _pip.global_position.distance_to(_spot.centre) < 6.0, "Pip stands by it")
	await _stand_at_rim()
	_check(Interaction.instance().nearest_in_range() == _spot, "F at the rim reaches the pool")
	var at := _player.global_position
	_player.global_position = _pip.global_position + (_spot.centre - _pip.global_position).normalized() * 1.0 + Vector3.UP * 0.3
	await _frames(15)
	_check(Interaction.instance().nearest_in_range() == _pip, "F by Pip talks to Pip, not his pool")
	_player.global_position = at
	await _frames(15)
	_check(not _spot.begin(_player) and _messages[-1].contains("Pip"), "no fishing before Pip teaches it: \"%s\"" % _messages[-1])


# ------------------------------------------------------------------ Pip teaches
func _teach() -> void:
	print("[fish] ---- Pip teaches Angling")
	_player.global_position = _pip.global_position + (_spot.centre - _pip.global_position).normalized() * 1.2 + Vector3.UP * 0.3
	await _frames(20)
	_pip.interact()
	await _frames(2)
	var lines: Array = _box.get("_lines")
	var gift := int(_box.get("_gift_line"))
	_check(_box.is_open() and lines.size() == 7 and gift == 4, "Pip's first meeting: %d lines, the rod on line %d" % [lines.size(), gift + 1])
	for i in 3:
		_box.call("_advance")
	_check(not Angling.knows() and _ql.bags.count_of("Rusty Fishing Rod") == 0, "no rod before his rod line")
	_box.call("_advance")
	var rod := _bag_item("Rusty Fishing Rod")
	_check(Angling.knows() and rod != null and rod.slot_type == "tool" and GearCatalog.has_model(rod.gear_id) and rod.required_level() == 1,
		"\"Here. Take this rod.\" -> Angling learned, the Rusty Fishing Rod in the bags (a Tool with its gear model, level 1)")
	_check(String(_box.call("current_text")).contains("Take this rod"), "that's the line: %s" % String(_box.call("current_text")).left(40))
	while _box.get("_line_index") < lines.size() - 1:
		_box.call("_advance")
	_check(String(_box.call("current_text")).contains("Welcome"), "and he finishes his lines")
	_box.call("_close")
	await _frames(2)
	await _stand_at_rim()
	_check(not _spot.begin(_player) and _messages[-1].contains("Tool slot"), "the rod has to be in the Tool slot: \"%s\"" % _messages[-1])
	_ql.bags.remove_at(_ql.bags.slots.find(rod))
	_check(not Angling.has_any_rod(), "(the rod lost)")
	_player.global_position = _pip.global_position + (_spot.centre - _pip.global_position).normalized() * 1.2 + Vector3.UP * 0.3
	await _frames(10)
	_pip.interact()
	await _frames(2)
	_check(Angling.has_any_rod() and (_box.get("_lines") as Array).has(String(Angling.data().teach.regift)), "lost it: Pip hands over a spare")
	_box.call("_close")
	_ql.gear.equip_from(_ql.bags, _ql.bags.slots.find(_bag_item("Rusty Fishing Rod")))
	_check(Angling.rod() != null and Angling.rod().item_name == "Rusty Fishing Rod", "the rod in the Tool slot")


# ------------------------------------------------------------------ a catch
func _fish_win() -> void:
	print("[fish] ---- cast, wait, bite, win")
	await _stand_at_rim()
	_spot.rng.seed = 7
	_spot.wait_override = 1.5
	var chat0 := Chat.instance().history.size()
	_spot.interact()
	await _frames(2)
	_check(_spot.stage == FishingSpot.Stage.CASTING and _player.holding_rod() and _player.emote == "fishing",
		"F casts: the rod in the hand (its model), the cast pose")
	var held := _player.find_child("Held_rusty_fishing_rod", true, false)
	_check(held != null and _player.find_children("Held_*", "", true, false).size() == 1, "the rod replaces the weapon in the hand")
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.WAITING, 120)
	var bob := _spot.bobber_position()
	var in_water := Vector2(bob.x - _spot.centre.x, bob.z - _spot.centre.z).length() < _spot.radius - 0.2 and absf(bob.y - _spot.centre.y) < 0.05
	var line_on := _spot.find_children("Line_*", "MeshInstance3D", false, false).filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
	_check(in_water and line_on >= 8, "the bobber lands in the water, on its line (%d segments from the rod tip)" % line_on)
	await _frames(40)
	var tip := _player.rod_tip() as Vector3
	var out := Vector2(tip.x - _player.global_position.x, tip.z - _player.global_position.z).length()
	_check(tip.y > _player.global_position.y + 1.6 and out > 0.6 and out < 2.0,
		"the rod held out over the water, the line from its tip (%.2f m up, %.2f m out)" % [tip.y - _player.global_position.y, out])
	if _shots:
		await _shot("01_waiting")
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.BITE, 200)
	var dip := _spot.bobber_position().y
	await _frames(6)
	var splash := _spot.find_children("*", "CPUParticles3D", false, false).size()
	var audio := _spot.get_node("Splash") as AudioStreamPlayer3D
	_check(_spot.stage == FishingSpot.Stage.BITE and splash > 0 and audio.stream != null and _spot.bobber_position().y < bob.y - 0.01,
		"a bite: the bobber dips (%.3f m), a splash, a sound" % (bob.y - minf(dip, _spot.bobber_position().y)))
	if _shots:
		await _shot("02_bite")
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.REELING, 120)
	var mg := _spot.minigame
	_check(mg.active and (mg.get_node("FishingPanel") as Control).visible and FishingSpot.reeling(), "the catch minigame: the HUD overlay")
	var entry := _spot.pending
	var have := _ql.bags.count_of(String(entry.name))
	if _shots:                                # (a moment of the fight, the zone on the fish)
		for i in 40:
			mg.press = 1 if mg.fish_pos > mg.zone_pos + mg.zone_size * 0.5 else 0
			await process_frame
		await _shot("03_minigame")
	await _reel(true)
	await _frames(3)
	_check(_spot.stage == FishingSpot.Stage.LANDED and _ql.bags.count_of(String(entry.name)) == have + 1,
		"won: the %s in the bags" % entry.name)
	_check(Angling.xp() > 0.0 and Angling.caught(String(entry.id)) == 1 and Angling.log_size() == 1,
		"Angling XP (%.0f) and a new log entry" % Angling.xp())
	_check(_messages[-1].begins_with("NEW CATCH: %s" % entry.name), "the chat line: \"%s\"" % _messages[-1])
	var pip_said := Chat.instance().history.slice(chat0).filter(func(m: Dictionary) -> bool: return m.channel == "say" and m.sender == "Pip")
	_check(not pip_said.is_empty(), "Pip reacts over his head: \"%s\"" % (pip_said[-1].text if pip_said else "-"))
	if _shots:
		await _frames(10)
		await _shot("04_caught")
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.IDLE, 200)
	_check(not _player.holding_rod() and _player.emote == "" and _player.find_children("Held_*", "", true, false).size() == 1,
		"done: the rod goes, the weapon's back in the hand")


func _fish_lose() -> void:
	print("[fish] ---- a loss")
	var xp0 := Angling.xp()
	var used := _ql.bags.used_slots()
	await _cast_to_reel()
	var y0 := _player.global_position.y
	var z0 := _spot.minigame.zone_pos
	_space(true)
	await _frames(20)
	_check(absf(_player.global_position.y - y0) < 0.05 and _spot.minigame.zone_pos > z0, "Space lifts the zone in the minigame: no jump")
	_space(false)
	await _reel(false)
	await _frames(3)
	_check(_spot.stage == FishingSpot.Stage.IDLE and Angling.xp() == xp0 and _ql.bags.used_slots() == used and _messages[-1].contains("got away"),
		"lost: nothing caught, no XP (\"%s\")" % _messages[-1])
	_check(_spot.minigame.result_text().contains("GOT AWAY"), "the overlay says so")


func _breaks_off() -> void:
	print("[fish] ---- the line breaks off")
	await _stand_at_rim()
	_spot.interact()
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.WAITING, 120)
	_player.global_position += Vector3(1.0, 0.0, 0.0)
	await _frames(3)
	_check(_spot.stage == FishingSpot.Stage.IDLE and _messages[-1].contains("reel in"), "moving reels the line in")
	await _stand_at_rim()
	_spot.interact()
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.WAITING, 120)
	_player.take_damage(5.0, "Test")
	await _frames(3)
	_check(_spot.stage == FishingSpot.Stage.IDLE, "taking damage too")
	_player.heal(100.0)


# ------------------------------------------------------------------ levels, rolls, difficulty
func _levels_and_rolls() -> void:
	print("[fish] ---- levels and rolls")
	_check(Angling.threshold(1) == 40.0 and Angling.threshold(10) == 175.0, "a level takes 25 + 15 x level XP (2D)")
	var lvl0 := Angling.level()
	var gained := Angling.gain_xp(Angling.threshold() - Angling.xp() + 1.0)
	_check(gained == 1 and Angling.level() == lvl0 + 1 and _messages[-1] == "Angling increased to %d!" % (lvl0 + 1), "a level up: \"%s\"" % _messages[-1])
	_check(Angling.zone_size(1) < Angling.zone_size(10) and is_equal_approx(Angling.zone_size(20), 0.45),
		"the catch zone grows with Angling (%.2f at 1, %.2f at 10, %.2f at 20: the 2D cap)" % [Angling.zone_size(1), Angling.zone_size(10), Angling.zone_size(20)])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var low := {}
	var high := {}
	for i in 3000:
		var a := String(Angling.roll(rng, 1).id)
		low[a] = int(low.get(a, 0)) + 1
		var b := String(Angling.roll(rng, 20).id)
		high[b] = int(high.get(b, 0)) + 1
	_check(not low.has("memory_leech") and not low.has("circuit_jellyfish") and not low.has(Angling.WRAITH) and not high.has(Angling.WRAITH),
		"level-gated catches don't bite early; the Wraith never comes to normal bait")
	_check(int(high.get("old_boot", 0)) < int(low.get("old_boot", 0)) and int(high.get("void_angler", 0)) > int(low.get("void_angler", 0)),
		"higher Angling: less junk (boots %d -> %d), more rare fish (Void-Anglers %d -> %d)" % [low.get("old_boot", 0), high.get("old_boot", 0), low.get("void_angler", 0), high.get("void_angler", 0)])
	var mg := _spot.minigame
	mg.manual = true
	mg.start(Angling.catch_entry("rust_carp"), 0.3)
	var easy := float(mg.get("_fish_speed"))
	mg.start(Angling.catch_entry("void_angler"), 0.3)
	var hard := float(mg.get("_fish_speed"))
	mg.start(Angling.catch_entry(Angling.WRAITH), 0.3)
	var legend := float(mg.get("_fish_speed"))
	mg.stop()
	mg.manual = false
	_check(easy < hard and hard < legend, "difficulty by rarity: the fish darts faster (%.1f / %.1f / %.1f)" % [easy, hard, legend])
	# full bags: the catch slips back
	var filler: Array[int] = []
	for i in _ql.bags.slots.size():
		if _ql.bags.slots[i] == null:
			var junk := Item.new()
			junk.item_name = "Test Brick %d" % i
			junk.slot_type = "offhand"
			_ql.bags.slots[i] = junk
			filler.append(i)
	var res := Angling.land(Angling.catch_entry("void_angler"))
	_check(not res.stored and _messages[-1].contains("slips back"), "full bags: \"%s\"" % _messages[-1])
	for i in filler:
		_ql.bags.slots[i] = null


# ------------------------------------------------------------------ the windows
func _ui() -> void:
	print("[fish] ---- the character sheet and the collections")
	var sheet := _scene.get_node("CharacterSheet") as CharacterSheet
	sheet.toggle()
	sheet.show_tab("Proficiencies")
	await _frames(3)
	var t := sheet.angling_text()
	_check(t.contains("Level %d / 25" % Angling.level()) and t.contains("/ %.0f XP" % Angling.threshold()), "Proficiencies: Angling's level and XP (%s)" % t)
	if _shots:
		await _shot("05_proficiencies")
	sheet.close()
	var col := _scene.get_node("Collections") as CollectionsPanel
	col.toggle()
	col.show_tab("fishing")
	await _frames(3)
	var page := col.get_node("Panel").find_child("Page_fishing", true, false) as Control
	var found := 0
	var hidden := 0
	for b: Button in page.find_children("Fish_*", "Button", true, false):
		if b.disabled:
			hidden += 1 if b.text == "???" else 0
		else:
			found += 1
	_check(found == Angling.log_size() and found + hidden == Angling.log_total(), "the Fishing tab: %d found, %d \"???\"" % [found, hidden])
	var first := ""
	for c: Dictionary in Angling.catches():
		if Angling.caught(String(c.id)) > 0:
			first = String(c.id)
			break
	var fb := page.find_child("Fish_" + first, true, false) as Button
	if fb:
		fb.pressed.emit()
	_check(fb != null and col.reading_title() == String(Angling.catch_entry(first).get("name", "-")) and col.reading_text() == String(Angling.catch_entry(first).get("flavor", "-")),
		"a found catch reads its log entry (%s)" % col.reading_title())
	if _shots:
		await _shot("06_collections")
	col.close()


# ------------------------------------------------------------------ Sol and Tamsin
func _sell_and_cook() -> void:
	print("[fish] ---- Sol buys, Tamsin cooks")
	var eel := Angling.make_item(Angling.catch_entry("filter_eel"))
	eel.stack_count = 3
	_ql.bags.add_item(eel)
	var carp := Angling.make_item(Angling.catch_entry("rust_carp"))
	_ql.bags.add_item(carp)
	var cr := _ql.credits
	var sol := Vendor.for_npc("NPC_Vendor")
	var carps := _bag_item("Rust-Carp").stack_count
	var pay := sol.sell(_ql.bags.slots.find(_bag_item("Rust-Carp")))
	_check(pay == 4 * carps and _ql.credits == cr + pay, "Sol buys Rust-Carp: %d for %d Credits (4 each)" % [carps, pay])
	var tamsin: Node3D = null
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == "NPC_Tamsin":
			tamsin = n
	_player.global_position = tamsin.global_position + Vector3(1.2, 0.3, 0.0)
	await _frames(15)
	tamsin.interact()
	await _frames(2)
	while _box.get("_line_index") < (_box.get("_lines") as Array).size() - 1:
		_box.call("_advance")
	var cook := _box.get("_cook_button") as Button
	_check(cook.visible, "Tamsin: a Cook button while you carry fish (\"%s\")" % String(_box.call("current_text")).left(50))
	cook.pressed.emit()
	await _frames(2)
	_check(_ql.bags.count_of("Filter-Eel") == 0 and _ql.bags.count_of("Grilled Filter-Eel") >= 3 and _messages[-1].contains("Grilled Filter-Eel x"),
		"she cooks them: \"%s\"" % _messages[-1])
	var dish_at := _ql.bags.slots.find(_bag_item("Grilled Filter-Eel"))
	_player.take_damage(30.0, "Test")
	_check(_ql.bags.use_item(dish_at, _player), "a dish is eaten like a ration")
	_player.heal(500.0)


# ------------------------------------------------------------------ the Tank Wraith
func _wraith() -> void:
	print("[fish] ---- the Tank Wraith")
	_ql._set_state("the_pool_filter", QuestLog.STATE_TURNED_IN, 1)      # (Pip's other quest: offered first otherwise)
	Angling.set_level(19)
	_check(not _ql.is_available("the_tank_wraith") and _ql.get_giver_marker("Pip") != "available", "Angling 19: Pip doesn't offer the Tank Wraith yet")
	Angling.set_level(20)
	_check(_ql.is_available("the_tank_wraith") and _ql.get_giver_marker("Pip") == "available", "Angling 20: he does (a ! over him)")
	_check(not _ql.zone_quest_ids().has("the_tank_wraith") and not _ql.zone_quest_ids().has("she_rises"), "(not part of the zone's completion)")
	_player.global_position = _pip.global_position + (_spot.centre - _pip.global_position).normalized() * 1.2 + Vector3.UP * 0.3
	await _frames(10)
	_pip.interact()
	await _frames(2)
	while _box.get("_line_index") < (_box.get("_lines") as Array).size() - 1:
		_box.call("_advance")
	_box.call("_on_accept")
	_check(_ql.get_state("the_tank_wraith") == QuestLog.STATE_ACTIVE, "accepted: kill the First Skitter (%s)" % _ql.get_objective_text("the_tank_wraith"))
	_check(_ql.quest_drops("first_skitter") == ["Writhing Bait"], "the First Skitter drops Writhing Bait into its loot")
	_ql.record_kill("first_skitter")
	_ql.loot_quest_item("Writhing Bait")
	_check(_ql.get_state("the_tank_wraith") == QuestLog.STATE_COMPLETE and int(_ql.quest_items.get("Writhing Bait", 0)) == 1,
		"the First Skitter killed: Writhing Bait")
	_pip.interact()
	await _frames(2)
	while _box.get("_line_index") < (_box.get("_lines") as Array).size() - 1:
		_box.call("_advance")
	_box.call("_on_turn_in")
	_check(_ql.get_state("the_tank_wraith") == QuestLog.STATE_TURNED_IN and _ql.get_state("she_rises") == QuestLog.STATE_ACTIVE
		and Angling.wraith_ready(), "Pip threads it on the hook: She Rises (%s)" % _ql.get_objective_text("she_rises"))
	# the encounter: an escape keeps the bait
	await _cast_to_reel()
	_check(_spot.wraith and String(_spot.pending.id) == Angling.WRAITH and _spot.minigame.difficulty == "legendary"
		and (_spot.get_node("WraithShadow") as Node3D).visible, "she comes: her shadow under the water, the legendary fight")
	if _shots:
		_spot.minigame.press = 0
		await _frames(20)
		await _shot("07_wraith")
	await _reel(false)
	await _frames(3)
	_check(Angling.wraith_ready() and _messages[-1].contains("still down there"), "she slips away: the bait's still on (\"%s\")" % _messages[-1])
	await _cast_to_reel()
	await _reel(true)
	await _frames(3)
	_check(_ql.get_state("she_rises") == QuestLog.STATE_COMPLETE and not Angling.wraith_ready() and Angling.caught(Angling.WRAITH) == 1,
		"landed: She Rises complete, the bait used, the Tank Wraith in the log")
	_check(_messages.any(func(m: String) -> bool: return m.begins_with("★ LEGENDARY CATCH: Tank Wraith")), "★ LEGENDARY CATCH ★")
	if _shots:
		await _frames(28)
		await _shot("08_wraith_breach")
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.IDLE, 300)
	var cr := _ql.credits
	_player.global_position = _pip.global_position + (_spot.centre - _pip.global_position).normalized() * 1.2 + Vector3.UP * 0.3
	await _frames(10)
	_pip.interact()
	await _frames(2)
	while _box.get("_line_index") < (_box.get("_lines") as Array).size() - 1:
		_box.call("_advance")
	_box.call("_on_turn_in")
	var lure := _bag_item("Pip's Lucky Lure")
	_check(_ql.get_state("she_rises") == QuestLog.STATE_TURNED_IN and _ql.credits == cr + 500 and lure != null,
		"Pip: Credits (+%d) and Pip's Lucky Lure" % (_ql.credits - cr))
	_check(lure != null and lure.rarity == Item.Rarity.RELIC and lure.relic_effect == "lucky_lure" and lure.required_level() == 1,
		"the lure: a Relic Tool with Pip's Luck, level 1")
	var z0 := Angling.zone_size()
	_ql.gear.equip_from(_ql.bags, _ql.bags.slots.find(lure))
	_check(Angling.rod() == lure and Angling.zone_size() > z0 and Angling.bite_wait().y < Angling.data().bite_wait[1],
		"equipped: a wider zone (%.2f -> %.2f), quicker bites" % [z0, Angling.zone_size()])
	_check(not GearCatalog.relic_effect_ids().has("lucky_lure"), "(Pip's Luck never rolls on loot)")
	var col := _scene.get_node("Collections") as CollectionsPanel
	col.refresh()
	var card := col.get_node("Panel").find_child("Fish_" + Angling.WRAITH, true, false) as Button
	_check(card != null and not card.disabled and card.text.begins_with("★"), "the legendary log entry: \"%s\"" % (card.text if card else "-"))


func _save() -> void:
	print("[fish] ---- the save")
	var d := _ql.to_save_dict()
	var lvl := Angling.level()
	var logged := Angling.log_size()
	_ql.angling = {}
	_ql.apply_save_dict(JSON.parse_string(JSON.stringify(d)))
	_check(Angling.knows() and Angling.level() == lvl and Angling.log_size() == logged, "the save keeps Angling (level %d, %d log entries)" % [lvl, logged])


# ------------------------------------------------------------------ helpers
## Puts the player on the pool's south rim, facing the water.
func _stand_at_rim() -> void:
	_player.global_position = _spot.centre + Vector3(0.0, 0.3, _spot.radius + 0.6)
	_player.velocity = Vector3.ZERO
	await _frames(20)
	_player.face_point(_spot.centre)


func _cast_to_reel() -> void:
	await _stand_at_rim()
	_spot.wait_override = 1.0
	_spot.interact()
	await _until(func() -> bool: return _spot.stage == FishingSpot.Stage.REELING, 400)


## Plays the minigame: `win` keeps the zone on the fish, else lets it sink away from it.
func _reel(win: bool) -> void:
	var mg := _spot.minigame
	for i in 60 * 120:
		if not mg.active:
			break
		if win:
			mg.press = 1 if mg.fish_pos > mg.zone_pos + mg.zone_size * 0.5 else 0
		else:
			mg.press = 0
			mg.set("_fish_target", 0.97)
			mg.fish_pos = maxf(mg.fish_pos, mg.zone_size + 0.1)
		await process_frame
	mg.press = -1


func _space(down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_SPACE
	e.keycode = KEY_SPACE
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _bag_item(item_name: String) -> Item:
	for it: Item in _ql.bags.slots:
		if it and it.item_name == item_name:
			return it
	return null


func _until(cond: Callable, max_frames: int) -> void:
	for i in max_frames:
		if cond.call():
			return
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var img := root.get_texture().get_image()
	if img:
		img.save_png(ProjectSettings.globalize_path(SHOT_DIR.path_join("fishing_%s.png" % name)))
		print("[fish]   shot %s" % name)


func _finish_early() -> void:
	print("[fish] SOME CHECKS FAILED")
	quit(1)


func _check(ok: bool, what: String) -> void:
	print("[fish] %s %s" % ["PASS" if ok else "FAIL", what])
	_ok = _ok and ok
