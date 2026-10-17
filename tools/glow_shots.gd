extends SceneTree
## Night screenshots of the glow-heavy spots in outpost_test.tscn (The Last Light interior, the gate) for
## comparing glow / emission settings, plus the emission energies the imported materials ended up with.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/glow_shots.gd -- <shot_dir> <suffix>
## Writes <shot_dir>/glow_<shot>_<suffix>.png. With the suffix "before", the old look is restored first for comparison:
## the previous glow settings, the emission energies the meshes had before outpost_import.gd capped them, and the bar's
## near-ceiling lights as the omni lights they used to be.

# [name, hour, player position, camera position, look at]
const OLD_OMNI_LIGHTS := ["Light_LastLight_Bar_01", "Light_LastLight_Bar_02", "Light_LastLight_Fill",
	"Light_LastLight_Fill_Cyan", "Light_LastLight_Door_Cyan", "Light_LastLight_Stage_Amber", "Light_LastLight_Darts"]
const SHOTS := [
	["bar_interior", 22.5, Vector3(15.3, 0.2, -29.9), Vector3(15.15, 1.6, -29.15), Vector3(10.43, 0.92, -20.36)],
	["gate_night", 22.5, Vector3(48.0, 0.6, 6.0), Vector3(46.0, 2.0, 6.5), Vector3(30.0, 2.5, 6.0)],
	["gate_dusk", 19.2, Vector3(48.0, 0.6, 6.0), Vector3(46.0, 2.0, 6.5), Vector3(30.0, 2.5, 6.0)],
]


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "glow_shots"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "user://", args[1] if args.size() > 1 else "shot")


func _run(shot_dir: String, suffix: String) -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	if suffix == "before":
		_restore_old_look(scene)
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	sun.paused = true
	print("[glow] intensity %.2f strength %.2f bloom %.2f hdr_threshold %.2f hdr_scale %.2f blend %d levels %s" % [
		env.glow_intensity, env.glow_strength, env.glow_bloom, env.glow_hdr_threshold, env.glow_hdr_scale,
		env.glow_blend_mode, [0, 1, 2, 3, 4, 5, 6].map(func(i: int) -> float: return env.get_glow_level(i))])
	var energies := {}
	var untiered := PackedStringArray()
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).get_active_material(0) as StandardMaterial3D
		if m and m.emission_enabled:
			var k := "%.2f" % m.emission_energy_multiplier
			energies[k] = energies.get(k, 0) + 1
			if not m.resource_name.contains("_E"):
				untiered.append(mi.name)
			elif m.resource_name.ends_with("_E1.5") and not String(mi.name).contains("Ceiling") and not String(mi.name).contains("Door_Light"):
				untiered.append(mi.name + "(default)")
	print("[glow] emissive meshes by energy: ", energies)
	print("[glow] default / untiered: ", ", ".join(untiered))
	for s in SHOTS:
		sun.set_hour(s[1])
		player.global_position = s[2]
		player.velocity = Vector3.ZERO
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 1500.0
		scene.add_child(cam)
		cam.global_position = s[3]
		cam.look_at(s[4])
		cam.current = true
		for i in 240:
			await process_frame
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := shot_dir.path_join("glow_%s_%s.png" % [s[0], suffix])
		root.get_texture().get_image().save_png(path)
		print("[shot] ", path)
		cam.queue_free()
	quit()


## Before Atmosphere._ready() copies the pulsing lamp materials: uncapped emission and the old glow settings.
func _restore_old_look(scene: Node) -> void:
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (mi as MeshInstance3D).mesh
		for i in (mesh.get_surface_count() if mesh else 0):
			var m := mesh.surface_get_material(i) as StandardMaterial3D
			if m and m.has_meta("source_emission_energy"):
				m.emission_energy_multiplier = float(m.get_meta("source_emission_energy"))
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var defaults := Environment.new()
	for level in 7:
		env.set_glow_level(level, defaults.get_glow_level(level))
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	for light_name in OLD_OMNI_LIGHTS:
		var spot := scene.find_child(light_name, true, false) as SpotLight3D
		if spot == null:                   # gone since The Last Light was rebuilt as the cantina
			continue
		var omni := OmniLight3D.new()
		omni.light_color = spot.light_color
		omni.light_energy = spot.light_energy
		omni.omni_range = clampf(2.5 + 2.2 * spot.light_energy, 4.0, 14.0)   # as outpost_import.gd sizes omni lights
		omni.omni_attenuation = 1.0
		for meta in spot.get_meta_list():
			omni.set_meta(meta, spot.get_meta(meta))
		for g in spot.get_groups():
			omni.add_to_group(g, true)
		spot.add_sibling(omni)
		omni.transform = spot.transform
		spot.get_parent().remove_child(spot)
		spot.free()
		omni.name = light_name
