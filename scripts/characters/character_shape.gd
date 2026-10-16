class_name CharacterShape
extends SkeletonModifier3D
## The creator's height and build sliders as gentle bone scaling, applied after the animation every frame (so every
## clip and everything attached to a bone follows):
##   height  the Hips bone (everything hangs off it) and its position scale together about the skeleton origin, so
##           the whole figure grows or shrinks with its feet on the ground: +-CharacterAppearance.HEIGHT_RANGE
##   build   the torso (Spine: across the shoulders and chest) and the thighs widen / narrow, while the neck and
##           shoulders take the inverse, so the head and the arms keep their size and only move outwards:
##           +-CharacterAppearance.BUILD_RANGE
## CharacterBuilder adds one under %GeneralSkeleton, named "CharacterShape".

## -1..1 (CharacterAppearance.height / build).
@export_range(-1.0, 1.0) var height := 0.0
@export_range(-1.0, 1.0) var build := 0.0

## The scale actually applied to the hips (tests): 1 + height x HEIGHT_RANGE.
var height_scale: float:
	get:
		return 1.0 + clampf(height, -1.0, 1.0) * CharacterAppearance.HEIGHT_RANGE
## The width scale of the torso (tests): 1 + build x BUILD_RANGE.
var build_scale: float:
	get:
		return 1.0 + clampf(build, -1.0, 1.0) * CharacterAppearance.BUILD_RANGE


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var h := height_scale
	var b := build_scale
	var hips := sk.find_bone("Hips")
	if hips >= 0 and not is_equal_approx(h, 1.0):
		sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) * h)
		sk.set_bone_pose_scale(hips, sk.get_bone_pose_scale(hips) * h)
	if is_equal_approx(b, 1.0):
		return
	var wide := Vector3(b, 1.0, 1.0 + (b - 1.0) * 0.6)          # (deeper chest, a little)
	_widen(sk, "Spine", wide, ["Neck", "LeftShoulder", "RightShoulder"], "UpperChest")
	var thigh := Vector3(1.0 + (b - 1.0) * 0.7, 1.0, 1.0 + (b - 1.0) * 0.7)
	for side in ["Left", "Right"]:
		_widen(sk, side + "UpperLeg", thigh, [side + "Foot"], side + "LowerLeg")


## Scales `bone` by `s` (its own axes) and gives each listed descendant (a child of `parent`) the inverse of the scale
## it inherits, axis by axis, so the chain below keeps its size.
func _widen(sk: Skeleton3D, bone: String, s: Vector3, keep: Array, parent: String) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	sk.set_bone_pose_scale(i, sk.get_bone_pose_scale(i) * s)
	# the scale reaching `parent`'s children, in `bone`'s axes, is s: express each child's axes in that frame
	var pi := sk.find_bone(parent)
	if pi < 0:
		return
	var chain := Basis()                 # rotation from `bone`'s frame down to `parent`'s
	var k := pi
	while k >= 0 and k != i:
		chain = Basis(sk.get_bone_pose_rotation(k)) * chain
		k = sk.get_bone_parent(k)
	for name in keep:
		var c := sk.find_bone(name)
		if c < 0:
			continue
		var r := chain * Basis(sk.get_bone_pose_rotation(c))      # the child's axes in `bone`'s frame
		var inv := Vector3.ONE
		for ax in 3:
			var col := r[ax]
			inv[ax] = 1.0 / Vector3(col.x * s.x, col.y * s.y, col.z * s.z).length()
		sk.set_bone_pose_scale(c, sk.get_bone_pose_scale(c) * inv)
