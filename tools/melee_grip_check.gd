extends SceneTree
## Melee grip check (windowed): creator-built characters (CharacterBuilder, both frames) holding a melee item by its
## catalog attach rule (attach.melee) in Idle, Walk, Run, Idle_Sword and three frames of Sword_Slash (wind-up,
## strike, follow-through), each seen from the character's right side (top row), from the front (middle row) and
## close on the palm side of the fist (bottom row: the fingers must curl over the shaft, which leaves the fist on the
## thumb / index side and below the little finger),
## plus the character creator's own preview (Soldier, Idle) per frame. Prints per pose where the shaft (Socket_Grip
## -> Socket_Tip) points in the character's frame, its angle to the forearm, how far Socket_Grip is from the centre
## of the curled fingers, and the item's length against the character's height; a pose whose shaft points backward
## (fwd < -0.25) or runs across the forearm in Idle / Walk / Run is flagged "BAD".
##   godot --path . --resolution 1920x1080 -s res://tools/melee_grip_check.gd -- <out_dir> [gear_id ...] [-- px py pz rx ry rz]
## Writes <out_dir>/<gear_id>_<frame_a|frame_b>.png and creator_scrap_baton_<frame>[_guard].png (the creator only for
## the Soldier's starter, scrap_baton). With an offset after a second "--", that replaces the catalog's melee offset.

const POSES := [["Idle", 0.5], ["Walk", 0.3], ["Run", 0.2], ["Idle_Sword", 0.5], ["Sword_Slash", -0.2],
	["Sword_Slash", -0.42], ["Sword_Slash", -0.62]]
const BODIES := {"masculine": "frame_a", "feminine": "frame_b"}
const FINGERS := ["Index", "Middle", "Ring", "Little"]
const HANGING := ["Idle", "Walk", "Run"]

var _views: Array = []      # [camera, model, holder, row: 0 side / 1 front / 2 fist]
var _snap: Dictionary = {}
var _bad := 0


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "melee_grip_check", ""):
		return
	var a := OS.get_cmdline_user_args()
	var out := a[0] if a.size() > 0 else "user://melee_grip_check"
	var ids: Array = []
	var offset = null
	var i := 1
	while i < a.size() and a[i] != "--":
		ids.append(a[i])
		i += 1
	if i + 6 < a.size():
		offset = GearCatalog.attach_offset({"position": [float(a[i + 1]), float(a[i + 2]), float(a[i + 3])],
				"rotation_degrees": [float(a[i + 4]), float(a[i + 5]), float(a[i + 6])]})
	if ids.is_empty():
		ids = ["scrap_baton", "loot_blade", "loot_battle_axe"]
	_run(out, ids, offset)


func _run(out: String, ids: Array, offset) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for gid: String in ids:
		for body: String in BODIES:
			await _sheet(gid, body, offset, out.path_join("%s_%s.png" % [gid, BODIES[body]]))
	if "scrap_baton" in ids and offset == null:
		for body: String in BODIES:
			await _creator(body, out.path_join("creator_scrap_baton_%s" % BODIES[body]))
	print("[melee] %d bad pose(s)" % _bad)
	quit(1 if _bad > 0 else 0)


func _sheet(gid: String, body: String, offset, path: String) -> void:
	_views.clear()
	_snap.clear()
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.055, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var size := Vector2(1920, 1080)
	var cw := (size.x - 20) / POSES.size()
	var ch := (size.y - 80) / 3
	var models: Array = []
	for i in POSES.size():
		var t := _clip_time(POSES[i][0], POSES[i][1])
		for row in 3:
			var vp_root := _pose(gid, body, POSES[i][0], t, offset, row, models)
			ui.add_child(_view(vp_root, Vector2(10 + i * cw, 60 + row * ch), Vector2(cw - 6, ch - 6)))
		var l := Label.new()
		l.text = "%s %.2fs" % [POSES[i][0], t]
		l.position = Vector2(14 + i * cw, 32)
		l.add_theme_font_size_override(&"font_size", 20)
		ui.add_child(l)
	var title := Label.new()
	title.text = "%s  %s   top: right side   middle: front   bottom: palm side of the fist" % [gid, CharacterParts.body_name(body)]
	title.position = Vector2(14, 4)
	title.add_theme_font_size_override(&"font_size", 22)
	ui.add_child(title)
	for m in models:
		var sk := (m[1] as Node3D).get_node("%GeneralSkeleton") as Skeleton3D
		sk.skeleton_updated.connect(func() -> void:
			if not sk.is_inside_tree():
				return
			var d := {}
			for b in sk.get_bone_count():
				d[sk.get_bone_name(b)] = sk.global_transform * sk.get_bone_global_pose(b)
			_snap[sk] = d)
	for i in 10:
		await process_frame
	for v in _views:
		var cam: Camera3D = v[0]
		var model: Node3D = v[1]
		var holder: Node3D = v[2]
		var grip := (model.find_child(GearCatalog.SOCKET_GRIP, true, false) as Node3D).global_position
		var tip_n := model.find_child("Socket_Tip", true, false) as Node3D
		var at := (grip + (tip_n.global_position if tip_n else grip)) * 0.5
		var fwd := holder.global_basis * Vector3(0, 0, -1)
		var right := holder.global_basis * Vector3(1, 0, 0)
		match v[3]:
			0: cam.global_position = at + right * 2.2 + Vector3.UP * 0.1
			1: cam.global_position = at + fwd * 2.2 + Vector3.UP * 0.1
			2:
				var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
				var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))).basis.orthonormalized()
				at = grip
				cam.global_position = at + hand.z * 0.42
				cam.near = 0.32           # clips the thigh a hanging fist rests against
				cam.look_at(at, hand.y)
				continue
		cam.look_at(at)
	for m in models:
		_report(gid, body, m[0], m[1], m[2])
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[melee] ", path)
	root.remove_child(ui)
	ui.queue_free()
	await process_frame


func _pose(gid: String, body: String, anim: String, t: float, offset, row: int, models: Array) -> Node3D:
	var model := CharacterBuilder.build(CharacterAppearance.default_for(body))
	var holder := Node3D.new()
	holder.add_child(model)
	var att := GearCatalog.attach(model, gid, "standard_issue", offset)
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
	_views.append([cam, model, holder, row])
	if row == 0:
		models.append([anim, model, att])
	return r


func _report(gid: String, body: String, anim: String, model: Node3D, att: Node3D) -> void:
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var g := (att.find_child(GearCatalog.SOCKET_GRIP, true, false) as Node3D).global_position
	var tip := (att.find_child("Socket_Tip", true, false) as Node3D).global_position
	var holder := model.get_parent() as Node3D
	var fwd := holder.global_basis * Vector3(0, 0, -1)
	var right := holder.global_basis * Vector3(1, 0, 0)
	var shaft := (tip - g).normalized()
	var forearm := (_bone(sk, "RightHand") - _bone(sk, "RightLowerArm")).normalized()
	var c := Vector3.ZERO
	for f in FINGERS:
		for seg in ["Proximal", "Intermediate", "Distal"]:
			c += _bone(sk, "Right%s%s" % [f, seg])
	c /= FINGERS.size() * 3
	var height := _bone(sk, "Head").y - holder.global_position.y
	var length := _item_length(att)
	var angle := rad_to_deg(shaft.angle_to(forearm))
	var bad := shaft.dot(fwd) < -0.25 or (anim in HANGING and absf(angle - 90.0) < 20.0 and shaft.dot(Vector3.UP) > -0.3)
	if bad:
		_bad += 1
	print("[melee] %-15s %-9s %-12s shaft fwd %+.2f up %+.2f right %+.2f  vs forearm %3.0f deg  grip->fist %.1f cm  length %.2f m (head bone %.2f m)%s" % [
		gid, BODIES[body], anim, shaft.dot(fwd), shaft.dot(Vector3.UP), shaft.dot(right), angle, (c - g).length() * 100.0,
		length, height, "  BAD" if bad else ""])


## The item's mesh extent along its shaft (world metres).
func _item_length(att: Node3D) -> float:
	var g := att.find_child(GearCatalog.SOCKET_GRIP, true, false) as Node3D
	var axis := (( att.find_child("Socket_Tip", true, false) as Node3D).global_position - g.global_position).normalized()
	var lo := INF
	var hi := -INF
	for mi: MeshInstance3D in att.find_children("*", "MeshInstance3D", true, false):
		for v in mi.mesh.get_faces():
			var d := axis.dot(mi.global_transform * v - g.global_position)
			lo = minf(lo, d)
			hi = maxf(hi, d)
	return hi - lo


## The creator scene itself: Soldier, `body`, zoomed to the whole figure: <base>_guard.png in the combat idle the
## creator plays when the class is picked, <base>.png back in Idle.
func _creator(body: String, base: String) -> void:
	CharacterStore.root = TestEnv.dir().path_join("characters")
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.set_body(body)
	creator.set_class("soldier")
	creator.set_zoom(3.6)
	await create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base + "_guard.png")
	print("[melee] ", base + "_guard.png")
	await create_timer(3.0).timeout     # past the combat idle, back in Idle
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(base + ".png")
	print("[melee] ", base + ".png")
	root.remove_child(creator)
	creator.free()
	await process_frame


func _clip_time(anim: String, t: float) -> float:
	if t >= 0.0:
		return t
	var lib := CharacterCatalog.animation_library()
	return -t * lib.get_animation(StringName(anim)).length if lib.has_animation(StringName(anim)) else 0.0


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
