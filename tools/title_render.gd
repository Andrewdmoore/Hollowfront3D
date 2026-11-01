extends SceneTree
## Screenshots of the title screen (windowed): godot --path . --resolution 1920x1080 -s res://tools/title_render.gd
## Writes assets/renders/title/: menu_<n>.png (the menu over the drifting camera at a few moments of its orbit),
## credits.png, settings.png, and outpost42_<n>.png (the station on its own from several angles, the menu hidden).
## Prints the frame time it saw (the title's cost).

const TestEnv := preload("res://tools/test_env.gd")
const OUT := "res://assets/renders/title/"
## Station shots: [camera position, look at] (station at the origin, ~600 m across).
const ANGLES := [
	[Vector3(640, 160, 520), Vector3(0, 40, 0)],
	[Vector3(-520, -40, 700), Vector3(0, 30, 0)],
	[Vector3(260, 520, 300), Vector3(0, 0, 0)],
	[Vector3(-380, -260, -420), Vector3(0, -40, 0)],
	[Vector3(120, -40, 300), Vector3(0, 0, 0)],
	[Vector3(-1200, 300, -900), Vector3(0, -200, 0)],
]


func _initialize() -> void:
	if not TestEnv.start(self, "title_render"):
		return
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var title := (load("res://scenes/title/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	root.add_child(title)
	current_scene = title
	await _frames(150)
	# the frame time over two seconds of the drifting menu
	var t0 := Time.get_ticks_usec()
	await _frames(120)
	var ms := (Time.get_ticks_usec() - t0) / 120.0 / 1000.0
	print("[title_render] frame time %.2f ms (%.0f fps)" % [ms, 1000.0 / ms])
	for i in 3:
		title.drift = 20.0 + i * 70.0
		await _frames(30)
		await _shot("menu_%d.png" % (i + 1))
	title.choose("credits")
	await _frames(10)
	await _shot("credits.png")
	title.close_panels()
	title.choose("settings")
	await _frames(10)
	await _shot("settings.png")
	title.close_panels()
	(title.get_node("UI") as CanvasLayer).visible = false
	title.auto_camera = false
	for i in ANGLES.size():
		title.camera.look_at_from_position(ANGLES[i][0], ANGLES[i][1], Vector3.UP)
		await _frames(20)
		await _shot("outpost42_%d.png" % (i + 1))
	quit()


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + file))
	print("[title_render] ", OUT + file)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
