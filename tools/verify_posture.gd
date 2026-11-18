extends SceneTree
## The standing stance and the arms in motion (headless): godot --headless --path . -s res://tools/verify_posture.gd
## Runs in the test sandbox (tools/test_env.gd). Holds what docs/POSTURE.md set up, measured as the game shows it: a
## CharacterBuilder model of each body frame (proportions, RelaxedHands, Posture at full strength), the shared library's
## clip playing, the pose read after the modifiers (tools/posture_probe.gd's measurements, the same columns):
##   stance   Idle and Idle_Neutral (the player's calm stand, and every NPC's): the upper arm within 5 deg of vertical
##            and of the torso's side line, the elbow beside the ribs, the hands beside the thighs with a gap at the
##            waist, a slight elbow bend; chest up, shoulders back and level, neck vertical, head level over them; feet
##            about shoulder-width, toes forward, knees straight but not locked, weight even, feet on the ground and still
##   walk     the arms swing beside the body (no hand near the midline), the head up
##   run      the same, and the head not hung (the neck / head pitch the source clip has, no more)
##   npc      Barkeep Hollis Crane as the roster builds him, in his roster idle: the same stance
##   clips    Idle / Idle_Neutral are stance clips (tools/build_stance.gd) with their sources kept beside them
## A band failing means the pose drifted: see docs/POSTURE.md ("When it drifts") before widening anything.
## The bodies in use (CharacterParts.version()) are measured with their own clip library
## (CharacterCatalog.animation_library()); the Synty bodies' (v6, v7) stance has its own bands where it is built differently (V6_*).

const Probe := preload("res://tools/posture_probe.gd")
const TestEnv := preload("res://tools/test_env.gd")

const LIBRARY := "res://assets/animations/humanoid_base.res"
const BODIES := ["masculine", "feminine"]
const SAMPLES := 8
const STANCE_CLIPS := {"Idle": "Idle_Mixamo", "Idle_Neutral": "Idle_Neutral_Pack"}

## column -> [least, most] (degrees / cm: the probe's columns, plus the ones _extra() adds)
const STAND_ARMS := {
	"uaF": [-5.0, 5.0],            # upper arm from vertical, side view
	"uaTorso": [-5.0, 5.0],        # ... and from the torso's own line
	"uaOut": [8.0, 18.0],          # a little away from the body, front view
	"elbow": [5.0, 20.0],          # a slight bend
	"faF": [2.0, 13.0],            # the forearm a touch forward of vertical
	"elbZ": [-4.0, 2.0],           # the elbow beside the ribs: not ahead of the shoulder joint (cm)
	"handZ": [-3.0, 5.0],          # the wrist beside the thigh (cm ahead of the shoulder joint)
	"handGap": [6.0, 14.0],        # the wrist outside the hip joint (cm): the gap at the waist
	"handX": [14.0, 30.0],         # ... and nowhere near the midline (cm)
	"handsEven": [0.0, 3.0],       # one hand ahead of the other (cm)
}
const STAND_SPINE := {
	"torso": [-8.0, 1.0],          # hips -> neck: upright, never leaning forward
	"chest": [-6.0, 0.0],          # the chest up
	"neck": [-4.0, 2.0],           # vertical
	"head": [-3.0, 3.0],           # chin level
	"jut": [-1.0, 1.0],            # the head over the shoulders (cm)
	"clavF": [-8.0, 0.0],          # shoulders back a little, never rolled forward
	"clavUp": [-8.0, 0.0],         # relaxed, never shrugged
	"level": [0.0, 0.5],           # one shoulder joint above the other (cm)
}
const STAND_LEGS := {
	"thighF": [0.0, 7.0],
	"knee": [2.0, 10.0],           # straight but not locked
	"toe": [0.0, 10.0],            # toes forward
	"stride": [1.0, 1.6],          # ankles apart / shoulder joints apart: about shoulder-width
	"hipsZ": [-1.5, 3.0],          # the hips over the feet (cm)
	"hipsX": [0.0, 1.5],           # ... and between them (cm)
	"footY": [-0.5, 0.5],          # the feet on the ground (cm)
	"slide": [0.0, 1.5],           # ... and staying put (cm)
}
const WALK := {
	"handX": [8.0, 30.0],          # the nearer hand, at its nearest, from the midline (cm): beside the body
	"uaOut": [8.0, 25.0],
	"uaF": [-10.0, 10.0],          # the swing centred on the body's side
	"chest": [-10.0, 2.0],
	"neck": [-4.0, 8.0],
	"head": [-8.0, 6.0],
	"clavF": [-10.0, 2.0],
}
const RUN := {
	"handX": [4.5, 30.0],          # the leading fist clear of the sternum (it crossed it: 1.4 / -0.7 cm)
	"neck": [5.0, 22.0],           # the runner's lean, not the hung head (46 deg before the fix)
	"head": [-6.0, 10.0],          # (36 deg before the fix)
	"chest": [10.0, 28.0],
	"clavF": [-8.0, 4.0],
}

## The v6 (Synty) bodies stand in their own stance (tools/build_v6_anim.gd STANCE), on a rig built differently: where a
## band above is about v4's build, v6 has its own. Everything not listed here is held to the same band as v4.
const V6_STANCE_CLIPS := {"Idle": "Idle_Mixamo", "Idle_Neutral": "Idle_Mixamo"}
## (The Synty arms are long: hung near straight -- 9 deg of bend -- they put the wrists at mid-thigh and the figure
## reads lanky. The stance bends the elbows ~22 deg so the wrists sit at the upper thigh, as the pack's characters
## stand; tools/hands_probe.gd measures it against the pack's own skeleton.)
const V6_STAND_ARMS := {
	"uaOut": [3.0, 14.0],          # the shoulders are wide: the arms hang beside the body with less of an angle out
	"elbow": [15.0, 30.0],         # a natural bend (not the near-straight arm)
	"faF": [12.0, 30.0],           # ... the forearm forward of the upper arm by it
	"handZ": [4.0, 14.0],          # the long forearm's bend carries the wrist ahead of the shoulder joint
	"handGap": [9.0, 24.0],        # shoulder joints 19 cm from the midline, hip joints 10: an arm straight down is 9 out
}
## (The collar bones are held to v4's band: never rolled forward, never shrugged. The Mixamo stand rolled them 17 deg
## forward and 12 deg down from the Synty rest -- the shoulders 3 cm low and rounded -- until build_v6_anim.gd put
## them back on the chest as modelled.)
const V6_STAND_SPINE := {
	"chest": [-6.0, 1.0],          # upright as modelled (0 +- the breathing)
	"level": [0.0, 1.0],
}
const V6_STAND_LEGS := {
	"stride": [0.5, 1.0],          # the feet under the hip joints: 26 cm apart under shoulders 40 cm apart
}

var _ok := true
var _v6 := CharacterParts.synty_rig()          # (v6 and v7: the same Synty skeleton and clip library)


func _initialize() -> void:
	if not TestEnv.start(self, "verify_posture", ""):
		return
	_run()


func _run() -> void:
	await process_frame
	# (the library that goes with the bodies in use: the v6 bodies have their own, tools/build_v6_anim.gd)
	var lib := CharacterCatalog.animation_library()
	print("[posture] bodies %s, %d clips" % [CharacterParts.version(), lib.get_animation_list().size()])

	print("[posture] ---- clips")
	var stance_clips: Dictionary = V6_STANCE_CLIPS if _v6 else STANCE_CLIPS
	var arms := _bands(STAND_ARMS, V6_STAND_ARMS)
	var spine := _bands(STAND_SPINE, V6_STAND_SPINE)
	var legs := _bands(STAND_LEGS, V6_STAND_LEGS)
	for clip: String in stance_clips:
		var a := lib.get_animation(clip) if lib.has_animation(clip) else null
		_check(a != null and String(a.get_meta(&"stance_of", "")) == String(stance_clips[clip]) and lib.has_animation(stance_clips[clip])
				and a.loop_mode == Animation.LOOP_LINEAR,
			"%s is a stance clip (%s) of %s, which is kept beside it" % [clip,
				"tools/build_v6_anim.gd" if _v6 else "tools/build_stance.gd", stance_clips[clip]])
	_check(lib.has_animation("Run") and lib.has_animation("Run_Mixamo") and lib.has_animation("Walk"), "Walk, Run and Run_Mixamo are in the library")

	for body: String in BODIES:
		var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
		for clip: String in stance_clips:
			print("[posture] ---- stance: %s, %s" % [clip, body])
			var got := await _measure(m, clip, lib)
			_band(got, arms, "arms")
			_band(got, spine, "spine, shoulders and head")
			_band(got, legs, "legs")
		print("[posture] ---- walk and run: %s" % body)
		_band(await _measure(m, "Walk", lib), WALK, "Walk")
		_band(await _measure(m, "Run", lib), RUN, "Run")
		m.queue_free()
		await process_frame

	print("[posture] ---- npc: Barkeep Hollis Crane")
	var hollis := CharacterCatalog.instantiate_for("NPC_Bartender")
	var idle := String(CharacterCatalog.get_value("NPC_Bartender", "idle_animation", "Idle"))
	_check(stance_clips.has(idle), "his roster idle (%s) is a stance clip" % idle)
	var seen := await _measure(hollis, idle, lib)
	_band(seen, arms, "arms")
	_band(seen, spine, "spine, shoulders and head")
	_band(seen, legs, "legs")
	hollis.queue_free()
	var idles := {}
	for id: String in CharacterCatalog.config().get_sections():
		if id.begins_with("NPC_"):
			var clip := String(CharacterCatalog.get_value(id, "idle_animation", "Idle"))
			idles[clip] = int(idles.get(clip, 0)) + 1
	var calm := 0
	for clip: String in idles:
		if stance_clips.has(clip):
			calm += int(idles[clip])
	_check(calm > 0 and idles.keys().all(func(c: String) -> bool: return lib.has_animation(c)),
		"the roster's idles are all in the library, %d NPCs on a stance clip (%s)" % [calm, idles])

	print("[posture] %s" % ("ALL OK" if _ok else "FAILED"))
	quit(0 if _ok else 1)


## `model` in the tree with `clip` playing and Posture at full strength: the probe's columns (means over the clip),
## read after the modifiers, plus _extra()'s.
func _measure(model: Node3D, clip: String, lib: AnimationLibrary) -> Dictionary:
	if model.get_parent() == null:
		root.add_child(model)
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var rest := _bones(sk, true)
	var ap := model.get_node_or_null("PostureProbe") as AnimationPlayer
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "PostureProbe"
		model.add_child(ap)
		ap.root_node = ap.get_path_to(model)
		ap.add_animation_library(&"", lib)
	var posture := PostureModifier.of(model)
	if posture:
		posture.influence = 1.0
		posture.target = 1.0
	var seen := {}
	var read := func() -> void: seen["pose"] = _bones(sk, false)
	sk.skeleton_updated.connect(read)
	ap.play(StringName(clip))
	ap.pause()
	var rows := []
	var extra := {}
	for k in SAMPLES:
		ap.seek(lib.get_animation(clip).length * k / SAMPLES, true)
		seen.erase("pose")
		for i in 3:
			await process_frame
		if seen.has("pose"):
			rows.append(Probe.metrics(seen["pose"], rest))
			var e := _extra(seen["pose"])
			for c: String in e:
				extra[c] = float(extra.get(c, 0.0)) + float(e[c])
	sk.skeleton_updated.disconnect(read)
	if rows.is_empty():
		return {}
	var out: Dictionary = Probe.mean(rows)
	for c: String in extra:
		out[c] = float(extra[c]) / rows.size()
	return out


## What the probe's columns leave out (they average left and right): the two sides against each other.
static func _extra(g: Dictionary) -> Dictionary:
	var o := func(n: String) -> Vector3: return (g[n] as Transform3D).origin
	var l_sh: Vector3 = o.call("LeftUpperArm")
	var r_sh: Vector3 = o.call("RightUpperArm")
	var l_an: Vector3 = o.call("LeftFoot")
	var r_an: Vector3 = o.call("RightFoot")
	var l_ha: Vector3 = o.call("LeftHand")
	var r_ha: Vector3 = o.call("RightHand")
	var hips: Vector3 = o.call("Hips")
	return {
		"level": absf(l_sh.y - r_sh.y) * 100.0,
		"stride": (l_an.x - r_an.x) / maxf(l_sh.x - r_sh.x, 0.01),
		"hipsX": absf(hips.x - (l_an.x + r_an.x) * 0.5) * 100.0,
		"handsEven": absf(l_ha.z - r_ha.z) * 100.0,
	}


## The probe's bones in skeleton space: bone name -> Transform3D (the rest, or the pose as it stands).
static func _bones(sk: Skeleton3D, rest: bool) -> Dictionary:
	var out := {}
	for n: String in Probe.BONES:
		var b := sk.find_bone(n)
		if b >= 0:
			out[n] = sk.get_bone_global_rest(b) if rest else sk.get_bone_global_pose(b)
	return out


## v4's bands, with v6's own where the bodies in use are v6.
func _bands(v4: Dictionary, v6: Dictionary) -> Dictionary:
	var out := v4.duplicate()
	if _v6:
		out.merge(v6, true)
	return out


## One check: every column of `bands` inside its band.
func _band(got: Dictionary, bands: Dictionary, what: String) -> void:
	if got.is_empty():
		_check(false, "%s: no pose read" % what)
		return
	var said := PackedStringArray()
	var out := PackedStringArray()
	for c: String in bands:
		var v := float(got[c])
		var lo := float(bands[c][0])
		var hi := float(bands[c][1])
		said.append("%s %.1f" % [c, v])
		if v < lo or v > hi:
			out.append("%s %.1f outside %.1f..%.1f" % [c, v, lo, hi])
	_check(out.is_empty(), "%s: %s%s" % [what, ", ".join(said), "" if out.is_empty() else "  <-- " + "; ".join(out)])


func _check(cond: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
