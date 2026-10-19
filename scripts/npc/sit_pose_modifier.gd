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
	# the legs aimed, not turned by a fixed angle: whatever the clip's stance (the Idle's thighs stand a little open
	# and forward), each thigh points thigh_angle_deg from straight down towards the facing and each shin knee_angle_deg
	# back from its thigh -- level thighs, hanging shins -- keeping the clip's own sideways spread
	var thigh_dir := (down * cos(deg_to_rad(thigh_angle_deg)) + fwd * sin(deg_to_rad(thigh_angle_deg))).normalized()
	var shin_dir := (down * cos(deg_to_rad(thigh_angle_deg - knee_angle_deg)) + fwd * sin(deg_to_rad(thigh_angle_deg - knee_angle_deg))).normalized()
	for side in ["Left", "Right"]:
		var thigh := sk.find_bone(side + "UpperLeg")
		var shin := sk.find_bone(side + "LowerLeg")
		var foot := sk.find_bone(side + "Foot")
		if thigh < 0 or shin < 0 or foot < 0:
			continue
		_aim(sk, thigh, shin, thigh_dir, down, fwd)
		_aim(sk, shin, foot, shin_dir, down, fwd)


## Turns `bone` (about its own joint, its children following) so the direction to `child` is `dir`, plus the sideways
## part (across `down` / `fwd`) it already had.
func _aim(sk: Skeleton3D, bone: int, child: int, dir: Vector3, down: Vector3, fwd: Vector3) -> void:
	var p := sk.get_bone_global_pose(bone)
	var cur := sk.get_bone_global_pose(child).origin - p.origin
	if cur.length() < 1e-5:
		return
	cur = cur.normalized()
	var lateral := cur - down * cur.dot(down) - fwd * cur.dot(fwd)
	var want := (dir + lateral).normalized()
	var turn := Quaternion(cur, want)
	sk.set_bone_global_pose(bone, Transform3D(Basis(turn) * p.basis, p.origin))
