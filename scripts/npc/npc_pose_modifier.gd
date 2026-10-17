class_name NpcPoseModifier
extends SkeletonModifier3D
## A standing NPC's signature stance over whatever idle plays (SkeletonProfileHumanoid bone names), like
## SitPoseModifier: Npc3D adds one for roster entries with a `stance`:
##   tablet       the left forearm raised in front, palm up (the data tablet on it), the head bowed over it
##   hand_on_hip  the left hand planted on the hip, elbow out; the head cocked
## The skeleton's own axes are read from the pose (left = the shoulders, up = hips to head), so it works on any
## humanoid frame. The right arm stays free for the greeting wave.

const STANCES := ["tablet", "hand_on_hip"]

@export_enum("tablet", "hand_on_hip") var stance := "tablet"
## The tablet hand's roll about its fingers (degrees): palm up under the tablet.
@export var hand_roll := -90.0


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var l_arm := sk.find_bone("LeftUpperArm")
	var r_arm := sk.find_bone("RightUpperArm")
	var hips := sk.find_bone("Hips")
	var head := sk.find_bone("Head")
	if l_arm < 0 or r_arm < 0 or hips < 0 or head < 0:
		return
	var left := (sk.get_bone_global_pose(l_arm).origin - sk.get_bone_global_pose(r_arm).origin).normalized()
	var up := (sk.get_bone_global_pose(head).origin - sk.get_bone_global_pose(hips).origin).normalized()
	var fwd := left.cross(up).normalized()
	match stance:
		"tablet":
			_aim(sk, "LeftUpperArm", "LeftLowerArm", -up * 0.95 + fwd * 0.22 + left * 0.06)
			_aim(sk, "LeftLowerArm", "LeftHand", fwd * 0.85 + up * 0.3 - left * 0.3)
			_aim(sk, "LeftHand", "LeftMiddleProximal", fwd * 0.9 + up * 0.1 - left * 0.35)
			_turn(sk, "LeftHand", _along(sk, "LeftHand", "LeftMiddleProximal"), deg_to_rad(hand_roll))
			_turn(sk, "Head", left, deg_to_rad(14.0))
		"hand_on_hip":
			_aim(sk, "LeftUpperArm", "LeftLowerArm", -up * 0.55 + left * 0.8 - fwd * 0.25)
			_aim(sk, "LeftLowerArm", "LeftHand", -up * 0.5 - left * 0.62 + fwd * 0.02)
			_aim(sk, "LeftHand", "LeftMiddleProximal", -up * 0.85 - left * 0.15 + fwd * 0.2)
			_turn(sk, "Head", fwd, deg_to_rad(-7.0))
			_turn(sk, "Head", up, deg_to_rad(10.0))


## Turns a bone so it points (its joint -> the next joint, `child`) along `dir` (skeleton space), the shortest way.
func _aim(sk: Skeleton3D, bone: String, child: String, dir: Vector3) -> void:
	var i := sk.find_bone(bone)
	if i < 0 or sk.find_bone(child) < 0:
		return
	var cur := _along(sk, bone, child)
	var want := dir.normalized()
	var axis := cur.cross(want)
	if axis.length() < 1e-5:
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis.normalized(), cur.angle_to(want)) * p.basis, p.origin))


## The direction from one bone's joint to the next (skeleton space).
func _along(sk: Skeleton3D, from: String, to: String) -> Vector3:
	return (sk.get_bone_global_pose(sk.find_bone(to)).origin - sk.get_bone_global_pose(sk.find_bone(from)).origin).normalized()


## Turns a bone about a skeleton-space axis through its joint (its children follow).
func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis.normalized(), angle) * p.basis, p.origin))
