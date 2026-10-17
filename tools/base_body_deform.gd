extends SceneTree
## Base body deformation check (windowed): the bare v2 base bodies (CharacterBuilder, the default look of each frame,
## no gear) through the clips the game plays most, three key frames each (a quarter, half and three quarters through
## the clip), seen from the front (top row) and the character's right side (bottom row), framed on the hips so a
## moving clip (Roll, Death) stays in shot. Look for joints that collapse or twist (shoulders and deltoids, elbows,
## wrists, hips and glutes, knees, ankles) and for the neck parting from the head.
##   godot --path . --resolution 1920x1080 -s res://tools/base_body_deform.gd -- [out_dir] [muscle body_fat]
## Writes <out_dir>/<clip>_<frame_a|frame_b>.png (default out_dir: res://assets/renders/gear/base_body_v2_deform);
## with muscle / body_fat (-1..1) the bodies take those sliders (gear-fit and slider checks).

const CLIPS := ["Idle", "Walk", "Run", "Run_Shoot", "Gun_Shoot", "Sword_Slash", "Interact", "Roll", "Death"]
const KEYS := [0.25, 0.5, 0.75]
const BODIES := {"masculine": "frame_a", "feminine": "frame_b"}

var _views: Array = []      # [camera, model, row: 0 front / 1 side]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "res://assets/renders/gear/base_body_v2_deform"
	var sliders := Vector2(float(a[1]), float(a[2])) if a.size() > 2 else Vector2.ZERO
	var lib := CharacterCatalog.animation_library()
	var missing := CLIPS.filter(func(c: String) -> bool: return not lib.has_animation(StringName(c)))
	if not missing.is_empty():
		push_error("clips not in the library: %s (it has %s)" % [missing, lib.get_animation_list()])
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for clip: String in CLIPS:
		for body: String in BODIES:
			await _sheet(clip, body, sliders, out.path_join("%s_%s.png" % [clip.to_lower(), BODIES[body]]))
	quit(0)


func _sheet(clip: String, body: String, sliders: Vector2, path: String) -> void:
	_views.clear()
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.055, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var size := Vector2(1920, 1080)
	var cw := (size.x - 20) / KEYS.size()
	var ch := (size.y - 50) / 2
	var length := CharacterCatalog.animation_library().get_animation(StringName(clip)).length
	for i in KEYS.size():
		var t: float = KEYS[i] * length
		for row in 2:
			ui.add_child(_view(_pose(body, clip, t, row, sliders), Vector2(10 + i * cw, 44 + row * ch), Vector2(cw - 6, ch - 6)))
		var l := Label.new()
		l.text = "%.2fs" % t
		l.position = Vector2(14 + i * cw, 48)
		l.add_theme_font_size_override(&"font_size", 18)
		ui.add_child(l)
	var title := Label.new()
	title.text = "%s   %s%s   top: front   bottom: right side" % [clip, CharacterParts.body_name(body),
		"   muscle %+.1f  body fat %+.1f" % [sliders.x, sliders.y] if sliders != Vector2.ZERO else ""]
	title.position = Vector2(14, 8)
	title.add_theme_font_size_override(&"font_size", 22)
	ui.add_child(title)
	for i in 8:
		await process_frame
	for v in _views:
		var cam: Camera3D = v[0]
		var model: Node3D = v[1]
		var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
		var hips := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))).origin
		var at := Vector3(hips.x, hips.y + 0.05, hips.z)
		var fwd := model.global_basis.z.normalized()                  # (the character faces its local +Z)
		var right := model.global_basis.x.normalized() * -1.0
		cam.global_position = at + (fwd if v[2] == 0 else right) * 3.4 + Vector3.UP * 0.15
		cam.look_at(at)
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[deform] ", path)
	root.remove_child(ui)
	ui.queue_free()
	await process_frame


func _pose(body: String, clip: String, t: float, row: int, sliders: Vector2) -> Node3D:
	var app := CharacterAppearance.default_for(body)
	app.muscle = sliders.x
	app.body_fat = sliders.y
	var model := CharacterBuilder.build(app)
	var holder := Node3D.new()
	holder.add_child(model)
	var ap := AnimationPlayer.new()
	holder.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.ready.connect(func() -> void:
		ap.play(StringName(clip))
		ap.seek(t, true)
		ap.pause())
	var r := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	r.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-40, 30, 0)
	r.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.05
	r.add_child(cam)
	r.add_child(holder)
	_views.append([cam, model, row])
	return r


func _view(world_root: Node3D, pos: Vector2, size: Vector2) -> Control:
	var c := SubViewportContainer.new()
	c.stretch = true
	c.position = pos
	c.size = size
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	c.add_child(vp)
	vp.add_child(world_root)
	return c
