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

const TestEnv := preload("res://tools/test_env.gd")
## (the reference run, docs/PERFORMANCE.md: RTX 3070 Ti laptop, 1920 x 1080 -- 119 fps average, 65 fps 1% lows, +7 MB and
## +190 nodes over the ~130 s route: loot corpses the fights leave linger up to 300 s before they fade)
const MIN_AVG_FPS := 85.0
const MIN_LOW_FPS := 45.0
const MAX_MEM_GROWTH_MB := 15.0
const MAX_NODE_GROWTH := 320
const MAX_STRAY_PARTICLES := 12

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
	player.global_position = NavigationServer3D.map_get_closest_point(map, Vector3(33.5, 0, 8)) + Vector3.UP * 0.05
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
	var dir := (Vector3(33.5, 0, 8) - cp).normalized()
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
