class_name PostureModifier
extends SkeletonModifier3D
## Upright posture over the shared clips, which stand a little slouched (shoulders rolled forward, head dipped): after
## the animation, every frame, the upper spine straightens a few degrees, the shoulders draw back and the chin lifts.
## Subtle on purpose. CharacterBuilder adds one under %GeneralSkeleton (named "Posture", after RelaxedHands and before
## anything added later: a held item's HandGrip, the sitting / emote poses, an NPC's stance), so the player, the NPCs
## and the Cinder Rats all stand up straight in Idle / Walk / Run.
## (The standing stance itself -- arms beside the torso, feet under the hips -- is built into the Idle / Idle_Neutral
## clips by tools/build_stance.gd, which solves its pose through the constants below: change PITCH or SHOULDER_BACK
## and that tool must be re-run. docs/POSTURE.md.)
## Strength: set_target(0..1) eases SkeletonModifier3D.influence there -- the player drops it in combat (attacks keep
## their lean) and while an emote or sitting pose plays; a Cinder Rat in a fight does the same.

## degrees about the character's left-right axis (negative: the top goes back / the chin comes up)
## (v4: eased back a third -- the default Idle is now an upright Mixamo stand; the walk still slouches a little)
const PITCH := {"Spine": -1.0, "Chest": -1.5, "UpperChest": -1.5, "Neck": 0.5, "Head": -2.0}
## degrees each shoulder (clavicle) swings back about the vertical
const SHOULDER_BACK := 5.0
## influence per second while easing to the target
const EASE := 2.5
const COMBAT := 0.35
const POSED := 0.3

var target := 1.0


static func of(model: Node) -> PostureModifier:
	return model.find_child("Posture", true, false) as PostureModifier if model else null


## Eases the posture's strength to `t` (1 = relaxed and upright, COMBAT, POSED, 0 = off).
func set_target(t: float) -> void:
	target = clampf(t, 0.0, 1.0)


func _process(delta: float) -> void:
	if not is_equal_approx(influence, target):
		influence = move_toward(influence, target, delta * EASE)


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or CharacterParts.version() != "v4":
		return          # (a correction for v4's bodies in the shared clips: the v6 bodies' own clips stand upright)
	var side := Vector3(1, 0, 0)            # (humanoid rigs face +Z in skeleton space: +X is the character's left)
	for bone: String in PITCH:
		_turn(sk, bone, side, deg_to_rad(float(PITCH[bone])))
	_turn(sk, "LeftShoulder", Vector3.UP, deg_to_rad(SHOULDER_BACK))
	_turn(sk, "RightShoulder", Vector3.UP, -deg_to_rad(SHOULDER_BACK))


## Turns a bone about a skeleton-space axis through its own joint (its children follow).
func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis, angle) * p.basis, p.origin))
