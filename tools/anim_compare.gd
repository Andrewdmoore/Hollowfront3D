extends SceneTree
## Before / after sheets for swapping a shared clip (windowed): both frames (Frame A on the right) playing a clip,
## sampled at four moments through it, three-quarter and side views, by day by the station gate -- one sheet for the
## clip in use and one for the candidate:
##   godot --path . --resolution 1280x720 -s res://tools/anim_compare.gd -- <out_dir> <name> <clip> [<clip>...]
## writes <out_dir>/<name>_<clip>.png per clip (4 moments across, 3/4 view on top, side view below).

const SPOT := Vector3(52.0, 0.0, 9.0)
const MOMENTS := [0.0, 0.25, 0.5, 0.75]
const CELL := Vector2i(640, 720)

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "anim_compare"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0], a[1], a.slice(2))


func _run(dir: String, label: String, clips: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: Node3D = scene.get_node("TestPlayer3D")
	player.visible = false
	player.global_position += Vector3(0, 0, -30)
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(14.0)
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in scene.get_node("Enemies").get_children():
		n.queue_free()
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(SPOT + Vector3.UP * 30, SPOT + Vector3.DOWN * 30, 1))
	var ground: Vector3 = hit.position if not hit.is_empty() else SPOT
	var cam := Camera3D.new()
	cam.fov = 40.0
	scene.add_child(cam)
	cam.current = true
	var lib := CharacterCatalog.animation_library()
	var social: AnimationLibrary = load("res://assets/animations/social.res") if ResourceLoader.exists("res://assets/animations/social.res") else null
	for clip_name: String in clips:
		var sheet := Image.create(CELL.x * MOMENTS.size(), CELL.y * 2, false, Image.FORMAT_RGBA8)
		for row in 2:
			for col in MOMENTS.size():
				var models := []
				var players := []
				for i in 2:
					var pivot := Node3D.new()
					scene.add_child(pivot)
					var m := CharacterBuilder.build(CharacterAppearance.default_for(["masculine", "feminine"][i]))
					m.name = "Model"
					pivot.add_child(m)
					pivot.global_position = ground + Vector3((0.5 - i) * 1.0, 0, 0)
					pivot.rotation.y = PI + [deg_to_rad(-35.0), deg_to_rad(-90.0)][row]      # (the model faces its pivot's -Z: turn it to the camera)
					var ap := AnimationPlayer.new()
					m.add_child(ap)
					ap.root_node = ap.get_path_to(m)
					ap.add_animation_library(&"", lib)
					if social:
						ap.add_animation_library(&"social", social)
					ap.play(StringName(clip_name))
					ap.seek(ap.current_animation_length * float(MOMENTS[col]), true)
					ap.pause()
					models.append(pivot)
				var aim := ground + Vector3.UP * 0.95
				cam.global_position = aim + Vector3(0, 0.3, 4.6)
				cam.look_at(aim)
				for i in 20:
					await process_frame
				sun.refresh()
				for i in 3:
					await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				var src := Rect2i((img.get_width() - CELL.x) / 2, (img.get_height() - CELL.y) / 2, CELL.x, CELL.y)
				sheet.blit_rect(img, src, Vector2i(col * CELL.x, row * CELL.y))
				for m in models:
					m.queue_free()
				await process_frame
		var path := dir.path_join("%s_%s.png" % [label, clip_name.replace("/", "_")])
		sheet.save_png(path)
		print("[compare] ", path)
	QuestLog.instance().reset()
	quit()
