extends SceneTree
## "v7" stage 1: the POLYGON Sci-Fi Worlds characters imported onto our humanoid skeleton (docs/V7_CREATOR.md).
##
## The raw pack: assets/packs/synty/scifi-worlds/ (git-ignored; the .unitypackage extracted by
## tools/unitypackage_extract.py, with a .gdignore so Godot doesn't import the raw tree; tools/v7_prefabs.py reads its
## prefabs into WORK/prefabs.json). This tool copies what the creator needs into WORK (also ignored) and imports the
## copies:
##   Characters.fbx      the 15 characters on the standard Synty rig, retargeted through bone_maps/synty_scifi.tres
##                       (%GeneralSkeleton, profile bone names: plays our clip library)
##   raw/Characters.fbx  the same file NOT retargeted: its skeleton keeps the FBX's own bone frames, which the prefabs'
##                       attachment offsets are relative to
##   BR_Characters.fbx   the 5 big-rig aliens (one more bone, Belly_01), retargeted the same way (lineup only)
##   attach/*.fbx        the 79 attachment meshes (hair, beards, hats, helmets, masks, packs, pouches, pads)
##   tex/*.png           the atlas in its 12 colour variants (Texture_0[1-4]_[A-C]) and their 12 skin-tone alternates
## Run until it says it's done (each pass tells the next step):
##   godot --headless --path . -s res://tools/v7_import.gd ; godot --headless --path . --import   (repeat)

const RAW := "res://assets/packs/synty/scifi-worlds/extracted/Assets/PolygonSciFiWorlds"
const WORK := "res://assets/packs/synty/v7_work"
const BONE_MAP := "res://assets/characters/bone_maps/synty_scifi.tres"
const RETARGET := ["Characters.fbx", "BR_Characters.fbx"]

## Profile bone -> Sci-Fi Worlds bone. The standard Synty rig (as the Starter pack's, tools/v6_synty_import.gd), but
## this FBX names both hands' finger bones alike (Thumb_01 ... on each side); the importer tells them apart with a
## suffix, filled in from the imported skeleton (_finger_names).
const BODY := {
	"Root": "Root", "Hips": "Hips", "Spine": "Spine_01", "Chest": "Spine_02", "UpperChest": "Spine_03",
	"Neck": "Neck", "Head": "Head", "Jaw": "Jaw",
	"LeftShoulder": "Clavicle_L", "LeftUpperArm": "Shoulder_L", "LeftLowerArm": "Elbow_L", "LeftHand": "Hand_L",
	"RightShoulder": "Clavicle_R", "RightUpperArm": "Shoulder_R", "RightLowerArm": "Elbow_R", "RightHand": "Hand_R",
	"LeftUpperLeg": "UpperLeg_L", "LeftLowerLeg": "LowerLeg_L", "LeftFoot": "Ankle_L", "LeftToes": "Ball_L",
	"RightUpperLeg": "UpperLeg_R", "RightLowerLeg": "LowerLeg_R", "RightFoot": "Ankle_R", "RightToes": "Ball_R",
}
## Finger chains: profile suffix -> pack bone (per hand)
const FINGERS := {"ThumbMetacarpal": "Thumb_01", "ThumbProximal": "Thumb_02", "ThumbDistal": "Thumb_03",
	"IndexProximal": "IndexFinger_01", "IndexIntermediate": "IndexFinger_02", "IndexDistal": "IndexFinger_03",
	"MiddleProximal": "Finger_01", "MiddleIntermediate": "Finger_02", "MiddleDistal": "Finger_03"}


func _initialize() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(RAW)):
		push_error("the extracted pack is not at %s (tools/unitypackage_extract.py)" % RAW)
		quit(1)
		return
	var copied := _copy_sources()
	if copied > 0 or not FileAccess.file_exists(WORK + "/Characters.fbx.import"):
		print("[v7] %d sources copied to %s. NEXT: godot --headless --path . --import, then run this again" % [copied, WORK])
		quit()
		return
	var changed := false
	for f: String in RETARGET:
		changed = _write_bone_map(WORK + "/" + f) or changed
	if changed:
		print("[v7] BoneMap written. NEXT: godot --headless --path . --import, then run this again")
		quit()
		return
	quit(_report())


func _copy_sources() -> int:
	var pairs := {}                                 # source -> [copies]
	pairs[RAW + "/Models/Characters.fbx"] = [WORK + "/Characters.fbx", WORK + "/raw/Characters.fbx"]
	pairs[RAW + "/Models/BR_Characters.fbx"] = [WORK + "/BR_Characters.fbx"]
	for f in DirAccess.get_files_at(RAW + "/Models"):
		if f.begins_with("SM_Chr_Attach_") and f.ends_with(".fbx"):
			pairs[RAW + "/Models/" + f] = [WORK + "/attach/" + f]
	for sub in ["", "/Skin_Alt"]:
		for f in DirAccess.get_files_at(RAW + "/Textures/Alts" + sub):
			if f.ends_with(".png"):
				pairs[RAW + "/Textures/Alts%s/%s" % [sub, f]] = [WORK + "/tex/%s%s" % ["skin_" if sub != "" else "", f]]
	var n := 0
	for src: String in pairs:
		var bytes := FileAccess.get_file_as_bytes(src)
		if bytes.is_empty():
			push_error("missing in the pack: " + src)
			continue
		for dst: String in pairs[src]:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dst.get_base_dir()))
			if FileAccess.get_file_as_bytes(dst) != bytes:
				var f := FileAccess.open(dst, FileAccess.WRITE)
				f.store_buffer(bytes)
				f.close()
				n += 1
	return n


## The imported (not yet retargeted) skeleton's bone names: the fingers' with their per-hand suffixes.
func _finger_names() -> Dictionary:
	var out := {}
	var root := (load(WORK + "/raw/Characters.fbx") as PackedScene).instantiate()
	var sk := root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for side in ["Left", "Right"]:
		var hand := sk.find_bone("Hand_L" if side == "Left" else "Hand_R")
		for suffix: String in FINGERS:
			var want := String(FINGERS[suffix])
			for b in sk.get_bone_count():
				var nm := sk.get_bone_name(b)
				if nm.begins_with(want) and _under(sk, b, hand):
					out[side + suffix] = nm
					break
	root.free()
	return out


func _under(sk: Skeleton3D, b: int, ancestor: int) -> bool:
	while b >= 0:
		if b == ancestor:
			return true
		b = sk.get_bone_parent(b)
	return false


## True when the .import had to be changed (an --import is due).
func _write_bone_map(fbx: String) -> bool:
	if not FileAccess.file_exists(BONE_MAP):
		var bm := BoneMap.new()
		bm.profile = SkeletonProfileHumanoid.new()
		var names := BODY.duplicate()
		names.merge(_finger_names())
		for profile_bone: String in names:
			if bm.profile.find_bone(profile_bone) < 0:
				push_error("not a SkeletonProfileHumanoid bone: " + profile_bone)
			bm.set_skeleton_bone_name(profile_bone, names[profile_bone])
		ResourceSaver.save(bm, BONE_MAP)
		print("[v7] bone map %s: %d of %d profile bones mapped: %s" % [BONE_MAP, names.size(), bm.profile.bone_size, names])
	var cfg := ConfigFile.new()
	cfg.load(fbx + ".import")
	var subs: Dictionary = cfg.get_value("params", "_subresources", {})
	var nodes: Dictionary = subs.get("nodes", {})
	var key := "PATH:Skeleton3D"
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
	cfg.save(fbx + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


## Prints what was imported: the skeletons, the meshes, which profile bones the rig lacks.
func _report() -> int:
	var failed := 0
	for f: String in RETARGET:
		var packed := load(WORK + "/" + f) as PackedScene
		var root := packed.instantiate()
		var sk := root.get_node_or_null("%GeneralSkeleton") as Skeleton3D
		if sk == null:
			push_error("[v7] FAIL %s: no %%GeneralSkeleton (the BoneMap did not apply)" % f)
			failed += 1
			root.free()
			continue
		var names := []
		for b in sk.get_bone_count():
			names.append(sk.get_bone_name(b))
		print("[v7] %s: %d bones: %s" % [f, sk.get_bone_count(), ", ".join(names)])
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var box := mi.mesh.get_aabb()
			print("[v7]   %-46s %5d verts, %.2f x %.2f x %.2f" % [mi.name, mi.mesh.surface_get_array_len(0), box.size.x, box.size.y, box.size.z])
		root.free()
	print("[v7] imported. Next: tools/v7_build_parts.gd")
	return failed
