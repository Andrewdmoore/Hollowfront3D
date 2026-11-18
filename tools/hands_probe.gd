extends SceneTree
## v7 proportions / hands probe: the pack character as the FBX ships it (raw/Characters.fbx, not retargeted, its own
## rest) against the game's v7 build (CharacterBuilder: rest, and the Idle pose), all measured in metres at the same
## height (each scaled so the top of the head is at 1.80). Prints shoulder width, limb lengths, head size and where the
## hands hang (wrist / fingertip height as a fraction of the standing height, against hips and knees).
##   godot --headless --path . -s res://tools/hands_probe.gd [-- <clip>]

const V7 := preload("res://tools/v7_lib.gd")
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "hands_probe", ""):
		return
	CharacterParts.use_version("v7")
	var clip := String(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else "Idle"
	# the pack's own skeleton (raw FBX, Male_01 and Scavenger_01 share it)
	var raw := (load(V7.WORK + "/raw/Characters.fbx") as PackedScene).instantiate() as Node3D
	root.add_child(raw)
	await process_frame
	var rsk := raw.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var names := []
	for b in rsk.get_bone_count():
		names.append("%s<%s" % [rsk.get_bone_name(b), rsk.get_bone_name(rsk.get_bone_parent(b)) if rsk.get_bone_parent(b) >= 0 else "-"])
	print("[probe] raw bones: ", ", ".join(names))
	var rmap := {"Hips": "Hips", "UpperChest": "Spine_03", "Neck": "Neck", "Head": "Head", "LeftShoulder": "Clavicle_L",
		"LeftUpperArm": "Shoulder_L", "LeftLowerArm": "Elbow_L", "LeftHand": "Hand_L", "LeftUpperLeg": "UpperLeg_L",
		"LeftLowerLeg": "LowerLeg_L", "LeftFoot": "Ankle_L", "RightUpperArm": "Shoulder_R"}
	var top := _mesh_top(raw, "SM_Chr_ScifiWorlds_Male_01")
	var rs := 1.8 / top
	print("[probe] raw Male_01 mesh top %.3f (FBX units) -> scale %.4f" % [top, rs])
	_report("RAW rest", func(n: String) -> Vector3:
		var b := rsk.find_bone(rmap.get(n, n))
		return raw.global_transform.affine_inverse() * (rsk.global_transform * rsk.get_bone_global_rest(b)).origin * rs, _finger_tip(rsk, "Hand_L", rs, raw))
	# the game build
	for body in ["masculine", "feminine"]:
		var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
		root.add_child(m)
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		var s := 1.0
		var rest_fn := func(n: String) -> Vector3: return sk.global_transform * sk.get_bone_global_rest(sk.find_bone(n)).origin
		var head_top := _skinned_top(m)
		print("[probe] %s: model scale %.4f, skeleton global scale %s, mesh top %.3f, motion_scale %.3f, Head pose scale %s" % [body,
			m.basis.get_scale().x, sk.global_transform.basis.get_scale(), head_top, sk.motion_scale, sk.get_bone_pose_scale(sk.find_bone("Head"))])
		_report("GAME %s rest" % body, rest_fn, Vector3.ZERO)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(StringName(clip))
		ap.seek(ap.current_animation_length * 0.3, true)
		await process_frame
		await process_frame
		var pose_fn := func(n: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var tip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftMiddleDistal")).origin
		_report("GAME %s %s" % [body, clip], pose_fn, tip)
		var ua: Vector3 = pose_fn.call("LeftLowerArm") - pose_fn.call("LeftUpperArm")
		var fa: Vector3 = pose_fn.call("LeftHand") - pose_fn.call("LeftLowerArm")
		print("[probe]   elbow bend %.1f deg, upper arm from vertical %.1f deg (out %.3f fwd %.3f)" % [rad_to_deg(ua.angle_to(fa)),
			rad_to_deg(ua.angle_to(Vector3.DOWN)), ua.normalized().x, ua.normalized().z])
		if body == "masculine":
			print("[probe] clips: ", ", ".join(Array(ap.get_animation_list())))
			var cl := sk.find_bone("LeftShoulder")
			var ua_b := sk.find_bone("LeftUpperArm")
			var rest_dir := (sk.get_bone_global_rest(ua_b).origin - sk.get_bone_global_rest(cl).origin)
			print("[probe] clavicle length %.3f, rest dir %s" % [rest_dir.length(), rest_dir.normalized()])
			for c: String in ["Idle", "Idle_Neutral", "Walk", "Run", "Idle_Gun", "Idle_Melee", "Run_Shoot", "Sit"]:
				if not ap.has_animation(c):
					continue
				ap.play(StringName(c))
				for frac in [0.0, 0.3, 0.6]:
					ap.seek(ap.current_animation_length * frac, true)
					await process_frame
					var d := sk.get_bone_global_pose(ua_b).origin - sk.get_bone_global_pose(cl).origin
					var ch := sk.get_bone_global_pose(sk.find_bone("UpperChest")).basis
					var dl := ch.inverse() * d       # in the chest's frame vs rest's chest frame
					var rl := sk.get_bone_global_rest(sk.find_bone("UpperChest")).basis.inverse() * rest_dir
					var u: Vector3 = sk.get_bone_global_pose(sk.find_bone("LeftLowerArm")).origin - sk.get_bone_global_pose(ua_b).origin
					var f: Vector3 = sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin - sk.get_bone_global_pose(sk.find_bone("LeftLowerArm")).origin
					print("[probe]   %-12s %.1f  clavicle vs chest: down %.1f deg fwd %.1f deg  elbow %.1f  wrist y %.3f" % [c, frac,
						rad_to_deg(asin(clampf(-dl.normalized().y, -1, 1)) - asin(clampf(-rl.normalized().y, -1, 1))),
						rad_to_deg(asin(clampf(dl.normalized().z, -1, 1)) - asin(clampf(rl.normalized().z, -1, 1))),
						rad_to_deg(u.angle_to(f)), (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin).y])
		m.queue_free()
	quit()


func _report(label: String, p: Callable, tip: Vector3) -> void:
	var sw: float = (p.call("LeftUpperArm") - p.call("RightUpperArm")).length()
	var ua: float = (p.call("LeftLowerArm") - p.call("LeftUpperArm")).length()
	var fa: float = (p.call("LeftHand") - p.call("LeftLowerArm")).length()
	var th: float = (p.call("LeftLowerLeg") - p.call("LeftUpperLeg")).length()
	var sh: float = (p.call("LeftFoot") - p.call("LeftLowerLeg")).length()
	var hips: Vector3 = p.call("Hips")
	print("[probe] %-24s shoulders %.3f  upperarm %.3f  forearm %.3f  arm/leg %.3f  thigh %.3f  shin %.3f  hips y %.3f  knee y %.3f  shoulder y %.3f  head y %.3f  neck->head %.3f  wrist y %.3f  tip y %s" % [
		label, sw, ua, fa, (ua + fa) / (th + sh), th, sh, hips.y, p.call("LeftLowerLeg").y, p.call("LeftUpperArm").y,
		p.call("Head").y, (p.call("Head") - p.call("Neck")).length(), p.call("LeftHand").y, "%.3f" % tip.y if tip != Vector3.ZERO else "-"])


func _finger_tip(sk: Skeleton3D, hand: String, s: float, raw: Node3D) -> Vector3:
	var h := sk.find_bone(hand)
	var best := Vector3.ZERO
	var far := 0.0
	for b in sk.get_bone_count():
		var p := b
		while p >= 0 and p != h:
			p = sk.get_bone_parent(p)
		if p != h:
			continue
		var o := sk.get_bone_global_rest(b).origin
		var d := o.distance_to(sk.get_bone_global_rest(h).origin)
		if d > far:
			far = d
			best = raw.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_rest(b)).origin * s
	print("[probe]   raw hand -> furthest finger joint %.3f (scaled %.3f)" % [far, far * s * sk.global_transform.basis.get_scale().x])
	return best


func _mesh_top(root_node: Node3D, mesh_name: String) -> float:
	for mi: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == mesh_name:
			var sk := mi.get_node(mi.skeleton) as Skeleton3D
			var hi := -INF
			var lo := INF
			var arr := mi.mesh.surface_get_arrays(0)
			for v: Vector3 in arr[Mesh.ARRAY_VERTEX]:
				var w := root_node.global_transform.affine_inverse() * mi.global_transform * v
				hi = maxf(hi, w.y)
				lo = minf(lo, w.y)
			print("[probe]   %s mesh y %.3f .. %.3f (in the scene)" % [mesh_name, lo, hi])
			return hi - lo
	return 1.8


func _skinned_top(m: Node3D) -> float:
	return CharacterCatalog.rest_height_of(m) * m.basis.get_scale().x
