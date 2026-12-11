extends "res://tools/mmo_verify_base.gd"
## Rested XP and the save migration (docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_rested.gd
## Runs in the test sandbox. Covers: the rest areas (the Last Light and Tamsin's galley at Ashfall yes, the open
## Reaches no); logging out resting banks 5% of a level per 8 real hours (counted on the next load), the cap of 1.5
## levels, nothing for logging out in the wild; a kill gets as much again from the pool (and empties it by that), quest
## XP doesn't; the XP bar's blue section and the RESTED tag; the pool survives a save and load; save version 9 and a
## version 8 save migrating (standing from its turned-in quests, its achievements earned quietly, the Pioneer feat).


func _initialize() -> void:
	if not begin("verify_rested", "rested"):
		return
	_run()


func _run() -> void:
	await load_zone()
	await _areas()
	await _offline()
	await _kill_bonus()
	await _hud()
	await _save_roundtrip()
	await _migration()
	finish()


func _areas() -> void:
	print("[rested] ---- rest areas")
	var bar := _scene.get_node("Npcs/NPC_Bartender") as Node3D
	teleport(bar.global_position + Vector3(2.5, 0, 0))
	await frames(5)
	check(Rested.in_rest_area(self), "the Last Light (by Hollis's bar) is a rest area")
	var tam := _scene.get_node("Npcs/NPC_Tamsin") as Node3D
	teleport(tam.global_position + Vector3(1.5, 0, 1.5))
	await frames(5)
	check(Rested.in_rest_area(self), "Tamsin's galley (the Recall Beacon's Ashfall bind spot) is a rest area")
	teleport(Vector3(-160, 2, -20))
	await frames(5)
	check(not Rested.in_rest_area(self), "the Supply Camp out in the Reaches isn't")


func _offline() -> void:
	print("[rested] ---- logging out")
	set_level(5)
	var need := PlayerStats.xp_to_next(5)
	Rested.force_resting = 1
	Mmo.clock_override = 1_000_000.0
	Mmo.section("rested").clear()
	Rested.update(self)                        # resting from t0
	_ql.save_game()                            # log out at the inn
	Mmo.clock_override = 1_000_000.0 + 8.0 * 3600.0
	_ql.use_save(QuestLog.save_path)           # log back in 8 hours later
	check(absf(Rested.pool() - need * 0.05) < 1.0, "8 hours logged out resting: 5%% of a level banked (%.0f of %.0f)" % [Rested.pool(), need * 0.05])
	check(heard("well rested"), "a 'well rested' line on login")
	Mmo.clock_override += 400.0 * 3600.0       # far longer than the cap needs
	Rested.update(self)
	check(absf(Rested.pool() - need * 1.5) < 1.0, "the pool stops at 1.5 levels (%.0f of %.0f)" % [Rested.pool(), need * 1.5])
	Rested.force_resting = 0
	Rested.update(self)
	var p0 := Rested.pool()
	Rested.set_pool(0.0)
	Rested.update(self)
	_ql.save_game()
	Mmo.clock_override += 24.0 * 3600.0
	_ql.use_save(QuestLog.save_path)
	check(Rested.pool() == 0.0 and p0 > 0.0, "logging out in the wild banks nothing (%.0f after a day)" % Rested.pool())


func _kill_bonus() -> void:
	print("[rested] ---- kills")
	set_level(3)
	Rested.force_resting = 0
	Rested.set_pool(100.0)
	var mob: EnemyDrone = null
	for e in get_nodes_in_group(&"enemies"):
		if e is EnemyDrone and not e.elite and absi(e.level - 3) <= 1 and not KillXP.is_gray(e.level, 3):
			mob = e
			break
	check(mob != null, "a level 2-4 mob to kill")
	if mob == null:
		return
	var base := KillXP.for_kill(3, mob.level, false)
	var xp0 := _ql.xp
	mob.take_damage(999999.0, false, _player)
	await frames(3)
	var gained := _ql.xp - xp0
	check(absf(gained - base * 2.0) < 1.0 and absf(Rested.pool() - (100.0 - base)) < 1.0,
		"a kill worth %.0f XP gives %.0f rested (%.0f in all); the pool drops to %.0f" % [base, base, gained, Rested.pool()])
	check(heard("rested)"), "the kill line says how much was rested")
	Rested.set_pool(10.0)
	xp0 = _ql.xp
	_ql.grant(50.0, 0)
	check(absf(_ql.xp - xp0 - 50.0) < 0.01 and Rested.pool() == 10.0, "quest and other XP don't use the pool")


func _hud() -> void:
	print("[rested] ---- XP bar")
	Rested.set_pool(PlayerStats.xp_to_next(_ql.player_level()) * 0.3)
	_ql.stats_changed.emit()
	await frames(3)
	var bar := hud().find_child("XpBar", true, false) as XpBar
	var span := bar.rested_span()
	check(bar.rested > 0.0 and span.y > span.x, "the XP bar draws a blue rested section (%.2f -> %.2f)" % [span.x, span.y])
	check(bar.text().contains("Rested"), "hovering it names the pool: %s" % bar.text())
	var tag_l := hud().find_child("RestedTag", true, false) as Label
	check(tag_l != null and tag_l.visible and tag_l.text == "RESTED", "the RESTED tag shows over the bar")
	Rested.set_pool(0.0)
	_ql.stats_changed.emit()
	await frames(2)
	check(not tag_l.visible, "and goes when the pool is used up")


func _save_roundtrip() -> void:
	print("[rested] ---- save")
	Rested.set_pool(123.0)
	_ql.save_game()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QuestLog.save_path))
	check(int(raw.get("version", 0)) == 9 and raw.has("mmo"), "the save is version 9 with an mmo section")
	_ql.use_save(QuestLog.save_path)
	check(absf(Rested.pool() - 123.0) < 0.5, "the pool survives a save and load (%.1f)" % Rested.pool())


func _migration() -> void:
	print("[rested] ---- a version 8 save")
	var old := {"version": 8, "xp": PlayerStats.xp_for_level(6), "credits": 40,
		"quests": {"welcome_to_ashfall": {"state": 3, "progress": 1}, "cold_feet": {"state": 3, "progress": 1}},
		"flags": {"discovered:SupplyCamp": true}}
	var path := QuestLog.save_path.get_base_dir().path_join("old_v8.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	var keep := QuestLog.save_path
	_ql.use_save(path)
	await frames(2)
	var settlers := Reputation.standing("settlers")
	check(settlers == Reputation.quest_amount("welcome_to_ashfall") + Reputation.quest_amount("cold_feet"),
		"the old save's two Ashfall quests become Ashfall Settlers standing (%d)" % settlers)
	check(Achievements.has("first_steps") and Achievements.has("level5"), "achievements it already earned are there (First Steps, Finding Your Feet)")
	check(bool(_ql.flags.get("pioneer", false)) and Achievements.has("pioneer"), "a character from before the update gets the Pioneer feat")
	check(Rested.pool() == 0.0, "and starts with nothing banked")
	_ql.save_game()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(int(raw.get("version", 0)) == 9, "it's written back as version 9")
	_ql.use_save(keep)
