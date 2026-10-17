extends SceneTree
## Frame rate in the Underdeep cave: walks the player from the plain by Perimeter's Edge down the descent, through the
## mine tunnel, around the cavern (with the Brood awake and chasing: the player can't die here) to the sealed tunnel and
## back out, at 4.5 m/s with vsync off. Reports the whole walk, the underground part and the worst frame.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/measure_fps_cave.gd

const SPEED := 4.5
const HOUR := 19.0
## Godot-space waypoints (y is found by raycast from just above the last floor height).
const PATH := [
	Vector3(250.0, 0, 7.0), Vector3(262.0, 0, 7.0), Vector3(266.0, 0, 16.0), Vector3(269.0, 0, 28.0), Vector3(270.2, 0, 39.0),
	Vector3(270.4, 0, 41.5), Vector3(268.9, 0, 47.5), Vector3(264.4, 0, 54.2), Vector3(258.0, 0, 59.3), Vector3(252.2, 0, 63.2),
	Vector3(246.0, 0, 64.0), Vector3(235.0, 0, 66.0), Vector3(232.0, 0, 74.0), Vector3(238.0, 0, 81.0), Vector3(248.0, 0, 79.0),
	Vector3(252.0, 0, 70.0), Vector3(242.0, 0, 70.0), Vector3(227.0, 0, 79.4), Vector3(242.0, 0, 70.0), Vector3(252.2, 0, 63.2),
	Vector3(258.0, 0, 59.3), Vector3(264.4, 0, 54.2), Vector3(268.9, 0, 47.5), Vector3(270.4, 0, 41.5), Vector3(269.0, 0, 28.0),
	Vector3(266.0, 0, 16.0), Vector3(262.0, 0, 7.0),
]


## Sandboxed (never the player's saves), a fresh test character from the current data
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "measure_fps_cave", "operator", false):
		return
	_run()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var sun: DayNightCycle = scene.get_node("Sun")
	await process_frame
	sun.set_hour(HOUR)
	sun.paused = true
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	player.max_health = 1.0e7
	player.health = 1.0e7
	var pivot: Node3D = player.get_node("CameraPivot")
	var atmo: Atmosphere = scene.get_node("Atmosphere")
	player.global_position = Vector3(250.0, 2.0, 7.0)
	for i in 120:                       # settle: shaders compiled, particles preprocessed
		await process_frame
	var space := scene.get_world_3d().direct_space_state
	var times := PackedFloat32Array()
	var cave_times := PackedFloat32Array()
	var out_times := PackedFloat32Array()
	var worst_dt := 0.0
	var worst_at := Vector3.ZERO
	var walked := 0.0
	var seg := 0
	var pos: Vector3 = PATH[0]
	var floor_y := 1.5
	var engaged := {}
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
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(pos.x, floor_y + 2.0, pos.z),
				Vector3(pos.x, floor_y - 3.0, pos.z), 1, [player.get_rid()]))
		if not hit.is_empty():
			floor_y = hit.position.y
		player.global_position = Vector3(pos.x, floor_y + 0.02, pos.z)
		player.velocity = Vector3.ZERO
		if to.length() > 0.01:
			pivot.global_rotation.y = atan2(-to.x, -to.z)
		times.append(dt)
		walked += dt
		if dt > worst_dt and walked > 0.5:
			worst_dt = dt
			worst_at = pos
		(cave_times if atmo._cave_count > 0 else out_times).append(dt)
		for e in get_nodes_in_group(&"enemies"):
			if e is EnemyDrone and (e as EnemyDrone).ground and (e as EnemyDrone).state == EnemyDrone.State.AGGRO:
				engaged[e.get_instance_id()] = true
	print("[fps] whole walk  %s" % _stats(times))
	print("[fps]   underground %s" % _stats(cave_times))
	print("[fps]   above ground %s" % _stats(out_times))
	print("[fps]   worst frame %.1f ms at %s | Brood that joined the chase: %d" % [worst_dt * 1000.0, worst_at.snappedf(0.1), engaged.size()])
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
