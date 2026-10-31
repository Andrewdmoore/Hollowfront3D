extends SceneTree
## Clothing contact sheets (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- starter <out.png>
##       the base layer and the three class starter sets (Recon Rags, Recruit Fatigues, Field Scrubs, each with the
##       class's starter weapon and one starter outfit colour choice) on Frame A (top) and Frame B (bottom), front and back
##   godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- ragged <out.png>
##       the ragged levels 1-10 line worn whole (vest, leg guards, boots, gloves, pauldrons, helmet, a ragged weapon) in
##       the five rarities, Frame A (top) and Frame B (bottom)
##   godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- base <out.png>
##       the bare base bodies (underwear, front and back) and every mix of Chest / Legs / Boots gear over them, Frame A
##       (top) and Frame B (bottom): the regions must meet without gaps at the waist and ankles (and the neck, wrists)
##   godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- gearfit <out.png>
##       the gear fitted to the v2 base bodies: bare, each starter set and the ragged line whole, each region alone, mixes
##       across sets, on each frame's neutral body; a window-sized sheet per frame, Frame A above Frame B
##   godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- family <family id> <out.png>
##       a gear family (data/gear_catalog.json families) worn whole in the five rarities with its weapons in hand, and from
##       behind, on Frame A (top) and Frame B (bottom); under them every piece's icon in its five rarities
##       (assets/renders/gear/families/<family>.png)
## Every figure plays Idle.

const STARTER_COLORS := {"operator": [Color(0.3, 0.36, 0.42, 0.85), Color(0.72, 0.62, 0.45, 0.85)],
	"soldier": [Color(0.35, 0.4, 0.22, 0.0), Color(0.35, 0.4, 0.22, 0.0)],
	"corpsman": [Color(0.85, 0.84, 0.8, 0.0), Color(0.15, 0.45, 0.45, 0.85)]}
const RAGGED := {"chestplate": "scrap_plate_vest", "legs": "taped_leg_guards", "boots": "scrap_sole_boots",
	"gloves": "taped_scrap_gloves", "shoulders": "scrap_pauldrons", "headgear": "dented_scrap_helmet"}
const RAGGED_WEAPONS := ["taped_sidearm", "rebar_cosh", "patchwork_injector", "taped_sidearm", "rebar_cosh"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	_run.call_deferred(a[0] if a.size() > 0 else "starter", a[1] if a.size() > 1 else "user://clothing.png")


func _run(mode: String, out: String) -> void:
	var cells: Array = []        # [label, appearance, {slot: Item}, weapon gear id, tier, back view?]
	var args := OS.get_cmdline_user_args()
	if mode == "family":
		await _family(args[1], args[2] if args.size() > 2 else "user://family.png")
		quit()
		return
	if mode == "starter":
		for body in CharacterParts.body_types():
			for back in [false, true]:
				cells.append(["Base layer" + (" (back)" if back else ""), CharacterAppearance.default_for(body), {}, "", "", back])
				for cls in ["operator", "soldier", "corpsman"]:
					var app := CharacterAppearance.default_for(body)
					app.outfit_primary = STARTER_COLORS[cls][0]
					app.outfit_secondary = STARTER_COLORS[cls][1]
					var gear := {}
					for it in PlayerStats.starter_outfit(cls):
						gear[it.slot_type] = it
					var set_name := String(gear.chestplate.item_name).split(" ")[0] + " " + String(gear.chestplate.item_name).split(" ")[1]
					cells.append([set_name + (" (back)" if back else ""), app, gear,
						String(PlayerStats.class_table()[cls].starter_weapon.gear_id), "", back])
	elif mode == "base":
		var combos := [["Underwear", []], ["Underwear (back)", []], ["Chest", ["chestplate"]], ["Legs", ["legs"]], ["Boots", ["boots"]],
			["Chest + Legs", ["chestplate", "legs"]], ["Legs + Boots", ["legs", "boots"]], ["Chest + Boots", ["chestplate", "boots"]]]
		var sets := {"masculine": "soldier", "feminine": "corpsman"}
		for body in CharacterParts.body_types():
			var starter := {}
			for it in PlayerStats.starter_outfit(sets[body]):
				starter[it.slot_type] = it
			for combo: Array in combos:
				var gear := {}
				for slot: String in combo[1]:
					gear[slot] = starter[slot]
				cells.append([combo[0], CharacterAppearance.default_for(body), gear, "", "", String(combo[0]).ends_with("(back)")])
			# mixes across sets: a jacket over ragged leg guards and boots; Recon trousers (mid-shin on Frame B) over bare feet
			var item := func(id: String, slot: String) -> Item: return Item.from_dict({"item_name": id, "gear_id": id, "slot_type": slot})
			cells.append(["Recruit + ragged", CharacterAppearance.default_for(body), {"chestplate": item.call("recruit_fatigue_jacket", "chestplate"),
				"legs": item.call("taped_leg_guards", "legs"), "boots": item.call("scrap_sole_boots", "boots")}, "", "", false])
			cells.append(["Recon, bare feet", CharacterAppearance.default_for(body), {"chestplate": item.call("recon_rags_jacket", "chestplate"),
				"legs": item.call("recon_rags_trousers", "legs")}, "", "", false])
	elif mode == "gearfit":
		var item := func(id: String, slot: String) -> Item: return Item.from_dict({"item_name": id, "gear_id": id, "slot_type": slot})
		var sets := {}
		for cls in ["soldier", "corpsman", "operator"]:
			sets[cls] = {}
			for it in PlayerStats.starter_outfit(cls):
				sets[cls][it.slot_type] = it
		var ragged := {}
		for slot in RAGGED:
			ragged[slot] = item.call(RAGGED[slot], slot)
		var looks := [["Bare", {}], ["Recruit Fatigues", sets.soldier], ["Field Scrubs", sets.corpsman], ["Recon Rags", sets.operator],
			["Ragged line", ragged], ["Chest only", {"chestplate": sets.soldier.chestplate}], ["Legs only", {"legs": sets.corpsman.legs}],
			["Boots only", {"boots": sets.operator.boots}], ["Vest + gloves", {"chestplate": ragged.chestplate, "gloves": ragged.gloves,
			"shoulders": ragged.shoulders}], ["Mixed", {"chestplate": sets.operator.chestplate, "legs": ragged.legs, "boots": sets.corpsman.boots}]]
		for body in CharacterParts.body_types():
			for look: Array in looks:
				cells.append([String(look[0]), CharacterAppearance.default_for(body), look[1], "", "", false])
	else:
		for body in CharacterParts.body_types():
			var i := 0
			for tier in ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"]:
				var gear := {}
				for slot in RAGGED:
					gear[slot] = Item.from_dict({"item_name": RAGGED[slot], "gear_id": RAGGED[slot], "slot_type": slot, "rarity": tier})
				cells.append([GearCatalog.tier_name(tier), CharacterAppearance.default_for(body), gear, RAGGED_WEAPONS[i], tier, false])
				i += 1
	var cols: int = {"starter": 8, "base": 10, "gearfit": 5}.get(mode, 5)
	var title: String = {"starter": "Starter sets and base layer: Frame A (top), Frame B (bottom)",
		"base": "Bare base bodies and mixed gear (Recruit Fatigues on Frame A, Field Scrubs on Frame B): Frame A (top), Frame B (bottom)",
		"gearfit": "Gear on the v2 base bodies"}.get(mode,
		"Ragged line (levels 1-10) in five rarities: Frame A (top), Frame B (bottom)")
	if mode != "gearfit":
		(await _sheet(cells, cols, title)).save_png(out)
	else:                                   # one window-sized sheet per frame, stacked
		var half := cells.size() / 2
		var a: Image = await _sheet(cells.slice(0, half), cols, title + ": Frame A")
		var b: Image = await _sheet(cells.slice(half), cols, title + ": Frame B")
		var img := Image.create(a.get_width(), a.get_height() + b.get_height(), false, a.get_format())
		img.blit_rect(a, Rect2i(Vector2i.ZERO, a.get_size()), Vector2i.ZERO)
		img.blit_rect(b, Rect2i(Vector2i.ZERO, b.get_size()), Vector2i(0, a.get_height()))
		img.save_png(out)
	print("[clothing_sheet] ", out)
	quit()


## A gear family's sheet: the set worn whole in the five rarities with each of its weapons in turn, and from behind
## (Frame A, then Frame B), and under it every piece's icon in its five rarities.
func _family(fam: String, out: String) -> void:
	var f: Dictionary = GearCatalog.data().get("families", {}).get(fam, {})
	var armor: Dictionary = f.get("armor", {})
	var weapons: Array = (f.get("weapons", {}) as Dictionary).values()
	var cells: Array = []
	for body in CharacterParts.body_types():
		var i := 0
		for tier in ["standard_issue", "field_tested", "reclaimed", "prototype", "relic", "reclaimed"]:
			var gear := {}
			for slot: String in armor:
				gear[slot] = Item.from_dict({"item_name": armor[slot], "gear_id": armor[slot], "slot_type": slot, "rarity": tier})
			var back := i == 5
			cells.append([("%s (back)" % GearCatalog.tier_name(tier)) if back else GearCatalog.tier_name(tier), CharacterAppearance.default_for(body),
				gear, String(weapons[i % weapons.size()]) if not back else "", tier, back])
			i += 1
	var top: Image = await _sheet(cells, 6, "%s  ·  %s  ·  %s" % [String(f.get("name", fam)), String(f.get("source", "")), String(f.get("look", ""))])
	# the icon strip: every piece (armour, then weapons) in its five rarities, 2x
	var ids: Array = armor.values() + weapons
	var cell := 136
	var per_row := 2
	var rows := ceili(ids.size() / float(per_row))
	var strip := Image.create(top.get_width(), rows * (cell + 8) + 16, false, top.get_format())
	strip.fill(Color(0.06, 0.065, 0.07))
	for k in ids.size():
		var x0 := 20 + (k % per_row) * (top.get_width() / per_row)
		var y0 := 8 + (k / per_row) * (cell + 8)
		var j := 0
		for tier in GearCatalog.item(String(ids[k])).get("rarities", []):
			var path := "res://assets/icons/gear/%s_%s.png" % [ids[k], tier]
			if ResourceLoader.exists(path):
				var im := (load(path) as Texture2D).get_image()
				im.convert(top.get_format())
				im.resize(128, 128, Image.INTERPOLATE_NEAREST)
				strip.blit_rect(im, Rect2i(0, 0, 128, 128), Vector2i(x0 + j * cell, y0))
			j += 1
	var img := Image.create(top.get_width(), top.get_height() + strip.get_height(), false, top.get_format())
	img.blit_rect(top, Rect2i(Vector2i.ZERO, top.get_size()), Vector2i.ZERO)
	img.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i(0, top.get_height()))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path(out))
	print("[clothing_sheet] ", out)


## The cells as one window-sized sheet (the rendered image).
func _sheet(cells: Array, cols: int, title_text: String) -> Image:
	var rows := ceili(float(cells.size()) / cols)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.065, 0.07)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var title := Label.new()
	title.text = title_text
	title.position = Vector2(14, 4)
	title.add_theme_font_size_override(&"font_size", 22)
	ui.add_child(title)
	var win := Vector2(root.get_texture().get_size())
	var cw := (win.x - 20.0) / cols
	var ch := (win.y - 40.0) / rows
	for i in cells.size():
		var c: Array = cells[i]
		var pos := Vector2(10 + (i % cols) * cw, 36 + (i / cols) * ch)
		ui.add_child(_figure(c, pos, Vector2(cw - 6, ch - 6)))
		var l := Label.new()
		l.text = String(c[0])
		l.position = pos + Vector2(6, 2)
		l.add_theme_font_size_override(&"font_size", 17)
		ui.add_child(l)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	root.remove_child(ui)
	ui.queue_free()
	await process_frame
	return img


func _figure(c: Array, pos: Vector2, size: Vector2) -> Control:
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.position = pos
	cont.size = size
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	cont.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.14, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 25, 0)
	key.light_energy = 1.2
	vp.add_child(key)
	var model := CharacterBuilder.build(c[1])
	CharacterGear.apply(model, c[2])
	if String(c[3]) != "":
		GearCatalog.attach(model, String(c[3]), String(c[4]) if String(c[4]) != "" else "standard_issue")
	var holder := Node3D.new()
	holder.add_child(model)
	holder.rotation.y = 0.0 if c[5] else PI + 0.35        # (models face -Z, away from the camera)
	vp.add_child(holder)
	var ap := AnimationPlayer.new()
	holder.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.ready.connect(func() -> void:
		ap.play(&"Idle")
		ap.seek(0.6, true)
		ap.pause())
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.05, 4.0), Vector3(0, 0.92, 0))
	return cont
