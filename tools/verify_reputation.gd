extends "res://tools/mmo_verify_base.gd"
## Reputation (Reputation, data/factions.json, docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_reputation.gd
## Runs in the test sandbox. Covers: the five factions and eight ranks Hated -> Exalted, every quartermaster a real
## roster NPC, every reward resolvable; a turned-in quest raises its hub's faction (Ashfall -> Settlers, Breaker's
## Yard -> Prospectors, the Underdeep -> Kessler); a Cinder Rat kill raises the frontier and sinks the Rats; the Rats
## never get past Hostile; the city's odd-jobs raise the Citizenry; rank-ups announced; the reputation panel (U) and the
## character sheet's Reputation tab; a quartermaster's REWARDS button and window, rank-gated buying, Credits, a title
## reward; NPCs of a faction greet you by standing (nothing at Neutral, warm at Friendly, cold below Neutral).


func _initialize() -> void:
	if not begin("verify_reputation", "rep"):
		return
	_run()


func _run() -> void:
	await load_zone()
	_data()
	await _quests()
	await _kills()
	_odd_jobs()
	await _panels()
	await _quartermaster()
	await _greetings()
	finish()


func _data() -> void:
	print("[rep] ---- data")
	var ids := Reputation.ids()
	check(ids.size() == 5 and ["settlers", "kessler", "citizenry", "prospectors", "cinder_rats"].all(func(i: String) -> bool: return i in ids),
		"five factions: %s" % ", ".join(PackedStringArray(ids.map(func(i: String) -> String: return Reputation.faction_name(i)))))
	check(Reputation.ranks().size() == 8 and String(Reputation.ranks()[0][0]) == "Hated" and String(Reputation.ranks()[7][0]) == "Exalted", "eight ranks, Hated to Exalted")
	var bad: Array[String] = []
	for f: String in ids:
		var qm := String(Reputation.info(f).get("quartermaster", ""))
		if qm != "" and String(CharacterCatalog.get_value(qm, "display_name", "")) == "":
			bad.append(qm)
		for e: Dictionary in Reputation.info(f).get("rewards", []):
			if String(e.kind) != "title" and Reputation.reward_item(e) == null:
				bad.append(String(e.get("name", e.get("id", "?"))))
	check(bad.is_empty(), "every quartermaster is a roster NPC and every reward resolves %s" % (bad if not bad.is_empty() else ""))
	check(Reputation.rank_name("cinder_rats") == "Hostile", "the Cinder Rats start Hostile")


func _quests() -> void:
	print("[rep] ---- quests")
	check(Reputation.quest_faction("welcome_to_ashfall") == "settlers", "Welcome to Ashfall -> the Ashfall Settlers")
	check(Reputation.quest_faction("old_relay") == "prospectors" or Reputation.quest_faction("salvage_rights") == "prospectors", "Breaker's Yard's quests -> the Free Prospectors")
	check(Reputation.quest_faction("into_the_underdeep") == "kessler", "Into the Underdeep -> Kessler Deepworks")
	var before := Reputation.standing("settlers")
	_ql.accept_quest("welcome_to_ashfall")
	_ql._set_state("welcome_to_ashfall", QuestLog.STATE_COMPLETE, 1)
	_ql.turn_in("welcome_to_ashfall")
	await frames(2)
	check(Reputation.standing("settlers") == before + Reputation.quest_amount("welcome_to_ashfall"), "turning it in: +%d Settlers" % Reputation.quest_amount("welcome_to_ashfall"))
	check(heard("Ashfall Settlers reputation +"), "the chat says so")


func _kills() -> void:
	print("[rep] ---- kills")
	var rat: EnemyDrone = null
	for e in get_nodes_in_group(&"enemies"):
		if e is EnemyDrone and String(e.enemy_type).begins_with("cinder_") and not e.elite:
			rat = e
			break
	check(rat != null, "a Cinder Rat to kill")
	if rat:
		var p0 := Reputation.standing("prospectors")
		var r0 := Reputation.standing("cinder_rats")
		rat.take_damage(999999.0, false, _player)
		await frames(3)
		check(Reputation.standing("prospectors") > p0 and Reputation.standing("cinder_rats") < r0,
			"a Rat kill: Prospectors %+d, Cinder Rats %+d" % [Reputation.standing("prospectors") - p0, Reputation.standing("cinder_rats") - r0])
	Reputation.gain("cinder_rats", 50000)
	check(Reputation.standing("cinder_rats") <= -1001 and Reputation.rank_name("cinder_rats") == "Hostile", "the Rats never get past Hostile (%d)" % Reputation.standing("cinder_rats"))


func _odd_jobs() -> void:
	print("[rep] ---- odd-jobs")
	var c0 := Reputation.standing("citizenry")
	CityJobs.add_rep(10)
	check(Reputation.standing("citizenry") == c0 + 10 * 12, "a city odd-job's +10 reputation: +120 Outpost-42 Citizenry")
	_messages.clear()
	Reputation.gain("settlers", 1000 - Reputation.standing("settlers"))
	check(Reputation.rank_name("settlers") == "Friendly" and heard("You are now Friendly with Ashfall Settlers") and heard("New rewards at"),
		"reaching Friendly is announced, with the quartermaster's new rewards")


func _panels() -> void:
	print("[rep] ---- panels")
	var p := get_first_node_in_group(&"reputation_panel") as ReputationPanel
	check(p != null, "the reputation panel exists")
	var ev := InputEventAction.new()
	ev.action = "toggle_reputation"
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)
	check(p.is_open(), "U opens it")
	check(p.rank_text("settlers") == "FRIENDLY" and p.rank_text("cinder_rats") == "HOSTILE", "it shows Friendly with the Settlers, Hostile with the Rats")
	await shot("reputation_panel")
	p.close()
	var sheet := get_first_node_in_group(&"character_sheet") as CharacterSheet
	sheet.toggle()
	sheet.show_tab("Reputation")
	await frames(3)
	var rows := sheet.find_child("RepRows", true, false)
	check(rows != null and rows.get_child_count() == 5, "the character sheet's Reputation tab lists the five")
	sheet.close()


func _quartermaster() -> void:
	print("[rep] ---- quartermaster")
	var mira: Node3D = null
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == "NPC_Mira":
			mira = n
	check(mira != null and Reputation.is_quartermaster("NPC_Mira"), "Mira is the Settlers' quartermaster")
	if mira == null:
		return
	teleport(mira.global_position + mira.global_basis.z * 1.5)
	await frames(5)
	Interaction.instance().open(mira)
	Interaction.instance().npc_interacted.emit(mira)
	await frames(3)
	var box := _scene.get_node("DialogueBox")
	for i in 10:
		var cont := box.find_child("ContinueButton", true, false) as Button
		if cont and cont.visible:
			cont.pressed.emit()
			await frames(2)
	var qmb := box.find_child("QuartermasterButton", true, false) as Button
	check(qmb != null and qmb.visible, "her conversation ends with a REWARDS button")
	if qmb:
		qmb.pressed.emit()
	await frames(3)
	var w := get_first_node_in_group(&"quartermaster_window") as QuartermasterWindow
	check(w.is_open() and w.faction == "settlers", "REWARDS opens the Settlers' quartermaster window")
	_ql.credits = 5000
	w.refresh()
	await frames(2)
	await shot("quartermaster")
	var list: Array = Reputation.info("settlers").rewards
	var honored := list.find_custom(func(e: Dictionary) -> bool: return String(e.rank) == "Honored" and String(e.kind) == "gear")
	var friendly := list.find_custom(func(e: Dictionary) -> bool: return String(e.rank) == "Friendly" and String(e.kind) == "gear")
	check(Reputation.buy_reward("settlers", honored).begins_with("Requires Honored"), "an Honored reward is refused at Friendly")
	var c0 := _ql.credits
	var bag0 := _ql.bags.used_slots()
	check(Reputation.buy_reward("settlers", friendly) == "" and _ql.credits == c0 - int(list[friendly].price) and _ql.bags.used_slots() == bag0 + 1,
		"a Friendly reward: %d Credits, into the bags" % int(list[friendly].price))
	var title_i := list.find_custom(func(e: Dictionary) -> bool: return String(e.kind) == "title")
	Reputation.gain("settlers", 20000)
	check(Reputation.rank_name("settlers") == "Exalted", "Exalted at the top")
	check(Reputation.buy_reward("settlers", title_i) == "" and Achievements.has_title(String(list[title_i].title)), "the Exalted title reward: %s" % String(list[title_i].title))
	check(Reputation.buy_reward("settlers", title_i) != "", "it can't be bought twice")
	w.close()
	Interaction.instance().close()


func _greetings() -> void:
	print("[rep] ---- greetings")
	check(Reputation.npc_faction("NPC_Tamsin") == "settlers" or Reputation.npc_faction("NPC_Mira") == "settlers", "Ashfall's people belong to the Settlers")
	check(Reputation.npc_faction("O42_Kessler_Receptionist") == "kessler" and Reputation.npc_faction("O42_Bartender") == "citizenry", "the Spire's to Kessler, the city's to the Citizenry")
	Mmo.section("rep")["prospectors"] = 0
	check(Reputation.greeting("prospectors") == "", "Neutral: nothing special said")
	Mmo.section("rep")["prospectors"] = 1500
	check(Reputation.greeting("prospectors").contains("friend"), "Friendly: %s" % Reputation.greeting("prospectors"))
	Mmo.section("rep")["kessler"] = -1500
	check(Reputation.greeting("kessler").contains("no record"), "below Neutral: %s" % Reputation.greeting("kessler"))
	var nell: Node3D = null
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == "NPC_CampQuartermaster":
			nell = n
	if nell:
		var box := _scene.get_node("DialogueBox")
		teleport(nell.global_position + nell.global_basis.z * 1.5)
		await frames(3)
		Interaction.instance().open(nell)
		Interaction.instance().npc_interacted.emit(nell)
		await frames(3)
		var lines: Array = box.get("_lines")
		var first := String(lines[0]) if not lines.is_empty() else ""
		check(first == Reputation.greeting("prospectors"),
			"Nell (the Prospectors' quartermaster) opens with it: \"%s\"" % first)
		Interaction.instance().close()
