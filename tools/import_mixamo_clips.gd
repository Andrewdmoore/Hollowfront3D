extends SceneTree
## Mixamo casting clips -> the shared humanoid library (res://assets/animations/humanoid_base.res).
## Drop Mixamo FBX downloads into assets/packs/mixamo/, named for the clip they become:
##   Cast_Channel.fbx   a looping two-handed / one-handed spell channel (held through a cast bar)
##   Cast_Release.fbx   a one-handed spell release / throw (played as the spell leaves the hand)
## Suggested Mixamo searches (Y Bot, "Without Skin", 30 fps, In Place where offered): "Spell Casting" or
## "Standing 2H Magic Area Attack" for Cast_Channel, "Standing 1H Magic Attack" or "Standing 1H Cast Spell" for
## Cast_Release. Any other <Name>.fbx is baked in as <Name>: Guitar_Playing.fbx (Mixamo "Guitar Playing") becomes
## Kassius Vol's stage clip (data/npc_roster.cfg play_clip); other NPC clips worth having: tools/blender/gear/README.md
## "Held props".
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
## Downloads keep Mixamo's own titles: TITLES maps a title to the clip it becomes (e.g. "Step Hip Hop Dance" ->
## Dance_StepHipHop); byte-identical copies ("... - Copy.fbx") are baked once. Every clip is made in place: the Hips'
## horizontal drift over the clip (a run that travels, a dance that wanders) is taken out, the height bob kept; a clip
## that travelled records its speed (m/s, in the clip's own scale) as metadata "travel_speed" for stride matching.

const DIR := "res://assets/packs/mixamo"
const LIBRARY := "res://assets/animations/humanoid_base.res"
const BONE_MAP := "res://assets/characters/bone_maps/mixamo.tres"
const SKELETON_PATH := "Skeleton3D"
const SOCIAL := "res://assets/animations/social.res"
const LOOPING := ["Cast_Channel", "Run_Mixamo", "Walk_Mixamo"]
## Shared clips the game plays by name that a Mixamo clip replaces (judged on tools/anim_compare.gd's before / after
## sheets): name -> the Mixamo clip copied over it; the pack's original is kept as <name>_Pack.
## Idle: an upright, level-headed stand (the pack's idle slouched); Run: weight and arm drive (the pack's run floated).
const ASSIGN := {"Idle": "Idle_Mixamo", "Run": "Run_Mixamo"}
## The stance baked into the assigned Idle (the Mixamo stand holds its arms tight to the body, a little forward, and its
## feet together): degrees each upper arm is held out from the body (clear of the hips and thighs, a little away in
## front view) and swung back, each elbow bent forward, and each thigh opened (the feet follow: turning them back flat
## twisted the boot cuffs open at the ankle). The arms match the pack's Idle_Neutral (Barkeep Hollis Crane's: the
## reference for a natural stand): the upper arm ~14 deg back down the torso's side, the elbow by the ribs, a ~25 deg
## bend bringing the hands beside the thighs -- the Mixamo stand hung the upper arm ~6 deg forward and the hands in
## front of the thighs.
const STANCE := {"Idle": {"arms_out": 9.0, "arms_back": 17.8, "elbow_bend": 17.3, "legs_apart": 3.5}}
## Mixamo download title -> clip name (anything else keeps its file name; Dance_* goes to the social library)
const TITLES := {"Step Hip Hop Dance": "Dance_StepHipHop", "Running": "Run_Mixamo", "Idle": "Idle_Mixamo", "Jump": "Jump_Mixamo"}

## Profile bone -> Mixamo bone (Godot's FBX import names them mixamorig_<Bone>; the FBX itself says mixamorig:<Bone>).
const MIXAMO := {
	"Hips": "mixamorig_Hips", "Spine": "mixamorig_Spine", "Chest": "mixamorig_Spine1", "UpperChest": "mixamorig_Spine2",
	"Neck": "mixamorig_Neck", "Head": "mixamorig_Head",
	"LeftShoulder": "mixamorig_LeftShoulder", "LeftUpperArm": "mixamorig_LeftArm", "LeftLowerArm": "mixamorig_LeftForeArm",
	"LeftHand": "mixamorig_LeftHand",
	"LeftThumbProximal": "mixamorig_LeftHandThumb2", "LeftThumbDistal": "mixamorig_LeftHandThumb3",
	"LeftIndexProximal": "mixamorig_LeftHandIndex1", "LeftIndexIntermediate": "mixamorig_LeftHandIndex2", "LeftIndexDistal": "mixamorig_LeftHandIndex3",
	"LeftMiddleProximal": "mixamorig_LeftHandMiddle1", "LeftMiddleIntermediate": "mixamorig_LeftHandMiddle2", "LeftMiddleDistal": "mixamorig_LeftHandMiddle3",
	"LeftRingProximal": "mixamorig_LeftHandRing1", "LeftRingIntermediate": "mixamorig_LeftHandRing2", "LeftRingDistal": "mixamorig_LeftHandRing3",
	"LeftLittleProximal": "mixamorig_LeftHandPinky1", "LeftLittleIntermediate": "mixamorig_LeftHandPinky2", "LeftLittleDistal": "mixamorig_LeftHandPinky3",
	"RightShoulder": "mixamorig_RightShoulder", "RightUpperArm": "mixamorig_RightArm", "RightLowerArm": "mixamorig_RightForeArm",
	"RightHand": "mixamorig_RightHand",
	"RightThumbProximal": "mixamorig_RightHandThumb2", "RightThumbDistal": "mixamorig_RightHandThumb3",
	"RightIndexProximal": "mixamorig_RightHandIndex1", "RightIndexIntermediate": "mixamorig_RightHandIndex2", "RightIndexDistal": "mixamorig_RightHandIndex3",
	"RightMiddleProximal": "mixamorig_RightHandMiddle1", "RightMiddleIntermediate": "mixamorig_RightHandMiddle2", "RightMiddleDistal": "mixamorig_RightHandMiddle3",
	"RightRingProximal": "mixamorig_RightHandRing1", "RightRingIntermediate": "mixamorig_RightHandRing2", "RightRingDistal": "mixamorig_RightHandRing3",
	"RightLittleProximal": "mixamorig_RightHandPinky1", "RightLittleIntermediate": "mixamorig_RightHandPinky2", "RightLittleDistal": "mixamorig_RightHandPinky3",
	"LeftUpperLeg": "mixamorig_LeftUpLeg", "LeftLowerLeg": "mixamorig_LeftLeg", "LeftFoot": "mixamorig_LeftFoot", "LeftToes": "mixamorig_LeftToeBase",
	"RightUpperLeg": "mixamorig_RightUpLeg", "RightLowerLeg": "mixamorig_RightLeg", "RightFoot": "mixamorig_RightFoot", "RightToes": "mixamorig_RightToeBase",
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
	var seen := {}
	for src in files:
		var md5 := FileAccess.get_md5(src)
		if seen.has(md5):
			print("[mixamo] %s is a copy of %s: skipped" % [src.get_file(), seen[md5]])
			continue
		seen[md5] = src.get_file()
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
		var clip_name := String(TITLES.get(src.get_file().get_basename(), src.get_file().get_basename()))
		_in_place(clip)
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
	for target: String in ASSIGN:
		var from := String(ASSIGN[target])
		if not lib.has_animation(from):
			continue
		if lib.has_animation(target) and not lib.has_animation(target + "_Pack"):
			lib.add_animation(target + "_Pack", lib.get_animation(target))
		if lib.has_animation(target):
			lib.remove_animation(target)
		var copy := lib.get_animation(from).duplicate(true) as Animation
		copy.loop_mode = Animation.LOOP_LINEAR
		if STANCE.has(target):
			_stance(copy, STANCE[target])
		lib.add_animation(target, copy)
		baked.append("%s <- %s" % [target, from])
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
	# (Mixamo's feet: the silhouette fix turns them toes-down -- every clip stood on tiptoe; leave the feet out of it)
	opts["retarget/rest_fixer/fix_silhouette/filter"] = ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]
	nodes[key] = opts
	subs["nodes"] = nodes
	cfg.set_value("params", "_subresources", subs)
	cfg.save(src + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


## Bakes a stance into `clip`: each listed bone turned about the character's forward axis (skeleton space: humanoid
## rigs face +Z, +X is the left) on every rotation key -- arms held out, thighs apart -- and the upper arms about the
## left-right axis (swung back). The turn
## is expressed in the bone's local frame through its parent's rest orientation (the profile's reference skeleton:
## every body plays the same retargeted tracks), close enough for bones whose parents barely move in a stand.
func _stance(clip: Animation, s: Dictionary) -> void:
	var ref := (load(CharacterParts.body_scene("masculine")) as PackedScene).instantiate()
	var sk := ref.get_node("%GeneralSkeleton") as Skeleton3D
	var arms := deg_to_rad(float(s.get("arms_out", 0.0)))
	var legs := deg_to_rad(float(s.get("legs_apart", 0.0)))
	var back := deg_to_rad(float(s.get("arms_back", 0.0)))
	var turns := {"LeftUpperArm": arms, "RightUpperArm": -arms, "LeftUpperLeg": legs, "RightUpperLeg": -legs}
	for bone: String in turns:
		var i := sk.find_bone(bone)
		var t := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
		var swing := back if bone.ends_with("UpperArm") else 0.0
		if i < 0 or t < 0 or (is_zero_approx(float(turns[bone])) and is_zero_approx(swing)):
			continue
		var parent := sk.get_bone_parent(i)
		var p := sk.get_bone_global_rest(parent).basis.orthonormalized().get_rotation_quaternion() if parent >= 0 else Quaternion()
		# (+X: the character's left; a turn about it takes a hanging arm's elbow back, -Z being behind)
		var world := Quaternion(Vector3(1, 0, 0), swing) * Quaternion(Vector3(0, 0, 1), float(turns[bone]))
		var local := p.inverse() * world * p
		for k in clip.track_get_key_count(t):
			clip.track_set_key_value(t, k, (local * (clip.track_get_key_value(t, k) as Quaternion)).normalized())
	# the elbows bent forward about the character's left-right axis: through the upper arm's own orientation at each
	# key (shoulder and upper arm as posed, the chest at rest) -- far from its T-pose rest, the parent's rest won't do
	var bend := deg_to_rad(float(s.get("elbow_bend", 0.0)))
	for side in ["Left", "Right"]:
		var tl := clip.find_track(NodePath("%GeneralSkeleton:" + side + "LowerArm"), Animation.TYPE_ROTATION_3D)
		var tu := clip.find_track(NodePath("%GeneralSkeleton:" + side + "UpperArm"), Animation.TYPE_ROTATION_3D)
		var ts := clip.find_track(NodePath("%GeneralSkeleton:" + side + "Shoulder"), Animation.TYPE_ROTATION_3D)
		var shoulder := sk.find_bone(side + "Shoulder")
		if is_zero_approx(bend) or tl < 0 or tu < 0 or shoulder < 0:
			continue
		var chest := sk.get_bone_global_rest(sk.get_bone_parent(shoulder)).basis.orthonormalized().get_rotation_quaternion()
		var shoulder_rest := sk.get_bone_rest(shoulder).basis.orthonormalized().get_rotation_quaternion()
		for k in clip.track_get_key_count(tl):
			var time := clip.track_get_key_time(tl, k)
			var qs := clip.rotation_track_interpolate(ts, time) if ts >= 0 else shoulder_rest
			var g := chest * qs * clip.rotation_track_interpolate(tu, time)
			var local := g.inverse() * Quaternion(Vector3(1, 0, 0), -bend) * g      # (-: the forearm comes forward)
			clip.track_set_key_value(tl, k, (local * (clip.track_get_key_value(tl, k) as Quaternion)).normalized())
	ref.free()


## Takes the Hips' horizontal drift out of `clip` (start to end, linearly: the loop closes and the clip plays in place);
## the vertical bob stays. Records the drift's speed as metadata "travel_speed".
func _in_place(clip: Animation) -> void:
	var t := clip.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if t < 0 or clip.track_get_key_count(t) < 2:
		return
	var n := clip.track_get_key_count(t)
	var p0: Vector3 = clip.track_get_key_value(t, 0)
	var p1: Vector3 = clip.track_get_key_value(t, n - 1)
	var t0 := clip.track_get_key_time(t, 0)
	var t1 := clip.track_get_key_time(t, n - 1)
	var drift := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	if t1 - t0 > 0.0:
		clip.set_meta(&"travel_speed", drift.length() / (t1 - t0))
	for k in n:
		var f := (clip.track_get_key_time(t, k) - t0) / maxf(t1 - t0, 0.001)
		var v: Vector3 = clip.track_get_key_value(t, k)
		clip.track_set_key_value(t, k, v - drift * f)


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
