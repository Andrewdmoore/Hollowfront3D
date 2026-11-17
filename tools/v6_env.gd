extends RefCounted
## Switches the character part library a TOOL builds from for the rest of its run (CharacterParts.use_version): v6
## (data/character_parts_v6.json, the game's default) or v4 (data/character_parts.json, the fallback). The game itself
## reads the project setting hollowfront/characters/body_version.
##   const V6 := preload("res://tools/v6_env.gd")
##   V6.use("v6")   ...CharacterBuilder.build(...) builds Synty-bodied characters...   V6.use("v4")
## Both libraries use the same body type ids, so everything cached per body type is dropped on a switch.

static func use(version: String) -> void:
	CharacterParts.use_version(version)


## A player look in the library in use, from a seed: the creator's Randomize.
static func random_look(body: String, rng_seed: int) -> CharacterAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in 200:
		var a := CharacterAppearance.random(rng)
		if a.body_type == body:
			return a
	return CharacterAppearance.default_for(body)
