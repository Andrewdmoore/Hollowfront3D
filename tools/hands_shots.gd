extends SceneTree
## v7 hands + proportions review renders (windowed): tools/v7_sheet.py --hands lays them out as
## assets/renders/characters/v7/HANDS_PROPORTIONS.png.
## Run: godot --path . --resolution 600x900 -s res://tools/hands_shots.gd -- <set> <tag> [<tile_dir>]
##   body    the pack's Male_01, Scavenger_01 (Frame A) and Female_01 (Frame B) as the FBX ships them (raw/Characters.fbx: untouched, its own rest pose)
##           and both v7 frames as the game builds them, in Idle and Idle_Neutral -- front and side, the same camera,
##           every figure 1.80 m to the top of the head
##   hands   right-hand close-ups on the game's v7 Frame A / B: relaxed (Idle, Walk) and holding one weapon of each kind
##           in its own pose (rifle / pistol / injector: Idle_Gun; baton / blade / axe: Idle_Sword; rod: Idle)
## <tag> names the run (current / fixed): tiles go to <tile_dir>/<tag>/<name>.png (default
## assets/packs/synty/v7_work/tiles/hands).

const V7 := preload("res://tools/v7_lib.gd")
const TestEnv := preload("res://tools/test_env.gd")
## weapon kind -> [gear id, clip]
const WEAPONS := [["rifle", "scrap_pipe_rifle", "Idle_Gun"], ["pistol", "scrap_pistol", "Idle_Gun"],
	["injector", "scrap_injector", "Idle_Gun"], ["baton", "scrap_baton", "Idle_Sword"], ["blade", "loot_blade", "Idle_Sword"],
	["axe", "loot_battle_axe", "Idle_Sword"], ["rod", "rusty_fishing_rod", "Idle"]]

var _stage: Node3D
var _cam: Camera3D
var _dir := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var which := String(a[0]) if a.size() > 0 else "body"
	if not TestEnv.start(self, "hands_shots", ""):
		return
	CharacterParts.use_version("v7")
	_dir = (String(a[2]) if a.size() > 2 else "res://assets/packs/synty/v7_work/tiles/hands").path_join(String(a[1]) if a.size() > 1 else "current")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	_stage = _studio()
	_cam = _stage.get_node("Camera")
	match which:
		"body":
			for id: String in ["SM_Chr_ScifiWorlds_Male_01", "SM_Chr_ScifiWorlds_Scavenger_01", "SM_Chr_ScifiWorlds_Female_01"]:
				for v: Array in [["front", 0.0], ["side", 90.0]]:
					await _shot("orig_%s_%s" % [id.trim_prefix("SM_Chr_ScifiWorlds_"), v[0]], _raw_model(id), v[1], "", "body")
			for body: String in ["masculine", "feminine"]:
				for clip: String in ["Idle", "Idle_Neutral"]:
					for v: Array in [["front", 0.0], ["side", 90.0]]:
						await _shot("game_%s_%s_%s" % [body.left(1), clip, v[0]], CharacterBuilder.build(CharacterAppearance.default_for(body)), v[1], clip, "body")
		"hands":
			for body: String in ["masculine", "feminine"]:
				for clip: String in ["Idle", "Walk"]:
					await _shot("relaxed_%s_%s" % [body.left(1), clip], CharacterBuilder.build(CharacterAppearance.default_for(body)), 0.0, clip, "hand")
				for w: Array in WEAPONS:
					var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
					GearCatalog.attach(m, String(w[1]), "standard_issue")
					await _shot("grip_%s_%s" % [body.left(1), w[0]], m, 0.0, String(w[2]), "hand")
	quit()


## The pack character as the FBX ships it: the raw (not retargeted) import, its rest pose, the 01_A atlas, scaled so
## the top of its head is at 1.80 m.
func _raw_model(id: String) -> Node3D:
	var root_node := (load(V7.WORK + "/raw/Characters.fbx") as PackedScene).instantiate() as Node3D
	var want := String(V7.CHARACTERS[id][0])
	var top := 0.0
	for mi: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) != want:
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(V7.WORK + "/tex/PolygonScifiWorlds_Texture_01_A.png")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.roughness = 0.8
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, m)
		top = mi.mesh.get_aabb().end.y
	for ap in root_node.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	var holder := Node3D.new()
	holder.add_child(root_node)
	holder.set_meta(&"pack_top", top)
	return holder


func _shot(name: String, m: Node3D, turn: float, clip: String, view: String) -> void:
	var pivot := Node3D.new()
	_stage.add_child(pivot)
	pivot.add_child(m)
	var game := CharacterBuilder.appearance_of(m) != null
	# (the camera looks from +Z: the pack's own models face +Z, CharacterBuilder's are turned to face -Z)
	pivot.rotation.y = deg_to_rad(turn) + (PI if game else 0.0)
	if clip != "":
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(StringName(clip))
		ap.seek(ap.current_animation_length * 0.3, true)
		ap.pause()
		await process_frame
		ap.seek(ap.current_animation_length * 0.3, true)
	await process_frame
	if not game:
		_fit_raw(m)
	if view == "hand":
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
		var tip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightMiddleDistal")).origin
		var c := hand.lerp(tip, 0.5)
		_cam.fov = 30.0
		# from the character's right front, a little above (it faces +Z here: its right is -X)
		_cam.look_at_from_position(c + Vector3(-0.55, 0.15, 0.7), c)
	else:
		_cam.fov = 30.0
		_cam.look_at_from_position(Vector3(0, 1.0, 4.6), Vector3(0, 0.92, 0))
	for i in 8:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("[hands] %s" % name)
	pivot.queue_free()
	await process_frame


## Scales the raw pack model so its mesh top (in the scene, after the FBX's own node transforms) is 1.80 m.
func _fit_raw(holder: Node3D) -> void:
	var hi := -INF
	for mi: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var xf := holder.global_transform.affine_inverse() * mi.global_transform
		var box := xf * mi.mesh.get_aabb()
		hi = maxf(hi, box.end.y)
	if hi > 0.0:
		holder.scale = Vector3.ONE * (1.8 / hi)


func _studio() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.40, 0.42, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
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
	# a 10 cm grid of height marks behind the figures (hips / knee lines read against it)
	for i in 19:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0 if i % 5 == 0 else 1.6, 0.004, 0.004)
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.25, 0.27, 0.3)
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.material = mm
		bar.mesh = bm
		bar.position = Vector3(0, i * 0.1, -1.2)
		stage.add_child(bar)
	var cam := Camera3D.new()
	cam.name = "Camera"
	stage.add_child(cam)
	cam.current = true
	return stage
