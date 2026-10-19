extends SceneTree
## In-game character shots for the v3 body pass (windowed): both frames side by side (Frame A on the right) in the Last
## Light cantina under the game's own lights, Idle at a fixed moment:
##   bare_front / bare_side / bare_3q       the default looks (base layer only)
##   geared_front / geared_side / geared_3q  the same, wearing the whole ragged line (field-tested)
##   bare_seated / geared_seated             both sitting in a free booth (booth 03, on the bench, facing the table)
## The characters come from CharacterBuilder exactly as the game builds them (so a "before" run shows the old body and
## pose, an "after" run the new); the sitting pose is the patrons' SitPoseModifier, anchored on the bench.
## Run: godot --path . --resolution 1920x1080 -s res://tools/character_v3_shots.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<shot>.png (tag: "before" / "after").

const RAGGED := ["scrap_plate_vest", "taped_leg_guards", "scrap_sole_boots", "taped_scrap_gloves", "scrap_pauldrons", "dented_scrap_helmet"]
const BOOTH := "LastLight_Booth_03_Table"
## [name, geared, view (the way the characters turn from facing the camera), distance (m), fov]
const STANDING := [["front", 0.0, 3.0, 45.0], ["side", 90.0, 3.0, 45.0], ["3q", 40.0, 3.0, 45.0]]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "character_v3_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/characters/v3", a[1] if a.size() > 1 else "shot")


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: Node3D = scene.get_node("TestPlayer3D")
	player.visible = false
	player.global_position += Vector3(0, 0, 40)
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(20.5)                       # evening: the cantina's own lamps
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	var space := scene.get_world_3d().direct_space_state
	var floor_mi := scene.find_child("LastLight_Floor", true, false) as MeshInstance3D
	var centre := (floor_mi.global_transform * floor_mi.get_aabb()).get_center() if floor_mi else Vector3.ZERO
	var found := _open_spot(space, centre)
	var spot: Vector3 = found[0]
	var view_dir: Vector3 = found[1]
	print("[v3] cantina centre %s, standing spot %s, camera towards %s" % [centre, spot, view_dir])
	var cam := Camera3D.new()
	cam.far = 200.0
	scene.add_child(cam)
	cam.current = true
	var fill := OmniLight3D.new()            # a soft fill by the camera: the cantina is dim, the shots must read
	fill.light_energy = 0.6
	fill.omni_range = 6.0
	fill.shadow_enabled = false
	scene.add_child(fill)

	for geared in [false, true]:
		var label := "geared" if geared else "bare"
		for s: Array in STANDING:
			var to_cam := view_dir
			var right := Vector3.UP.cross(to_cam).normalized()
			var models := []
			for i in 2:
				var m := _character(scene, ["masculine", "feminine"][i], geared)
				var off := (0.5 - float(i)) * 0.9
				m.global_position = spot + right * off
				m.look_at(m.global_position + to_cam.rotated(Vector3.UP, deg_to_rad(float(s[1]))), Vector3.UP)    # its front (-Z) at the camera
				models.append(m)
			var aim := spot + Vector3.UP * 0.95
			cam.fov = float(s[3])
			cam.global_position = _clear(space, aim, aim + to_cam * float(s[2]) + Vector3.UP * 0.25)
			cam.look_at(aim)
			fill.global_position = cam.global_position + Vector3.UP * 0.5
			await _shot(dir.path_join("%s_%s_%s.png" % [tag, label, s[0]]), sun)
			for m in models:
				m.queue_free()
			await process_frame
		# seated: both on booth 03's bench, facing the table
		var table := scene.find_child(BOOTH, true, false) as MeshInstance3D
		var tb := table.global_transform * table.get_aabb()
		var tc := tb.get_center()
		var n := ((tc - centre) * Vector3(1, 0, 1)).normalized()
		var models := []
		var mid := Vector3.ZERO
		for i in 2:
			var d := n.rotated(Vector3.UP, deg_to_rad([0.0, 55.0][i]))
			var p := tc + d * 0.76
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 2.0, 1))
			var seat_y: float = (hit.position.y if not hit.is_empty() else tb.position.y + 0.4) + 0.08
			var anchor := Node3D.new()
			scene.add_child(anchor)
			anchor.global_position = Vector3(p.x, seat_y, p.z)
			anchor.look_at(Vector3(tc.x, seat_y, tc.z), Vector3.UP)
			var m := _character(scene, ["masculine", "feminine"][i], geared)
			m.global_position = Vector3(p.x, seat_y - 0.45, p.z)
			m.global_basis = anchor.global_basis
			var sit := SitPoseModifier.new()
			sit.anchor = anchor
			(m.get_node("Model/%GeneralSkeleton") as Skeleton3D).add_child(sit)
			models.append(m)
			models.append(anchor)
			mid += anchor.global_position * 0.5
		var side := Vector3.UP.cross(n).normalized()
		var aim := mid + Vector3.UP * 0.35
		cam.fov = 50.0
		cam.global_position = _clear(space, aim, tc - n * 1.6 + side * 1.1 + Vector3.UP * 1.05)
		cam.look_at(aim)
		fill.global_position = cam.global_position + Vector3.UP * 0.4
		await _shot(dir.path_join("%s_%s_seated.png" % [tag, label]), sun)
		for m in models:
			m.queue_free()
		await process_frame
	QuestLog.instance().reset()
	quit()


## A character as the game builds it, playing Idle at a fixed moment (bare: the default look; geared: + the ragged line),
## under a pivot whose -Z it faces (CharacterBuilder's model carries its own turn and scale).
func _character(scene: Node, body: String, geared: bool) -> Node3D:
	var pivot := Node3D.new()
	scene.add_child(pivot)
	var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
	m.name = "Model"
	pivot.add_child(m)
	if geared:
		var worn := {}
		for id in RAGGED:
			var it := Item.new()
			it.gear_id = id
			it.slot_type = String(GearCatalog.item(id).get("slot", ""))
			it.rarity = Item.Rarity.FIELD_TESTED
			worn[it.slot_type] = it
		CharacterGear.apply(m, worn)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = ap.get_path_to(m)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.play(&"Idle")
	ap.seek(0.6, true)
	ap.pause()
	return pivot


## The open floor nearest the cantina's centre, 1.1 m clear all round from the floor to head height, with a direction
## the camera can stand 3.2 m off in, seeing the whole body (clear at knee and chest height): [spot, direction].
func _open_spot(space: PhysicsDirectSpaceState3D, centre: Vector3) -> Array:
	var shape := CylinderShape3D.new()
	shape.radius = 1.1
	shape.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	var best := [centre, Vector3(0, 0, 1)]
	var best_d := INF
	for gx in range(-20, 21):
		for gz in range(-20, 21):
			var p := centre + Vector3(gx * 0.25, 0, gz * 0.25)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 3.0, 1))
			if hit.is_empty() or absf(hit.position.y - centre.y) > 0.4:
				continue
			q.transform = Transform3D(Basis(), hit.position + Vector3.UP * 1.0)
			if not space.intersect_shape(q, 1).is_empty() or p.distance_to(centre) >= best_d:
				continue
			for k in 16:
				var d := Vector3(0, 0, 1).rotated(Vector3.UP, TAU * k / 16.0)
				var clear := true
				for h in [0.3, 1.2]:
					var o: Vector3 = hit.position + Vector3.UP * h
					clear = clear and space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 3.4, 1)).is_empty()
				if clear:
					best_d = p.distance_to(centre)
					best = [hit.position, d]
					break
	return best


## `want`, pulled in towards `aim` if a wall is in the way.
func _clear(space: PhysicsDirectSpaceState3D, aim: Vector3, want: Vector3) -> Vector3:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(aim, want, 1))
	return want if hit.is_empty() else aim + (hit.position - aim) * 0.9


func _shot(path: String, sun: DayNightCycle) -> void:
	for i in 30:
		await process_frame
	sun.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[v3] ", path)
