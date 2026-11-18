extends SceneTree
## The Synty hands' grip offsets (data/gear_catalog.json attach.<rule>.synty), carried over from v4's calibrated ones.
## v4's offsets (tools/gear_grip_calibration.gd) put each item's Socket_Grip in v4's RightHand bone space, round v4's
## fist (the Run_Shoot frame). The Synty hand's bone has other axes and its fist (SyntyHands.fist) another size, so
## the same numbers miss the hand. Here each offset is read in the hand's own anatomy -- along (wrist -> knuckles),
## across (the knuckle line, towards the index finger), palm -- relative to the fist's centre (the curled finger
## joints' centroid) and scaled by hand length, then written back in the Synty hand bone's space: the item sits in
## the Synty fist as it sits in v4's.
##   godot --headless --path . -s res://tools/synty_grip_solve.gd      (prints the "synty" blocks to paste)

const V4_BODY := "res://assets/characters/bodies/masculine.scn"
const V7_BODY := "res://assets/characters/v7/skeleton.scn"
const V4_LIB := "res://assets/animations/humanoid_base.res"
const RULES := ["weapon", "melee", "rod"]


func _initialize() -> void:
	var sk4 := (load(V4_BODY) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	var sk7 := (load(V7_BODY) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	# v4's fist: Run_Shoot's right finger keys at 0
	var anim := (load(V4_LIB) as AnimationLibrary).get_animation(&"Run_Shoot")
	var pose4 := {}
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		if bone.begins_with("Right") and ["Thumb", "Index", "Middle", "Ring", "Little"].any(func(f: String) -> bool: return bone.contains(f)):
			var i := sk4.find_bone(bone)
			if i >= 0:
				pose4[i] = anim.rotation_track_interpolate(t, 0.0)
	var f4 := _frame(sk4, pose4, "LittleProximal", [["Index", 1.0], ["Middle", 1.0], ["Ring", 1.0], ["Little", 1.0]])
	var f7 := _frame(sk7, SyntyHands.fist(sk7, "Right"), "MiddleProximal", [["Index", 1.0], ["Middle", 3.0]])
	var scale := float(f7.length) / float(f4.length)
	print("[solve] hand length v4 %.3f v7 %.3f (x%.3f); fist centre v4 %s v7 %s" % [f4.length, f7.length, scale, f4.centre, f7.centre])
	var rules: Dictionary = GearCatalog.data().get("attach", {})
	for r: String in RULES:
		var off4 := GearCatalog.attach_offset(rules[r])
		# v4 bone space -> v4 anatomy (about the fist centre) -> v7 anatomy -> v7 bone space
		var rel := Transform3D((f4.basis as Basis).inverse() * off4.basis, (f4.basis as Basis).inverse() * (off4.origin - (f4.centre as Vector3)) * scale)
		var b7: Basis = (f7.basis as Basis) * rel.basis
		var p7: Vector3 = (f7.centre as Vector3) + (f7.basis as Basis) * rel.origin
		var e := b7.orthonormalized().get_euler() * (180.0 / PI)
		print("[solve] %s: v4 socket from fist centre %.1f cm; \"synty\": {\"position\": [%.4f, %.4f, %.4f], \"rotation_degrees\": [%.1f, %.1f, %.1f]}" % [
			r, (off4.origin - (f4.centre as Vector3)).length() * 100.0, p7.x, p7.y, p7.z, e.x, e.y, e.z])
	quit()


## The right hand's anatomy in its bone's space, with `fingers` posed: basis columns along / across / palm, the fist's
## centre (finger joints' centroid, weighted per chain), the hand's length (wrist -> middle knuckle).
func _frame(sk: Skeleton3D, fingers: Dictionary, outer: String, chains: Array) -> Dictionary:
	var hand := sk.find_bone("RightHand")
	# (the skeleton isn't in a tree: its global poses aren't kept up, so walk the chain: the rest, the fingers posed)
	var posed := func(b: int) -> Transform3D:
		var chain := []
		var i := b
		while i >= 0 and i != hand:
			chain.push_front(i)
			i = sk.get_bone_parent(i)
		var t := sk.get_bone_global_rest(hand)
		for j: int in chain:
			var r := sk.get_bone_rest(j)
			if fingers.has(j):
				r.basis = Basis(fingers[j] as Quaternion).scaled(r.basis.get_scale())
			t = t * r
		return t
	var inv := sk.get_bone_global_rest(hand).affine_inverse()
	var at := func(n: String) -> Vector3: return inv * (posed.call(sk.find_bone("Right" + n)) as Transform3D).origin
	# (the knuckle line and the palm from the rest pose: the fingers' bases don't move when they curl)
	var rinv := sk.get_bone_global_rest(hand).affine_inverse()
	var rat := func(n: String) -> Vector3: return rinv * sk.get_bone_global_rest(sk.find_bone("Right" + n)).origin
	# (along: wrist -> the middle finger's knuckle. The Synty "Middle" chain is the middle, ring and little fingers in
	# one, centred about where the ring finger would be: its middle finger's knuckle is halfway to the index's)
	var mid: Vector3 = rat.call("MiddleProximal")
	if outer == "MiddleProximal":
		mid = (mid + (rat.call("IndexProximal") as Vector3)) * 0.5
	var along: Vector3 = mid.normalized()
	var across: Vector3 = rat.call("IndexProximal") - rat.call(outer)
	across = (across - along * across.dot(along)).normalized()
	var palm := along.cross(across).normalized()
	if palm.dot(rat.call("ThumbDistal")) < 0.0:
		palm = -palm
	var c := Vector3.ZERO
	var w := 0.0
	for ch: Array in chains:
		for seg in ["Proximal", "Intermediate", "Distal"]:
			c += at.call(String(ch[0]) + seg) * float(ch[1])
			w += float(ch[1])
	return {"basis": Basis(along, across, palm), "centre": c / w, "length": (rat.call("MiddleProximal") as Vector3).length()}
