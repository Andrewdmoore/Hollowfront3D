extends SceneTree
## What each system costs, frame by frame: at a few spots on the performance route (tools/perf_route.gd), the frame
## time with everything on, then with one thing switched off at a time (mobs' AI, mobs drawn, NPCs, shadows, the
## point / spot lights, the atmosphere's effects, 3D labels, the zone / station / terrain drawn, the HUD, fog). The
## difference is that system's share. Dusk, vsync off, real-time frames.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/perf_ablate.gd

const TestEnv := preload("res://tools/test_env.gd")
const MEASURE := 3.0
const SETTLE := 0.8
const SPOTS := [["station plaza", Vector3(-4, 0, 4), 0.0], ["desert road", Vector3(-100, 0, -12), 0.0],
	["workers block", "Zone/POI_WorkersBlock", 0.0], ["cantina", "Outpost/LastLight_Floor", 0.0]]

var _scene: Node3D
var _parked: Array = []


func _initialize() -> void:
	if not TestEnv.start(self, "perf_ablate", "operator", false):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	var route := PerfRoute.new(self, _scene)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var sun := _scene.get_node("Sun") as DayNightCycle
	await process_frame
	sun.set_hour(PerfRoute.HOUR)
	sun.paused = true
	for i in 300:
		await process_frame
	var player := _scene.get_node("TestPlayer3D") as CharacterBody3D
	var pm := _scene.get_node_or_null("PerfManager")
	var toggles := {
		"awake_mobs_off": func(on: bool) -> void: _each(get_nodes_in_group(&"enemies"), func(n: Node) -> void:
			if on:
				if n.has_meta(&"_abl"):
					n.process_mode = Node.PROCESS_MODE_INHERIT
					n.remove_meta(&"_abl")
			elif n.process_mode != Node.PROCESS_MODE_DISABLED:
				n.set_meta(&"_abl", true)
				n.process_mode = Node.PROCESS_MODE_DISABLED),
		"asleep_mobs_hidden": func(on: bool) -> void: _each(get_nodes_in_group(&"enemies"), func(n: Node) -> void:
			if n.process_mode == Node.PROCESS_MODE_DISABLED:
				(n as Node3D).visible = on),
		"asleep_mobs_out_of_tree": _out_of_tree,
		"mobs_ai_off": func(on: bool) -> void: _each(get_nodes_in_group(&"enemies"), func(n: Node) -> void: n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED),
		"mobs_hidden": func(on: bool) -> void: _each(get_nodes_in_group(&"enemies"), func(n: Node) -> void:
			n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			(n as Node3D).visible = on),
		"npcs_off": func(on: bool) -> void:
			var n := _scene.get_node("Npcs") as Node3D
			n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			n.visible = on,
		"npcs_hidden": func(on: bool) -> void: (_scene.get_node("Npcs") as Node3D).visible = on,
		"npcs_frozen": func(on: bool) -> void:
			(_scene.get_node("Npcs") as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED,
		"npc_shadows_off": func(on: bool) -> void: _each(_scene.get_node("Npcs").find_children("*", "GeometryInstance3D", true, false), func(g: Node) -> void:
			if on:
				(g as GeometryInstance3D).cast_shadow = int(g.get_meta(&"_abl_cs", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
			else:
				g.set_meta(&"_abl_cs", (g as GeometryInstance3D).cast_shadow)
				(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"clutter_shadows_off": func(on: bool) -> void: _each(_scene.get_node("Outpost").find_children("*", "GeometryInstance3D", true, false) + _scene.get_node("Zone").find_children("*", "GeometryInstance3D", true, false), func(g: Node) -> void:
			var gi := g as GeometryInstance3D
			if gi.visibility_range_end > 0.0 and gi.visibility_range_end <= 90.0:
				if on:
					gi.cast_shadow = int(g.get_meta(&"_abl_cs2", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
				else:
					g.set_meta(&"_abl_cs2", gi.cast_shadow)
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"medium_shadows_off": func(on: bool) -> void: _each(_scene.get_node("Outpost").find_children("*", "GeometryInstance3D", true, false) + _scene.get_node("Zone").find_children("*", "GeometryInstance3D", true, false), func(g: Node) -> void:
			var gi := g as GeometryInstance3D
			if gi.visibility_range_end > 0.0 and gi.visibility_range_end <= 160.0:
				if on:
					gi.cast_shadow = int(g.get_meta(&"_abl_cs3", GeometryInstance3D.SHADOW_CASTING_SETTING_ON))
				else:
					g.set_meta(&"_abl_cs3", gi.cast_shadow)
					gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"omni_shadows_off": func(on: bool) -> void: _each(_scene.find_children("*", "Light3D", true, false), func(l: Node) -> void:
			if not l is DirectionalLight3D:
				if on:
					(l as Light3D).shadow_enabled = bool(l.get_meta(&"_abl_sh", (l as Light3D).shadow_enabled))
				else:
					l.set_meta(&"_abl_sh", (l as Light3D).shadow_enabled)
					(l as Light3D).shadow_enabled = false),
		"omni_lights_off": func(on: bool) -> void: _each(_scene.find_children("*", "Light3D", true, false), func(l: Node) -> void:
			if not l is DirectionalLight3D:
				if on:
					(l as Light3D).visible = bool(l.get_meta(&"_abl_v", true))
				else:
					l.set_meta(&"_abl_v", (l as Light3D).visible)
					(l as Light3D).visible = false),
		"sun_shadow_off": func(on: bool) -> void: (_scene.get_node("Sun") as DirectionalLight3D).shadow_enabled = on,
		"atmosphere_off": func(on: bool) -> void:
			var a := _scene.get_node("Atmosphere") as Node3D
			a.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			a.visible = on,
		"label3d_hidden": func(on: bool) -> void: _each(_scene.find_children("*", "Label3D", true, false), func(l: Node) -> void: (l as Node3D).visible = on),
		"zone_hidden": func(on: bool) -> void: (_scene.get_node("Zone") as Node3D).visible = on,
		"outpost_hidden": func(on: bool) -> void: (_scene.get_node("Outpost") as Node3D).visible = on,
		"terrain_hidden": func(on: bool) -> void: (_scene.get_node("Terrain") as Node3D).visible = on,
		"hud_hidden": func(on: bool) -> void: _each(_scene.find_children("*", "CanvasLayer", true, false), func(c: Node) -> void: (c as CanvasLayer).visible = on),
		"enemies_node_off": func(on: bool) -> void:
			var q := _scene.get_node("Enemies")
			q.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED,
		"seats_off": func(on: bool) -> void:
			var q := _scene.get_node("Seats")
			q.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED,
		"quest_world_off": func(on: bool) -> void:
			var q := _scene.get_node("QuestWorld")
			q.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED,
		"player_off": func(on: bool) -> void:
			var pl := _scene.get_node("TestPlayer3D")
			pl.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED,
		"sun_off": func(on: bool) -> void: (_scene.get_node("Sun") as DirectionalLight3D).visible = on,
		"fog_off": func(on: bool) -> void:
			var env := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
			env.fog_enabled = on
			env.volumetric_fog_enabled = on if env.has_meta(&"_vf") and env.get_meta(&"_vf") else false,
	}
	var env0 := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	env0.set_meta(&"_vf", env0.volumetric_fog_enabled)
	for spot: Array in SPOTS:
		var at: Vector3 = spot[1] if spot[1] is Vector3 else (_scene.get_node(String(spot[1])) as Node3D).global_position
		var map := _scene.get_world_3d().navigation_map
		player.global_position = NavigationServer3D.map_get_closest_point(map, at) + Vector3.UP * (0.05 + float(spot[2]))
		player.velocity = Vector3.ZERO
		var base := await _measure()
		var line := "[ablate] %-14s base %5.1f ms (%4.1f fps), draws %d, objects %d, physics %.1f ms, process %.1f ms |" % [spot[0], base[0], 1000.0 / base[0], base[1], base[2],
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0]
		for k: String in toggles:
			if pm:
				pm.process_mode = Node.PROCESS_MODE_DISABLED
			toggles[k].call(false)
			var m := await _measure()
			toggles[k].call(true)
			if pm:
				pm.process_mode = Node.PROCESS_MODE_INHERIT
			line += " %s -%.1f ms (phys -%.1f)" % [k, base[0] - m[0], base[3] - m[3]]
		print(line)
	quit()


func _each(list: Array, f: Callable) -> void:
	for n in list:
		f.call(n)


## [average frame ms over MEASURE s, draw calls, objects drawn] after SETTLE s.
func _measure() -> Array:
	var t := 0.0
	var last := Time.get_ticks_usec()
	while t < SETTLE:
		await process_frame
		var now := Time.get_ticks_usec()
		t += (now - last) / 1e6
		last = now
	t = 0.0
	var n := 0
	var phys := 0.0
	var draws := 0.0
	var objs := 0.0
	while t < MEASURE:
		await process_frame
		var now := Time.get_ticks_usec()
		t += (now - last) / 1e6
		last = now
		n += 1
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	return [t * 1000.0 / n, int(draws / n), int(objs / n), phys / n]


func _out_of_tree(on: bool) -> void:
	if on:
		for n in _parked:
			_scene.get_node("Enemies").add_child(n)
		_parked.clear()
		return
	for n in get_nodes_in_group(&"enemies"):
		if n.process_mode == Node.PROCESS_MODE_DISABLED:
			_parked.append(n)
			n.get_parent().remove_child(n)
