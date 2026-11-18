class_name SyntyHands
extends RefCounted
## The Synty rig's hands (v6, v7). A Synty hand has three finger chains, not five: the thumb, the index finger, and
## one chain for the middle, ring and little fingers together (the profile's "Middle" bones; there are no Ring / Little
## bones). RelaxedHands and the clip-frame fist of HandGrip were made for fully jointed fingers: on this hand the
## first does nothing (no Little bone to find the palm by) and the shared clips' finger keys -- converted from v4's
## fingers -- leave a splayed claw. So on the Synty bodies the fingers are posed from the REST pose, here:
##   relaxed  a loose natural curl (RELAXED), baked into every clip of the Synty library by tools/build_v6_anim.gd
##            (no per-frame work: a modifier setting the fingers on every character cost ~10 fps on the route);
##   fist     fist(): the fingers closed round a handle (FIST), the thumb wrapped over them -- HandGrip.create uses it
##            on these bodies, and the grip offsets (data/gear_catalog.json attach.<rule>.synty,
##            tools/synty_grip_solve.gd) are solved round it.
## Curls are degrees per joint towards the palm (proximal, intermediate, distal; the thumb: metacarpal, proximal,
## distal), plus the thumb's swing across the palm towards the fingers.

const CHAINS := {"Index": ["IndexProximal", "IndexIntermediate", "IndexDistal"],
	"Middle": ["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
	"Thumb": ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"]}
const RELAXED := {"Index": [14.0, 20.0, 10.0], "Middle": [22.0, 28.0, 14.0], "Thumb": [8.0, 6.0, 10.0]}
const RELAXED_THUMB_ACROSS := 20.0
const FIST := {"Index": [72.0, 88.0, 52.0], "Middle": [80.0, 92.0, 58.0], "Thumb": [20.0, 28.0, 30.0]}
const FIST_THUMB_ACROSS := 38.0


## Is `sk` a Synty hand (a Middle chain, no Little one)?
static func is_synty(sk: Skeleton3D) -> bool:
	return sk.find_bone("RightMiddleProximal") >= 0 and sk.find_bone("RightLittleProximal") < 0


## A fist for `side`: bone index -> local rotation.
static func fist(sk: Skeleton3D, side: String) -> Dictionary:
	return pose(sk, side, FIST, FIST_THUMB_ACROSS)


## Both hands relaxed: bone index -> local rotation.
static func relaxed(sk: Skeleton3D) -> Dictionary:
	var out := pose(sk, "Left", RELAXED, RELAXED_THUMB_ACROSS)
	out.merge(pose(sk, "Right", RELAXED, RELAXED_THUMB_ACROSS))
	return out


## The finger bones of `side` ("Left" / "Right") posed from rest by `curls`: bone index -> local rotation.
static func pose(sk: Skeleton3D, side: String, curls: Dictionary, thumb_across: float) -> Dictionary:
	var out := {}
	if sk.find_bone(side + "Hand") < 0 or sk.find_bone(side + "IndexProximal") < 0 or sk.find_bone(side + "MiddleProximal") < 0:
		return out
	var frame := palm_frame(sk, side)
	var palm: Vector3 = frame.palm
	for chain: String in CHAINS:
		var segs: Array = CHAINS[chain]
		var angles: Array = curls[chain]
		for k in segs.size():
			var b := sk.find_bone(side + String(segs[k]))
			if b < 0:
				continue
			var dir := _direction(sk, b)
			var axis := dir.cross(palm)
			if axis.length() < 1e-4:
				continue
			# the turn in skeleton space (about the joint), then into the bone's own frame: conjugated by its rest frame,
			# which handles a mirrored bone frame too (a rotation about a local axis would turn the wrong way there)
			var world := Basis(axis.normalized(), deg_to_rad(float(angles[k])))
			if chain == "Thumb" and k == 0:
				# the thumb swings across the palm towards the fingers (about the palm's normal)
				var to_fingers: Vector3 = -(frame.across as Vector3)
				var swing := palm if palm.cross(dir).dot(to_fingers) >= 0.0 else -palm
				world = world * Basis(swing, deg_to_rad(thumb_across))
			var g := sk.get_bone_global_rest(b).basis
			var local := sk.get_bone_rest(b).basis * (g.inverse() * world * g)
			out[b] = local.orthonormalized().get_rotation_quaternion()
	return out


## The hand's own axes at rest, skeleton space: along (wrist -> middle knuckle), across (middle -> index knuckle, the
## thumb side), palm (the palm's normal: the side the fingers curl to; the thumb's tip lies on it).
static func palm_frame(sk: Skeleton3D, side: String) -> Dictionary:
	var at := func(n: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(side + n)).origin
	var hand: Vector3 = at.call("Hand")
	var along: Vector3 = (at.call("MiddleProximal") - hand).normalized()
	var across: Vector3 = at.call("IndexProximal") - at.call("MiddleProximal")
	across = (across - along * across.dot(along)).normalized()
	var palm := along.cross(across).normalized()
	if palm.dot(at.call("ThumbDistal") - hand) < 0.0:
		palm = -palm
	return {"along": along, "across": across, "palm": palm, "hand": hand}


## A bone's direction at rest (skeleton space): towards its first child, else from its parent.
static func _direction(sk: Skeleton3D, b: int) -> Vector3:
	var kids := sk.get_bone_children(b)
	if kids.size() > 0:
		return (sk.get_bone_global_rest(kids[0]).origin - sk.get_bone_global_rest(b).origin).normalized()
	var p := sk.get_bone_parent(b)
	return (sk.get_bone_global_rest(b).origin - sk.get_bone_global_rest(p).origin).normalized()
