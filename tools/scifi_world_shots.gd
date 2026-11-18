extends SceneTree
## Sci-Fi Worlds world dressing, before / after shots (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/scifi_world_shots.gd -- <dir> <tag>
## <dir>/<tag>_<place>.png for: the plaza, the east / north / west gates, the landing pad, the market, a drone camp (the
## Supply Camp), the Workers' Block and the Breach entrance -- midday, enemies and UI hidden, the same cameras every run
## (docs/SCIFI_WORLDS_ASSETS.md). Sandboxed (tools/test_env.gd).

const TestEnv := preload("res://tools/test_env.gd")

## place -> [camera, look-at] in Godot metres; a y of NAN is put on the ground there (+ the offset in the other y)
const SHOTS := [
	["plaza", Vector3(12.0, 6.5, 12.0), Vector3(-5.0, 0.8, -5.0)],
	["market", Vector3(-6.0, 4.0, 9.0), Vector3(-17.0, 1.0, 0.5)],
	["landing_pad", Vector3(33.0, 9.0, 35.0), Vector3(17.5, 1.0, 19.2)],
	["gate_east", Vector3(48.0, 5.0, 15.0), Vector3(31.4, 1.5, 7.0)],
	["gate_north", Vector3(10.0, 5.0, -46.0), Vector3(2.0, 1.5, -28.4)],
	["gate_west", Vector3(-56.0, 5.0, 8.0), Vector3(-40.0, 1.5, 1.0)],
	["drone_camp", Vector3(-141.0, NAN, -2.0), Vector3(-160.2, NAN, -20.5)],
	["workers_block", Vector3(312.0, NAN, -136.0), Vector3(341.6, NAN, -169.9)],
	["breach_entrance", Vector3(268.0, NAN, 80.0), Vector3(249.2, NAN, 60.6)],
]
## height over the ground for a NAN camera / target
const CAM_UP := 10.0
const LOOK_UP := 1.5

var _scene: Node3D
var _cam: Camera3D
var _space: PhysicsDirectSpaceState3D
var _player: CharacterBody3D


func _initialize() -> void:
	if not TestEnv.start(self, "scifi_world_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/world/scifi_worlds", a[1] if a.size() > 1 else "after")


func _ground(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -80.0, z), 1)
	q.exclude = [_player.get_rid()]
	var hit := _space.intersect_ray(q)
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	_player = _scene.get_node("TestPlayer3D")
	_player.set_physics_process(false)
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	for ui in _scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in _scene.get_node("Enemies").get_children():
		n.queue_free()
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_scene.add_child(_cam)
	_space = _scene.get_world_3d().direct_space_state
	sun.set_hour(13.0)
	sun.refresh()
	for i in 30:
		await physics_frame
	for s: Array in SHOTS:
		var from: Vector3 = s[1]
		var at: Vector3 = s[2]
		if is_nan(at.y):
			at.y = _ground(at.x, at.z) + LOOK_UP
		if is_nan(from.y):
			from.y = maxf(_ground(from.x, from.z), at.y) + CAM_UP
		_player.global_position = from + Vector3(0, 40, 0)
		_player.velocity = Vector3.ZERO
		# (the streaming / sleeping systems follow the player: give the far sites a moment to wake)
		for i in 20:
			await physics_frame
		_cam.global_position = from
		_cam.look_at(at, Vector3.UP)
		_cam.current = true
		for i in 8:
			await process_frame
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := dir.path_join("%s_%s.png" % [tag, s[0]])
		root.get_texture().get_image().save_png(path)
		print("[scifi_shots] ", path.get_file())
	quit()
