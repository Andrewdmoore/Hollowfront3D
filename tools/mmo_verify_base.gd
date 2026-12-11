extends SceneTree
## Shared helpers for the MMO systems' checks (verify_rested / verify_death / verify_reputation / verify_achievements /
## verify_bank / verify_mount / verify_mmo_ui): the sandbox (tools/test_env.gd), the zone scene with its player, the
## quest log, PASS / FAIL lines, frame waits and screenshots (assets/renders/mmo_systems/, windowed runs with --shots).

const TestEnv := preload("res://tools/test_env.gd")
const SHOT_DIR := "res://assets/renders/mmo_systems"

var tag := "mmo"
var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []
var _shots := false


## Starts the sandbox (false: this run relaunched itself; return).
func begin(tool: String, t: String, class_id := "operator") -> bool:
	tag = t
	_shots = OS.get_cmdline_user_args().has("--shots")
	return TestEnv.start(self, tool, class_id)


## The Ashen Reaches scene with the player, a clean character, enemies frozen and the clock stopped.
func load_zone(freeze_enemies := true) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	await frames(30)
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	if freeze_enemies:
		_scene.get_node("Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	await frames(70)          # (Mmo places the kiosks once a second)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func check(ok: bool, what: String) -> void:
	print("[%s] %s %s" % [tag, "PASS" if ok else "FAIL", what])
	_ok = _ok and ok


func heard(part: String) -> bool:
	return _messages.any(func(m: String) -> bool: return m.contains(part))


func teleport(p: Vector3) -> void:
	_player.global_position = p
	_player.velocity = Vector3.ZERO


## Sets the character's level (XP at its start).
func set_level(lvl: int) -> void:
	_ql.xp = PlayerStats.xp_for_level(lvl)
	_ql.stats_changed.emit()


func shot(name: String) -> void:
	if not _shots:
		return
	await frames(4)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var img := root.get_texture().get_image()
	if img:
		img.save_png(ProjectSettings.globalize_path(SHOT_DIR.path_join("%s.png" % name)))
		print("[%s]   shot %s" % [tag, name])


func finish() -> void:
	print("[%s] %s" % [tag, "ALL PASS" if _ok else "SOME CHECKS FAILED"])
	Mmo.clock_override = -1.0
	quit(0 if _ok else 1)


func hud() -> Node:
	return _scene.find_child("CombatHud", true, false)
