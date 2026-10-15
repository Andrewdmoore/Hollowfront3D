extends SceneTree
## Converts the character models the game uses from the raw asset packs (assets/packs/, not in git) into committed,
## self-contained scenes the game loads: for every [model.<id>] in data/npc_roster.cfg, its `source` (the pack's FBX,
## imported with the humanoid BoneMap by tools/setup_character_import.gd, so its skeleton is %GeneralSkeleton with
## SkeletonProfileHumanoid bone names) is instantiated and saved, meshes / skins / materials bundled in, as `scene`
## (assets/characters/models/<id>.scn). The game never touches assets/packs/.
## Run after adding or re-importing a model (needs the packs on disk):
##   godot --headless --path . -s res://tools/setup_character_import.gd   (BoneMap into the pack FBX .import files)
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/convert_character_models.gd
##   godot --headless --path . --import                                  (the new .scn files)

const CONFIG := "res://data/npc_roster.cfg"
const OUT_DIR := "res://assets/characters/models"


func _initialize() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG) != OK:
		push_error("can't read " + CONFIG)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failed := 0
	for section in cfg.get_sections():
		if not section.begins_with("model."):
			continue
		var id := section.trim_prefix("model.")
		var src := String(cfg.get_value(section, "source", ""))
		var dst := String(cfg.get_value(section, "scene", ""))
		if src == "" or dst == "":
			continue
		if not ResourceLoader.exists(src):
			push_error("%s: source %s missing (raw packs not on disk?)" % [id, src])
			failed += 1
			continue
		var model := (load(src) as PackedScene).instantiate()
		if model.get_node_or_null("%GeneralSkeleton") == null:
			push_error("%s: %s has no %%GeneralSkeleton: run tools/setup_character_import.gd and --import first" % [id, src])
			model.free()
			failed += 1
			continue
		_own(model, model)
		var ps := PackedScene.new()
		ps.pack(model)
		model.free()
		var err := ResourceSaver.save(ps, dst, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
		var deps := ResourceLoader.get_dependencies(dst)
		var outside := Array(deps).filter(func(d: String) -> bool: return d.to_lower().contains("assets/packs") or d.contains(".godot/"))
		print("[models] %-10s %s -> %s err=%d, %d KB, outside deps: %s" % [id, src.get_file(), dst, err,
			FileAccess.get_file_as_bytes(dst).size() / 1024, outside])
		if err != OK or not outside.is_empty():
			failed += 1
	print("[models] done, %d failed" % failed)
	quit(1 if failed > 0 else 0)


## Every node under `root` owned by it (so pack() keeps them all).
func _own(node: Node, root: Node) -> void:
	for c in node.get_children():
		c.owner = root
		_own(c, root)
