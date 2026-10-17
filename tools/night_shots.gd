extends SceneTree
## Midnight screenshots for checking how readable the night is: the gate, the Supply Camp, the station from above, and
## inside the Underdeep cavern (which must stay dark). Prints each shot's mean brightness.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/night_shots.gd -- <shot_dir> [before]
## Writes <shot_dir>/night_<shot>.png; with "before", the old (pre moonlight) night keyframes are put back first and
## the files are night_<shot>_before.png, for comparison.

const HOUR := 0.0
# [name, camera position, look at, player position (the cave shot needs the player inside the cave)]
const SHOTS := [
	["gate", Vector3(58.0, 4.5, 15.0), Vector3(32.0, 2.0, 6.0), Vector3(61.0, 0.0, 16.0)],
	["supply_camp", Vector3(124.0, 6.0, 15.0), Vector3(150.0, 1.0, 3.0), Vector3(120.0, 0.0, 16.0)],
	["station", Vector3(52.0, 22.0, 42.0), Vector3(2.0, 0.0, 0.0), Vector3(56.0, 0.0, 46.0)],
	["cave", Vector3(249.0, -9.5, 63.0), Vector3(238.0, -11.5, 75.0), Vector3(250.5, -11.0, 61.5)],
]
## The night keyframes before the moonlight change (DayNightCycle._keys indices 0, 1, 7, 8).
const OLD_NIGHT := {
	0: {"sun": Color(0.55, 0.65, 0.95), "sun_e": 0.18, "amb": Color(0.16, 0.19, 0.30), "amb_e": 0.55, "fog": Color(0.06, 0.07, 0.11)},
	1: {"sun": Color(0.55, 0.65, 0.95), "sun_e": 0.15, "amb": Color(0.17, 0.19, 0.29), "amb_e": 0.55, "fog": Color(0.08, 0.08, 0.12)},
	7: {"sun": Color(0.55, 0.62, 0.92), "sun_e": 0.12, "amb": Color(0.18, 0.18, 0.28), "amb_e": 0.55, "fog": Color(0.13, 0.10, 0.14)},
	8: {"sun": Color(0.55, 0.65, 0.95), "sun_e": 0.18, "amb": Color(0.16, 0.19, 0.30), "amb_e": 0.55, "fog": Color(0.06, 0.07, 0.11)},
}


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "night_shots"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "user://", args.size() > 1 and args[1] == "before")


func _run(shot_dir: String, before: bool) -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var atmo: Node = scene.get_node("Atmosphere")
	sun.paused = true
	if before:
		for i in OLD_NIGHT:
			for k in OLD_NIGHT[i]:
				sun._keys[i][k] = OLD_NIGHT[i][k]
	var space := scene.get_world_3d().direct_space_state
	for s in SHOTS:
		var p: Vector3 = s[3]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 30.0, 1, [player.get_rid()]))
		player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
		player.velocity = Vector3.ZERO
		sun.set_hour(HOUR)
		var cam := Camera3D.new()
		cam.fov = 70.0
		cam.far = 1500.0
		scene.add_child(cam)
		cam.global_position = s[1]
		cam.look_at(s[2])
		cam.current = true
		for i in 180:                    # lamps, the cave's ambient fade, particles settle
			await process_frame
		sun.refresh()
		for i in 3:
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var path := shot_dir.path_join("night_%s%s.png" % [s[0], "_before" if before else ""])
		img.save_png(path)
		print("[night] %-12s mean brightness %.3f | moon %.2f ambient %.2f (cave blend %.2f) -> %s" % [s[0], _mean(img),
				sun.light_energy, env.ambient_light_energy, float(atmo.get("cave_blend")), path])
		cam.queue_free()
	QuestLog.instance().reset()
	quit()


## Mean luminance (0..1) of a downscaled copy.
func _mean(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(96, 54, Image.INTERPOLATE_BILINEAR)
	var total := 0.0
	for y in small.get_height():
		for x in small.get_width():
			total += small.get_pixel(x, y).get_luminance()
	return total / (small.get_width() * small.get_height())
