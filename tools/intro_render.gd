extends SceneTree
## Screenshots of the intro cinematic (windowed): godot --path . --resolution 1920x1080 -s res://tools/intro_render.gd
## Writes assets/renders/intro/shot_<nn>_<id>.png: every shot, mid-way (the foundries and the landing twice), with its
## subtitle. Prints the timeline (each shot's start and length) and the frame time on the ground.

const TestEnv := preload("res://tools/test_env.gd")
const OUT := "res://assets/renders/intro/"
## [shot index, fraction through it]
const FRAMES := [[0, 0.5], [1, 0.55], [2, 0.45], [2, 0.85], [3, 0.25], [3, 0.8], [4, 0.6], [5, 0.75], [6, 0.5], [7, 0.5],
	[8, 0.75], [9, 0.3], [9, 0.62], [9, 0.9]]


func _initialize() -> void:
	if not TestEnv.start(self, "intro_render"):
		return
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var intro := (load(IntroCinematic.SCENE) as PackedScene).instantiate() as IntroCinematic
	IntroCinematic.ending = "game"
	root.add_child(intro)
	current_scene = intro
	await _frames(5)
	for s in intro.shots:
		print("[intro_render] %d %-10s at %5.1f s, %4.1f s" % [s.n, s.id, s.start, s.dur])
	print("[intro_render] total %.1f s" % intro.total)
	var count := {}
	for f in FRAMES:
		var s: Dictionary = intro.shots[f[0]]
		intro.t = float(s.start) + float(s.dur) * float(f[1])
		await _frames(25)
		if String(s.id) == "foundries":
			var t0 := Time.get_ticks_usec()
			await _frames(60)
			print("[intro_render] frame time on the ground %.2f ms" % ((Time.get_ticks_usec() - t0) / 60000.0))
		count[f[0]] = int(count.get(f[0], 0)) + 1
		await _shot("shot_%02d_%s%s.png" % [int(f[0]) + 1, s.id, "" if count[f[0]] == 1 else "_%d" % count[f[0]]])
	intro.skip()
	await _frames(120)
	await _shot("arrival.png")
	quit()


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file))
	print("[intro_render] ", OUT + file)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
