extends SceneTree
## NPC + dialogue smoke test for outpost_test.tscn.
## Run (windowed, for screenshots): godot --path . --resolution 1920x1080 -s res://tools/verify_npcs.gd [-- <shot_dir>]
## For each NPC: spawned at its empty with the configured model / idle, waves + turns to the player on approach,
## F opens its dialogue (name, first line, portrait), Space advances, walking away closes it.
## Then the mouse (free cursor, WoW-style): left-click on the NPC selects it (friendly target frame), right-click
## talks to it. Then the Wanted Board terminal: F opens the placeholder panel, walking away closes it, right-click
## opens it too.

const ORDER := ["NPC_Mira", "NPC_Pip", "NPC_Kael", "NPC_Iri", "NPC_Cyrus", "NPC_Tamsin", "NPC_Vendor"]

var _shot_dir := ""
var _all_ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_npcs"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 15:
		await physics_frame
	var spawner: NpcSpawner = scene.get_node("Npcs")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var box = scene.get_node("DialogueBox")
	var outpost := scene.get_node("Outpost")
	var hub := Interaction.instance()
	print("[npcs] spawned=%d %s" % [spawner.spawned.size(), spawner.spawned.keys()])

	for id in ORDER:
		var npc: Npc3D = spawner.spawned.get(id)
		if npc == null:
			_fail("%s not spawned" % id)
			continue
		var marker := outpost.find_child(id, true, false) as Node3D
		var placed := npc.global_position.distance_to(marker.global_position) < 0.01
		var model: Node3D = npc.get_node("Visual/Model")
		var look: Variant = CharacterCatalog.get_value(id, "appearance")
		var model_ok := CharacterBuilder.appearance_of(model) != null and CharacterBuilder.appearance_of(model).equals(CharacterAppearance.from_dict(look)) 			if look is Dictionary else model.scene_file_path == CharacterCatalog.scene_path(CharacterCatalog.model_for(id))
		var idle_ok := npc.current_animation() == npc.idle_animation
		var held_id := String(CharacterCatalog.get_value(id, "held_item", ""))
		var held_txt := "-"
		var held_ok := true
		if held_id != "":
			var att := model.find_child("Held_" + held_id, true, false) as BoneAttachment3D
			var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
			held_ok = att != null and att.get_child_count() == 1
			if held_ok:
				var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(att.bone_name))
				var off := att.global_position.distance_to(hand.origin)
				held_ok = off < 0.005
				held_txt = "%s@%s(off %.3fm)" % [held_id, att.bone_name, off]
			else:
				held_txt = "MISSING " + held_id
		if _shot_dir != "" and held_id != "":
			await _closeup(scene, npc, "npc_%s_%s" % [id.trim_prefix("NPC_").to_lower(), held_id])
		# walk up: stand 2 m from the NPC (front if free, else a side / behind), camera looking at it
		var fwd := _free_dir(scene, npc, player, 2.0)
		player.global_position = npc.global_position + fwd * 2.0 + Vector3.UP * 0.05
		player.velocity = Vector3.ZERO
		(player.get_node("CameraPivot") as Node3D).global_rotation.y = atan2(fwd.x, fwd.z)
		for i in 40:
			await physics_frame
		var waved := npc.has_waved() and npc.current_animation() == "Wave"
		var to_player := (player.global_position - npc.global_position) * Vector3(1, 0, 1)
		var facing := -(npc.get_node("Visual") as Node3D).global_basis.z
		var face_err := rad_to_deg(facing.signed_angle_to(to_player.normalized(), Vector3.UP))
		# talk
		Input.parse_input_event(_action("interact", true))
		await physics_frame
		Input.parse_input_event(_action("interact", false))
		for i in 10:
			await process_frame
		var opened: bool = box.is_open() and hub.current == npc
		var name_ok: bool = box.get_node("Root/Panel/Info/NameLabel").text == npc.display_name
		var first_line: String = box.current_text()
		var portrait: TextureRect = box.get_node("Root/Panel/PortraitFrame/Portrait")
		var portrait_txt := "%s %dx%d nearest=%s" % [portrait.texture.resource_path.get_file(), portrait.texture.get_width(),
				portrait.texture.get_height(), portrait.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST] if portrait.visible else "placeholder"
		if _shot_dir != "" and id in ["NPC_Mira", "NPC_Pip"]:
			var cam := _side_camera(scene, npc, player)
			await _shot("npc_dialogue_%s" % id.trim_prefix("NPC_").to_lower())
			cam.queue_free()
			(player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).current = true
		# Space advances (when there is more than one line)
		var adv := "single line"
		if box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
			Input.parse_input_event(_key(KEY_SPACE, true))
			Input.parse_input_event(_key(KEY_SPACE, false))
			for i in 3:
				await process_frame
			adv = "advanced" if box.current_text() != first_line else "STUCK"
		# walk away
		player.global_position = npc.global_position + fwd * 7.0 + Vector3.UP * 0.05
		for i in 10:
			await physics_frame
		var closed: bool = not box.is_open() and hub.current == null and not hub.dialogue_active
		# mouse: left-click selects, right-click talks (camera pointed at the NPC from 2.5 m, free cursor); stand where
		# the NPC can be seen (Pip's shack wall hides him from the side the F test used)
		var cam: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")
		var at := Vector3.INF
		for a in [0.0, PI / 2, -PI / 2, PI]:
			player.global_position = npc.global_position + fwd.rotated(Vector3.UP, a) * 2.5 + Vector3.UP * 0.05
			player.velocity = Vector3.ZERO
			await _look_at(player, npc.global_position + Vector3.UP * 1.1)
			at = await _visible_point(player, cam, npc)
			if at != Vector3.INF:
				break
		if at == Vector3.INF:
			at = npc.global_position + Vector3.UP * 1.1
		var free_cursor := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		Targeting.instance().clear_target()
		await _click(MOUSE_BUTTON_LEFT, cam.unproject_position(at))
		var selected := Targeting.instance().current_target == npc and not Targeting.is_hostile(npc)
		var frame: String = scene.get_node("CombatHud").target_frame_text()
		await _click(MOUSE_BUTTON_RIGHT, cam.unproject_position(at))
		var talked: bool = box.is_open() and hub.current == npc
		player.global_position = npc.global_position + fwd * 7.0 + Vector3.UP * 0.05
		for i in 10:
			await physics_frame
		Targeting.instance().clear_target()
		var mouse_ok: bool = free_cursor and selected and talked and not box.is_open() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
		var ok := placed and model_ok and idle_ok and held_ok and waved and absf(face_err) < 15.0 and opened and name_ok \
				and adv != "STUCK" and closed and mouse_ok
		_all_ok = _all_ok and ok
		print("[npc] %-10s %s | model=%s idle=%s held=%s placed=%s | wave=%s face_err=%.0fdeg | open=%s name='%s' portrait=%s | %s | closed_on_walk_away=%s" % [
			id, "OK" if ok else "FAIL", CharacterCatalog.model_for(id) if CharacterCatalog.model_for(id) != "" else "appearance", npc.idle_animation, held_txt, placed, waved, face_err, opened,
			npc.display_name, portrait_txt, adv, closed])
		print("        first line: \"%s\"" % first_line.left(90))
		print("        mouse: cursor free=%s | left-click selects=%s (frame '%s') | right-click talks=%s" % [free_cursor, selected, frame, talked])
		# let the NPC settle back to idle before moving on
		player.global_position = npc.global_position + fwd * 12.0 + Vector3.UP * 0.05
		for i in 5:
			await physics_frame

	# ---- Wanted Board terminal
	var board: Terminal3D = spawner.spawned.get("NPC_WantedBoard")
	if board == null:
		_fail("NPC_WantedBoard not spawned")
	else:
		var fwd := -board.global_basis.z
		player.global_position = board.global_position + fwd * 1.3 + Vector3.UP * 0.05
		(player.get_node("CameraPivot") as Node3D).global_rotation.y = atan2(fwd.x, fwd.z)
		for i in 20:
			await physics_frame
		Input.parse_input_event(_action("interact", true))
		await physics_frame
		Input.parse_input_event(_action("interact", false))
		for i in 10:
			await process_frame
		var panel: Control = box.get_node("Root/WantedBoard")
		var opened := panel.visible and hub.current == board
		if _shot_dir != "":
			await _shot("wanted_board_panel")
		player.global_position = board.global_position + fwd * 6.0 + Vector3.UP * 0.05
		for i in 10:
			await physics_frame
		var closed := not panel.visible and hub.current == null
		player.global_position = board.global_position + fwd * 2.0 + Vector3.UP * 0.05
		await _look_at(player, board.global_position + Vector3.UP * 1.0)
		var cam: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")
		await _click(MOUSE_BUTTON_RIGHT, cam.unproject_position(board.global_position + Vector3.UP * 1.0))
		var clicked := panel.visible and hub.current == board
		player.global_position = board.global_position + fwd * 6.0 + Vector3.UP * 0.05
		for i in 10:
			await physics_frame
		Targeting.instance().clear_target()
		var board_ok := opened and closed and clicked and not panel.visible
		_all_ok = _all_ok and board_ok
		print("[board] NPC_WantedBoard %s | opened=%s closed_on_walk_away=%s right-click opens=%s" % ["OK" if board_ok else "FAIL", opened, closed, clicked])
	print("[npcs] all ok: ", _all_ok)
	QuestLog.instance().reset()
	quit()


## First direction (front, left, right, back of the NPC) where a player capsule fits on a floor at `dist`.
func _free_dir(scene: Node3D, npc: Node3D, player: CharacterBody3D, dist: float) -> Vector3:
	var space := scene.get_world_3d().direct_space_state
	var shape := (player.get_node("CollisionShape3D") as CollisionShape3D).shape
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.exclude = [player.get_rid()]
	var fwd := -npc.global_basis.z
	for a in [0.0, PI / 2, -PI / 2, PI]:
		var d := fwd.rotated(Vector3.UP, a)
		var p := npc.global_position + d * dist
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.0, p + Vector3.DOWN * 0.5)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y - npc.global_position.y) > 0.2:
			continue
		q.transform = Transform3D(Basis(), Vector3(p.x, hit.position.y + 0.36 + 0.9, p.z))
		if space.intersect_shape(q, 1).is_empty():
			return d
	return fwd


## Idle close-up from the NPC's front-right (player kept away so it doesn't wave).
func _closeup(scene: Node3D, npc: Npc3D, file_name: String) -> void:
	var cam := Camera3D.new()
	cam.fov = 40.0
	scene.add_child(cam)
	var fwd := -npc.global_basis.z
	var right := fwd.cross(Vector3.UP)
	cam.global_position = npc.global_position + fwd * 1.9 + right * 0.9 + Vector3.UP * 1.45
	cam.look_at(npc.global_position + Vector3.UP * 1.05)
	cam.current = true
	await _shot(file_name)
	cam.queue_free()
	var pcam := current_scene.get_node("TestPlayer3D/CameraPivot/SpringArm3D/Camera3D") as Camera3D
	pcam.current = true


## Temporary camera off to the side of the player-NPC line (whichever side has a clear view), framing both.
func _side_camera(scene: Node3D, npc: Node3D, player: Node3D) -> Camera3D:
	var space := scene.get_world_3d().direct_space_state
	var mid := (npc.global_position + player.global_position) * 0.5 + Vector3.UP * 1.2
	var across := (player.global_position - npc.global_position).cross(Vector3.UP).normalized()
	var best := mid + across * 3.2 + Vector3.UP * 0.5
	for side in [1.0, -1.0]:
		for dist in [3.2, 2.4, 1.8]:
			var p: Vector3 = mid + across * side * dist + Vector3.UP * 0.5
			var ray := PhysicsRayQueryParameters3D.create(mid, p)
			ray.exclude = [player.get_rid()]
			if space.intersect_ray(ray).is_empty():
				best = p
				break
		if best != mid + across * 3.2 + Vector3.UP * 0.5 or side == -1.0:
			break
	var cam := Camera3D.new()
	cam.fov = 60.0
	scene.add_child(cam)
	cam.global_position = best
	cam.look_at(mid + Vector3.DOWN * 0.15)
	cam.current = true
	return cam


func _shot(file_name: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	var path := _shot_dir.path_join(file_name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[shot] ", path)


## Turns the player's camera to look at `point` (yaw on the pivot, pitch on the arm).
func _look_at(player: Node3D, point: Vector3) -> void:
	var pivot := player.get_node("CameraPivot") as Node3D
	var to := point - pivot.global_position
	pivot.global_rotation.y = atan2(-to.x, -to.z)
	(player.get_node("CameraPivot/SpringArm3D") as Node3D).rotation.x = clampf(atan2(to.y, Vector2(to.x, to.z).length()) - 0.12, -1.2, 0.6)
	for i in 6:
		await physics_frame


## A point on `npc` the mouse can see (chest, head, legs, sides), swinging the camera around the player if a wall is
## in the way, as a player would before clicking. INF if none.
func _visible_point(player: Node3D, cam: Camera3D, npc: Node3D) -> Vector3:
	var pivot := player.get_node("CameraPivot") as Node3D
	var yaw := pivot.global_rotation.y
	for off in [0.0, 0.5, -0.5, 1.0, -1.0]:
		pivot.global_rotation.y = yaw + off
		for i in 4:
			await physics_frame
		var side := cam.global_basis.x
		for p in [Vector3(0, 1.1, 0), Vector3(0, 1.6, 0), Vector3(0, 0.6, 0), side * 0.2 + Vector3(0, 1.1, 0), side * -0.2 + Vector3(0, 1.1, 0)]:
			var at: Vector3 = npc.global_position + p
			if not cam.is_position_behind(at) and Targeting.instance().pick_any(cam, cam.unproject_position(at)) == npc:
				return at
	pivot.global_rotation.y = yaw
	return Vector3.INF


## A mouse click (press + release, no drag) at viewport point `pos`.
func _click(button: MouseButton, pos: Vector2) -> void:
	var win := root.get_final_transform() * pos       # viewport -> window pixels (canvas_items stretch)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = win
	ev.global_position = win
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventMouseButton
	up.pressed = false
	Input.parse_input_event(up)
	for i in 6:
		await process_frame


func _action(action: String, pressed: bool) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	return ev


func _key(code: Key, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	return ev


func _fail(msg: String) -> void:
	_all_ok = false
	print("[npc] FAIL ", msg)
