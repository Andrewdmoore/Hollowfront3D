class_name RelaxedHands
extends SkeletonModifier3D
## Relaxed hands: the shared clips leave a free hand's fingers straight and splayed. After the animation, every frame,
## this curls each finger joint a little towards the palm (more at the middle joint, the thumb a touch) and draws the
## fingers in towards the middle one -- a natural relaxed hand in Idle, Walk, Run and the rest. A held item's HandGrip
## (added later, so it runs after this) still closes that hand into its fist. CharacterBuilder adds one under
## %GeneralSkeleton, named "RelaxedHands".

## degrees of curl per joint (towards the palm)
const CURL := {"Proximal": 16.0, "Intermediate": 26.0, "Distal": 16.0}
const THUMB_CURL := {"Metacarpal": 4.0, "Proximal": 10.0, "Distal": 14.0}
## degrees each finger's base turns in towards the middle finger (the thumb: towards the index finger)
const GATHER := {"Index": 4.0, "Ring": 3.0, "Little": 7.0, "Thumb": 18.0}
const FINGERS := ["Index", "Middle", "Ring", "Little"]

## bone index -> the rotation (in the bone's own frame) added to its pose
var _turn: Dictionary = {}
var _skeleton_id := 0


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _skeleton_id != sk.get_instance_id():
		_setup(sk)
	for idx: int in _turn:
		sk.set_bone_pose_rotation(idx, sk.get_bone_pose_rotation(idx) * (_turn[idx] as Quaternion))


## The bend of every finger joint from the rest pose: along the finger, towards the palm (the palm's normal from the
## knuckle line and the middle finger), expressed in each bone's own rest frame.
func _setup(sk: Skeleton3D) -> void:
	_skeleton_id = sk.get_instance_id()
	_turn.clear()
	for side in ["Left", "Right"]:
		var hand := sk.find_bone(side + "Hand")
		var index := sk.find_bone(side + "IndexProximal")
		var middle := sk.find_bone(side + "MiddleProximal")
		var little := sk.find_bone(side + "LittleProximal")
		if hand < 0 or index < 0 or middle < 0 or little < 0:
			continue
		var at := func(b: int) -> Vector3: return sk.get_bone_global_rest(b).origin
		var along: Vector3 = (at.call(middle) - at.call(hand)).normalized()
		var across: Vector3 = (at.call(index) - at.call(little)).normalized()
		var palm := along.cross(across).normalized()
		var thumb := sk.find_bone(side + "ThumbProximal")
		if thumb >= 0 and palm.dot(at.call(thumb) - at.call(hand)) < 0.0:
			palm = -palm                         # (the thumb sits on the palm's side of the knuckle line)
		for f in FINGERS + ["Thumb"]:
			var curl: Dictionary = THUMB_CURL if f == "Thumb" else CURL
			for seg: String in curl:
				var b := sk.find_bone(side + f + seg)
				if b < 0:
					continue
				var dir := _direction(sk, b)
				var axis := dir.cross(palm)
				if axis.length() < 1e-4:
					continue
				var q := Quaternion(_local(sk, b, axis.normalized()), deg_to_rad(float(curl[seg])))
				var first := seg == ("Metacarpal" if f == "Thumb" and sk.find_bone(side + "ThumbMetacarpal") >= 0 else "Proximal")
				if first and GATHER.has(f):
					var to_mid: Vector3 = at.call(index if f == "Thumb" else middle) - at.call(b)
					to_mid -= dir * to_mid.dot(dir)
					if to_mid.length() > 1e-4:
						q = q * Quaternion(_local(sk, b, dir.cross(to_mid.normalized()).normalized()), deg_to_rad(float(GATHER[f])))
				_turn[b] = q


## A bone's direction at rest (skeleton space): towards its first child, else its parent's.
func _direction(sk: Skeleton3D, b: int) -> Vector3:
	var kids := sk.get_bone_children(b)
	if kids.size() > 0:
		return (sk.get_bone_global_rest(kids[0]).origin - sk.get_bone_global_rest(b).origin).normalized()
	var p := sk.get_bone_parent(b)
	return (sk.get_bone_global_rest(b).origin - sk.get_bone_global_rest(p).origin).normalized()


## A skeleton-space axis in a bone's own rest frame.
func _local(sk: Skeleton3D, b: int, axis: Vector3) -> Vector3:
	return (sk.get_bone_global_rest(b).basis.orthonormalized().inverse() * axis).normalized()
