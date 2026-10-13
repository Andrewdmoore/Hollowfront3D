class_name SitPoseModifier
extends SkeletonModifier3D
## Bends a humanoid skeleton (SkeletonProfileHumanoid bone names) into a sitting pose on top of whatever animation is
## playing: the hips drop onto the seat, the thighs swing forward and the shins hang down. The upper body keeps the
## animation (idle breathing, the greeting wave). Npc3D adds one for roster entries with pose="sit"; the NPC node's
## origin is the seat surface and its -Z the way the sitter faces.

## Hip joint height above the seat (the anchor's origin), metres.
@export var hip_height := 0.12
## How far back from the anchor's origin the hips sit, metres.
@export var hip_back := 0.08
@export var thigh_angle_deg := 88.0
@export var knee_angle_deg := 88.0

## The node whose origin is the seat (the NPC).
var anchor: Node3D


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or anchor == null:
		return
	var hips := sk.find_bone("Hips")
	if hips < 0:
		return
	var to_skel := sk.global_transform.affine_inverse()
	var facing := -anchor.global_basis.z.normalized()
	# hips onto the seat
	var seat := anchor.global_position + anchor.global_basis.y.normalized() * hip_height - facing * hip_back
	var hp := sk.get_bone_global_pose(hips)
	hp.origin = to_skel * seat
	sk.set_bone_global_pose(hips, hp)
	# skeleton-space axis that swings "down" towards "forward"
	var fwd := (to_skel.basis * facing).normalized()
	var down := (to_skel.basis * -anchor.global_basis.y).normalized()
	var axis := down.cross(fwd).normalized()
	for side in ["Left", "Right"]:
		var thigh := sk.find_bone(side + "UpperLeg")
		var shin := sk.find_bone(side + "LowerLeg")
		if thigh < 0 or shin < 0:
			continue
		var tp := sk.get_bone_global_pose(thigh)
		sk.set_bone_global_pose(thigh, Transform3D(Basis(axis, deg_to_rad(thigh_angle_deg)) * tp.basis, tp.origin))
		var sp := sk.get_bone_global_pose(shin)
		sk.set_bone_global_pose(shin, Transform3D(Basis(axis, -deg_to_rad(knee_angle_deg)) * sp.basis, sp.origin))
