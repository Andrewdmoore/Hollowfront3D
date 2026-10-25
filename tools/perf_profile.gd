extends SceneTree
## Profiles a play session on the performance route (tools/perf_route.gd: gate -> Supply Camp -> Workers' Block fight
## -> the Last Light's interior -> The Breach) and reports frame rate (average, 1% lows, spikes) overall and per stop,
## draw calls, objects drawn, lights / shadow casters, physics, navigation agents, active AI, animation, particles,
## audio, and memory / node counts over time (growth from lap to lap = a leak).
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/perf_profile.gd [-- quick|full [out.json]]
## [features=ranges,occlusion,sleep,lights,particles | features=none]  (default quick, everything on; full = 10 minutes)

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "perf_profile", "operator", false):
		return
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "quick"
	var out := args[1] if args.size() > 1 else ""
	# features=a,b,...: only these PerfManager features on ("none": all off) -- each step's share
	for a in args:
		if a.begins_with("features="):
			var on := a.trim_prefix("features=").split(",")
			for k: String in PerfManager.features:
				PerfManager.features[k] = k in on
			print("[perf] features: ", PerfManager.features)
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var route := PerfRoute.new(self, scene)
	var r: Dictionary = await route.run(mode, 600.0)
	print_report(r)
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(r, "\t"))
		f.close()
		print("[perf] wrote ", out)
	quit()


static func print_report(r: Dictionary) -> void:
	var o: Dictionary = r.overall
	print("[perf] %s, %s: %.0f s, %d frames | avg %.1f fps, 1%% low %.1f fps, worst %.1f ms, %d frames > 33 ms, %d > 50 ms" % [
		r.gpu, r.window, r.seconds, o.frames, o.avg_fps, o.low1_fps, o.max_ms, o.spikes_33, o.spikes_50])
	print("[perf] memory %.1f MB -> %.1f MB (max %.1f) | nodes %d -> %d" % [r.mem_start_mb, r.mem_end_mb, r.mem_max_mb, r.nodes_start, r.nodes_end])
	print("[perf] nodes that grew (class:name): ", r.get("node_growth", {}))
	for sp: Dictionary in r.get("spikes", []):
		print("[perf] spike %.1f ms at %.1f s (%s, %s): nodes %+d, awake mobs %d" % [sp.ms, sp.t, sp.stretch, sp.pos, sp.nodes_delta, sp.awake])
	var fields := ["draw_calls", "objects_drawn", "primitives", "physics_active", "nav_agents", "process_ms", "physics_ms", "static_mem_mb", "nodes"]
	var sfields := ["lights_on", "shadow_casters", "lights_near", "mobs", "mobs_awake", "anim_active", "gpu_particles", "audio_playing", "label3d"]
	var per := {}
	for f: String in fields:
		per[f] = PerfRoute.per_stretch(r.samples, f)
	var sper := {}
	for f: String in sfields:
		sper[f] = PerfRoute.per_stretch(r.scans, f)
	for k: String in r.stretches:
		var s: Dictionary = r.stretches[k]
		var line := "[perf]   %-26s avg %6.1f  1%% %6.1f  worst %6.1f ms |" % [k, s.avg_fps, s.low1_fps, s.max_ms]
		for f: String in fields:
			line += " %s %s" % [f, per[f].get(k, "-")]
		for f: String in sfields:
			line += " %s %s" % [f, sper[f].get(k, "-")]
		print(line)
	var mem := PackedStringArray()
	for i in range(0, r.samples.size(), 30):
		var s: Dictionary = r.samples[i]
		mem.append("%ds %.0fMB/%dn/%do" % [int(s.t), s.static_mem_mb, int(s.nodes), int(s.objects)])
	print("[perf] memory over time: ", ", ".join(mem))
