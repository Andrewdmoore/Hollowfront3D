class_name HoldPoseModifier
extends SkeletonModifier3D
## A standing NPC's held prop and the arms that hold it, over whatever clip plays (SkeletonProfileHumanoid bones), plus
## the small gestures and the head turning to look at someone. Npc3D adds one for roster entries with `props`.
## The prop (a Node3D child of the skeleton, see Npc3D) is placed each frame in the body's own axes -- left (the
## shoulders), up (hips to head), forward -- read from the pose, so it works on either frame; the hands are put on its
## sockets with a two-bone IK (shoulder -> elbow -> wrist, the elbow towards a pole) and the hand turned to hold it:
##   rifle_ready   the carbine at low ready across the body, the right hand on the grip (the gear catalog's weapon
##                 grip: the player's pistol hold), the left on the fore grip
##   rifle_aim     shouldered, the barrel on `aim_at` (a global point)
##   rifle_slung   on the back, muzzle down past the right hip; hands free (the post guards' salute)
##   rod           Pip's rod held out over the water, the right fist round the grip (the melee grip: the shaft
##                 through the fingers), the left hand up the rod
##   instrument    Kassius playing: the body against his chest, the neck to his left, the left hand on the neck
##                 (sliding), the right strumming (strum_rate strokes a second)
##   instrument_slung   the instrument on his back, neck up over the left shoulder; hands free
## Switching holds blends the arms over BLEND seconds. Gestures (gesture()): "salute" (right hand to the brow) and
## "nod". look_target (a global point, or Vector3.INF): the head turns towards it, up to LOOK_LIMIT.

const HOLDS := ["rifle_ready", "rifle_aim", "rifle_slung", "rod", "instrument", "instrument_slung", "none"]
const BLEND := 0.35
const LOOK_LIMIT := deg_to_rad(65.0)
const GESTURE_TIME := {"salute": 1.8, "nod": 0.9}

## The prop node under the skeleton (its sockets: Socket_Grip, Socket_Fore, Socket_Neck, Socket_Strum, Socket_Body).
var prop: Node3D
var hold := "none"
## The gear catalog attach rule whose grip offset the right hand uses ("weapon" for the rifle, "melee" for the rod).
var grip_rule := "weapon"
var aim_at := Vector3.INF
## rifle_aim: how far (m) the grip sits above its default (10 cm under the shoulder); the rifle clips' bake raises it
## into the shoulder (tools/build_rifle_clips.gd).
var aim_raise := 0.0
var look_target := Vector3.INF
var strum_rate := 3.2
## Clip-driven playing (a Mixamo guitar clip): the instrument is placed, the hands are left to the clip.
var hands_from_clip := false
## Fists (HandGrip) for the right / left hand, on while the hold has that hand on the prop.
var grips := {}
const GRIPPING := {"rifle_ready": ["Right", "Left"], "rifle_aim": ["Right", "Left"], "rod": ["Right", "Left"], "instrument": ["Left"]}

## Where the wrists ended up last frame (global; tests and tools: the pose a modifier makes isn't readable afterwards).
var hands := {"Left": Vector3.INF, "Right": Vector3.INF}
var _w := 1.0                  # how far into the current hold the arms are
var _gesture := ""
var _gesture_t := 0.0
var _look_w := 0.0
var _t := 0.0
var _sockets := {}             # socket name -> transform in the prop's space
var _grip_offsets := {}        # rule -> RightHand-space transform of the grip


func set_prop(p: Node3D) -> void:
	prop = p
	_sockets.clear()
	if p:
		for n in p.find_children("Socket_*", "Node3D", true, false):
			_sockets[String(n.name)] = GearCatalog.socket_transform(p, String(n.name))


func set_hold(h: String) -> void:
	if h == hold:
		return
	hold = h
	_w = 0.0
	for side in grips:
		(grips[side] as HandGrip).active = side in GRIPPING.get(h, []) and not (hands_from_clip and h == "instrument")


func gesture(kind: String) -> void:
	if GESTURE_TIME.has(kind):
		_gesture = kind
		_gesture_t = 0.0


func gesturing() -> bool:
	return _gesture != ""


func current_gesture() -> String:
	return _gesture


## The prop's socket in global space (Vector3.INF if there's no such socket).
func socket_global(socket: String) -> Vector3:
	if prop == null or not _sockets.has(socket) or not prop.is_inside_tree():
		return Vector3.INF
	return prop.global_transform * (_sockets[socket] as Transform3D).origin


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_t += delta
	_w = minf(_w + delta / BLEND, 1.0)
	var f := _frame(sk)
	if f.is_empty():
		return
	if hold != "none":
		_apply_hold(sk, f, hold, smoothstep(0.0, 1.0, _w))
	if _gesture != "":
		_gesture_t += delta
		var T: float = GESTURE_TIME[_gesture]
		var gw := clampf(minf(_gesture_t / 0.3, (T - _gesture_t) / 0.35), 0.0, 1.0)
		if _gesture_t >= T:
			_gesture = ""
		elif _gesture == "salute":
			_salute(sk, f, smoothstep(0.0, 1.0, gw))
		else:
			_turn(sk, "Head", f.left, deg_to_rad(16.0) * sin(PI * _gesture_t / T) * 1.0)
	for side in hands:
		hands[side] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side + "Hand")).origin
	var want := 1.0 if look_target != Vector3.INF else 0.0
	_look_w = move_toward(_look_w, want, delta * 2.5)
	if _look_w > 0.0 and look_target != Vector3.INF:
		_look(sk, f, sk.global_transform.affine_inverse() * look_target, _look_w)


## The body's axes in skeleton space: left, up, fwd, and the joints used.
func _frame(sk: Skeleton3D) -> Dictionary:
	var l_arm := sk.find_bone("LeftUpperArm")
	var r_arm := sk.find_bone("RightUpperArm")
	var hips := sk.find_bone("Hips")
	var head := sk.find_bone("Head")
	var chest := sk.find_bone("UpperChest")
	if l_arm < 0 or r_arm < 0 or hips < 0 or head < 0 or chest < 0:
		return {}
	var ls := sk.get_bone_global_pose(l_arm).origin
	var rs := sk.get_bone_global_pose(r_arm).origin
	var left := (ls - rs).normalized()
	var up := (sk.get_bone_global_pose(head).origin - sk.get_bone_global_pose(hips).origin).normalized()
	up = (up - left * up.dot(left)).normalized()
	return {"left": left, "up": up, "fwd": left.cross(up).normalized(), "ls": ls, "rs": rs,
		"hips": sk.get_bone_global_pose(hips).origin, "head": sk.get_bone_global_pose(head).origin,
		"chest": sk.get_bone_global_pose(chest).origin}


## A basis whose -Z is `fwd` and +Y is as close to `up` as it can be (a prop's axes, Godot convention).
static func _basis(fwd: Vector3, up: Vector3) -> Basis:
	var z := -fwd.normalized()
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x).normalized(), z)


func _grip_offset() -> Transform3D:
	if not _grip_offsets.has(grip_rule):
		var rule := GearCatalog.attach_rule(grip_rule)
		_grip_offsets[grip_rule] = GearCatalog.attach_offset(rule)
	return _grip_offsets[grip_rule]


func _apply_hold(sk: Skeleton3D, f: Dictionary, which: String, w: float) -> void:
	if prop == null:
		return
	var left: Vector3 = f.left
	var up: Vector3 = f.up
	var fwd: Vector3 = f.fwd
	var right := -left
	var chest: Vector3 = f.chest
	var rs: Vector3 = f.rs
	var hips: Vector3 = f.hips
	match which:
		"rifle_ready", "rifle_aim", "rod":
			var g: Vector3
			var dir: Vector3
			if which == "rifle_ready":
				g = chest + right * 0.11 + fwd * 0.2 - up * 0.3
				dir = (fwd * 0.75 + left * 0.5 - up * 0.42).normalized()
			elif which == "rifle_aim":
				var target: Vector3 = sk.global_transform.affine_inverse() * aim_at if aim_at != Vector3.INF else chest + fwd * 10.0
				g = rs + fwd * 0.2 - up * (0.1 - aim_raise) + left * 0.07
				dir = (target - (rs + fwd * 0.2)).normalized()
				if dir.dot(fwd) < 0.2:
					dir = (dir + fwd * (0.2 - dir.dot(fwd)) * 2.0).normalized()
			else:
				g = hips + right * 0.18 + fwd * 0.32 + up * 0.12
				dir = (fwd * 0.9 + up * 0.42 + left * 0.08).normalized()
			var grip := Transform3D(_basis(dir, up if which != "rod" else (up - dir * up.dot(dir)).normalized()), g)
			var hand_xf := grip * _grip_offset().affine_inverse()
			_ik(sk, "Right", hand_xf.origin, right * 0.6 - up - fwd * 0.4, w)
			_set_basis(sk, "RightHand", hand_xf.basis, w)
			var actual := sk.get_bone_global_pose(sk.find_bone("RightHand")) * _grip_offset()
			_place(actual * _socket("Socket_Grip").affine_inverse())
			var fore := socket_skel(sk, "Socket_Fore")
			if fore != Vector3.INF:
				var fdir := -prop.transform.basis.z.normalized()
				var fingers := (fdir * 0.5 + right * 0.8 - up * 0.2).normalized()
				var wrist := fore - fingers * 0.075 - prop.transform.basis.y.normalized() * 0.035
				_ik(sk, "Left", wrist, left * 0.6 - up - fwd * 0.2, w)
				_aim_hand(sk, "LeftHand", fingers, w)
		"rifle_slung":
			var g := chest - fwd * 0.2 + right * 0.05 + up * 0.05
			_place(Transform3D(_basis((-up * 0.85 + right * 0.4).normalized(), -fwd), g) * _socket("Socket_Grip").affine_inverse())
		"instrument", "instrument_slung":
			var body_at: Vector3
			var neck: Vector3
			var face: Vector3
			if which == "instrument":
				body_at = chest + fwd * 0.17 - up * 0.2 + right * 0.02
				neck = (left * 0.85 + up * 0.42 + fwd * 0.15).normalized()
				face = (fwd - neck * fwd.dot(neck)).normalized()
			else:
				body_at = chest - fwd * 0.17 - up * 0.08
				neck = (up * 0.88 + left * 0.45).normalized()
				face = -fwd
			# the prop: -Z (Godot) = the neck, +Y = the strings' face
			_place(Transform3D(_basis(neck, face), body_at) * _socket("Socket_Body").affine_inverse())
			if which == "instrument" and not hands_from_clip:
				var nk := socket_skel(sk, "Socket_Neck")
				var st := socket_skel(sk, "Socket_Strum")
				var across := face.cross(neck).normalized()
				nk += neck * 0.035 * sin(_t * 1.3) - face * 0.02 - across * 0.05
				var stroke := sin(_t * TAU * strum_rate * 0.5)
				st += across * 0.05 * stroke + face * 0.05 - neck * 0.03
				_ik(sk, "Left", nk, left * 0.5 - up - fwd * 0.3, w)
				_aim_hand(sk, "LeftHand", (across * 0.6 + face * -0.3 + neck * 0.4).normalized(), w)
				_ik(sk, "Right", st - across * 0.08, right * 0.8 - up * 0.6 - fwd * 0.2, w)
				_aim_hand(sk, "RightHand", (across * -0.2 - neck * 0.75 + face * -0.25).normalized(), w)


## A socket of the prop in skeleton space (the prop's transform is skeleton-relative).
func socket_skel(_sk: Skeleton3D, socket: String) -> Vector3:
	if prop == null or not _sockets.has(socket):
		return Vector3.INF
	return prop.transform * (_sockets[socket] as Transform3D).origin


func _socket(socket: String) -> Transform3D:
	return _sockets.get(socket, Transform3D.IDENTITY)


func _place(xf: Transform3D) -> void:
	var s := prop.transform.basis.get_scale()
	prop.transform = Transform3D(xf.basis.orthonormalized().scaled(s), xf.origin)


func _salute(sk: Skeleton3D, f: Dictionary, w: float) -> void:
	var right := -(f.left as Vector3)
	var head: Vector3 = f.head
	var target: Vector3 = head + (f.fwd as Vector3) * 0.13 + right * 0.1 + (f.up as Vector3) * 0.03
	_ik(sk, "Right", target, right - (f.up as Vector3) * 0.3, w)
	_aim_hand(sk, "RightHand", ((f.left as Vector3) * 0.8 + (f.up as Vector3) * 0.35 + (f.fwd as Vector3) * 0.15).normalized(), w)


## Turns the head (and a little of the neck) towards `p` (skeleton space), clamped, by weight w.
func _look(sk: Skeleton3D, f: Dictionary, p: Vector3, w: float) -> void:
	var to: Vector3 = p - (f.head as Vector3)
	var up: Vector3 = f.up
	var flat := (to - up * to.dot(up)).normalized()
	if flat.length() < 0.5:
		return
	var yaw := (f.fwd as Vector3).signed_angle_to(flat, up)
	yaw = clampf(yaw, -LOOK_LIMIT, LOOK_LIMIT) * w
	var neck := sk.find_bone("Neck")
	if neck >= 0:
		_turn(sk, "Neck", up, yaw * 0.35)
	_turn(sk, "Head", up, yaw * 0.65)


## Two-bone IK for one arm ("Left" / "Right"): the wrist towards `target` (skeleton space) by weight w, the elbow bent
## towards `pole`.
func _ik(sk: Skeleton3D, side: String, target: Vector3, pole: Vector3, w: float) -> void:
	var iu := sk.find_bone(side + "UpperArm")
	var il := sk.find_bone(side + "LowerArm")
	var ih := sk.find_bone(side + "Hand")
	if iu < 0 or il < 0 or ih < 0 or w <= 0.0:
		return
	var a := sk.get_bone_global_pose(iu).origin
	var b := sk.get_bone_global_pose(il).origin
	var c := sk.get_bone_global_pose(ih).origin
	var t := c.lerp(target, w)
	var l1 := a.distance_to(b)
	var l2 := b.distance_to(c)
	var dv := t - a
	var d := clampf(dv.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var dir := dv.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var perp := pole - dir * pole.dot(dir)
	if perp.length() < 1e-4:
		perp = (b - a) - dir * (b - a).dot(dir)
	perp = perp.normalized()
	var elbow := a + dir * (l1 * cos_a) + perp * (l1 * sqrt(maxf(0.0, 1.0 - cos_a * cos_a)))
	_rotate_to(sk, iu, b - a, elbow - a)
	var b2 := sk.get_bone_global_pose(il).origin
	var c2 := sk.get_bone_global_pose(ih).origin
	_rotate_to(sk, il, c2 - b2, (a + dir * d) - b2)


## Rotates bone i (about its joint) the shortest way so `from` points along `to`.
func _rotate_to(sk: Skeleton3D, i: int, from: Vector3, to: Vector3) -> void:
	var f := from.normalized()
	var t := to.normalized()
	var axis := f.cross(t)
	if axis.length() < 1e-6:
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis.normalized(), f.angle_to(t)) * p.basis, p.origin))


## Sets a bone's skeleton-space orientation (keeping its scale), blended from its current one by w.
func _set_basis(sk: Skeleton3D, bone: String, b: Basis, w: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var p := sk.get_bone_global_pose(i)
	var s := p.basis.get_scale()
	var q := p.basis.orthonormalized().get_rotation_quaternion().slerp(b.orthonormalized().get_rotation_quaternion(), w)
	sk.set_bone_global_pose(i, Transform3D(Basis(q).scaled(s), p.origin))


## Turns a hand so its fingers (wrist -> middle knuckle) point along `dir`, by weight w.
func _aim_hand(sk: Skeleton3D, hand: String, dir: Vector3, w: float) -> void:
	var i := sk.find_bone(hand)
	var k := sk.find_bone(hand.trim_suffix("Hand") + "MiddleProximal")
	if i < 0 or k < 0 or w <= 0.0:
		return
	var cur := sk.get_bone_global_pose(k).origin - sk.get_bone_global_pose(i).origin
	var want := cur.normalized().slerp(dir.normalized(), w)
	_rotate_to(sk, i, cur, want)


func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var p := sk.get_bone_global_pose(i)
	sk.set_bone_global_pose(i, Transform3D(Basis(axis.normalized(), angle) * p.basis, p.origin))
