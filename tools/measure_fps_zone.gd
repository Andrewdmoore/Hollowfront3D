extends SceneTree
## Walks the player from the gate out to Perimeter's Edge (the navmesh route: beacon road, past the Supply Camp
## drones, out to the crevasse) at run speed with vsync off and reports frame rate, overall and per stretch of the
## route, plus how much of it was spent in combat. Dusk (19:00) as measure_fps.gd: densest ash, thickest haze, all
## lamps on. The player can't die on the walk (drones still aggro, shoot and spawn floating numbers / FX).
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/measure_fps_zone.gd

const SPEED := 5.0                 # Operator run speed (m/s)
const HOUR := 19.0
const GATE := Vector3(33.5, 0.05, 8.0)
## Route stretches by distance from the station centre (m).
const STRETCHES := [["gate -> starter camps", 0.0, 100.0], ["road -> Supply Camp", 100.0, 175.0],
	["Supply Camp -> Perimeter's Edge", 175.0, 1000.0]]


## Sandboxed (never the player's saves), a fresh test character from the current data
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "measure_fps_zone", "operator", false):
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
	var pivot: Node3D = player.get_node("CameraPivot")
	var map := scene.get_world_3d().navigation_map
	var goal_marker := scene.get_node("Zone/POI_PerimeterEdge") as Node3D
	var route := PackedVector3Array()
	for i in 600:                       # nav map sync, then settle: shaders compiled, particles preprocessed
		await process_frame
		if i > 120:
			var q := NavigationPathQueryParameters3D.new()
			q.map = map
			q.start_position = NavigationServer3D.map_get_closest_point(map, GATE)
			q.target_position = NavigationServer3D.map_get_closest_point(map, goal_marker.position)
			q.path_search_max_polygons = 0
			var r := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(q, r)
			route = r.path
			if route.size() > 1 and route[route.size() - 1].distance_to(q.target_position) < 1.0:
				break
	var length := 0.0
	for i in range(1, route.size()):
		length += route[i].distance_to(route[i - 1])
	print("[fps-zone] route gate -> Perimeter's Edge: %d points, %.0f m" % [route.size(), length])

	var space := scene.get_world_3d().direct_space_state
	var times := PackedFloat32Array()
	var by_stretch := {}
	var combat_times := PackedFloat32Array()
	for s in STRETCHES:
		by_stretch[s[0]] = PackedFloat32Array()
	var worst_dt := 0.0
	var worst_at := Vector3.ZERO
	var walked := 0.0
	var seg := 0
	var pos: Vector3 = route[0]
	var max_drones := 0
	var last := Time.get_ticks_usec()
	while seg < route.size() - 1:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		last = now
		var target: Vector3 = route[seg + 1]
		var to := target - pos
		to.y = 0
		var step := SPEED * dt
		if to.length() <= step:
			pos = target
			seg += 1
		else:
			pos += to.normalized() * step
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 3.0, pos + Vector3.DOWN * 4.0, 1, [player.get_rid()]))
		var y: float = hit.position.y if not hit.is_empty() else pos.y
		player.global_position = Vector3(pos.x, y + 0.02, pos.z)
		player.velocity = Vector3.ZERO
		player.max_health = 1e9
		player.health = 1e9
		if to.length() > 0.01:
			pivot.global_rotation.y = atan2(-to.x, -to.z)
		times.append(dt)
		walked += dt
		if dt > worst_dt and walked > 0.5:
			worst_dt = dt
			worst_at = pos
		var d := Vector2(pos.x, pos.z).length()
		for s in STRETCHES:
			if d >= s[1] and d < s[2]:
				by_stretch[s[0]].append(dt)
		var aggro := 0
		for e in get_nodes_in_group(&"enemies"):
			if e is EnemyDrone and e.state == EnemyDrone.State.AGGRO:
				aggro += 1
		max_drones = maxi(max_drones, aggro)
		if aggro > 0:
			combat_times.append(dt)
	print("[fps-zone] walk %.0f s | %s" % [walked, _stats(times)])
	for s in STRETCHES:
		print("[fps-zone]   %-32s %s" % [s[0], _stats(by_stretch[s[0]])])
	print("[fps-zone]   %-32s %s (up to %d drones aggroed)" % ["in combat", _stats(combat_times), max_drones])
	print("[fps-zone]   worst frame %.1f ms at %s" % [worst_dt * 1000.0, worst_at.snappedf(0.1)])
	print("[fps-zone] gpu: %s | %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size()])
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
	var p99: float = sorted[maxi(int(sorted.size() * 0.99) - 1, 0)]
	var worst: float = sorted[sorted.size() - 1]
	return "frames=%d avg %.0f fps (%.2f ms) | 1%% low %.0f fps (%.2f ms) | worst %.1f ms" % [
		t.size(), 1.0 / avg, avg * 1000.0, 1.0 / p99, p99 * 1000.0, worst * 1000.0]
