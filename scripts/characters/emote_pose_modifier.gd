class_name EmotePoseModifier
extends SkeletonModifier3D
## Emotes the shared animation library has no clip for, as procedural poses over whatever plays (SkeletonProfileHumanoid
## bone names), like SitPoseModifier:
##   cheer  both arms thrown up, a little bounce
##   dance  a hip sway and shoulder bob with the arms swinging -- the stand-in for /dance until Mixamo dance clips are
##          baked into the "social" library (tools/import_mixamo_clips.gd)
## The player adds one for the emote and frees it when the emote ends (it fades in over the first 0.2 s).

@export_enum("cheer", "dance") var mode := "cheer"

var _t := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_t += delta
	var w := clampf(_t / 0.2, 0.0, 1.0)
	var fwd := Vector3(0, 0, 1)         # (the skeleton's forward: humanoid rigs face +Z in skeleton space)
	match mode:
		"cheer":
			var bounce := absf(sin(_t * 7.0))
			for side in ["Left", "Right"]:
				var s := 1.0 if side == "Left" else -1.0
				_turn(sk, side + "UpperArm", fwd, s * deg_to_rad(140.0 + 15.0 * bounce) * w)
				_turn(sk, side + "LowerArm", fwd, s * deg_to_rad(20.0) * w)
			_lift(sk, 0.03 * bounce * w)
		"dance":
			var beat := _t * TAU * 1.1
			_turn(sk, "Hips", Vector3.UP, sin(beat) * deg_to_rad(14.0) * w)
			_turn(sk, "Spine", fwd, sin(beat) * deg_to_rad(8.0) * w)
			for side in ["Left", "Right"]:
				var s := 1.0 if side == "Left" else -1.0
				_turn(sk, side + "UpperArm", fwd, s * deg_to_rad(55.0 + 35.0 * sin(beat + (0.0 if s > 0 else PI))) * w)
				_turn(sk, side + "LowerArm", Vector3(1, 0, 0), -deg_to_rad(70.0) * w)
			_lift(sk, 0.025 * absf(sin(beat)) * w)


## Turns a bone about a skeleton-space axis (its children follow).
func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0 or is_zero_approx(angle):
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis.normalized(), angle) * p.basis, p.origin))


func _lift(sk: Skeleton3D, up: float) -> void:
	var i := sk.find_bone("Hips")
	if i < 0:
		return
	var p := sk.get_bone_global_pose(i)
	p.origin.y += up
	sk.set_bone_global_pose(i, p)
