extends SceneTree
## v3 body proportions, upright posture and sitting (headless): godot --headless --path . -s res://tools/verify_sitting.gd
## Runs in the test sandbox (tools/test_env.gd). Covers:
##   proportions  every CharacterBuilder model: the shoulder and arm joints drawn in (CharacterBuilder.SHOULDER_IN) and
##                the head scaled (HEAD_SCALE) on top of the body scene's skeleton, holding while Idle plays
##   posture      a Posture modifier after RelaxedHands; in Idle it lifts the chin, draws the shoulders back and
##                straightens the upper spine (measured on bone attachments, posture on vs off); the player's strength
##                is full when idle, eased down in combat, in an emote and while seated; a Cinder Rat's drops in a fight
##   seats        data/seats.json (stools, booths, benches, crates) -> a Sittable each; every seat stands on solid
##                furniture at its height, has room in front for the legs, and a clear floor spot to stand on
##   sitting      F on a seat sits the player down on it (hips on the seat, facing its way); one sitter per seat; moving
##                and jumping stand up (back on the stand spot, seat free); a far seat is walked to; a right-click on a
##                seat sits there; /sit takes a free seat close by, else the floor; the seated patrons hold their seats

const GATE := Vector3(33.5, 0.05, 8.0)

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_sitting"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	for i in 40:
		await physics_frame
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for n in _scene.get_node("Enemies").get_children():
		n.process_mode = Node.PROCESS_MODE_DISABLED

	print("[sit] ---- v3 proportions")
	for body in ["masculine", "feminine"]:
		var raw := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		var rs := raw.get_node("%GeneralSkeleton") as Skeleton3D
		var m := _model(body)
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		for i in 5:
			await process_frame
		var width := func(s: Skeleton3D) -> float:
			return s.get_bone_global_rest(s.find_bone("LeftUpperArm")).origin.distance_to(s.get_bone_global_rest(s.find_bone("RightUpperArm")).origin)
		var want: Array = CharacterBuilder.SHOULDER_IN[body]
		var drawn: float = width.call(rs) - width.call(sk)
		var ua := sk.find_bone("LeftUpperArm")
		var holds := sk.get_bone_pose_position(ua).is_equal_approx(sk.get_bone_rest(ua).origin)      # (Idle keys no arm positions)
		var head_scale := sk.get_bone_pose_scale(sk.find_bone("Head"))
		if CharacterParts.synty_rig():
			# (the Synty bodies -- v6, v7 -- are made in their own proportions: the skeleton says so, v3_proportions, and
			# the builder leaves the shoulders and the head as made)
			_check(rs.has_meta(&"v3_proportions") and absf(drawn) < 0.001 and holds and head_scale.is_equal_approx(Vector3.ONE),
				"%s (Synty bodies): proportions as made -- shoulder joints %.1f cm apart from the body scene's, head x%.2f, holding in Idle %s" % [
				body, drawn * 100.0, head_scale.x, holds])
		else:
			_check(absf(drawn - 2.0 * (float(want[0]) + float(want[1]))) < 0.004 and holds and head_scale.is_equal_approx(Vector3.ONE * CharacterBuilder.HEAD_SCALE),
				"%s: shoulder joints %.1f cm closer together (rest), head x%.2f, both holding in Idle %s" % [body, drawn * 100.0, head_scale.x, holds])
		raw.free()

		print("[sit] ---- posture (%s)" % body)
		var mods := sk.get_children().filter(func(c: Node) -> bool: return c is SkeletonModifier3D).map(func(c: Node) -> String: return c.name)
		_check(mods.find("Posture") > mods.find("RelaxedHands") and mods.find("RelaxedHands") >= 0, "Posture runs after RelaxedHands (%s)" % [mods])
		var probe := {}
		for b in ["Head", "LeftUpperArm", "UpperChest"]:
			var att := BoneAttachment3D.new()
			att.bone_name = b
			sk.add_child(att)
			probe[b] = att
		var posture := PostureModifier.of(m)
		var measure := func() -> Dictionary:
			for i in 4:
				await process_frame
			var to_m := (m.global_transform).affine_inverse()
			var head: Transform3D = to_m * (probe.Head as Node3D).global_transform
			var arm: Vector3 = to_m * (probe.LeftUpperArm as Node3D).global_position
			var chest: Transform3D = to_m * (probe.UpperChest as Node3D).global_transform
			return {"chin": head.basis.z.normalized().y, "arm_z": arm.z, "chest_up": chest.basis.y.normalized().z}
		posture.influence = 0.0
		posture.target = 0.0
		var off: Dictionary = await measure.call()
		posture.influence = 1.0
		posture.target = 1.0
		var on: Dictionary = await measure.call()
		# (model space: the model faces +Z in its own frame -- the builder turned it to face -Z in its parent's)
		if CharacterParts.synty_rig():
			# (the Posture correction is v4's: the Synty bodies' own clips stand upright, so it stays off -- no change)
			_check(on.chin == off.chin and on.arm_z == off.arm_z and on.chest_up == off.chest_up,
				"Synty bodies: Posture leaves their own upright Idle alone (chin %.3f, shoulders %.3f m, upper spine %.3f)" % [on.chin, on.arm_z, on.chest_up])
		else:
			_check(on.chin > off.chin + 0.03 and on.arm_z < off.arm_z - 0.003 and on.chest_up < off.chest_up - 0.01,
				"upright in Idle: chin up (%.3f -> %.3f), shoulders back (%.3f -> %.3f m), upper spine straighter (%.3f -> %.3f)" % [
				off.chin, on.chin, off.arm_z, on.arm_z, off.chest_up, on.chest_up])
		m.queue_free()

	print("[sit] ---- seats")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/seats.json"))
	var kinds := {}
	for sd: Dictionary in data.seats:
		kinds[sd.kind] = int(kinds.get(sd.kind, 0)) + 1
	var seats := get_nodes_in_group(&"sittable")
	_check(seats.size() == data.seats.size() and data.seats.size() >= 25 and kinds.has("stool") and kinds.has("booth") \
		and kinds.has("bench") and kinds.has("crate"), "%d seats from the furniture, a Sittable each (%s)" % [seats.size(), kinds])
	var space := _scene.get_world_3d().direct_space_state
	var bad: Array[String] = []
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	q.exclude = [_player.get_rid()]
	for s: Sittable in seats:
		var p := s.global_position
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.25, p + Vector3.DOWN * 0.4, 1, [_player.get_rid()]))
		if under.is_empty() or absf(under.position.y - p.y) > (0.12 if s.kind != "booth" else 0.14):
			bad.append("%s (%s) nothing under it" % [s.name, s.kind])
		var fwd := -s.global_basis.z
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.05 + fwd * 0.05, p + Vector3.UP * 0.05 + fwd * 0.32, 1, [_player.get_rid()])).is_empty():
			bad.append("%s (%s) no room for the legs" % [s.name, s.kind])
		var st := s.stand_point()
		q.transform = Transform3D(Basis(), st + Vector3.UP * 0.95)
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(st + Vector3.UP * 0.4, st + Vector3.DOWN * 1.2, 1, [_player.get_rid()]))
		if floor_hit.is_empty() or not space.intersect_shape(q, 1).is_empty():
			bad.append("%s (%s) no clear spot to stand" % [s.name, s.kind])
	_check(bad.is_empty(), "every seat is on solid furniture, has room in front, and a clear floor spot to stand on (%s)" % [bad])

	print("[sit] ---- sitting")
	var stool := _seat("stool", "LastLight")
	await _put(stool.stand_point())
	stool.interact()
	for i in 6:
		await physics_frame
	var hips: Vector3 = await _hips()
	_check(_player.seat == stool and stool.occupant == _player and _player.emote == "sit" and hips.distance_to(stool.global_position + Vector3.UP * 0.12) < 0.25,
		"F on a bar stool: sitting on it, hips on the seat (%.2f m off)" % hips.distance_to(stool.global_position + Vector3.UP * 0.12))
	var facing := -(_player.get_node("Visual") as Node3D).global_basis.z
	_check(facing.dot(-stool.global_basis.z) > 0.95, "facing the seat's way (the bar)")
	var posture := PostureModifier.of(_player.get_node("Visual/Model"))
	for i in 90:
		await physics_frame
	_check(posture and is_equal_approx(posture.target, _player.SEATED_POSTURE) and absf(posture.influence - _player.SEATED_POSTURE) < 0.05,
		"seated posture eased to %.2f" % (posture.influence if posture else -1.0))
	var other := Node3D.new()
	_scene.add_child(other)
	_check(not stool.take(other) and not stool.is_free(), "one sitter per seat")
	other.queue_free()
	Input.action_press("move_up")
	for i in 4:
		await physics_frame
	Input.action_release("move_up")
	_check(_player.seat == null and stool.is_free() and _player.emote == "" and _flat(_player.global_position, stool.stand_point()) < 0.6,
		"moving stands up, back at the seat's stand spot, the seat free")
	for i in 30:
		await physics_frame

	var booth := _free_seat("booth")
	await _put(booth.stand_point() + (booth.stand_point() - booth.global_position).normalized() * 3.0 * Vector3(1, 0, 1))
	_player.sit_on(booth)
	var t := 0
	while _player.seat == null and t < 60 * 8:
		await physics_frame
		t += 1
	_check(_player.seat == booth, "a booth seat 3 m away: walked over and sat down (%.1f s; ended %.2f m from its stand spot, %s)" % [
		t / 60.0, _flat(_player.global_position, booth.stand_point()), _messages.slice(-2)])
	var jump := InputEventKey.new()
	jump.physical_keycode = KEY_SPACE
	jump.pressed = true
	Input.parse_input_event(jump)
	for i in 4:
		await physics_frame
	jump.pressed = false
	Input.parse_input_event(jump)
	_check(_player.seat == null and booth.is_free(), "jumping stands up")
	for i in 60:
		await physics_frame

	var cam := _player.get_viewport().get_camera_3d()
	var bench := _free_seat("bench", "Concourse")
	await _put(bench.stand_point())
	_player._camera.global_position = bench.global_position - bench.global_basis.z * 2.0 + Vector3.UP * 1.5
	_player._camera.look_at(bench.global_position)
	cam = _player.get_viewport().get_camera_3d()
	var screen := cam.unproject_position(bench.global_position + Vector3.UP * 0.22)
	var picked := Targeting.instance().pick_any(cam, screen)
	var floor_before := _player.is_on_floor()
	_player._click(MOUSE_BUTTON_RIGHT, screen)
	for i in 6:
		await physics_frame
	_check(picked == bench and _player.seat == bench, "a right-click on a bench sits there (picked %s, bench %s, on the floor %s, walking to %s)" % [
		picked.name if picked else "nothing", bench.name, floor_before, _player._walk_seat])
	_player.stand_up()
	for i in 30:
		await physics_frame

	var crate := _free_seat("crate")
	await _put(crate.stand_point() + Vector3(0.6, 0, 0))
	_player.play_emote("sit")
	t = 0
	while _player.seat == null and t < 60 * 6:
		await physics_frame
		t += 1
	_check(_player.seat == crate, "/sit by the campfire takes the free crate seat close by")
	_player.stop_emote()
	await _put(GATE + Vector3(4, 0, 0))
	_player.play_emote("sit")
	for i in 4:
		await physics_frame
	_check(_player.seat == null and _player.emote == "sit", "/sit with no seat near sits on the floor")
	_player.stop_emote()
	for i in 4:
		await physics_frame

	print("[sit] ---- posture by state")
	posture = PostureModifier.of(_player.get_node("Visual/Model"))
	for i in 120:
		_player._since_combat = 0.0                 # (in a fight: just hit / hitting)
		await physics_frame
	var p_combat := posture.influence
	_player._since_combat = 99.0
	for i in 120:
		await physics_frame
	var p_idle := posture.influence
	var waved: bool = _player.play_emote("wave")
	for i in 40:                                  # (the wave clip plays ~2 s)
		await physics_frame
	var p_emote := posture.influence
	var emote_then: String = _player.emote
	_player.stop_emote()
	_check(absf(p_combat - PostureModifier.COMBAT) < 0.05 and p_idle > 0.95 and absf(p_emote - PostureModifier.POSED) < 0.05,
		"the player's posture: idle %.2f, in combat %.2f, emoting %.2f (wave played %s, emote %s)" % [p_idle, p_combat, p_emote, waved, emote_then])
	var taken: Array[String] = []
	for s: Sittable in seats:
		if is_instance_valid(s.occupant) and s.occupant is Npc3D:
			taken.append("%s:%s" % [s.name, (s.occupant as Npc3D).npc_id])
	_check(taken.size() >= 2 and taken.any(func(x: String) -> bool: return x.contains("Patron")), "the seated patrons hold their booth seats (%s)" % [taken])
	var rat_type := "cinder_scavenger"
	var rat := EnemySpawnPoint.create_enemy(rat_type) as CinderRat
	rat.position = GATE + Vector3(0, 0, 30)
	_scene.add_child(rat)
	for i in 3:
		await physics_frame
	rat._enter_aggro(_player)
	var rp := PostureModifier.of(rat._model)
	_check(rp != null and is_equal_approx(rp.target, PostureModifier.COMBAT), "a Cinder Rat in a fight eases its posture down")
	rat.queue_free()

	print("[sit] all ok: ", _ok)
	quit(0 if _ok else 1)


func _model(body: String) -> Node3D:
	var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
	_scene.add_child(m)
	m.global_position = GATE + Vector3(0, 0, 40)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = ap.get_path_to(m)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.play(&"Idle")
	ap.seek(0.6, true)
	ap.pause()
	return m


func _seat(kind: String, source_prefix := "") -> Sittable:
	for s: Sittable in get_nodes_in_group(&"sittable"):
		if s.kind == kind and s.is_free() and s.name.begins_with("Seat_") and (source_prefix == "" or _source(s).begins_with(source_prefix)):
			return s
	return null


func _free_seat(kind: String, source_prefix := "") -> Sittable:
	return _seat(kind, source_prefix)


## The mesh a seat came from (data/seats.json).
func _source(s: Sittable) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/seats.json"))
	for sd: Dictionary in data.seats:
		if sd.id == s.seat_id:
			return String(sd.source)
	return ""


## The player on the floor at `p` (dropped onto what's under it), landed.
func _put(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 3.0, 1, [_player.get_rid()]))
	_player.velocity = Vector3.ZERO
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.02
	for i in 12:
		await physics_frame


func _hips() -> Vector3:
	await physics_frame
	var sk := _player.get_node("Visual/Model").get_node("%GeneralSkeleton") as Skeleton3D
	var att := sk.get_node_or_null("HipsProbe") as BoneAttachment3D
	if att == null:
		att = BoneAttachment3D.new()
		att.name = "HipsProbe"
		att.bone_name = "Hips"
		sk.add_child(att)
		for i in 3:
			await process_frame
	return att.global_position


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check(cond: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
