extends SceneTree
## NPC + dialogue smoke test for outpost_test.tscn.
## Run (windowed, for screenshots): godot --path . --resolution 1920x1080 -s res://tools/verify_npcs.gd [-- <shot_dir>]
## For each NPC: spawned at its empty with the configured model / idle, waves + turns to the player on approach,
## F opens its dialogue (name, first line, portrait), Space advances, walking away closes it.
## Then the mouse (free cursor, WoW-style): left-click on the NPC selects it (friendly target frame), right-click
## talks to it. Then the Wanted Board terminal: F opens the placeholder panel, walking away closes it, right-click
## opens it too.
## Before that, the named NPCs' looks (_looks): each built from the roster's full appearance (the creator's head pieces,
## no mouth anywhere, its own NPC gear -- class npc_gear, never player loot -- and accessories), every accessory skinned
## to the humanoid bone its manifest names (bones both frames have: they carry over to other bodies), the stances (Mira
## holds her tablet up, Cyrus's hand is on his hip), Iri's nanite bracer, and every silhouette distinct: flat black
## renders from the front and the side, compared pair by pair (windowed runs only). Last, every spawned NPC (the
## guards and both Kassius spots too) is reachable on the navmesh from the east gate (_reachable).

## (Trader Sol opens her shop instead of a dialogue: tools/verify_vendor.gd; the guards: tools/verify_guards.gd.)
## An NPC with faces_player=false (Pip at his pool) keeps its facing and doesn't wave: its head turns to you instead.
const ORDER := ["NPC_Mira", "NPC_Pip", "NPC_Kael", "NPC_Iri", "NPC_Cyrus", "NPC_Tamsin"]
## The named NPCs with their own looks
const NAMED := ["NPC_Mira", "NPC_Kael", "NPC_Iri", "NPC_Cyrus", "NPC_Pip", "NPC_Tamsin", "NPC_Bartender", "NPC_Vendor"]
const NPC_MANIFEST := "res://assets/gear/npc/manifest.json"
## Two silhouettes differ in at least this share of their combined outline (front + side)
const SILHOUETTE_DIFF := 0.15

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
	await _looks(spawner)
	_hair_colours(spawner)

	for id in ORDER:
		var npc: Npc3D = spawner.spawned.get(id)
		if npc == null:
			_fail("%s not spawned" % id)
			continue
		var marker := outpost.find_child(id, true, false) as Node3D
		var placed := npc.global_position.distance_to(marker.global_position) < 0.01
		var model: Node3D = npc.get_node("Visual/Model")
		var look: Variant = CharacterCatalog.appearance_for(id)     # (with the body version's own keys: appearance_v7)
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
		if _shot_dir != "":                  # (each NPC where it stands in the outpost, in the game's light)
			await _closeup(scene, npc, "npc_%s%s" % [id.trim_prefix("NPC_").to_lower(), ("_" + held_id) if held_id != "" else ""])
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
		if not npc.faces_player:              # keeps its facing (no wave), looks at you
			waved = npc.hold_pose != null and npc.hold_pose.look_target != Vector3.INF
			face_err = rad_to_deg(facing.signed_angle_to(-npc.global_basis.z, Vector3.UP))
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
	# ---- Kassius Vol: by day at his rig (the zone's NPC_Kassius_Day), by night on the Last Light's band corner
	var sun: DayNightCycle = scene.get_node("Sun")
	var was_paused := sun.paused
	sun.paused = true
	var spots := {}
	for h in [12.0, 22.0]:
		sun.set_hour(h)
		for i in 3:
			await physics_frame
		spots[h] = [spawner.is_present("NPC_Kassius_Day"), spawner.is_present("NPC_Kassius_Night")]
	var rig := scene.get_node("Zone").find_child("NPC_Kassius_Day", true, false) as Node3D
	var stage := outpost.find_child("LastLight_Stage_PerformerSpot", true, false) as Node3D
	var night: Node3D = spawner.spawned.get("NPC_Kassius_Night")
	var kassius_ok: bool = spots[12.0] == [true, false] and spots[22.0] == [false, true] and rig != null and night != null \
		and MapMarkers.flat(night.global_position).distance_to(MapMarkers.flat(stage.global_position)) < 0.3
	_all_ok = _all_ok and kassius_ok
	print("[npc] Kassius   %s | noon (rig, stage)=%s night=%s | day spot in the zone=%s | night spot on the band corner=%s" % [
		"OK" if kassius_ok else "FAIL", spots[12.0], spots[22.0], rig != null, night != null and stage != null])
	sun.paused = was_paused
	await _reachable(scene, spawner)
	print("[npcs] all ok: ", _all_ok)
	QuestLog.instance().reset()
	quit(0 if _all_ok else 1)


## Every NPC can be walked to by the player: a navigation mesh baked here for the player's size (radius 0.3 m, 1.8 m
## tall: the drones' baked mesh is for 0.75 m bodies and leaves the walkways and booths out) over the station's
## collision, and a path from just outside the east gate that ends within REACH (inside talking range: the barkeep is
## behind his round bar) of where each one stands (a patrol guard: both ends of its walkway); Kassius by day the same way over his rig's canyon, from
## RIG_APPROACH metres in front of him; Breaker's Yard's and Waystation Four's people and gate guards over their hub,
## from where its road arrives (HUBS).
const REACH := 2.6
const GATE := Vector3(33.5, 0.05, 8.0)
const STATION_BOX := AABB(Vector3(-48, -3, -34), Vector3(90, 14, 68))
const RIG_APPROACH := 14.0
## The field quest hubs (data/leveling.json areas): their people are walked to over a map baked round the hub, from
## where its road arrives [hub centre (x, z), approach point (x, z)].
const HUBS := {"breakers_yard": [Vector2(-235, -10), Vector2(-212, -11)], "waystation": [Vector2(315, -70), Vector2(292, -71)]}


func _reachable(scene: Node3D, spawner: NpcSpawner) -> void:
	for n in ["Terrain", "Outpost", "Zone"]:
		scene.get_node(n).add_to_group(&"reach_source", true)
	var bad: Array[String] = []
	var n_ok := 0
	var station := await _player_map(scene, STATION_BOX)
	var day: Node3D = spawner.spawned.get("NPC_Kassius_Day")
	var rig_at := day.transform.origin
	var rig := await _player_map(scene, AABB(rig_at - Vector3(30, 15, 30), Vector3(60, 30, 60)))
	var hub_maps := {}
	for h: String in HUBS:
		var c: Vector2 = HUBS[h][0]
		hub_maps[h] = await _player_map(scene, AABB(Vector3(c.x - 30, -20, c.y - 30), Vector3(60, 60, 60)))
	for id: String in spawner.spawned:
		var n: Node3D = spawner.spawned[id]
		var spots: Array[Vector3] = [n.transform.origin]
		if n is Guard3D and not (n as Guard3D).patrol.is_empty():
			spots = [(n as Guard3D).patrol[0], (n as Guard3D).patrol[-1]]
		var map := rig if n == day else station
		var start := GATE if n != day else rig_at + (-day.transform.basis.z) * RIG_APPROACH
		for h: String in HUBS:
			if Vector2(n.transform.origin.x, n.transform.origin.z).distance_to(HUBS[h][0]) < 30.0:
				map = hub_maps[h]
				start = Vector3(HUBS[h][1].x, n.transform.origin.y, HUBS[h][1].y)
		var from := NavigationServer3D.map_get_closest_point(map, start)
		for at in spots:
			var path := NavigationServer3D.map_get_path(map, from, at, true)
			var end: Vector3 = path[-1] if not path.is_empty() else from
			var gap := Vector2(end.x - at.x, end.z - at.z).length()
			if gap <= REACH and absf(end.y - at.y) < 1.6:
				n_ok += 1
			else:
				bad.append("%s (the path ends %.1f m away)" % [id, gap])
	_all_ok = _all_ok and bad.is_empty()
	print("[npc] reach     %s | %d spots walkable at the player's size (from the east gate; Kassius' rig from its canyon)%s" % [
		"OK" if bad.is_empty() else "FAIL", n_ok, "" if bad.is_empty() else " | unreachable: " + ", ".join(PackedStringArray(bad))])
	for m in [station, rig] + hub_maps.values():
		for r in NavigationServer3D.map_get_regions(m):
			NavigationServer3D.free_rid(r)
		NavigationServer3D.free_rid(m)


## A navigation map of a player-sized mesh baked over `box` (the static world's collision).
func _player_map(scene: Node3D, box: AABB) -> RID:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"reach_source"
	nm.cell_size = 0.1
	nm.cell_height = 0.1
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.3
	nm.agent_max_slope = 40.0
	nm.region_min_size = 1.0
	nm.filter_baking_aabb = box
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, scene)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	for i in 4:
		await physics_frame
	NavigationServer3D.map_force_update(map)
	return map


## The named NPCs' looks (see the file doc).
## Hair: Ashfall's people (the roster, companions, shuttle passengers, rats: CharacterAppearance.pick_hair with no dye)
## have natural hair; Outpost-42's crowd (O42People.dress) is natural but for about 15% dyed (teal, pink).
func _hair_colours(spawner: NpcSpawner) -> void:
	var dyed := PackedStringArray()
	for id: String in spawner.spawned:
		var look: Variant = CharacterCatalog.get_value(id, "appearance", null)
		if look is Dictionary:
			for k in ["hair_color", "facial_hair_color", "brow_color"]:
				var c: Variant = (look as Dictionary).get(k, null)
				if c is Array and CharacterAppearance.is_dyed(Color(c[0], c[1], c[2])):
					dyed.append("%s %s" % [id, k])
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var ash := 0
	for i in 400:
		if CharacterAppearance.is_dyed(CharacterAppearance.pick_hair(rng)):
			ash += 1
	var people: GDScript = load("res://scripts/world/o42_people.gd")
	var city := 0
	var n := 300
	var fams: Array = people.CITIZEN_FAMILIES
	for i in n:
		var hc: Array = people.dress(rng, String(fams[i % fams.size()])).hair_color
		if CharacterAppearance.is_dyed(Color(hc[0], hc[1], hc[2])):
			city += 1
	var share := float(city) / n
	var looks := 0
	for id: String in spawner.spawned:
		looks += 1 if CharacterCatalog.get_value(id, "appearance", null) is Dictionary else 0
	if looks > 0 and dyed.is_empty() and ash == 0 and share > 0.08 and share < 0.22:
		print("[npcs]   ok   hair: Ashfall natural (roster: %d looks, 400 generated: 0 dyed); Outpost-42 crowd %.0f%% dyed (%d of %d)"
			% [looks, share * 100.0, city, n])
	else:
		_fail("hair: roster dyed %s, Ashfall generated dyed %d, Outpost-42 crowd %.0f%% dyed" % [dyed, ash, share * 100.0])


func _looks(spawner: NpcSpawner) -> void:
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NPC_MANIFEST)).pieces
	var bodies := {}
	for b in CharacterParts.body_types():
		var m := (load(CharacterParts.body_scene(b)) as PackedScene).instantiate()
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		var names := []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		bodies[b] = names
		m.free()
	for id: String in NAMED:
		var npc: Npc3D = spawner.spawned.get(id)
		if npc == null:
			_fail("%s not spawned" % id)
			continue
		var model: Node3D = npc.get_node("Visual/Model")
		var look: Variant = CharacterCatalog.appearance_for(id)     # (with the body version's own keys: appearance_v7)
		var app := CharacterBuilder.appearance_of(model)
		var problems := []
		if not look is Dictionary or app == null or not app.equals(CharacterAppearance.from_dict(look)) or String(CharacterCatalog.get_value(id, "model", "")) != "":
			problems.append("not built from its roster appearance")
		elif not app.is_valid(["player", "npc_only", "gear", "npc_gear"]):
			problems.append("invalid look")
		else:
			for slot in ["torso", "legs"]:
				if String(CharacterParts.part(String(app.get(slot))).get("class")) != "npc_gear":
					problems.append("%s isn't its own NPC gear" % slot)
			if app.accessories.is_empty():
				problems.append("no accessories")
		# no mouth on any piece
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(i)
				if mat and (mat.resource_name.begins_with("Mouth") or mat.resource_name.begins_with("Lip")):
					problems.append("a mouth on %s" % mi.name)
		# accessories: shown, skinned to their bone only, a bone both frames have
		var accs := []
		for acc_id: String in (app.accessories if app else []):
			var node := model.get_node("%GeneralSkeleton").get_node_or_null("Acc_" + acc_id) as MeshInstance3D
			var wf := String(man.get(acc_id, {}).get("weights_from", ""))
			var bone := wf.get_slice(":", 1)
			if node == null or not node.visible or not (wf.begins_with("bone:") or wf.begins_with("skirt:")):
				problems.append("%s missing / not a bone accessory" % acc_id)
				continue
			var rigid := _rigid_on(node, bone, wf.begins_with("skirt:"))
			var both := true
			for names: Array in bodies.values():
				both = both and bone in names
			if not rigid or not both:
				problems.append("%s not riding %s (rigid %s, on both frames %s)" % [acc_id, bone, rigid, both])
			accs.append("%s@%s" % [acc_id.trim_prefix(app.body_type.left(1) + "_npc_"), bone])
		# stance / bracer
		var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
		await sk.skeleton_updated
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
		var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
		var extra := ""
		match id:
			"NPC_Mira":
				extra = "tablet held up (hand %.2f m over the hips)" % (hand.y - hips.y)
				if sk.get_node_or_null("Stance") == null or hand.y - hips.y < 0.2:
					problems.append("the tablet isn't held up")
			"NPC_Cyrus":
				extra = "hand on hip (%.2f m from the hips)" % hand.distance_to(hips)
				if sk.get_node_or_null("Stance") == null or hand.distance_to(hips) > 0.35:
					problems.append("the hand isn't on the hip")
			"NPC_Iri":
				var em := model.find_child("CastEmitter", true, false) as BoneAttachment3D
				extra = "bracer on %s" % (em.bone_name if em else "-")
				if em == null or em.bone_name != "LeftLowerArm":
					problems.append("no nanite bracer")
		var ok := problems.is_empty()
		_all_ok = _all_ok and ok
		print("[look] %s %s | %s %s | %s %s" % [id, "OK" if ok else "FAIL", app.body_type if app else "-", accs, extra, problems if not ok else ""])
	# silhouettes (windowed only: headless renders nothing)
	if DisplayServer.get_name() == "headless":
		print("[look] silhouettes: skipped (headless)")
		return
	var masks := {}
	for id: String in NAMED:
		masks[id] = await _silhouette(spawner.spawned[id])
	var worst := [1.0, ""]
	for i in NAMED.size():
		for j in range(i + 1, NAMED.size()):
			var a: PackedByteArray = masks[NAMED[i]]
			var b: PackedByteArray = masks[NAMED[j]]
			var both := 0
			var either := 0
			for k in a.size():
				both += int(a[k] == 1 and b[k] == 1)
				either += int(a[k] == 1 or b[k] == 1)
			var diff := 1.0 - float(both) / maxf(either, 1.0)
			print("[look]   silhouette %s / %s differ %.0f%%" % [NAMED[i], NAMED[j], diff * 100.0])
			if diff < worst[0]:
				worst = [diff, "%s / %s" % [NAMED[i], NAMED[j]]]
	var sil_ok: bool = worst[0] >= SILHOUETTE_DIFF
	_all_ok = _all_ok and sil_ok
	print("[look] silhouettes %s: the closest pair (%s) still differs in %.0f%% of their outlines (>= %.0f%%)" % [
		"OK" if sil_ok else "FAIL", worst[1], worst[0] * 100.0, SILHOUETTE_DIFF * 100.0])


## Every vertex of an accessory on `bone` alone (a skirt: its waistband at least).
func _rigid_on(mi: MeshInstance3D, bone: String, skirt: bool) -> bool:
	var top := -INF
	var on_top := true
	var all_on := true
	for si in mi.mesh.get_surface_count():
		for q: Vector3 in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
			top = maxf(top, q.z)
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var bw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		for i in v.size():
			var on := String(mi.skin.get_bind_name(bi[i * 4])) == bone and bw[i * 4] > 0.999
			all_on = all_on and on
			if v[i].z > top - 1e-5:
				on_top = on_top and String(mi.skin.get_bind_name(bi[i * 4])) == bone and bw[i * 4] > 0.95
	return on_top if skirt else all_on


## A flat black mask of the NPC from the front and the side (64 x 112 each), in its idle.
func _silhouette(npc: Npc3D) -> PackedByteArray:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 112)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.WHITE
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	root.add_child(vp)
	var copy := Npc3D.new()
	copy.setup(npc.npc_id)
	for l in ["Name", "Hint", "QuestMarker"]:
		(copy.get_node("Plates/" + l) as Node3D).visible = false
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	vp.add_child(copy)
	for mi: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = black
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	vp.add_child(cam)
	var out := PackedByteArray()
	for view in [0.0, PI * 0.5]:
		copy.get_node("Visual").rotation.y = view
		cam.look_at_from_position(Vector3(0, 1.15, -6), Vector3(0, 1.15, 0))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		for y in img.get_height():
			for x in img.get_width():
				out.append(1 if img.get_pixel(x, y).r < 0.5 else 0)
	for mi: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = null
	copy.queue_free()
	await process_frame
	vp.queue_free()
	await process_frame
	return out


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
