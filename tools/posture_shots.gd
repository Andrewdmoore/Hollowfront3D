extends SceneTree
## Posture review shots (windowed): both frames side by side (Frame A on the right), built as the game builds them,
## by day by the station gate in front of a plain board, in the clips the game plays:
##   idle_<bare|outfit>_<front|side|back|q34>   Idle (the calm stand), the base layer / the Soldier's starter outfit
##   walk_<side|front>, run_<side|front>        mid-stride
##   combat_<rifle|pistol|blade|injector>       the in-combat idle with a starter weapon of each kind, from the weapon's side
##   seated_side                                sat on a crate (SitPoseModifier, as a seated NPC / the seated player)
##   idle_armed_<front|side>                    Idle with the starter rifle in hand (the player's out-of-combat stand)
##   hollis_<front|side>                        Barkeep Hollis Crane as the roster builds him (left, his Idle_Neutral)
##                                              beside the Frame A player in Idle
##   npc_stances                                the roster's signature stances over the idle: Cyrus (hand on hip, right),
##                                              Mira (tablet, left)
## Run: godot --path . --resolution 1920x1080 -s res://tools/posture_shots.gd -- <tag> [<shot_dir>] [<only> ...]
## Writes <shot_dir>/<tag>_<shot>.png (default res://assets/renders/characters/posture_fix; tag e.g. before / after);
## tools/posture_review_sheet.py lays the two sets out as POSTURE_REVIEW.png.

const SPOT := Vector3(52.0, 0.0, 9.0)
const OUTFIT := ["recruit_fatigue_jacket", "recruit_fatigue_trousers", "recruit_boots"]
## [name, clip, moment (0..1 through it), turn from facing the camera (deg; 90: its left side to the camera), outfit,
##  held weapon, mode ("" | "sit" | "hollis")]
const SHOTS := [
	["idle_bare_front", "Idle", 0.3, 0.0, false, "", ""], ["idle_bare_side", "Idle", 0.3, 90.0, false, "", ""],
	["idle_bare_back", "Idle", 0.3, 180.0, false, "", ""], ["idle_bare_q34", "Idle", 0.3, 40.0, false, "", ""],
	["idle_outfit_front", "Idle", 0.3, 0.0, true, "", ""], ["idle_outfit_side", "Idle", 0.3, 90.0, true, "", ""],
	["idle_outfit_back", "Idle", 0.3, 180.0, true, "", ""], ["idle_outfit_q34", "Idle", 0.3, 40.0, true, "", ""],
	["walk_side", "Walk", 0.25, 90.0, true, "", ""], ["walk_front", "Walk", 0.25, 0.0, true, "", ""],
	["run_side", "Run", 0.25, 90.0, true, "", ""], ["run_front", "Run", 0.25, 0.0, true, "", ""],
	["combat_rifle", "Idle_Gun", 0.3, -90.0, true, "scrap_pipe_rifle", ""], ["combat_pistol", "Idle_Gun", 0.3, -90.0, true, "scrap_pistol", ""],
	["combat_blade", "Idle_Sword", 0.3, -90.0, true, "scrap_baton", ""], ["combat_injector", "Idle_Gun", 0.3, -90.0, true, "scrap_injector", ""],
	["seated_side", "Idle", 0.3, 90.0, true, "", "sit"],
	["hollis_front", "Idle", 0.3, 0.0, false, "", "hollis"], ["hollis_side", "Idle", 0.3, 90.0, false, "", "hollis"],
	["idle_armed_front", "Idle", 0.3, 0.0, true, "scrap_pipe_rifle", ""], ["idle_armed_side", "Idle", 0.3, -90.0, true, "scrap_pipe_rifle", ""],
	["npc_stances", "Idle", 0.3, 25.0, false, "", "npcs"],
]

const NPCS := ["NPC_Cyrus", "NPC_Mira"]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "posture_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "shot", a[1] if a.size() > 1 else "res://assets/renders/characters/posture_fix", a.slice(2))


func _run(tag: String, dir: String, only: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: Node3D = scene.get_node("TestPlayer3D")
	player.visible = false
	player.global_position += Vector3(0, 0, -30)
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(14.0)
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in scene.get_node("Enemies").get_children():
		n.queue_free()
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(SPOT + Vector3.UP * 30, SPOT + Vector3.DOWN * 30, 1))
	var ground: Vector3 = hit.position if not hit.is_empty() else SPOT
	var cam := Camera3D.new()
	cam.fov = 30.0
	scene.add_child(cam)
	cam.current = true
	# a plain board behind the pair: the silhouettes read against it
	var board := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(7.0, 4.5)
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.46, 0.48, 0.5)
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = bm
	board.mesh = quad
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(board)
	board.global_position = ground + Vector3(0, 1.6, -1.6)
	var lib := CharacterCatalog.animation_library()
	for s: Array in SHOTS:
		if not only.is_empty() and not only.has(String(s[0])):
			continue
		var mode := String(s[6])
		var made := []
		for i in 2:
			var pivot := Node3D.new()
			scene.add_child(pivot)
			made.append(pivot)
			var clip := String(s[1])
			var m: Node3D
			if (mode == "hollis" and i == 1) or mode == "npcs":
				var id := "NPC_Bartender" if mode == "hollis" else String(NPCS[i])
				m = CharacterCatalog.instantiate_for(id)
				clip = String(CharacterCatalog.get_value(id, "idle_animation", "Idle"))
				var stance := String(CharacterCatalog.get_value(id, "stance", ""))
				if stance in NpcPoseModifier.STANCES:
					var sp := NpcPoseModifier.new()
					sp.name = "NpcPose"
					sp.stance = stance
					m.get_node("%GeneralSkeleton").add_child(sp)
			else:
				m = CharacterBuilder.build(CharacterAppearance.default_for("masculine" if i == 0 or mode == "hollis" else "feminine"))
			m.name = "Model"
			pivot.add_child(m)
			if s[4]:
				var worn := {}
				for id: String in OUTFIT:
					var it := Item.new()
					it.gear_id = id
					it.slot_type = String(GearCatalog.item(id).get("slot", ""))
					it.rarity = Item.Rarity.STANDARD_ISSUE
					worn[it.slot_type] = it
				CharacterGear.apply(m, worn)
			if String(s[5]) != "":
				GearCatalog.attach(m, String(s[5]), "standard_issue")
			pivot.global_position = ground + Vector3((0.5 - i) * 1.0, 0, 0)
			pivot.rotation.y = PI + deg_to_rad(-float(s[3]))       # (the model faces its pivot's -Z: turned to the camera)
			var ap := AnimationPlayer.new()
			m.add_child(ap)
			ap.root_node = ap.get_path_to(m)
			ap.add_animation_library(&"", lib)
			ap.play(StringName(clip))
			ap.seek(ap.current_animation_length * float(s[2]), true)
			ap.pause()
			var posture := PostureModifier.of(m)
			if posture:
				posture.influence = PostureModifier.COMBAT if clip.begins_with("Idle_Gun") or clip == "Idle_Sword" else 0.6 if mode == "sit" else 1.0
				posture.target = posture.influence
			if mode == "sit":
				var crate := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.5, 0.45, 0.5)
				crate.mesh = box
				crate.position = Vector3(0, 0.225, 0)
				pivot.add_child(crate)
				var seat := Node3D.new()
				seat.position = Vector3(0, 0.45, 0)
				pivot.add_child(seat)
				var sit := SitPoseModifier.new()
				sit.name = "SitPose"
				sit.anchor = seat
				m.get_node("%GeneralSkeleton").add_child(sit)
		var aim := ground + Vector3.UP * 0.92
		cam.global_position = aim + Vector3(0, 0.15, 4.6)
		cam.look_at(aim)
		for i in 20:
			await process_frame
		sun.refresh()
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := dir.path_join("%s_%s.png" % [tag, s[0]])
		root.get_texture().get_image().save_png(path)
		print("[posture] %s (%s)" % [path, s[1]])
		for p: Node in made:
			p.queue_free()
		await process_frame
	QuestLog.instance().reset()
	quit()
