extends SceneTree
## The v6 bodies' animation libraries, made from the shared ones (which stay v4's):
##   res://assets/animations/humanoid_base_v6.res   from humanoid_base.res
##   res://assets/animations/social_v6.res          from social.res (the /dance clips)
## Run: godot --headless --path . -s res://tools/build_v6_anim.gd [-- <base library>]   (after anything rebuilds the
## shared libraries)
## CharacterCatalog.animation_library() / social_library() hand out the pair that goes with the body version in use.
##
## Why v6 needs its own. The shared library carries corrections that are about v4's bodies, not about the motion:
##  - the import corrections (tools/import_mixamo_clips.gd _limbs): v4's rest pose is modelled a little bent (forearm
##    7.5 deg forward, thigh 5.5 deg forward, shin 3 deg back), so every Mixamo clip's arm and leg keys were re-aimed
##    until v4's bones POINT as the Mixamo rig's do. A clip's keys are turns from the rest pose, and the Synty rest is
##    a straight T-pose: the same keys on it leave the limbs those degrees off the other way (knees a little bent,
##    forearms back) -- the squat;
##  - the designed standing stance (tools/build_stance.gd) baked into Idle and Idle_Neutral: upper arms 19 deg out
##    and feet 40 cm apart, solved so v4's short arms clear its trunk from its narrow shoulders. On Synty's wide
##    shoulders and long arms the same angles carry the hands 30 cm out from the hips -- the "pushed out" arms.
## So here:
##  1. every clip is re-keyed bone by bone so each v6 bone turns FROM ITS OWN REST as v4's bone turns from its rest
##     in the world (the spine, head, collar bones, hands and feet: a mesh modelled upright stays upright, a foot flat
##     on the floor stays flat), and the upper arms, forearms, thighs and shins POINT where v4's point (LIMBS: the two
##     rests point them differently, and it is the direction that is the motion). Bone lengths are never touched: the
##     clips key rotations and the hips' position only, which the skeleton's motion scale sizes to the Synty legs.
##  2. Idle and Idle_Neutral are the Mixamo stand's motion (Idle_Mixamo: the breathing, the shifts of weight) about
##     a stance of the Synty body's own (_stand, STANCE): upright, the arms hanging beside the body from the Synty
##     shoulders, the legs straight under the hips -- not v4's designed stance (build_stance.gd), and not the sag the
##     Mixamo stand itself holds this body in (thighs 17 deg forward).
## Nothing else is v4's to undo: the walk, run, combat idles, attacks, casting and emotes are the same motions.

const SRC := {"res://assets/animations/humanoid_base.res": "res://assets/animations/humanoid_base_v6.res",
	"res://assets/animations/social.res": "res://assets/animations/social_v6.res"}
const V4_BODY := "res://assets/characters/bodies/masculine.scn"
const V6_BODY := "res://assets/characters/v6/skeleton.scn"
## Bones whose DIRECTION carries over (bone -> the joint it points at), per side.
const LIMBS := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}
## v6's standing clips: name -> the clip they are (after step 1).
const STAND := {"Idle": "Idle_Mixamo", "Idle_Neutral": "Idle_Mixamo"}
## Idle_Neutral (the NPCs who stand about: the roster gives it to half of them) is the same calm stand a little more
## open -- feet wider, arms a touch further from the body -- so the NPCs on it and those on Idle don't stand as
## twins (on v4 the two clips had different sources and stood differently; verify_npcs tells their outlines apart).
const STANCE_NEUTRAL := {
	"UpperArm": Vector3(0.21, -0.977, 0.0), "LowerArm": Vector3(0.15, -0.92, 0.36),
	"UpperLeg": Vector3(0.13, -0.991, 0.012), "LowerLeg": Vector3(0.035, -0.999, -0.02),
}
const FPS := 30.0
## The v6 standing stance: where each limb bone points on average (skeleton space, the LEFT side: +X the character's
## left, +Y up, +Z its front), and how far each foot's toes turn out (degrees).
##   upper arms 9 deg out from straight down, the elbows bent ~23 deg (forearms forward): the arms hang beside the body
##   with a natural bend, the wrists at the upper thigh (the Synty arms are long: hung straight from the shoulder,
##   at 7 deg out and 9 deg of bend, they put the wrists at mid-thigh and read lanky)
##   thighs and shins all but vertical: the feet under the hip joints, the legs at their full length
## The collar bones stand at their rest attitude on the chest, dropped CLAVICLE_DROP degrees (the Mixamo stand rolls
## them 17 deg forward and 12 deg down from the Synty rest: shoulders 3 cm low and rounded).
const STANCE := {
	"UpperArm": Vector3(0.156, -0.988, 0.0), "LowerArm": Vector3(0.10, -0.915, 0.39),
	"UpperLeg": Vector3(0.055, -0.998, 0.012), "LowerLeg": Vector3(0.02, -0.9995, -0.02),
}
const STANCE_TOE_OUT := 7.0
const CLAVICLE_DROP := 3.0


func _initialize() -> void:
	var sk4 := (load(V4_BODY) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	var sk6 := (load(V6_BODY) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	# per v6 bone: its v4 bone (-1: none, stays at rest), and the turn that points its rest where v4's rest points
	var from4 := PackedInt32Array()
	var aim: Array[Basis] = []
	var turned := []
	for b in sk6.get_bone_count():
		var name := sk6.get_bone_name(b)
		from4.append(sk4.find_bone(name))
		var a := Basis.IDENTITY
		var side := "Left" if name.begins_with("Left") else "Right" if name.begins_with("Right") else ""
		var core := name.trim_prefix(side)
		if side != "" and LIMBS.has(core) and from4[b] >= 0:
			var d6 := (_rest(sk6, side + String(LIMBS[core])) - _rest(sk6, name)).normalized()
			var d4 := (_rest(sk4, side + String(LIMBS[core])) - _rest(sk4, name)).normalized()
			a = Basis(Quaternion(d6, d4))
			turned.append("%s %.1f" % [name, rad_to_deg(d6.angle_to(d4))])
		aim.append(a)
	print("[v6 anim] rests apart (deg): %s" % ", ".join(turned))
	var failed := 0
	var args := OS.get_cmdline_user_args()
	for src: String in SRC:
		# (-- <file>: read the shared base library from another file, e.g. the committed one while the working copy
		# is mid-rebuild)
		var from := String(args[0]) if src.ends_with("humanoid_base.res") and not args.is_empty() else src
		if not ResourceLoader.exists(from):
			continue
		var lib: AnimationLibrary = load(from)
		print("[v6 anim] reading %s" % from)
		var out := AnimationLibrary.new()
		var names := Array(lib.get_animation_list())
		names.sort()
		for n: StringName in names:
			out.add_animation(n, _convert(lib.get_animation(n), sk4, sk6, from4, aim))
		for n: String in STAND:
			if out.has_animation(n) and out.has_animation(STAND[n]):
				var a := _stand(out.get_animation(STAND[n]), sk6, STANCE_NEUTRAL if n == "Idle_Neutral" else STANCE)
				a.loop_mode = Animation.LOOP_LINEAR
				a.set_meta(&"stance_of", STAND[n])        # (what tools/verify_posture.gd looks for, as on v4's)
				out.remove_animation(n)
				out.add_animation(n, a)
		_relax_fingers(out, sk6)
		var err := ResourceSaver.save(out, SRC[src], ResourceSaver.FLAG_COMPRESS)
		print("[v6 anim] %s: %d clips -> %s (err %d)" % [src.get_file(), names.size(), SRC[src], err])
		failed += int(err != OK)
	quit(failed)


## The standing clip: `src`'s motion (the breathing, the small shifts of weight) about the v6 stance instead of about
## wherever the Mixamo stand happens to hold the Synty body (thighs 17 deg forward, the trunk a little back: a sag).
##  - the trunk, neck and head sway about their rest attitude: upright, as the figure is modelled;
##  - the arms and legs sway about the STANCE directions (the mean over the clip is turned onto them);
##  - the feet are flat on the floor, toes STANCE_TOE_OUT apart; hands and fingers keep their pose on the forearm;
##  - the hips ride at the height that keeps the ankles at their rest height (straighter legs stand taller).
func _stand(src: Animation, sk: Skeleton3D, stance: Dictionary) -> Animation:
	var n := sk.get_bone_count()
	var track := {}
	var hips_pos := -1
	for t in src.get_track_count():
		var bone := sk.find_bone(String(src.track_get_path(t)).get_slice(":", 1))
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D and bone >= 0:
			track[bone] = t
		elif src.track_get_type(t) == Animation.TYPE_POSITION_3D:
			hips_pos = t
	var rest: Array[Basis] = []
	var grest: Array[Basis] = []
	for b in n:
		rest.append(sk.get_bone_rest(b).basis.orthonormalized())
		grest.append(sk.get_bone_global_rest(b).basis.orthonormalized())
	var frames := int(round(src.length * FPS))
	# the clip's own poses, in the world
	var poses := []
	for f in frames + 1:
		var time := minf(f / FPS, src.length)
		var g: Array[Basis] = []
		g.resize(n)
		for b in n:
			var local := Basis(src.rotation_track_interpolate(track[b], time)) if track.has(b) else rest[b]
			var p := sk.get_bone_parent(b)
			g[b] = g[p] * local if p >= 0 else local
		poses.append(g)
	# what to turn each bone by: the trunk back onto its rest, a limb's mean direction onto the stance's
	var fix := {}
	for name: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]:
		var b := sk.find_bone(name)
		var mean := Quaternion(0, 0, 0, 0)
		for g: Array in poses:
			var q := ((g[b] as Basis) * grest[b].inverse()).get_rotation_quaternion()
			if q.dot(Quaternion.IDENTITY) < 0.0:
				q = -q
			mean = Quaternion(mean.x + q.x, mean.y + q.y, mean.z + q.z, mean.w + q.w)
		fix[b] = Basis(mean.normalized()).inverse()
	for side in ["Left", "Right"]:
		for core: String in stance:
			var b := sk.find_bone(side + core)
			var child := sk.find_bone(side + String(LIMBS[core]))
			var bone_dir := grest[b].inverse() * (sk.get_bone_global_rest(child).origin - sk.get_bone_global_rest(b).origin).normalized()
			var mean := Vector3.ZERO
			for g: Array in poses:
				mean += (g[b] as Basis) * bone_dir
			var want: Vector3 = stance[core]
			want = Vector3(want.x if side == "Left" else -want.x, want.y, want.z).normalized()
			fix[b] = Basis(Quaternion(mean.normalized(), want))
	var out := Animation.new()
	out.length = src.length
	out.step = src.step
	for m in src.get_meta_list():
		out.set_meta(m, src.get_meta(m))
	var tracks := {}
	for b: int in track:
		tracks[b] = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tracks[b], src.track_get_path(track[b]))
	var pos_track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_track, src.track_get_path(hips_pos))
	var hips := sk.find_bone("Hips")
	var ankle_rest := sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin.y
	for f in frames + 1:
		var time := minf(f / FPS, src.length)
		var g: Array = poses[f]
		var fixed: Array[Basis] = []
		fixed.resize(n)
		var at: Array[Vector3] = []                  # joint positions, the hips at the origin
		at.resize(n)
		for b in n:
			var p := sk.get_bone_parent(b)
			var name := sk.get_bone_name(b)
			if fix.has(b):
				fixed[b] = (fix[b] as Basis) * (g[b] as Basis)
			elif name == "LeftShoulder" or name == "RightShoulder":
				# (on the chest as modelled, a little relaxed: down about the forward axis, +X is the left side)
				var drop := deg_to_rad(CLAVICLE_DROP) * (-1.0 if name.begins_with("Left") else 1.0)
				fixed[b] = Basis(Vector3(0, 0, 1), drop) * (fixed[p] * rest[b])
			elif name.ends_with("Foot"):
				fixed[b] = Basis(Vector3.UP, deg_to_rad(STANCE_TOE_OUT) * (1.0 if name.begins_with("Left") else -1.0)) * grest[b]
			else:                                    # (the pose it had on its parent)
				fixed[b] = (fixed[p] * ((g[p] as Basis).inverse() * (g[b] as Basis))) if p >= 0 else (g[b] as Basis)
			at[b] = at[p] + fixed[p] * sk.get_bone_rest(b).origin if p >= 0 and b != hips else Vector3.ZERO
			if tracks.has(b):
				var parent := fixed[p] if p >= 0 else Basis.IDENTITY
				out.rotation_track_insert_key(tracks[b], time, (parent.inverse() * fixed[b]).get_rotation_quaternion())
		var low := minf(at[sk.find_bone("LeftFoot")].y, at[sk.find_bone("RightFoot")].y)
		var was := src.position_track_interpolate(hips_pos, time)
		out.position_track_insert_key(pos_track, time, Vector3(was.x, (ankle_rest - low) / sk.motion_scale, was.z))
	return out


## 3. The fingers: every clip holds both hands in SyntyHands' relaxed pose. The keys converted from v4's five-fingered
## hands leave the Synty hand (thumb, index, one chain for the other three) a splayed claw; a held item's HandGrip
## still closes its hand at run time.
func _relax_fingers(lib: AnimationLibrary, sk: Skeleton3D) -> void:
	var pose := SyntyHands.relaxed(sk)
	for n: StringName in lib.get_animation_list():
		var a := lib.get_animation(n)
		var prefix := "%GeneralSkeleton"
		var have := {}
		for t in a.get_track_count():
			var path := String(a.track_get_path(t))
			prefix = path.get_slice(":", 0)
			if a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				have[sk.find_bone(path.get_slice(":", 1))] = t
		for b: int in pose:
			var t: int = have.get(b, -1)
			if t < 0:
				t = a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(t, NodePath("%s:%s" % [prefix, sk.get_bone_name(b)]))
			while a.track_get_key_count(t) > 0:
				a.track_remove_key(t, 0)
			a.rotation_track_insert_key(t, 0.0, pose[b])
			a.rotation_track_insert_key(t, a.length, pose[b])


func _rest(sk: Skeleton3D, bone: String) -> Vector3:
	return sk.get_bone_global_rest(sk.find_bone(bone)).origin


func _convert(a: Animation, sk4: Skeleton3D, sk6: Skeleton3D, from4: PackedInt32Array, aim: Array[Basis]) -> Animation:
	var rot_track := {}                              # v4 bone index -> rotation track
	var prefix := ""
	for t in a.get_track_count():
		var path := String(a.track_get_path(t))
		prefix = path.get_slice(":", 0)
		var bone := sk4.find_bone(path.get_slice(":", 1))
		if a.track_get_type(t) == Animation.TYPE_ROTATION_3D and bone >= 0:
			rot_track[bone] = t
	var out := Animation.new()
	out.length = a.length
	out.loop_mode = a.loop_mode
	out.step = a.step
	for m in a.get_meta_list():
		if m != &"melee_hand_base":                  # (tools/build_melee_stance.gd's own note about v4's keys)
			out.set_meta(m, a.get_meta(m))
	# the hips' position (and anything else that isn't a bone's rotation) as it is
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			a.copy_track(t, out)
	var tracks := PackedInt32Array()
	for b in sk6.get_bone_count():
		var ti := -1
		if from4[b] >= 0:
			ti = out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(ti, NodePath("%s:%s" % [prefix, sk6.get_bone_name(b)]))
		tracks.append(ti)
	var rest4: Array[Basis] = []
	var grest4: Array[Basis] = []
	for b in sk4.get_bone_count():
		rest4.append(sk4.get_bone_rest(b).basis.orthonormalized())
		grest4.append(sk4.get_bone_global_rest(b).basis.orthonormalized())
	var rest6: Array[Basis] = []
	var grest6: Array[Basis] = []
	for b in sk6.get_bone_count():
		rest6.append(sk6.get_bone_rest(b).basis.orthonormalized())
		grest6.append(sk6.get_bone_global_rest(b).basis.orthonormalized())
	var frames := int(round(a.length * FPS))
	var g4: Array[Basis] = []
	g4.resize(sk4.get_bone_count())
	var g6: Array[Basis] = []
	g6.resize(sk6.get_bone_count())
	for f in frames + 1:
		var time := minf(f / FPS, a.length)
		for b in sk4.get_bone_count():               # (parents come first in a skeleton)
			var local := Basis(a.rotation_track_interpolate(rot_track[b], time)) if rot_track.has(b) else rest4[b]
			var p := sk4.get_bone_parent(b)
			g4[b] = g4[p] * local if p >= 0 else local
		for b in sk6.get_bone_count():
			var p := sk6.get_bone_parent(b)
			var parent := g6[p] if p >= 0 else Basis.IDENTITY
			if from4[b] < 0:
				g6[b] = parent * rest6[b]
				continue
			# the bone's turn in the world on v4, from v4's rest; on v6 from its own rest (aimed, for a limb)
			g6[b] = (g4[from4[b]] * grest4[from4[b]].inverse()) * aim[b] * grest6[b]
			out.rotation_track_insert_key(tracks[b], time, (parent.inverse() * g6[b]).get_rotation_quaternion())
	return out
