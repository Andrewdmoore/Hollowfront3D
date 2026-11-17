extends SceneTree
## "v6" stage 1 renders (windowed): characters built by CharacterBuilder from the v6 preview library (tools/v6_env.gd)
## and from the game's v4 library, one figure per tile in the same plain studio, camera and scale.
## Run: godot --path . --resolution 700x900 -s res://tools/v6_stage1_shots.gd -- <set> [<tile_dir>]
##   review   both frames, default looks, front / side / back / 3/4, v4 and v6; six creator combinations (the same look
##            in both libraries: v6's ids are v4's), full figure and head close-up   -> tools/v6_stage1_sheet.py
##   deform   v6, both frames: Idle, Walk, Run, the combat idles, an attack, casting, sitting, emotes
##   audit    v6: a head close-up of every head piece (hair also from behind), for judging the refit
## Tiles go to <tile_dir>/<set>/ (default assets/packs/synty/v6_work/tiles1, ignored).

const V6 := preload("res://tools/v6_env.gd")
const TestEnv := preload("res://tools/test_env.gd")
const BODIES := ["masculine", "feminine"]
const VIEWS := [["front", 0.0], ["side", 90.0], ["back", 180.0], ["q34", 40.0]]
## The six creator combinations: [body, seed]
const COMBOS := [["masculine", 11], ["masculine", 27], ["masculine", 42], ["feminine", 5], ["feminine", 18], ["feminine", 33]]
## [name, clip ("social/<x>": the emote library), moment, turn, mode]
const DEFORM := [
	["idle_front", "Idle", 0.3, 0.0, ""], ["idle_side", "Idle", 0.3, 90.0, ""], ["idle_back", "Idle", 0.3, 180.0, ""],
	["walk_side", "Walk", 0.25, 90.0, ""], ["walk_front", "Walk", 0.75, 0.0, ""],
	["run_side", "Run", 0.25, 90.0, ""], ["run_q34", "Run", 0.75, 40.0, ""],
	["combat_gun", "Idle_Gun", 0.3, -60.0, ""], ["combat_sword", "Idle_Sword", 0.3, -60.0, ""],
	["slash", "Sword_Slash", 0.5, 30.0, ""], ["shoot", "Gun_Shoot", 0.3, -60.0, ""], ["cast", "Interact", 0.45, 35.0, ""],
	["sit_side", "Idle", 0.3, 90.0, "sit"], ["sit_q34", "Idle", 0.3, 35.0, "sit"],
	["wave", "Wave", 0.5, 0.0, ""], ["dance_a", "@dance", 0.3, 20.0, ""], ["dance_b", "@dance", 0.65, -30.0, ""],
	["roll", "Roll", 0.45, 90.0, ""], ["death", "Death", 0.9, 60.0, ""],
]

var _stage: Node3D
var _cam: Camera3D
var _lib: AnimationLibrary
var _social: AnimationLibrary
var _dir := ""
var _worn: Array = []


func _initialize() -> void:
	if not TestEnv.start(self, "v6_stage1_shots", ""):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "review", a[1] if a.size() > 1 else "res://assets/packs/synty/v6_work/tiles1")


func _run(which: String, dir: String) -> void:
	_dir = dir.path_join(which)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	_stage = _studio()
	_cam = _stage.get_node("Camera")
	_lib = CharacterCatalog.animation_library()
	_social = load("res://assets/animations/social.res") if ResourceLoader.exists("res://assets/animations/social.res") else null
	match which:
		"review":
			for version in ["v4", "v6"]:
				V6.use(version)
				for body: String in BODIES:
					for v: Array in VIEWS:
						await _shot("%s_%s_%s" % [version, body, v[0]], CharacterAppearance.default_for(body), "Idle", 0.3, v[1], "body")
			for i in COMBOS.size():
				V6.use("v6")
				var look := V6.random_look(String(COMBOS[i][0]), int(COMBOS[i][1]))
				print("[v6] combo %d: %s" % [i, _describe(look)])
				for version in ["v4", "v6"]:
					V6.use(version)
					var mine := CharacterAppearance.from_dict(look.to_dict())
					if not mine.is_valid():
						push_error("[v6] FAIL combo %d is not a valid %s look" % [i, version])
					await _shot("combo%d_%s_body" % [i, version], mine, "Idle", 0.3, 25.0, "body")
					await _shot("combo%d_%s_head" % [i, version], mine, "Idle", 0.3, 25.0, "head")
		"deform":
			V6.use("v6")
			for body: String in BODIES:
				for d: Array in DEFORM:
					await _shot("%s_%s" % [body, d[0]], CharacterAppearance.default_for(body), String(d[1]), d[2], d[3], "body", String(d[4]))
		"gear":
			# every worn set on both frames (a quick look at the refit; tools/v6_stage2_shots.gd makes the review sheet)
			var sets := {}
			var cat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gear_catalog.json"))
			for fam: String in cat.families:
				if cat.families[fam] is Dictionary and cat.families[fam].has("armor"):
					sets[fam] = (cat.families[fam].armor as Dictionary).values()
			sets["recruit"] = ["recruit_fatigue_jacket", "recruit_fatigue_trousers", "recruit_boots"]
			sets["scrubs"] = ["field_scrubs_smock", "field_scrubs_cargo_pants", "field_scrubs_boots"]
			sets["recon"] = ["recon_rags_jacket", "recon_rags_trousers", "recon_rags_wraps"]
			for version in (["v6", "v4"] if OS.get_cmdline_user_args().has("both") else ["v6"]):
				V6.use(version)
				for body: String in BODIES:
					for set_id: String in sets:
						for v: Array in [["f", 25.0], ["b", 205.0]]:
							_worn = sets[set_id]
							await _shot("%s_%s_%s_%s" % [version, body, set_id, v[0]], CharacterAppearance.default_for(body), "Idle", 0.3, v[1], "body")
			_worn = []
		"audit":
			V6.use("v6")
			for body: String in BODIES:
				var p := body.left(1)
				for slot in ["hair", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing"]:
					for id in CharacterParts.parts_for(body, slot):
						var look := CharacterAppearance.default_for(body)
						if slot != "hair":
							look.hair = "%s_hair_buzz" % p
						look.set(slot, id)
						var angles := [["f", 25.0], ["s", 90.0], ["b", 155.0]] if slot == "hair" else [["f", 0.0], ["q", 40.0]]
						for ang: Array in angles:
							await _shot("%s_%s_%s" % [slot, id, ang[0]], look, "Idle", 0.3, ang[1], "head")
				await _shot("bald_%s_f" % p, _bald(body), "Idle", 0.3, 0.0, "head")
				await _shot("bald_%s_q" % p, _bald(body), "Idle", 0.3, 40.0, "head")
				await _shot("bald_%s_s" % p, _bald(body), "Idle", 0.3, 90.0, "head")
				await _shot("bald_%s_b" % p, _bald(body), "Idle", 0.3, 180.0, "head")
	V6.use("v4")
	quit()


func _bald(body: String) -> CharacterAppearance:
	var look := CharacterAppearance.default_for(body)
	look.hair = ""
	look.brows = ""
	return look


func _describe(a: CharacterAppearance) -> String:
	var bits := []
	for slot in CharacterParts.HEAD_SLOTS:
		if String(a.get(slot)) != "":
			bits.append(String(a.get(slot)))
	return ", ".join(bits)


func _shot(name: String, look: CharacterAppearance, clip: String, moment: float, turn: float, view: String, mode := "") -> void:
	var pivot := Node3D.new()
	_stage.add_child(pivot)
	var m := CharacterBuilder.build(look)
	pivot.add_child(m)
	if not _worn.is_empty():
		var worn := {}
		for id: String in _worn:
			var it := Item.new()
			it.gear_id = id
			it.slot_type = String(GearCatalog.item(id).get("slot", ""))
			it.rarity = Item.Rarity.FIELD_TESTED
			worn[it.slot_type] = it
		CharacterGear.apply(m, worn)
	pivot.rotation.y = PI + deg_to_rad(-turn)                    # (the model faces its pivot's -Z: turned to the camera)
	if clip == "@dance":
		clip = "Idle"
		if _social:
			var names := Array(_social.get_animation_list())
			names.sort()
			for nm: StringName in names:
				if String(nm).begins_with("Dance"):
					clip = "social/" + String(nm)
					break
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = ap.get_path_to(m)
	ap.add_animation_library(&"", _lib)
	if _social:
		ap.add_animation_library(&"social", _social)
	ap.play(StringName(clip))
	ap.seek(ap.current_animation_length * moment, true)
	ap.pause()
	var posture := PostureModifier.of(m)
	if posture:
		posture.influence = 0.6 if mode == "sit" else 1.0 if clip in ["Idle", "Walk", "Run"] else PostureModifier.COMBAT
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
	await process_frame                                           # (a run's first player doesn't pose every bone on its
	ap.seek(ap.current_animation_length * moment, true)           # first seek: seek again once it has processed)
	if view == "head":
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		await process_frame
		var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin + Vector3(0, 0.09, 0)
		_cam.fov = 20.0
		_cam.look_at_from_position(head + Vector3(0, 0.03, 2.5), head)
	else:
		_cam.fov = 30.0
		_cam.look_at_from_position(Vector3(0, 1.2, 5.0), Vector3(0, 1.0, 0))
	for i in 10:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("[v6] %s (%s)" % [name, clip])
	pivot.queue_free()
	await process_frame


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
	stage.add_child(cam)
	cam.current = true
	return stage
