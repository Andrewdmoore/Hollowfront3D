extends SceneTree
## Kassius' signal rig in the SW canyon of the Ashen Reaches, as the game shows it (outpost_test.tscn, afternoon light,
## no HUD): from the canyon approach (the end of the kassius road, coming down the ramp onto the canyon floor) and
## close, with the player standing on the floor beside the rig's deck pad for scale.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/kassius_rig_render.gd [-- <out_dir>]
## Writes <out_dir>/kassius_rig_approach.png and kassius_rig_close.png (default assets/renders).

const OUT := "res://assets/renders"
## Godot XZ = Blender (x, -y): the rig at Blender (-213, -132), its long axis 42 degrees off +X
const RIG := Vector2(-213.0, 132.0)
## [name, camera (x, z), camera height over the ground, look-at height over the rig's floor, player (x, z) or null, fov]
const SHOTS := [
	["approach", Vector2(-194.0, 109.0), 2.4, 2.5, null, 62.0],
	["close", Vector2(-223.5, 143.0), 1.8, 2.4, Vector2(-206.8, 138.6), 60.0],
]

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "kassius_rig_render"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else OUT)


func _run(out_dir: String) -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.5)
	for c in scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var floor_y := _ground(scene, RIG)
	for s in SHOTS:
		if s[4] != null:
			player.global_position = Vector3(s[4].x, _ground(scene, s[4]) + 0.05, s[4].y)
			player.velocity = Vector3.ZERO
			(player.get_node("Visual") as Node3D).look_at(Vector3(RIG.x, player.global_position.y, RIG.y), Vector3.UP, true)
		else:
			player.global_position = Vector3(-150.0, 30.0, 40.0)        # (out of the shot)
		var cam := Camera3D.new()
		cam.fov = s[5]
		cam.far = 1500.0
		scene.add_child(cam)
		cam.global_position = Vector3(s[1].x, _ground(scene, s[1]) + s[2], s[1].y)
		cam.look_at(Vector3(RIG.x, floor_y + s[3], RIG.y))
		cam.current = true
		for i in 120:
			await process_frame
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := out_dir.path_join("kassius_rig_%s.png" % s[0])
		root.get_texture().get_image().save_png(path)
		print("[kassius_rig] ", path)
		cam.queue_free()
	quit()


## The ground height (collision layer 1) at a Godot (x, z).
func _ground(scene: Node3D, xz: Vector2) -> float:
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x, 60.0, xz.y), Vector3(xz.x, -60.0, xz.y), 1))
	return hit.position.y if hit else 0.0
