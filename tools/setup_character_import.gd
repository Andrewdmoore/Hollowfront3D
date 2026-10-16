extends SceneTree
## Sets up humanoid retargeting on character imports: writes a BoneMap (SkeletonProfileHumanoid) and puts it
## in each model's .import settings, so the skeleton imports as %GeneralSkeleton with profile bone names.
## Any model imported this way can play the shared library res://assets/animations/humanoid_base.res.
## Run: godot --headless --path . -s res://tools/setup_character_import.gd   (then: godot --headless --path . --import)
##
## New pack (e.g. Synty POLYGON): add a PACKS entry with its folder, skeleton node path and bone names, run this
## again, then point data/npc_roster.cfg at the new scenes. (Alternatively set the BoneMap by hand in the
## Import dock: Skeleton3D > Retarget > Bone Map > New BoneMap > SkeletonProfileHumanoid, then Auto Mapping.)

const QUATERNIUS_DIR := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Humanoid Rig/Individual Characters/FBX"
const QUATERNIUS_WOMEN_DIR := "res://assets/packs/Characters/Ultimate Modular Women - April 2022/Humanoid Rigs/Individual Characters/FBX"

## Profile bone -> source bone, Quaternius "Humanoid Rig" skeleton (no animations, standard hierarchy).
const QUATERNIUS_HUMANOID := {
	"Root": "Root", "Hips": "Hips", "Spine": "Abdomen", "Chest": "Torso", "UpperChest": "Chest",
	"Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "LowerArm.L", "LeftHand": "Hand.L",
	"LeftThumbProximal": "Thumb2.L", "LeftThumbDistal": "Thumb3.L",
	"LeftIndexProximal": "Index2.L", "LeftIndexIntermediate": "Index3.L", "LeftIndexDistal": "Index4.L",
	"LeftMiddleProximal": "Middle2.L", "LeftMiddleIntermediate": "Middle3.L", "LeftMiddleDistal": "Middle4.L",
	"LeftRingProximal": "Ring2.L", "LeftRingIntermediate": "Ring3.L", "LeftRingDistal": "Ring4.L",
	"LeftLittleProximal": "Pinky2.L", "LeftLittleIntermediate": "Pinky3.L", "LeftLittleDistal": "Pinky4.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "LowerArm.R", "RightHand": "Hand.R",
	"RightThumbProximal": "Thumb2.R", "RightThumbDistal": "Thumb3.R",
	"RightIndexProximal": "Index2.R", "RightIndexIntermediate": "Index3.R", "RightIndexDistal": "Index4.R",
	"RightMiddleProximal": "Middle2.R", "RightMiddleIntermediate": "Middle3.R", "RightMiddleDistal": "Middle4.R",
	"RightRingProximal": "Ring2.R", "RightRingIntermediate": "Ring3.R", "RightRingDistal": "Ring4.R",
	"RightLittleProximal": "Pinky2.R", "RightLittleIntermediate": "Pinky3.R", "RightLittleDistal": "Pinky4.R",
	"LeftUpperLeg": "UpperLeg.L", "LeftLowerLeg": "LowerLeg.L", "LeftFoot": "Foot.L",
	"RightUpperLeg": "UpperLeg.R", "RightLowerLeg": "LowerLeg.R", "RightFoot": "Foot.R",
}

## Profile bone -> source bone, Quaternius "Ultimate Modular Women" Humanoid Rigs skeleton (51 bones: no toes; fingers
## numbered 1-3, the thumb's first joint is its metacarpal).
const QUATERNIUS_WOMEN_HUMANOID := {
	"Root": "Root", "Hips": "Hips", "Spine": "Abdomen", "Chest": "Torso", "UpperChest": "Chest", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "LowerArm.L", "LeftHand": "Hand.L",
	"LeftThumbMetacarpal": "Thumb1.L", "LeftThumbProximal": "Thumb2.L", "LeftThumbDistal": "Thumb3.L",
	"LeftIndexProximal": "Index1.L", "LeftIndexIntermediate": "Index2.L", "LeftIndexDistal": "Index3.L",
	"LeftMiddleProximal": "Middle1.L", "LeftMiddleIntermediate": "Middle2.L", "LeftMiddleDistal": "Middle3.L",
	"LeftRingProximal": "Ring1.L", "LeftRingIntermediate": "Ring2.L", "LeftRingDistal": "Ring3.L",
	"LeftLittleProximal": "Pinky1.L", "LeftLittleIntermediate": "Pinky2.L", "LeftLittleDistal": "Pinky3.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "LowerArm.R", "RightHand": "Hand.R",
	"RightThumbMetacarpal": "Thumb1.R", "RightThumbProximal": "Thumb2.R", "RightThumbDistal": "Thumb3.R",
	"RightIndexProximal": "Index1.R", "RightIndexIntermediate": "Index2.R", "RightIndexDistal": "Index3.R",
	"RightMiddleProximal": "Middle1.R", "RightMiddleIntermediate": "Middle2.R", "RightMiddleDistal": "Middle3.R",
	"RightRingProximal": "Ring1.R", "RightRingIntermediate": "Ring2.R", "RightRingDistal": "Ring3.R",
	"RightLittleProximal": "Pinky1.R", "RightLittleIntermediate": "Pinky2.R", "RightLittleDistal": "Pinky3.R",
	"LeftUpperLeg": "UpperLeg.L", "LeftLowerLeg": "LowerLeg.L", "LeftFoot": "Foot.L",
	"RightUpperLeg": "UpperLeg.R", "RightLowerLeg": "LowerLeg.R", "RightFoot": "Foot.R",
}

## [folder, extension, skeleton node path in the imported scene, bone table, bone map file]
var PACKS := [
	[QUATERNIUS_DIR, "fbx", "CharacterArmature/Skeleton3D", QUATERNIUS_HUMANOID,
		"res://assets/characters/bone_maps/quaternius_humanoid_rig.tres"],
	[QUATERNIUS_WOMEN_DIR, "fbx", "CharacterArmature/Skeleton3D", QUATERNIUS_WOMEN_HUMANOID,
		"res://assets/characters/bone_maps/quaternius_women_humanoid_rig.tres"],
]


func _initialize() -> void:
	for pack in PACKS:
		var bm := BoneMap.new()
		bm.profile = SkeletonProfileHumanoid.new()
		var table: Dictionary = pack[3]
		for profile_bone in table:
			if bm.profile.find_bone(profile_bone) < 0:
				push_error("not a SkeletonProfileHumanoid bone: " + profile_bone)
			bm.set_skeleton_bone_name(profile_bone, table[profile_bone])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(String(pack[4]).get_base_dir()))
		var err := ResourceSaver.save(bm, pack[4])
		bm = load(pack[4])
		print("[import] bone map %s err=%d mapped=%d/%d" % [pack[4], err, table.size(), bm.profile.bone_size])
		for f in DirAccess.get_files_at(pack[0]):
			if f.get_extension().to_lower() != pack[1]:
				continue
			var src := String(pack[0]).path_join(f)
			var cfg := ConfigFile.new()
			if cfg.load(src + ".import") != OK:
				push_error("no .import for " + src)
				continue
			var subs: Dictionary = cfg.get_value("params", "_subresources", {})
			var nodes: Dictionary = subs.get("nodes", {})
			var key := "PATH:" + String(pack[2])
			var opts: Dictionary = nodes.get(key, {})
			opts["retarget/bone_map"] = bm
			opts["retarget/bone_renamer/rename_bones"] = true
			opts["retarget/bone_renamer/unique_node/make_unique"] = true
			opts["retarget/bone_renamer/unique_node/skeleton_name"] = "GeneralSkeleton"
			nodes[key] = opts
			subs["nodes"] = nodes
			cfg.set_value("params", "_subresources", subs)
			cfg.save(src + ".import")
			_force_reimport(src)
			print("[import]   %s -> retarget via %s" % [f, String(pack[4]).get_file()])
	quit()


## Godot only reimports when the source changes; dropping the cached hash makes the next --import redo it.
func _force_reimport(src: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(src + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
