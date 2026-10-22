extends SceneTree
## Smoke test for outpost_test.tscn: collision walk-through, day/night + lamps, screenshots.
## Run (windowed, for screenshots): godot --path . -s res://tools/verify_outpost_test.gd -- <screenshot_dir>

var _shot_dir := ""


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_outpost_test"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _b2g(x: float, y: float, z: float = 0.0) -> Vector3:
	return Vector3(x, z, -y)   # Blender (Z-up) -> Godot (Y-up)


## Recursively walks a resource's dependencies; returns the ones that can't be found.
func _missing_deps(path: String, seen: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	if seen.has(path):
		return missing
	seen[path] = true
	for dep in ResourceLoader.get_dependencies(path):
		var p: String = dep.get_slice("::", dep.get_slice_count("::") - 1)
		if p.begins_with("uid://"):
			var id := ResourceUID.text_to_id(p)
			p = ResourceUID.get_id_path(id) if ResourceUID.has_id(id) else ""
		if p == "" or not ResourceLoader.exists(p):
			missing.append(dep)
		else:
			missing.append_array(_missing_deps(p, seen))
	return missing


func _run() -> void:
	var seen := {}
	var missing := _missing_deps("res://scenes/test/outpost_test.tscn", seen)
	print("[deps] resources checked=%d missing=%d %s" % [seen.size(), missing.size(), missing])
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 10:
		await physics_frame
	var space := scene.get_world_3d().direct_space_state
	var outpost := scene.get_node("Outpost")

	# ---------------- collision walk test (Ashfall Station v2: the plaza and the buildings round it, tools/blender/station_v2.py;
	# Blender metres, the third value a height where the route climbs)
	var routes := {}
	routes["east gate -> plaza -> Concourse"] = [_b2g(33.5, -8), _b2g(28, -7), _b2g(12, -7), _b2g(6.5, -7), _b2g(6.5, 7), _b2g(-13, 7.2),
		_b2g(-13, 10), _b2g(-13, 13.5), _b2g(-13, 16.8)]
	routes["stair -> balcony -> Command Post"] = [_b2g(2.5, 25.0), _b2g(-1.15, 23.2), _b2g(-1.15, 22.4, 0.12), _b2g(-1.15, 13.4, 4.5),
		_b2g(-1.15, 11.0, 4.5), _b2g(-8.8, 10.7, 4.5), _b2g(-8.8, 12.6, 4.5), _b2g(-8.8, 15.0, 4.5)]
	routes["plaza -> Trade Deck counter"] = [_b2g(-10, -1.0), _b2g(-16.5, -1.0), _b2g(-22, -1.0), _b2g(-24.8, -1.6)]
	routes["plaza -> Drill Hall"] = [_b2g(0, -7.5), _b2g(0, -10.5), _b2g(-12, -11.5), _b2g(-15, -14.5), _b2g(-15, -17), _b2g(-15, -20)]
	routes["plaza -> training yard -> range"] = [_b2g(0, -8.5), _b2g(0, -14), _b2g(3, -15.6)]
	routes["west street -> Med Bay"] = [_b2g(-16, 8), _b2g(-33.5, 8), _b2g(-33.5, 11.5), _b2g(-33.5, 14), _b2g(-33.5, 16.3)]
	routes["lane -> Pip's pool"] = [_b2g(-26, 10), _b2g(-27.3, 11.5), _b2g(-27.3, 17.6), _b2g(-27.6, 19.0), _b2g(-29.4, 20.6), _b2g(-29.45, 21.4)]
	routes["north gate -> plaza"] = [_b2g(2, 31), _b2g(2, 26), _b2g(2.5, 15), _b2g(2, 8)]
	routes["west gate -> street"] = [_b2g(-44, 8), _b2g(-38, 8), _b2g(-20, 8)]
	var door := outpost.find_child("LastLight_Door_Frame", true, false) as MeshInstance3D
	var hall: Vector3 = (outpost.find_child("LastLight_Floor", true, false) as Node3D).global_position
	var dc := (door.global_transform * door.get_aabb()).get_center() * Vector3(1, 0, 1)
	var inward := ((hall - dc) * Vector3(1, 0, 1)).normalized()
	routes["plaza -> The Last Light"] = [_b2g(6, 4), dc - inward * 2.5, dc, dc + inward * 2.0]
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var capsule := (player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	print("[walk] player capsule radius=%.2f height=%.2f" % [capsule.radius, capsule.height])
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.exclude = [player.get_rid()]
	var all_ok := true
	for name in routes:
		var pts: Array = routes[name]
		var blocked := {}
		var no_floor := 0
		var samples := 0
		for i in range(pts.size() - 1):
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var steps := maxi(1, int(a.distance_to(b) / 0.25))
			for s in steps + 1:
				var p := a.lerp(b, float(s) / steps)
				samples += 1
				var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 1.0)
				ray.exclude = [player.get_rid()]
				var hit := space.intersect_ray(ray)
				if hit.is_empty():
					no_floor += 1
					continue
				var floor_y: float = hit.position.y
				q.transform = Transform3D(Basis(), Vector3(p.x, floor_y + 0.36 + capsule.height * 0.5, p.z))
				for r in space.intersect_shape(q, 8):
					blocked[_label(r.collider)] = blocked.get(_label(r.collider), 0) + 1
		var ok := blocked.is_empty() and no_floor == 0
		all_ok = all_ok and ok
		print("[walk] %-34s %s  samples=%d no_floor=%d blocked_by=%s" % [name, "CLEAR" if ok else "BLOCKED", samples, no_floor, blocked])
	print("[walk] all routes clear: ", all_ok)

	# ---------------- player animation: drive the controller with simulated input
	var tree: AnimationTree = player.get_node("Visual/AnimationTree")
	var playback: AnimationNodeStateMachinePlayback = tree.get("parameters/loco/playback")
	player.global_position = _b2g(28.5, -7) + Vector3.UP * 0.2    # the main road inside the east gate, clear westward to the plaza
	(player.get_node("CameraPivot") as Node3D).global_rotation.y = deg_to_rad(90.0)   # camera looks west; W walks west
	for i in 20:
		await physics_frame
	# (running is the default; the walk key held walks)
	var steps := [["idle", [], 1.0, "Idle"], ["walk", ["move_up", "walk"], 1.5, "Walk"], ["run", ["move_up"], 1.5, "Run"],
			["jump", ["move_up", "jump"], 1.6, "Run"], ["stop", [], 1.2, "Idle"], ["hop", ["jump"], 1.6, "Idle"]]
	var anim_ok := true
	for st in steps:
		for a in st[1]:
			if a == "jump":
				_space(true)
			else:
				Input.action_press(a)
		var visited := []
		var t := 0.0
		while t < st[2]:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			if t > 0.1:
				_space(false)     # a tap, not a hold
			var cur := String(playback.get_current_node())
			if visited.is_empty() or visited.back() != cur:
				visited.append(cur)
		for a in st[1]:
			if a != "jump":
				Input.action_release(a)
		var hv := Vector3(player.velocity.x, 0, player.velocity.z)
		var facing_err := 0.0
		if hv.length() > 0.5:
			facing_err = rad_to_deg((-(player.get_node("Visual") as Node3D).global_basis.z).signed_angle_to(hv, Vector3.UP))
		var ok: bool = absf(facing_err) < 10.0 and visited.back() == st[3] and (st[0] != "jump" or "Jump" in visited) and (st[0] != "hop" or ("Jump" in visited and "Land" in visited))
		anim_ok = anim_ok and ok
		print("[anim] %-6s states=%s speed=%.2f facing_err=%.0fdeg pos=%s -> %s" % [st[0], " > ".join(visited), hv.length(), facing_err, player.global_position.snappedf(0.01), "OK" if ok else "UNEXPECTED"])
	print("[anim] all ok: ", anim_ok)

	# ---------------- day/night + lamps
	var sun: DayNightCycle = scene.get_node("Sun")
	var emitted := []
	sun.time_of_day.connect(func(h: float, ph: StringName) -> void: emitted.append([snappedf(h, 0.01), ph]))
	var lamps := get_nodes_in_group(&"outpost_lamp_exterior")
	var interior := get_nodes_in_group(&"outpost_lamp_interior")
	print("[lamps] exterior=%d interior=%d" % [lamps.size(), interior.size()])
	sun.paused = true
	for h in [12.0, 18.5, 23.0, 6.0, 9.0]:
		sun.set_hour(h)
		await create_timer(2.0).timeout
		var on := 0
		for l in lamps:
			if l.visible and l.light_energy > 0.01:
				on += 1
		print("[cycle] hour=%5.1f phase=%-5s sun_energy=%.2f light_dir=%s lamps_on=%d/%d" % [h, sun.phase, sun.light_energy, -sun.global_basis.z.snappedf(0.01), on, lamps.size()])
	print("[cycle] signal emissions: ", emitted.size(), " last=", emitted.back() if emitted.size() else "none")

	# ---------------- screenshots
	if _shot_dir != "":
		var cam: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")
		var arm: SpringArm3D = player.get_node("CameraPivot/SpringArm3D")
		arm.rotation.x = deg_to_rad(-6.0)
		for shot in [[10.0, "day"], [18.3, "dusk"], [22.5, "night"]]:
			sun.set_hour(shot[0])
			await create_timer(2.2).timeout
			for i in 4:
				await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var path: String = _shot_dir.path_join("outpost_test_%s.png" % shot[1])
			img.save_png(path)
			print("[shot] ", path, " current_cam=", root.get_camera_3d().get_path() if root.get_camera_3d() else "none")
	quit()


func _space(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SPACE
	ev.keycode = KEY_SPACE
	ev.pressed = down
	Input.parse_input_event(ev)


func _label(o: Object) -> String:
	var n := o as Node
	if n == null:
		return str(o)
	var p := n.get_parent()
	return p.name if p else n.name
