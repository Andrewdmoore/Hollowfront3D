extends SceneTree
## Screenshots of the quest UX, to assets/renders/quests/ (windowed): godot --path . --resolution 1920x1080 -s res://tools/quest_shots.gd
##   quest_log.png          the journal with quests from several areas (grouped by area, level colours) and a bounty
##   zone_map.png           the zone map with the tracked objectives and their quest-area circles
##   minimap.png            the HUD at Breaker's Yard: the minimap's quest circle, the tracker, the hub's quest givers
##   wanted_board.png       Breaker's Yard's Wanted Board: its region's bounties with level, SOLO / GROUP, last-known location, reward
##   zone_complete.png      the "Zone complete" banner

const OUT := "res://assets/renders/quests"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _ql: QuestLog
var _player


func _initialize() -> void:
	if not TestEnv.start(self, "quest_shots"):
		return
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	Guard3D.stand_down = true
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(16.0)
	_ql = QuestLog.instance()
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_ql.grant(PlayerStats.xp_for_level(5) + 900.0, 300)
	await _frames(5)
	# a character partway through Breaker's Yard: the station's quests done, the yard's under way
	for id in ["welcome_to_ashfall", "cold_feet", "comfort_food", "care_package", "the_empty_bunk", "out_to_the_yard", "hold_the_line"]:
		_ql.accept_quest(id)
		_ql._set_state(id, QuestLog.STATE_COMPLETE, 1)
		_ql.turn_in(id)
	for id in ["dry_run", "cold_comfort", "drinks_on_the_drone", "crawler_black_box", "spinner_season"]:
		if _ql.is_available(id):
			_ql.accept_quest(id)
	_ql._set_state("cold_comfort", QuestLog.STATE_ACTIVE, 4)
	_ql._set_state("dry_run", QuestLog.STATE_ACTIVE, 2)
	_ql._set_state("crawler_black_box", QuestLog.STATE_COMPLETE, 1)
	await _frames(5)
	_player.global_position = Vector3(-229.0, 10.5, -3.0)
	_player.velocity = Vector3.ZERO
	await _frames(40)
	var panel = _scene.get_node("QuestLogPanel")
	panel.toggle()
	await _frames(5)
	panel._select_quest("cold_comfort")
	await _frames(5)
	await _shot("quest_log")
	panel.close()
	var map = _scene.get_node("ZoneMap")
	map.toggle()
	await _frames(8)
	await _shot("zone_map")
	map.close()
	await _frames(5)
	await _shot("minimap")
	_ql.grant(PlayerStats.xp_for_level(13) - _ql.xp, 0)       # (every bounty on offer)
	await _frames(3)
	var box = _scene.get_node("DialogueBox")
	box._on_terminal_interacted((_scene.get_node("Npcs") as NpcSpawner).spawned.get("NPC_WantedBoard_Yard"))
	await _frames(6)
	await _shot("wanted_board")
	box._hide_all()
	await _frames(3)
	_scene.get_node("QuestHud").show_zone_complete(QuestLog.ZONE_NAME)
	await create_timer(1.5).timeout
	await _shot("zone_complete")
	print("[quest shots] done")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := OUT.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[quest shots] ", path)
