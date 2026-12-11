extends SceneTree
## Performance check (windowed: it renders): godot --path . --resolution 1920x1080 -s res://tools/verify_performance.gd
## Sandboxed (TestEnv), real-time frames, vsync off. On the performance route (tools/perf_route.gd, quick: gate ->
## Supply Camp -> Workers' Block fight -> the Last Light -> The Breach) it fails if
##   - the average frame rate or the 1% lows fall under MIN_AVG_FPS / MIN_LOW_FPS (docs/PERFORMANCE.md: measured on the
##     reference machine; the thresholds leave headroom under what it does now)
##   - memory or the node count grows by more than MAX_MEM_GROWTH_MB / MAX_NODE_GROWTH over the run, or one-shot
##     effects (unnamed GPUParticles3D) pile up
##   - more point / spot lights cast shadows than the budget (PerfManager.SHADOW_BUDGET; the walled lights near the
##     player, which keep theirs so light doesn't leak through walls, aside)
## and that the PerfManager works: far mobs asleep, a camp wakes as a group when the player walks up (before any of it
## can aggro), the static world drawn to size-based ranges, the occluders built, the lamps still switch at dusk / dawn.
## Then Outpost-42 (Outpost42City): the shuttle up, and a walk at running speed through the city on its baked navmesh
## (O42_ROUTE: the Docks, Arrival Way, the Concourse, Meridian Avenue, a Commerce street, the Ring, Horizon Walk, the
## Arboretum, the Event Horizon, the Observation Lounge) with the districts streaming in and out round the player as in
## play: it fails under O42_MIN_AVG_FPS / O42_MIN_LOW_FPS, or with streaming hitches (frames over O42_HITCH_MS) more than
## O42_MAX_HITCHES, or with more than Outpost42City.SHADOW_BUDGET lights casting shadows.
## (-- city: only the Outpost-42 part.)

const TestEnv := preload("res://tools/test_env.gd")
## (the reference run, docs/PERFORMANCE.md: RTX 3070 Ti laptop, 1920 x 1080 -- 119 fps average, 65 fps 1% lows, +7 MB and
## +190 nodes over the ~130 s route: loot corpses the fights leave linger up to 300 s before they fade)
const MIN_AVG_FPS := 85.0
const MIN_LOW_FPS := 45.0
const MAX_MEM_GROWTH_MB := 15.0
const MAX_NODE_GROWTH := 320
const MAX_STRAY_PARTICLES := 12
## Outpost-42: "a steady 60" -- the average at least 60, the 1% lows at least 40, few streaming hitches.
const O42_MIN_AVG_FPS := 60.0
const O42_MIN_LOW_FPS := 40.0
const O42_HITCH_MS := 100.0
const O42_CONCOURSE_LOW := 45.0
const O42_MAX_HITCHES := 6
const O42_SPEED := 5.0
## [stretch, city-space point]
const O42_ROUTE := [
	["Docks", Vector3(-0.0, 0.0, -151.0)], ["Docks south", Vector3(-7.6, 0.0, -130.7)], ["Arrival Way", Vector3(0.0, 0.0, -83.4)],
	["Grand Concourse", Vector3(6.0, 0.0, -27.0)], ["Meridian Avenue", Vector3(67.6, 0.0, 0.0)],
	["Commerce Ring", Vector3(47.7, 0.0, -47.7)], ["Commerce Ring 2", Vector3(70.0, 0.0, -38.2)],
	["Ring Promenade", Vector3(110.6, 0.0, 22.9)], ["Ring Promenade S", Vector3(22.9, 0.0, 114.0)],
	["Arboretum", Vector3(0.0, 0.0, 137.7)], ["Event Horizon", Vector3(41.9, 0.0, 137.7)],
	["Observation Lounge", Vector3(0.0, 0.0, 168.2)],
]

var _ok := true
var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "verify_performance", "operator", false):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[perf]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	if "city" in OS.get_cmdline_user_args():
		for i in 30:
			await process_frame
		await _outpost42()
		print("[perf] all ok: ", _ok)
		quit(0 if _ok else 1)
		return
	var route := PerfRoute.new(self, _scene)
	var r: Dictionary = await route.run("quick")
	var o: Dictionary = r.overall
	print("[perf] route: %.0f s, avg %.1f fps, 1%% low %.1f fps, worst %.1f ms | memory %.1f -> %.1f MB, nodes %d -> %d" % [
		r.seconds, o.avg_fps, o.low1_fps, o.max_ms, r.mem_start_mb, r.mem_end_mb, r.nodes_start, r.nodes_end])
	for k: String in r.stretches:
		var s: Dictionary = r.stretches[k]
		print("[perf]   %-24s avg %6.1f fps  1%% low %6.1f fps" % [k, s.avg_fps, s.low1_fps])
	_check(float(o.avg_fps) >= MIN_AVG_FPS, "average frame rate %.1f fps (at least %.0f)" % [o.avg_fps, MIN_AVG_FPS])
	_check(float(o.low1_fps) >= MIN_LOW_FPS, "1%% lows %.1f fps (at least %.0f)" % [o.low1_fps, MIN_LOW_FPS])
	var mem_growth := float(r.mem_end_mb) - float(r.mem_start_mb)
	var node_growth := int(r.nodes_end) - int(r.nodes_start)
	_check(mem_growth <= MAX_MEM_GROWTH_MB, "memory grows %.1f MB over the route (at most %.0f)" % [mem_growth, MAX_MEM_GROWTH_MB])
	_check(node_growth <= MAX_NODE_GROWTH, "the node count grows %d (at most %d; lingering loot corpses count)" % [node_growth, MAX_NODE_GROWTH])
	var stray := int(r.node_growth.get("GPUParticles3D:@GPUParticles3D@", 0))
	_check(stray <= MAX_STRAY_PARTICLES, "one-shot effects don't pile up (%d unnamed particle systems more than at the start)" % stray)
	var worst_shadows := 0
	var worst_walled := 0
	for s: Dictionary in r.scans:
		worst_shadows = maxi(worst_shadows, int(s.shadow_casters) - int(s.walled_casters))
		worst_walled = maxi(worst_walled, int(s.walled_casters))
	_check(worst_shadows <= PerfManager.SHADOW_BUDGET + 1, "at most %d lights cast shadows at a time, the sun included, besides the walled ones near the player (worst %d, walled at most %d)" % [
		PerfManager.SHADOW_BUDGET + 1, worst_shadows, worst_walled])
	await _manager()
	await _outpost42()
	print("[perf] all ok: ", _ok)
	quit(0 if _ok else 1)


## The PerfManager's parts, driven directly.
func _manager() -> void:
	print("[perf] ---- the PerfManager")
	var pm := _scene.get_node("PerfManager") as PerfManager
	var player := _scene.get_node("TestPlayer3D") as CharacterBody3D
	var map := _scene.get_world_3d().navigation_map
	_check(pm.occluders >= 10 and _scene.has_node("Occluders/Occluder_Terrain"), "occluders built: the terrain and %d wall / roof / floor boxes" % (pm.occluders - 1))
	var ranged := 0
	var small_ranged := 0
	var small := 0
	for g in _scene.get_node("Outpost").find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if String(gi.name).begins_with("Terrain") or not gi.visible:
			continue
		var s := (gi.global_transform.basis * gi.get_aabb().size).abs()          # (world size, as the PerfManager reads it)
		var m := maxf(s.x, maxf(s.y, s.z))
		if gi.visibility_range_end > 0.0:
			ranged += 1
		if m <= 0.6:
			small += 1
			small_ranged += int(gi.visibility_range_end > 0.0 and gi.visibility_range_end <= 45.0)
	_check(ranged > 100 and small_ranged == small, "the station's meshes drawn to size-based ranges (%d ranged; clutter under 0.6 m: %d / %d within 45 m)" % [ranged, small_ranged, small])
	# far mobs asleep; a camp wakes as one when the player walks up
	player.global_position = NavigationServer3D.map_get_closest_point(map, Vector3(25.1, 0, 6.0)) + Vector3.UP * 0.05
	await _frames(20)
	var far: Array = (get_nodes_in_group(&"enemies") + get_nodes_in_group(&"enemies_asleep")).filter(func(e: Node) -> bool: return (e as Node3D).global_position.distance_to(player.global_position) > PerfManager.SLEEP_FAR + 5.0)
	var asleep := far.filter(func(e: Node) -> bool: return e.process_mode == Node.PROCESS_MODE_DISABLED)
	_check(not far.is_empty() and asleep.size() >= far.size() * 0.95, "mobs far from the player sleep (%d / %d beyond %.0f m)" % [asleep.size(), far.size(), PerfManager.SLEEP_FAR])
	# (the Old Relay Station's Sentries: off the route, so nothing has killed them)
	var camp := _scene.get_node_or_null("Enemies/Camp_Relay_Sentries") as EnemySpawnPoint
	if camp == null:
		_check(false, "the Relay Station's Sentry camp is there to wake")
		return
	var members: Array = (get_nodes_in_group(&"enemies") + get_nodes_in_group(&"enemies_asleep")).filter(func(e: Node) -> bool: return e.get("camp") == camp)
	var was_asleep := members.all(func(e: Node) -> bool: return e.process_mode == Node.PROCESS_MODE_DISABLED)
	var cp := camp.global_position
	var dir := (Vector3(25.1, 0, 6.0) - cp).normalized()
	player.global_position = NavigationServer3D.map_get_closest_point(map, cp + dir * (PerfManager.WAKE_NEAR - 6.0)) + Vector3.UP * 0.05
	await _frames(20)
	var woke := members.all(func(e: Node) -> bool: return is_instance_valid(e) and e.process_mode != Node.PROCESS_MODE_DISABLED)
	var calm := members.all(func(e: Node) -> bool: return is_instance_valid(e) and (e as EnemyDrone).state == EnemyDrone.State.IDLE)
	_check(members.size() >= 2 and was_asleep and woke and calm, "the Relay Station's %d Sentries slept, woke together at %.0f m and are still idle (no fight starts on waking)" % [members.size(), PerfManager.WAKE_NEAR - 6.0])
	# the lamps: the dusk / dawn switch still drives them; the budget only takes shadows away
	var sun := _scene.get_node("Sun") as DayNightCycle
	sun.set_hour(12.0)
	await create_timer(2.5).timeout
	var lamps := get_nodes_in_group(&"outpost_lamp_exterior").filter(func(n: Node) -> bool: return n is Light3D)
	var off_by_day := lamps.filter(func(l: Light3D) -> bool: return not l.visible).size()
	sun.set_hour(20.0)
	await create_timer(2.5).timeout
	var on_at_night := lamps.filter(func(l: Light3D) -> bool: return l.visible and l.light_energy > 0.0).size()
	_check(not lamps.is_empty() and off_by_day == lamps.size() and on_at_night == lamps.size(),
		"the lamps still switch: %d / %d off by day, %d / %d on at night" % [off_by_day, lamps.size(), on_at_night, lamps.size()])


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Outpost-42: up the Well, then the walk through the city (O42_ROUTE), measured.
func _outpost42() -> void:
	print("[perf] ---- Outpost-42")
	var player := _scene.get_node("TestPlayer3D") as CharacterBody3D
	var pivot := player.get("_pivot") as Node3D
	ShuttleFlight.skip_cutscene = true
	Outpost42City.debug_timing = "city" in OS.get_cmdline_user_args()
	await ShuttleFlight.fly_up(self, player)
	ShuttleFlight.skip_cutscene = false
	var city := Outpost42City.current(self)
	if city == null:
		_check(false, "the shuttle brought the player up to Outpost-42")
		return
	if city.ceremony:
		city.ceremony.done = true                    # (no ceremony in the way)
	var nm := load(Outpost42City.DIR + "nav.res") as NavigationMesh
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	NavigationServer3D.map_set_active(map, true)
	NavigationServer3D.map_set_link_connection_radius(map, 4.0)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var first: Vector3 = O42_ROUTE[0][1]
	for i in 400:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_closest_point(map, first) != Vector3.ZERO:
			break
	var space := player.get_world_3d().direct_space_state
	var frames := PackedFloat32Array()
	var by := {}
	var hitches: Array[String] = []
	var slow_log: Array[String] = []             # (printed after the route: printing mid-run makes slow frames itself)
	var worst_shadows := 0
	var mem0 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	var last := Time.get_ticks_usec()
	await create_timer(2.0).timeout                  # (settle: the arrival's chunks and people in)
	last = Time.get_ticks_usec()
	var pos := city.to_local(player.global_position)
	for leg in range(1, O42_ROUTE.size()):
		var stretch := String(O42_ROUTE[leg][0])
		var qp := NavigationPathQueryParameters3D.new()
		qp.map = map
		qp.start_position = NavigationServer3D.map_get_closest_point(map, pos)
		qp.target_position = NavigationServer3D.map_get_closest_point(map, O42_ROUTE[leg][1])
		qp.path_search_max_polygons = 0
		var res := NavigationPathQueryResult3D.new()
		NavigationServer3D.query_path(qp, res)
		var path := res.path
		if path.size() < 2:
			_check(false, "Outpost-42 route: a path to %s" % stretch)
			continue
		var seg := 0
		pos = path[0]
		while seg < path.size() - 1:
			await process_frame
			var now := Time.get_ticks_usec()
			var dt := minf((now - last) / 1e6, 0.5)
			last = now
			frames.append(dt)
			var fs: PackedFloat32Array = by.get(stretch, PackedFloat32Array())
			fs.append(dt)
			by[stretch] = fs                    # (packed arrays are values: put it back)
			if dt * 1000.0 > 25.0 and Outpost42City.debug_timing:
				var f := Engine.get_process_frames()
				var ev := Outpost42City.events.filter(func(e: Array) -> bool: return int(e[0]) >= f - 2)
				slow_log.append("[o42 timing] SLOW %.0f ms at %s: %s" % [dt * 1000.0, stretch, ", ".join(ev.map(func(e: Array) -> String: return "%s %.0fms" % [e[1], e[2]]))])
			if dt * 1000.0 > O42_HITCH_MS:
				hitches.append("%s %.0f ms (%s)" % [stretch, dt * 1000.0, ", ".join(city.chunks.keys().filter(func(k: String) -> bool: return city.chunks[k].state == "loading"))])
			var to: Vector3 = path[seg + 1] - pos
			var step := O42_SPEED * dt
			if to.length() <= step:
				pos = path[seg + 1]
				seg += 1
			else:
				pos += to.normalized() * step
			var g := city.to_global(pos)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.5, g + Vector3.DOWN * 3.0, 1, [player.get_rid()]))
			player.global_position = (hit.position as Vector3) + Vector3.UP * 0.02 if not hit.is_empty() else g
			player.velocity = Vector3.ZERO
			var flat := Vector3(to.x, 0.0, to.z)
			if pivot and flat.length() > 0.01:
				pivot.global_rotation.y = atan2(-flat.x, -flat.z)
			worst_shadows = maxi(worst_shadows, city.shadowed_lights())
	for l in slow_log:
		print(l)
	var o := PerfRoute.frame_stats(frames)
	var mem1 := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	print("[perf] Outpost-42: %d frames, avg %.1f fps, 1%% low %.1f fps, worst %.1f ms | memory %.0f -> %.0f MB | chunks in at the end: %s" % [
		o.frames, o.avg_fps, o.low1_fps, o.max_ms, mem0, mem1, city.loaded_chunks()])
	for k: String in by:
		var st := PerfRoute.frame_stats(by[k])
		print("[perf]   %-24s avg %6.1f fps  1%% low %6.1f fps  worst %6.1f ms" % [k, st.avg_fps, st.low1_fps, st.max_ms])
	_check(float(o.avg_fps) >= O42_MIN_AVG_FPS, "Outpost-42: average %.1f fps (at least %.0f)" % [o.avg_fps, O42_MIN_AVG_FPS])
	_check(float(o.low1_fps) >= O42_MIN_LOW_FPS, "Outpost-42: 1%% lows %.1f fps (at least %.0f)" % [o.low1_fps, O42_MIN_LOW_FPS])
	var con := PerfRoute.frame_stats(by.get("Grand Concourse", PackedFloat32Array()))
	_check(float(con.low1_fps) >= O42_CONCOURSE_LOW, "Outpost-42: the Grand Concourse's 1%% lows %.1f fps (at least %.0f: the quadrants behind its drum stay out)" % [con.low1_fps, O42_CONCOURSE_LOW])
	_check(hitches.size() <= O42_MAX_HITCHES, "Outpost-42: %d streaming hitches over %.0f ms (at most %d)%s" % [hitches.size(), O42_HITCH_MS, O42_MAX_HITCHES,
		(": " + "; ".join(hitches.slice(0, 8))) if not hitches.is_empty() else ""])
	_check(worst_shadows <= Outpost42City.SHADOW_BUDGET, "Outpost-42: at most %d lights cast shadows (worst %d)" % [Outpost42City.SHADOW_BUDGET, worst_shadows])
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)
