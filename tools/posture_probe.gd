extends SceneTree
## Posture probe (headless): measures the standing pose -- arms, spine, head, legs -- at every step of the chain that
## makes it, so a change in posture can be traced to the step that causes it (docs/POSTURE.md is written from this):
##   godot --headless --path . -s res://tools/posture_probe.gd [-- <clip> ...]
##   rest        the rest silhouettes: the profile's, the Mixamo rig's, the pack rig's / each body scene's
##   source      a clip on the rig it was authored on (Mixamo FBX; the pack's animated IK rig)
##   library     the shared library's clip on each body scene's skeleton, nothing else
##   game        the same on a CharacterBuilder model (proportions + RelaxedHands + Posture), read after the modifiers
## Angles are degrees in the character's own frame (skeleton space: +Z forward, +X the character's left, +Y up);
## "fwd" is the side view (+ forward of vertical), "out" the front view (+ away from the body). Distances are cm.

const MIXAMO := {"Idle_Mixamo": "res://assets/packs/mixamo/Idle.fbx", "Run_Mixamo": "res://assets/packs/mixamo/Running.fbx"}
const PACK_SRC := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Individual Characters/glTF/Spacesuit.gltf"
const PACK_BONES := {
	"Hips": "Hips", "Spine": "Abdomen", "Chest": "Torso", "UpperChest": "Chest", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "LowerArm.L", "LeftHand": "Wrist.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "LowerArm.R", "RightHand": "Wrist.R",
	"LeftUpperLeg": "UpperLeg.L", "LeftLowerLeg": "LowerLeg.L", "LeftFoot": "Foot.L",
	"RightUpperLeg": "UpperLeg.R", "RightLowerLeg": "LowerLeg.R", "RightFoot": "Foot.R",
}
const BONES := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand", "RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]
const SAMPLES := 8
const COLS := ["torso", "chest", "neck", "head", "jut", "clavF", "clavUp", "uaF", "uaOut", "uaTorso", "elbow", "faF", "elbZ", "handZ", "handGap", "thighF", "knee", "feet", "toe", "hipsZ", "palm", "footY", "slide", "handX"]


func _initialize() -> void:
	var clips := OS.get_cmdline_user_args()
	var lib := load("res://assets/animations/humanoid_base.res") as AnimationLibrary
	print("columns: torso = hips->neck lean fwd | chest / neck / head = that bone's pitch from its rest (+ = tipped forward, chin down)")
	print("         jut = head joint ahead of the neck joint's rest offset (cm) | clavF / clavUp = clavicle forward / raised from its rest,")
	print("         as the chest carries it (in the upper chest's frame)")
	print("         uaF / uaOut = upper arm from vertical, side / front view | uaTorso = uaF minus the torso's lean | elbow = bend")
	print("         faF = forearm from vertical, side | elbZ / handZ = elbow / wrist ahead of the shoulder joint (cm) | handGap = wrist")
	print("         outside the hip joint (cm) | thighF = thigh fwd | knee = bend | feet = ankles apart (cm) | toe = toe-out | hipsZ =")
	print("         hips ahead of the ankles' midpoint, less the same at rest (cm) | palm = the palm's facing, 0 = the body, 90 = behind")
	print("         | footY = ankles above their rest height (cm) | slide = an ankle's furthest travel from its mean place over")
	print("         the clip (cm). Arms / legs: mean of left and right.")
	await process_frame
	_rests()
	print("\n== source: a clip on the rig it was authored on")
	_header()
	for clip: String in MIXAMO:
		_source_mixamo(clip, MIXAMO[clip])
	for clip in ["Idle", "Idle_Neutral", "Walk", "Run", "Idle_Gun", "Idle_Sword"]:
		await _source_pack(clip)
	if clips.is_empty():
		clips = ["Idle_Mixamo", "Idle", "Idle_Pack", "Idle_Neutral", "Walk", "Run", "Run_Pack", "Idle_Gun", "Idle_Sword"]
	for body in ["masculine", "feminine"]:
		print("\n== library clip on the %s body skeleton (no proportions, no modifiers)" % body)
		_header()
		for clip: String in clips:
			if lib.has_animation(clip):
				_library(body, clip, lib.get_animation(clip))
	for body in ["masculine", "feminine"]:
		print("\n== game: CharacterBuilder model, %s (read after the modifiers)" % body)
		_header()
		for clip: String in clips:
			if lib.has_animation(clip):
				for mode in ["off", "on"]:
					await _game(body, clip, lib, mode)
	quit()


# ------------------------------------------------------------------ rests

func _rests() -> void:
	print("\n== rest silhouettes (direction of each bone, joint to next joint: fwd / up or out, degrees)")
	var prof := SkeletonProfileHumanoid.new()
	var pg := {}
	for i in prof.bone_size:
		var par := prof.get_bone_parent(i)
		pg[String(prof.get_bone_name(i))] = (pg[String(par)] as Transform3D) * prof.get_reference_pose(i) if pg.has(String(par)) else prof.get_reference_pose(i)
	_rest_row("profile reference", pg)
	for src: Array in [["mixamo Idle.fbx", MIXAMO["Idle_Mixamo"]], ["pack Spacesuit.fbx", "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Humanoid Rig/Individual Characters/FBX/Spacesuit.fbx"],
			["body masculine", CharacterParts.body_scene("masculine")], ["body feminine", CharacterParts.body_scene("feminine")]]:
		var sc := (load(String(src[1])) as PackedScene).instantiate()
		var sk := sc.get_node("%GeneralSkeleton") as Skeleton3D
		_rest_row(String(src[0]), _rest_of(sk))
		sc.free()


func _rest_row(label: String, g: Dictionary) -> void:
	var seg := func(a: String, b: String) -> Vector3: return ((g[b] as Transform3D).origin - (g[a] as Transform3D).origin)
	var s := "  %-20s" % label
	# spine / neck: lean forward from vertical
	for p: Array in [["Hips", "Spine"], ["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Neck", "Head"]]:
		var v: Vector3 = seg.call(p[0], p[1])
		s += " %s>%s fwd %+5.1f |" % [String(p[0]).left(5), String(p[1]).left(5), rad_to_deg(atan2(v.z, v.y))]
	print(s)
	s = "  %-20s" % ""
	# arm bones (T-pose): forward and raised from straight out to the side
	for p: Array in [["LeftShoulder", "LeftUpperArm"], ["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"]]:
		var v: Vector3 = seg.call(p[0], p[1])
		s += " %s fwd %+5.1f up %+5.1f |" % [String(p[0]).trim_prefix("Left"), rad_to_deg(atan2(v.z, v.x)), rad_to_deg(atan2(v.y, v.x))]
	for p: Array in [["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"]]:
		var v: Vector3 = seg.call(p[0], p[1])
		s += " %s fwd %+5.1f out %+5.1f |" % [String(p[0]).trim_prefix("Left"), rad_to_deg(atan2(v.z, -v.y)), rad_to_deg(atan2(v.x, -v.y))]
	print(s)


func _rest_of(sk: Skeleton3D) -> Dictionary:
	var out := {}
	for n: String in BONES:
		var b := sk.find_bone(n)
		if b >= 0:
			out[n] = sk.get_bone_global_rest(b)
	return out


func _pose_of(sk: Skeleton3D) -> Dictionary:
	var out := {}
	for n: String in BONES:
		var b := sk.find_bone(n)
		if b >= 0:
			out[n] = sk.get_bone_global_pose(b)
	return out


# ------------------------------------------------------------------ sources

## A Mixamo FBX's own clip on its own skeleton.
func _source_mixamo(label: String, path: String) -> void:
	var sc := (load(path) as PackedScene).instantiate()
	root.add_child(sc)
	var sk := sc.get_node("%GeneralSkeleton") as Skeleton3D
	var ap := sc.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	ap.active = false
	var anim := ap.get_animation(ap.get_animation_list()[0])
	var rest := _rest_of(sk)
	var rows := []
	for k in SAMPLES:
		_apply(sk, anim, anim.length * k / SAMPLES)
		rows.append(metrics(_pose_of(sk), rest))
	_row("%s on the Mixamo rig" % label, rows)
	sc.free()


## A pack clip on the pack's animated (IK) rig, measured on its own joints against its bind pose.
func _source_pack(clip: String) -> void:
	var sc := (load(PACK_SRC) as PackedScene).instantiate() as Node3D
	root.add_child(sc)
	var sk := sc.get_node("CharacterArmature/Skeleton3D") as Skeleton3D
	var ap := sc.get_node("AnimationPlayer") as AnimationPlayer
	await process_frame
	var bind := {}
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var skin := (mi as MeshInstance3D).skin
		if skin:
			for i in skin.get_bind_count():
				var bn := String(skin.get_bind_name(i))
				bind[bn if bn != "" else sk.get_bone_name(skin.get_bind_bone(i))] = skin.get_bind_pose(i).affine_inverse()
	var rest := {}
	for n: String in PACK_BONES:
		rest[n] = bind.get(PACK_BONES[n], Transform3D())
	if not ap.has_animation(clip):
		sc.queue_free()
		return
	ap.assigned_animation = clip
	var rows := []
	for k in SAMPLES:
		ap.seek(ap.get_animation(clip).length * k / SAMPLES, true)
		var pose := {}
		for n: String in PACK_BONES:
			pose[n] = sk.get_bone_global_pose(sk.find_bone(PACK_BONES[n]))
		rows.append(metrics(pose, rest))
	_row("%s on the pack's IK rig" % clip, rows)
	sc.queue_free()
	await process_frame


# ------------------------------------------------------------------ the library on our skeletons

func _library(body: String, clip: String, anim: Animation) -> void:
	var sc := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
	root.add_child(sc)
	var sk := sc.get_node("%GeneralSkeleton") as Skeleton3D
	var rest := _rest_of(sk)
	var rows := []
	for k in SAMPLES:
		_apply(sk, anim, anim.length * k / SAMPLES)
		rows.append(metrics(_pose_of(sk), rest))
	_row(clip, rows)
	sc.free()


## The built model in the tree, the clip playing, the pose read as the skin sees it (after the modifiers).
func _game(body: String, clip: String, lib: AnimationLibrary, posture: String) -> void:
	var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
	root.add_child(m)
	var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
	var rest := _rest_of(sk)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = ap.get_path_to(m)
	ap.add_animation_library(&"", lib)
	var p := PostureModifier.of(m)
	if p:
		p.influence = 1.0 if posture == "on" else 0.0
		p.target = p.influence
	var seen := {}
	sk.skeleton_updated.connect(func() -> void: seen["pose"] = _pose_of(sk))
	ap.play(StringName(clip))
	ap.pause()
	var rows := []
	for k in SAMPLES:
		ap.seek(lib.get_animation(clip).length * k / SAMPLES, true)
		seen.erase("pose")
		for i in 3:
			await process_frame
		if seen.has("pose"):
			rows.append(metrics(seen["pose"], rest))
	_row("%s, posture %s" % [clip, posture], rows)
	m.queue_free()
	await process_frame


## Poses `sk` with `anim` at `time` (rotations; the hips' position, scaled as the mixer scales it).
static func _apply(sk: Skeleton3D, anim: Animation, time: float) -> void:
	for t in anim.get_track_count():
		var b := sk.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
		if b < 0:
			continue
		match anim.track_get_type(t):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(b, anim.rotation_track_interpolate(t, time))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(b, anim.position_track_interpolate(t, time) * sk.motion_scale)


# ------------------------------------------------------------------ the measurements

## The stance's numbers from a pose and its rest (profile bone name -> skeleton-space Transform3D). See COLS / the header.
static func metrics(g: Dictionary, rest: Dictionary) -> Dictionary:
	var o := func(n: String) -> Vector3: return (g[n] as Transform3D).origin
	var pitch := func(n: String) -> float:
		var d := (g[n] as Transform3D).basis.orthonormalized() * (rest[n] as Transform3D).basis.orthonormalized().inverse()
		var up := d * Vector3.UP
		return rad_to_deg(atan2(up.z, up.y))
	var m := {}
	var torso: Vector3 = o.call("Neck") - o.call("Hips")
	m.torso = rad_to_deg(atan2(torso.z, torso.y))
	m.chest = pitch.call("UpperChest")
	m.neck = pitch.call("Neck")
	m.head = pitch.call("Head")
	var jut_rest: float = (rest["Head"] as Transform3D).origin.z - (rest["Neck"] as Transform3D).origin.z
	m.jut = ((o.call("Head") as Vector3).z - (o.call("Neck") as Vector3).z - jut_rest) * 100.0
	var acc := {}
	for c in ["clavF", "clavUp", "uaF", "uaOut", "elbow", "faF", "elbZ", "handZ", "handGap", "thighF", "knee", "toe", "palm", "footY"]:
		acc[c] = 0.0
	var chest_turn := (g["UpperChest"] as Transform3D).basis.orthonormalized() * (rest["UpperChest"] as Transform3D).basis.orthonormalized().inverse()
	for side: Array in [["Left", 1.0], ["Right", -1.0]]:
		var s := String(side[0])
		var sx := float(side[1])
		# (the clavicle as the chest carries it: in the upper chest's frame, so a leaning chest doesn't read as a shoulder)
		var cl: Vector3 = chest_turn.inverse() * ((o.call(s + "UpperArm") as Vector3) - (o.call(s + "Shoulder") as Vector3))
		var cl0: Vector3 = (rest[s + "UpperArm"] as Transform3D).origin - (rest[s + "Shoulder"] as Transform3D).origin
		acc.clavF += rad_to_deg(atan2(cl.z, sx * cl.x) - atan2(cl0.z, sx * cl0.x))
		acc.clavUp += rad_to_deg(atan2(cl.y, sx * cl.x) - atan2(cl0.y, sx * cl0.x))
		var ua: Vector3 = o.call(s + "LowerArm") - o.call(s + "UpperArm")
		var fa: Vector3 = o.call(s + "Hand") - o.call(s + "LowerArm")
		acc.uaF += rad_to_deg(atan2(ua.z, -ua.y))
		acc.uaOut += rad_to_deg(atan2(sx * ua.x, -ua.y))
		acc.elbow += rad_to_deg(ua.angle_to(fa))
		acc.faF += rad_to_deg(atan2(fa.z, -fa.y))
		acc.elbZ += ((o.call(s + "LowerArm") as Vector3).z - (o.call(s + "UpperArm") as Vector3).z) * 100.0
		acc.handZ += ((o.call(s + "Hand") as Vector3).z - (o.call(s + "UpperArm") as Vector3).z) * 100.0
		acc.handGap += sx * ((o.call(s + "Hand") as Vector3).x - (o.call(s + "UpperLeg") as Vector3).x) * 100.0
		var th: Vector3 = o.call(s + "LowerLeg") - o.call(s + "UpperLeg")
		var sh: Vector3 = o.call(s + "Foot") - o.call(s + "LowerLeg")
		acc.thighF += rad_to_deg(atan2(th.z, -th.y))
		acc.knee += rad_to_deg(th.angle_to(sh))
		var fd := (g[s + "Foot"] as Transform3D).basis.orthonormalized() * (rest[s + "Foot"] as Transform3D).basis.orthonormalized().inverse()
		var toe := fd * Vector3(0, 0, 1)
		acc.toe += rad_to_deg(atan2(sx * toe.x, toe.z))
		var hd := (g[s + "Hand"] as Transform3D).basis.orthonormalized() * (rest[s + "Hand"] as Transform3D).basis.orthonormalized().inverse()
		var palm := hd * Vector3.DOWN                       # (the T-pose rest holds the palms down)
		acc.palm += rad_to_deg(atan2(-palm.z, -sx * palm.x))
		acc.footY += ((o.call(s + "Foot") as Vector3).y - (rest[s + "Foot"] as Transform3D).origin.y) * 100.0
	for c: String in acc:
		m[c] = float(acc[c]) * 0.5
	m.uaTorso = float(m.uaF) - float(m.torso)
	m.feet = ((o.call("LeftFoot") as Vector3).x - (o.call("RightFoot") as Vector3).x) * 100.0
	var mid: float = ((o.call("LeftFoot") as Vector3).z + (o.call("RightFoot") as Vector3).z) * 0.5
	var mid0: float = ((rest["LeftFoot"] as Transform3D).origin.z + (rest["RightFoot"] as Transform3D).origin.z) * 0.5
	m.hipsZ = (((o.call("Hips") as Vector3).z - mid) - ((rest["Hips"] as Transform3D).origin.z - mid0)) * 100.0
	# (the nearer hand's distance from the body's midline, cm: under ~5 it is crossing the chest)
	m.handX = minf((o.call("LeftHand") as Vector3).x, -(o.call("RightHand") as Vector3).x) * 100.0
	m.slide = 0.0                                           # (rows(): from the ankles' places over the samples)
	m._ankles = [o.call("LeftFoot"), o.call("RightFoot")]
	return m


func _header() -> void:
	var s := "  %-34s" % ""
	for c: String in COLS:
		s += "%8s" % c
	print(s)


## One line: every column's mean over the samples.
func _row(label: String, rows: Array) -> void:
	if rows.is_empty():
		print("  %-34s (no pose read)" % label)
		return
	var s := "  %-34s" % label
	var m := mean(rows)
	for c: String in COLS:
		s += "%8.1f" % float(m[c])
	print(s)


## The samples' mean per column; "slide" is an ankle's furthest travel from its mean place (cm).
static func mean(rows: Array) -> Dictionary:
	var out := {}
	for c: String in COLS:
		var sum := 0.0
		for r: Dictionary in rows:
			sum += float(r[c])
		out[c] = sum / rows.size()
	for side in 2:
		var mid := Vector3.ZERO
		for r: Dictionary in rows:
			mid += (r._ankles[side] as Vector3) / rows.size()
		for r: Dictionary in rows:
			out.slide = maxf(float(out.slide), (r._ankles[side] as Vector3).distance_to(mid) * 100.0)
	for r: Dictionary in rows:
		out.handX = minf(float(out.handX), float(r.handX))
	return out
