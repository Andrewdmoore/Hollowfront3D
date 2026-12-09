class_name RifleGrip
extends HoldPoseModifier
## The off hand on a two-handed weapon (gear catalog two_handed: the rifles). The right hand holds the rifle
## (GearCatalog.attach: the weapon's grip at the catalog offset in the RightHand bone); every frame this puts the left
## wrist where it holds the rifle's foregrip (catalog foregrip, the model's own space) with the arm IK HoldPoseModifier
## has, the hand turned under the barrel and closed round it (a HandGrip fist). The Rifle_* clips
## (tools/build_rifle_clips.gd) already carry the left arm there on Frame A; this makes it exact on either frame, for
## every rifle, and through blends between clips.
## `weight` (0..1, eased by the holder: the player's rifle stances and shots, an NPC's ready / aim) says how much;
## 0 lets the clip have the arm (Rifle_Reload's trip to the pouch, running with the rifle down at the side).
## Added after the skeleton's other modifiers (CharacterBuilder's, the weapon's own HandGrip) so it reads the final
## right hand.

## Where the weapon's model sits in the RightHand bone's space (attach offset * the grip socket's inverse).
var weapon_xf := Transform3D.IDENTITY
## The foregrip in the weapon model's own space.
var foregrip := Vector3.INF
var weight := 0.0
## The left-hand fist (made by setup()).
var fist: HandGrip
## Where the left wrist was put last frame and where the foregrip was (global; tests).
var fore_global := Vector3.INF


## A RifleGrip for the weapon attached as `att` (GearCatalog.attach's BoneAttachment3D, gear `gear_id`) on the
## skeleton `sk`, added under it with its left fist; null if the weapon isn't two-handed.
static func setup(sk: Skeleton3D, att: Node3D, gear_id: String) -> RifleGrip:
	if sk == null or att == null or not GearCatalog.is_two_handed(gear_id) or att.get_child_count() == 0:
		return null
	var g := RifleGrip.new()
	g.name = "RifleGrip"
	g.weapon_xf = (att.get_child(0) as Node3D).transform
	g.foregrip = GearCatalog.foregrip(gear_id)
	sk.add_child(g)
	var f := HandGrip.create(sk, "LeftHand", "Run_Shoot", 0.0)
	if f:
		f.name = "RifleGripFist"
		f.active = false
		sk.add_child(f)
		g.fist = f
	att.tree_exiting.connect(g.free_with_fist)
	return g


func free_with_fist() -> void:
	if is_instance_valid(fist):
		fist.queue_free()
	queue_free()


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if fist:
		fist.active = weight > 0.5
	if sk == null or weight <= 0.0 or foregrip == Vector3.INF:
		return
	var f := _frame(sk)
	if f.is_empty():
		return
	var model_xf := sk.get_bone_global_pose(sk.find_bone("RightHand")) * weapon_xf
	var fore := model_xf * foregrip
	var barrel := -model_xf.basis.z.normalized()
	var right := -(f.left as Vector3)
	var up: Vector3 = f.up
	var fingers := (barrel * 0.5 + right * 0.8 - up * 0.2).normalized()
	var wrist := fore - fingers * 0.075 - model_xf.basis.y.normalized() * 0.035
	_ik(sk, "Left", wrist, (f.left as Vector3) * 0.6 - up - (f.fwd as Vector3) * 0.2, weight)
	_aim_hand(sk, "LeftHand", fingers, weight)
	fore_global = sk.global_transform * fore
	hands["Left"] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
