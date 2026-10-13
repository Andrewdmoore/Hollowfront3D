extends SceneTree
## The Underdeep cave (Perimeter's Edge) in outpost_test.tscn: the player capsule fits all the way from the plain down
## the descent, through the mine tunnel and across the cavern to the sealed tunnel (floor under every sample, nothing
## in the way, at least 4 m of headroom underground), the markers are there, the sky light fades underground and the
## work lamps stutter.
## Run (windowed, for screenshots): godot --path . --resolution 1920x1080 -s res://tools/verify_cave.gd [-- <shot_dir>]

# Godot coordinates (Blender x, z, -y): plain by the claw tracks -> descent -> mouth -> tunnel -> cavern -> the seal
const ROUTE := [Vector3(258.0, 0, 6.0), Vector3(262.0, 0, 7.0), Vector3(266.0, 0, 16.0), Vector3(269.0, 0, 28.0),
	Vector3(270.2, 0, 39.0), Vector3(270.4, 0, 41.5), Vector3(268.9, 0, 47.5), Vector3(264.4, 0, 54.2),
	Vector3(258.0, 0, 59.3), Vector3(252.2, 0, 63.2), Vector3(242.0, 0, 70.0), Vector3(227.0, 0, 79.4)]

var _shot_dir := ""
var _ok := true


func _initialize() -> void:
	QuestLog.save_path = "user://verify_cave_save.json"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var zone := scene.get_node("Zone")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	var atmo: Atmosphere = scene.get_node("Atmosphere")
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var space := scene.get_world_3d().direct_space_state
	sun.paused = true
	sun.set_hour(12.0)

	# ---- markers
	var spawns := zone.find_children("BroodSpawn_*", "Node3D", true, false)
	var cavern := zone.find_child("POI_Cavern", true, false) as Node3D
	var gate := zone.find_child("POI_UnderdeepEntrance", true, false) as Node3D
	print("[cave] markers: POI_Cavern=%s POI_UnderdeepEntrance=%s BroodSpawn x%d" % [cavern != null, gate != null, spawns.size()])
	_check(cavern != null and gate != null and spawns.size() >= 6 and spawns.size() <= 8, "cave markers")

	# ---- capsule walk along the route (Godot collision: terrain + cave trimeshes + props)
	var capsule := (player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.exclude = [player.get_rid()]
	var floor_y := 1.5
	var samples := 0
	var no_floor := 0
	var blocked := {}
	var low := 99.0
	var worst_step := 0.0
	var worst_at := Vector3.ZERO
	var worst_who := ""
	for i in range(ROUTE.size() - 1):
		var a: Vector3 = ROUTE[i]
		var b: Vector3 = ROUTE[i + 1]
		var steps := maxi(1, int(a.distance_to(b) / 0.25))
		for s in steps + 1:
			var p := a.lerp(b, float(s) / steps)
			samples += 1
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, floor_y + 2.0, p.z), Vector3(p.x, floor_y - 3.0, p.z))
			ray.exclude = [player.get_rid()]
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				no_floor += 1
				continue
			if absf(hit.position.y - floor_y) > worst_step:
				worst_step = absf(hit.position.y - floor_y)
				worst_at = p
				worst_who = String((hit.collider as Node).get_parent().name) if hit.collider else "?"
			floor_y = hit.position.y
			q.transform = Transform3D(Basis(), Vector3(p.x, floor_y + 0.36 + capsule.height * 0.5, p.z))
			for r in space.intersect_shape(q, 8):
				var n := String((r.collider as Node).get_parent().name) if r.collider else "?"
				blocked[n] = blocked.get(n, 0) + 1
			var up := PhysicsRayQueryParameters3D.create(Vector3(p.x, floor_y + 0.1, p.z), Vector3(p.x, floor_y + 30.0, p.z))
			up.exclude = [player.get_rid()]
			var roof := space.intersect_ray(up)
			if not roof.is_empty():
				low = minf(low, roof.position.y - floor_y)
	print("[cave] walk: samples=%d no_floor=%d max step %.2f m per 0.25 m (at %s on %s), min headroom %.2f m, blocked_by=%s"
			% [samples, no_floor, worst_step, worst_at, worst_who, low, blocked])
	_check(no_floor == 0 and blocked.is_empty() and low >= 4.0 and worst_step < 0.3, "the route from the plain to the seal is walkable")

	# ---- underground: sky light fades, no ash; the work lamps stutter
	player.global_position = cavern.global_position + Vector3(2.0, 0.1, 2.0)
	player.velocity = Vector3.ZERO
	for i in 150:
		await physics_frame
	var amb_in := env.ambient_light_energy
	var lamp := zone.find_child("Light_CaveInterior_WorkLamp_01", true, false) as Light3D
	var lo := INF
	var hi := -INF
	for i in 120:
		await process_frame
		lo = minf(lo, lamp.light_energy)
		hi = maxf(hi, lamp.light_energy)
	var ash_in := atmo.ash.amount_ratio
	player.global_position = Vector3(258.0, 2.0, 6.0)
	player.velocity = Vector3.ZERO
	for i in 150:
		await physics_frame
	var amb_out := env.ambient_light_energy
	print("[cave] ambient light out %.2f -> in the cavern %.2f | ash in the cavern %.2f | work lamp energy %.2f .. %.2f"
			% [amb_out, amb_in, ash_in, lo, hi])
	_check(amb_in < amb_out * 0.2 and ash_in == 0.0, "dark underground, no ash")
	_check(hi - lo > 0.1, "work lamps stutter")

	if _shot_dir != "":
		# cave mouth by day, cavern at noon (it's dark down there anyway)
		for s in [["cave_mouth_game", Vector3(269.4, 0.0, 30.0), Vector3(270.4, -5.2, 41.0), 12.0],
				["cavern_game", cavern.global_position + Vector3(8.0, 0.0, -6.0), cavern.global_position + Vector3(-8.0, 2.0, 6.0), 12.0]]:
			var at: Vector3 = s[1]
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.DOWN * 12.0)
			ray.exclude = [player.get_rid()]
			var hit := space.intersect_ray(ray)
			if s[0] == "cavern_game":
				hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0))
			var fy: float = hit.position.y if not hit.is_empty() else at.y
			player.global_position = Vector3(at.x, fy + 0.1, at.z) - (s[2] as Vector3 - at).normalized() * 1.5 * Vector3(1, 0, 1)
			var cam := Camera3D.new()
			cam.fov = 70.0
			scene.add_child(cam)
			cam.global_position = Vector3(at.x, fy + 1.8, at.z)
			cam.look_at(s[2])
			cam.current = true
			for i in 200:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := String(_shot_dir).path_join(String(s[0]) + ".png")
			root.get_texture().get_image().save_png(path)
			print("[shot] ", path)
			cam.queue_free()
	print("[cave] all ok: ", _ok)
	quit()


func _check(cond: bool, what: String) -> void:
	_ok = _ok and cond
	if not cond:
		print("[cave] FAIL ", what)
