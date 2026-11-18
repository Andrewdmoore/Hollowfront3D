extends SceneTree
## Character creator check (headless): godot --headless --path . -s res://tools/verify_creator.gd [-- seams]
## (-- seams: only the region seam check)
## Uses its own character store / saves (deleted afterwards). Checks:
##  - the part library: every outfit of both packs classified; excluded (fantasy) outfits have no part entries or files;
##    the creator's pickers and Randomize only ever reach "player" parts; nothing references assets/packs/
##  - the head library: bald faces (no hair left on them), the hairstyle library on both frames (+ the packs' own),
##    Frame A's facial hair, brows, scars, eyewear (the implant's glowing lens), face paint, piercings; headwear for
##    NPC looks only (the creator offers none; old characters lose theirs);
##    face-fitted pieces exist for every face type and follow the face when it changes; the old outfit heads map onto
##    pieces (old saves load)
##  - tints: facial hair / brows follow the hair colour unless given their own, the eye colour (and the implant's
##    glow)
##  - create -> save -> load: the creator's look (parts, skin / hair / outfit tints), name rules, class, the starter
##    weapon in hand and the Corpsman's bracer, the class's combat idle on a class change
##  - in game: the played character's look on the player, its character sheet preview, the NPC women built from parts
##  - headgear items (the packs' hats and helmets in the gear library): catalogued in five rarities with their hide
##    rules, dropped by LootGenerator with their own stats, the old Salvager Helmet saved as the Tactical Helmet
##  - gear layering: a hard hat on the Head bone (a buzz cut under it), a vest replacing the torso, a pack on the back;
##    taking them off restores the creator's look; a tactical helmet hides the face and the beard, a headset nothing
##  - clothing is gear: the creator offers no outfit parts (body only: frame, face, hair, beard, brows, details, colours,
##    the starter outfit colours); a player look wears the base layer (undersuit, basic boots, both frames);
##    each class starts in its recruit set (Chest / Legs / Boots items, fitted to both frames, tinted by the starter
##    colours); the ragged levels 1-10 line (6 armour pieces + 3 class weapons, 5 rarities, scrappy: trim tint, no glow)
##    drops at levels 1-10 only; characters made with creator outfits are migrated (base layer, starter set)
##  - the v2 base bodies: the game's base parts are the v2 sculpt (skinned on the shared skeleton, Frame B's thighs on
##    its Hips like Frame A's, painted shading, the faces' skin); one neutral body per frame: no body sliders, no shape
##    keys on any body or gear part, looks and characters saved with slider values load and save back neutral; every
##    torso / legs / feet / gloves piece meets its neighbours and the faces with no gap and no skin through the gear at
##    the waist, ankles, wrists and neck
##  - head pieces: every face type's nose stands out, no mouth (the clean no-mouth style), the skin under the jaw
##    shades like the neck;
##    no light leaks between the head pieces (every face type x every hairstyle and fitted piece, 8 views); the creator
##    shows the body types as male / female icon buttons, never "Frame A / B"
##  - character select: legacy save migration, delete, play; the title screen before it
##  - no raw pack file is ever loaded (ResourceLoader cache)

## The body version under test (CharacterParts.version(): the project's switch): a few checks are about how v4's
## bodies were made (painted shading, the jaw's blended normals, where its part files live) and differ on v6.
var V6 := CharacterParts.version() == "v6"
## v7 (POLYGON Sci-Fi Worlds, docs/V7_CREATOR.md): a basic creator -- one human face per frame (the pack's), the pack's
## 8 hairstyles and 4 beards, its brows, our face details refitted to that face; the base layer is a worn undersuit (fixed
## colours), the pack's outfits are NPC looks and gear. Old ids pass through the library's migrate map (_id()).
var V7 := CharacterParts.version() == "v7"
## Built on the Synty rig (v6, v7): flat-shaded figures, no painted shading, no blended jaw.
var SYNTY := V6 or V7
const STORE := "user://test_runs/verify_creator/characters"
const LEGACY := "user://test_runs/verify_creator/legacy_save.json"

var _ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_creator", ""):
		return
	CharacterStore.root = STORE
	_clean()
	_run()


## The held melee weapon's shaft (Socket_Grip -> Socket_Tip) in the model's frame: (forward, up, right).
func _shaft(model: Node3D) -> Vector3:
	var g := (model.find_child("Socket_Grip", true, false) as Node3D).global_position
	var d := ((model.find_child("Socket_Tip", true, false) as Node3D).global_position - g).normalized()
	var b := (model.get_parent() as Node3D).global_basis.orthonormalized()
	return Vector3(d.dot(-b.z), d.dot(b.y), d.dot(b.x))


## An id as the library in use knows it (v7 replaced v4's styles: its migrate map).
func _id(id: String) -> String:
	return CharacterParts.migrated(id)


## Ids of the parts gear items wear (region parts in the gear catalog, this library's), for the seam checks.
func _gear_part_ids() -> Dictionary:
	var out := {}
	for gid: String in GearCatalog.data().get("items", {}):
		var att: Dictionary = GearCatalog.item(gid).get("attach", {})
		if String(att.get("type", "")) == "region":
			for b: String in att.get("parts", {}):
				var pid := _id(String(att.parts[b]))
				if CharacterParts.has_part(pid):
					out[pid] = true
	return out


func _check(cond: bool, what: String) -> void:
	print("[creator]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	if OS.get_cmdline_user_args().has("seams"):        # (-- seams: only the region seams, a quick re-check after a refit)
		var seams := _seams()
		for sm in seams:
			print("[creator]     ", sm)
		_check(seams.is_empty(), "every torso / legs / feet / gloves piece meets its neighbours and every face (%d seams)" % seams.size())
		print("[creator] all ok: ", _ok)
		quit()
		return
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
		# (v4: the named NPCs' own gear is in npc/, tools/blender/gear/build_npc_gear.py; v6 keeps every part in one folder)
		for dir in (["res://assets/characters/v6/"] if V6 else ["res://assets/characters/v7/"] if V7 else ["res://assets/characters/parts/", "res://assets/characters/appearance/",
				"res://assets/characters/clothing/", "res://assets/characters/npc/"]):
			on_disk += Array(DirAccess.get_files_at(dir + body)).filter(func(f: String) -> bool: return f.ends_with(".scn")).size()
	# (v7: the pack's outfits on both frames, NPC looks and gear only; nothing excluded)
	var classified := (outfits.size() >= 13 and outfits.all(func(o: Dictionary) -> bool: return o.class == "npc_only")) if V7 else \
		(outfits.size() == 21 and excluded.map(func(o: Dictionary) -> String: return o.outfit) == ["king", "medieval", "witch"])
	_check(classified and leaked.is_empty() and on_disk == d.parts.size(),
		"21 outfits classified (%d player, %d npc_only, excluded: King, Medieval, Witch -- %d parts never converted); %d part files = the library" % [
			outfits.filter(func(o: Dictionary) -> bool: return o.class == "player").size(), outfits.filter(func(o: Dictionary) -> bool: return o.class == "npc_only").size(),
			excluded_ids.size(), on_disk])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bad := 0
	for i in 500:
		var a := CharacterAppearance.random(rng)
		bad += int(not a.is_valid(["player"]) or a.part_ids().any(func(id: String) -> bool: return not CharacterParts.part(id).class in ["player", "base"])
			or CharacterParts.BASE_SLOTS.any(func(s: String) -> bool: return CharacterParts.part(String(a.get(s))).get("class") != "base"))
	var picker_ok := true
	for body in CharacterParts.body_types():
		for slot in CharacterParts.SLOTS:
			for id in CharacterParts.parts_for(body, slot, ["player"]):
				picker_ok = picker_ok and CharacterParts.part(id).class == "player" and not excluded_ids.has(id)
	var npc := CharacterAppearance.from_outfit("masculine", "trooper" if V7 else "farmer")
	_check(bad == 0 and picker_ok and not npc.is_valid(["player"]) and npc.is_valid(["player", "npc_only"]),
		"500 randomized looks and every picker option: player parts only (the body slots: the base layer); an npc_only look (Farmer) isn't valid for a player")
	var refs := _pack_refs()
	_check(refs.is_empty(), "no committed scene / data file the game loads references assets/packs/ %s" % [refs])
	await _head_library()
	await _head_seams()
	await _clothing()
	await _base_body_v2()

	print("[creator] ---- create -> save -> load")
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.set_body("feminine")
	creator.cycle_part("head", 2)
	creator.cycle_part("hair", 5)
	creator.cycle_part("brows", 2)
	creator.cycle_part("piercing", 1)
	creator.cycle_part("eyewear", 2)
	creator.set_color("eye_color", CharacterAppearance.EYE_COLORS[3])
	creator.set_color("skin_tone", CharacterAppearance.SKIN_TONES[4])
	creator.set_color("hair_color", CharacterAppearance.HAIR_COLORS[7])
	creator.set_color("outfit_primary", Color(CharacterAppearance.OUTFIT_COLORS[1], 0.85))
	creator.set_color("outfit_secondary", Color(CharacterAppearance.OUTFIT_COLORS[3], 0.85))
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
	var baton: bool = creator.model.find_child("Held_scrap_baton", true, false) != null and creator.model.find_child("CastEmitter", true, false) == null
	_check(dressed and combat_idle == "Idle_Gun" and back_idle == "Idle" and baton,
		"class preview: Corpsman holds the Scrap Injector and wears the bracer, plays %s then %s; the Soldier holds the baton" % [combat_idle, back_idle])
	# the melee hold (attach.melee): through the fist, never backward or sideways like a pin through the hand
	await create_timer(0.6).timeout
	var guard := _shaft(creator.model)
	await create_timer(2.8).timeout
	var rest := _shaft(creator.model)
	_check(String(anim.current_animation) == "Idle" and rest.x > 0.3 and rest.y < -0.2 and absf(rest.z) < 0.6 and guard.x > 0.3 and guard.y > 0.3,
		"Scrap Baton hold: Idle down-forward (fwd %+.2f up %+.2f right %+.2f), Idle_Sword guard up-forward (fwd %+.2f up %+.2f)" % [
		rest.x, rest.y, rest.z, guard.x, guard.y])
	creator.set_char_name("Mara")
	creator.set_class("corpsman")
	var rec: Dictionary = creator.create(true)
	var dup: Dictionary = CharacterStore.create("mara", "operator", CharacterAppearance.default_for("masculine"))
	var npc_look: Dictionary = CharacterStore.create("Farmhand", "operator", CharacterAppearance.from_outfit("masculine", "trooper" if V7 else "farmer"))
	CharacterStore.root = STORE                    # (a fresh read from disk)
	var loaded := CharacterStore.get_record(String(rec.get("id", "")))
	var loaded_app := CharacterStore.appearance_of(loaded)
	var rebuilt := CharacterBuilder.build(loaded_app)
	var same_parts := CharacterParts.SLOTS.all(func(s: String) -> bool: return CharacterBuilder.shown_part(rebuilt, s) == String(app.get(s)))
	var starter := {}
	for it in PlayerStats.starter_outfit("corpsman"):
		starter[it.slot_type] = it
	CharacterGear.apply(rebuilt, starter)                  # (the starter set, tinted by the starter outfit colours)
	var tint_ok := _tint_of(rebuilt, "torso", "primary").is_equal_approx(app.outfit_primary) and _tint_of(rebuilt, "legs", "secondary").is_equal_approx(app.outfit_secondary) \
		and _tint_of(rebuilt, "hair", "hair").is_equal_approx(app.hair_color) \
		and _tint_of(rebuilt, "brows", "brows").is_equal_approx(app.hair_color) and _tint_of(rebuilt, "head", "eye").is_equal_approx(app.eye_color) \
		and app.hair != "" and app.eyewear != ""
	_check(not rec.has("error") and loaded.name == "Mara" and loaded["class"] == "corpsman" and loaded_app.equals(app) and same_parts and tint_ok
			and dup.has("error") and npc_look.has("error"),
		"Create saves Mara (Corpsman: %s face, %s, %s); loaded back: the same pieces and tints; 'mara' again is refused (%s), an npc_only look too (%s)" % [
			CharacterParts.display_name(app.head), CharacterParts.display_name(app.hair), CharacterParts.display_name(app.eyewear), dup.get("error"), npc_look.get("error")])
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
	var ql0 := QuestLog.instance()
	var dressed_in := [CharacterBuilder.shown_part(pmodel, "torso"), CharacterBuilder.shown_part(pmodel, "legs"), CharacterBuilder.shown_part(pmodel, "feet")]
	var chest := ql0.gear.get_item("chestplate")
	_check(p_app != null and p_app.equals(app) and dressed_in == ["f_scrubs_torso", "f_scrubs_legs", "f_scrubs_feet"] and player.stats.class_id == "corpsman"
			and chest != null and chest.gear_id == "field_scrubs_smock" and ql0.flags.get("starter_outfit:corpsman", false)
			and pmodel.find_child("CastEmitter", true, false) != null and QuestLog.save_path == CharacterStore.save_path(String(rec.id)),
		"playing Mara: her look, class and bracer, dressed in the Field Scrubs (Chest / Legs / Boots items, equipped once) %s; progress goes to her own save" % [dressed_in])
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
		if a and a.body_type == "feminine" and a.is_valid(["player", "npc_only", "gear", "npc_gear"]) and not bool(CharacterCatalog.get_value(id, "placeholder", false)):
			women.append(id)
	_check(women.size() == 3, "Mira, Iri and Tamsin are built from women's parts, no longer placeholders (%s)" % ", ".join(women))

	print("[creator] ---- gear layering")
	var ql := QuestLog.instance()
	var hair0 := CharacterBuilder.hair_visible(pmodel)
	for g in [["hard_hat", "headgear"], ["field_vest", "chestplate"], ["field_pack", "back"]]:
		ql.gear.slots[g[1]] = Item.from_dict({"item_name": g[0], "gear_id": g[0], "slot_type": g[1]})
	ql.equipment_changed.emit()
	await process_frame
	var helmet := pmodel.find_child("Gear_headgear", true, false) as BoneAttachment3D
	var layered: bool = helmet != null and helmet.bone_name == "Head" and not CharacterBuilder.hair_visible(pmodel) \
		and CharacterBuilder.shown_part(pmodel, "hair") == (_buzz("feminine")) \
		and CharacterBuilder.shown_part(pmodel, "torso") == _id("f_worker_torso") and CharacterBuilder.shown_part(pmodel, "back") == ""
	for slot in ["headgear", "chestplate", "back"]:
		ql.gear.slots[slot] = null
	ql.equipment_changed.emit()
	await process_frame
	var restored: bool = pmodel.find_child("Gear_headgear", true, false) == null and CharacterBuilder.hair_visible(pmodel) == hair0 \
		and CharacterParts.HEAD_SLOTS.all(func(s: String) -> bool: return CharacterBuilder.shown_part(pmodel, s) == String(app.get(s))) \
		and CharacterBuilder.shown_part(pmodel, "torso") == app.torso and CharacterBuilder.shown_part(pmodel, "legs") == "f_scrubs_legs"
	var m_app := CharacterAppearance.default_for("masculine")
	m_app.facial_hair = CharacterParts.fit(_id("m_facial_hair_full_standard"), m_app.head)
	m_app.headwear = _id("m_headwear_worker_hardhat")
	var mm := CharacterBuilder.build(m_app)
	var hat_rule := not CharacterBuilder.hair_visible(mm) and CharacterBuilder.shown_part(mm, "hair") == _buzz("masculine") \
		and CharacterBuilder.facial_hair_visible(mm) and CharacterBuilder.shown_part(mm, "headwear") == m_app.headwear
	var gear := func(id: String) -> Dictionary: return {"headgear": Item.from_dict({"item_name": id, "gear_id": id, "slot_type": "headgear"})}
	CharacterGear.apply(mm, gear.call("tactical_helmet"))
	var helmet_rule := CharacterBuilder.shown_part(mm, "headwear") == "" and CharacterBuilder.shown_part(mm, "hair") == "" \
		and not CharacterBuilder.facial_hair_visible(mm) and CharacterBuilder.shown_part(mm, "head") == ""
	CharacterGear.apply(mm, gear.call("hard_hat"))
	var hat_gear := CharacterBuilder.shown_part(mm, "headwear") == "" and CharacterBuilder.shown_part(mm, "hair") == _buzz("masculine") \
		and CharacterBuilder.facial_hair_visible(mm) and CharacterBuilder.shown_part(mm, "head") == m_app.head
	CharacterGear.apply(mm, gear.call("comms_headset"))
	var hs := mm.find_child("Gear_headgear", true, false) as Node3D
	var headset := hs != null and is_equal_approx((hs.get_child(0) as Node3D).transform.basis.get_scale().x, 1.12) \
		and CharacterBuilder.shown_part(mm, "hair") == m_app.hair and CharacterBuilder.facial_hair_visible(mm)
	CharacterGear.apply(mm, {})
	m_app.headwear = _id("m_headwear_spacesuit_helmet")
	CharacterBuilder.set_appearance(mm, m_app)
	var full_rule := CharacterBuilder.shown_part(mm, "head") == "" and not CharacterBuilder.facial_hair_visible(mm) and CharacterBuilder.shown_part(mm, "brows") == "" \
		and CharacterBuilder.shown_part(mm, "headwear") == m_app.headwear
	CharacterBuilder.set_layers(mm, {}, ["facial_hair"])
	m_app.headwear = ""
	CharacterBuilder.set_appearance(mm, m_app)
	var beard_rule := not CharacterBuilder.facial_hair_visible(mm) and CharacterBuilder.hair_visible(mm)
	CharacterBuilder.set_layers(mm, {}, [])
	_check(hat_rule and helmet_rule and hat_gear and headset and full_rule and beard_rule and CharacterBuilder.facial_hair_visible(mm),
		"hide rules: an NPC's hard hat hides the hair (a buzz cut under it); the Tactical Helmet item covers that hat, the hair, the face and the beard; the Hard Hat item shows a buzz cut, the beard stays; the Comms Headset (Frame B's, fitted x1.12 to Frame A) hides nothing; an NPC spacesuit helmet hides the face; a \"facial_hair\" hide takes the beard only")
	CharacterGear.apply(mm, {"back": Item.from_dict({"item_name": "p", "gear_id": "field_pack", "slot_type": "back"}),
		"chestplate": Item.from_dict({"item_name": "v", "gear_id": "field_vest", "slot_type": "chestplate"})})
	var m_layer := CharacterBuilder.shown_part(mm, "back") == _id("m_adventurer_back") and CharacterBuilder.shown_part(mm, "torso") == _id("m_worker_torso")
	CharacterGear.apply(mm, {})
	var m_restore := CharacterBuilder.shown_part(mm, "back") == "" and CharacterBuilder.shown_part(mm, "torso") == m_app.torso
	mm.free()
	_check(layered and restored and m_layer and m_restore and hair0,
		"helmet on the Head bone hides the hair, the vest replaces the torso, the pack goes on the back (Frame A; Frame B has none); unequipped: her own look again (the undersuit under the chest, her scrubs still on the legs)")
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
			and ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/title/title_screen.tscn"
			and TitleScreen.CHARACTER_SELECT == "res://scenes/ui/character_select.tscn",
		"character select lists 2, Delete asks first and removes the character and its save, Play loads the chosen one's progress; it comes after the title screen (the first screen: its Play)")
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
	for p in ["res://assets/characters/bodies", "res://assets/characters/models", "res://assets/characters/parts/masculine", "res://assets/characters/parts/feminine",
			"res://assets/characters/appearance/masculine", "res://assets/characters/appearance/feminine"]:
		for f in DirAccess.get_files_at(p):
			if f.ends_with(".scn") and Array(ResourceLoader.get_dependencies(p.path_join(f))).any(func(x: String) -> bool: return x.to_lower().contains("assets/packs") or x.contains("assets/gear/appearance")):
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


## The head library and the creator's head controls.
func _head_library() -> void:
	print("[creator] ---- head library")
	var hair_styles := ["buzz", "short_crop", "slicked_back", "mohawk", "top_knot", "ponytail", "long_tied", "braids", "dreadlocks", "bob", "messy"]
	var beard_styles := ["stubble", "full", "boxed", "goatee", "mustache", "mutton_chops", "braided"]
	var lib := {}
	for body in CharacterParts.body_types():
		var faces := CharacterParts.parts_for(body, "head", ["player"])
		var bald := faces.all(func(f: String) -> bool:
			var mi := (load(String(CharacterParts.part(f).scene)) as PackedScene).instantiate() as MeshInstance3D
			var ok := true
			for i in mi.mesh.get_surface_count():
				var n := String(mi.mesh.surface_get_material(i).resource_name)
				ok = ok and (n.begins_with("Skin") or n in ["Eye", "Lip", "Mouth"])
			mi.free()
			return ok)
		var styles := func(slot: String, face := "") -> Array:
			return CharacterParts.parts_for(body, slot, ["player"], face).map(func(id: String) -> String: return String(CharacterParts.part(id).style))
		var hair: Array = styles.call("hair")
		var packs := hair.filter(func(st: String) -> bool: return st.begins_with("pack_")).size()
		var per_face := true
		var first: Dictionary = {}
		for f in faces:
			for slot in CharacterParts.FACE_SLOTS:
				var st: Array = styles.call(slot, f)
				st.sort()
				if first.has(slot):
					per_face = per_face and first[slot] == st
				else:
					first[slot] = st
		lib[body] = {"faces": faces.size(), "bald": bald, "hair": hair_styles.all(func(st: String) -> bool: return hair.has(st)), "packs": packs, "hair_n": hair.size(),
			"beards": beard_styles.all(func(st: String) -> bool: return first.facial_hair.has(st)), "n_beards": first.facial_hair.size(),
			"brows": first.brows.size(), "scars": first.scar, "eyewear": first.eyewear, "paint": first.face_paint.size(),
			"piercing": first.piercing.size(), "headwear": CharacterParts.parts_for(body, "headwear", ["player", "npc_only"]).size(), "per_face": per_face}
	var a: Dictionary = lib.masculine
	var b: Dictionary = lib.feminine
	if V7:
		_head_library_v7(a, b)
		return
	_check(a.faces == 3 and b.faces == 3 and a.bald and b.bald, "3 bald face types per frame, no hair left on them (skin, eyes, lips, mouth)")
	# (v6: two of Frame A's classic styles, Punk and Casual II, did not carry over to the Synty head cleanly and are dropped)
	_check(a.hair and b.hair and a.packs >= (4 if V6 else 5) and b.packs >= 5,
		"hairstyle library on both frames (%s + bald) plus the packs' own (Frame A %d, Frame B %d)" % [", ".join(hair_styles), a.packs, b.packs])
	_check(a.beards and b.n_beards == 0, "Frame A facial hair: %s (+ the pack's, %d in all per face); none on Frame B" % [", ".join(beard_styles), a.n_beards])
	_check(a.per_face and b.per_face and a.brows >= 6 and a.scars.size() == 3 and a.eyewear == ["eyepatch", "ocular_implant"]
			and a.paint >= 4 and a.piercing >= 4 and b.brows >= 6 and b.scars.size() == 3 and b.eyewear.size() == 2 and a.headwear >= 3 and b.headwear >= 2,
		"brows (%d styles), scars %s, eyewear %s, face paint (%d), piercings (%d), NPC headwear (A %d, B %d): every face-fitted piece exists for every face type" % [
			a.brows, a.scars, a.eyewear, a.paint, a.piercing, a.headwear, b.headwear])
	# face refit: a new face takes the same styles along
	var app := CharacterAppearance.default_for("masculine")
	app.facial_hair = "m_facial_hair_goatee_standard"
	app.scar = "m_scar_eye_standard"
	app.piercing = "m_piercing_ear_hoops_standard"
	app.set_face("m_head_rugged")
	_check(app.facial_hair == "m_facial_hair_goatee_rugged" and app.scar == "m_scar_eye_rugged" and app.piercing == "m_piercing_ear_hoops_rugged"
			and app.brows.ends_with("_rugged") and app.is_valid(), "a new face type refits the beard, scar, piercing and brows to it")
	app.scar = "m_scar_eye_standard"
	_check(not app.is_valid(), "a piece fitted to another face isn't a valid look")
	# old looks: an outfit head id -> pieces
	var old := CharacterAppearance.from_dict({"body_type": "masculine", "head": "m_worker_head", "torso": "m_casual_torso", "legs": "m_casual_legs", "feet": "m_casual_feet"})
	_check(old.head == "m_head_standard" and old.headwear == "m_headwear_worker_hardhat" and old.facial_hair.begins_with("m_facial_hair_mustache")
			and old.brows != "" and old.is_valid(["player", "npc_only"]) and not old.is_valid(),
		"an old look's whole outfit head (m_worker_head) loads as a face + hard hat + mustache + brows (the hat: an NPC piece, not a player's)")
	var npc := CharacterAppearance.from_dict({"body_type": "feminine", "head": "f_scifi_head", "torso": "f_scifi_torso", "legs": "f_scifi_legs", "feet": "f_scifi_feet"})
	_check(npc.head == "f_head_standard" and npc.hair == "f_hair_pack_scifi" and npc.headwear == "f_headwear_scifi_headset" and npc.is_valid(["player", "npc_only"]),
		"a look saved with the old SciFi head loads as the SciFi hair + headset on the standard face")
	await _headgear()
	# tints and glow on a model
	var t := CharacterAppearance.default_for("masculine")
	t.facial_hair = CharacterParts.fit("m_facial_hair_full_standard", t.head)
	t.eyewear = CharacterParts.fit("m_eyewear_ocular_implant_standard", t.head)
	t.hair_color = CharacterAppearance.HAIR_COLORS[4]
	t.eye_color = CharacterAppearance.EYE_COLORS[7]
	var m := CharacterBuilder.build(t)
	var matches := _tint_of(m, "facial_hair", "facial_hair").is_equal_approx(t.hair_color) and _tint_of(m, "brows", "brows").is_equal_approx(t.hair_color)
	t.facial_hair_color = CharacterAppearance.HAIR_COLORS[5]
	t.brow_color = CharacterAppearance.HAIR_COLORS[0]
	CharacterBuilder.apply_colors(m)
	var own := _tint_of(m, "facial_hair", "facial_hair").is_equal_approx(t.facial_hair_color) and _tint_of(m, "brows", "brows").is_equal_approx(t.brow_color)
	var glow := _glow_of(m)
	_check(matches and own and _tint_of(m, "head", "eye").is_equal_approx(t.eye_color) and glow.is_equal_approx(t.eye_color),
		"facial hair and brows match the hair until given their own colour; eyes and the implant's lens take the eye colour")
	m.queue_free()
	await process_frame
	# the creator's head tab
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.show_tab("head")
	var zoomed: bool = creator._zoom < 1.8
	var beard_row_a: bool = creator._part_rows["facial_hair"].visible
	creator.set_body("feminine")
	var beard_row_b: bool = creator._part_rows["facial_hair"].visible
	var face0: String = creator.appearance.head
	creator.cycle_part("piercing", 1)
	creator.cycle_part("head", 1)
	var refit: bool = creator.appearance.head != face0 and String(creator.appearance.piercing).ends_with(String(CharacterParts.part(creator.appearance.head).style))
	var hair_opts: Array = creator.options("hair")
	creator.show_tab("body")
	_check(zoomed and beard_row_a and not beard_row_b and refit and hair_opts[0] == "" and creator._zoom > 3.0,
		"creator: the Head tab zooms in on the face; facial hair is offered on Frame A only; a new face refits the pieces; Bald is the first hair option")
	root.remove_child(creator)
	creator.free()


## v7's head library (a basic creator: the pack's one human face per frame), then the checks every version shares.
func _head_library_v7(a: Dictionary, b: Dictionary) -> void:
	_check(a.faces == 1 and b.faces == 1 and a.bald and b.bald and CharacterParts.parts_for("masculine", "head", ["player"]) == ["m_head_human"]
			and CharacterParts.parts_for("feminine", "head", ["player"]) == ["f_head_human"],
		"one bald human face per frame for players (the pack's), no hair left on it")
	var alien := CharacterParts.part("m_head_alien")
	_check(alien.get("class") == "npc_only" and CharacterParts.part("f_head_alien").get("class") == "npc_only",
		"the suited aliens' heads are kept as NPC-only faces (not offered in the creator)")
	_check(a.hair_n == 8 and b.hair_n == 8, "the pack's 8 hairstyles on both frames (+ bald) (A %d, B %d)" % [a.hair_n, b.hair_n])
	_check(a.n_beards == 4 and b.n_beards == 0, "Frame A facial hair: the pack's 4 beards; none on Frame B (%d / %d)" % [a.n_beards, b.n_beards])
	_check(a.per_face and b.per_face and a.brows >= 1 and a.scars.size() == 3 and a.eyewear == ["eyepatch", "ocular_implant"]
			and a.paint >= 4 and a.piercing >= 4 and b.brows >= 1 and b.scars.size() == 3 and b.eyewear.size() == 2 and a.headwear >= 3 and b.headwear >= 3,
		"brows (%d), our face details refitted to the human face: scars %s, eyewear %s, face paint (%d), piercings (%d); NPC headwear (A %d, B %d)" % [
			a.brows, a.scars, a.eyewear, a.paint, a.piercing, a.headwear, b.headwear])
	var app := CharacterAppearance.default_for("masculine")
	app.scar = "m_scar_eye_human"
	app.piercing = "m_piercing_ear_hoops_human"
	var ok := app.is_valid()
	app.head = "m_head_alien"
	_check(ok and not app.is_valid() and not app.is_valid(["player", "npc_only"]), "face details fit the human face; on another face they aren't a valid look")
	var old := CharacterAppearance.from_dict({"body_type": "masculine", "head": "m_worker_head", "torso": "m_casual_torso", "legs": "m_casual_legs", "feet": "m_casual_feet"})
	_check(old.head == "m_head_human" and old.headwear == "m_peaked_cap" and old.torso == "m_base_torso" and old.brows != ""
			and old.is_valid(["player", "npc_only"]) and not old.is_valid(),
		"an old look's whole outfit head (m_worker_head) loads as the human face + the pack's peaked cap (an NPC piece) and the base layer")
	var npc := CharacterAppearance.from_dict({"body_type": "feminine", "head": "f_head_standard", "hair": "f_hair_pack_scifi", "headwear": "f_headwear_scifi_headset",
		"scar": "f_scar_cheek_sharp", "torso": "f_soldier_torso", "legs": "f_soldier_legs", "feet": "f_soldier_feet"})
	_check(npc.head == "f_head_human" and npc.hair == "f_hair_bob" and npc.headwear == "f_headset_helmet" and npc.scar == "f_scar_cheek_human"
			and npc.torso == "f_rifleman_torso" and npc.is_valid(["player", "npc_only"]),
		"v4 / v6 looks migrate to the closest v7 pieces (face, hair, headset, scar, the Soldier outfit -> the pack's Rifleman): %s" % [npc.part_ids()])
	await _headgear()
	var t := CharacterAppearance.default_for("masculine")
	t.facial_hair = "m_facial_hair_full_beard"
	t.eyewear = "m_eyewear_ocular_implant_human"
	t.hair_color = CharacterAppearance.HAIR_COLORS[4]
	t.eye_color = CharacterAppearance.EYE_COLORS[7]
	var m := CharacterBuilder.build(t)
	var matches := _tint_of(m, "facial_hair", "facial_hair").is_equal_approx(t.hair_color) and _tint_of(m, "brows", "brows").is_equal_approx(t.hair_color)
	t.facial_hair_color = CharacterAppearance.HAIR_COLORS[5]
	t.brow_color = CharacterAppearance.HAIR_COLORS[0]
	CharacterBuilder.apply_colors(m)
	var own := _tint_of(m, "facial_hair", "facial_hair").is_equal_approx(t.facial_hair_color) and _tint_of(m, "brows", "brows").is_equal_approx(t.brow_color)
	var glow := _glow_of(m)
	_check(matches and own and _tint_of(m, "head", "eye").is_equal_approx(t.eye_color) and glow.is_equal_approx(t.eye_color),
		"facial hair and brows match the hair until given their own colour; eyes and the implant's lens take the eye colour")
	m.queue_free()
	await process_frame
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	creator.show_tab("head")
	var zoomed: bool = creator._zoom < 1.8
	var beard_row_a: bool = creator._part_rows["facial_hair"].visible
	var faces: Array = creator.options("head")
	var details: bool = ["scar", "eyewear", "face_paint", "piercing"].all(func(sl: String) -> bool: return creator._part_rows[sl].visible and creator.options(sl).size() > 1)
	creator.set_body("feminine")
	var beard_row_b: bool = creator._part_rows["facial_hair"].visible
	var hair_opts: Array = creator.options("hair")
	creator.show_tab("body")
	_check(zoomed and beard_row_a and not beard_row_b and hair_opts[0] == "" and creator._zoom > 3.0 and faces == ["m_head_human"] and details,
		"creator: the Head tab zooms in on the face, offers the one human face, the scar / eyewear / face paint / piercing rows; facial hair on Frame A only; Bald is the first hair option (faces %s)" % [faces])
	root.remove_child(creator)
	creator.free()


## The hair a hat shows under it (hair_under "buzz": v7's crew cut, under_style).
func _buzz(body: String) -> String:
	for id in CharacterParts.parts_for(body, "hair", ["player", "npc_only"]):
		var p := CharacterParts.part(id)
		if String(p.get("style", "")) == "buzz" or String(p.get("under_style", "")) == "buzz":
			return id
	return ""


func _glow_of(m: Node3D) -> Color:
	var p := m.get_node("%GeneralSkeleton").get_node_or_null("Part_eyewear") as MeshInstance3D
	if p:
		for i in p.get_surface_override_material_count():
			var mat := p.get_surface_override_material(i) as ShaderMaterial
			if mat and mat.get_meta(&"role", "") == "glow":
				return mat.get_shader_parameter("emission")
	return Color(0, 0, 0, -1)


## The packs' hats and helmets: Headgear items, not creator options.
func _headgear() -> void:
	print("[creator] ---- headgear items")
	var ids := ["hard_hat", "straw_hat", "spacesuit_helmet", "tactical_helmet", "comms_headset"]
	var cat_ok := true
	for id in ids:
		var it := GearCatalog.item(id)
		var m := GearCatalog.instantiate(id, "relic") if GearCatalog.has_model(id) else null
		cat_ok = cat_ok and it.get("slot") == "headgear" and it.get("rarities", []).size() == 5 and m != null and m.find_child("Socket_Head", true, false) != null \
			and GearCatalog.attach_settings(id).get("bone") == "Head" and it.has("loot")
		if m:
			m.free()
	var hides := func(id: String) -> Array: return GearCatalog.attach_settings(id).get("hides", [])
	_check(cat_ok and not GearCatalog.has("salvager_helmet") and hides.call("tactical_helmet").has("face") and hides.call("spacesuit_helmet").has("facial_hair")
			and hides.call("hard_hat").has("hair") and GearCatalog.attach_settings("hard_hat").get("hair_under") == "buzz" and not hides.call("comms_headset").has("hair"),
		"5 headgear items (%s): Head-bone models with Socket_Head, all 5 rarities, hide rules; the Salvager cone is gone" % ", ".join(ids))
	var seen := {}
	var stats_ok := true
	for i in 300:                  # (a random level-12 drop: the Frontier Guard family's helm; the hats when asked for)
		var it := LootGenerator.generate_item(12, -1, "headgear")
		seen[it.gear_id] = true
		var prof: Dictionary = GearCatalog.item(it.gear_id).get("loot", {})
		stats_ok = stats_ok and it.gear_id in (["guard_brimmed_helm", "trooper_combat_helmet", "spacer_vac_helm"] if V7 else ["guard_brimmed_helm"]) \
			and it.item_name.ends_with(String(GearCatalog.item(it.gear_id).display_name)) \
			and float(it.get(String(prof.primary[0]))) + float(it.get(String(prof.primary[-1]))) > 0.0
	var hh := LootGenerator.generate_item(20, Item.Rarity.STANDARD_ISSUE, "headgear", "hard_hat")
	var hs := LootGenerator.generate_item(20, Item.Rarity.STANDARD_ISSUE, "headgear", "comms_headset")
	var th := LootGenerator.generate_item(20, Item.Rarity.STANDARD_ISSUE, "headgear", "tactical_helmet")
	_check(stats_ok and seen.size() == (3 if V7 else 1) and hh.armor > th.armor and th.power > 0.0 and hs.synapse > 0.0 and hs.armor < hh.armor,
		"headgear drops: the band's family helm (level 12: the Frontier Guard Helm; v7: or the Trooper / Spacer one), and those items with their own stats when asked for: Hard Hat Armor %d (Vitality), Tactical Helmet Might %d + Armor %d, Comms Headset Synapse %d (Armor %d)" % [
			hh.armor, th.power, th.armor, hs.synapse, hs.armor])
	var old := Item.from_dict({"item_name": "Hardened Salvager Helmet", "gear_id": "salvager_helmet", "slot_type": "headgear", "rarity": 2, "armor": 9})
	_check(old.gear_id == "tactical_helmet" and old.item_name == "Hardened Tactical Helmet" and old.armor == 9.0 and old.rarity == 2,
		"a saved Salvager Helmet loads as a Tactical Helmet (%s, its rarity and stats kept)" % old.item_name)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var any_hw := false
	for i in 300:
		any_hw = any_hw or CharacterAppearance.random(rng).headwear != ""
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	var none: bool = creator.options("headwear").is_empty() and not creator.TAB_SLOTS.head.has("headwear") and not creator._part_rows.has("headwear")
	creator.set_body("feminine")
	none = none and creator.options("headwear").is_empty()
	root.remove_child(creator)
	creator.free()
	var hat := CharacterAppearance.default_for("masculine")
	hat.headwear = _id("m_headwear_worker_hardhat")
	_check(none and not any_hw and not hat.is_valid() and hat.is_valid(["player", "npc_only"]) and CharacterStore.create("Hatter", "operator", hat).has("error"),
		"the creator offers no headwear (either frame), Randomize never picks one, a player look with one isn't valid")
	var f := FileAccess.open(CharacterStore.root.path_join("roster.json"), FileAccess.WRITE) if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CharacterStore.root)) == OK else null
	f.store_string(JSON.stringify([{"id": "cold", "name": "Oldhat", "class": "soldier", "appearance": hat.to_dict(), "level": 4}]))
	f.close()
	var listed := CharacterStore.get_record("cold")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(CharacterStore.root.path_join("roster.json")))
	var cleared := CharacterStore.appearance_of(listed)
	var kept := CharacterAppearance.from_dict(CharacterCatalog.get_value("NPC_Mira", "appearance", {}))
	_check(cleared.headwear == "" and cleared.is_valid() and String(raw[0].appearance.headwear) == "" and int(listed.level) == 4
			and kept.accessories.has("f_npc_mira_headset") and not kept.is_valid(["player"]),
		"a character made with creator headwear loses it (saved back, no item given); NPCs keep their own pieces (Mira's headset, an NPC accessory no player look may carry)")
	CharacterStore.delete("cold")


## Clothing is gear: the creator, the base layer, the class starter sets, the ragged levels 1-10 line, migration.
func _clothing() -> void:
	print("[creator] ---- clothing is gear")
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	var no_outfit_ui: bool = creator.TABS.keys() == ["body", "head"] and not creator.TAB_SLOTS.values().any(func(slots: Array) -> bool:
		return slots.any(func(s: String) -> bool: return s in CharacterParts.OUTFIT_SLOTS)) \
		and creator.TAB_COLORS.body.has("outfit_primary") and creator.TAB_COLORS.body.has("outfit_secondary")
	var base_looks := true
	var dressed := {}
	for body in CharacterParts.body_types():
		creator.set_body(body)
		for cls in ["operator", "soldier", "corpsman"]:
			creator.set_class(cls)
			await process_frame
			dressed["%s/%s" % [body, cls]] = CharacterBuilder.shown_part(creator.model, "torso")
		for i in 5:
			creator.randomize_look()
			base_looks = base_looks and CharacterParts.BASE_SLOTS.all(func(s: String) -> bool:
				return CharacterParts.part(String(creator.appearance.get(s))).get("class") == "base") and creator.appearance.back == ""
	var prefix := {"masculine": "m_", "feminine": "f_"}
	var dressed_ok := dressed.keys().all(func(k: String) -> bool:
		return String(dressed[k]) == "%s%s_torso" % [prefix[k.get_slice("/", 0)], {"operator": "recon", "soldier": "recruit", "corpsman": "scrubs"}[k.get_slice("/", 1)]])
	root.remove_child(creator)
	creator.free()
	_check(no_outfit_ui and base_looks, "the creator sets the body only (tabs Body, Head; the starter outfit colours on the Body tab); every look wears the base layer")
	_check(dressed_ok, "the creator preview wears each class's starter set on both frames %s" % [dressed.values()])

	# the base layer: bare base bodies, one piece per region, skin in the skin tone, plain underwear
	var base_ok := true
	var roles := {}
	for body in CharacterParts.body_types():
		for slot in CharacterParts.BASE_SLOTS:
			var id := CharacterParts.base_part(body, slot)
			var p := CharacterParts.part(id)
			base_ok = base_ok and id != "" and p.get("colors") == "named" and ResourceLoader.exists(String(p.get("scene", "")))
		var app := CharacterAppearance.default_for(body)
		app.skin_tone = CharacterAppearance.SKIN_TONES[5]
		app.outfit_secondary = Color(0.5, 0.2, 0.2, 0.85)
		var bm := CharacterBuilder.build(app)
		roles[body] = {}
		for slot in CharacterParts.BASE_SLOTS:
			roles[body][slot] = [_tint_of(bm, slot, "skin").is_equal_approx(app.skin_tone), _tint_of(bm, slot, "secondary").is_equal_approx(app.outfit_secondary)]
		bm.free()
	# skin everywhere; boxers (on the legs) both frames, a tube top (on the torso) only on Frame B, tinted by the starter secondary
	var bare_ok: bool = roles.masculine.torso == [true, false] and roles.masculine.legs == [true, true] and roles.masculine.feet == [true, false] \
		and roles.feminine.torso == [true, true] and roles.feminine.legs == [true, true] and roles.feminine.feet == [true, false]
	if V7:                     # (the worn undersuit: skin only at the hands and neck, its cloth fixed -- no tint, no pattern)
		bare_ok = roles.values().all(func(r: Dictionary) -> bool: return r.torso == [true, false] and r.legs == [false, false] and r.feet == [false, false])
		_check(base_ok and bare_ok and _undersuit_plain(), "v7 base layer on both frames: a plain worn undersuit (torso / legs / feet in fixed muted colours, no starter tint, no bright or patterned swatch), skin at the hands and neck %s" % [roles])
	else:
		_check(base_ok and bare_ok, "bare base bodies on both frames: torso, legs and feet pieces in the skin tone; Frame A boxers, Frame B tube top and boxers (tinted by the starter outfit's secondary colour) %s" % [roles])
	# seams: every torso / legs / feet a player can show (bare or gear) overlaps the next region; the faces reach into
	# every torso at the neck
	var gaps := []
	var worn_by_gear := _gear_part_ids()
	for body in CharacterParts.body_types():
		var pieces := {"torso": [], "legs": [], "feet": [], "head": []}
		for id in CharacterParts.data().parts:
			var p := CharacterParts.part(id)
			if p.body == body and pieces.has(p.slot) and (p.class in ["base", "gear"] or (p.slot == "head" and p.class == "player") or worn_by_gear.has(id)):
				pieces[p.slot].append(id)
		var span := func(id: String) -> Vector2:
			var mi := (load(String(CharacterParts.part(id).scene)) as PackedScene).instantiate() as MeshInstance3D
			var lo := INF
			var hi := -INF
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					if absf(v.x) < 0.0025:          # (the body, not the arms out in the T-pose)
						lo = minf(lo, v.z)
						hi = maxf(hi, v.z)
			mi.free()
			return Vector2(lo, hi) * 100.0          # (part space is x 0.01: metres)
		var z := {}
		for slot in pieces:
			for id in pieces[slot]:
				z[id] = span.call(id)
		for t in pieces.torso:
			for l in pieces.legs:
				if z[t].x > z[l].y - 0.005:
					gaps.append("waist %s/%s" % [t, l])
			for h in pieces.head:
				if z[h].x > z[t].y - 0.002:
					gaps.append("neck %s/%s" % [h, t])
		for l in pieces.legs:
			for f in pieces.feet:
				if z[l].x > z[f].y - 0.005:
					gaps.append("ankle %s/%s" % [l, f])
	_check(gaps.is_empty(), "no gaps between regions in any mix of bare and gear pieces (every torso / legs / feet pair overlaps by 5 mm or more at the waist and ankles, the faces reach into every torso at the neck)%s" % (": %s" % [gaps] if not gaps.is_empty() else ""))
	# NPCs (and any look) with a body region empty show the bare base piece there
	var npc := CharacterAppearance.from_outfit("masculine", "trooper" if V7 else "farmer")
	npc.legs = ""
	var nm := CharacterBuilder.build(npc)
	var npc_ok := CharacterBuilder.shown_part(nm, "legs") == "m_base_legs" and CharacterBuilder.shown_part(nm, "torso") == npc.torso
	nm.free()
	_check(npc_ok, "an NPC look without legs shows the bare base legs, its own torso stays")

	# starter sets: 3 items per class, a part per frame for each
	var sets_ok := true
	var names := []
	for cls in ["operator", "soldier", "corpsman"]:
		var outfit := PlayerStats.starter_outfit(cls)
		names.append(", ".join(outfit.map(func(it: Item) -> String: return it.item_name)))
		sets_ok = sets_ok and outfit.size() == 3 and outfit.map(func(it: Item) -> String: return it.slot_type) == ["chestplate", "legs", "boots"]
		for it in outfit:
			var att := GearCatalog.attach_settings(it.gear_id)
			sets_ok = sets_ok and att.get("type") == "region" and it.armor == 0.0 and it.rarity == Item.Rarity.STANDARD_ISSUE
			for body in CharacterParts.body_types():
				sets_ok = sets_ok and CharacterParts.has_part(String(att.get("parts", {}).get(body, "")))
	_check(sets_ok, "starter sets (Chest / Legs / Boots, Standard-Issue, cosmetic, fitted to both frames): %s" % " | ".join(names))

	# the ragged line
	var armour := {"chestplate": "scrap_plate_vest", "legs": "taped_leg_guards", "boots": "scrap_sole_boots", "gloves": "taped_scrap_gloves",
		"shoulders": "scrap_pauldrons", "headgear": "dented_scrap_helmet"}
	var weapons := ["taped_sidearm", "rebar_cosh", "patchwork_injector"]
	var line_ok := true
	for slot in armour:
		var it := GearCatalog.item(armour[slot])
		line_ok = line_ok and it.get("ragged", false) and it.get("slot") == slot and it.get("rarities", []).size() == 5
		for body in CharacterParts.body_types():
			line_ok = line_ok and CharacterParts.has_part(String(GearCatalog.attach_settings(armour[slot]).get("parts", {}).get(body, "")))
	var glow := 0
	for id in weapons:
		line_ok = line_ok and GearCatalog.has_model(id) and GearCatalog.item(id).get("ragged", false)
		var m := GearCatalog.instantiate(id, "relic")
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var mat := mi.get_active_material(s) as StandardMaterial3D
				if mat and mat.emission_enabled and not mat.resource_name.begins_with("GEAR_Fluid"):
					glow += 1
		m.free()
	var trims := ["standard_issue", "field_tested", "relic"].map(func(t: String) -> Color: return CharacterBuilder.trim_tint(t))
	_check(line_ok and glow == 0 and trims[0].a == 0.0 and trims[1].a > 0.0 and not trims[1].is_equal_approx(trims[2]),
		"ragged line: %s + %s in 5 rarities on both frames; Relic weapons don't glow; rarity only tints the trim" % [", ".join(armour.values()), ", ".join(weapons)])
	var low_ok := true
	var high_ragged := 0
	for i in 120:
		for slot in armour:
			var it := LootGenerator.generate_item(1 + i % 4, -1, slot)
			low_ok = low_ok and it.gear_id == armour[slot] and it.item_name.ends_with(String(GearCatalog.item(armour[slot]).display_name))
			var hi := LootGenerator.generate_item(5 + i % 20, -1, slot)
			high_ragged += int(GearCatalog.item(hi.gear_id).get("ragged", false))
		var w := LootGenerator.generate_item(1 + i % 4, -1, "primary_weapon")
		low_ok = low_ok and w.gear_id in weapons + ["scrap_pipe_rifle"] and w.weapon_speed > 0.0 and w.weapon_damage_max > 0.0
		var hw := LootGenerator.generate_item(5 + i % 20, -1, "primary_weapon")
		high_ragged += int(GearCatalog.item(hw.gear_id).get("ragged", false))
	var gloved := CharacterBuilder.build(CharacterAppearance.default_for("masculine"))
	CharacterGear.apply(gloved, {"gloves": Item.from_dict({"item_name": "g", "gear_id": "taped_scrap_gloves", "slot_type": "gloves", "rarity": 2}),
		"shoulders": Item.from_dict({"item_name": "s", "gear_id": "scrap_pauldrons", "slot_type": "shoulders", "rarity": 4}),
		"headgear": Item.from_dict({"item_name": "h", "gear_id": "dented_scrap_helmet", "slot_type": "headgear"})})
	var overlays := CharacterBuilder.shown_part(gloved, "hands") == "m_ragged_hands" and CharacterBuilder.shown_part(gloved, "shoulders") == "m_ragged_shoulders" \
		and CharacterBuilder.shown_part(gloved, "headwear") == "m_ragged_head" and CharacterBuilder.shown_part(gloved, "hair") in ["", _buzz("masculine")] \
		and _tint_of(gloved, "shoulders", "trim").is_equal_approx(CharacterBuilder.trim_tint("relic"))
	gloved.free()
	_check(low_ok and high_ragged == 0 and overlays,
		"levels 1-4 drop the ragged line -- the Scrap family (every armour slot, the class weapons and its Pipe Rifle), never above; gloves and pauldrons show as overlays, the helmet over a buzz cut, the Relic's trim tinted")

	# migration: a character made while the creator offered outfits
	var old := CharacterAppearance.from_outfit("masculine", "scav_jacket" if V7 else "adventurer")
	old.headwear = ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CharacterStore.root))
	var f := FileAccess.open(CharacterStore.root.path_join("roster.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify([{"id": "cout", "name": "Outfitted", "class": "soldier", "appearance": old.to_dict(), "level": 2}]))
	f.close()
	var rec := CharacterStore.get_record("cout")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(CharacterStore.root.path_join("roster.json")))
	var look := CharacterStore.appearance_of(rec)
	_check(look.torso == "m_base_torso" and look.feet == "m_base_feet" and look.back == "" and String(raw[0].appearance.torso) == "m_base_torso"
			and look.head == old.head and look.hair == old.hair and look.is_valid(),
		"a character made with a creator outfit keeps its face and hair, wears the base layer (saved back) and gets its starter set in game")
	CharacterStore.delete("cout")


## v7: the base layer is plain -- every non-skin surface of the base parts is a fixed Base_* colour, muted (saturation
## under 0.5 -- dark leather brown -- value under 0.5), one swatch per surface (no pattern: the vertex colours vary by the per-face wear only).
func _undersuit_plain() -> bool:
	for body in CharacterParts.body_types():
		for slot in CharacterParts.BASE_SLOTS:
			var mi := (load(String(CharacterParts.part(CharacterParts.base_part(body, slot)).scene)) as PackedScene).instantiate() as MeshInstance3D
			for si in mi.mesh.get_surface_count():
				var nm := String(mi.mesh.surface_get_material(si).resource_name)
				if nm.begins_with("Skin"):
					continue
				var cols: PackedColorArray = mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_COLOR]
				var lo := Color(1, 1, 1)
				var hi := Color(0, 0, 0)
				for c in cols:
					var g := c.linear_to_srgb()
					if g.s > 0.5 or g.v > 0.5:
						print("[creator]     %s %s: swatch %s too bright / saturated" % [mi.name, nm, g])
						mi.free()
						return false
					lo = Color(minf(lo.r, g.r), minf(lo.g, g.g), minf(lo.b, g.b))
					hi = Color(maxf(hi.r, g.r), maxf(hi.g, g.g), maxf(hi.b, g.b))
				if not nm.begins_with("Base_") or hi.r - lo.r > 0.08 or hi.g - lo.g > 0.08 or hi.b - lo.b > 0.08:
					print("[creator]     %s %s: not one plain swatch (%s .. %s)" % [mi.name, nm, lo, hi])
					mi.free()
					return false
			mi.free()
	return true


## The v2 base bodies: rig and shading; one neutral body per frame (no sliders, no shape keys; saved slider values are
## dropped); how every body piece meets its neighbours (_seams).
func _base_body_v2() -> void:
	print("[creator] ---- v2 base bodies")
	var rig := {}
	for body in CharacterParts.body_types():
		var r := {"ok": true}
		for slot in CharacterParts.BASE_SLOTS:
			var mi := (load(String(CharacterParts.part(CharacterParts.base_part(body, slot)).scene)) as PackedScene).instantiate() as MeshInstance3D
			var m := mi.mesh as ArrayMesh
			var names := []
			for i in m.get_blend_shape_count():
				names.append(String(m.get_blend_shape_name(i)))
			var shaded := 0
			var bad_w := 0
			var skin_mat := false
			for si in m.get_surface_count():
				var a := m.surface_get_arrays(si)
				var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
				var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				for i in c.size():
					shaded += int(c[i].r < 0.97)
					var t := w[i * 4] + w[i * 4 + 1] + w[i * 4 + 2] + w[i * 4 + 3]
					bad_w += int(absf(t - 1.0) > 0.01)
				skin_mat = skin_mat or String(m.surface_get_material(si).resource_name).begins_with("Skin")
			mi.free()
			# (the painted muscle shading is v4's: the v6 bodies are the Synty figures' flat faces, vertex colours white)
			# (v7: the undersuit's legs and boots have no skin)
			skin_mat = skin_mat or (V7 and slot != "torso")
			r[slot] = [names.is_empty(), shaded > 0 or SYNTY, bad_w == 0, skin_mat]
			r.ok = r.ok and names.is_empty() and (shaded > 0 or SYNTY) and bad_w == 0 and skin_mat
		var b := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		var sk := b.get_node("%GeneralSkeleton") as Skeleton3D
		r.thighs = ["LeftUpperLeg", "RightUpperLeg"].all(func(n: String) -> bool: return sk.get_bone_name(sk.get_bone_parent(sk.find_bone(n))) == "Hips")
		b.free()
		rig[body] = r
	_check(rig.values().all(func(r: Dictionary) -> bool: return r.ok and r.thighs),
		"the base parts are the v2 bodies on both frames: skinned (weights sum to 1), the painted shading as vertex colours, the faces' Skin material, no shape keys; Frame B's thighs hang off its Hips like Frame A's %s" % [rig])
	# no shape keys on any part (body gear, heads and their pieces)
	var keyed := []
	for id in CharacterParts.data().parts:
		var p := CharacterParts.part(id)
		if String(p.get("scene", "")).begins_with("res://assets/characters/clothing") or String(p.get("scene", "")).begins_with("res://assets/characters/appearance") 				or String(p.get("scene", "")).begins_with("res://assets/characters/v6") or String(p.get("scene", "")).begins_with("res://assets/characters/v7"):
			var mi := (load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D
			if mi.mesh.get_blend_shape_count() > 0:
				keyed.append(id)
			mi.free()
	_check(keyed.is_empty(), "no body, gear or head part carries shape keys (one neutral body per frame) %s" % [keyed])
	# no sliders: a look saved with slider values loads neutral and saves without them; so does a saved character
	var old := CharacterAppearance.default_for("masculine").to_dict()
	for k in CharacterAppearance.SLIDER_KEYS:
		old[k] = 0.7
	var loaded := CharacterAppearance.from_dict(old)
	var clean := loaded.to_dict()
	var dropped := CharacterAppearance.SLIDER_KEYS.all(func(k: String) -> bool: return not clean.has(k) and not k in loaded)
	CharacterStore.root = STORE
	for r: Dictionary in CharacterStore.list():
		CharacterStore.delete(String(r.id))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STORE))
	var rf := FileAccess.open(STORE.path_join("roster.json"), FileAccess.WRITE)
	rf.store_string(JSON.stringify([{"id": "cslid", "name": "Slim", "class": "operator", "appearance": old, "created": 0, "level": 1}]))
	rf.close()
	CharacterStore.list()
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(STORE.path_join("roster.json")))
	var saved: Dictionary = raw[0].appearance if raw is Array and not raw.is_empty() else {}
	var migrated := not saved.is_empty() and CharacterAppearance.SLIDER_KEYS.all(func(k: String) -> bool: return not saved.has(k))
	CharacterStore.delete("cslid")
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	var sliders := creator.find_children("*", "HSlider", true, false).size()
	var no_api := not creator.has_method("set_slider")
	root.remove_child(creator)
	creator.free()
	_check(dropped and migrated and loaded.is_valid() and sliders == 0 and no_api,
		"no body sliders: the creator shows none (%d), a look saved with height / build / muscle / body fat loads neutral and saves without them, and a saved character's roster entry is cleaned (written back once)" % sliders)
	# the mesh height (CharacterBuilder.body_height measures the parts' rest pose: the scale every look gets)
	var heights := {}
	for body in CharacterParts.body_types():
		heights[body] = snappedf(CharacterBuilder.body_height(body), 0.001)
	_check(heights.values().all(func(h: float) -> bool: return h > 1.6 and h < 2.0), "the v2 bodies' rest height (with the default face): %s m" % [heights])
	var seams := _seams()
	for sm in seams:
		print("[creator]     ", sm)
	_check(seams.is_empty(), "every torso / legs / feet / gloves piece (bare or gear) meets its neighbours and every face: no gap, no skin through the gear at the waist, ankles, wrists and neck%s" % (
		": %d seams, e.g. %s" % [seams.size(), seams.slice(0, 12)] if not seams.is_empty() else ""))


## Rest-pose triangles of a part, in metres (Blender axes: x right, y back, z up), with a flag per triangle: body
## surface (skin, underwear) or not (gear). Cached.
var _tri_cache := {}
## Up in the triangles' (Blender) axes
const ZUP := Vector3(0, 0, 1)
func _tris(id: String) -> Array:
	if _tri_cache.has(id):
		return _tri_cache[id]
	var mi := (load(String(CharacterParts.part(id).scene)) as PackedScene).instantiate() as MeshInstance3D
	var m := mi.mesh as ArrayMesh
	var pts := PackedVector3Array()
	var body := PackedByteArray()
	for si in m.get_surface_count():
		var a := m.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var mat := String(m.surface_get_material(si).resource_name)
		var is_body := 1 if mat.begins_with("Skin") or mat == "Cloth_Secondary_Underwear" else 0
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			for j in 3:
				pts.append(v[idx[t + j]] * 100.0)
			body.append(is_body)
	mi.free()
	_tri_cache[id] = [pts, body]
	return _tri_cache[id]


## Seam problems: every torso / legs / feet / gloves piece a player can show (bare or gear) against its neighbours and
## the faces; rays from inside out round each seam: one that hits
## nothing is a gap; one whose outermost hit is skin or underwear with gear cloth just under it (1.5 cm) is skin
## through the gear (and at the neck, the torso's skin outside the face's); between a gear jacket and gear trousers
## (from 6 cm under the bare torso's bottom up 14 cm) any skin outermost is a strip showing between hem and waistband.
func _seams() -> Array:
	var out := []
	for body in CharacterParts.body_types():
		var by_slot := {"torso": [], "legs": [], "feet": [], "hands": [""], "head": []}
		var worn_by_gear := _gear_part_ids()
		for id in CharacterParts.data().parts:
			var p := CharacterParts.part(id)
			if p.body == body and by_slot.has(p.slot) and (p.class in ["base", "gear"] or (p.slot == "head" and p.class == "player") or worn_by_gear.has(id)):
				by_slot[p.slot].append(id)
		var b := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		var sk := b.get_node("%GeneralSkeleton") as Skeleton3D
		var at := func(bone: String) -> Vector3:                  # (a bone's rest position, Blender axes)
			var o := sk.get_bone_global_rest(sk.find_bone(bone)).origin
			return Vector3(o.x, -o.z, o.y)
		var neck: Vector3 = at.call("Neck")
		var spine: Vector3 = at.call("Spine")
		var hands := [at.call("LeftHand"), at.call("RightHand")]
		var ankles := [at.call("LeftFoot"), at.call("RightFoot")]
		b.free()
		# the waist band: from the bare torso's bottom to the bare legs' top; the neck: just under the bare torso's top
		var bt: PackedVector3Array = _tris(CharacterParts.base_part(body, "torso"))[0]
		var bl: PackedVector3Array = _tris(CharacterParts.base_part(body, "legs"))[0]
		var lo := INF
		var hi := -INF
		for q in bt:
			if absf(q.x) < 0.15:
				lo = minf(lo, q.z)
		for q in bl:
			hi = maxf(hi, q.z)
		var top := -INF                                      # (the bare torso's neck top: tucked inside the faces' neck)
		for q in bt:
			top = maxf(top, q.z)
		var tag: String = String(body).left(1)
		for t in by_slot.torso:
			for l in by_slot.legs:
				out.append_array(_ring_check("waist %s %s/%s" % [tag, t, l], [t, l], Vector3(0, spine.y, 0), ZUP,
					[lo + 0.005, (lo + hi) * 0.5, hi - 0.005], 24))
				# a gear jacket over gear trousers: no skin between the hem and the waistband, anywhere round
				if CharacterParts.part(t).class == "gear" and CharacterParts.part(l).class == "gear":
					var band := []
					for k in 15:
						band.append(lo - 0.06 + k * 0.01)
					out.append_array(_ring_check("hem %s %s/%s" % [tag, t, l], [t, l], Vector3(0, spine.y, 0), ZUP, band, 24, "", true))
			for f in by_slot.head:
				out.append_array(_ring_check("neck %s %s/%s" % [tag, t, f], [t, f], Vector3(neck.x, neck.y, 0), ZUP,
					[top - 0.01, top - 0.004], 24, t))
			for g in by_slot.hands:
				for h: Vector3 in hands:
					out.append_array(_ring_check("wrist %s %s/%s" % [tag, t, g], [t] + ([g] if g != "" else []),
						Vector3(0, h.y, h.z), Vector3(signf(h.x), 0, 0), [absf(h.x) - 0.03, absf(h.x) - 0.005, absf(h.x) + 0.02], 16))
		for l in by_slot.legs:
			for f in by_slot.feet:
				for a: Vector3 in ankles:
					# (rings up the shin over the ankle joint: 8, 12 and 16 cm off the ground on v4, whose joint is
					# 2.3 cm up; the Synty rig's is at 5.6 cm, so the same rings are that much higher)
					out.append_array(_ring_check("ankle %s %s/%s" % [tag, l, f], [l, f], Vector3(a.x, a.y, 0), ZUP,
						[a.z + 0.057, a.z + 0.097, a.z + 0.137], 16))
	return out


## A ray that met nothing, tried again from 3 mm either side along the axis and 0.03 rad either way round: does either
## meet the parts? Then what it slipped through was a hairline crack (the pack's meshes have them along the mirror seam
## and under overlapping layers, invisible on screen), not a gap a ring of rays 15 degrees apart should report.
func _hairline(parts: Array, o: Vector3, dir: Vector3, axis: Vector3) -> bool:
	for s: float in [-1.0, 1.0]:
		var o2 := o + axis * 0.003 * s
		var d2 := dir.rotated(axis, 0.03 * s)
		for pr: Array in parts:
			var pts: PackedVector3Array = pr[1][0]
			var along := o2.dot(axis)
			for t in pts.size() / 3:
				var a := pts[t * 3]
				var b := pts[t * 3 + 1]
				var c := pts[t * 3 + 2]
				if minf(minf(a.dot(axis), b.dot(axis)), c.dot(axis)) > along + 0.001 or maxf(maxf(a.dot(axis), b.dot(axis)), c.dot(axis)) < along - 0.001:
					continue
				if Geometry3D.ray_intersects_triangle(o2, d2, a, b, c) != null:
					return true
	return false


## Rays out from an axis (through `center`, along `axis`) at each of `stations` (heights; along a sideways axis, the
## distance along it) in `n` directions, against the parts `ids`: gaps (no hit) and skin through
## gear (the outermost hit is a body surface with gear 0-1.5 cm under it; with `inner_part`, also that part's body
## surface just outside another part's -- the torso's neck outside the face's -- instead). One problem string per
## seam, or none. With `bare`, any ray whose outermost hit is a body surface counts (skin showing between two gear
## pieces).
func _ring_check(what: String, ids: Array, center: Vector3, axis: Vector3, stations: Array, n: int, inner_part := "",
		bare := false) -> Array:
	var parts := []
	for id: String in ids:
		parts.append([id, _tris(id)])
	var gaps := 0
	var pokes := 0
	var first := ""
	var at := []                                         # (with `bare`: the stations skin shows at)
	var vertical := axis == ZUP
	for st0: float in stations:
		# (a hair off the exact station, and round the trunk ~1 mm off the exact angles: the pack's meshes are mirror-
		# symmetric with a hairline seam at x = 0, and the region cuts leave edges exactly at the cut heights -- a ray
		# straight along either slips through; a real gap is centimetres wide)
		var st := st0 + 0.00003
		var o := Vector3(center.x, center.y, st) if vertical else center + axis * st
		var along := o.dot(axis)
		# (only the triangles crossing this station's plane)
		var near := []
		for pr: Array in parts:
			var pts: PackedVector3Array = pr[1][0]
			var flags: PackedByteArray = pr[1][1]
			for t in flags.size():
				var a := pts[t * 3].dot(axis)
				var bb := pts[t * 3 + 1].dot(axis)
				var c := pts[t * 3 + 2].dot(axis)
				if minf(minf(a, bb), c) <= along + 0.001 and maxf(maxf(a, bb), c) >= along - 0.001:
					near.append([pts[t * 3], pts[t * 3 + 1], pts[t * 3 + 2], flags[t] == 1, pr[0]])
		for i in n:
			var ang := TAU * i / n + (0.0123 if vertical else 0.0)
			var dir := Vector3(sin(ang), -cos(ang), 0) if vertical else Vector3(0, -cos(ang), sin(ang))
			var hits := []                                   # [distance, body surface?, part]
			for tr: Array in near:
				var h: Variant = Geometry3D.ray_intersects_triangle(o, dir, tr[0], tr[1], tr[2])
				if h != null:
					hits.append([(h as Vector3).distance_to(o), tr[3], tr[4]])
			if hits.is_empty():
				if _hairline(parts, o, dir, axis):
					continue                                 # (a hairline crack in the mesh: no gap)
				gaps += 1
				first = "%.3f/%d" % [st, rad_to_deg(ang)] if first == "" else first
				continue
			hits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var top: Array = hits[0]
			if top[1] and bare:
				pokes += 1
				if not at.has(st):
					at.append(st)
				first = "%.3f/%d %s skin showing" % [st, rad_to_deg(ang), top[2]] if first == "" else first
			elif top[1]:
				for hh: Array in hits.slice(1):
					if top[0] - hh[0] > 0.015:
						break
					# (at the neck a collar may sit into it: only the torso's skin outside the face's counts)
					if (inner_part == "" and not hh[1]) or (inner_part != "" and top[2] == inner_part and hh[1] and hh[2] != inner_part):
						pokes += 1
						first = "%.3f/%d %s over %s (%.1f cm)" % [st, rad_to_deg(ang), top[2], hh[2], (top[0] - hh[0]) * 100.0] if first == "" else first
						break
	if gaps == 0 and pokes == 0:
		return []
	return ["%s: %d gap(s), %d poke(s) (first at %s%s)" % [what, gaps, pokes, first,
		"; skin at %s" % ", ".join(at.map(func(z: float) -> String: return "%.2f" % z)) if not at.is_empty() else ""]]


## The head pieces fit together (rest pose): every face type of both frames, with every hairstyle (and bald) and every
## piece fitted to that face (facial hair, brows, scars, eyewear, paint, piercings), worn over the body's neck, ray-
## "rendered" from 8 angles with back faces culled like the part shader: a ray that meets a piece's back face and then
## nothing (or something 2 cm further on) is light leaking through a gap between pieces or a missing / flipped face
## (counted in patches: a lone pixel is a ray grazing a thin strand's tip).
## Also: every face type's nose stands out (tip vs the cheeks beside it, at least the pack faces' ~1.6 cm), no face
## has a mouth (the clean no-mouth style), the skin under the jaw carries the neck's normals (no dark ring at the join),
## and the creator shows the body types as male / female icon buttons (their names on hover, never "Frame A / B").
const LEAK_STEP := 0.005
const LEAK_MAX := 2                         # px per look (a grazing ray at a silhouette)
## the nose's bottom height per frame (the tip sits just above it)
const NOSE_BOTTOM_V4 := {"masculine": 1.637, "feminine": 1.63}
## (v6: the same generator-space height on the longer Synty face, tools/blender/build_v6_bodies.py's warp)
const NOSE_BOTTOM_V6 := {"masculine": 1.6003, "feminine": 1.5996}
func _head_seams() -> void:
	print("[creator] ---- head pieces: noses, no mouths, the neck join, light leaks")
	var noses := {}
	var mouths := {}
	var jaws := {}
	var leaks := []
	var looks := 0
	for body in CharacterParts.body_types():
		var neck: PackedVector3Array = _tris(CharacterParts.base_part(body, "torso"))[0]
		for face: String in CharacterParts.data().parts:
			var fp := CharacterParts.part(face)
			if fp.body != body or fp.slot != "head" or fp.get("class") != "player":
				continue
			var head: PackedVector3Array = _tris(face)[0]
			noses[face] = snappedf(_nose_projection(head, (NOSE_BOTTOM_V6 if SYNTY else NOSE_BOTTOM_V4)[body]) * 100.0, 0.1)
			var mi := (load(String(fp.scene)) as PackedScene).instantiate() as MeshInstance3D
			var mats := []
			for si in mi.mesh.get_surface_count():
				mats.append(String(mi.mesh.surface_get_material(si).resource_name))
			mouths[face] = not ("Lip" in mats or "Mouth" in mats)
			jaws[face] = _jaw_normals(mi.mesh as ArrayMesh, (NOSE_BOTTOM_V6 if SYNTY else NOSE_BOTTOM_V4)[body] - 0.028)
			mi.free()
			var pieces := [""]
			for id: String in CharacterParts.data().parts:
				var p := CharacterParts.part(id)
				if p.body == body and p.get("class") == "player" and (p.slot == "hair" or String(p.get("face", "")) == face):
					pieces.append(id)
			for id: String in pieces:
				var n := await _leak_pixels([head, neck] + ([_tris(id)[0]] if id != "" else []))
				looks += 1
				if n > LEAK_MAX:
					leaks.append("%s + %s: %d px" % [face, id if id != "" else "bald", n])
	# (v6: the same generated noses on a flat face whose cheeks stand further forward; Frame B's small "soft" one is 1.4)
	# (v7: the pack's own human head as Synty made it -- a small flat nose, ~0.6-0.8 cm)
	_check(noses.values().all(func(cm: float) -> bool: return cm >= (0.5 if V7 else 1.3 if V6 else 1.6)),
		"every face type's nose stands out (tip over the cheeks beside it, cm; the pack faces' were ~1.6, v7's own ~0.7): %s" % [noses])
	_check(mouths.values().all(func(ok: bool) -> bool: return ok), "no face type has a mouth (no Lip / Mouth surfaces: the face's own skin there) %s" % [mouths])
	# (v6: the head and the neck are the Synty figure's one flat-shaded surface, cut apart: no join to blend)
	_check(SYNTY or jaws.values().all(func(f: float) -> bool: return f >= 0.5),
		"the skin under every jaw shades like the neck under it (share of its faces with the neck's normals) %s" % [jaws])
	_check(leaks.is_empty(), "%d looks (every face type x every hairstyle, bald, and every piece fitted to the face), 8 views each: no light leaking between head pieces%s" % [
		looks, (": %s" % [leaks]) if not leaks.is_empty() else ""])
	# the creator's body type buttons: icons, their names on hover
	CharacterStore.root = STORE
	var creator: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(creator)
	await process_frame
	var shown := []
	var icons := true
	for body: String in creator._body_buttons:
		var b: Button = creator._body_buttons[body]
		icons = icons and b.icon != null and b.text == ""
		shown.append(b.tooltip_text)
	var texts := []
	for c: Node in creator.find_children("*", "", true, false):
		for prop in ["text", "tooltip_text"]:
			if prop in c and String(c.get(prop)).contains("Frame "):
				texts.append(String(c.get(prop)))
	root.remove_child(creator)
	creator.free()
	_check(icons and shown == ["Male", "Female"] and texts.is_empty(),
		"the creator's body types are male / female icon buttons (tooltips %s), \"Frame A / B\" shown nowhere %s" % [shown, texts])


## The nose's projection (m): how far the face's front surface stands out at the midline over the cheeks 3.6 cm to
## either side, at the most projecting height just above the nose bottom (rays from the front onto the face).
func _nose_projection(head: PackedVector3Array, nb: float) -> float:
	var front := func(x: float, z: float) -> float:
		var best := INF
		for t in range(0, head.size(), 3):
			var h: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, -1.0, z), Vector3(0, 1, 0), head[t], head[t + 1], head[t + 2])
			if h != null:
				best = minf(best, (h as Vector3).y)
		return best
	var most := 0.0
	for k in 6:
		var z := nb + 0.002 + k * 0.004
		most = maxf(most, (front.call(0.036, z) + front.call(-0.036, z)) * 0.5 - front.call(0.0, z))
	return most


## The share of the head's down-facing skin faces under `below` (the jaw, the chin) whose corners carry horizontal
## normals (the neck's).
func _jaw_normals(mesh: ArrayMesh, below: float) -> float:
	var under := 0
	var neck_like := 0
	for si in mesh.get_surface_count():
		if not String(mesh.surface_get_material(si).resource_name).begins_with("Skin"):
			continue
		var a := mesh.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var p0 := v[idx[t]] * 100.0
			var p1 := v[idx[t + 1]] * 100.0
			var p2 := v[idx[t + 2]] * 100.0
			var fn := (p2 - p0).cross(p1 - p0).normalized()       # (Godot's clockwise front faces)
			if (p0.z + p1.z + p2.z) / 3.0 > below or fn.z > -0.3:
				continue
			under += 1
			if [idx[t], idx[t + 1], idx[t + 2]].all(func(k: int) -> bool: return absf(n[k].z) < 0.2):
				neck_like += 1
	return float(neck_like) / maxf(under, 1)


## Pixels (over 8 views round the head) where light leaks through the pieces `parts` (triangle lists, metres).
func _leak_pixels(parts: Array) -> int:
	var stage := Node3D.new()
	root.add_child(stage)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for tri: PackedVector3Array in parts:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(tri)
		sh.backface_collision = true
		cs.shape = sh
		sb.add_child(cs)
		stage.add_child(sb)
	for v: Vector3 in parts[0]:                       # (the head's bounds: the neck under it isn't looked at)
		lo = lo.min(v)
		hi = hi.max(v)
	lo.z = maxf(lo.z, hi.z - 0.32)
	await physics_frame
	await physics_frame
	var ss := stage.get_world_3d().direct_space_state
	var c := (lo + hi) * 0.5
	var radius := Vector2(hi.x - lo.x, hi.y - lo.y).length() * 0.5 + 0.08
	var n := 0
	for view in 8:
		var ang := TAU * view / 8
		var outward := Vector3(-sin(ang), -cos(ang), 0)
		var right := Vector3(cos(ang), -sin(ang), 0)
		var w := int(radius * 2.0 / LEAK_STEP)
		var h := int((hi.z - lo.z + 0.06) / LEAK_STEP)
		var mask := PackedByteArray()
		mask.resize(w * h)
		for y in h:
			for x in w:
				var from := c + outward * (radius + 0.4) + right * ((x - w * 0.5) * LEAK_STEP) + Vector3(0, 0, lo.z - c.z + y * LEAK_STEP)
				var to := from - outward * (radius * 2.0 + 0.8)
				var q := PhysicsRayQueryParameters3D.create(from, to)
				q.hit_back_faces = true
				var any := ss.intersect_ray(q)
				if any.is_empty() or absf((any.normal as Vector3).dot(outward)) < 0.35:
					continue
				q.hit_back_faces = false
				var vis := ss.intersect_ray(q)
				var d_any := from.distance_to(any.position)
				if vis.is_empty() or from.distance_to(vis.position) - d_any > 0.02:
					mask[y * w + x] = 1
		# (a gap leaks as a patch; a lone pixel is a ray grazing a thin strand's tip)
		for y in h:
			for x in w:
				if mask[y * w + x] == 0:
					continue
				var around := 0
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						if (dx != 0 or dy != 0) and x + dx >= 0 and y + dy >= 0 and x + dx < w and y + dy < h:
							around += mask[(y + dy) * w + x + dx]
				n += 1 if around >= 2 else 0
	stage.queue_free()
	await physics_frame
	return n
