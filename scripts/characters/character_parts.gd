class_name CharacterParts
extends RefCounted
## The character creator's part library (data/character_parts.json, written by tools/convert_character_parts.gd):
## body types and their converted parts, each with a slot (head / torso / legs / feet / back) and a class ("player":
## offered to players; "npc_only": NPC appearances only). Excluded (fantasy) outfits are listed in the data as a record
## but have no part entries or files, so nothing can reach them.

const PATH := "res://data/character_parts.json"
const SLOTS: Array[String] = ["head", "torso", "legs", "feet", "back"]
## Slots every character has a part in (back is optional).
const REQUIRED_SLOTS: Array[String] = ["head", "torso", "legs", "feet"]

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


## Body type ids, in display-name order (Frame A, Frame B).
static func body_types() -> Array:
	var ids: Array = data().get("body_types", {}).keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return body_name(a) < body_name(b))
	return ids


static func body_name(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("display_name", body.capitalize()))


static func body_scene(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("scene", ""))


## The body type's template outfit (its default look).
static func template_outfit(body: String) -> String:
	return String(data().get("body_types", {}).get(body, {}).get("template", "Casual")).to_lower()


static func part(id: String) -> Dictionary:
	return data().get("parts", {}).get(id, {})


static func has_part(id: String) -> bool:
	return data().get("parts", {}).has(id)


## Part ids for `body` / `slot` whose class is in `classes`, in data order.
static func parts_for(body: String, slot: String, classes: Array = ["player"]) -> Array[String]:
	var out: Array[String] = []
	var parts: Dictionary = data().get("parts", {})
	for id in parts:
		var p: Dictionary = parts[id]
		if p.body == body and p.slot == slot and classes.has(p.class):
			out.append(String(id))
	return out


## Every outfit id (as the pack names it, lower case) of `body` in `classes`.
static func outfits_for(body: String, classes: Array = ["player"]) -> Array[String]:
	var out: Array[String] = []
	for o: Dictionary in data().get("outfits", []):
		if o.body == body and classes.has(o.class) and not out.has(o.outfit):
			out.append(String(o.outfit))
	return out


## The part of `outfit` for `slot` on `body` ("" if that outfit has none).
static func outfit_part(body: String, outfit: String, slot: String) -> String:
	for id in data().get("parts", {}):
		var p: Dictionary = data().parts[id]
		if p.body == body and p.outfit == outfit and p.slot == slot:
			return String(id)
	return ""


## "Spacesuit Head" for a part id.
static func display_name(id: String) -> String:
	var p := part(id)
	return "%s %s" % [String(p.get("outfit", id)).capitalize(), String(p.get("slot", "")).capitalize()] if not p.is_empty() else "None"
