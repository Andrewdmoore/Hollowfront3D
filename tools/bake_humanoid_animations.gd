extends SceneTree
## Bakes the Quaternius clips into a shared humanoid AnimationLibrary (SkeletonProfileHumanoid bone names).
## Run after setup_character_import.gd + --import:
##   godot --headless --path . -s res://tools/bake_humanoid_animations.gd
##
## Why a bake instead of import-time retargeting: the animated Quaternius rig is an IK rig (feet parented to Root,
## legs to Body), which a BoneMap can't express. So each frame we take every source bone's skeleton-space
## rotation relative to its T-pose bind, apply it to the matching bone of the retargeted "Humanoid Rig"
## skeleton (same character, same T-pose), and store local rotations. Tracks are "%GeneralSkeleton:<ProfileBone>",
## so the library plays on any model imported with a humanoid BoneMap (Quaternius, Synty, Mixamo...).
## Hips position is stored normalized by the skeleton's motion_scale (hip height), as Godot's retargeting expects.

const SRC := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Individual Characters/glTF/Spacesuit.gltf"
const DST := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Humanoid Rig/Individual Characters/FBX/Spacesuit.fbx"
const OUT := "res://assets/animations/humanoid_base.res"
const FPS := 30.0
const LOOPING := ["Idle", "Idle_Neutral", "Idle_Gun", "Idle_Gun_Pointing", "Idle_Gun_Shoot", "Idle_Sword",
	"Walk", "Run", "Run_Back", "Run_Left", "Run_Right", "Run_Shoot"]

## Profile bone -> bone of the animated (IK) Quaternius rig.
const SRC_BONES := {
	"Hips": "Hips", "Spine": "Abdomen", "Chest": "Torso", "UpperChest": "Chest", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "LowerArm.L", "LeftHand": "Wrist.L",
	"LeftThumbProximal": "Thumb2.L", "LeftThumbDistal": "Thumb3.L",
	"LeftIndexProximal": "Index2.L", "LeftIndexIntermediate": "Index3.L", "LeftIndexDistal": "Index4.L",
	"LeftMiddleProximal": "Middle2.L", "LeftMiddleIntermediate": "Middle3.L", "LeftMiddleDistal": "Middle4.L",
	"LeftRingProximal": "Ring2.L", "LeftRingIntermediate": "Ring3.L", "LeftRingDistal": "Ring4.L",
	"LeftLittleProximal": "Pinky2.L", "LeftLittleIntermediate": "Pinky3.L", "LeftLittleDistal": "Pinky4.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "LowerArm.R", "RightHand": "Wrist.R",
	"RightThumbProximal": "Thumb2.R", "RightThumbDistal": "Thumb3.R",
	"RightIndexProximal": "Index2.R", "RightIndexIntermediate": "Index3.R", "RightIndexDistal": "Index4.R",
	"RightMiddleProximal": "Middle2.R", "RightMiddleIntermediate": "Middle3.R", "RightMiddleDistal": "Middle4.R",
	"RightRingProximal": "Ring2.R", "RightRingIntermediate": "Ring3.R", "RightRingDistal": "Ring4.R",
	"RightLittleProximal": "Pinky2.R", "RightLittleIntermediate": "Pinky3.R", "RightLittleDistal": "Pinky4.R",
	"LeftUpperLeg": "UpperLeg.L", "LeftLowerLeg": "LowerLeg.L", "LeftFoot": "Foot.L",
	"RightUpperLeg": "UpperLeg.R", "RightLowerLeg": "LowerLeg.R", "RightFoot": "Foot.R",
}


func _initialize() -> void:
	var src := (load(SRC) as PackedScene).instantiate() as Node3D
	var dst := (load(DST) as PackedScene).instantiate() as Node3D
	root.add_child(src)
	root.add_child(dst)
	var ss := src.get_node("CharacterArmature/Skeleton3D") as Skeleton3D
	var ds := dst.get_node("%GeneralSkeleton") as Skeleton3D
	var sp := src.get_node("AnimationPlayer") as AnimationPlayer
	await process_frame                              # players only apply seeks once they're in a running tree
	var src_ref := _bind_globals(src, ss)            # T-pose (skin bind), skeleton space
	var order := _parent_first(ds)

	var pairs := {}                                  # dst bone idx -> src bone idx
	for prof in SRC_BONES:
		var d := ds.find_bone(prof)
		var s := ss.find_bone(SRC_BONES[prof])
		if d < 0 or s < 0 or not src_ref.has(SRC_BONES[prof]):
			push_error("unmapped %s -> %s" % [prof, SRC_BONES[prof]])
			continue
		pairs[d] = s
	var hips_d := ds.find_bone("Hips")
	var hips_s := ss.find_bone("Hips")
	var height_ratio: float = ds.get_bone_global_rest(hips_d).origin.y / (src_ref["Hips"] as Transform3D).origin.y

	var lib := AnimationLibrary.new()
	for anim_name in sp.get_animation_list():
		var src_anim := sp.get_animation(anim_name)
		var out := Animation.new()
		out.length = src_anim.length
		out.loop_mode = Animation.LOOP_LINEAR if anim_name in LOOPING else Animation.LOOP_NONE
		var rot_tracks := {}
		for d in pairs:
			var t := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(t, NodePath("%GeneralSkeleton:" + ds.get_bone_name(d)))
			rot_tracks[d] = t
		var pos_track := out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(pos_track, NodePath("%GeneralSkeleton:Hips"))

		sp.assigned_animation = anim_name
		var frames := int(ceil(src_anim.length * FPS))
		for k in frames + 1:
			var time := minf(k / FPS, src_anim.length)
			sp.seek(time, true)
			var g := {}                              # dst bone idx -> skeleton-space Transform3D
			for d in order:
				var parent := ds.get_bone_parent(d)
				var pg: Transform3D = g[parent] if parent >= 0 else Transform3D()
				if pairs.has(d):
					var s: int = pairs[d]
					var sref: Transform3D = src_ref[ss.get_bone_name(s)]
					var dref := ds.get_bone_global_rest(d)
					var spose := ss.get_bone_global_pose(s)
					var rot := spose.basis.get_rotation_quaternion() * sref.basis.get_rotation_quaternion().inverse() \
							* dref.basis.get_rotation_quaternion()
					var pos := pg * ds.get_bone_rest(d).origin
					if d == hips_d:
						pos = dref.origin + (spose.origin - sref.origin) * height_ratio
					g[d] = Transform3D(Basis(rot), pos)
				else:
					g[d] = pg * ds.get_bone_rest(d)
			for d in pairs:
				var parent := ds.get_bone_parent(d)
				var pg: Transform3D = g[parent] if parent >= 0 else Transform3D()
				var local := pg.affine_inverse() * (g[d] as Transform3D)
				out.rotation_track_insert_key(rot_tracks[d], time, local.basis.get_rotation_quaternion())
				if d == hips_d:
					out.position_track_insert_key(pos_track, time, local.origin / ds.motion_scale)
		lib.add_animation(anim_name, out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(lib, OUT)
	print("[bake] %d clips, %d bone tracks each -> %s err=%d (hip height ratio %.3f, motion_scale %.3f)" % [
		lib.get_animation_list().size(), pairs.size(), OUT, err, height_ratio, ds.motion_scale])
	await _validate(src, ss, sp, src_ref, load(OUT))
	quit()


## Plays the baked clips on a fresh retargeted model and compares end-effector positions with the source rig.
func _validate(src: Node3D, ss: Skeleton3D, sp: AnimationPlayer, src_ref: Dictionary, lib: AnimationLibrary) -> void:
	var model := (load(DST) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	var ap := AnimationPlayer.new()
	model.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library(&"", lib)
	var ds := model.get_node("%GeneralSkeleton") as Skeleton3D
	await process_frame
	var probes := {"Head": "Head", "LeftHand": "Wrist.L", "RightHand": "Wrist.R", "LeftFoot": "Foot.L", "RightFoot": "Foot.R"}
	var worst := 0.0
	for anim_name in ["Idle", "Walk", "Run", "Punch_Left", "Roll", "Death"]:
		var err_max := 0.0
		for k in 12:
			var t := minf(roundf(lib.get_animation(anim_name).length * k / 12.0 * FPS) / FPS, lib.get_animation(anim_name).length)   # on key times
			sp.assigned_animation = anim_name
			sp.seek(t, true)
			ap.assigned_animation = anim_name
			ap.seek(t, true)
			for p in probes:
				var a := ss.get_bone_global_pose(ss.find_bone(probes[p])).origin
				var b := ds.get_bone_global_pose(ds.find_bone(p)).origin
				err_max = maxf(err_max, a.distance_to(b))
		worst = maxf(worst, err_max)
		print("[bake] check %-10s max end-effector error %.3f m" % [anim_name, err_max])
	# Same character from two exports: bone lengths differ by ~1 cm, which compounds to ~5 cm in the curled Roll.
	print("[bake] worst error %.3f m -> %s" % [worst, "OK" if worst < 0.06 else "CHECK"])


func _bind_globals(inst: Node, sk: Skeleton3D) -> Dictionary:
	var out := {}
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var skin := (mi as MeshInstance3D).skin
		if skin == null:
			continue
		for i in skin.get_bind_count():
			var bn := skin.get_bind_name(i)
			if bn == "":
				bn = sk.get_bone_name(skin.get_bind_bone(i))
			out[bn] = skin.get_bind_pose(i).affine_inverse()
	return out


func _parent_first(sk: Skeleton3D) -> Array[int]:
	var out: Array[int] = []
	var done := {}
	for b in sk.get_bone_count():
		_add_with_parents(sk, b, done, out)
	return out


func _add_with_parents(sk: Skeleton3D, b: int, done: Dictionary, out: Array[int]) -> void:
	if done.has(b):
		return
	var p := sk.get_bone_parent(b)
	if p >= 0:
		_add_with_parents(sk, p, done, out)
	done[b] = true
	out.append(b)
