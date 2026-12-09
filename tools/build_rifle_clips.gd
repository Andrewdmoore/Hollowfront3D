extends SceneTree
## The two-handed rifle clips, baked into the v6/v7 library (res://assets/animations/humanoid_base_v6.res):
##   Rifle_Idle       the combat stance with a rifle: low ready across the body, both hands on it (Idle_Gun's legs and
##                    breathing)
##   Rifle_Aim        shouldered, the barrel level ahead
##   Rifle_Shoot      one shot from the shoulder: the kick (the chest rocks back, the muzzle climbs) and the recovery
##   Rifle_Run_Shoot  shouldered over the Run (the player's shoot one-shot keeps the legs on the locomotion)
##   Rifle_Reload     from low ready: the left hand to the magazine, down to the pouch at the left hip, a fresh one
##                    up and in, the hand back on the fore grip; the head follows it
## Run: godot --headless --path . -s res://tools/build_rifle_clips.gd   (after tools/build_v6_anim.gd, which rebuilds
## the library from the shared one and drops these)
##
## How: no rifle clips come with the packs we have (the Quaternius gun clips are one-handed; Mixamo needs a login),
## so each is made on the v7 Frame A body from a clip that is (Idle_Gun, Run): every frame of it is posed, the arms
## are put on a rifle with the NPC guards' two-hand IK (HoldPoseModifier: the right hand on the grip with the gear
## catalog's weapon grip, the left on the fore grip, the elbows towards poles), and every bone's local rotation is
## keyed at 30 fps. The Hips position track is the source clip's own (it is stored normalised by the skeleton's motion
## scale). In the game the right hand holds the rifle (GearCatalog.attach) and RifleGrip puts the left hand on the
## held rifle's own foregrip each frame, so the clips fit Frame B and every rifle as well.
## A Mixamo rifle clip dropped into assets/packs/mixamo/ (tools/import_mixamo_clips.gd) can replace any of these by
## name: this tool only writes the five names above.

const TestEnv := preload("res://tools/test_env.gd")
const LIB := "res://assets/animations/humanoid_base_v6.res"
const FPS := 30.0
const RIFLE := "scrap_pipe_rifle"
## Reload timeline (seconds): where the left wrist is headed, from each time on.
const RELOAD_LEN := 2.2

var _lib: AnimationLibrary
var _model: Node3D
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _hp: HoldPoseModifier
var _prop: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "build_rifle_clips", ""):
		return
	CharacterParts.use_version("v7")
	_lib = load(LIB)
	_model = CharacterBuilder.build(CharacterAppearance.default_for("masculine"))
	root.add_child(_model)
	_sk = _model.get_node("%GeneralSkeleton")
	_ap = AnimationPlayer.new()
	_model.add_child(_ap)
	_ap.root_node = _ap.get_path_to(_model)
	_ap.add_animation_library(&"", _lib)
	_prop = GearCatalog.instantiate(RIFLE, "standard_issue")
	var fore := Node3D.new()
	fore.name = "Socket_Fore"
	fore.position = GearCatalog.foregrip(RIFLE)
	_prop.add_child(fore)
	_sk.add_child(_prop)
	_hp = HoldPoseModifier.new()              # (not under the skeleton: its posing is called here, frame by frame)
	_hp.grip_rule = "weapon"
	_hp.aim_raise = 0.07                      # (the stock in the shoulder, not at the breastbone)
	_hp.set_prop(_prop)
	await process_frame
	_bake("Rifle_Idle", "Idle_Gun", -1.0, true, func(f: Dictionary, _t: float) -> void: _hold(f, "rifle_ready"))
	_bake("Rifle_Aim", "Idle_Gun", -1.0, true, func(f: Dictionary, _t: float) -> void: _hold(f, "rifle_aim"))
	_bake("Rifle_Shoot", "Idle_Gun", 0.4, false, _shoot)
	_bake("Rifle_Run_Shoot", "Run", -1.0, true, func(f: Dictionary, _t: float) -> void: _hold(f, "rifle_aim"))
	_bake("Rifle_Reload", "Idle_Gun", RELOAD_LEN, false, _reload)
	var err := ResourceSaver.save(_lib, LIB)
	print("[rifle] saved %s (%s)" % [LIB, error_string(err)])
	quit(0 if err == OK else 1)


## Keys clip `name` from `src` (its own length, or `length` s) posed by `pose`(frame, time) on every frame.
func _bake(name: String, src: String, length: float, loop: bool, pose: Callable) -> void:
	var a := _lib.get_animation(src)
	var len := a.length if length < 0.0 else length
	var out := Animation.new()
	out.length = len
	out.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var rot := {}                              # bone index -> track
	var hips_pos := -1
	for i in a.get_track_count():
		var path := a.track_get_path(i)
		var bone := _sk.find_bone(String(path.get_subname(0)))
		if bone < 0:
			continue
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D and not rot.has(bone):
			var t := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(t, path)
			rot[bone] = t
		elif a.track_get_type(i) == Animation.TYPE_POSITION_3D and String(path.get_subname(0)) == "Hips":
			hips_pos = out.add_track(Animation.TYPE_POSITION_3D)
			out.track_set_path(hips_pos, path)
			var n := int(round(len * FPS))
			for k in n + 1:
				var tt := minf(k / FPS, len)
				out.position_track_insert_key(hips_pos, tt, a.position_track_interpolate(i, fmod(tt, a.length) if loop else minf(tt, a.length)))
	_ap.play(StringName(src))
	var frames := int(round(len * FPS))
	for k in frames + 1:
		var t := minf(k / FPS, len)
		_ap.seek(fmod(t, a.length) if loop or len > a.length else t, true)
		if loop and k == frames:
			_ap.seek(0.0, true)                    # (the last key is the first: a seamless loop)
		var f := _hp._frame(_sk)
		pose.call(f, t)
		for bone: int in rot:
			out.rotation_track_insert_key(rot[bone], t, _sk.get_bone_pose_rotation(bone))
	if _lib.has_animation(name):
		_lib.remove_animation(name)
	_lib.add_animation(name, out)
	print("[rifle] %s: %.2f s from %s, %d frames" % [name, len, src, frames + 1])


func _hold(f: Dictionary, which: String, rise := 0.0) -> void:
	var chest: Vector3 = f.chest
	_hp.aim_at = _sk.global_transform * (chest + (f.fwd as Vector3) * 10.0 + (f.up as Vector3) * rise)
	_hp._apply_hold(_sk, f, which, 1.0)
	if which == "rifle_aim":
		# the cheek down onto the stock: the head dips and leans towards the right shoulder
		_hp._turn(_sk, "Head", f.left, deg_to_rad(9.0))
		_hp._turn(_sk, "Head", f.fwd, deg_to_rad(7.0))


## The kick: the chest rocks back 5 degrees and the muzzle climbs 4, both gone by 0.3 s.
func _shoot(f: Dictionary, t: float) -> void:
	var k := (1.0 - exp(-t / 0.025)) * exp(-t / 0.09)
	_hp._turn(_sk, "UpperChest", f.left, -deg_to_rad(5.0) * k)
	_hold(_hp._frame(_sk), "rifle_aim", 10.0 * tan(deg_to_rad(4.0) * k))


func _reload(f: Dictionary, t: float) -> void:
	_hold(f, "rifle_ready")
	f = _hp._frame(_sk)
	var left: Vector3 = f.left
	var up: Vector3 = f.up
	var fwd: Vector3 = f.fwd
	var barrel := -_prop.transform.basis.z.normalized()
	var fore := _hp.socket_skel(_sk, "Socket_Fore")
	var mag := _prop.transform * Vector3(0.0, -0.08, -0.07)
	var pouch: Vector3 = (f.hips as Vector3) + left * 0.17 + fwd * 0.1 - up * 0.04
	var fingers_fore := (barrel * 0.5 - left * 0.8 - up * 0.2).normalized()
	var fingers_mag := (barrel * 0.2 - left * 0.3 + up * 0.9).normalized()
	var fingers_pouch := (-up * 0.9 + fwd * 0.3).normalized()
	# [time, point, fingers]; eased between
	var keys := [[0.0, fore, fingers_fore], [0.15, fore, fingers_fore], [0.45, mag, fingers_mag], [0.8, pouch, fingers_pouch],
		[1.1, pouch + up * 0.02, fingers_pouch], [1.45, mag - up * 0.06, fingers_mag], [1.65, mag, fingers_mag],
		[2.0, fore, fingers_fore], [RELOAD_LEN, fore, fingers_fore]]
	var i := 0
	while i < keys.size() - 2 and t >= float(keys[i + 1][0]):
		i += 1
	var u := smoothstep(0.0, 1.0, clampf((t - float(keys[i][0])) / maxf(float(keys[i + 1][0]) - float(keys[i][0]), 1e-3), 0.0, 1.0))
	var p: Vector3 = (keys[i][1] as Vector3).lerp(keys[i + 1][1], u)
	var fd: Vector3 = (keys[i][2] as Vector3).slerp(keys[i + 1][2], u).normalized()
	_hp._ik(_sk, "Left", p - fd * 0.075, left * 0.6 - up - fwd * 0.2, 1.0)
	_hp._aim_hand(_sk, "LeftHand", fd, 1.0)
	# the head follows the hand down to the pouch and back (up to 22 degrees)
	var look := smoothstep(0.15, 0.6, t) * (1.0 - smoothstep(1.7, 2.1, t))
	_hp._turn(_sk, "Head", left, deg_to_rad(22.0) * look)
