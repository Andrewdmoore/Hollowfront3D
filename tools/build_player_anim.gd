extends SceneTree
## Builds the player's AnimationTree and saves it as a resource.
## Run: godot --headless --path . -s res://tools/build_player_anim.gd
##
## Root: BlendTree  loco (state machine) -> channel (Blend2) -> shoot -> melee -> cast (OneShots), all upper body
## only -> emote (Blend2, full body) -> output.
##  - channel holds the spell-casting loop (CHANNEL_CLIPS) over the locomotion while a cast_hand spell's cast bar runs
##    (parameters/channel/blend_amount, eased by the player).
##  - shoot plays shoot_pick = Blend2(Gun_Shoot standing, Run_Shoot moving), fired by the player on every gun shot
##    (parameters/shoot/request; Operator shots, the Corpsman's injector darts); its filter keeps the legs on the
##    locomotion.
##  - reload plays a rifle's reload (the player sets reload_clip to Rifle_Reload when it holds a two-handed weapon and the
##    library has the clip; Interact until then), same upper-body filter: fired as combat ends.
##  - with a two-handed weapon the player swaps loco/Idle/armed, stand_shot and run_shot to Rifle_Idle, Rifle_Shoot and
##    Rifle_Run_Shoot (tools/build_rifle_clips.gd), pistols and injectors keep Idle_Gun / Gun_Shoot / Run_Shoot.
##  - melee plays Sword_Slash (Soldier baton swings and strikes), cast plays the spell release (CAST_CLIPS: the
##    Corpsman's spells as they leave the hand); same upper-body filter. The class / ability picks which
##    (data/classes.json attack_animation, an ability's animation / effect_source).
##  - Casting clips: the first of CHANNEL_CLIPS / CAST_CLIPS in the shared library. Cast_Channel / Cast_Release are
##    Mixamo clips baked in by tools/import_mixamo_clips.gd (assets/packs/mixamo/); until they're there, Interact
##    stands in for both.
##  - emote plays an emote's clip over everything (/wave, /point, a Mixamo dance from the "social" library): the player
##    sets emote_clip's animation, restarts it (emote_seek) and eases parameters/emote/blend_amount in and out.
##  - Idle's combat stance clip (loco/Idle/armed) is swapped at runtime to the class's idle_combat (Idle_Gun,
##    Idle_Sword).
## loco states: Idle, Walk, Run, Jump, Fall, Land, Dead.
##  - Idle blends to Idle_Gun while in combat (parameters/loco/Idle/combat/blend_amount).
##  - Dead plays Death (held on the last frame) while player.anim_dead, back to Idle on respawn.
##  - Walk / Run playback rate follows ground speed (TimeScale nodes, driven by the player script).
##  - Walk <-> Run cross-fade on speed (player.anim_run_blend): running by default, Shift (walk) eases down to the Walk.
##  - Idle / Walk / Run come from the shared humanoid library (res://assets/animations/humanoid_base.res, the
##    AnimationTree's default library), so the tree works with any humanoid-retargeted model.
##  - Jump / Fall / Land play clips from the "air" animation library. Until real Mixamo clips are retargeted,
##    the player script fills that library with Idle-based placeholders (see test_player_3d.gd).
## Transitions use advance expressions evaluated on the player (advance_expression_base_node).

const LIBRARY := "res://assets/animations/humanoid_base.res"
const OUT := "res://scenes/test/player_anim_tree.tres"
## Spell clips, best first (the first one the library has is used).
const CHANNEL_CLIPS := ["Cast_Channel", "Interact"]
const CAST_CLIPS := ["Cast_Release", "Interact"]


func _initialize() -> void:
	var lib := load(LIBRARY) as AnimationLibrary
	for clip in ["Idle", "Idle_Gun", "Idle_Sword", "Walk", "Run", "Gun_Shoot", "Run_Shoot", "Sword_Slash", "Interact", "Death"]:
		assert(lib.has_animation(clip), "missing %s in %s" % [clip, LIBRARY])
	var sm := AnimationNodeStateMachine.new()

	var idle := AnimationNodeBlendTree.new()
	idle.add_node(&"calm", _clip("Idle"), Vector2(0, 0))
	idle.add_node(&"armed", _clip("Idle_Gun"), Vector2(0, 150))
	idle.add_node(&"combat", AnimationNodeBlend2.new(), Vector2(250, 50))
	idle.connect_node(&"combat", 0, &"calm")
	idle.connect_node(&"combat", 1, &"armed")
	idle.connect_node(&"output", 0, &"combat")
	sm.add_node(&"Idle", idle, Vector2(300, 100))
	var dead := _clip("Death")
	dead.use_custom_timeline = true
	dead.timeline_length = lib.get_animation("Death").length
	dead.loop_mode = Animation.LOOP_NONE
	sm.add_node(&"Dead", dead, Vector2(550, 600))
	sm.add_node(&"Walk", _scaled(_clip("Walk")), Vector2(550, 0))
	sm.add_node(&"Run", _scaled(_clip("Run")), Vector2(800, 100))
	sm.add_node(&"Jump", _air("air/Jump"), Vector2(300, 350))
	sm.add_node(&"Fall", _air("air/Falling_Idle"), Vector2(550, 400))
	sm.add_node(&"Land", _air("air/Falling_To_Landing"), Vector2(800, 350))

	_link(sm, &"Start", &"Idle", "", 0.0)
	# ground locomotion
	_link(sm, &"Idle", &"Walk", "anim_grounded and anim_ground_speed > 0.15", 0.2)
	_link(sm, &"Walk", &"Idle", "anim_ground_speed < 0.1", 0.25)
	_link(sm, &"Walk", &"Run", "anim_run_blend > 0.5", 0.3)
	_link(sm, &"Run", &"Walk", "anim_run_blend < 0.4 and anim_ground_speed >= 0.1", 0.3)
	_link(sm, &"Run", &"Idle", "anim_ground_speed < 0.1", 0.3)
	# leaving the ground
	for g in [&"Idle", &"Walk", &"Run"]:
		_link(sm, g, &"Jump", "not anim_grounded and anim_vertical_speed > 0.5", 0.1)
		_link(sm, g, &"Fall", "not anim_grounded and anim_air_time > 0.2 and anim_vertical_speed <= 0.5", 0.25)
	_link(sm, &"Jump", &"Fall", "anim_vertical_speed < 0.0", 0.25)
	# back to the ground: landing on the move blends straight into locomotion (a state can't be left
	# while it is still fading in, so a short Land would otherwise force a stop); landing in place plays Land.
	for air in [&"Jump", &"Fall"]:
		_link(sm, air, &"Land", "anim_grounded and anim_ground_speed <= 0.6", 0.1)
		_link(sm, air, &"Walk", "anim_grounded and anim_ground_speed > 0.6 and anim_run_blend <= 0.5", 0.15)
		_link(sm, air, &"Run", "anim_grounded and anim_run_blend > 0.5", 0.15)
	_link(sm, &"Land", &"Walk", "anim_ground_speed > 0.6 and anim_run_blend <= 0.5", 0.2)
	_link(sm, &"Land", &"Run", "anim_run_blend > 0.5", 0.2)
	var t := _link(sm, &"Land", &"Idle", "", 0.2)
	t.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_AT_END
	# death from anywhere, back to Idle on respawn
	for st in [&"Idle", &"Walk", &"Run", &"Jump", &"Fall", &"Land"]:
		_link(sm, st, &"Dead", "anim_dead", 0.15)
	_link(sm, &"Dead", &"Idle", "not anim_dead", 0.2)

	var root := AnimationNodeBlendTree.new()
	root.add_node(&"loco", sm, Vector2(0, 0))
	root.add_node(&"stand_shot", _clip("Gun_Shoot"), Vector2(0, 200))
	root.add_node(&"run_shot", _clip("Run_Shoot"), Vector2(0, 320))
	root.add_node(&"shoot_pick", AnimationNodeBlend2.new(), Vector2(250, 250))
	root.connect_node(&"shoot_pick", 0, &"stand_shot")
	root.connect_node(&"shoot_pick", 1, &"run_shot")
	var shoot := AnimationNodeOneShot.new()
	shoot.fadein_time = 0.08
	shoot.fadeout_time = 0.25
	shoot.filter_enabled = true
	var profile := SkeletonProfileHumanoid.new()
	var upper := 0
	for i in profile.bone_size:
		var b := profile.get_bone_name(i)
		if b in [&"Root", &"Hips"] or String(b).contains("Leg") or String(b).contains("Foot") or String(b).contains("Toes"):
			continue
		shoot.set_filter_path(NodePath("%GeneralSkeleton:" + b), true)
		upper += 1
	var channel_clip := _first(lib, CHANNEL_CLIPS)
	var cast_clip := _first(lib, CAST_CLIPS)
	var channel := AnimationNodeBlend2.new()
	channel.filter_enabled = true
	for i in profile.bone_size:
		var b := profile.get_bone_name(i)
		if shoot.is_path_filtered(NodePath("%GeneralSkeleton:" + b)):
			channel.set_filter_path(NodePath("%GeneralSkeleton:" + b), true)
	var loop := _clip(channel_clip)
	loop.use_custom_timeline = true
	loop.timeline_length = lib.get_animation(channel_clip).length
	loop.loop_mode = Animation.LOOP_LINEAR
	root.add_node(&"channel_clip", loop, Vector2(250, -150))
	root.add_node(&"channel", channel, Vector2(300, 0))
	root.connect_node(&"channel", 0, &"loco")
	root.connect_node(&"channel", 1, &"channel_clip")
	root.add_node(&"shoot", shoot, Vector2(500, 100))
	root.connect_node(&"shoot", 0, &"channel")
	root.connect_node(&"shoot", 1, &"shoot_pick")
	var prev := &"shoot"
	var x := 750
	for spec in [[&"melee", "Sword_Slash"], [&"cast", cast_clip], [&"reload", "Interact"]]:
		var os := shoot.duplicate() as AnimationNodeOneShot
		os.fadein_time = 0.06
		os.fadeout_time = 0.2
		root.add_node(spec[0], os, Vector2(x, 100))
		root.add_node(StringName(String(spec[0]) + "_clip"), _clip(spec[1]), Vector2(x - 120, 300))
		root.connect_node(spec[0], 0, prev)
		root.connect_node(spec[0], 1, StringName(String(spec[0]) + "_clip"))
		prev = spec[0]
		x += 250
	# emotes: a clip set at runtime over the whole body, restarted by emote_seek
	root.add_node(&"emote_clip", _clip("Wave"), Vector2(x - 120, 300))
	root.add_node(&"emote_seek", AnimationNodeTimeSeek.new(), Vector2(x, 300))
	root.connect_node(&"emote_seek", 0, &"emote_clip")
	root.add_node(&"emote", AnimationNodeBlend2.new(), Vector2(x, 100))
	root.connect_node(&"emote", 0, prev)
	root.connect_node(&"emote", 1, &"emote_seek")
	root.connect_node(&"output", 0, &"emote")

	var err := ResourceSaver.save(root, OUT)
	print("[anim] saved %s err=%d states=%s, shoot filter: %d upper-body bones, channel %s, cast %s" % [OUT, err,
		["Idle", "Walk", "Run", "Jump", "Fall", "Land", "Dead"], upper, channel_clip, cast_clip])
	quit()


## The first of `names` the library has.
func _first(lib: AnimationLibrary, names: Array) -> String:
	for n in names:
		if lib.has_animation(n):
			return n
	return names[-1]


## Clip node; looping comes from the library clip itself.
func _clip(anim_name: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim_name
	return n


## Air clips come from a library filled at runtime, so their length isn't known here: keep the clip's own timeline.
func _air(anim_name: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim_name
	n.use_custom_timeline = false
	return n


## clip -> TimeScale("speed") -> output
func _scaled(clip: AnimationNodeAnimation) -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	bt.add_node(&"clip", clip, Vector2(0, 0))
	bt.add_node(&"speed", AnimationNodeTimeScale.new(), Vector2(250, 0))
	bt.connect_node(&"speed", 0, &"clip")
	bt.connect_node(&"output", 0, &"speed")
	return bt


func _link(sm: AnimationNodeStateMachine, a: StringName, b: StringName, expr: String, xfade: float) -> AnimationNodeStateMachineTransition:
	var t := AnimationNodeStateMachineTransition.new()
	t.xfade_time = xfade
	t.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	t.advance_expression = expr
	sm.add_transition(a, b, t)
	return t
