extends SceneTree
## Where the profession trainers stand (outpost_test.tscn, afternoon light), for review: per trainer a wide shot from
## where you'd walk up (4.5 m in front of them, at eye height) and an overhead one 9 m up showing their surroundings.
##   godot --path . --resolution 1600x900 -s res://tools/trainer_shots.gd [-- <out_dir>]
## (default assets/packs/synty/v7_work/tiles/trainers, ignored). Also prints each one's nearest other NPC (F talks
## to the nearest: keep them more than 4 m apart).

const TestEnv := preload("res://tools/test_env.gd")
const TRAINERS := ["NPC_ScrapBoss", "NPC_Botanist", "NPC_Engineer", "NPC_Tamsin"]

var _scene: Node
var _player: CharacterBody3D
var _spawner: NpcSpawner
var _out := "res://assets/packs/synty/v7_work/tiles/trainers"


func _initialize() -> void:
	if not TestEnv.start(self, "trainer_shots"):
		return
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else _out
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_player = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	_spawner = _scene.get_node("Npcs")
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for id: String in TRAINERS:
		var n := _spawner.spawned.get(id) as Node3D
		if n == null:
			print("[trainers] FAIL %s not spawned" % id)
			continue
		var near := ""
		var near_d := INF
		for other: String in _spawner.spawned:
			var o := _spawner.spawned[other] as Node3D
			if other != id and o and o.global_position.distance_to(n.global_position) < near_d:
				near_d = o.global_position.distance_to(n.global_position)
				near = other
		print("[trainers] %s at %s, facing %s; nearest %s %.1f m" % [id, n.global_position, -n.global_basis.z, near, near_d])
		var space := (_scene as Node3D).get_world_3d().direct_space_state
		var free := []
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var q := PhysicsRayQueryParameters3D.create(n.global_position + Vector3.UP * 1.2, n.global_position + Vector3.UP * 1.2 + d * 15.0)
			q.exclude = [_player.get_rid()]
			var hit := space.intersect_ray(q)
			free.append("%s %.1f" % [d, (hit.position as Vector3).distance_to(n.global_position + Vector3.UP * 1.2) if not hit.is_empty() else 15.0])
		print("[trainers]   open space at chest height: %s" % ", ".join(free))
		var fr := -n.global_basis.z
		_player.global_position = n.global_position + fr * 12.0 + Vector3.UP * 0.2
		for i in 10:
			await physics_frame
		await _shot(id.trim_prefix("NPC_") + "_front", n.global_position + fr * 4.5 + fr.cross(Vector3.UP) * 1.2 + Vector3.UP * 1.7,
			n.global_position + Vector3.UP * 1.1, 60.0)
		await _shot(id.trim_prefix("NPC_") + "_above", n.global_position + fr * 4.0 + Vector3.UP * 9.0, n.global_position, 70.0)
	quit()


func _shot(name: String, from: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.05
	cam.far = 2000.0
	_scene.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	for i in 40:
		await process_frame
	for i in 2:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	print("[trainers] ", name)
	cam.queue_free()
