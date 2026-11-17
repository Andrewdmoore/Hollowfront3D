extends RefCounted
## Switches the character part library a TOOL builds from, between the game's (v4, data/character_parts.json) and the
## v6 preview (data/character_parts_v6.json, tools/v6_convert_parts.gd). The game never calls this: v6 is preview only.
##   const V6 := preload("res://tools/v6_env.gd")
##   V6.use("v6")   ...CharacterBuilder.build(...) builds Synty-bodied characters...   V6.use("v4")
## Both libraries use the same body type ids, so everything cached per body type is dropped on a switch.

const PATHS := {"v4": "res://data/character_parts.json", "v6": "res://data/character_parts_v6.json"}


static func use(version: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(String(PATHS[version])))
	CharacterParts._data = parsed if parsed is Dictionary else {}
	CharacterBuilder._body_height.clear()


## A player look in the library in use, from a seed: the creator's Randomize.
static func random_look(body: String, rng_seed: int) -> CharacterAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in 200:
		var a := CharacterAppearance.random(rng)
		if a.body_type == body:
			return a
	return CharacterAppearance.default_for(body)
