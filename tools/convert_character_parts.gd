extends SceneTree
## Character creator parts (gear library Phase 4): classifies every outfit of the two Quaternius packs in
## assets/packs/Characters/ (raw, not in git) and converts the usable ones into committed project files the game loads:
##   assets/characters/bodies/<body>.scn          the body type's skeleton (%GeneralSkeleton, SkeletonProfileHumanoid
##                                                bones: plays the shared animation library), no meshes
##   assets/characters/parts/<body>/<id>.scn      one skinned part (a MeshInstance3D: mesh, skin bound by bone name,
##                                                its original flat-colour materials, which the game turns into tintable
##                                                shader materials by name: CharacterBuilder)
##   data/character_parts.json                    body types, every outfit with its class and reason, the converted
##                                                parts, and what was excluded (never converted)
## Classes: "player" (modern / sci-fi / frontier: spacesuits, tactical, workwear, casual, suits, punk, field gear) --
## the creator offers these; "npc_only" (modern but not a player look: farmer, beach, formal) -- NPC appearances only;
## "excluded" (fantasy / medieval: crowns, armour, witches, robes, swords, masks) -- never converted.
## Run with the packs on disk, after tools/setup_character_import.gd + --import (the humanoid BoneMaps):
##   godot --headless --path . -s res://tools/convert_character_parts.gd   then   godot --headless --path . --import
## The outfits' heads aren't converted here: tools/blender/gear/build_appearance.py splits them into faces, hair and
## headwear, and tools/convert_appearance_parts.gd (run after this) adds those to data/character_parts.json.

const MEN := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Humanoid Rig/Individual Characters/FBX/"
const WOMEN := "res://assets/packs/Characters/Ultimate Modular Women - April 2022/Humanoid Rigs/Individual Characters/FBX/"
const PARTS_DIR := "res://assets/characters/parts"
const BODIES_DIR := "res://assets/characters/bodies"
const FixSkeletons := preload("res://tools/fix_body_skeletons.gd")
const OUT_JSON := "res://data/character_parts.json"

## body id -> [display name, pack dir, template outfit (whose skeleton becomes the body), id prefix]
const BODIES := {
	"masculine": ["Frame A", MEN, "Casual", "m"],
	"feminine": ["Frame B", WOMEN, "Casual", "f"],
}
## [body, outfit file stem, class, reason]
const OUTFITS := [
	["masculine", "Adventurer", "player", "field gear: rugged shirt, cargo trousers, boots, backpack"],
	["masculine", "Beach", "npc_only", "modern, but beachwear isn't a frontier look"],
	["masculine", "Casual", "player", "casual hoodie, jeans, sneakers"],
	["masculine", "Casual2", "player", "casual shirt and jeans"],
	["masculine", "Farmer", "npc_only", "modern farmhand with straw hat: an NPC look"],
	["masculine", "King", "excluded", "fantasy: crown, plate armour, metal boots"],
	["masculine", "Punk", "player", "punk: jacket, mohawk"],
	["masculine", "Spacesuit", "player", "sci-fi spacesuit and helmet"],
	["masculine", "Suit", "player", "business suit"],
	["masculine", "Swat", "player", "tactical armour and visored helmet"],
	["masculine", "Worker", "player", "workwear: hi-vis vest, hard hat"],
	["feminine", "Adventurer", "player", "field gear: shirt, shorts over leggings, boots"],
	["feminine", "Casual", "player", "casual top, trousers, sneakers"],
	["feminine", "Formal", "npc_only", "modern evening dress: not a frontier look"],
	["feminine", "Medieval", "excluded", "fantasy: medieval dress and corset"],
	["feminine", "Punk", "player", "punk: jacket, dyed hair"],
	["feminine", "SciFi", "player", "sci-fi bodysuit with armour plates"],
	["feminine", "Soldier", "player", "tactical vest, combat trousers, boots"],
	["feminine", "Suit", "player", "business suit"],
	["feminine", "Witch", "excluded", "fantasy: witch robe and pointed hat"],
	["feminine", "Worker", "player", "workwear: hi-vis vest, hard hat"],
]
## Pack files that aren't outfits: [file, class, reason]
const EXTRAS := [
	["Men / Separate Skeletal Meshes / Horse/Horse_Head.fbx", "excluded", "a horse-head mask"],
	["Men / Separate Skeletal Meshes / Weapons/Sword.fbx", "excluded", "fantasy sword"],
	["Women / Separate Skeletal Meshes / Sword.fbx", "excluded", "fantasy sword"],
	["Men / Separate Skeletal Meshes / Weapons/Pistol.fbx", "not_a_part", "a weapon: weapons come from the gear library"],
	["Women / Separate Skeletal Meshes / Gun.fbx", "not_a_part", "a weapon: weapons come from the gear library"],
	["Men + Women / Separate Skeletal Meshes / <outfit>/*", "not_a_part", "the same parts on the non-humanoid IK rig: the Humanoid Rig versions are used"],
]
const SLOT_SUFFIXES := {"_Head": "head", "_Body": "torso", "_Legs": "legs", "_Pants": "legs", "_Feet": "feet", "Backpack": "back"}


func _initialize() -> void:
	var out := {"_about": "Character creator parts, written by tools/convert_character_parts.gd from the Quaternius packs (assets/packs/, not in git; source paths are a record only, the game never reads them). body_types: skeleton scene per body type. outfits: every outfit of both packs with its class (player: the creator offers it; npc_only: NPC appearances only; excluded: fantasy / medieval, never converted) and why. parts: the converted parts (id -> body, slot, outfit, class, scene). extras: pack files that aren't outfits.",
		"body_types": {}, "outfits": [], "parts": {}, "extras": []}
	var failed := 0
	for body in BODIES:
		var b: Array = BODIES[body]
		var tpl := (load(String(b[1]) + String(b[2]) + ".fbx") as PackedScene).instantiate()
		if tpl.get_node_or_null("%GeneralSkeleton") == null:
			push_error("%s: no %%GeneralSkeleton: run tools/setup_character_import.gd and --import" % body)
			quit(1)
			return
		for mi in tpl.find_children("*", "MeshInstance3D", true, false):
			mi.get_parent().remove_child(mi)
			mi.free()
		FixSkeletons.fix(tpl.get_node("%GeneralSkeleton"))     # (Frame B's thighs hang off Root in the pack: onto Hips)
		var body_path := "%s/%s.scn" % [BODIES_DIR, body]
		failed += int(not _save(tpl, body_path))
		out.body_types[body] = {"display_name": b[0], "scene": body_path, "template": String(b[2])}
	for row: Array in OUTFITS:
		var body: String = row[0]
		var stem: String = row[1]
		var cls: String = row[2]
		var src := String(BODIES[body][1]) + stem + ".fbx"
		var outfit := {"body": body, "outfit": stem.to_lower(), "class": cls, "reason": row[3], "source": src.trim_prefix("res://"), "parts": []}
		var scene := (load(src) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var slot := ""
			for suf in SLOT_SUFFIXES:
				if String(mi.name).ends_with(suf):
					slot = SLOT_SUFFIXES[suf]
			if slot == "":
				push_error("%s: can't tell the slot of %s" % [src, mi.name])
				failed += 1
				continue
			var id := "%s_%s_%s" % [BODIES[body][3], stem.to_lower(), slot]
			outfit.parts.append(id)
			if cls == "excluded":
				continue                      # never converted
			if slot == "head":
				continue                      # split into appearance pieces (faces, hair, ...): convert_appearance_parts.gd
			var part := MeshInstance3D.new()
			part.name = id
			part.mesh = mi.mesh
			part.skin = mi.skin
			part.skeleton = NodePath("..")    # (the parent skeleton once CharacterBuilder adds it)
			part.transform = mi.transform
			var path := "%s/%s/%s.scn" % [PARTS_DIR, body, id]
			failed += int(not _save(part, path))
			out.parts[id] = {"body": body, "slot": slot, "outfit": stem.to_lower(), "class": cls, "scene": path, "mesh": String(mi.name)}
		out.outfits.append(outfit)
		scene.free()
	for e: Array in EXTRAS:
		out.extras.append({"file": e[0], "class": e[1], "reason": e[2]})
	var f := FileAccess.open(OUT_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	var counts := {}
	for id in out.parts:
		var key := "%s/%s" % [out.parts[id].body, out.parts[id].class]
		counts[key] = int(counts.get(key, 0)) + 1
	print("[parts] %d parts converted %s, %d outfits classified, %d failed -> %s" % [out.parts.size(), counts, out.outfits.size(), failed, OUT_JSON])
	quit(1 if failed > 0 else 0)


## Saves `root` (owning all its children) as a self-contained scene; true if it has no dependency outside the project's
## committed assets.
func _save(root: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	_own(root, root)
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/"))
	if err != OK or not outside.is_empty():
		push_error("%s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true


func _own(node: Node, root: Node) -> void:
	for c in node.get_children():
		c.owner = root
		_own(c, root)
