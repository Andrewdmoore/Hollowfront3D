extends "res://tools/mmo_verify_base.gd"
## Achievements and titles (Achievements, data/achievements.json, docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_achievements.gd
## Runs in the test sandbox. Covers: 80+ achievements in the eight categories, unique ids, points; every quest, enemy
## type and fish they name exists in the game; nothing earned on a new character; earning through the real paths (a
## first kill, a quest turned in, chess won on Hard -> Grandmaster, The Maw's kill -> Mawslayer, the Tank Wraith -> the
## Angler); each earned once, announced in the chat and as a toast; the meta ones (earn N); the achievements panel (I):
## the categories, the summary, a row's progress bar; choosing a title shows it under your name in the player frame;
## the earned set and the title survive a save and load.


func _initialize() -> void:
	if not begin("verify_achievements", "ach"):
		return
	_run()


func _run() -> void:
	await load_zone()
	_data()
	await _fresh()
	await _earn()
	await _panel()
	await _titles()
	await _save()
	finish()


func _data() -> void:
	print("[ach] ---- data")
	var list := Achievements.all()
	var cats := Achievements.categories()
	check(list.size() >= 80, "%d achievements (at least 80)" % list.size())
	check(cats == ["Quests", "Exploration", "Combat", "Dungeons", "Professions", "Collections", "City Life", "Feats of Strength"], "the eight categories")
	var empty := cats.filter(func(c: String) -> bool: return Achievements.in_category(c).is_empty())
	check(empty.is_empty(), "each has achievements %s" % ("" if empty.is_empty() else str(empty)))
	var ids := {}
	for e: Dictionary in list:
		ids[String(e.id)] = true
	check(ids.size() == list.size(), "ids are unique")
	check(Achievements.total_points() > 0 and list.all(func(e: Dictionary) -> bool: return String(e.get("desc", "")) != "" and \
		(int(e.get("points", 0)) > 0) == (String(e.category) != "Feats of Strength")),
		"each has a description and points, Feats of Strength none (%d points in all)" % Achievements.total_points())
	var quests := QuestData.get_quest_ids()
	var types: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_types.json")) as Dictionary).get("types", {})
	var bad: Array[String] = []
	for e: Dictionary in list:
		var c: Dictionary = e.criteria
		match String(c.t):
			"quest", "quest_active":
				if not String(c.id) in quests:
					bad.append("%s: quest %s" % [e.id, c.id])
			"kills_all":
				for t in c.types:
					if not types.has(String(t)):
						bad.append("%s: enemy %s" % [e.id, t])
			"stat", "stat_any":
				for k in c.get("keys", [c.get("key", "")]):
					var ks := String(k)
					if ks.begins_with("kills:") and not types.has(ks.substr(6)):
						bad.append("%s: enemy %s" % [e.id, ks])
			"fish_caught":
				if Angling.catch_entry(String(c.id)).is_empty():
					bad.append("%s: fish %s" % [e.id, c.id])
		if Achievements.progress(e).y <= 0.0:
			bad.append("%s: no progress measure" % e.id)
	check(bad.is_empty(), "every quest, enemy and fish they name is in the game %s" % ("" if bad.is_empty() else str(bad)))
	var with_titles := list.filter(func(e: Dictionary) -> bool: return e.has("title")).map(func(e: Dictionary) -> String: return String(e.title))
	check(["Hero of Ashfall", "Mawslayer", "the Angler", "Grandmaster"].all(func(t: String) -> bool: return t in with_titles),
		"titles include Hero of Ashfall, Mawslayer, the Angler, Grandmaster (%d titled)" % with_titles.size())


func _fresh() -> void:
	print("[ach] ---- a new character")
	Mmo.instance().flush_achievements()
	await frames(2)
	check(Achievements.earned_count() == 0 and Achievements.points() == 0, "nothing earned yet (%d)" % Achievements.earned_count())


func _toast() -> AchievementToast:
	return get_first_node_in_group(&"achievement_toast") as AchievementToast


func _earn() -> void:
	print("[ach] ---- earning")
	set_level(3)
	var mob: EnemyDrone = null
	for e in get_nodes_in_group(&"enemies"):
		if e is EnemyDrone and not e.elite:
			mob = e
			break
	_messages.clear()
	mob.take_damage(999999.0, false, _player)
	var ok := await until(func() -> bool: return Achievements.has("first_blood"), 120)
	check(ok, "a first kill: First Blood (through the frame-spread sweep)")
	check(heard("Achievement earned: First Blood"), "announced in the chat")
	check(await until(func() -> bool: return _toast().shown.has("first_blood"), 60), "and as a toast")
	await shot("achievement_toast")
	var when := Achievements.earned_at("first_blood")
	Mmo.instance().flush_achievements()
	check(Achievements.earned_at("first_blood") == when, "earned once (a later check doesn't restamp it)")
	# a quest
	_ql.accept_quest("welcome_to_ashfall")
	_ql._set_state("welcome_to_ashfall", QuestLog.STATE_COMPLETE, 1)
	_ql.turn_in("welcome_to_ashfall")
	check(await until(func() -> bool: return Achievements.has("first_steps"), 120), "a quest turned in: First Steps")
	# chess on Hard
	_ql.set_flag("o42_chess_won_hard")
	check(await until(func() -> bool: return Achievements.has("chess_hard"), 120) and Achievements.has_title("Grandmaster"),
		"chess won on Hard (the chess window's o42_chess_won_hard): Grandmaster, with its title")
	# The Maw
	Mmo.count("kills:ud_the_maw")
	_ql.mark_changed()
	check(await until(func() -> bool: return Achievements.has("mawslayer"), 120) and Achievements.has_title("Mawslayer"), "The Maw killed: Mawslayer")
	# the Tank Wraith
	var e0 := Angling.catch_entry("tank_wraith")
	Angling.land(e0)                           # (the real landing: the log, the quest item, the XP)
	_ql.mark_changed()
	check(not e0.is_empty() and await until(func() -> bool: return Achievements.has("tank_wraith"), 120) and Achievements.has_title("the Angler"),
		"the Tank Wraith landed: the Angler (caught %d)" % Angling.caught("tank_wraith"))
	var n := Achievements.earned_count()
	check(n >= 5 and Achievements.points() > 0, "%d earned, %d points" % [n, Achievements.points()])


func _panel() -> void:
	print("[ach] ---- the panel")
	var p := get_first_node_in_group(&"achievements_panel") as AchievementsPanel
	var ev := InputEventAction.new()
	ev.action = "toggle_achievements"
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)
	check(p.is_open(), "I opens the achievements panel")
	var cats := Achievements.categories().filter(func(c: String) -> bool: return p.find_child("Cat_" + c.replace(" ", ""), true, false) != null)
	check(cats.size() == 8 and p.find_child("Cat_Summary", true, false) != null, "the summary and the eight categories down the side")
	await shot("achievements_summary")
	p.show_category("Combat")
	await frames(3)
	var row := p.find_child("Ach_relentless", true, false)
	check(row != null and row.find_children("*", "ProgressBar", true, false).size() > 0, "Combat: Relentless with its kill progress bar")
	check(p.find_child("Ach_first_blood", true, false) != null, "and First Blood, earned")
	await shot("achievements_combat")
	p.close()


func _titles() -> void:
	print("[ach] ---- titles")
	var p := get_first_node_in_group(&"achievements_panel") as AchievementsPanel
	p.show_window()
	await frames(2)
	var pick := p.find_child("TitlePicker", true, false) as OptionButton
	var idx := -1
	for i in pick.item_count:
		if pick.get_item_text(i) == "Mawslayer":
			idx = i
	check(idx > 0, "the title picker offers the titles earned (%d)" % (pick.item_count - 1))
	pick.select(idx)
	pick.item_selected.emit(idx)
	await frames(3)
	check(Achievements.current_title() == "Mawslayer", "choosing Mawslayer")
	var lbl := hud().find_child("Title", true, false) as Label
	check(lbl != null and lbl.visible and lbl.text.contains("Mawslayer"), "shows it under your name: %s" % (lbl.text if lbl else "?"))
	await shot("title_under_name")
	p.close()


func _save() -> void:
	print("[ach] ---- save")
	var n := Achievements.earned_count()
	_ql.save_game()
	_ql.use_save(QuestLog.save_path)
	await frames(2)
	check(Achievements.earned_count() == n and Achievements.current_title() == "Mawslayer", "the %d achievements and the title survive a save and load" % n)
