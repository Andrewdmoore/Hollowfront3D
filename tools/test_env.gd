extends RefCounted
## The test environment every verify and screenshot tool runs in. First thing in its _initialize():
##   if not TestEnv.start(self, "verify_combat"):
##       return
##  - a sandbox: user://test_runs/<tool>/ is wiped and holds everything the run writes -- the character store
##    (CharacterStore.root), the progress save (save_path(): QuestLog) and the settings (GameSettings) -- so a run
##    never reads or writes the player's own characters (user://characters), the old pre-character save
##    (user://hollowfront3d_save.json) or user://settings.cfg, and never sees what an earlier run left behind
##  - a fresh test character made from the current data (CharacterStore.active): the current default body
##    (CharacterAppearance.default_for), the class's starter weapon and starter outfit (equipped by the player on its
##    first load, as for a new character); class "" = none (tools that make their own characters)
##  - repeatable: run as documented (godot [--headless] --path . -s res://tools/<tool>.gd), the tool re-runs itself in
##    a child Godot on a fixed clock (--fixed-fps: every frame advances the game by the same time however fast the
##    machine is) with the global RNG seeded, and passes on the child's output and exit code. Seeding alone isn't
##    enough: on the real clock the number of frames between two rolls (damage, crits, drops, drone wander) varies run
##    to run, and with it which roll each check sees. Checks that time things count physics ticks (tick()), not the
##    wall clock. fixed_clock = false (FPS measurements) keeps the real clock and only sandboxes and seeds.
##  - the launching run hashes the player's saves before and after, and fails the run if the child touched them.

const SEED := 20261017
const FPS := 60
## Unscaled game seconds after which a run is stopped as hung
const WATCHDOG := 1200.0
const ROOT := "user://test_runs"
## The test character's body (Frame A) and name
const BODY := "masculine"
const NAME := "Tester"
## The player's own data: never read or written by a test run
const REAL := ["user://characters", "user://hollowfront3d_save.json", "user://settings.cfg", "user://bank.json"]
## Set in the child's environment: it's the sandboxed, seeded, fixed-clock run
const ENV := "HOLLOWFRONT_TEST_RUN"

static var _tool := ""


## True in the run that does the work (carry on); false in the launching run, which has already run it and quit.
## `watchdog`: unscaled game seconds before the run is stopped as hung (WATCHDOG unless a long tool asks for more).
static func start(tree: SceneTree, tool: String, class_id := "operator", fixed_clock := true, watchdog := WATCHDOG) -> bool:
	_tool = tool
	if fixed_clock and OS.get_environment(ENV) != "1":
		_relaunch(tree)
		return false
	seed(SEED)
	_sandbox()
	if class_id != "":
		character(class_id)
	# a script error stops the check's coroutine but not Godot: fail instead of hanging the launching run
	tree.create_timer(watchdog, true, false, true).timeout.connect(func() -> void:
		print("[test_env] FAIL %s still running after %d s of game time (a script error above?)" % [tool, watchdog])
		tree.quit(1))
	return true


## The run's own folder (user://test_runs/<tool>).
static func dir() -> String:
	return ROOT.path_join(_tool)


## The run's progress save.
static func save_path() -> String:
	return dir().path_join("save.json")


## Game seconds per physics tick (the checks run at Engine.time_scale).
static func tick() -> float:
	return Engine.time_scale / Engine.physics_ticks_per_second


## A new test character of `class_id` from the current data, played (CharacterStore.active), its progress in
## save_path() (fresh: the player equips the class's starter weapon and outfit when it loads).
static func character(class_id: String) -> Dictionary:
	CharacterStore.active = {}
	var rec := CharacterStore.create(NAME, class_id, CharacterAppearance.default_for(BODY))
	if rec.has("error"):
		push_error("TestEnv: can't make the test character: %s" % rec.error)
		return rec
	CharacterStore.play(String(rec.id))
	QuestLog.instance().use_save(save_path())
	QuestLog.instance().player_class = class_id
	return rec


static func _sandbox() -> void:
	_wipe(dir())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir()))
	CharacterStore.root = dir().path_join("characters")
	CharacterStore.active = {}
	CharacterStore.last_created = ""
	QuestLog.save_path = save_path()
	GameSettings.path = dir().path_join("settings.cfg")
	Bank.path = dir().path_join("bank.json")          # (the vault shared by the PC's characters: Bank)
	Bank.reload()
	Mmo.clock_override = -1.0


static func _wipe(path: String) -> void:
	var abs := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(abs):
		return
	for d in DirAccess.get_directories_at(abs):
		_wipe(path.path_join(d))
	for f in DirAccess.get_files_at(abs):
		DirAccess.remove_absolute(abs.path_join(f))
	DirAccess.remove_absolute(abs)


static func _relaunch(tree: SceneTree) -> void:
	var args := PackedStringArray(["--fixed-fps", str(FPS), "--path", ProjectSettings.globalize_path("res://")])
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	else:
		var size := DisplayServer.window_get_size()
		args.append_array(["--resolution", "%dx%d" % [size.x, size.y]])
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	args.append_array(OS.get_cmdline_args())         # (-s res://tools/<tool>.gd)
	var user := OS.get_cmdline_user_args()
	if not user.is_empty():
		args.append("--")
		args.append_array(user)
	var before := _fingerprint()
	OS.set_environment(ENV, "1")
	var out := []
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	for chunk: String in out:
		printraw(chunk)
	var after := _fingerprint()
	if after != before:
		print("[test_env] FAIL the run changed the player's own saves (%s): %s -> %s" % [", ".join(REAL), before, after])
		code = maxi(code, 1)
	else:
		print("[test_env] ok   the player's own saves are untouched (%d files)" % before.size())
	tree.quit(code)


## path -> md5 of every file under REAL.
static func _fingerprint() -> Dictionary:
	var out := {}
	for p: String in REAL:
		_hash_into(p, out)
	return out


static func _hash_into(path: String, out: Dictionary) -> void:
	var abs := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		out[path] = FileAccess.get_md5(path)
	elif DirAccess.dir_exists_absolute(abs):
		for d in DirAccess.get_directories_at(abs):
			_hash_into(path.path_join(d), out)
		for f in DirAccess.get_files_at(abs):
			_hash_into(path.path_join(f), out)
