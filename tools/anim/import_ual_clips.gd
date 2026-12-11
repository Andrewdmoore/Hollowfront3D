extends SceneTree
## Quaternius' Universal Animation Library (CC0; docs/CREDITS.md) -> the v6/v7 clip library
## (res://assets/animations/humanoid_base_v6.res). The raw pack is untracked, in assets/packs/anims/quaternius_ual/
## (OpenGameArt "Universal Animation Library", the Standard zip: its Godot GLB).
## Run twice, with an import in between (the first run writes the humanoid BoneMap into the GLB's .import):
##   godot --headless --path . -s res://tools/anim/import_ual_clips.gd
##   godot --headless --path . --import
##   godot --headless --path . -s res://tools/anim/import_ual_clips.gd
##   godot --headless --path . -s res://tools/build_player_anim.gd        (the cast / channel nodes pick Cast_* up)
## Re-run it after tools/build_v6_anim.gd (which rebuilds the library from the shared one and drops these), as
## tools/build_rifle_clips.gd.
##
## The retarget is the importer's (as tools/import_mixamo_clips.gd): a SkeletonProfileHumanoid BoneMap from the
## pack's Rigify DEF- bones, renamed into %GeneralSkeleton, fix_silhouette with the spine / clavicles / feet kept
## (KEEP_REST). Then, as there: the limbs are re-aimed so each upper arm, forearm, thigh and shin POINTS where it
## points on the pack's rig (the v7 Synty rest and the pack's rest hold them a few degrees apart, and it is the
## direction that is the motion), the Hips' horizontal drift is taken out (in place), and the clip is renamed (CLIPS).
## Clip names are stable: CLIPS only adds names; Cast_Channel / Cast_Release are the slots tools/build_player_anim.gd
## always looked for (Interact stood in for them).
const GLB := "res://assets/packs/anims/quaternius_ual/Animation Library[Standard]/Godot/AnimationLibrary_Godot_Standard.glb"
const LIB := "res://assets/animations/humanoid_base_v6.res"
const BONE_MAP := "res://assets/characters/bone_maps/quaternius_ual.tres"
const BODY := "res://assets/characters/v7/skeleton.scn"
## pack clip -> [our clip, loops]
const CLIPS := {
	"Spell_Simple_Idle": ["Cast_Channel", true],
	"Spell_Simple_Shoot": ["Cast_Release", false],
	"Spell_Simple_Enter": ["Cast_Enter", false],
	"Sword_Attack": ["Melee_Sword", false],
	"Sword_Idle": ["Idle_Blade", true],
	"Punch_Jab": ["Melee_Jab", false],
	"Punch_Cross": ["Melee_Cross", false],
	"Push": ["Melee_Push", false],
	"Pistol_Shoot": ["Shoot_Pistol", false],
	"Hit_Chest": ["Hit_Chest", false],
	"Hit_Head": ["Hit_Head", false],
	"Death01": ["Death_Fall", false],
	"Roll": ["Dodge_Roll", false],
	"PickUp_Table": ["Pick_Up", false],
}
## Clips whose feet must stay where they are (a death: the body falls over its feet, it doesn't slide -- verify_mob_ai).
const PLANT := ["Death_Fall"]
const KEEP_REST := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder",
	"LeftFoot", "RightFoot", "LeftToes", "RightToes"]
const LIMBS := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}
const SIDE := {"Left": "L", "Right": "R"}
const FINGERS := {"Index": "f_index", "Middle": "f_middle", "Ring": "f_ring", "Little": "f_pinky"}


func _map() -> Dictionary:
	var m := {"Hips": "DEF-hips", "Spine": "DEF-spine.001", "Chest": "DEF-spine.002", "UpperChest": "DEF-spine.003",
		"Neck": "DEF-neck", "Head": "DEF-head"}
	for side: String in SIDE:
		var s := String(SIDE[side])
		m[side + "Shoulder"] = "DEF-shoulder." + s
		m[side + "UpperArm"] = "DEF-upper_arm." + s
		m[side + "LowerArm"] = "DEF-forearm." + s
		m[side + "Hand"] = "DEF-hand." + s
		m[side + "UpperLeg"] = "DEF-thigh." + s
		m[side + "LowerLeg"] = "DEF-shin." + s
		m[side + "Foot"] = "DEF-foot." + s
		m[side + "Toes"] = "DEF-toe." + s
		m[side + "ThumbMetacarpal"] = "DEF-thumb.01." + s
		m[side + "ThumbProximal"] = "DEF-thumb.02." + s
		m[side + "ThumbDistal"] = "DEF-thumb.03." + s
		for f: String in FINGERS:
			m[side + f + "Proximal"] = "DEF-%s.01.%s" % [FINGERS[f], s]
			m[side + f + "Intermediate"] = "DEF-%s.02.%s" % [FINGERS[f], s]
			m[side + f + "Distal"] = "DEF-%s.03.%s" % [FINGERS[f], s]
	return m


func _initialize() -> void:
	if not ResourceLoader.exists(GLB):
		print("[ual] %s missing: download the Universal Animation Library (Standard) -- docs/CREDITS.md" % GLB)
		quit(1)
		return
	var bm := BoneMap.new()
	bm.profile = SkeletonProfileHumanoid.new()
	var m := _map()
	for b: String in m:
		bm.set_skeleton_bone_name(b, m[b])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BONE_MAP.get_base_dir()))
	ResourceSaver.save(bm, BONE_MAP)
	if _configure(load(BONE_MAP)):
		print("[ual] wrote the BoneMap into the GLB's .import: run godot --headless --path . --import, then this again")
		quit()
		return
	var rig := (load(GLB) as PackedScene).instantiate()
	var ap: AnimationPlayer = rig.find_children("*", "AnimationPlayer", true, false)[0]
	var src := rig.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	if src == null:
		print("[ual] the GLB's skeleton isn't GeneralSkeleton: the retarget didn't apply (re-import)")
		quit(1)
		return
	var body := (load(BODY) as PackedScene).instantiate()
	root.add_child(body)                                # (in the tree: its bone transforms update)
	var dst := body.get_node("%GeneralSkeleton") as Skeleton3D
	var turn := {}
	var said := PackedStringArray()
	for side: String in SIDE:
		for bone: String in LIMBS:
			var child := side + String(LIMBS[bone])
			var want := src.get_bone_rest(src.find_bone(child)).origin.normalized()
			var ours := dst.get_bone_rest(dst.find_bone(child)).origin.normalized()
			turn[side + bone] = Quaternion(ours, want)
			if side == "Left":
				said.append("%s %.1f" % [bone, rad_to_deg(ours.angle_to(want))])
	var lib := load(LIB) as AnimationLibrary
	var baked := PackedStringArray()
	var profile := SkeletonProfileHumanoid.new()
	for from: String in CLIPS:
		if not ap.has_animation(from):
			print("[ual] the pack has no %s" % from)
			continue
		var clip := ap.get_animation(from).duplicate(true) as Animation
		for t in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(t).get_concatenated_subnames())
			if bone == "" or profile.find_bone(bone) < 0 or bone == "Root":
				clip.remove_track(t)
				continue
			clip.track_set_path(t, NodePath("%GeneralSkeleton:" + bone))
		for side: String in SIDE:
			for bone: String in LIMBS:
				_turn_keys(clip, side + bone, turn.get(side + _limb_parent(bone), Quaternion.IDENTITY), turn[side + bone])
			for end: String in ["Hand", "Foot"]:
				_turn_keys(clip, side + end, turn[side + _limb_parent(end)], Quaternion.IDENTITY)
		_in_place(clip)
		var to := String(CLIPS[from][0])
		if to in PLANT:
			print("[ual] %s: feet planted (they drifted up to %.2f m)" % [to, _plant_feet(clip, dst)])
		clip.loop_mode = Animation.LOOP_LINEAR if bool(CLIPS[from][1]) else Animation.LOOP_NONE
		clip.set_meta(&"source", "Quaternius UAL: " + from)
		if lib.has_animation(to):
			lib.remove_animation(to)
		lib.add_animation(to, clip)
		baked.append("%s <- %s (%.2f s, %d tracks)" % [to, from, clip.length, clip.get_track_count()])
	print("[ual] limbs re-aimed by %s deg" % ", ".join(said))
	print("[ual] %s err=%d: %s" % [LIB, ResourceSaver.save(lib, LIB), ", ".join(baked)])
	rig.free()
	body.free()
	quit()


## The BoneMap / renamer / silhouette options on the GLB's skeleton. True if it changed anything.
func _configure(bm: BoneMap) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(GLB + ".import") != OK:
		print("[ual] no .import yet: run godot --headless --path . --import first")
		quit(1)
		return true
	var subs: Dictionary = cfg.get_value("params", "_subresources", {})
	var nodes: Dictionary = subs.get("nodes", {})
	var key := ""
	for k: String in nodes:
		if k.ends_with("Skeleton3D") or k.ends_with("Skeleton"):
			key = k
	if key == "":
		key = "PATH:" + _skeleton_path()
	var opts: Dictionary = nodes.get(key, {})
	if opts.get("retarget/bone_map") is BoneMap and Array(opts.get("retarget/rest_fixer/fix_silhouette/filter", [])) == Array(KEEP_REST):
		return false
	opts["retarget/bone_map"] = bm
	opts["retarget/bone_renamer/rename_bones"] = true
	opts["retarget/bone_renamer/unique_node/make_unique"] = true
	opts["retarget/bone_renamer/unique_node/skeleton_name"] = "GeneralSkeleton"
	opts["retarget/rest_fixer/fix_silhouette/enable"] = true
	opts["retarget/rest_fixer/fix_silhouette/filter"] = Array(KEEP_REST)
	nodes[key] = opts
	subs["nodes"] = nodes
	cfg.set_value("params", "_subresources", subs)
	cfg.save(GLB + ".import")
	for dest in cfg.get_value("deps", "dest_files", []):
		var md5 := String(dest).get_basename() + ".md5"
		if FileAccess.file_exists(md5):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(md5))
	return true


## The skeleton's node path in the GLB's scene (relative to its root), as the import's PATH: keys spell it.
func _skeleton_path() -> String:
	var rig := (load(GLB) as PackedScene).instantiate()
	var sk: Node = rig.find_children("*", "Skeleton3D", true, false)[0]
	var p := String(rig.get_path_to(sk))
	rig.free()
	return p


func _limb_parent(bone: String) -> String:
	for parent: String in LIMBS:
		if LIMBS[parent] == bone:
			return parent
	return ""


func _turn_keys(clip: Animation, bone: String, parent_turn: Quaternion, own_turn: Quaternion) -> void:
	var t := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
	if t < 0:
		return
	for k in clip.track_get_key_count(t):
		var q: Quaternion = clip.track_get_key_value(t, k)
		clip.track_set_key_value(t, k, (parent_turn.inverse() * q * own_turn).normalized())


func _in_place(clip: Animation) -> void:
	var t := clip.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if t < 0 or clip.track_get_key_count(t) < 2:
		return
	var n := clip.track_get_key_count(t)
	var p0: Vector3 = clip.track_get_key_value(t, 0)
	var p1: Vector3 = clip.track_get_key_value(t, n - 1)
	var t0 := clip.track_get_key_time(t, 0)
	var t1 := clip.track_get_key_time(t, n - 1)
	var drift := Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	for k in n:
		var f := (clip.track_get_key_time(t, k) - t0) / maxf(t1 - t0, 0.001)
		var v: Vector3 = clip.track_get_key_value(t, k)
		clip.track_set_key_value(t, k, v - drift * f)


## Moves each Hips position key so the point between the feet stays where it was at the first key (horizontally), on
## the v7 skeleton `sk`. Returns the largest drift taken out (m).
func _plant_feet(clip: Animation, sk: Skeleton3D) -> float:
	var th := clip.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	if th < 0:
		return 0.0
	var feet := [sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")]
	var hips := sk.find_bone("Hips")
	var scale := sk.motion_scale
	var rot := {}
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var b := sk.find_bone(String(clip.track_get_path(t).get_concatenated_subnames()))
			if b >= 0:
				rot[b] = t
	var m0 := Vector3.INF
	var most := 0.0
	var fixed: Array[Vector3] = []
	for k in clip.track_get_key_count(th):
		var time := clip.track_get_key_time(th, k)
		sk.reset_bone_poses()
		for b: int in rot:
			sk.set_bone_pose_rotation(b, clip.rotation_track_interpolate(rot[b], time))
		var key: Vector3 = clip.track_get_key_value(th, k)
		sk.set_bone_pose_position(hips, key * scale)
		var m := (_fk(sk, feet[0]).origin + _fk(sk, feet[1]).origin) * 0.5
		if m0 == Vector3.INF:
			m0 = m
		var d := Vector3(m.x - m0.x, 0.0, m.z - m0.z)
		most = maxf(most, d.length())
		fixed.append(key - d / maxf(scale, 0.0001))
	for k in fixed.size():
		clip.track_set_key_value(th, k, fixed[k])
	sk.reset_bone_poses()
	return most


## Bone `b`'s pose in skeleton space, from the local poses as set (the skeleton's own cache doesn't refresh in a tool).
func _fk(sk: Skeleton3D, b: int) -> Transform3D:
	var t := sk.get_bone_pose(b)
	var p := sk.get_bone_parent(b)
	while p >= 0:
		t = sk.get_bone_pose(p) * t
		p = sk.get_bone_parent(p)
	return t
