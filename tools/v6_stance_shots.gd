extends SceneTree
## v6 stance review (windowed): tools/v6_stance_sheet.py lays the tiles out as
## assets/renders/characters/v6/STANCE_FIX.png.
## Run: godot --path . --resolution 700x900 -s res://tools/v6_stance_shots.gd [-- <tile_dir>]        the stance tiles
##      godot --path . --resolution 1920x1080 -s res://tools/v6_stance_shots.gd -- <tile_dir> game  the in-game shot
## Stance tiles: one figure per tile in the plain studio, front and side, at a LEVEL camera (hip height, no tilt):
##   preview   the Synty figure as the stage 1 evaluation showed it: the imported pack scene (needs the raw pack),
##             uniform scale, the SHARED library's Idle (v4's clips), no modifiers
##   before    the v6 body as the game built it before the fix: CharacterBuilder, the shared library's Idle
##   fixed     the v6 body as the game builds it now: CharacterBuilder, the v6 library's Idle (tools/build_v6_anim.gd)
## and prints each pose bone by bone (the upper arms' angle off straight down and how much of it is sideways, the
## forearms', the thighs', the toes, the hands' distance from the hip joints, the feet apart, the hips' height).
## game: the test outpost with the test character standing idle, from the game's own camera -> ingame.png.
## Tiles: <tile_dir>/<subject>_<front|side>.png (default assets/packs/synty/v6_work/stance, ignored).

const TestEnv := preload("res://tools/test_env.gd")
const PREVIEW := "res://assets/packs/synty/v6_work/preview/synty_male.scn"
const DIR := "res://assets/packs/synty/v6_work/stance"

var _stage: Node3D
var _cam: Camera3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var game := a.size() > 1 and a[1] == "game"
	if not TestEnv.start(self, "v6_stance_shots", "operator" if game else ""):
		return
	var dir := String(a[0]) if a.size() > 0 else DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if game:
		_game(dir)
	else:
		_run(dir)


func _game(dir: String) -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(14.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 240:                                  # (four seconds standing: the idle settled, the camera at rest)
		await physics_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join("ingame.png"))
	var sk := scene.get_node("TestPlayer3D").find_child("GeneralSkeleton", true, false) as Skeleton3D
	print("[stance] %-22s %s" % ["in-game player", describe(sk)])
	QuestLog.instance().reset()
	quit()


func _run(dir: String) -> void:
	_stage = _studio()
	_cam = _stage.get_node("Camera")
	var shared: AnimationLibrary = load(CharacterCatalog.ANIMATIONS)
	for kind in ["preview", "before", "fixed"]:
		if kind == "preview" and not ResourceLoader.exists(PREVIEW):
			push_error("[stance] FAIL no preview scene (the raw pack: tools/v6_synty_import.gd)")
			continue
		var m: Node3D
		if kind == "preview":
			m = (load(PREVIEW) as PackedScene).instantiate()
			m.rotation.y = PI
			m.scale = Vector3.ONE * (1.8 / 1.82)
		else:
			m = CharacterBuilder.build(CharacterAppearance.default_for("masculine"))
		var pivot := Node3D.new()
		_stage.add_child(pivot)
		pivot.add_child(m)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library() if kind == "fixed" else shared)
		ap.play(&"Idle")
		ap.seek(ap.current_animation_length * 0.3, true)
		ap.pause()
		await process_frame
		ap.seek(ap.current_animation_length * 0.3, true)
		for i in 6:
			await process_frame
		print("[stance] %-22s %s" % [kind, describe(m.get_node("%GeneralSkeleton"))])
		for v: Array in [["front", 0.0], ["side", 90.0]]:
			pivot.rotation.y = PI + deg_to_rad(-float(v[1]))
			for i in 6:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [kind, v[0]]))
		pivot.queue_free()
		await process_frame
	quit()


## The pose in a line (skeleton space: +X the character's left, +Z its front).
static func describe(sk: Skeleton3D) -> String:
	var p := func(b: String) -> Vector3: return sk.get_bone_global_pose(sk.find_bone(b)).origin
	var ua: Vector3 = (p.call("LeftLowerArm") - p.call("LeftUpperArm")).normalized()
	var fa: Vector3 = (p.call("LeftHand") - p.call("LeftLowerArm")).normalized()
	var th: Vector3 = (p.call("LeftLowerLeg") - p.call("LeftUpperLeg")).normalized()
	var foot := sk.get_bone_global_pose(sk.find_bone("LeftFoot")).basis
	var rest_foot := sk.get_bone_global_rest(sk.find_bone("LeftFoot")).basis
	var toe := (foot * rest_foot.inverse()) * Vector3(0, 0, 1)
	var head := sk.get_bone_global_pose(sk.find_bone("Head")).basis * sk.get_bone_global_rest(sk.find_bone("Head")).basis.inverse()
	return "upper arm %4.1f off down (out %4.1f, fwd %5.1f) | forearm %4.1f (out %4.1f, fwd %5.1f) | thigh %4.1f (out %4.1f) | toe-out %4.1f | hand %4.1f cm out from the hip joint, %4.1f cm fwd | feet %4.1f cm apart | hips %.3f | head pitch %4.1f" % [
		rad_to_deg(ua.angle_to(Vector3.DOWN)), rad_to_deg(asin(ua.x)), rad_to_deg(asin(ua.z)),
		rad_to_deg(fa.angle_to(Vector3.DOWN)), rad_to_deg(asin(fa.x)), rad_to_deg(asin(fa.z)),
		rad_to_deg(th.angle_to(Vector3.DOWN)), rad_to_deg(asin(th.x)), rad_to_deg(atan2(toe.x, toe.z)),
		(p.call("LeftHand").x - p.call("LeftUpperLeg").x) * 100.0, (p.call("LeftHand").z - p.call("Hips").z) * 100.0,
		(p.call("LeftFoot").x - p.call("RightFoot").x) * 100.0, p.call("Hips").y, rad_to_deg(head.get_euler().x)]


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
	var cam := Camera3D.new()
	cam.name = "Camera"
	cam.fov = 24.0
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.95, 6.2), Vector3(0, 0.95, 0))      # (level: at the hips' height, no tilt)
	cam.current = true
	return stage
