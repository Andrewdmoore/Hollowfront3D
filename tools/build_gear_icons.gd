extends SceneTree
## Item icons (windowed: it renders): every gear catalog item with a model, in each of its rarities, rendered from the
## same angle per category and framed as a 64 x 64 inventory icon -- a dark rounded square tinted by the rarity, with a
## rarity-coloured rim:
##   godot --path . --resolution 1280x720 -s res://tools/build_gear_icons.gd [-- <gear_id> ...]
## Writes assets/icons/gear/<gear_id>_<tier>.png (GearCatalog.icon() loads them; run --import afterwards) and a contact
## sheet of all of them, assets/renders/gear/icons.png. Re-run after adding or rebuilding a gear model.
## Angles: weapons lie diagonally, the striking end / barrel to the top right, turned a little towards the camera;
## headgear is seen three-quarters from the front, a little from above.

const OUT_DIR := "res://assets/icons/gear"
const SHEET := "res://assets/renders/gear/icons.png"
const SIZE := 64
const RENDER := 256
## the model's area inside the frame (px of SIZE)
const INNER := 54
const RADIUS := 9.0

var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids: Array = OS.get_cmdline_user_args()
	if ids.is_empty():
		for id: String in GearCatalog.data().get("items", {}):
			if GearCatalog.has_model(id):
				ids.append(id)
	_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var icons: Array[Image] = []
	for id: String in ids:
		for tier: String in GearCatalog.item(id).get("rarities", ["standard_issue"]):
			var img := await _icon(id, tier)
			var path := OUT_DIR.path_join("%s_%s.png" % [id, tier])
			img.save_png(path)
			icons.append(img)
			print("[icons] ", path)
	_contact_sheet(icons, 5)
	print("[icons] %d icons, sheet %s" % [icons.size(), SHEET])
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


## The framed icon of `id` in `tier`.
func _icon(id: String, tier: String) -> Image:
	for c in _pivot.get_children():
		c.free()
	var model := GearCatalog.instantiate(id, tier)
	_pivot.add_child(model)
	# weapons: barrel / shaft (-Z) diagonally up-right, seen from their right side; headgear: three-quarter front
	if String(GearCatalog.item(id).get("category", "")) == "weapons":
		_pivot.basis = Basis(Vector3.RIGHT, deg_to_rad(38.0)) * Basis(Vector3.UP, deg_to_rad(-22.0))
		_cam.global_transform = Transform3D(Basis.looking_at(Vector3.LEFT, Vector3.UP), Vector3.RIGHT * 5.0)
	else:
		_pivot.basis = Basis(Vector3.UP, deg_to_rad(-35.0))
		var dir := Vector3(0, -0.35, 1).normalized()       # looking at the item's front (-Z) from above
		_cam.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), -dir * 5.0)
	# frame the model's bounds in the camera's view
	var inv := _cam.global_transform.affine_inverse()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for v in mi.mesh.get_faces():
			var p: Vector3 = inv * (mi.global_transform * v)
			lo = lo.min(p)
			hi = hi.max(p)
	var centre := _cam.global_transform * ((lo + hi) * 0.5)
	_cam.global_position = centre + _cam.global_basis.z * 5.0
	_cam.size = maxf(hi.x - lo.x, hi.y - lo.y) * 1.08
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := _vp.get_texture().get_image()
	shot.convert(Image.FORMAT_RGBA8)
	shot.resize(INNER, INNER, Image.INTERPOLATE_LANCZOS)
	var out := _frame(Item.RARITY_COLORS.get(Item.rarity_from(tier), Color.GRAY))
	var off := (SIZE - INNER) / 2
	out.blend_rect(shot, Rect2i(0, 0, INNER, INNER), Vector2i(off, off))
	_rim(out, Item.RARITY_COLORS.get(Item.rarity_from(tier), Color.GRAY))
	return out


## The icon plate: a dark rounded square, tinted by the rarity, lighter at the top.
func _frame(col: Color) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var a := _inside(x, y, 0.0)
			if a <= 0.0:
				continue
			var t := float(y) / SIZE
			var base := Color(0.045, 0.05, 0.055).lerp(col, lerpf(0.26, 0.1, t))
			var glow := clampf(1.0 - Vector2(x - SIZE * 0.5, y - SIZE * 0.42).length() / (SIZE * 0.55), 0.0, 1.0)
			base = base.lerp(col, glow * 0.16)
			img.set_pixel(x, y, Color(base, a))
	return img


## The rarity rim (2 px) and a dark outer edge, over the model so it overlaps nothing outside the plate.
func _rim(img: Image, col: Color) -> void:
	for y in SIZE:
		for x in SIZE:
			var outer := _inside(x, y, 0.0)
			if outer <= 0.0:
				continue
			var inner := _inside(x, y, 2.0)
			var ring := outer - inner
			if ring > 0.0:
				var edge := _inside(x, y, 0.8)
				var c := Color(0.02, 0.02, 0.025).lerp(col.lightened(0.1), edge)
				var p := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(p.lerp(c, ring), maxf(p.a, outer)))


## Coverage (0..1, antialiased) of pixel x, y by the rounded square inset by `inset` px.
func _inside(x: int, y: int, inset: float) -> float:
	var half := SIZE * 0.5 - inset
	var r := maxf(RADIUS - inset, 1.0)
	var q := (Vector2(x + 0.5, y + 0.5) - Vector2(SIZE, SIZE) * 0.5).abs() - Vector2(half - r, half - r)
	var d := q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - r
	return clampf(0.5 - d, 0.0, 1.0)


func _contact_sheet(icons: Array[Image], cols: int) -> void:
	var pad := 8
	var rows := ceili(float(icons.size()) / cols)
	var sheet := Image.create(cols * (SIZE + pad) + pad, rows * (SIZE + pad) + pad, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.09, 0.1, 0.11))
	for i in icons.size():
		sheet.blend_rect(icons[i], Rect2i(0, 0, SIZE, SIZE), Vector2i(pad + (i % cols) * (SIZE + pad), pad + (i / cols) * (SIZE + pad)))
	sheet.resize(sheet.get_width() * 2, sheet.get_height() * 2, Image.INTERPOLATE_NEAREST)
	sheet.save_png(SHEET)
