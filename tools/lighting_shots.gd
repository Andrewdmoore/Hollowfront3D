extends SceneTree
## Lighting screenshots (windowed): every interior and the Underdeep mine tunnel / cavern up to the seal, by day (13:00)
## and by night (23:00), the player standing in each (so the Atmosphere's indoor / cave blends and the player's own
## light apply) and a camera behind and above them as the game's follows:
##   <tag>_<interior>_<day|night>.png   every interior area the Atmosphere builds (Interior_*: the Concourse hub, the
##                                      corridors, Buildings A-C, The Last Light, the Reaches buildings, the canyon cave)
##   <tag>_cave_<spot>_<day|night>.png  along the mine tunnel (CAVE_SPOTS) to the Underdeep seal
## Run: godot --path . --resolution 1920x1080 -s res://tools/lighting_shots.gd -- <shot_dir> <tag>
## Prints per shot the mean brightness (0..1), the share of blown-out pixels (all channels > 0.97) and the mean
## colour cast (b - r: positive = blue / cyan) of the middle third, where the player stands.

## [name, player spot (x, a height inside the tunnel, z), looking towards (x, z)] (Godot, the mine tunnel from its
## mouth down to the Underdeep seal; the floor is found by a ray down from the spot)
const CAVE_SPOTS := [["lamp_01", Vector3(271.2, -5.0, 46.5), Vector2(263.4, 57.5)], ["lamp_03", Vector3(263.4, -6.6, 57.5), Vector2(256.0, 60.6)],
	["tunnel", Vector3(256.0, -8.5, 60.6), Vector2(241.0, 64.0)], ["cavern", Vector3(241.0, -9.5, 66.0), Vector2(226.5, 79.7)],
	["seal", Vector3(231.0, -9.5, 76.0), Vector2(226.5, 79.7)]]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "lighting_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/lighting_v2", a[1] if a.size() > 1 else "shot")


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	var atmo: Atmosphere = scene.get_node("Atmosphere")
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in scene.get_node("Enemies").get_children():
		n.queue_free()
	var cam := Camera3D.new()
	cam.fov = 60.0
	scene.add_child(cam)
	var space := scene.get_world_3d().direct_space_state
	var floor_at := func(x: float, z: float, top: float) -> Vector3:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, top - 12.0, z), 1))
		return hit.position if not hit.is_empty() else Vector3(x, top - 2.0, z)
	# [name, player position, view direction (horizontal)]
	var spots := []
	for area: Area3D in atmo.get_children().filter(func(c: Node) -> bool: return c is Area3D and String(c.name).begins_with("Interior_")):
		if area.name == "Interior_Cave":
			continue
		var cs := area.get_child(0) as CollisionShape3D
		var box := cs.shape as BoxShape3D
		if box == null:
			continue
		var t := cs.global_transform
		var long := t.basis.x.normalized() if box.size.x >= box.size.z else t.basis.z.normalized()
		var c := t.origin
		var p: Vector3 = floor_at.call(c.x, c.z, c.y + box.size.y * 0.4)
		spots.append([String(area.name).trim_prefix("Interior_").to_lower(), p, Vector3(long.x, 0, long.z).normalized()])
	for s: Array in CAVE_SPOTS:
		var a: Vector3 = s[1]
		var b: Vector2 = s[2]
		var p: Vector3 = floor_at.call(a.x, a.z, a.y)
		spots.append(["cave_" + String(s[0]), p, Vector3(b.x - a.x, 0, b.y - a.z).normalized()])
	for hour: float in [13.0, 23.0]:
		sun.set_hour(hour)
		for s: Array in spots:
			var p: Vector3 = s[1]
			var d: Vector3 = s[2]
			player.global_position = p
			player.velocity = Vector3.ZERO
			player.look_at(p + d, Vector3.UP)
			for i in 90:                                       # (the indoor / cave blends ease in over ~1.2 s)
				await physics_frame
			# behind and above the player, pulled in if a wall is closer (a game camera's spring arm)
			var head := p + Vector3.UP * 1.6
			var want := head - d * 3.2 + Vector3.UP * 0.9
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(head, want, 1))
			cam.global_position = want if hit.is_empty() else head.lerp(hit.position, 0.85)
			cam.look_at(head + d * 2.5 - Vector3.UP * 0.4, Vector3.UP)
			cam.current = true
			sun.refresh()
			for i in 6:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var path := dir.path_join("%s_%s_%s.png" % [tag, s[0], "day" if hour < 18.0 else "night"])
			img.save_png(path)
			print("[lighting] %-34s %s" % [path.get_file(), _stats(img)])
	QuestLog.instance().reset()
	quit()


func _stats(img: Image) -> String:
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var blown := 0
	var cast := 0.0
	var mid := 0.0
	var n := 0
	var nm := 0
	for y in range(0, h, 6):
		for x in range(0, w, 6):
			var c := img.get_pixel(x, y)
			sum += c.get_luminance()
			n += 1
			if c.r > 0.97 and c.g > 0.97 and c.b > 0.97:
				blown += 1
			if x > w / 3 and x < 2 * w / 3 and y > h / 3 and y < 2 * h / 3:
				cast += c.b - c.r
				mid += c.get_luminance()
				nm += 1
	return "mean %.3f  mid %.3f  blown %5.2f%%  cast %+.3f" % [sum / n, mid / maxi(nm, 1), 100.0 * blown / n, cast / maxi(nm, 1)]
