extends SceneTree
## Frame sequences of the intro's trouble spots (windowed): godot --path . --resolution 1920x1080 -s
## res://tools/intro_fixes_render.gd -- <tag>   (tag: before / after)
## Writes assets/renders/intro/fixes/<tag>_window_<n>.png (the window shot, a frame every ~0.2 s), <tag>_landing_<n>.png
## (the shuttle coming down onto the pad), <tag>_drone_<n>.png (the close-up drone turning its gun) and
## <tag>_parked.png (the parked shuttle in play, its lights).

const TestEnv := preload("res://tools/test_env.gd")
const OUT := "res://assets/renders/intro/fixes/"
var _tag := "after"


func _initialize() -> void:
	if not TestEnv.start(self, "intro_fixes_render"):
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_tag = args[0]
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	IntroCinematic.ending = "game"
	var intro := (load(IntroCinematic.SCENE) as PackedScene).instantiate() as IntroCinematic
	root.add_child(intro)
	current_scene = intro
	await _frames(5)
	var by_id := {}
	for s in intro.shots:
		by_id[s.id] = s
	# the drone turning (shot 6), then the window (shot 9), then the landing (shot 10)
	await _sequence(intro, by_id["optic"], [0.15, 0.3, 0.45, 0.6, 0.75], "drone")
	await _sequence(intro, by_id["window"], [0.40, 0.42, 0.44, 0.46, 0.48, 0.50], "window")
	var land: Dictionary = by_id["landing"]
	await _sequence(intro, land, [1.0 / float(land.dur), 3.0 / float(land.dur), 4.5 / float(land.dur), 5.4 / float(land.dur), 7.5 / float(land.dur)], "landing", true)
	intro.skip()
	await _frames(150)
	var c := Camera3D.new()
	root.add_child(c)
	c.look_at_from_position(Vector3(24.0, 3.5, 21.0), Vector3(16.0, 1.6, 13.5), Vector3.UP)
	c.current = true
	await _frames(20)
	await _shot("%s_parked.png" % _tag)
	quit()


## Frames of `s` at these fractions through it (absolute: each from the shot's start; `seconds`: fractions are of
## the shot's length, as given).
func _sequence(intro: IntroCinematic, s: Dictionary, fractions: Array, name: String, run := false) -> void:
	var n := 0
	for f in fractions:
		n += 1
		var at := float(s.start) + float(s.dur) * float(f)
		if run and intro.t < at:
			while intro.t < at - 0.02:                       # (played through: the landing animates)
				await process_frame
		else:
			intro.t = at
			await _frames(4)
		await _shot("%s_%s_%d.png" % [_tag, name, n])


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file))
	print("[fixes] ", OUT + file)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
