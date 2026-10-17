extends SceneTree
## Mixamo casting clips -> the shared humanoid library (res://assets/animations/humanoid_base.res).
## Drop Mixamo FBX downloads into assets/packs/mixamo/, named for the clip they become:
##   Cast_Channel.fbx   a looping two-handed / one-handed spell channel (held through a cast bar)
##   Cast_Release.fbx   a one-handed spell release / throw (played as the spell leaves the hand)
## Suggested Mixamo searches (Y Bot, "Without Skin", 30 fps, In Place where offered): "Spell Casting" or
## "Standing 2H Magic Area Attack" for Cast_Channel, "Standing 1H Magic Attack" or "Standing 1H Cast Spell" for
## Cast_Release. Any other <Name>.fbx is baked in as <Name>.
## Dances for the chat's /dance go in their own "social" library (res://assets/animations/social.res, looping; the
## player loads it when it exists): name them Dance_<Anything>.fbx (Dance_Hiphop.fbx, Dance_Salsa.fbx...); /dance picks
## one at random, /dance 1, /dance 2... one by its place in name order. Mixamo searches: "Hip Hop Dancing", "Salsa
## Dancing", "Silly Dancing", "Robot Hip Hop Dance".
## Run twice, with an import in between:
##   godot --headless --path . -s res://tools/import_mixamo_clips.gd     (writes the Mixamo BoneMap into each .import)
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/import_mixamo_clips.gd     (bakes every retargeted clip into the library)
##   godot --headless --path . -s res://tools/build_player_anim.gd       (the player's channel / cast nodes pick them up)
## (the Dance_* clips need no rebuild: the player's emote layer plays them by name)
## Like the character packs (tools/setup_character_import.gd), the import retargets with a SkeletonProfileHumanoid
## BoneMap, so the clips' tracks come out as %GeneralSkeleton:<ProfileBone> and play on every model.
## With no FBX there yet, it says so and lists what to download; the player uses Interact meanwhile.

const DIR := "res://assets/packs/mixamo"
const LIBRARY := "res://assets/animations/humanoid_base.res"
const BONE_MAP := "res://assets/characters/bone_maps/mixamo.tres"
const SKELETON_PATH := "Skeleton3D"
const SOCIAL := "res://assets/animations/social.res"
const LOOPING := ["Cast_Channel"]

## Profile bone -> Mixamo bone (mixamorig: prefix as exported).
const MIXAMO := {
	"Hips": "mixamorig:Hips", "Spine": "mixamorig:Spine", "Chest": "mixamorig:Spine1", "UpperChest": "mixamorig:Spine2",
	"Neck": "mixamorig:Neck", "Head": "mixamorig:Head",
	"LeftShoulder": "mixamorig:LeftShoulder", "LeftUpperArm": "mixamorig:LeftArm", "LeftLowerArm": "mixamorig:LeftForeArm",
	"LeftHand": "mixamorig:LeftHand",
	"LeftThumbProximal": "mixamorig:LeftHandThumb2", "LeftThumbDistal": "mixamorig:LeftHandThumb3",
	"LeftIndexProximal": "mixamorig:LeftHandIndex1", "LeftIndexIntermediate": "mixamorig:LeftHandIndex2", "LeftIndexDistal": "mixamorig:LeftHandIndex3",
	"LeftMiddleProximal": "mixamorig:LeftHandMiddle1", "LeftMiddleIntermediate": "mixamorig:LeftHandMiddle2", "LeftMiddleDistal": "mixamorig:LeftHandMiddle3",
	"LeftRingProximal": "mixamorig:LeftHandRing1", "LeftRingIntermediate": "mixamorig:LeftHandRing2", "LeftRingDistal": "mixamorig:LeftHandRing3",
	"LeftLittleProximal": "mixamorig:LeftHandPinky1", "LeftLittleIntermediate": "mixamorig:LeftHandPinky2", "LeftLittleDistal": "mixamorig:LeftHandPinky3",
	"RightShoulder": "mixamorig:RightShoulder", "RightUpperArm": "mixamorig:RightArm", "RightLowerArm": "mixamorig:RightForeArm",
	"RightHand": "mixamorig:RightHand",
	"RightThumbProximal": "mixamorig:RightHandThumb2", "RightThumbDistal": "mixamorig:RightHandThumb3",
	"RightIndexProximal": "mixamorig:RightHandIndex1", "RightIndexIntermediate": "mixamorig:RightHandIndex2", "RightIndexDistal": "mixamorig:RightHandIndex3",
	"RightMiddleProximal": "mixamorig:RightHandMiddle1", "RightMiddleIntermediate": "mixamorig:RightHandMiddle2", "RightMiddleDistal": "mixamorig:RightHandMiddle3",
	"RightRingProximal": "mixamorig:RightHandRing1", "RightRingIntermediate": "mixamorig:RightHandRing2", "RightRingDistal": "mixamorig:RightHandRing3",
	"RightLittleProximal": "mixamorig:RightHandPinky1", "RightLittleIntermediate": "mixamorig:RightHandPinky2", "RightLittleDistal": "mixamorig:RightHandPinky3",
	"LeftUpperLeg": "mixamorig:LeftUpLeg", "LeftLowerLeg": "mixamorig:LeftLeg", "LeftFoot": "mixamorig:LeftFoot", "LeftToes": "mixamorig:LeftToeBase",
	"RightUpperLeg": "mixamorig:RightUpLeg", "RightLowerLeg": "mixamorig:RightLeg", "RightFoot": "mixamorig:RightFoot", "RightToes": "mixamorig:RightToeBase",
}


func _initialize() -> void:
	var files: Array[String] = []
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(DIR)):
		for f in DirAccess.get_files_at(DIR):
			if f.get_extension().to_lower() == "fbx":
				files.append(DIR.path_join(f))
	if files.is_empty():
		print("[mixamo] no FBX in %s: the player's channel / cast nodes use Interact. Download from mixamo.com" % DIR)
		print("[mixamo]   Cast_Channel.fbx  -- e.g. \"Spell Casting\" / \"Standing 2H Magic Area Attack\" (loop)")
		print("[mixamo]   Cast_Release.fbx  -- e.g. \"Standing 1H Magic Attack\" / \"Standing 1H Cast Spell\"")
		print("[mixamo]   Dance_<Name>.fbx  -- e.g. \"Hip Hop Dancing\", \"Salsa Dancing\" (the \"social\" library for /dance)")
		print("[mixamo] (Y Bot, Without Skin, 30 fps, In Place), save them under those names in %s and run this again." % DIR)
		quit()
		return
	var bm := _bone_map()
	var configured := 0
	var lib := load(LIBRARY) as AnimationLibrary
	var social := (load(SOCIAL) as AnimationLibrary) if ResourceLoader.exists(SOCIAL) else AnimationLibrary.new()
	var baked := PackedStringArray()
	var danced := PackedStringArray()
	for src in files:
		var cfg := ConfigFile.new()
		if cfg.load(src + ".import") != OK:
			print("[mixamo] %s has no .import yet: run godot --headless --path . --import first" % src)
			continue
		if _configure(cfg, src, bm):
			configured += 1
			continue
		var clip := _clip_from(src)
		if clip == null:
			continue
		var clip_name := src.get_file().get_basename()
		if clip_name.to_lower().begins_with("dance"):
			clip.loop_mode = Animation.LOOP_LINEAR
			if social.has_animation(clip_name):
				social.remove_animation(clip_name)
			social.add_animation(clip_name, clip)
			danced.append("%s (%.2f s)" % [clip_name, clip.length])
			continue
		clip.loop_mode = Animation.LOOP_LINEAR if clip_name in LOOPING else Animation.LOOP_NONE
		if lib.has_animation(clip_name):
			lib.remove_animation(clip_name)
		lib.add_animation(clip_name, clip)
		baked.append("%s (%.2f s, %d tracks)" % [clip_name, clip.length, clip.get_track_count()])
	if configured > 0:
		print("[mixamo] wrote the Mixamo BoneMap into %d .import file(s): run godot --headless --path . --import, then this again" % configured)
	if not baked.is_empty():
		print("[mixamo] %s err=%d: %s" % [LIBRARY, ResourceSaver.save(lib, LIBRARY), ", ".join(baked)])
	if not danced.is_empty():
		print("[mixamo] %s err=%d: %s" % [SOCIAL, ResourceSaver.save(social, SOCIAL), ", ".join(danced)])
	quit()


func _bone_map() -> BoneMap:
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	for profile_bone in MIXAMO:
		bm.set_skeleton_bone_name(profile_bone, MIXAMO[profile_bone])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BONE_MAP.get_base_dir()))
	ResourceSaver.save(bm, BONE_MAP)
	return load(BONE_MAP)


## Puts the BoneMap / renamer options on the FBX's skeleton (as setup_character_import.gd). True if it changed
## anything (then the file must be re-imported before its clip can be baked).
func _configure(cfg: ConfigFile, src: String, bm: BoneMap) -> bool:
	var subs: Dictionary = cfg.get_value("params", "_subresources", {})
	var nodes: Dictionary = subs.get("nodes", {})
	var key := "PATH:" + SKELETON_PATH
	var opts: Dictionary = nodes.get(key, {})
	if opts.get("retarget/bone_map") is BoneMap:
		return false
	opts["retarget/bone_map"] = bm
	opts["retarget/bone_renamer/rename_bones"] = true
	opts["retarget/bone_renamer/unique_node/make_unique"] = true
	opts["retarget/bone_renamer/unique_node/skeleton_name"] = "GeneralSkeleton"
	opts["retarget/rest_fixer/fix_silhouette/enable"] = true
	nodes[key] = opts
	subs["nodes"] = nodes
	cfg.set_value("params", "_subresources", subs)
	cfg.save(src + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


## The imported scene's first animation with its tracks pointed at %GeneralSkeleton:<ProfileBone> (bones the
## profile doesn't have, e.g. Mixamo's finger tips, are dropped).
func _clip_from(src: String) -> Animation:
	var scene := (load(src) as PackedScene).instantiate()
	var ap: AnimationPlayer = null
	for n in scene.find_children("*", "AnimationPlayer", true, false):
		ap = n
		break
	if ap == null or ap.get_animation_list().is_empty():
		print("[mixamo] %s: no animation" % src)
		scene.free()
		return null
	var anim := (ap.get_animation(ap.get_animation_list()[0]).duplicate(true)) as Animation
	var profile := SkeletonProfileHumanoid.new()
	for t in range(anim.get_track_count() - 1, -1, -1):
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		if bone == "" or profile.find_bone(bone) < 0:
			anim.remove_track(t)
			continue
		anim.track_set_path(t, NodePath("%GeneralSkeleton:" + bone))
	scene.free()
	return anim
