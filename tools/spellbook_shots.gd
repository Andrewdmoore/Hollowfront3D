extends SceneTree
## Screenshots of the spellbook layout, to assets/renders/ui_v2/spellbook_fix/ (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/spellbook_shots.gd -- 1080p
##   godot --path . --resolution 2560x1440 -s res://tools/spellbook_shots.gd -- 1440p
##   <res>_<class>_<tab>.png   every tab (General, class, both specs, Passives) of each class, a level-16 character with
##                             7 points in its first tree and no trainer abilities bought: learned, trainer, level,
##                             talent and "needs a point" entries side by side
##   <res>_narrow.png          the window resized below two readable columns: one column
##   <res>_scrolled.png        the narrow window scrolled to the end of a long tab

const OUT := "res://assets/renders/ui_v2/spellbook_fix"
const TestEnv := preload("res://tools/test_env.gd")
const BUILDS := {"soldier": ["vanguard", "starblade"], "operator": ["marksman", "suppressor"], "corpsman": ["plaguebringer", "biosmith"]}

var _scene: Node3D
var _tag := "1080p"
var _player
var _ql: QuestLog


func _initialize() -> void:
	if not TestEnv.start(self, "spellbook_shots"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_tag = args[0]
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	Guard3D.stand_down = true
	_ql = QuestLog.instance()
	_player = _scene.get_node("TestPlayer3D")
	print("[spellbook shots] viewport %s" % [root.get_texture().get_size()])
	var book = _scene.get_node("Spellbook")
	for cls in BUILDS:
		await _build(cls)
		book.toggle()
		await _frames(5)
		for tab in book.tab_ids():
			book.show_tab(tab)
			await _frames(6)
			await _shot("%s_%s_%s" % [_tag, cls, tab])
		book.close()
	# one column when it's too narrow, and the list scrolling
	var chrome := UIWindow.of(book.panel)
	book.toggle()
	book.show_tab("class")
	chrome.set_window_size(Vector2(780, 640))
	await _frames(8)
	await _shot("%s_narrow" % _tag)
	var scroll: ScrollContainer = book.panel.find_child("Scroll", true, false)
	scroll.scroll_vertical = 100000
	await _frames(6)
	await _shot("%s_scrolled" % _tag)
	chrome.set_window_size(Vector2(Spellbook.W, Spellbook.H))
	book.close()
	print("[spellbook shots] done")
	quit()


## `cls` at level 16: 7 points in its first tree, no trainer abilities bought.
func _build(cls: String) -> void:
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(16), 500)
	var t := _ql.talents_for(cls)
	t.reset()
	var spec: String = BUILDS[cls][0]
	for i in 7:
		for n: Dictionary in Talents.tree(spec).nodes:
			if t.can_add(spec, String(n.id), 16):
				t.add(spec, String(n.id), 16)
				break
	_ql.talents_changed.emit()
	_ql.stats_changed.emit()
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := OUT.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[spellbook shots] ", path)
