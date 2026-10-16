extends SceneTree
## Character creator check (headless): godot --headless --path . -s res://tools/verify_creator.gd
## Uses its own character store / saves (deleted afterwards). Checks:
##  - the part library: every outfit of both packs classified; excluded (fantasy) outfits have no part entries or files;
##    the creator's pickers and Randomize only ever reach "player" parts; nothing references assets/packs/
##  - create -> save -> load: the creator's look (parts, skin / hair / outfit tints), name rules, class, the starter
##    weapon in hand and the Corpsman's bracer, the class's combat idle on a class change
##  - in game: the played character's look on the player, its character sheet preview, the NPC women built from parts
##  - gear layering: a helmet on the Head bone hiding the hair, a vest replacing the torso, a pack on the back; taking
##    them off restores the creator's look
##  - character select: legacy save migration, delete, play
##  - no raw pack file is ever loaded (ResourceLoader cache)

const STORE := "user://verify_creator_characters"
const LEGACY := "user://verify_creator_legacy_save.json"

var _ok := true


func _initialize() -> void:
	CharacterStore.root = STORE
	_clean()
	_run()


func _check(cond: bool, what: String) -> void:
	print("[creator]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	print("[creator] ---- part library")
	var d := CharacterParts.data()
	var outfits: Array = d.outfits
	var excluded := outfits.filter(func(o: Dictionary) -> bool: return o.class == "excluded")
	var excluded_ids: Array = []
	for o: Dictionary in excluded:
		excluded_ids.append_array(o.parts)
	var leaked := excluded_ids.filter(func(id: String) -> bool:
		return CharacterParts.has_part(id) or ResourceLoader.exists("res://assets/characters/parts/%s/%s.scn" % [
			"masculine" if id.begins_with("m_") else "feminine", id]))
	var on_disk := 0
	for body in CharacterParts.body_types():
		on_disk += Array(DirAccess.get_files_at("res://assets/characters/parts/" + body)).filter(func(f: String) -> bool: return f.ends_with(".scn")).size()
	_check(outfits.size() == 21 and excluded.map(func(o: Dictionary) -> String: return o.outfit) == ["king", "medieval", "witch"]
			and leaked.is_empty() and on_disk == d.parts.size(),
		"21 outfits classified (%d player, %d npc_only, excluded: King, Medieval, Witch -- %d parts never converted); %d part files = the library" % [
			outfits.filter(func(o: Dictionary) -> bool: return o.class == "player").size(), outfits.filter(func(o: Dictionary) -> bool: return o.class == "npc_only").size(),
			excluded_ids.size(), on_disk])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bad := 0
	for i in 500:
		var a := CharacterAppearance.random(rng)
		bad += int(not a.is_valid(["player"]) or a.part_ids().any(func(id: String) -> bool: return CharacterParts.part(id).class != "player"))
	var picker_ok := true
	for body in CharacterParts.body_types():
		for slot in CharacterParts.SLOTS:
			for id in CharacterParts.parts_for(body, slot, ["player"]):
				picker_ok = picker_ok and CharacterParts.part(id).class == "player" and not excluded_ids.has(id)
	var npc := CharacterAppearance.from_outfit("masculine", "farmer")
	_check(bad == 0 and picker_ok and not npc.is_valid(["player"]) and npc.is_valid(["player", "npc_only"]),
		"500 randomized looks and every picker option: player parts only; an npc_only look (Farmer) isn't valid for a player")
	var refs := _pack_refs()
	_check(refs.is_empty(), "no committed scene / data file the game loads references assets/packs/ %s" % [refs])

	print("[creator] ---- create -> save -> load")
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.set_body("feminine")
	creator.cycle_part("head", 2)
	creator.cycle_part("torso", 3)
	creator.cycle_part("legs", -1)
	creator.cycle_part("feet", 1)
	creator.set_color("skin_tone", CharacterAppearance.SKIN_TONES[4])
	creator.set_color("hair_color", CharacterAppearance.HAIR_COLORS[7])
	creator.set_color("outfit_primary", Color(CharacterAppearance.OUTFIT_COLORS[1], 0.85))
	creator.set_color("outfit_accent", Color(0.9, 0.1, 0.2, 0.85))
	var app: CharacterAppearance = creator.appearance
	var names := {}
	for n in ["Al", "Thirteenletter", "Abcdefghijklmno", "R2D2", "Mara Lee", "Mara"]:
		creator.set_char_name(n)
		names[n] = CharacterStore.name_problem(n)
	_check(names["Al"] != "" and names["Thirteenletter"] == "" and names["Abcdefghijklmno"] != "" and names["R2D2"] != "" and names["Mara Lee"] != ""
			and names["Mara"] == "", "names: letters only, 3-14 long (%s)" % names)
	creator.set_class("operator")
	await process_frame
	creator.set_class("corpsman")
	await process_frame
	var anim: AnimationPlayer = creator._anim
	var model: Node3D = creator.model
	var dressed: bool = model.find_child("Held_scrap_injector", true, false) != null and model.find_child("CastEmitter", true, false) != null
	var combat_idle := String(anim.current_animation)
	await create_timer(2.8).timeout
	var back_idle := String(anim.current_animation)
	creator.set_class("soldier")
	await process_frame
	var baton: bool = creator.model.find_child("Held_baton", true, false) != null and creator.model.find_child("CastEmitter", true, false) == null
	_check(dressed and combat_idle == "Idle_Gun" and back_idle == "Idle" and baton,
		"class preview: Corpsman holds the Scrap Injector and wears the bracer, plays %s then %s; the Soldier holds the baton" % [combat_idle, back_idle])
	creator.set_char_name("Mara")
	creator.set_class("corpsman")
	var rec: Dictionary = creator.create(true)
	var dup: Dictionary = CharacterStore.create("mara", "operator", CharacterAppearance.default_for("masculine"))
	var npc_look: Dictionary = CharacterStore.create("Farmhand", "operator", CharacterAppearance.from_outfit("masculine", "farmer"))
	CharacterStore.root = STORE                    # (a fresh read from disk)
	var loaded := CharacterStore.get_record(String(rec.get("id", "")))
	var loaded_app := CharacterStore.appearance_of(loaded)
	var rebuilt := CharacterBuilder.build(loaded_app)
	var same_parts := CharacterParts.SLOTS.all(func(s: String) -> bool: return CharacterBuilder.shown_part(rebuilt, s) == String(app.get(s)))
	var tint_ok := _tint_of(rebuilt, "torso", "primary").is_equal_approx(app.outfit_primary) and _tint_of(rebuilt, "head", "hair").is_equal_approx(app.hair_color)
	_check(not rec.has("error") and loaded.name == "Mara" and loaded["class"] == "corpsman" and loaded_app.equals(app) and same_parts and tint_ok
			and dup.has("error") and npc_look.has("error"),
		"Create saves Mara (Corpsman); loaded back: the same parts and tints; 'mara' again is refused (%s), an npc_only look too (%s)" % [dup.get("error"), npc_look.get("error")])
	rebuilt.queue_free()
	root.remove_child(creator)
	creator.free()

	print("[creator] ---- in game")
	CharacterStore.play(String(rec.id))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var player = scene.get_node("TestPlayer3D")
	var pmodel := player.get_node("Visual/Model") as Node3D
	var p_app: CharacterAppearance = player.appearance
	_check(p_app != null and p_app.equals(app) and CharacterBuilder.shown_part(pmodel, "torso") == app.torso and player.stats.class_id == "corpsman"
			and pmodel.find_child("CastEmitter", true, false) != null and QuestLog.save_path == CharacterStore.save_path(String(rec.id)),
		"playing Mara: the player has her look, class and bracer; progress goes to her own save")
	var sheet = scene.get_node("CharacterSheet")
	sheet.toggle()
	await process_frame
	var prev: Node3D = sheet.preview_model()
	_check(prev != null and CharacterBuilder.appearance_of(prev) != null and CharacterBuilder.appearance_of(prev).equals(app),
		"the character sheet preview shows her look")
	sheet.toggle()
	var npcs: Dictionary = scene.get_node("Npcs").spawned
	var women := PackedStringArray()
	for id in ["NPC_Mira", "NPC_Iri", "NPC_Tamsin"]:
		var m: Node3D = npcs[id].get_node("Visual/Model") if npcs.has(id) else null
		var a := CharacterBuilder.appearance_of(m) if m else null
		if a and a.body_type == "feminine" and a.is_valid(["player", "npc_only"]) and not bool(CharacterCatalog.get_value(id, "placeholder", false)):
			women.append(id)
	_check(women.size() == 3, "Mira, Iri and Tamsin are built from women's parts, no longer placeholders (%s)" % ", ".join(women))

	print("[creator] ---- gear layering")
	var ql := QuestLog.instance()
	var hair0 := CharacterBuilder.hair_visible(pmodel)
	for g in [["salvager_helmet", "headgear"], ["field_vest", "chestplate"], ["field_pack", "back"]]:
		ql.gear.slots[g[1]] = Item.from_dict({"item_name": g[0], "gear_id": g[0], "slot_type": g[1]})
	ql.equipment_changed.emit()
	await process_frame
	var helmet := pmodel.find_child("Gear_headgear", true, false) as BoneAttachment3D
	var layered: bool = helmet != null and helmet.bone_name == "Head" and not CharacterBuilder.hair_visible(pmodel) \
		and CharacterBuilder.shown_part(pmodel, "torso") == "f_worker_torso" and CharacterBuilder.shown_part(pmodel, "back") == ""
	for slot in ["headgear", "chestplate", "back"]:
		ql.gear.slots[slot] = null
	ql.equipment_changed.emit()
	await process_frame
	var restored: bool = pmodel.find_child("Gear_headgear", true, false) == null and CharacterBuilder.hair_visible(pmodel) == hair0 \
		and CharacterParts.SLOTS.all(func(s: String) -> bool: return CharacterBuilder.shown_part(pmodel, s) == String(app.get(s)))
	var m_app := CharacterAppearance.default_for("masculine")
	var mm := CharacterBuilder.build(m_app)
	CharacterGear.apply(mm, {"back": Item.from_dict({"item_name": "p", "gear_id": "field_pack", "slot_type": "back"}),
		"chestplate": Item.from_dict({"item_name": "v", "gear_id": "field_vest", "slot_type": "chestplate"})})
	var m_layer := CharacterBuilder.shown_part(mm, "back") == "m_adventurer_back" and CharacterBuilder.shown_part(mm, "torso") == "m_worker_torso"
	CharacterGear.apply(mm, {})
	var m_restore := CharacterBuilder.shown_part(mm, "back") == "" and CharacterBuilder.shown_part(mm, "torso") == m_app.torso
	mm.free()
	_check(layered and restored and m_layer and m_restore and hair0,
		"helmet on the Head bone hides the hair, the vest replaces the torso, the pack goes on the back (Frame A; Frame B has none); unequipped: her own look again")
	scene.queue_free()
	await process_frame
	current_scene = null

	print("[creator] ---- character select")
	var f := FileAccess.open(LEGACY, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 4, "xp": PlayerStats.xp_for_level(3) + 10.0, "player_class": "soldier", "credits": 42}))
	f.close()
	var before := CharacterStore.list().size()
	var migrated_none := CharacterStore.migrate_legacy(LEGACY)        # characters exist: nothing to do
	for r: Dictionary in CharacterStore.list():
		CharacterStore.delete(String(r.id))
	var migrated := CharacterStore.migrate_legacy(LEGACY)
	var msave: Variant = JSON.parse_string(FileAccess.get_file_as_string(CharacterStore.save_path(String(migrated.get("id", "")))))
	_check(before == 1 and migrated_none.is_empty() and migrated.get("class", "") == "soldier" and int(migrated.get("level", 0)) == 3
			and msave is Dictionary and int(msave.get("credits", 0)) == 42,
		"the old test save becomes a character once (%s, level 3 Soldier, its progress copied)" % migrated.get("name", "-"))
	var second := CharacterStore.create("Oren", "operator", CharacterAppearance.default_for("masculine"))
	var select: Node = load("res://scenes/ui/character_select.tscn").instantiate()
	root.add_child(select)
	await process_frame
	var listed: int = select._list.get_child_count()
	select.select(String(second.id))
	select.ask_delete()
	var asked: bool = select._confirm.visible
	select.delete_selected()
	var gone := CharacterStore.get_record(String(second.id)).is_empty() and not FileAccess.file_exists(CharacterStore.save_path(String(second.id)))
	select.select(String(migrated.id))
	select.play(false)
	_check(listed == 2 and asked and gone and CharacterStore.active.get("id", "") == migrated.id and QuestLog.instance().credits == 42
			and ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/ui/character_select.tscn",
		"character select lists 2, Delete asks first and removes the character and its save, Play loads the chosen one's progress; it's the first screen")
	select.queue_free()
	await process_frame

	var cached := _pack_cached()
	_check(cached.is_empty(), "no raw pack file was loaded during any of this %s" % [cached])
	_clean()
	CharacterStore.active = {}
	print("[creator] all ok: ", _ok)
	quit()


func _tint_of(m: Node3D, slot: String, role: String) -> Color:
	var p := m.get_node("%GeneralSkeleton").get_node_or_null("Part_" + slot) as MeshInstance3D
	if p == null:
		return Color(0, 0, 0, -1)
	for i in p.get_surface_override_material_count():
		var mat := p.get_surface_override_material(i) as ShaderMaterial
		if mat and mat.get_meta(&"role", "") == role:
			return mat.get_shader_parameter("tint")
	return Color(0, 0, 0, -1)


## res:// paths into assets/packs/ in what the game loads: scenes, resources, data and the roster's scene / appearance.
func _pack_refs() -> Array:
	var out := []
	for path in _files("res://", ["tscn", "tres", "json", "cfg"]):
		if path.begins_with("res://tools") or path.begins_with("res://assets/packs") or path.begins_with("res://.godot"):
			continue
		var text := FileAccess.get_file_as_string(path)
		if path.ends_with("character_parts.json"):
			text = JSON.stringify((JSON.parse_string(text) as Dictionary).get("parts", {})) + JSON.stringify((JSON.parse_string(text) as Dictionary).body_types)
		elif path.ends_with("npc_roster.cfg"):
			text = "\n".join(Array(text.split("\n")).filter(func(l: String) -> bool: return not l.begins_with("source=")))
		if text.to_lower().contains("res://assets/packs"):
			out.append(path)
	for p in ["res://assets/characters/bodies", "res://assets/characters/models", "res://assets/characters/parts/masculine", "res://assets/characters/parts/feminine"]:
		for f in DirAccess.get_files_at(p):
			if f.ends_with(".scn") and Array(ResourceLoader.get_dependencies(p.path_join(f))).any(func(x: String) -> bool: return x.to_lower().contains("assets/packs")):
				out.append(p.path_join(f))
	return out


## Pack files in the resource cache (loaded by something).
func _pack_cached() -> Array:
	var out := []
	for path in _files("res://assets/packs", ["fbx", "gltf", "glb", "blend"]):
		if ResourceLoader.has_cached(path):
			out.append(path)
	return out


func _files(dir: String, exts: Array) -> Array:
	var out := []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	for f in da.get_files():
		if exts.has(f.get_extension().to_lower()):
			out.append(dir.path_join(f))
	for sub in da.get_directories():
		if sub.begins_with("."):
			continue
		out.append_array(_files(dir.path_join(sub), exts))
	return out


func _clean() -> void:
	for r: Dictionary in CharacterStore.list():
		CharacterStore.delete(String(r.id))
	if FileAccess.file_exists(LEGACY):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LEGACY))
