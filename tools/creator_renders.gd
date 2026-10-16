extends SceneTree
## Character creator renders (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- parts <out.png>
##       every "player" outfit of each body type, assembled from its parts (one row per body type), playing Idle
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- random <out.png> [seed]
##       6 randomized player characters (CharacterAppearance.random), name tags with their parts
##   godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- gear <out.png>
##       gear layering per body type: as created, Salvager Helmet (bone, hides hair), Field Vest (replaces the torso),
##       Field Pack (back), all three

const ROW_HEIGHT := 2.35

var _root: Node3D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var mode := a[0] if a.size() > 0 else "parts"
	var out := a[1] if a.size() > 1 else "user://creator_render.png"
	_run(mode, out, int(a[2]) if a.size() > 2 else 7)


func _run(mode: String, out: String, rng_seed: int) -> void:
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
	var gear_sets := [[], ["salvager_helmet"], ["field_vest"], ["field_pack"], ["salvager_helmet", "field_vest", "field_pack"]]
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
		for i in 6:
			var app := CharacterAppearance.random(rng)
			var parts := app.part_ids().map(func(id: String) -> String: return CharacterParts.display_name(id))
			row.append([app, "%s\n%s" % [CharacterParts.body_name(app.body_type), "\n".join(parts)]])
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
