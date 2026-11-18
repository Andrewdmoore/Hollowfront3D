class_name HandGrip
extends SkeletonModifier3D
## Closes a hand around a held item: overrides the hand's finger bones with a fist taken from one frame of a shared
## animation (data/gear_catalog.json attach rule grip_pose: the right fingers of Run_Shoot, the one gun clip whose
## fingers wrap the grip; the others leave the hand open). Runs after the AnimationMixer, so the fist holds in every
## pose (Idle_Gun, Gun_Shoot, Idle, Walk, ...) and the weapon's grip offset can be calibrated against one fist.
## GearCatalog.attach() adds it next to the item's BoneAttachment3D ("HandGrip_<id>"); it goes when the held item does.

const FINGERS := ["Thumb", "Index", "Middle", "Ring", "Little"]

## bone index -> local pose rotation of the fist
var _pose: Dictionary = {}


## A HandGrip for `hand_bone` ("RightHand" -> the Right* finger bones) of `sk` from `animation` at `time`.
## On a Synty hand (SyntyHands.is_synty: v6, v7) the fist is SyntyHands.fist() instead -- the clip frames' finger keys
## were made for fully jointed fingers.
static func create(sk: Skeleton3D, hand_bone: String, animation: String, time: float) -> HandGrip:
	if SyntyHands.is_synty(sk):
		var sg := HandGrip.new()
		sg._pose = SyntyHands.fist(sk, hand_bone.trim_suffix("Hand"))
		return sg
	var anim := CharacterCatalog.animation_library().get_animation(StringName(animation))
	if anim == null:
		push_error("HandGrip: no animation %s" % animation)
		return null
	var side := hand_bone.trim_suffix("Hand")
	var g := HandGrip.new()
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		if not bone.begins_with(side) or not FINGERS.any(func(f: String) -> bool: return bone.contains(f)):
			continue
		var idx := sk.find_bone(bone)
		if idx >= 0:
			g._pose[idx] = anim.rotation_track_interpolate(t, time)
	return g


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for idx in _pose:
		if not sk.get_bone_pose_rotation(idx).is_equal_approx(_pose[idx]):
			sk.set_bone_pose_rotation(idx, _pose[idx])
