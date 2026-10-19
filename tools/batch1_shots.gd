extends SceneTree
## Character batch 1 screenshots (windowed), in the outpost by day:
##   arms_<idle|hollis>_<side|front>   the player model (both frames side by side, Frame A on the right) standing in Idle,
##                                     side and front; "hollis" is Barkeep Hollis Crane's own setup (Idle_Neutral) for
##                                     comparison
##   move_<run|walk>                   both frames from the side mid-stride in the clip the player plays at that speed
##   sit_<kind>_<seat>                 the player sat on one seat of every kind (SEATS), from the side, close on the hips
## Run: godot --path . --resolution 1920x1080 -s res://tools/batch1_shots.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<shot>.png (default res://assets/renders/characters/batch1, tag "shot") and prints, per
## seat, how far the lowest point of the seated body is above the seat surface (cm: + floating, - sinking), and the
## seat's height in data/seats.json against the furniture's collision surface under it.

const SPOT := Vector3(52.0, 0.0, 9.0)
## one seat of every kind (data/seats.json): the galley stool, a Concourse bench, a free cantina booth seat, the pool ledge, a
## campfire crate, the Relay Station chair, the Workers' Block couch
const SEATS := [["stool", "Seat_004"], ["bench", "Seat_002"], ["booth", "Seat_021"], ["ledge", "Seat_025"],
	["crate", "Seat_026"], ["chair", "Seat_030"], ["couch", "Seat_031"]]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "batch1_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/characters/batch1", a[1] if a.size() > 1 else "shot")


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(13.0)
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in scene.get_node("Enemies").get_children():
		n.queue_free()
	var cam := Camera3D.new()
	cam.fov = 35.0
	scene.add_child(cam)
	cam.current = true
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(SPOT + Vector3.UP * 30, SPOT + Vector3.DOWN * 30, 1))
	var ground: Vector3 = hit.position if not hit.is_empty() else SPOT
	player.global_position = ground + Vector3(0, 0, -40)
	# ---- arms and movement: both frames as the game builds them
	for shot: Array in [["arms_idle_side", "Idle", 90.0, 1.1], ["arms_idle_front", "Idle", 0.0, 1.1],
			["move_run", "Run", 90.0, 1.0], ["move_walk", "Walk", 90.0, 1.0]]:
		await _pair(scene, cam, sun, ground, dir.path_join("%s_%s.png" % [tag, shot[0]]), String(shot[1]), float(shot[2]), float(shot[3]))
	# ---- Hollis, as the roster has him (his own idle clip and look)
	var spawner: NpcSpawner = scene.get_node("Npcs")
	var hollis: Npc3D = spawner.spawned.get("NPC_Bartender")
	if hollis:
		for view: Array in [["side", 90.0], ["front", 0.0]]:
			# his facing from his own posed shoulders (as NpcPoseModifier: left x up)
			var hsk := hollis.find_child("GeneralSkeleton", true, false) as Skeleton3D
			var bp := func(b: String) -> Vector3: return hsk.global_transform * hsk.get_bone_global_pose(hsk.find_bone(b)).origin
			var lv: Vector3 = (bp.call("LeftUpperArm") as Vector3) - (bp.call("RightUpperArm") as Vector3)
			var side := Vector3(lv.x, 0, lv.z).normalized()
			var f := side.cross(Vector3.UP).normalized()
			var aim := hollis.global_position + Vector3.UP * 1.2           # (the arms above the bar counter)
			var d: Vector3 = (f if view[1] == 0.0 else side)
			cam.global_position = aim + d * 1.6 + Vector3.UP * 0.35
			cam.look_at(aim)
			await _snap(sun, dir.path_join("%s_arms_hollis_%s.png" % [tag, view[0]]))
	# ---- sitting on every kind of seat: the player
	for s: Array in SEATS:
		var seat := scene.find_child(String(s[1]), true, false) as Sittable
		if seat == null:
			print("[batch1] no seat ", s[1])
			continue
		player.global_position = seat.stand_pos + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		for i in 120:
			await physics_frame
			if player.is_on_floor():
				break
		if not player.call("sit_on", seat) or player.get("seat") != seat:
			player.call("_sit_now", seat)                    # (sat straight down, as on arriving at it)
		for i in 90:
			await physics_frame
		# from the side: whichever side has more room (a booth or couch stands against a wall; a booth's table and back
		# hem it in: then from higher up), pulled in short of anything in the way
		var aim := seat.global_position + Vector3.UP * 0.25
		var best := Vector3.ZERO
		var room := -1.0
		var sx := seat.global_basis.x
		var fz := -seat.global_basis.z
		for off: Vector3 in [sx * 2.4 + Vector3.UP * 0.35, -sx * 2.4 + Vector3.UP * 0.35, sx * 1.6 + Vector3.UP * 1.3,
				-sx * 1.6 + Vector3.UP * 1.3, (sx + fz) * 1.3 + Vector3.UP * 1.0, (fz - sx) * 1.3 + Vector3.UP * 1.0]:
			var want := aim + off
			var q := PhysicsRayQueryParameters3D.create(aim, want, 1)
			q.exclude = [(player as CollisionObject3D).get_rid()]
			var h := space.intersect_ray(q)
			var got: Vector3 = want if h.is_empty() else aim.lerp(h.position, 0.9)
			if aim.distance_to(got) > room:
				room = aim.distance_to(got)
				best = got
		cam.global_position = best
		cam.look_at(aim)
		var gap: float = await _lowest_above(player, seat)
		await _snap(sun, dir.path_join("%s_sit_%s_%s.png" % [tag, s[0], s[1]]))
		print("[batch1] sit %-6s %s: seat y %.3f, the body's lowest point over the seat %+.1f cm" % [s[0], s[1], seat.global_position.y, gap * 100.0])
		player.call("stand_up")
		for i in 20:
			await physics_frame
	QuestLog.instance().reset()
	quit()


## Both frames side by side (Frame A on the right), playing `clip` at its 30% mark, turned `turn` degrees from facing the
## camera (90: its left side to the camera).
func _pair(scene: Node3D, cam: Camera3D, sun: DayNightCycle, ground: Vector3, path: String, clip: String, turn: float, aim_h: float) -> void:
	var pivots := []
	for i in 2:
		var pivot := Node3D.new()
		scene.add_child(pivot)
		var m := CharacterBuilder.build(CharacterAppearance.default_for(["masculine", "feminine"][i]))
		pivot.add_child(m)
		pivot.global_position = ground + Vector3((0.5 - i) * 1.1, 0, 0)
		pivot.rotation.y = PI + deg_to_rad(-turn)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(StringName(clip))
		ap.seek(ap.current_animation_length * 0.3, true)
		ap.pause()
		pivots.append(pivot)
	var aim := ground + Vector3.UP * aim_h
	cam.global_position = aim + Vector3(0, 0.2, 4.2)
	cam.look_at(aim)
	await _snap(sun, path)
	for p in pivots:
		p.queue_free()
	await process_frame


func _snap(sun: DayNightCycle, path: String) -> void:
	for i in 12:
		await process_frame
	sun.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[batch1] ", path)


## The lowest point of the player's skinned body (CPU-skinned, its legs part) within 15 cm of the seat's point,
## measured from the seat surface straight below it (a ray down onto the furniture).
func _lowest_above(player: Node3D, seat: Sittable) -> float:
	var sk := player.find_child("GeneralSkeleton", true, false) as Skeleton3D
	if sk == null:
		return INF
	# the bones as the modifiers leave them (the sitting pose): only while the skeleton updates
	var posed := {}
	var sample := func() -> void:
		for b in sk.get_bone_count():
			posed[b] = sk.global_transform * sk.get_bone_global_pose(b)
	sk.skeleton_updated.connect(sample)
	for i in 3:
		await process_frame
	sk.skeleton_updated.disconnect(sample)
	var lowest := INF
	var at := Vector3.ZERO
	for mi: MeshInstance3D in sk.get_children().filter(func(c: Node) -> bool: return c is MeshInstance3D and String(c.get_meta(&"part_id", "")).ends_with("_legs")):
		var skin := mi.skin
		var binds: Array[Transform3D] = []
		for bi in skin.get_bind_count():
			var bone := skin.get_bind_bone(bi)
			if bone < 0:
				bone = sk.find_bone(skin.get_bind_name(bi))
			binds.append((posed.get(bone, sk.global_transform * sk.get_bone_global_pose(bone)) as Transform3D) * skin.get_bind_pose(bi))
		var m := mi.mesh as ArrayMesh
		for si in m.get_surface_count():
			var a := m.surface_get_arrays(si)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(v.size(), 1)
			for k in v.size():
				var p := Vector3.ZERO
				for j in per:
					var w := weights[k * per + j]
					if w > 0.0:
						p += (binds[bones[k * per + j]] * v[k]) * w
				var flat := Vector2(p.x - seat.global_position.x, p.z - seat.global_position.z)
				if flat.length() < 0.15 and p.y < lowest:
					lowest = p.y
					at = p
	if lowest == INF:
		return INF
	# the furniture's own surface at the seat point: a ray down from above it (the sitter's body left out)
	var space := seat.get_world_3d().direct_space_state
	var top := seat.global_position + Vector3.UP * 0.5
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 1.2, 1)
	q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	var surface: float = (hit.position as Vector3).y if not hit.is_empty() else NAN
	var hip: Vector3 = (posed[sk.find_bone("LeftUpperLeg")] as Transform3D).origin
	var knee: Vector3 = (posed[sk.find_bone("LeftLowerLeg")] as Transform3D).origin
	var thigh_deg := rad_to_deg((knee - hip).angle_to(Vector3.DOWN))
	print("[batch1]   %s: seats.json y %.3f, collision surface %.3f, body lowest %.3f, thigh %.0f deg from down, hip joint %.3f"
			% [seat.name, seat.global_position.y, surface, lowest, thigh_deg, hip.y])
	return lowest - seat.global_position.y
