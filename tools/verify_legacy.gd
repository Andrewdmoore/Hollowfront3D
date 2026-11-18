extends SceneTree
## Retired assets check (headless): godot --headless --path . -s res://tools/verify_legacy.gd
## Nothing the game ships or saves still points at a retired asset:
##  - the old primitive baton prop (assets/props/held/baton.tscn, [item.baton], held_item "baton"): the Soldier holds the
##    gear catalog's Scrap Baton; the Corpsman's Scrap MedStaff and the placeholder Salvager Helmet (the "cone"): only
##    Item's migration tables may name them; the old base bodies: the player is built from the v2 base parts (no whole
##    pack model on [player]), every base part is the v2 build (the clothing library's base piece, skinned from the
##    frame's body_ref.json, no shape keys; v6 / v7: their own base layer, no shape keys), base_bodies/ holds only the
##    v2 source and the v5 stage-1 build (not loaded by the game)
##  - data, scenes, scripts and assets (not the packs) are searched, and the file names under assets/
##  - saves: a save written before these were retired (an equipped Scrap MedStaff, a Salvager Helmet, a Scrap Baton
##    saved without its gear_id) loads as the current items and saves back without them; every test save left in
##    user://test_runs is clean too (the player's own saves are never opened)
##  - in game: a Soldier test character holds the Scrap Baton gear model, and still does with a melee weapon that has
##    no model of its own (the class's held_item), never a prop

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

## Retired names, matched case-insensitively -> the files that may still name them (migration tables)
const RETIRED := {
	"props/held/baton": [],
	"item.baton": [],
	"medstaff": ["res://scripts/items/item.gd"],
	"salvager_helmet": ["res://scripts/items/item.gd"],
	"salvager helmet": ["res://scripts/items/item.gd"],          # (the retired cone -- not the Salvager gear family)
}
const SEARCH := ["res://data", "res://scenes", "res://scripts", "res://assets"]
const SKIP := ["res://assets/packs"]
const TEXT := ["json", "cfg", "tscn", "tres", "gd", "gdshader", "import", "md"]

var _ok := true


func _initialize() -> void:
	if not TestEnv.start(self, "verify_legacy", "soldier"):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[legacy]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	print("[legacy] ---- data, scenes, scripts, assets")
	var files: Array[String] = []
	for d: String in SEARCH:
		_collect(d, files)
	var hits := []
	var held_re := RegEx.create_from_string("held_item\"?\\s*[:=]\\s*\"baton\"")
	for f in files:
		var lower := f.to_lower()
		if not f.get_extension() in TEXT:
			if lower.get_file().contains("medstaff") or lower.get_file().contains("salvager_helmet") \
					or lower.get_file().begins_with("baton."):          # (the old prop; family batons are fine)
				hits.append(f)
			continue
		var text := FileAccess.get_file_as_string(f).to_lower()
		for word: String in RETIRED:
			if text.contains(word) and not f in RETIRED[word]:
				hits.append("%s (%s)" % [f, word])
		if held_re.search(text):
			hits.append("%s (held_item baton)" % f)
	_check(hits.is_empty() and not FileAccess.file_exists("res://assets/props/held/baton.tscn"),
		"%d files searched: no old baton prop, MedStaff or Salvager cone outside Item's migration tables %s" % [files.size(), hits])
	var held := {}
	for c: String in PlayerStats.class_table():
		var row: Variant = PlayerStats.class_table()[c]
		if row is Dictionary and row.has("starter_weapon"):
			held[c] = String(row.get("held_item", ""))
	var held_ok := held.values().all(func(h: String) -> bool:
		return h == "" or CharacterCatalog.config().has_section("item." + h) or GearCatalog.has_model(h))
	_check(held_ok and held.get("soldier") == "scrap_baton", "every class's held_item is a prop or a gear model; the Soldier's is the Scrap Baton %s" % [held])
	var v2 := {}
	for body in CharacterParts.body_types():
		for slot in CharacterParts.BASE_SLOTS:
			var id := CharacterParts.base_part(body, slot)
			var p := CharacterParts.part(id)
			var mi := (load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D
			var keys: int = mi.mesh.get_blend_shape_count()
			mi.free()
			# (v4's base parts are the v2 build; v6 / v7 have their own base layer -- the Synty bodies, the v7 undersuit --
			# so there the check is only: one base piece per region, class "base", no shape keys)
			if CharacterParts.version() == "v4":
				v2[id] = String(p.get("source", "")) == "res://assets/gear/clothing/%s/base_%s.glb" % [body, slot] and keys == 0 					and FileAccess.file_exists("res://assets/gear/clothing/%s/body_ref.json" % body)
			else:
				v2[id] = String(p.get("class", "")) == "base" and keys == 0
	# base_bodies/: the v2 source and the v5 stage-1 build (tools/blender/build_base_bodies_v5.py: a review source the game
	# never loads); Blender's own backups (*.blend1, git-ignored) aside
	var sources := Array(DirAccess.get_files_at("res://assets/characters/base_bodies")).filter(func(f: String) -> bool:
		return f.ends_with(".blend"))
	_check(CharacterCatalog.model_for("player") == "" and v2.values().all(func(x: bool) -> bool: return x)
			and sources == ["base_bodies_v2.blend", "base_bodies_v5.blend"],
		"old base bodies gone: no whole pack model on [player] (%s), the base parts are the v2 build %s, base_bodies/ %s" % [
			CharacterCatalog.model_for("player"), v2, sources])

	print("[legacy] ---- saves")
	var fixture := TestEnv.dir().path_join("pre_migration.save.json")
	var f := FileAccess.open(fixture, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "player_class": "soldier", "xp": 99999999.0, "credits": 3,
		"equipped": {"primary_weapon": {"item_name": "Scrap MedStaff", "slot_type": "primary_weapon", "rarity": 2, "weapon_speed": 3.2, "weapon_damage": 3.0},
			"headgear": {"item_name": "Hardened Salvager Helmet", "gear_id": "salvager_helmet", "slot_type": "headgear", "rarity": 2, "armor": 9}},
		"inventory": [{"item_name": "Scrap Baton", "slot_type": "primary_weapon", "weapon_speed": 2.8, "weapon_damage": 5.0, "power": 1.0}]}))
	f.close()
	var ql := QuestLog.instance()
	var keep := QuestLog.save_path
	ql.use_save(fixture)
	var w := ql.gear.get_item("primary_weapon")
	var hat := ql.gear.get_item("headgear")
	var bag: Item = ql.bags.slots[0]
	ql.save_game()
	var resaved := FileAccess.get_file_as_string(fixture).to_lower()
	_check(w != null and w.gear_id == "scrap_injector" and hat != null and hat.gear_id == "tactical_helmet" and bag != null and bag.gear_id == "scrap_baton"
			and not resaved.contains("medstaff") and not resaved.contains("salvager_helmet") and not resaved.contains("salvager helmet"),
		"a pre-migration save loads as the current items (%s, %s, %s in the bags) and saves back without the retired ones" % [
			w.item_name if w else "-", hat.item_name if hat else "-", bag.item_name if bag else "-"])
	ql.use_save(keep)
	var dirty := []
	var saves: Array[String] = []
	_collect(TestEnv.ROOT, saves)
	for s in saves:
		if s.get_extension() == "json":
			var t := FileAccess.get_file_as_string(s).to_lower()
			if t.contains("medstaff") or t.contains("salvager_helmet") or t.contains("salvager helmet") or t.contains("props/held/baton"):
				dirty.append(s)
	_check(dirty.is_empty(), "%d test saves under %s, none naming a retired item %s" % [saves.size(), TestEnv.ROOT, dirty])

	print("[legacy] ---- in game")
	var player: Node3D = load("res://scenes/test/test_player_3d.tscn").instantiate()
	root.add_child(player)
	for i in 4:
		await process_frame
	var model := player.get_node("Visual/Model") as Node3D
	var starter: Item = ql.gear.get_item("primary_weapon")
	var holds_gear := _holds_scrap_baton(model)
	var club := Item.from_dict({"item_name": "Rusty Club", "slot_type": "primary_weapon", "weapon_speed": 2.6, "weapon_damage": 5.0})
	ql.gear.slots["primary_weapon"] = club
	ql.equipment_changed.emit()
	for i in 4:
		await process_frame
	model = player.get_node("Visual/Model") as Node3D
	var fallback := _holds_scrap_baton(model)
	_check(starter != null and starter.gear_id == "scrap_baton" and holds_gear and fallback,
		"the Soldier test character (current look: %s) holds the Scrap Baton gear model (%s), and still does with a model-less melee weapon (%s, held_item %s)" % [
			CharacterBuilder.appearance_of(model) != null, starter.item_name if starter else "-", club.gear_id if club.gear_id != "" else "no model",
			player.held_item_id()])
	player.queue_free()
	await process_frame
	print("[legacy] all ok: %s" % _ok)
	quit(0 if _ok else 1)


## The model holds the gear catalog's Scrap Baton (its Socket_Grip) and no prop.
func _holds_scrap_baton(model: Node3D) -> bool:
	var att := model.find_child("Held_scrap_baton", true, false)
	return att != null and att.find_child("Socket_Grip", true, false) != null and model.find_child("Held_baton", true, false) == null


func _collect(dir: String, out: Array[String]) -> void:
	if dir in SKIP or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
