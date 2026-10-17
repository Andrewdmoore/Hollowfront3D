extends SceneTree
## The Last Light checks for outpost_test.tscn: the bartender spawns inside the round bar (between the core unit and the
## counter, walled in by the counter's collision all round) and the two patrons sit in their booths (hips on the seat,
## thighs level, shins down, still facing their table when the player walks up).
## Run (windowed, for screenshots): godot --path . --resolution 1920x1080 -s res://tools/verify_cantina.gd [-- <shot_dir>]

const PATRONS := {"NPC_Patron_01": "LastLight_Booth_01_Table", "NPC_Patron_02": "LastLight_Booth_02_Table"}

var _shot_dir := ""
var _ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_cantina"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var spawner: NpcSpawner = scene.get_node("Npcs")
	var outpost := scene.get_node("Outpost")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var space := scene.get_world_3d().direct_space_state

	# ---- bartender inside the ring
	var barkeep: Npc3D = spawner.spawned.get("NPC_Bartender")
	_check(barkeep != null, "NPC_Bartender spawned")
	if barkeep:
		var core := outpost.find_child("LastLight_Bar_CoreUnit", true, false) as MeshInstance3D
		var top := outpost.find_child("LastLight_Bar_Counter_Top", true, false) as MeshInstance3D
		var centre := _flat((core.global_transform * core.get_aabb()).get_center())
		var core_r := core.get_aabb().size.x * 0.5
		var counter_r := top.get_aabb().size.x * 0.5
		var d := _flat(barkeep.global_position).distance_to(centre)
		# every direction from the bartender (at knee height) hits the counter / core within the ring
		var walled := 0
		var exclude := [barkeep.get_node("Body").get_rid()]
		for k in 16:
			var a := k * TAU / 16.0
			var from := barkeep.global_position + Vector3.UP * 0.6
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(cos(a), 0, sin(a)) * counter_r * 2.0)
			q.exclude = exclude
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and _flat(hit.position).distance_to(centre) < counter_r + 0.05:
				walled += 1
		print("[cantina] bartender %.2f m from the bar centre (core r %.2f, counter r %.2f), floor y %.2f, walled in %d/16"
				% [d, core_r, counter_r, barkeep.global_position.y, walled])
		_check(d > core_r + 0.25 and d < counter_r - 0.5 and walled == 16 and absf(barkeep.global_position.y - 0.1) < 0.05,
				"bartender inside the round bar")

	# ---- patrons seated in their booths
	for id in PATRONS:
		var npc: Npc3D = spawner.spawned.get(id)
		_check(npc != null and npc.pose == "sit", id + " spawned seated")
		if npc == null:
			continue
		var table := outpost.find_child(PATRONS[id], true, false) as MeshInstance3D
		var tc := (table.global_transform * table.get_aabb()).get_center()
		var sk := npc.get_node("Visual/Model").get_node("%GeneralSkeleton") as Skeleton3D
		# modifier results only exist while the skeleton updates (the pose is restored afterwards): sample them there
		var got := {}
		var sample := func() -> void:
			for n in ["Hips", "LeftLowerLeg", "LeftFoot"]:
				got[n] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		sk.skeleton_updated.connect(sample)
		for i in 3:
			await process_frame
		sk.skeleton_updated.disconnect(sample)
		var hips: Vector3 = got.get("Hips", Vector3.ZERO)
		var knee: Vector3 = got.get("LeftLowerLeg", Vector3.ZERO)
		var foot: Vector3 = got.get("LeftFoot", Vector3.ZERO)
		var to_table := _flat(tc) - _flat(npc.global_position)
		var facing := _flat(-npc.global_basis.z).normalized()
		var face_err := rad_to_deg(facing.angle_to(to_table.normalized()))
		print("[cantina] %s %.2f m from its table, facing err %.0f deg | seat y %.2f hips %.2f knee %.2f foot %.2f"
				% [id, to_table.length(), face_err, npc.global_position.y, hips.y, knee.y, foot.y])
		_check(to_table.length() < 1.1 and face_err < 15.0, id + " in its booth, facing the table")
		_check(hips.y - npc.global_position.y < 0.25 and absf(knee.y - hips.y) < 0.15 and foot.y < hips.y - 0.3 and foot.y > 0.05,
				id + " sitting (hips on the seat, thighs level, shins down)")
		# walk up: a seated patron greets but doesn't swivel round
		player.global_position = npc.global_position + Vector3(to_table.normalized().x, 0, to_table.normalized().y) * 1.6 \
				+ Vector3(0, -npc.global_position.y + 0.15, 0)
		player.velocity = Vector3.ZERO
		for i in 40:
			await physics_frame
		var vis := npc.get_node("Visual") as Node3D
		print("[cantina] %s on approach: waved=%s visual yaw %.1f deg" % [id, npc.has_waved(), rad_to_deg(vis.rotation.y)])
		_check(npc.has_waved() and absf(vis.rotation.y) < 0.05, id + " greets without turning")

	if _shot_dir != "":
		for s in [["cantina_bartender", barkeep, Vector3(0, 1.0, 0), 2.6], ["cantina_patron", spawner.spawned.get("NPC_Patron_01"), Vector3(0, 0.6, 0), 2.2]]:
			var n: Node3D = s[1]
			var cam := Camera3D.new()
			cam.fov = 60.0
			scene.add_child(cam)
			var back := -n.global_basis.z
			cam.global_position = n.global_position + back * float(s[3]) + Vector3.UP * 1.5
			cam.look_at(n.global_position + s[2])
			cam.current = true
			player.global_position = n.global_position + back * (float(s[3]) + 1.5)
			for i in 30:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := String(_shot_dir).path_join(String(s[0]) + ".png")
			root.get_texture().get_image().save_png(path)
			print("[shot] ", path)
			cam.queue_free()
	print("[cantina] all ok: ", _ok)
	quit()


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _check(cond: bool, what: String) -> void:
	_ok = _ok and cond
	if not cond:
		print("[cantina] FAIL ", what)
