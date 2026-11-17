extends SceneTree
## "v6" evaluation, stage 1: the Synty POLYGON Starter characters imported onto our shared humanoid skeleton, as
## PREVIEW scenes only (nothing in the game loads them). docs/V6_SYNTY_EVAL.md has the findings.
##
## The raw pack is assets/packs/synty/polygon-starter/ (git-ignored: raw Synty files are never committed). It is a
## Godot conversion of the Unity pack with its own project.godot, so Godot skips that folder when it scans ours; this
## tool copies what it needs (Models/Characters.fbx and the four atlas textures) into WORK (also under assets/packs/,
## so also ignored) and imports the copies. The pack itself is left as downloaded.
##
## Run (three steps; the tool says which one is next):
##   godot --headless --path . -s res://tools/v6_synty_import.gd   copies the sources
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/v6_synty_import.gd   writes the BoneMap into Characters.fbx.import
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/v6_synty_import.gd   builds the preview scenes + prints the inventory
##
## Retarget: like the other packs (tools/setup_character_import.gd) the FBX is imported with a
## SkeletonProfileHumanoid BoneMap, so the skeleton comes out as %GeneralSkeleton with profile bone names and plays
## res://assets/animations/humanoid_base.res. The map is written out below rather than left to the Import dock's
## "Auto Mapping" button, which is editor-only (not reachable from a headless script) and would have to be redone by
## hand after every re-import.
##
## Out (WORK/preview/, ignored): synty_male.scn, synty_female.scn (one skinned mesh each on %GeneralSkeleton),
## synty_bean_<name>.scn (the pack's four static "bean" figures: no skeleton), synty_atlas_01..04.tres (materials).

const RAW := "res://assets/packs/synty/polygon-starter/Assets/Synty/PolygonStarter"
const WORK := "res://assets/packs/synty/v6_work"
const PREVIEW := WORK + "/preview"
const FBX := WORK + "/Characters.fbx"
const BONE_MAP := "res://assets/characters/bone_maps/synty_polygon.tres"
const SKELETON_PATH := "Skeleton3D"
const ATLASES := 4
const CHARACTERS := {"synty_male": "SM_Character_Male_01", "synty_female": "SM_Character_Female_01"}
const BEANS := {"synty_bean_cop": "SM_Bean_Cop_01", "synty_bean_cowboy": "SM_Bean_Cowboy_01",
	"synty_bean_female": "SM_Bean_Female_01", "synty_bean_town_female": "SM_Bean_Town_Female_01"}

## Profile bone -> Synty POLYGON bone (50 bones). The hand has a thumb, an index finger and ONE more finger bone chain
## ("Finger_0x": the middle, ring and little fingers are a single mitten), mapped to the middle finger; the ring and
## little finger tracks of our clips have nothing to drive. Eyes / Eyebrows (one bone each) are not humanoid bones.
const SYNTY := {
	"Root": "Root", "Hips": "Hips", "Spine": "Spine_01", "Chest": "Spine_02", "UpperChest": "Spine_03",
	"Neck": "Neck", "Head": "Head", "Jaw": "Jaw",
	"LeftShoulder": "Clavicle_L", "LeftUpperArm": "Shoulder_L", "LeftLowerArm": "Elbow_L", "LeftHand": "Hand_L",
	"LeftThumbMetacarpal": "Thumb_01_L", "LeftThumbProximal": "Thumb_02_L", "LeftThumbDistal": "Thumb_03_L",
	"LeftIndexProximal": "IndexFinger_01_L", "LeftIndexIntermediate": "IndexFinger_02_L", "LeftIndexDistal": "IndexFinger_03_L",
	"LeftMiddleProximal": "Finger_01_L", "LeftMiddleIntermediate": "Finger_02_L", "LeftMiddleDistal": "Finger_03_L",
	"RightShoulder": "Clavicle_R", "RightUpperArm": "Shoulder_R", "RightLowerArm": "Elbow_R", "RightHand": "Hand_R",
	"RightThumbMetacarpal": "Thumb_01_R", "RightThumbProximal": "Thumb_02_R", "RightThumbDistal": "Thumb_03_R",
	"RightIndexProximal": "IndexFinger_01_R", "RightIndexIntermediate": "IndexFinger_02_R", "RightIndexDistal": "IndexFinger_03_R",
	"RightMiddleProximal": "Finger_01_R", "RightMiddleIntermediate": "Finger_02_R", "RightMiddleDistal": "Finger_03_R",
	"LeftUpperLeg": "UpperLeg_L", "LeftLowerLeg": "LowerLeg_L", "LeftFoot": "Ankle_L", "LeftToes": "Ball_L",
	"RightUpperLeg": "UpperLeg_R", "RightLowerLeg": "LowerLeg_R", "RightFoot": "Ankle_R", "RightToes": "Ball_R",
}


func _initialize() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(RAW)):
		push_error("the raw pack is not at %s" % RAW)
		quit(1)
		return
	_copy_sources()
	if not FileAccess.file_exists(FBX + ".import"):
		print("[v6] sources copied to %s. NEXT: godot --headless --path . --import, then run this again" % WORK)
		quit()
		return
	if _write_bone_map():
		print("[v6] BoneMap written into %s.import. NEXT: godot --headless --path . --import, then run this again" % FBX)
		quit()
		return
	var failed := _build_previews()
	quit(1 if failed > 0 else 0)


func _copy_sources() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW))
	var pairs := {RAW + "/Models/Characters.fbx": FBX}
	for i in range(1, ATLASES + 1):
		pairs[RAW + "/Textures/PolygonStarter_Texture_%02d.png" % i] = WORK + "/PolygonStarter_Texture_%02d.png" % i
	for src: String in pairs:
		var bytes := FileAccess.get_file_as_bytes(src)
		if bytes.is_empty():
			push_error("missing in the pack: " + src)
			continue
		if FileAccess.get_file_as_bytes(pairs[src]) != bytes:
			var f := FileAccess.open(pairs[src], FileAccess.WRITE)
			f.store_buffer(bytes)
			f.close()
			print("[v6] copied %s" % String(pairs[src]).get_file())


## True when the .import had to be changed (so an --import is due).
func _write_bone_map() -> bool:
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	for profile_bone: String in SYNTY:
		if bm.profile.find_bone(profile_bone) < 0:
			push_error("not a SkeletonProfileHumanoid bone: " + profile_bone)
		bm.set_skeleton_bone_name(profile_bone, SYNTY[profile_bone])
	if not FileAccess.file_exists(BONE_MAP):
		ResourceSaver.save(bm, BONE_MAP)
		print("[v6] bone map %s: %d of %d profile bones mapped" % [BONE_MAP, SYNTY.size(), bm.profile.bone_size])
	var cfg := ConfigFile.new()
	cfg.load(FBX + ".import")
	var subs: Dictionary = cfg.get_value("params", "_subresources", {})
	var nodes: Dictionary = subs.get("nodes", {})
	var key := "PATH:" + SKELETON_PATH
	var opts: Dictionary = nodes.get(key, {})
	if opts.get("retarget/bone_map") != null:
		return false
	opts["retarget/bone_map"] = load(BONE_MAP)
	opts["retarget/bone_renamer/rename_bones"] = true
	opts["retarget/bone_renamer/unique_node/make_unique"] = true
	opts["retarget/bone_renamer/unique_node/skeleton_name"] = "GeneralSkeleton"
	nodes[key] = opts
	subs["nodes"] = nodes
	cfg.set_value("params", "_subresources", subs)
	cfg.save(FBX + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):       # (drop the cached hash: the next --import redoes it)
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


func _build_previews() -> int:
	var failed := 0
	var mats: Array[StandardMaterial3D] = []
	for i in range(1, ATLASES + 1):
		# The pack's own material settings (Materials/PolygonStarter_Mat_0x_mat.tres): the atlas as albedo, roughness
		# 0.8. The atlas is a palette (flat swatches, no painted detail), so it is sampled unfiltered and without
		# mipmaps: a UV near a swatch edge must not bleed into its neighbour.
		var mat := StandardMaterial3D.new()
		mat.resource_name = "synty_atlas_%02d" % i
		mat.albedo_texture = load(WORK + "/PolygonStarter_Texture_%02d.png" % i)
		mat.roughness = 0.8
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ResourceSaver.save(mat, PREVIEW + "/synty_atlas_%02d.tres" % i)
		mats.append(load(PREVIEW + "/synty_atlas_%02d.tres" % i))
	var packed := load(FBX) as PackedScene
	if packed == null:
		push_error("%s is not imported" % FBX)
		return 1
	var probe := packed.instantiate()
	var sk := probe.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	if sk == null:
		push_error("no %GeneralSkeleton in the import: the BoneMap did not apply")
		print_tree_of(probe, "")
		probe.free()
		return 1
	print("[v6] imported tree:")
	print_tree_of(probe, "   ")
	var names := []
	for b in sk.get_bone_count():
		names.append(sk.get_bone_name(b))
	print("[v6] skeleton: %d bones: %s" % [sk.get_bone_count(), ", ".join(names)])
	var profile := SkeletonProfileHumanoid.new()
	var missing := []
	for b in profile.bone_size:
		if sk.find_bone(profile.get_bone_name(b)) < 0:
			missing.append(profile.get_bone_name(b))
	print("[v6] profile bones the rig lacks (%d): %s" % [missing.size(), ", ".join(missing)])
	var lib: AnimationLibrary = load("res://assets/animations/humanoid_base.res")
	var undriven := {}
	for clip in ["Idle", "Run", "Sword_Slash", "Gun_Shoot", "Interact"]:
		var a := lib.get_animation(clip)
		for t in a.get_track_count():
			var bone := String(a.track_get_path(t)).get_slice(":", 1)
			if sk.find_bone(bone) < 0:
				undriven[bone] = true
	print("[v6] clip tracks with no bone on this rig (%d): %s" % [undriven.size(), ", ".join(undriven.keys())])
	probe.free()
	for id: String in CHARACTERS:
		var model := packed.instantiate()
		model.name = id
		var kept := 0
		for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if String(mi.name) != String(CHARACTERS[id]):
				mi.get_parent().remove_child(mi)
				mi.free()
				continue
			kept += 1
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, mats[0])
			print("[v6] %s: %s" % [id, describe(mi.mesh)])
		for ap in model.find_children("*", "AnimationPlayer", true, false):
			ap.get_parent().remove_child(ap)
			ap.free()
		if kept != 1:
			push_error("%s: expected one mesh named %s, found %d" % [id, CHARACTERS[id], kept])
			failed += 1
		failed += save_scene(model, PREVIEW + "/%s.scn" % id)
	for id: String in BEANS:
		var mesh := load(RAW + "/Models/extracted/%s.res" % BEANS[id]) as Mesh
		if mesh == null:
			push_error("%s: can't load the pack's %s.res" % [id, BEANS[id]])
			failed += 1
			continue
		var mi := MeshInstance3D.new()
		mi.name = id
		mi.mesh = mesh
		for s in mesh.get_surface_count():
			mi.set_surface_override_material(s, mats[0])
		print("[v6] %s: %s" % [id, describe(mesh)])
		failed += save_scene(mi, PREVIEW + "/%s.scn" % id)
	print("[v6] done, %d failed. Renders: tools/v6_synty_shots.gd" % failed)
	return failed


func describe(mesh: Mesh) -> String:
	var tris := 0
	var verts := 0
	var skinned := false
	var uv := Rect2()
	var first := true
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		verts += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		tris += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		skinned = skinned or arrays[Mesh.ARRAY_BONES] != null
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			for p: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
				uv = Rect2(p, Vector2.ZERO) if first else uv.expand(p)
				first = false
	var box := mesh.get_aabb()
	return "%d surface(s), %d tris, %d verts, skinned=%s, blend shapes=%d, size %.2f x %.2f x %.2f m, uv %.3f..%.3f x %.3f..%.3f" % [
		mesh.get_surface_count(), tris, verts, skinned, mesh.get_blend_shape_count() if mesh is ArrayMesh else 0,
		box.size.x, box.size.y, box.size.z, uv.position.x, uv.end.x, uv.position.y, uv.end.y]


func save_scene(node: Node, path: String) -> int:
	_own(node, node)
	var ps := PackedScene.new()
	ps.pack(node)
	node.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
	print("[v6]   -> %s err=%d" % [path, err])
	return 0 if err == OK else 1


func _own(node: Node, root: Node) -> void:
	for c in node.get_children():
		c.owner = root
		_own(c, root)


func print_tree_of(n: Node, indent: String) -> void:
	print("%s%s (%s)" % [indent, n.name, n.get_class()])
	for c in n.get_children():
		print_tree_of(c, indent + "   ")
