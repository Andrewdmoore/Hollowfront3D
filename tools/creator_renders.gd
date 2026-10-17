extends SceneTree
## Character creator renders (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- parts <out.png>
##       every "player" outfit of each body type, assembled from its parts (one row per body type), playing Idle
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- random <out.png> [seed]
##       6 randomized player characters (CharacterAppearance.random): 3 male, 3 female, name tags with their parts
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- gear <out.png>
##       gear layering per body type: as created, Hard Hat (bone, a buzz cut under it), Field Vest (replaces the torso),
##       Field Pack (back), all three
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- hair <out.png>
##       contact sheet: every hairstyle of both frames (the library, then the packs' originals), as made
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- beards <out.png>
##       contact sheet: every Frame A facial hair style (columns) on each face type (rows)
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- faces <out.png> [seed]
##       8 randomized player characters, head and shoulders, with their head pieces

const ROW_HEIGHT := 2.35

var _root: Node3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var mode := a[0] if a.size() > 0 else "parts"
	var out := a[1] if a.size() > 1 else "user://creator_render.png"
	_run(mode, out, int(a[2]) if a.size() > 2 else 7)


func _run(mode: String, out: String, rng_seed: int) -> void:
	if mode in ["hair", "beards", "faces"]:
		_heads(mode, out, rng_seed)
		return
	_root = Node3D.new()
	root.add_child(_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.075, 0.085)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_root.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 25, 0)
	key.light_energy = 1.4
	key.shadow_enabled = true
	_root.add_child(key)
	var rows: Array = []          # [[appearance, label], ...] per row
	var gear_sets := [[], ["hard_hat"], ["field_vest"], ["field_pack"], ["tactical_helmet", "field_vest", "field_pack"]]
	if mode == "gear":
		for body in CharacterParts.body_types():
			var row: Array = []
			for g: Array in gear_sets:
				row.append([CharacterAppearance.default_for(body), "+ " + ", ".join(g) if not g.is_empty() else "as created", g])
			rows.append(row)
	elif mode == "parts":
		for body in CharacterParts.body_types():
			var row: Array = []
			for outfit in CharacterParts.outfits_for(body, ["player"]):
				row.append([CharacterAppearance.from_outfit(body, outfit), "%s\n%s" % [outfit.capitalize(), CharacterParts.body_name(body)]])
			rows.append(row)
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = rng_seed
		var row: Array = []
		var per := {"masculine": 0, "feminine": 0}
		while row.size() < 6:                          # (3 male, 3 female)
			var app := CharacterAppearance.random(rng)
			if per[app.body_type] >= 3:
				continue
			per[app.body_type] += 1
			var parts := app.part_ids().map(func(id: String) -> String: return CharacterParts.display_name(id))
			row.append([app, "%s\n%s" % [CharacterParts.body_label(app.body_type), "\n".join(parts)]])
		rows.append(row)
	var widest := 0
	for row: Array in rows:
		widest = maxi(widest, row.size())
	var spacing := 1.05 if mode == "parts" else (1.6 if mode == "gear" else 1.4)
	for r in rows.size():
		var row: Array = rows[r]
		for i in row.size():
			var app: CharacterAppearance = row[i][0]
			var model := CharacterBuilder.build(app)
			if row[i].size() > 2:
				var eq := {}
				for gid: String in row[i][2]:
					var it := Item.from_dict({"item_name": gid, "gear_id": gid, "slot_type": GearCatalog.item(gid).slot})
					eq[it.slot_type] = it
				CharacterGear.apply(model, eq)
			var holder := Node3D.new()
			holder.position = Vector3((i - (row.size() - 1) * 0.5) * spacing, (rows.size() - 1 - r) * ROW_HEIGHT, 0)
			holder.rotation_degrees.y = 180.0 + 20.0        # models face -Z after build(): turn towards the camera
			holder.add_child(model)
			_root.add_child(holder)
			var ap := AnimationPlayer.new()
			holder.add_child(ap)
			ap.root_node = ap.get_path_to(model)
			ap.add_animation_library(&"", CharacterCatalog.animation_library())
			if not OS.get_cmdline_user_args().has("--still"):
				ap.play(&"Idle")
				ap.seek(0.3 + 0.17 * i, true)
			var tag := Label3D.new()
			tag.text = row[i][1]
			tag.font_size = 30 if mode == "parts" else 26
			tag.pixel_size = 0.0035
			tag.outline_size = 8
			tag.modulate = Color(0.95, 0.8, 0.45) if app.body_type == "masculine" else Color(0.55, 0.85, 0.95)
			tag.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			tag.position = holder.position + Vector3(0, -0.08, 0.4)
			_root.add_child(tag)
	var cam := Camera3D.new()
	cam.fov = 30.0
	_root.add_child(cam)
	var half_w := widest * spacing * 0.5 + 0.3
	var half_h := (rows.size() * ROW_HEIGHT + 0.2) * 0.5
	var t := tan(deg_to_rad(cam.fov * 0.5))
	var dist := maxf(half_w / (t * 16.0 / 9.0), half_h / t) + 0.6
	var mid_y := rows.size() * ROW_HEIGHT * 0.5 - 0.25
	cam.look_at_from_position(Vector3(0, mid_y, dist), Vector3(0, mid_y, 0))
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	root.get_texture().get_image().save_png(out)
	print("[creator] %s -> %s" % [mode, out])
	quit()


# ------------------------------------------------------------------ head sheets

func _stage() -> void:
	_root = Node3D.new()
	root.add_child(_root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.075, 0.085)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	_root.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 30, 0)
	key.light_energy = 1.35
	_root.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -140, 0)
	fill.light_color = Color(0.55, 0.75, 1.0)
	fill.light_energy = 0.5
	_root.add_child(fill)


## Head sheets: busts (the outfit hidden) on a grid, or a lineup of whole characters framed on the head and shoulders.
func _heads(mode: String, out: String, rng_seed: int) -> void:
	_stage()
	var cells: Array = []          # [appearance, label, row, col]
	var cols := 9
	if mode == "hair":
		var r := 0
		for body in CharacterParts.body_types():
			var ids := CharacterParts.parts_for(body, "hair", ["player"])
			ids.sort_custom(func(a: String, b: String) -> bool: return a.contains("_pack_") == false and b.contains("_pack_"))
			ids.push_front("")
			for i in ids.size():
				var app := CharacterAppearance.default_for(body)
				app.hair = ids[i]
				app.skin_tone = CharacterAppearance.SKIN_TONES[2 + (i % 3)]
				cells.append([app, CharacterParts.display_name(ids[i]) if ids[i] != "" else "Bald", r + i / cols, i % cols])
			r += ceili(ids.size() / float(cols))
		cols = 9
	elif mode == "beards":
		var body := "masculine"
		var faces := CharacterParts.parts_for(body, "head", ["player"])
		for r in faces.size():
			var styles := [""] + CharacterParts.parts_for(body, "facial_hair", ["player"], faces[r])
			cols = styles.size()
			for i in styles.size():
				var app := CharacterAppearance.default_for(body)
				app.set_face(faces[r])
				app.hair = CharacterParts.parts_for(body, "hair", ["player"]).filter(func(h: String) -> bool: return h.ends_with("short_crop"))[0]
				app.facial_hair = styles[i]
				app.hair_color = CharacterAppearance.HAIR_COLORS[[1, 2, 4][r % 3]]
				app.skin_tone = CharacterAppearance.SKIN_TONES[[1, 3, 5][r % 3]]
				var label := (CharacterParts.display_name(styles[i]) if styles[i] != "" else "Clean-Shaven")
				if i == 0:
					label = "%s face
%s" % [CharacterParts.display_name(faces[r]), label]
				cells.append([app, label, r, i])
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = rng_seed
		cols = 8
		for i in 8:
			var app := CharacterAppearance.random(rng)
			if i < 4:                   # a fair mix: the first half Frame A, the rest Frame B
				while app.body_type != CharacterParts.body_types()[0]:
					app = CharacterAppearance.random(rng)
			else:
				while app.body_type != CharacterParts.body_types()[1]:
					app = CharacterAppearance.random(rng)
			var bits := [CharacterParts.display_name(app.head) + " face"]
			for slot in ["hair", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing", "headwear"]:
				if String(app.get(slot)) != "" and slot != "brows":
					bits.append(CharacterParts.display_name(String(app.get(slot))))
			if app.hair == "":
				bits.insert(1, "Bald")
			cells.append([app, "
".join(bits), 0, i])
	var bust := mode != "faces"          # head sheets: the outfit hidden; faces: head, shoulders and torso
	var dx := 0.42 if bust else 0.5
	var dy := 0.62
	var rows := 0
	for c: Array in cells:
		rows = maxi(rows, int(c[2]) + 1)
	var count_cols := 0
	for c: Array in cells:
		count_cols = maxi(count_cols, int(c[3]) + 1)
	for c: Array in cells:
		var app: CharacterAppearance = c[0]
		var model := CharacterBuilder.build(app)
		CharacterBuilder.set_layers(model, {"torso": "", "legs": "", "feet": "", "back": ""} if bust else {"legs": "", "feet": ""}, [])
		var holder := Node3D.new()
		holder.position = Vector3((int(c[3]) - (count_cols - 1) * 0.5) * dx, -int(c[2]) * dy, -int(c[2]) * 0.01)
		holder.rotation_degrees.y = 180.0 + 24.0
		holder.add_child(model)
		_root.add_child(holder)
		var ap := AnimationPlayer.new()
		holder.add_child(ap)
		ap.root_node = ap.get_path_to(model)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(&"Idle")
		ap.seek(0.2, true)
		var tag := Label3D.new()
		tag.text = c[1]
		tag.font_size = 22 if bust else 24
		tag.pixel_size = 0.0016 if bust else 0.0019
		tag.outline_size = 7
		tag.modulate = Color(0.95, 0.8, 0.45) if app.body_type == "masculine" else Color(0.55, 0.85, 0.95)
		tag.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		tag.position = holder.position + Vector3(0, 1.43 if bust else 0.96, 0.3)
		_root.add_child(tag)
	var cam := Camera3D.new()
	_root.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	var w := count_cols * dx + 0.1
	var h := rows * dy
	cam.size = maxf(h + 0.08, w * 9.0 / 16.0)
	var cy := 1.58 - (rows - 1) * dy * 0.5 - 0.02 if bust else 1.36
	cam.look_at_from_position(Vector3(0, cy, 4.0), Vector3(0, cy, 0))
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	root.get_texture().get_image().save_png(out)
	print("[creator] %s -> %s (%d)" % [mode, out, cells.size()])
	quit()
