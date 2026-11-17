extends SceneTree
## The standing stance (headless): the calm idles of the shared humanoid library, rebuilt on one designed pose.
##   godot --headless --path . -s res://tools/build_stance.gd
## Run it after tools/import_mixamo_clips.gd (and after tools/bake_humanoid_animations.gd, which rebuilds the library
## from the pack), then tools/build_melee_stance.gd (Idle_Sword's guard arm is cut from Idle) and
## tools/build_player_anim.gd. tools/verify_posture.gd holds the result to the targets; docs/POSTURE.md has the why.
##
## A clip authored as somebody else's relaxed stand can't be nudged into ours: the Mixamo stand slouches (clavicles
## rolled 15 deg forward and dropped, neck 7.5 deg forward, knees bent 15 deg, toes 20 deg out), the pack's sits back on
## bent knees with the upper arms 13 deg behind the body. So each stance clip keeps only its source's MOTION -- every
## bone's turn about its own mean over the clip: the breathing, the sway, the weight shifts -- and stands it on STANCE:
##     key(t) = stance * inverse(mean of the source) * source(t)          (the hips' place likewise: stance + sway)
## STANCE is given the way it is judged, in the character's own frame as it shows IN GAME: where each bone points
## from the side and from the front, in degrees. The pose is solved once on the bodies' rest (both frames share the
## profile's rest axes and, within a degree, each limb's rest direction), through PostureModifier's constants (every
## model wears that modifier at full strength in a calm stand, so the keys are its turn short of the target), and the
## hips are set by forward kinematics so both frames' ankles sit at their rest height: the feet stand on the ground.
## The fingers (and toes) keep their source keys: RelaxedHands / HandGrip pose them at run time.
## The first run keeps the pack's Idle_Neutral as Idle_Neutral_Pack (as Idle_Pack / Run_Pack keep the pack's others).

const LIBRARY := "res://assets/animations/humanoid_base.res"
## stance clip -> the clip whose motion it keeps
const CLIPS := {"Idle": "Idle_Mixamo", "Idle_Neutral": "Idle_Neutral_Pack"}
const BODIES := ["masculine", "feminine"]
## The stance, in degrees, as it shows in game (skeleton space: +Z forward, +X the character's left, +Y up).
## "fwd": seen from the side, forward of straight down (arms, legs) / of the modelled upright (spine: + tips forward,
## chin down). "out": seen from the front, away from the body's midline.
const STANCE := {
	# the spine, bone by bone, from the upright the body is modelled in: the chest lifted a touch, neck and head level
	"spine": {"Spine": -1.0, "Chest": -2.0, "UpperChest": -3.0, "Neck": -1.0, "Head": 0.0},
	# the clavicles on the chest: drawn back, and let down (the T-pose rest holds them level for raised arms)
	"shoulder_back": 4.0, "shoulder_drop": 5.0,
	# the arms: hanging a hair behind vertical, a little off the body; the elbow soft, the hand beside the thigh
	"upper_arm_fwd": -3.0, "upper_arm_out": 13.0,
	"forearm_fwd": 7.0, "forearm_out": 9.0,
	# the forearm turned in about its own length: 0 = the palm faces the thigh, + = it turns to face behind
	"palm_back": 12.0,
	# the legs: under the hips, a little apart (the ankles about shoulder-joint width), knees eased not locked
	"thigh_fwd": 3.5, "thigh_out": 3.0,
	"shin_fwd": -2.0, "shin_out": 3.0,
	"toe_out": 5.0,
}
const SPINE := ["Spine", "Chest", "UpperChest", "Neck", "Head"]
const SAMPLES := 96
const META := &"stance_of"


func _initialize() -> void:
	var lib := load(LIBRARY) as AnimationLibrary
	var skeletons: Array[Skeleton3D] = []
	var scenes: Array[Node] = []
	for body: String in BODIES:
		var sc := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		scenes.append(sc)
		skeletons.append(sc.get_node("%GeneralSkeleton") as Skeleton3D)
	var pose := solve(skeletons[0])
	var hips := _hips(skeletons, pose)
	var built := PackedStringArray()
	for target: String in CLIPS:
		var from := String(CLIPS[target])
		# the pack's own clip, kept under <name>_Pack the first time its name is taken
		if lib.has_animation(target) and not lib.get_animation(target).has_meta(META) and not lib.has_animation(target + "_Pack"):
			lib.add_animation(target + "_Pack", lib.get_animation(target))
		if not lib.has_animation(from):
			print("[stance] %s: its source %s is not in the library (run tools/import_mixamo_clips.gd first): skipped" % [target, from])
			continue
		var clip := lib.get_animation(from).duplicate(true) as Animation
		var moved := _stand(clip, pose, hips)
		clip.loop_mode = Animation.LOOP_LINEAR
		clip.set_meta(META, from)
		if lib.has_animation(target):
			lib.remove_animation(target)
		lib.add_animation(target, clip)
		built.append("%s <- %s (%.1f s, %d bones stood on the stance)" % [target, from, clip.length, moved])
	var err := ResourceSaver.save(lib, LIBRARY) if not built.is_empty() else OK
	print("[stance] %s err=%d: %s" % [LIBRARY, err, ", ".join(built)])
	print("[stance] hips at %s of the hip height (ankles %s cm off their rest height on %s)" % [hips.at, hips.off, BODIES])
	for sc in scenes:
		sc.free()
	quit(err)


## The stance's keys: bone -> local rotation (Quaternion), solved on `sk`'s rest (see the class doc).
static func solve(sk: Skeleton3D) -> Dictionary:
	var rest := func(bone: String) -> Quaternion: return sk.get_bone_global_rest(sk.find_bone(bone)).basis.get_rotation_quaternion()
	var along := func(bone: String, child: String) -> Vector3:
		return (sk.get_bone_global_rest(sk.find_bone(child)).origin - sk.get_bone_global_rest(sk.find_bone(bone)).origin).normalized()
	var pitch := func(deg: float) -> Quaternion: return Quaternion(Vector3(1, 0, 0), deg_to_rad(deg))
	var seen := {}                                   # bone -> its orientation in game (skeleton space)
	var worn := {}                                   # bone -> what PostureModifier turns it by on top of the keys
	seen["Hips"] = rest.call("Hips")
	worn["Hips"] = Quaternion.IDENTITY
	var sum := 0.0
	for bone: String in SPINE:
		seen[bone] = (pitch.call(float(STANCE.spine[bone])) as Quaternion) * (rest.call(bone) as Quaternion)
		sum += float(PostureModifier.PITCH.get(bone, 0.0))
		worn[bone] = pitch.call(sum)
	var chest: Quaternion = pitch.call(float(STANCE.spine.UpperChest))
	for side: Array in [["Left", 1.0], ["Right", -1.0]]:
		var s := String(side[0])
		var sx := float(side[1])
		var arm_worn: Quaternion = Quaternion(Vector3.UP, sx * deg_to_rad(PostureModifier.SHOULDER_BACK)) * (worn["UpperChest"] as Quaternion)
		seen[s + "Shoulder"] = chest * Quaternion(Vector3.UP, sx * deg_to_rad(float(STANCE.shoulder_back))) \
				* Quaternion(Vector3(0, 0, 1), -sx * deg_to_rad(float(STANCE.shoulder_drop))) * (rest.call(s + "Shoulder") as Quaternion)
		# the arm: the upper arm turned the shortest way onto its direction, the forearm carried along and then onto
		# its own, and turned about its length (the hand follows, the wrist straight)
		var upper := _dir(sx, float(STANCE.upper_arm_out), float(STANCE.upper_arm_fwd))
		var fore := _dir(sx, float(STANCE.forearm_out), float(STANCE.forearm_fwd))
		var r1 := Quaternion(along.call(s + "UpperArm", s + "LowerArm") as Vector3, upper)
		var r2 := Quaternion(r1 * (along.call(s + "LowerArm", s + "Hand") as Vector3), fore)
		var turn := Quaternion(fore, sx * deg_to_rad(float(STANCE.palm_back)))
		seen[s + "UpperArm"] = r1 * (rest.call(s + "UpperArm") as Quaternion)
		seen[s + "LowerArm"] = turn * r2 * r1 * (rest.call(s + "LowerArm") as Quaternion)
		seen[s + "Hand"] = turn * r2 * r1 * (rest.call(s + "Hand") as Quaternion)
		for bone: String in ["Shoulder", "UpperArm", "LowerArm", "Hand"]:
			worn[s + bone] = arm_worn
		# the leg: turned out from the hip (knee and toes together), each bone onto its direction, the foot flat
		var yaw := Quaternion(Vector3.UP, sx * deg_to_rad(float(STANCE.toe_out)))
		var l1 := Quaternion(yaw * (along.call(s + "UpperLeg", s + "LowerLeg") as Vector3), _dir(sx, float(STANCE.thigh_out), float(STANCE.thigh_fwd)))
		var l2 := Quaternion(l1 * (yaw * (along.call(s + "LowerLeg", s + "Foot") as Vector3)), _dir(sx, float(STANCE.shin_out), float(STANCE.shin_fwd)))
		seen[s + "UpperLeg"] = l1 * yaw * (rest.call(s + "UpperLeg") as Quaternion)
		seen[s + "LowerLeg"] = l2 * l1 * yaw * (rest.call(s + "LowerLeg") as Quaternion)
		seen[s + "Foot"] = yaw * (rest.call(s + "Foot") as Quaternion)
		for bone: String in ["UpperLeg", "LowerLeg", "Foot"]:
			worn[s + bone] = Quaternion.IDENTITY
	# the keys: each bone as the clip must hold it (the modifier's turn short of the stance), in its parent's frame
	var keyed := {}
	for bone: String in seen:
		keyed[bone] = (worn[bone] as Quaternion).inverse() * (seen[bone] as Quaternion)
	var pose := {}
	for bone: String in keyed:
		var parent := sk.get_bone_parent(sk.find_bone(bone))
		var above: Quaternion = keyed[sk.get_bone_name(parent)] if parent >= 0 and keyed.has(sk.get_bone_name(parent)) \
				else sk.get_bone_global_rest(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		pose[bone] = (above.inverse() * (keyed[bone] as Quaternion)).normalized()
	return pose


## A hanging limb's direction: `out` degrees from straight down seen from the front, `fwd` seen from the side.
static func _dir(sx: float, out: float, fwd: float) -> Vector3:
	return Vector3(sx * tan(deg_to_rad(out)), -1.0, tan(deg_to_rad(fwd))).normalized()


## The hips' place for `pose` (the position track's value, in hip heights: the mixer scales it by each skeleton's
## motion_scale): centred, at the height and depth that put the ankles where each body's rest has them, averaged over
## the bodies. {at: Vector3, off: [cm each body's ankles end up off their rest height]}
func _hips(skeletons: Array[Skeleton3D], pose: Dictionary) -> Dictionary:
	var at := Vector3.ZERO
	var drops := []
	for sk in skeletons:
		var drop := _ankle(sk, pose)
		drops.append(drop)
		var foot := sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin
		var hips := sk.find_bone("Hips")
		var place := Vector3(0.0, foot.y - drop.y, foot.z - drop.z)                 # skeleton space
		var parent := sk.get_bone_parent(hips)
		if parent >= 0:
			place = sk.get_bone_global_rest(parent).affine_inverse() * place
		at += place / sk.motion_scale / skeletons.size()
	var off := []
	for i in skeletons.size():
		var sk := skeletons[i]
		var parent := sk.get_bone_parent(sk.find_bone("Hips"))
		var place := at * sk.motion_scale
		if parent >= 0:
			place = sk.get_bone_global_rest(parent) * place
		off.append(snappedf((place.y + (drops[i] as Vector3).y - sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin.y) * 100.0, 0.01))
	return {"at": at, "off": off}


## The left ankle's place under the hips' joint (skeleton space), `sk` standing in `pose`.
func _ankle(sk: Skeleton3D, pose: Dictionary) -> Vector3:
	var hips := sk.find_bone("Hips")
	var parent := sk.get_bone_parent(hips)
	var g := Basis(sk.get_bone_global_rest(parent).basis.get_rotation_quaternion()) if parent >= 0 else Basis()
	g = g * Basis(pose["Hips"] as Quaternion)
	var at := Vector3.ZERO
	for bone: String in ["LeftUpperLeg", "LowerLeg", "Foot"]:
		var name: String = bone if bone.begins_with("Left") else "Left" + bone
		at += g * sk.get_bone_rest(sk.find_bone(name)).origin
		g = g * Basis(pose[name] as Quaternion)
	return at


## Stands `clip` on `pose`: each posed bone's keys become pose * inverse(their mean) * key, the hips' place its
## stance place plus the source's sway about its own mean. Returns the number of bones stood.
func _stand(clip: Animation, pose: Dictionary, hips: Dictionary) -> int:
	var stood := 0
	for bone: String in pose:
		var t := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
		if t < 0:
			continue
		var mean := _mean(clip, t)
		for k in clip.track_get_key_count(t):
			var q: Quaternion = clip.track_get_key_value(t, k)
			clip.track_set_key_value(t, k, ((pose[bone] as Quaternion) * mean.inverse() * q).normalized())
		stood += 1
	var tp := clip.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if tp >= 0:
		var mid := Vector3.ZERO
		for i in SAMPLES:
			mid += clip.position_track_interpolate(tp, clip.length * i / SAMPLES) / SAMPLES
		for k in clip.track_get_key_count(tp):
			clip.track_set_key_value(tp, k, (hips.at as Vector3) + (clip.track_get_key_value(tp, k) as Vector3) - mid)
	return stood


## A rotation track's mean over the clip (evenly sampled; the samples of a stand lie close together).
func _mean(clip: Animation, track: int) -> Quaternion:
	var first := clip.rotation_track_interpolate(track, 0.0)
	var sum := Vector4.ZERO
	for i in SAMPLES:
		var q := clip.rotation_track_interpolate(track, clip.length * i / SAMPLES)
		if q.dot(first) < 0.0:
			q = -q
		sum += Vector4(q.x, q.y, q.z, q.w)
	return Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()
