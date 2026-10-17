extends SceneTree
## Walks the player through the station (gate -> hub -> every corridor and building -> back out -> campfire) at
## 4.5 m/s with vsync off and reports frame rate. Dusk (19:00): densest ash, thickest haze, all lamps on.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/measure_fps.gd [-- off]
##   "off" removes the Atmosphere node, for comparison.

const SPEED := 4.5
const HOUR := 19.0
## Godot-space waypoints (y is found by raycast).
const PATH := [
	Vector3(33.5, 0, 8), Vector3(28, 0, 7), Vector3(20, 0, 1), Vector3(6, 0, 0.2), Vector3(0.5, 0, 0),
	Vector3(-10, 0, 0), Vector3(-20, 0, 0), Vector3(-10, 0, 0), Vector3(0.5, 0, 0),
	Vector3(-6.8, 0, -4.9), Vector3(-12.8, 0, -9.3), Vector3(-6.8, 0, -4.9), Vector3(0.5, 0, 0),
	Vector3(-6.5, 0, 4.7), Vector3(-11.9, 0, 8.7), Vector3(-6.5, 0, 4.7), Vector3(0.5, 0, 0),
	Vector3(6, 0, 0.2), Vector3(20, 0, 1), Vector3(28, 0, 7), Vector3(33.5, 0, 8), Vector3(40, 0, 12), Vector3(45, 0, 17),
]


## Sandboxed (never the player's saves), a fresh test character from the current data
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "measure_fps", "operator", false):
		return
	_run()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var off := "off" in OS.get_cmdline_user_args()
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	if off:
		scene.get_node("Atmosphere").free()
	root.add_child(scene)
	current_scene = scene
	var sun: DayNightCycle = scene.get_node("Sun")
	await process_frame
	sun.set_hour(HOUR)
	sun.paused = true
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var pivot: Node3D = player.get_node("CameraPivot")
	for i in 120:                       # settle: shaders compiled, particles preprocessed
		await process_frame
	var space := scene.get_world_3d().direct_space_state
	var times := PackedFloat32Array()
	var indoor_times := PackedFloat32Array()
	var outdoor_times := PackedFloat32Array()
	var atmo: Node = scene.get_node_or_null("Atmosphere")
	var worst_dt := 0.0
	var worst_at := Vector3.ZERO
	var worst_t := 0.0
	var walked := 0.0
	var seg := 0
	var pos: Vector3 = PATH[0]
	var last := Time.get_ticks_usec()
	while seg < PATH.size() - 1:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		last = now
		var target: Vector3 = PATH[seg + 1]
		var to := target - pos
		to.y = 0
		var step := SPEED * dt
		if to.length() <= step:
			pos = target
			seg += 1
		else:
			pos += to.normalized() * step
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 2.0, 1, [player.get_rid()]))
		var y: float = hit.position.y if not hit.is_empty() else 0.0
		player.global_position = Vector3(pos.x, y + 0.02, pos.z)
		player.velocity = Vector3.ZERO
		if to.length() > 0.01:
			pivot.global_rotation.y = atan2(-to.x, -to.z)
		times.append(dt)
		walked += dt
		if dt > worst_dt and walked > 0.5:
			worst_dt = dt
			worst_at = pos
			worst_t = walked
		var indoor := atmo != null and float(atmo.get("indoor_blend")) > 0.5
		if atmo == null:
			indoor = absf(pos.x) < 22 and absf(pos.z) < 13 and pos.x < 4.2
		(indoor_times if indoor else outdoor_times).append(dt)
	print("[fps] atmosphere %s | %s" % ["OFF" if off else "ON", _stats(times)])
	print("[fps]   outdoors %s" % _stats(outdoor_times))
	print("[fps]   indoors  %s" % _stats(indoor_times))
	print("[fps]   worst frame %.1f ms at %s, %.1f s into the walk" % [worst_dt * 1000.0, worst_at.snappedf(0.1), worst_t])
	print("[fps] gpu: %s | %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size()])
	quit()


func _stats(t: PackedFloat32Array) -> String:
	if t.is_empty():
		return "no samples"
	var sorted := t.duplicate()
	sorted.sort()
	var total := 0.0
	for x in t:
		total += x
	var avg := total / t.size()
	var p99: float = sorted[int(sorted.size() * 0.99) - 1]
	var worst: float = sorted[sorted.size() - 1]
	return "frames=%d avg %.0f fps (%.2f ms) | 1%% low %.0f fps (%.2f ms) | worst frame %.1f ms" % [
		t.size(), 1.0 / avg, avg * 1000.0, 1.0 / p99, p99 * 1000.0, worst * 1000.0]
