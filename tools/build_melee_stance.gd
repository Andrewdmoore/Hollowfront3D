extends SceneTree
## Melee clips of the shared humanoid library, fitted to a weapon held by the catalog's melee attach rule:
## 1. Idle_Sword (the Soldier's combat idle, data/classes.json idle_combat) gets a ready guard: the pack's Idle_Sword is Idle with the sword fingers only, so the weapon would hang exactly as it does
## out of combat. This rewrites its right upper / lower arm tracks from Idle's, turned so the upper arm swings a
## little forward and the elbow bends to bring the forearm forward across the body at waist height; the wrist keeps
## Idle's, so the thumb side of the fist turns up and a melee weapon held by attach.melee angles up-forward. Idle's
## breathing stays in the keys.
## 2. Sword_Slash's wind-up (the fist raised over the left shoulder) turns the thumb side back, so the weapon would point
## behind the character: the right wrist bends forward there (WINDUP: a smooth bump, at its peak the weapon's shaft
## turned until it points FORWARD_MIN forward), leaving the strike and follow-through as they were.
## Both read their sources every run (Idle; the slash's original hand keys, kept in the clip's meta), so it can be
## re-run; run it again after tools/bake_humanoid_animations.gd (which rebuilds both clips from the pack):
##   godot --headless --path . -s res://tools/build_melee_stance.gd

const LIBRARY := "res://assets/animations/humanoid_base.res"
const CLIP := "Idle_Sword"
const SOURCE := "Idle"
## Wanted directions in the character's frame (forward, up, right): shoulder -> elbow and elbow -> wrist.
const UPPER_ARM := Vector3(0.32, -0.94, 0.08)
const FOREARM := Vector3(0.86, 0.22, -0.42)
const SLASH := "Sword_Slash"
## the wind-up bump: start, peak, end (s)
const WINDUP := [0.08, 0.22, 0.38]
## the shaft's forward share at the wind-up's peak
const FORWARD_MIN := 0.12
const BASE_META := &"melee_hand_base"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var lib := load(LIBRARY) as AnimationLibrary
	var src := lib.get_animation(SOURCE)
	var dst := lib.get_animation(CLIP)
	var model := CharacterBuilder.build(CharacterAppearance.default_for("masculine"))
	root.add_child(model)
	await process_frame
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	for t in src.get_track_count():
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var b := sk.find_bone(String(src.track_get_path(t).get_concatenated_subnames()))
			if b >= 0:
				sk.set_bone_pose_rotation(b, src.rotation_track_interpolate(t, 0.0))
	# skeleton-space directions of the character's frame (the model faces -Z)
	var to_sk := sk.global_transform.basis.inverse().orthonormalized()
	var frame := func(v: Vector3) -> Vector3: return (to_sk * Vector3(v.z, v.y, -v.x)).normalized()
	var ua := sk.find_bone("RightUpperArm")
	var la := sk.find_bone("RightLowerArm")
	var hand := sk.find_bone("RightHand")
	var g_ua := sk.get_bone_global_pose(ua)
	var g_la := sk.get_bone_global_pose(la)
	var g_hand := sk.get_bone_global_pose(hand)
	var parent_ua := sk.get_bone_global_pose(sk.get_bone_parent(ua))
	assert(sk.get_bone_parent(la) == ua)
	# upper arm: shortest turn onto UPPER_ARM; the forearm turns with it, then onto FOREARM
	var r1 := Quaternion((g_la.origin - g_ua.origin).normalized(), frame.call(UPPER_ARM))
	var f0: Vector3 = r1 * (g_hand.origin - g_la.origin).normalized()
	var r2 := Quaternion(f0, frame.call(FOREARM))
	var new_ua := Basis(r1) * g_ua.basis
	var new_la := Basis(r2) * Basis(r1) * g_la.basis
	var d_ua := (Basis(sk.get_bone_pose_rotation(ua)).inverse() * parent_ua.basis.inverse() * new_ua).get_rotation_quaternion()
	var d_la := (Basis(sk.get_bone_pose_rotation(la)).inverse() * new_ua.inverse() * new_la).get_rotation_quaternion()
	for bone in [["RightUpperArm", d_ua], ["RightLowerArm", d_la]]:
		var path := NodePath("%GeneralSkeleton:" + bone[0])
		var ts := src.find_track(path, Animation.TYPE_ROTATION_3D)
		var td := dst.find_track(path, Animation.TYPE_ROTATION_3D)
		assert(ts >= 0 and td >= 0, "no %s track" % bone[0])
		while dst.track_get_key_count(td) > 0:
			dst.track_remove_key(td, 0)
		for k in src.track_get_key_count(ts):
			var q: Quaternion = src.track_get_key_value(ts, k)
			dst.rotation_track_insert_key(td, src.track_get_key_time(ts, k), (q * bone[1]).normalized())
	_windup(lib.get_animation(SLASH), model, sk, frame)
	var err := ResourceSaver.save(lib, LIBRARY)
	print("[melee_stance] %s: right arm guard from %s (upper arm %s, forearm %s) -> %s, err %d" % [CLIP, SOURCE, UPPER_ARM, FOREARM, LIBRARY, err])
	quit(err)


## Bends the right wrist forward through the slash's wind-up (see the class doc).
func _windup(anim: Animation, model: Node3D, sk: Skeleton3D, frame: Callable) -> void:
	var path := NodePath("%GeneralSkeleton:RightHand")
	var th := anim.find_track(path, Animation.TYPE_ROTATION_3D)
	if not anim.has_meta(BASE_META):
		var base := []
		for k in anim.track_get_key_count(th):
			base.append([anim.track_get_key_time(th, k), anim.track_get_key_value(th, k)])
		anim.set_meta(BASE_META, base)
	var base: Array = anim.get_meta(BASE_META)
	# pose the skeleton at the peak (the original hand)
	for t in anim.get_track_count():
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D and t != th:
			var b := sk.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
			if b >= 0:
				sk.set_bone_pose_rotation(b, anim.rotation_track_interpolate(t, WINDUP[1]))
	var hand := sk.find_bone("RightHand")
	sk.set_bone_pose_rotation(hand, _base_at(base, WINDUP[1]))
	var g := sk.get_bone_global_pose(hand).basis.orthonormalized()
	var melee: Dictionary = GearCatalog.data().get("attach", {}).get("melee", {})
	var shaft := g * (GearCatalog.attach_offset(melee).basis * Vector3(0, 0, -1)).normalized()
	var fwd: Vector3 = frame.call(Vector3(1, 0, 0))
	var want := (shaft + fwd * maxf(0.0, FORWARD_MIN - shaft.dot(fwd))).normalized()
	var d := (g.inverse() * Basis(Quaternion(shaft, want)) * g).get_rotation_quaternion()
	while anim.track_get_key_count(th) > 0:
		anim.track_remove_key(th, 0)
	for kv in base:
		var t: float = kv[0]
		var w := 0.0
		if t > WINDUP[0] and t < WINDUP[2]:
			w = smoothstep(WINDUP[0], WINDUP[1], t) if t <= WINDUP[1] else 1.0 - smoothstep(WINDUP[1], WINDUP[2], t)
		anim.rotation_track_insert_key(th, t, ((kv[1] as Quaternion) * Quaternion.IDENTITY.slerp(d, w)).normalized())
	print("[melee_stance] %s: wind-up wrist %.0f deg at %.2fs (shaft forward %+.2f -> %+.2f)" % [SLASH,
		rad_to_deg(d.get_angle()), WINDUP[1], shaft.dot(fwd), want.dot(fwd)])


func _base_at(base: Array, t: float) -> Quaternion:
	for i in range(1, base.size()):
		if base[i][0] >= t:
			var a: Array = base[i - 1]
			var b: Array = base[i]
			return (a[1] as Quaternion).slerp(b[1], inverse_lerp(a[0], b[0], t))
	return base[-1][1]
