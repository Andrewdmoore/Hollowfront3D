class_name CharacterStore
extends RefCounted
## The player's characters: name, class, CharacterAppearance (as a plain dictionary) and their own progress save. Stored
## locally now (user://characters/roster.json + one QuestLog save per character); everything goes through this class
## with dictionary records, so an online backend (Nakama storage objects) can replace the file I/O later without the
## screens changing.
##   record: {"id", "name", "class", "appearance": {...}, "created": unix time, "level": cached for the list,
##            "intro_seen": false until its first Play has shown the intro (records from before the intro have none:
##            they've seen it)}
## CharacterStore.active is the character being played (set by the character select screen; empty when a scene is run
## on its own, e.g. by the verify scripts: the player then uses data/npc_roster.cfg [player]).

const NAME_MIN := 3
const NAME_MAX := 14
## The save the outpost test used before characters existed (migrated into a character once).
const LEGACY_SAVE := "user://hollowfront3d_save.json"

## Where the roster and the saves live (tests point it elsewhere).
static var root := "user://characters"
## The character in play ({} = none chosen).
static var active: Dictionary = {}
## The character the creator just made (character select selects it).
static var last_created := ""


static func _roster_path() -> String:
	return root.path_join("roster.json")


## Every character, oldest first. Characters made while the creator offered headwear, outfits or body sliders are
## migrated here (once, saved back): hats and helmets are Headgear items now (they don't get one), clothing is gear --
## the look keeps the base layer (undersuit, basic boots) and the class's starter set is equipped on the character's
## next load -- and every body is its frame's neutral one (saved height / build / muscle / body fat cleared); NPC
## accessories never stay on a player look.
static func list() -> Array:
	var p := _roster_path()
	if not FileAccess.file_exists(p):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	var all: Array = parsed if parsed is Array else []
	var changed := false
	for r: Dictionary in all:
		var app := appearance_of(r)
		var old: Dictionary = r.get("appearance", {})
		var outfit_changed := (CharacterParts.OUTFIT_SLOTS + CharacterParts.OVERLAY_SLOTS).any(func(s: String) -> bool:
			return String(old.get(s, "")) != String(app.get(s)))
		var sliders := CharacterAppearance.SLIDER_KEYS.any(func(k: String) -> bool: return old.has(k))
		if app.headwear != "" or outfit_changed or sliders or old.has("accessories"):
			app.headwear = ""
			r.appearance = app.to_dict()
			changed = true
	if changed:
		_write(all)
	return all


static func get_record(id: String) -> Dictionary:
	for r: Dictionary in list():
		if r.id == id:
			return r
	return {}


## Why `name` can't be a character's name ("" = it can): letters only, NAME_MIN..NAME_MAX long, not taken.
static func name_problem(name: String, ignore_id := "") -> String:
	if name.length() < NAME_MIN or name.length() > NAME_MAX:
		return "Names are %d to %d letters." % [NAME_MIN, NAME_MAX]
	var re := RegEx.create_from_string("^[A-Za-z]+$")
	if re.search(name) == null:
		return "Letters only, please."
	for r: Dictionary in list():
		if r.id != ignore_id and String(r.name).to_lower() == name.to_lower():
			return "%s is already taken." % name
	return ""


## A new character (name checked, appearance must be a valid player look); {} with `error` set if refused.
static func create(name: String, class_id: String, appearance: CharacterAppearance) -> Dictionary:
	var problem := name_problem(name)
	if problem == "" and not PlayerStats.class_table().has(class_id):
		problem = "Unknown class %s." % class_id
	if problem == "" and (appearance == null or not appearance.is_valid(["player"])):
		problem = "That look isn't available to players."
	if problem != "":
		return {"error": problem}
	var look := CharacterAppearance.from_dict(appearance.to_dict()).dress_base()     # (clothing is gear: the base layer)
	var rec := {"id": "c%d%04d" % [int(Time.get_unix_time_from_system()), randi() % 10000], "name": name, "class": class_id,
		"appearance": look.to_dict(), "created": int(Time.get_unix_time_from_system()), "level": 1, "intro_seen": false}
	var all := list()
	all.append(rec)
	_write(all)
	return rec


## The intro has played for character `id` (CharacterSelect: before its first Play).
static func mark_intro_seen(id: String) -> void:
	var rec := get_record(id)
	if rec.is_empty():
		return
	rec["intro_seen"] = true
	update(rec)


static func update(rec: Dictionary) -> void:
	var all := list()
	for i in all.size():
		if all[i].id == rec.id:
			all[i] = rec
	_write(all)


## Removes the character and its save.
static func delete(id: String) -> void:
	_write(list().filter(func(r: Dictionary) -> bool: return r.id != id))
	var s := save_path(id)
	if FileAccess.file_exists(s):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(s))
	if active.get("id", "") == id:
		active = {}


## The character's own progress save (QuestLog).
static func save_path(id: String) -> String:
	return root.path_join("%s.save.json" % id)


## The record's look; a look saved while the creator still offered outfits gets the base layer instead (clothing is gear:
## the character's class starter set is equipped on its next load).
static func appearance_of(rec: Dictionary) -> CharacterAppearance:
	return CharacterAppearance.from_dict(rec.get("appearance", {})).dress_base()


## Plays `id`: it becomes `active`, and QuestLog switches to its save.
static func play(id: String) -> void:
	active = get_record(id)
	QuestLog.instance().use_save(save_path(id))
	if String(active.get("class", "")) != "" and QuestLog.instance().player_class == "":
		QuestLog.instance().player_class = String(active.class)


## Once, with no characters yet: the pre-character test save becomes a character (its class, the old Spacesuit look),
## its progress copied to the character's save. Returns the record ({} if there was nothing to migrate).
static func migrate_legacy(legacy_path := LEGACY_SAVE) -> Dictionary:
	if not list().is_empty() or not FileAccess.file_exists(legacy_path):
		return {}
	var save: Variant = JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
	if not save is Dictionary:
		return {}
	var class_id := String(save.get("player_class", ""))
	if class_id == "":
		class_id = String(CharacterCatalog.get_value("player", "class", "operator"))
	var look := CharacterAppearance.from_outfit("masculine", "spacesuit")
	look.headwear = ""                            # (the helmet is a Headgear item now)
	if not look.is_valid():                       # (a library without that outfit -- v7: the default look)
		look = CharacterAppearance.default_for("masculine")
	var rec := create("Pioneer", class_id, look)
	if rec.has("error"):
		return {}
	rec.level = PlayerStats.level_for_xp(float(save.get("xp", 0.0)))
	update(rec)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	var f := FileAccess.open(save_path(rec.id), FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(legacy_path))
	f.close()
	return rec


static func _write(all: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	var f := FileAccess.open(_roster_path(), FileAccess.WRITE)
	f.store_string(JSON.stringify(all, "\t"))
	f.close()
