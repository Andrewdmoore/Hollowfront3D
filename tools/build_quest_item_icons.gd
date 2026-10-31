extends SceneTree
## Quest item icons (windowed: it renders): every data/quest_items.json item's world model
## (assets/props/quest_items/<id>.glb) seen three-quarters from above, framed as a 64 x 64 icon -- a dark rounded
## square with a warm glow behind the item and a quest-gold rim (QuestItems.icon(), the bags' quest row, the loot
## window, the quest log):
##   godot --path . --resolution 1280x720 -s res://tools/build_quest_item_icons.gd [-- <id> ...]
## Writes assets/icons/quest/<id>.png (run --import afterwards) and the sheet assets/renders/quest_items/icon_sheet.png
## (each icon at 2x with its name).

const OUT_DIR := "res://assets/icons/quest"
const SHEET := "res://assets/renders/quest_items/icon_sheet.png"
const SIZE := 64
const RENDER := 256
const INNER := 54
const GOLD := Color(1.0, 0.85, 0.4)

var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids: Array = OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = QuestItems.ids()
	_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHEET.get_base_dir()))
	var icons: Array[Image] = []
	for id: String in ids:
		var img := await _icon(id)
		img.save_png(ProjectSettings.globalize_path(OUT_DIR.path_join(id + ".png")))
		icons.append(img)
		print("[qicons] ", id)
	if OS.get_cmdline_user_args().is_empty():
		await _sheet(ids, icons)
	print("[qicons] %d icons" % icons.size())
	quit()


func _stage() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(RENDER, RENDER)
	_vp.transparent_bg = true
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	for l in [[Vector3(-40, 30, 0), 1.5, Color(1, 0.97, 0.92)], [Vector3(-10, 150, 0), 0.6, Color(0.6, 0.8, 1.0)],
			[Vector3(20, -120, 0), 0.5, Color(1, 1, 1)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		_vp.add_child(d)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.near = 0.01
	_cam.far = 20.0
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)


func _icon(id: String) -> Image:
	for c in _pivot.get_children():
		c.free()
	var model := QuestItems.instantiate(id)
	_pivot.add_child(model)
	_pivot.basis = Basis(Vector3.UP, deg_to_rad(145.0))          # (their fronts: Blender -Y, Godot +Z, to the camera)
	var dir := Vector3(0, -0.6, 1).normalized()            # three-quarters from above (they lie on the ground)
	_cam.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), -dir * 5.0)
	var inv := _cam.global_transform.affine_inverse()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for v in mi.mesh.get_faces():
			var p: Vector3 = inv * (mi.global_transform * v)
			lo = lo.min(p)
			hi = hi.max(p)
	_cam.global_position = _cam.global_transform * ((lo + hi) * 0.5) + _cam.global_basis.z * 5.0
	_cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.1
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := _vp.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	shot.resize(INNER, INNER, Image.INTERPOLATE_LANCZOS)
	var out := _frame()
	var off := (SIZE - INNER) / 2
	out.blend_rect(shot, Rect2i(0, 0, INNER, INNER), Vector2i(off, off))
	_rim(out)
	return out


## The dark rounded square with a warm glow in the middle.
func _frame() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var a := _inside(p, 0.0)
			if a <= 0.0:
				continue
			var r := p.distance_to(Vector2(SIZE * 0.5, SIZE * 0.45)) / (SIZE * 0.6)
			var c := Color(0.2, 0.16, 0.08).lerp(Color(0.05, 0.05, 0.055), clampf(r, 0.0, 1.0))
			c.a = a
			img.set_pixel(x, y, c)
	return img


## The quest-gold rim (2 px) over the frame's edge.
func _rim(img: Image) -> void:
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var edge := _inside(p, 0.0) - _inside(p, 2.0)
			if edge <= 0.0:
				continue
			var c := img.get_pixel(x, y).lerp(GOLD.darkened(0.15 * (p.y / SIZE)), edge)
			c.a = maxf(img.get_pixel(x, y).a, edge)
			img.set_pixel(x, y, c)


## Coverage of a rounded square inset by `inset` px at p (anti-aliased).
func _inside(p: Vector2, inset: float) -> float:
	var half := Vector2(SIZE, SIZE) * 0.5 - Vector2(inset, inset)
	var r := 10.0 - inset * 0.5
	var q := (p - Vector2(SIZE, SIZE) * 0.5).abs() - half + Vector2(r, r)
	var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
	return clampf(0.5 - d, 0.0, 1.0)


## Every icon at 2x on a dark sheet, its name under it, 8 to a row.
func _sheet(ids: Array, icons: Array[Image]) -> void:
	var cols := 8
	var cw := 200
	var ch := 170
	var rows := ceili(icons.size() / float(cols))
	var vp := SubViewport.new()
	vp.size = Vector2i(cols * cw, rows * ch + 60)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.075, 0.08)
	bg.size = Vector2(vp.size)
	vp.add_child(bg)
	var title := UIKit.label("QUEST ITEMS  ·  %d" % icons.size(), 28, GOLD, "head_bold")
	title.position = Vector2(20, 12)
	vp.add_child(title)
	for i in icons.size():
		var tr := TextureRect.new()
		var big := icons[i].duplicate() as Image
		big.resize(128, 128, Image.INTERPOLATE_NEAREST)
		tr.texture = ImageTexture.create_from_image(big)
		tr.position = Vector2((i % cols) * cw + (cw - 128) / 2.0, 60 + (i / cols) * ch)
		vp.add_child(tr)
		var l := UIKit.label(QuestItems.item_name(String(ids[i])), 15, UIKit.TEXT, "bold", HORIZONTAL_ALIGNMENT_CENTER)
		l.position = Vector2((i % cols) * cw, 60 + (i / cols) * ch + 132)
		l.size = Vector2(cw, 24)
		l.clip_text = true
		vp.add_child(l)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(ProjectSettings.globalize_path(SHEET))
	print("[qicons] sheet ", SHEET)
