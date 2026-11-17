class_name CharacterParts
extends RefCounted
## The character creator's part library (data/character_parts.json): body types and their parts, each with a slot and
## a class ("player": offered to players; "npc_only": NPC appearances only). Excluded (fantasy) outfits are listed in
## the data as a record but have no part entries or files, so nothing can reach them.
##   outfit parts  torso / legs / feet / back: the packs' outfits (tools/convert_character_parts.gd): NPC looks only now
##   clothing      class "base": the plain undersuit and boots players wear where no gear is (base_part()); class
##                 "gear": parts worn by gear items -- the starter sets, the ragged line (torso / legs / feet, and the
##                 overlay slots shoulders / hands) -- from the clothing library (tools/blender/gear/build_clothing.py ->
##                 tools/convert_clothing_parts.gd); "colors": "named" parts say their colour roles by material name
##   head pieces   head (a bald face type), hair, facial_hair, brows, scar, eyewear, face_paint, piercing, headwear: the
##                 appearance library (tools/blender/gear/build_appearance.py -> tools/convert_appearance_parts.gd).
##                 Pieces with a "face" are fitted to that face type: they follow the face when it changes (fit()).
## legacy_heads maps the packs' old whole outfit heads (m_casual_head ...) onto pieces, for old saves and roster entries.

## THE BODY SWITCH. Which bodies every character is built on: project setting hollowfront/characters/body_version
## (project.godot), "v6" (the Synty POLYGON Starter bodies; the default), "v7" (the POLYGON Sci-Fi Worlds characters:
## stage 1, docs/V7_CREATOR.md) or "v4" (the earlier procedural bodies, kept as the fallback). Each version is a whole part library with the same ids -- bodies, faces, hair, worn gear, NPC pieces --
## so nothing else in the game knows which is in use: flip the setting and every player, NPC and companion is built
## on the other. (v6's library: tools/blender/build_v6_bodies.py -> tools/v6_convert_parts.gd -> tools/v6_refit_gear.gd.)
const VERSION_SETTING := "hollowfront/characters/body_version"
const PATHS := {"v4": "res://data/character_parts.json", "v6": "res://data/character_parts_v6.json",
	"v7": "res://data/character_parts_v7.json"}
const DEFAULT_VERSION := "v6"
const VERSION_ENV := "HOLLOWFRONT_BODY_VERSION"
const SLOTS: Array[String] = ["head", "hair", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing", "headwear",
	"torso", "legs", "feet", "back", "shoulders", "hands", "waist"]
## Slots every character has a part in (the rest are optional: "" = none / bald).
const REQUIRED_SLOTS: Array[String] = ["head", "torso", "legs", "feet"]
const HEAD_SLOTS: Array[String] = ["head", "hair", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing", "headwear"]
const OUTFIT_SLOTS: Array[String] = ["torso", "legs", "feet", "back"]
## Body slots a player character always shows the base layer in (when no gear covers them).
const BASE_SLOTS: Array[String] = ["torso", "legs", "feet"]
## Gear-only layers over the body (pauldrons, gloves): empty unless gear fills them.
const OVERLAY_SLOTS: Array[String] = ["shoulders", "hands", "waist"]
## Head pieces fitted to one face type.
const FACE_SLOTS: Array[String] = ["facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing"]
## What an empty optional slot is called in the creator.
const NONE_LABELS := {"hair": "Bald", "brows": "None", "facial_hair": "Clean-Shaven"}

static var _data: Dictionary = {}
static var _version := ""


## "v6" or "v4": the body version in use (the project setting; use_version() overrides it for a run).
static func version() -> String:
	if _version == "":
		_version = String(ProjectSettings.get_setting(VERSION_SETTING, DEFAULT_VERSION))
		if OS.get_environment(VERSION_ENV) != "":           # (a run on the other bodies without editing the project)
			_version = OS.get_environment(VERSION_ENV)
		if not PATHS.has(_version):
			push_error("CharacterParts: unknown body version '%s' (using %s)" % [_version, DEFAULT_VERSION])
			_version = DEFAULT_VERSION
	return _version


## Builds from another version's library from here on (tools and tests: the game reads the project setting). Models
## already built keep their parts.
static func use_version(v: String) -> void:
	_version = v if PATHS.has(v) else DEFAULT_VERSION
	_data = {}
	CharacterBuilder._body_height.clear()


## The versions built on the Synty POLYGON rig (v6 and v7 share its skeleton bone for bone): they play the Synty clip
## library (CharacterCatalog.animation_library) and its sitting offsets.
const SYNTY_RIG := ["v6", "v7"]


static func synty_rig() -> bool:
	return version() in SYNTY_RIG


static func path() -> String:
	return String(PATHS[version()])


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path()))
		_data = parsed if parsed is Dictionary else {}
	return _data


## A part id as this library knows it: ids it dropped ("migrate": a style that could not be carried over) become their
## nearest style; anything else is returned as it is. Old looks pass through this (CharacterAppearance.from_dict).
static func migrated(id: String) -> String:
	return String(data().get("migrate", {}).get(id, id))


## Body type ids, in display-name order (Frame A, Frame B).
static func body_types() -> Array:
	var ids: Array = data().get("body_types", {}).keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return body_name(a) < body_name(b))
	return ids


static func body_name(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("display_name", body.capitalize()))


## What players see for a body type (the creator's icon buttons' tooltips, character select): "Male" / "Female".
## body_name() ("Frame A" / "Frame B") is for tools and data only, never shown to players.
static func body_label(body: String) -> String:
	return {"masculine": "Male", "feminine": "Female"}.get(body, body.capitalize())


static func body_scene(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("scene", ""))


## The body type's template outfit (its default look).
static func template_outfit(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("template", "Casual")).to_lower()


static func part(id: String) -> Dictionary:
	return data().get("parts", {}).get(id, {})


static func has_part(id: String) -> bool:
	return data().get("parts", {}).has(id)


## Part ids for `body` / `slot` whose class is in `classes`, in data order; with `face`, only pieces fitted to that face
## (or to none).
static func parts_for(body: String, slot: String, classes: Array = ["player"], face := "") -> Array[String]:
	var out: Array[String] = []
	var parts: Dictionary = data().get("parts", {})
	for id in parts:
		var p: Dictionary = parts[id]
		if p.body == body and p.slot == slot and classes.has(p.class) and (face == "" or String(p.get("face", face)) == face):
			out.append(String(id))
	return out


## The base layer part (class "base": the undersuit, basic boots) of `body` for `slot`, "" if none.
static func base_part(body: String, slot: String) -> String:
	for id in data().get("parts", {}):
		var p: Dictionary = data().parts[id]
		if p.body == body and p.slot == slot and p.get("class", "") == "base":
			return String(id)
	return ""


## The same piece (body, slot, style) fitted to `face`: `id` itself if it has no face or already fits; "" if none.
static func fit(id: String, face: String) -> String:
	var p := part(id)
	if p.is_empty() or not p.has("face") or String(p.face) == face:
		return id if not p.is_empty() else ""
	var parts: Dictionary = data().get("parts", {})
	for other in parts:
		var q: Dictionary = parts[other]
		if q.body == p.body and q.slot == p.slot and q.get("style") == p.get("style") and String(q.get("face", "")) == face:
			return String(other)
	return ""


## How an old whole outfit head (m_casual_head ...) maps onto pieces: {head, hair, brows, facial_hair, headwear}.
static func legacy_head(id: String) -> Dictionary:
	return data().get("legacy_heads", {}).get(id, {})


## Every outfit id (as the pack names it, lower case) of `body` in `classes`.
static func outfits_for(body: String, classes: Array = ["player"]) -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in data().get("outfits", []):
		if o.body == body and classes.has(o.class) and not out.has(o.outfit):
			out.append(String(o.outfit))
	return out


## The part of `outfit` for an outfit slot on `body` ("" if that outfit has none).
static func outfit_part(body: String, outfit: String, slot: String) -> String:
	for id in data().get("parts", {}):
		var p: Dictionary = data().parts[id]
		if p.body == body and p.get("outfit", "") == outfit and p.slot == slot:
			return String(id)
	return ""


## The old head id of `outfit` on `body` (a legacy_heads key), "" if none.
static func outfit_head(body: String, outfit: String) -> String:
	for id in data().get("legacy_heads", {}):
		if String(id).ends_with("_%s_head" % outfit) and part(String(data().legacy_heads[id].get("head", ""))).get("body", "") == body:
			return String(id)
	return ""


## A part's display name: the piece's own ("Short Crop") or "Spacesuit Torso" for outfit parts.
static func display_name(id: String) -> String:
	var p := part(id)
	if p.is_empty():
		return "None"
	if p.has("name"):
		return String(p.name)
	return "%s %s" % [String(p.get("outfit", id)).capitalize(), String(p.get("slot", "")).capitalize()]
