extends SceneTree
## "v6" evaluation renders (windowed): our v4 bodies and the Synty POLYGON Starter characters, one figure per tile,
## all in the same plain studio (same lights, same camera, same scale), playing our shared animation library.
## Needs the preview scenes tools/v6_synty_import.gd makes (the raw pack on disk). Nothing here is in the game.
## Run: godot --path . --resolution 700x900 -s res://tools/v6_synty_shots.gd [-- <tile_dir> [<only> ...]]
##      python tools/v6_compare_sheet.py <tile_dir>
## Writes <tile_dir>/<subject>_<shot>.png (default: assets/packs/synty/v6_work/tiles, ignored);
## tools/v6_compare_sheet.py lays them out as assets/renders/characters/v6/V6_COMPARE.png and V6_ACTION.png.
##
## Subjects: v4_A / v4_B (CharacterBuilder's default looks, as the game builds them), synty_male / synty_female (the
## imported scenes at the pack's own size, with the game's PostureModifier added as CharacterBuilder adds it),
## synty_male_c2..c4 (the same figure on the pack's other three atlases: they only differ in the figures' one colour),
## synty_bean_* (static meshes: no skeleton, so no clip), and for the style comparison v4_A_gear (the ragged line worn)
## and npc_hollis (Barkeep Hollis Crane as the roster builds him).

const PREVIEW := "res://assets/packs/synty/v6_work/preview"
const RAGGED := ["scrap_plate_vest", "taped_leg_guards", "scrap_sole_boots", "taped_scrap_gloves", "scrap_pauldrons", "dented_scrap_helmet"]
const RIGGED := ["v4_A", "v4_B", "synty_male", "synty_female"]
const BEANS := ["synty_bean_cop", "synty_bean_cowboy", "synty_bean_female", "synty_bean_town_female"]
## [shot, clip, moment (0..1 through it), turn from facing the camera (deg; 90: its left side to the camera)]
const IDLE := [["front", "Idle", 0.3, 0.0], ["side", "Idle", 0.3, 90.0], ["back", "Idle", 0.3, 180.0], ["q34", "Idle", 0.3, 40.0]]
const ACTION := [
	["run_side_a", "Run", 0.25, 90.0], ["run_side_b", "Run", 0.75, 90.0], ["run_front", "Run", 0.25, 0.0], ["run_q34", "Run", 0.5, 40.0],
	["slash_windup", "Sword_Slash", 0.25, 30.0], ["slash_hit", "Sword_Slash", 0.5, 30.0], ["punch", "Punch_Right", 0.45, 60.0],
	["shoot", "Gun_Shoot", 0.3, -60.0], ["cast", "Interact", 0.45, 35.0],
]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "v6_synty_shots", ""):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/packs/synty/v6_work/tiles", a.slice(1))


func _run(dir: String, only: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stage := _studio()
	var cam: Camera3D = stage.get_node("Camera")
	var lib := CharacterCatalog.animation_library()
	var jobs := []
	for subject: String in RIGGED:
		for s: Array in IDLE + (ACTION if subject != "v4_B" else []):
			jobs.append([subject, s])
	for subject: String in ["synty_male_c2", "synty_male_c3", "synty_male_c4"]:
		jobs.append([subject, IDLE[0]])
	for subject: String in BEANS + ["v4_A_gear", "npc_hollis"]:
		jobs.append([subject, IDLE[0]])
		jobs.append([subject, IDLE[3]])
	for job: Array in jobs:
		var subject := String(job[0])
		var s: Array = job[1]
		if not only.is_empty() and not only.has(subject) and not only.has(String(s[0])):
			continue
		var pivot := Node3D.new()
		stage.add_child(pivot)
		var m := _subject(subject)
		if m == null:
			push_error("[v6] FAIL no subject " + subject)
			pivot.queue_free()
			continue
		pivot.add_child(m)
		pivot.rotation.y = PI + deg_to_rad(-float(s[3]))         # (the model faces its pivot's -Z: turned to the camera)
		var clip := String(s[1])
		if m.get_node_or_null("%GeneralSkeleton") != null:
			if subject == "npc_hollis":
				clip = String(CharacterCatalog.get_value("NPC_Bartender", "idle_animation", "Idle"))
			var ap := AnimationPlayer.new()
			m.add_child(ap)
			ap.root_node = ap.get_path_to(m)
			ap.add_animation_library(&"", lib)
			ap.play(StringName(clip))
			ap.seek(ap.current_animation_length * float(s[2]), true)
			ap.pause()
			await process_frame                                   # (the first player of a run doesn't pose every bone on
			ap.seek(ap.current_animation_length * float(s[2]), true)  # its first seek: seek again once it has processed)
			var posture := PostureModifier.of(m)
			if posture:
				posture.influence = 1.0 if clip.begins_with("Idle") or clip == "Run" else PostureModifier.COMBAT
				posture.target = posture.influence
		for i in 12:
			await process_frame
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := dir.path_join("%s_%s.png" % [subject, s[0]])
		root.get_texture().get_image().save_png(path)
		print("[v6] %s (%s)" % [path, clip])
		pivot.queue_free()
		await process_frame
	cam.queue_free()
	quit()


## The figure, facing its parent's -Z, feet at the origin.
func _subject(subject: String) -> Node3D:
	match subject:
		"v4_A", "v4_B", "v4_A_gear":
			var m := CharacterBuilder.build(CharacterAppearance.default_for("feminine" if subject == "v4_B" else "masculine"))
			if subject == "v4_A_gear":
				var worn := {}
				for id: String in RAGGED:
					var it := Item.new()
					it.gear_id = id
					it.slot_type = String(GearCatalog.item(id).get("slot", ""))
					it.rarity = Item.Rarity.FIELD_TESTED
					worn[it.slot_type] = it
				CharacterGear.apply(m, worn)
			return m
		"npc_hollis":
			return CharacterCatalog.instantiate_for("NPC_Bartender")
	var atlas := 1                                                # (synty_male_c<n>: the same figure on atlas n)
	if subject.begins_with("synty_male_c"):
		atlas = int(subject.get_slice("_c", 1))
		subject = subject.get_slice("_c", 0)
	var path := PREVIEW.path_join(subject + ".scn")
	if not ResourceLoader.exists(path):
		return null
	var m := (load(path) as PackedScene).instantiate() as Node3D
	if atlas > 1:
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			mi.set_surface_override_material(0, load(PREVIEW.path_join("synty_atlas_%02d.tres" % atlas)))
	m.rotation.y = PI                                             # (imports face +Z)
	var sk := m.get_node_or_null("%GeneralSkeleton")
	if sk:
		var posture := PostureModifier.new()                      # (as CharacterBuilder.build adds it)
		posture.name = "Posture"
		sk.add_child(posture)
	return m


func _studio() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.40, 0.42, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES              # (the outpost's ambient and tonemapper)
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -32, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 140, 0)
	fill.light_energy = 0.35
	stage.add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.33, 0.35, 0.38)
	fm.roughness = 1.0
	plane.material = fm
	floor_mesh.mesh = plane
	stage.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 30.0
	stage.add_child(cam)
	var aim := Vector3(0, 1.0, 0)
	cam.look_at_from_position(aim + Vector3(0, 0.2, 5.0), aim)
	cam.current = true
	return stage
