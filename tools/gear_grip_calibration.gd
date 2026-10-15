extends SceneTree
## Weapon grip calibration: the player model holding a gear item in the gun poses (Idle_Gun, Gun_Shoot, Run_Shoot)
## and the plain ones (Idle, Walk), each from the character's right side (top row) and close on the palm from in
## front, below and inside (bottom row), plus per-pose numbers: how far the item's Socket_Grip is from the centre of the curled right fingers, how
## far each finger joint is from the handle axis (fingers wrapped round the grip = a few cm), and where the barrel
## (Socket_Grip -Z) points in the character's frame (forward / up / right).
## The offset is the catalog's attach rule (data/gear_catalog.json attach.weapon) unless one is given after the out path:
##   godot --path . --resolution 1920x1080 -s res://tools/gear_grip_calibration.gd -- <gear_id> <out.png> [px py pz rx ry rz]

const POSES := [["Idle_Gun", 0.5], ["Gun_Shoot", 0.0], ["Run_Shoot", 0.0], ["Idle", 0.5], ["Walk", 0.3]]
const FINGERS := ["Index", "Middle", "Ring", "Little"]

var _views: Array = []      # [camera, model, holder, side?]
## skeleton -> {bone name: global position} captured on skeleton_updated (the pose with HandGrip's fist applied)
var _snap: Dictionary = {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var gear_id := a[0] if a.size() > 0 else "scrap_pistol"
	var out := a[1] if a.size() > 1 else "user://grip_calibration.png"
	var offset = null
	if a.size() >= 8:
		offset = GearCatalog.attach_offset({"position": [float(a[2]), float(a[3]), float(a[4])],
				"rotation_degrees": [float(a[5]), float(a[6]), float(a[7])]})
	_run(gear_id, out, offset)


func _run(gear_id: String, out: String, offset) -> void:
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.055, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var size := Vector2(1920, 1080)
	var cw := (size.x - 20) / POSES.size()
	var ch := (size.y - 60) / 2
	var models: Array = []
	for i in POSES.size():
		for row in 2:
			var vp_root := _pose(gear_id, POSES[i][0], POSES[i][1], offset, row == 0, models)
			ui.add_child(_view(vp_root, Vector2(10 + i * cw, 40 + row * ch), Vector2(cw - 6, ch - 6)))
		var l := Label.new()
		l.text = POSES[i][0]
		l.position = Vector2(14 + i * cw, 8)
		l.add_theme_font_size_override(&"font_size", 22)
		ui.add_child(l)
	for m in models:
		var sk := (m[1] as Node3D).get_node("%GeneralSkeleton") as Skeleton3D
		sk.skeleton_updated.connect(func() -> void:
			var d := {}
			for b in sk.get_bone_count():
				d[sk.get_bone_name(b)] = sk.global_transform * sk.get_bone_global_pose(b)
			_snap[sk] = d)
	for i in 10:
		await process_frame
	for v in _views:
		var cam: Camera3D = v[0]
		var holder: Node3D = v[2]
		var at := _bone(((v[1] as Node3D).get_node("%GeneralSkeleton") as Skeleton3D), "RightHand")
		if not v[3]:
			at = (v[1] as Node3D).find_child(GearCatalog.SOCKET_GRIP, true, false).global_position
		var fwd := holder.global_basis * Vector3(0, 0, -1)
		var right := holder.global_basis * Vector3(1, 0, 0)
		cam.global_position = at + (right * 0.75 + fwd * 0.05 + Vector3.UP * 0.05 if v[3] else fwd * 0.3 - right * 0.28 - Vector3.UP * 0.12)
		cam.look_at(at)
	for m in models:
		_report(m[0], m[1], m[2], gear_id)
	_solve(models)
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("[grip] ", out)
	quit()


## The player model in `anim` at `t` holding the item; registers the camera to aim once posed.
func _pose(gear_id: String, anim: String, t: float, offset, side: bool, models: Array) -> Node3D:
	var model := CharacterCatalog.instantiate_model(CharacterCatalog.model_for("player"))
	var holder := Node3D.new()
	holder.add_child(model)
	var att := GearCatalog.attach(model, gear_id, "standard_issue", offset)
	var ap := AnimationPlayer.new()
	holder.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.ready.connect(func() -> void:
		ap.play(StringName(anim))
		ap.seek(t, true)
		ap.pause())
	var r := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.65)
	var we := WorldEnvironment.new()
	we.environment = env
	r.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, 40, 0)
	r.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.01
	r.add_child(cam)
	r.add_child(holder)
	_views.append([cam, model, holder, side])
	if side:
		models.append([anim, model, att])
	return r


func _report(anim: String, model: Node3D, att: Node3D, gear_id: String) -> void:
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var grip := att.find_child(GearCatalog.SOCKET_GRIP, true, false) as Node3D
	var g := grip.global_transform
	var holder := model.get_parent() as Node3D
	var fwd := holder.global_basis * Vector3(0, 0, -1)
	var right := holder.global_basis * Vector3(1, 0, 0)
	var joints: Array[Vector3] = []
	for f in FINGERS:
		for seg in ["Intermediate", "Distal"]:
			joints.append(_bone(sk, "Right%s%s" % [f, seg]))
	joints.append(_bone(sk, "RightThumbDistal"))
	var c := Vector3.ZERO
	for j in joints:
		c += j
	c /= joints.size()
	var axis := g.basis.y.normalized()      # the handle runs roughly along the grip's up axis
	var radii: Array[String] = []
	for j in joints:
		var d: Vector3 = j - g.origin
		radii.append("%.0f" % ((d - axis * d.dot(axis)).length() * 100.0))
	var barrel := (-g.basis.z).normalized()
	print("[grip] %-10s grip->finger centre %.1f cm (along handle %+.1f)  finger radii cm %s  barrel fwd %+.2f up %+.2f right %+.2f" % [
		anim, (c - g.origin).length() * 100.0, (c - g.origin).dot(axis) * 100.0, " ".join(radii),
		barrel.dot(fwd), barrel.dot(Vector3.UP), barrel.dot(right)])


## Prints a suggested offset in RightHand space from the gun poses: the grip at the centre of the curled fingers,
## the barrel along the character's forward and the grip's up along world up (averaged over the shooting poses).
func _solve(models: Array) -> void:
	var centre := Vector3.ZERO
	var fwd_b := Vector3.ZERO
	var up_b := Vector3.ZERO
	var knuckle_b := Vector3.ZERO
	var n := 0
	for m in models:
		if not String(m[0]) in ["Idle_Gun", "Gun_Shoot", "Run_Shoot"]:
			continue
		var model: Node3D = m[1]
		var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
		var hand: Transform3D = _snap[sk]["RightHand"]
		var inv := hand.affine_inverse()
		var c := Vector3.ZERO
		for f in FINGERS:
			for seg in ["Proximal", "Intermediate", "Distal"]:
				c += _bone(sk, "Right%s%s" % [f, seg])
		c /= FINGERS.size() * 3
		centre += inv * c
		knuckle_b += inv.basis * (_bone(sk, "RightIndexProximal") - _bone(sk, "RightLittleProximal")).normalized()
		if String(m[0]) != "Idle_Gun":
			var holder := model.get_parent() as Node3D
			fwd_b += inv.basis * (holder.global_basis * Vector3(0, 0, -1))
			up_b += inv.basis * Vector3.UP
		n += 1
	centre /= n
	var y := up_b.normalized()
	var z := -(fwd_b - y * fwd_b.dot(y)).normalized()
	var b := Basis(y.cross(z), y, z).orthonormalized()
	var e := b.get_euler() * (180.0 / PI)
	print("[grip] solve: fist centre (bone space) %s  knuckle line %s  aim -> rotation_degrees [%.1f, %.1f, %.1f], knuckle vs up %.0f deg" % [
		centre, knuckle_b.normalized(), e.x, e.y, e.z, rad_to_deg(knuckle_b.normalized().angle_to(y))])
	print("[grip] solve args: %.4f %.4f %.4f %.1f %.1f %.1f" % [centre.x, centre.y, centre.z, e.x, e.y, e.z])


func _bone(sk: Skeleton3D, n: String) -> Vector3:
	if _snap.has(sk):
		return (_snap[sk][n] as Transform3D).origin
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin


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
