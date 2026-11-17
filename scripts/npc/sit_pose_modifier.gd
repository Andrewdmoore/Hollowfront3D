class_name SitPoseModifier
extends SkeletonModifier3D
## Bends a humanoid skeleton (SkeletonProfileHumanoid bone names) into a sitting pose on top of whatever animation is
## playing: the hips drop onto the seat, the thighs swing forward and the shins hang down. The upper body keeps the
## animation (idle breathing, the greeting wave). Npc3D adds one for roster entries with pose="sit", the player one
## when sitting down; the anchor's origin is the seat surface and its -Z the way the sitter faces.
## Every seat is sat on as it is: the hip joint goes hip_height over the seat surface (where the underside of the
## thighs and glutes rests on it), and the legs reach for the floor in front of the seat (a ray down there, once per
## anchor; a table top or a rim above the seat's height doesn't count): the thighs near level, raised (knees up) on a
## seat too low for the shins (THIGH_LIMITS), the shins angled forward just enough for the feet to reach the floor on
## a higher one, hanging straight down where it's out of reach (a tall stool).

## Hip joint height above the seat (the anchor's origin), metres: the hip joint over the seated thighs' and glutes'
## underside (measured on the seats with tools/batch1_shots.gd: the body's lowest point within ~1 cm of the seat).
@export var hip_height := 0.063
## How far back from the anchor's origin the hips sit, metres.
@export var hip_back := 0.08
## The thighs' angle from straight down (degrees) when there's no floor to reach (90: level).
@export var thigh_angle_deg := 88.0
@export var knee_angle_deg := 88.0
## the thighs' angle from straight down, solved for the feet to reach the floor, kept within (degrees): never sloping
## down much (the shins reach forward instead), a low seat's knees come up
const THIGH_LIMITS := Vector2(84.0, 125.0)
## a surface under the feet only counts as the floor this far (m) below the seat (not the table in front of a booth)
const FLOOR_BELOW_SEAT := 0.2
## where the feet go: this far in front of the seat (m), the floor found by a ray down there
const FEET_AHEAD := 0.42

## The v6 (Synty) bodies sit differently built: thicker thighs and glutes under the hip joint, shorter thighs (the
## knees must still clear the seat's front edge, so the hips sit further forward), and an ankle joint 5.6 cm above
## the sole where v4's foot bone pivots at the sole itself.
const V6_HIP_HEIGHT := 0.098
const V6_HIP_BACK := 0.0

## The node whose origin is the seat (the NPC, or the Sittable the player sits on).
var anchor: Node3D

var _floor_y := NAN
var _floor_anchor: Node3D


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or anchor == null:
		return
	var hips := sk.find_bone("Hips")
	if hips < 0:
		return
	var to_skel := sk.global_transform.affine_inverse()
	var facing := -anchor.global_basis.z.normalized()
	var v6 := CharacterParts.version() == "v6"
	# hips onto the seat
	var seat := anchor.global_position + anchor.global_basis.y.normalized() * (V6_HIP_HEIGHT if v6 else hip_height) 		- facing * (V6_HIP_BACK if v6 else hip_back)
	var hp := sk.get_bone_global_pose(hips)
	hp.origin = to_skel * seat
	sk.set_bone_global_pose(hips, hp)
	# skeleton-space axis that swings "down" towards "forward"
	var fwd := (to_skel.basis * facing).normalized()
	var down := (to_skel.basis * -anchor.global_basis.y).normalized()
	var floor_y := _floor_under(sk, anchor.global_position + facing * FEET_AHEAD)
	for side in ["Left", "Right"]:
		var thigh := sk.find_bone(side + "UpperLeg")
		var shin := sk.find_bone(side + "LowerLeg")
		var foot := sk.find_bone(side + "Foot")
		if thigh < 0 or shin < 0 or foot < 0:
			continue
		var angle := thigh_angle_deg
		var shin_angle := angle - knee_angle_deg
		if not is_nan(floor_y):
			# the feet on the floor (in skeleton space: the model's scale; the foot bone pivots at the sole): the thigh
			# raised if even a hanging shin is too long for the drop, then the shin angled forward to reach the floor
			var p_hip := sk.get_bone_global_pose(thigh).origin
			var l_thigh := p_hip.distance_to(sk.get_bone_global_pose(shin).origin)
			var l_shin := sk.get_bone_global_pose(shin).origin.distance_to(sk.get_bone_global_pose(foot).origin)
			var floor_skel := to_skel * Vector3(anchor.global_position.x, floor_y, anchor.global_position.z)
			var drop := (floor_skel - p_hip).dot(down)
			if v6:                                   # (down to the ankle joint, not the sole)
				drop -= sk.get_bone_global_rest(foot).origin.y
			if l_thigh > 1e-4 and l_shin > 1e-4:
				angle = clampf(rad_to_deg(acos(clampf((drop - l_shin) / l_thigh, -1.0, 1.0))), THIGH_LIMITS.x, THIGH_LIMITS.y)
				var knee_h := drop - l_thigh * cos(deg_to_rad(angle))
				shin_angle = rad_to_deg(acos(clampf(knee_h / l_shin, -1.0, 1.0))) if knee_h < l_shin else 0.0
		var thigh_dir := (down * cos(deg_to_rad(angle)) + fwd * sin(deg_to_rad(angle))).normalized()
		var shin_dir := (down * cos(deg_to_rad(shin_angle)) + fwd * sin(deg_to_rad(shin_angle))).normalized()
		_aim(sk, thigh, shin, thigh_dir, down, fwd)
		_aim(sk, shin, foot, shin_dir, down, fwd)


## The floor's height (world y) under `at`: a ray down from a little above the seat (NAN if there's none within reach);
## found once per anchor. The sitter's own body doesn't count.
func _floor_under(sk: Skeleton3D, at: Vector3) -> float:
	if _floor_anchor == anchor:
		return _floor_y
	_floor_anchor = anchor
	_floor_y = NAN
	if not sk.is_inside_tree():
		return _floor_y
	var skip: Array[RID] = []
	var n: Node = sk
	while n:
		if n is CollisionObject3D:
			skip.append((n as CollisionObject3D).get_rid())
		n = n.get_parent()
	var from := at + Vector3.UP * 0.3
	for i in 4:                                   # (past a table top or a rim: on down to the floor)
		var q := PhysicsRayQueryParameters3D.create(from, at + Vector3.DOWN * 2.5, 1)
		q.exclude = skip
		var hit := sk.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		var y: float = (hit.position as Vector3).y
		if y < anchor.global_position.y - FLOOR_BELOW_SEAT:
			_floor_y = y
			break
		skip.append(hit.rid)
	return _floor_y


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
