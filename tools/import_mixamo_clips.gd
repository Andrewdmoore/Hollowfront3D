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
##   godot --headless --path . -s res://tools/build_stance.gd            (Idle / Idle_Neutral: the standing stance)
##   godot --headless --path . -s res://tools/build_melee_stance.gd      (Idle_Sword's guard, from Idle)
##   godot --headless --path . -s res://tools/build_player_anim.gd       (the player's channel / cast nodes pick them up)
## (the Dance_* clips need no rebuild: the player's emote layer plays them by name)
## Like the character packs (tools/setup_character_import.gd), the import retargets with a SkeletonProfileHumanoid
## BoneMap, so the clips' tracks come out as %GeneralSkeleton:<ProfileBone> and play on every model.
## With no FBX there yet, it says so and lists what to download; the player uses Interact meanwhile.
## Downloads keep Mixamo's own titles: TITLES maps a title to the clip it becomes (e.g. "Step Hip Hop Dance" ->
## Dance_StepHipHop); byte-identical copies ("... - Copy.fbx") are baked once. Every clip is made in place: the Hips'
## horizontal drift over the clip (a run that travels, a dance that wanders) is taken out, the height bob kept; a clip
## that travelled records its speed (m/s, in the clip's own scale) as metadata "travel_speed" for stride matching.
##
## The retarget, and the two corrections it needs (docs/POSTURE.md has the measurements):
## Godot's humanoid retarget gives every skeleton the profile's rest axes, so a clip's keys are rotations FROM THE REST
## POSE and play on any body as the same turns from that body's own rest. That is right for the spine, neck, head and
## clavicles (a mesh modelled upright stays upright) and wrong wherever two rigs' rests point a bone differently:
##  - fix_silhouette (the importer's own answer) re-aims a bone that is more than 15 deg off the profile's T-pose, and
##    moves the difference into the clip. On the spine that is a mistake: the rig Mixamo's "Running" and "Jump" come on
##    has its head joint 27 deg forward of its neck joint, the fixer "straightened" that neck, and both clips played
##    with the head hung 27 deg down on every body. KEEP_REST leaves the whole spine, the clavicles and the feet out.
##  - under 15 deg it does nothing, and our bodies' rest is not the T-pose Mixamo's clips are keyed from: the elbows
##    and knees are modelled a little bent (forearm ~7.5 deg forward, thigh ~5.5 deg forward, shin ~3 deg back). Every
##    Mixamo clip got those angles added on top: forearms forward, thighs forward, knees bent ("sitting back").
##    _limbs() takes them out: each arm / leg bone's keys are re-aimed so the bone POINTS as it does on the Mixamo rig
##    (hands and feet keep their own orientation), measured between the two rests, whatever the angle.
##  - the clavicles: Mixamo's lie level, ours rise 34 deg to the shoulder joint, so a clavicle rolling about its own
##    length (which only rolls the shoulder on the Mixamo rig: up to 7 deg in the stand, 13 in the jump) swings our
##    shoulder joint forward or back (the stand's sat 3 deg further forward than on its own rig). _clavicles() hands
##    that roll to the upper arm (which ends up oriented exactly as before) and leaves the clavicle its swing.
##  - the shoulders' width: ours are narrower than the Mixamo rig's, so a forearm swung in front of the body ends
##    nearer the midline: the run's leading fist, 8 cm clear of the midline on its own rig, crossed the sternum on
##    Frame B. OPEN_ARMS turns the upper arms outward about their own length until it is clear again.

const DIR := "res://assets/packs/mixamo"
const LIBRARY := "res://assets/animations/humanoid_base.res"
const BONE_MAP := "res://assets/characters/bone_maps/mixamo.tres"
const SKELETON_PATH := "Skeleton3D"
const SOCIAL := "res://assets/animations/social.res"
const LOOPING := ["Cast_Channel", "Run_Mixamo", "Walk_Mixamo"]
## Shared clips the game plays by name that a Mixamo clip replaces (judged on tools/anim_compare.gd's before / after
## sheets): name -> the Mixamo clip copied over it; the pack's original is kept as <name>_Pack.
## Run: weight and arm drive (the pack's run floated). (Idle is Idle_Mixamo's motion too, on the designed standing
## stance: tools/build_stance.gd makes it, and Idle_Neutral, from this library.)
const ASSIGN := {"Run": "Run_Mixamo"}
## Bones the importer's silhouette fixer must leave alone (see the class doc): the spine and clavicles carry a mesh
## modelled upright, so their keys stay turns from the rest; the feet stood on tiptoe when it turned them.
const KEEP_REST := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder",
	"LeftFoot", "RightFoot", "LeftToes", "RightToes"]
## Clips whose upper arms are turned outward about their own length (see the class doc): clip -> degrees, set so the
## nearer hand stays as clear of the body's midline as on the clip's own rig (tools/posture_probe.gd, "handX").
const OPEN_ARMS := {"Run_Mixamo": 16.0}
## Arm / leg bones whose keys are re-aimed onto our bodies' rest (bone -> the next joint down), per side.
const LIMBS := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}
const BODIES := ["masculine", "feminine"]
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
		var rolled := _clavicles(clip, src)
		print("[mixamo] %s: clavicle roll handed to the upper arms (up to %.1f deg), limbs re-aimed onto our rest by %s" % [
			clip_name, rolled, _limbs(clip, src)])
		if OPEN_ARMS.has(clip_name):
			_open_arms(clip, float(OPEN_ARMS[clip_name]))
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
	if opts.get("retarget/bone_map") is BoneMap and Array(opts.get("retarget/rest_fixer/fix_silhouette/filter", [])) == Array(KEEP_REST):
		return false
	opts["retarget/bone_map"] = bm
	opts["retarget/bone_renamer/rename_bones"] = true
	opts["retarget/bone_renamer/unique_node/make_unique"] = true
	opts["retarget/bone_renamer/unique_node/skeleton_name"] = "GeneralSkeleton"
	opts["retarget/rest_fixer/fix_silhouette/enable"] = true
	opts["retarget/rest_fixer/fix_silhouette/filter"] = Array(KEEP_REST)
	nodes[key] = opts
	subs["nodes"] = nodes
	cfg.set_value("params", "_subresources", subs)
	cfg.save(src + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


## Re-aims `clip`'s arm and leg keys from the rig it was keyed on (the imported FBX `src`) onto our bodies' rest (see
## the class doc): for each LIMBS bone, R is the turn, in the bone's own rest axes (the same on every retargeted
## skeleton), from where our bodies' rest points it to where the source rig's rest does; a key q becomes
## inverse(R of its parent) * q * R, so the bone points as it does on the source and whatever follows the limb (hand,
## foot) keeps the orientation it had. Returns the angles for the log.
func _limbs(clip: Animation, src: String) -> String:
	var rig := (load(src) as PackedScene).instantiate()
	var from := rig.get_node("%GeneralSkeleton") as Skeleton3D
	var bodies: Array[Skeleton3D] = []
	var scenes := [rig]
	for body: String in BODIES:
		var sc := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		scenes.append(sc)
		bodies.append(sc.get_node("%GeneralSkeleton") as Skeleton3D)
	var turn := {}                                   # bone -> Quaternion
	var said := PackedStringArray()
	for side: String in ["Left", "Right"]:
		for bone: String in LIMBS:
			var child := side + String(LIMBS[bone])
			var want := from.get_bone_rest(from.find_bone(child)).origin.normalized()
			var ours := Vector3.ZERO
			for sk in bodies:
				assert(sk.get_bone_name(sk.get_bone_parent(sk.find_bone(child))) == side + bone)
				ours += sk.get_bone_rest(sk.find_bone(child)).origin.normalized()
			turn[side + bone] = Quaternion(ours.normalized(), want)
			if side == "Left":
				said.append("%s %.1f" % [bone, rad_to_deg(ours.normalized().angle_to(want))])
	for side: String in ["Left", "Right"]:
		for bone: String in LIMBS:
			_turn_keys(clip, side + bone, turn.get(side + _limb_parent(bone), Quaternion.IDENTITY), turn[side + bone])
		for end: String in ["Hand", "Foot"]:
			_turn_keys(clip, side + end, turn[side + _limb_parent(end)], Quaternion.IDENTITY)
	for sc: Node in scenes:
		sc.free()
	return ", ".join(said) + " deg"


## Takes each clavicle's roll about its own length (the source rig's shoulder -> upper arm direction) out of its keys
## and gives it to the upper arm, whose orientation in the body's frame is unchanged (see the class doc). Returns the
## largest roll moved (degrees).
func _clavicles(clip: Animation, src: String) -> float:
	var rig := (load(src) as PackedScene).instantiate()
	var from := rig.get_node("%GeneralSkeleton") as Skeleton3D
	var most := 0.0
	for side: String in ["Left", "Right"]:
		var ts := clip.find_track(NodePath("%GeneralSkeleton:" + side + "Shoulder"), Animation.TYPE_ROTATION_3D)
		var ta := clip.find_track(NodePath("%GeneralSkeleton:" + side + "UpperArm"), Animation.TYPE_ROTATION_3D)
		var shoulder := from.find_bone(side + "Shoulder")
		if ts < 0 or ta < 0 or shoulder < 0:
			continue
		var rest := from.get_bone_rest(shoulder).basis.get_rotation_quaternion()
		var along := from.get_bone_rest(from.find_bone(side + "UpperArm")).origin.normalized()
		# the upper arm first (it reads the clavicle's keys as they were)
		for k in clip.track_get_key_count(ta):
			var roll := _roll(rest.inverse() * clip.rotation_track_interpolate(ts, clip.track_get_key_time(ta, k)), along)
			clip.track_set_key_value(ta, k, (roll * (clip.track_get_key_value(ta, k) as Quaternion)).normalized())
		for k in clip.track_get_key_count(ts):
			var turn := rest.inverse() * (clip.track_get_key_value(ts, k) as Quaternion)
			var roll := _roll(turn, along)
			most = maxf(most, rad_to_deg(roll.get_angle()) if roll.get_angle() < PI else 360.0 - rad_to_deg(roll.get_angle()))
			clip.track_set_key_value(ts, k, (rest * turn * roll.inverse()).normalized())
	rig.free()
	return most


## The part of the turn `q` that is a roll about `axis` (swing-twist: q = swing * roll).
func _roll(q: Quaternion, axis: Vector3) -> Quaternion:
	var along := Vector3(q.x, q.y, q.z).dot(axis)
	var roll := Quaternion(axis.x * along, axis.y * along, axis.z * along, q.w)
	return roll.normalized() if roll.length_squared() > 1e-10 else Quaternion.IDENTITY


## Turns `clip`'s upper arms outward about their own length by `deg` (the forearm, and the hand with it, swing away
## from the chest; where the elbow points along the arm nothing moves).
func _open_arms(clip: Animation, deg: float) -> void:
	var sc := (load(CharacterParts.body_scene(BODIES[0])) as PackedScene).instantiate()
	var sk := sc.get_node("%GeneralSkeleton") as Skeleton3D
	for side: Array in [["Left", 1.0], ["Right", -1.0]]:
		var along := sk.get_bone_rest(sk.find_bone(String(side[0]) + "LowerArm")).origin.normalized()
		_turn_keys(clip, String(side[0]) + "UpperArm", Quaternion.IDENTITY, Quaternion(along, -float(side[1]) * deg_to_rad(deg)))
	sc.free()


## The LIMBS bone a bone hangs from ("" when it hangs from the body: the upper arm, the upper leg).
func _limb_parent(bone: String) -> String:
	for parent: String in LIMBS:
		if LIMBS[parent] == bone:
			return parent
	return ""


## Every rotation key q of `bone` becomes inverse(parent_turn) * q * own_turn.
func _turn_keys(clip: Animation, bone: String, parent_turn: Quaternion, own_turn: Quaternion) -> void:
	var t := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
	if t < 0:
		return
	for k in clip.track_get_key_count(t):
		var q: Quaternion = clip.track_get_key_value(t, k)
		clip.track_set_key_value(t, k, (parent_turn.inverse() * q * own_turn).normalized())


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
