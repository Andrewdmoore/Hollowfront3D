extends CharacterBody3D
## Third-person controller for walking test scenes (AnimationTree locomotion on a swappable humanoid model).
## WASD (move_* actions) runs, Shift (walk, held) walks (WoW-style: running is the default), Space jump, wheel zoom.
## Mouse (WoW-style): the cursor is free. Hold the right button to turn the camera and the character with it, hold the
## left button to orbit the camera alone (the character keeps its heading); the cursor hides while a button is held
## and comes back where it was. Both buttons held = run forward. A click (press + release without dragging) acts on
## what's under the cursor (Targeting.pick_any): left-click selects an enemy or NPC (empty ground clears the target);
## right-click on an enemy selects it + starts auto-attack, on an NPC / terminal talks to it, on a lootable corpse
## opens the loot window. Tab cycles targets, 1-9 use ability-bar slots, Esc clears the target.
## Stats come from the class in data/classes.json (the save's own class if it was switched in play -- dev F9 cycles
## Operator / Soldier / Corpsman -- else [player] class in data/npc_roster.cfg) plus equipped gear
## (QuestLog.gear; the class's starter weapon is equipped when the weapon slot is empty); the class resource
## (Focus / Rage / Energy) is a ResourcePool; the AbilitySystem child ("Abilities") holds the bar, casts, cooldowns,
## buffs, DoTs and auto-attack. Taking damage or moving interrupts a cast; an absorb shield (AbsorbShield) soaks
## damage first. The class also picks the held item (the weapon's gear model, else the class's held_item: the pistol
## prop, the Scrap Baton), the combat stance
## clip, the attack animation (shoot / melee), the projectile (tracer / dart), the cast emitter (the Corpsman's
## left-wrist nanite bracer: cast_hand spells hold a channel pose through the cast bar, then leave from it as bolts and
## nanite streams; it glows brighter while casting) and the run speed (2D move_speed relative to the Operator's). Dying leaves your body
## where it fell: release, run back as a ghost or take a resurrection (GhostRun).
## The camera orbits on its own (WoW-style); the model turns to face the direction of travel.
## Emotes (play_emote, from the chat's /wave /sit /dance /cheer /point): clips from the shared library through the
## AnimationTree's emote layer (Wave, Idle_Gun_Pointing, a "social" library Mixamo dance when one is baked), the cantina
## patrons' SitPoseModifier on the ground for /sit, EmotePoseModifier for /cheer (and /dance without dance clips).
## Moving, jumping, a cast or dying cancels one.
## Sitting (Sittable seats: chairs, stools, benches, booths, crates): F or a right-click on a seat walks there (any
## movement key cancels the walk) and sits, snapped onto the seat with the chair pose; /sit takes a free seat within
## SIT_REACH, else sits on the floor. Moving or jumping stands up (in front of the seat). One sitter per seat.
## Posture (PostureModifier, on every character model): full in Idle / Walk / Run, eased down in combat and while
## sitting or emoting so attacks and poses read. While the chat box's input is open (ChatBox.typing) the keys type
## instead of moving.
## Gathering (Gatherable): right-click or F on a quest object a quest needs walks there, kneels to it (placeholder
## clip Interact) with its cast bar (AbilitySystem.start_action; moving or damage interrupts), then it's gathered; the
## cursor turns into the gather hand over one (GATHER_CURSOR).
## Fishing (FishingSpot, Angling): F at Pip's pool or a right-click on its water casts; the equipped rod replaces the
## held weapon while fishing (hold_rod / release_rod, rod_tip: the line leaves its Socket_Tip) and the body plays
## placeholder clips through the emote layer (fishing_pose: Sword_Slash for the cast, Idle_Sword held while waiting /
## reeling, Interact to set the hook). In the catch minigame Space reels instead of jumping and the body stands still.
## The character model is the single child Visual/Model. At startup it is built from the played character's look
## (CharacterStore.active), else from the [player] section of data/npc_roster.cfg: a catalog model if it names one,
## else the current default look of its body; any humanoid-retargeted model plays the shared library on the
## AnimationTree.

## Ground speeds: running by default, walking while the walk key (Shift) is held. The Walk / Run clips cover ~1.26 /
## ~4.5 m/s at 1.8 m scale (measured from their planted feet); playback is matched to the body's speed (stride
## matching), so keep these within ~0.6-1.8x of the clip speeds to avoid skating.
## Eye height above the feet (m) for line-of-sight checks (AbilitySystem.has_line_of_sight).
const EYE_HEIGHT := 1.6

@export var walk_speed: float = 1.5
@export var run_speed: float = 5.0
## Hold Ctrl ("sprint") in a sanctuary (Outpost-42: no combat there) to go this much faster than a run.
@export var sanctuary_sprint: float = 1.6
## R / Num Lock ("auto_run"): running on along the camera's heading until it's pressed again, or Back / S, or a
## stop (a jump into a seat, dialogue, death) -- steering with the mouse and A / D still works.
var auto_run := false
@export var acceleration: float = 14.0
@export var jump_velocity: float = 4.6
@export var turn_speed: float = 10.0
@export var mouse_sensitivity: float = 0.0025
@export var step_height: float = 0.35
@export var min_zoom: float = 1.5
@export var max_zoom: float = 9.0
## A press that moves the mouse less than this (pixels, while held) is a click; more is a camera drag.
@export var click_drag_px: float = 6.0
@export_group("Animation")
@export var walk_clip_speed: float = 1.26     # m/s the Walk clip covers at 1x
@export var run_clip_speed: float = 4.5       # m/s the Run clip covers at 1x (the Mixamo "Running"; the pack's Run_Pack: 2.9)
## Jump / Falling_Idle / Falling_To_Landing clips (e.g. retargeted from Mixamo). Empty = Idle-based placeholders.
@export var air_library: AnimationLibrary
## Config section that picks the model and capsule (data/npc_roster.cfg). Empty = keep the scene's Model as is.
@export var character_section := "player"

@onready var _pivot: Node3D = $CameraPivot
@onready var _arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var _visual: Node3D = $Visual
@onready var _anim: AnimationTree = $Visual/AnimationTree

## Out-of-combat health regeneration multiplier from food / drink (set_rest_bonus(); 1 = none) and seconds it lasts.
var _rest_bonus := 1.0
var _rest_bonus_left := 0.0
@export var respawn_delay := 2.5

signal health_changed(health: float, max_health: float)
signal died
## The class changed (dev F9 switcher): HUD resource bar, bar, spellbook follow.
signal class_changed

## Physics layer 2: only the player is on it, so Area3Ds watching for the player (mask PLAYER_LAYER) don't have to
## track the zone's hundreds of static shapes.
const PLAYER_LAYER := 2
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var stats: PlayerStats
## Dev (/god, debug builds): takes no damage.
var god_mode := false
var abilities: AbilitySystem
## The class resource (Focus / Rage / Energy).
var resource: ResourcePool
## Absorbs damage before health (Mending Pulse-style shields cast on us).
var shield: AbsorbShield
## The Operator's run speed is the 3D baseline; other classes scale from 2D move_speed.
const BASE_MOVE_SPEED := 310.0
var _class_id := "operator"
var _speed_factor := 1.0
var health := 100.0
var max_health := 100.0
var _dead := false
## A released spirit (GhostRun): moves (faster), but counts as dead for everything else -- nothing attacks it, it
## can't fight, talk or loot (a med-station's medic excepted).
var ghost := false
var _since_combat := 99.0
var _face_target_time := 0.0
var _hand: Node3D
## The left hand on a two-handed weapon's foregrip (RifleGrip), while one is held; its clips are the Rifle_* ones.
var _rifle_grip: RifleGrip
var _rifle := false
## Footsteps: metres per footfall walking / running, and the distance since the last one.
const STRIDE_WALK := 0.75
const STRIDE_RUN := 1.25
var _stride := 0.0
## The ability going off now (AbilitySystem begin_ability / end_ability): its clip from data/ability_juice.json, and
## whether a one-shot fired for it (a self buff fires its own at end_ability).
var _ability_clip := ""
var _ability_fired := false
var _was_in_combat := false
var _reload_left := 0.0
## The character creator's look when playing a character (CharacterStore.active); null = the roster model.
var appearance: CharacterAppearance
## The class's cast emitter (data/classes.json cast_emitter: the Corpsman's left-wrist nanite bracer): its
## Socket_Emitter (where cast_hand spells leave), its glowing GEAR_Fluid materials, and the spell-cast state that
## brightens them and holds the channel pose.
var _emitter: Node3D
var _emitter_glows: Array[StandardMaterial3D] = []
var _emitter_tween: Tween
var _casting_spell := false
var _channel := 0.0
# mouse buttons held for the camera (WoW-style), the cursor spot to restore, drag distance, whether both were down
var _lmb := false
var _rmb := false
var _press_pos := Vector2.ZERO
## the OS cursor where the button went down (window pixels), put back when the camera lets go: frames left to re-warp
var _press_window := Vector2i.ZERO
var _restore_frames := 0
var _drag_px := 0.0
var _chord := false
## world yaw that movement is relative to while only the left button orbits the camera
var _move_yaw := 0.0

# Read by the AnimationTree's transition expressions.
var anim_ground_speed := 0.0
var anim_run_blend := 0.0          # 0 = walk speed, 1 = run speed
var anim_grounded := true
var anim_vertical_speed := 0.0
var anim_air_time := 0.0
var anim_dead := false

## The emote playing ("" for none): play_emote / stop_emote.
var emote := ""
## emote -> [clip in the shared library, seconds it plays (0: held until cancelled)]
const EMOTE_CLIPS := {"wave": [&"Wave", 0.0], "point": [&"Idle_Gun_Pointing", 2.5]}
const SOCIAL_LIBRARY := "res://assets/animations/social.res"
var _emote_left := 0.0
var _emote_blend := 0.0
## Fishing: the rod held instead of the weapon (BoneAttachment3D), and the clip to go back to after a one-shot one.
var _rod: Node3D
var _fish_hold_left := 0.0
## Gathering (Gatherable): the one being walked to, the one being gathered and its cast (AbilitySystem.start_action).
var _walk_gather: Gatherable
var _gathering: Gatherable
var _gather_cast: Ability
## close enough (flat m) to gather; the walk gives up after WALK_TO_GATHER_TIME
const GATHER_REACH := 1.3
const WALK_TO_GATHER_TIME := 8.0
## The clip the gather pose plays (placeholder until a kneeling pick-up clip is added).
const GATHER_CLIP := &"Interact"
## The cursor over something you can gather (tools/build_icons.gd "Gather Cursor"), and whether it's showing.
const GATHER_CURSOR := "res://assets/icons/ui/gather_cursor.png"
var _gather_cursor_on := false
const FISH_HOLD_CLIP := &"Idle_Sword"
var _emote_pose: SkeletonModifier3D
## The seat sat on (null when not sitting on one) and the one being walked to.
var seat: Sittable
## A moving seat (the maglev's: O42Tram) holds the player on it, and moving or jumping can't stand them up until the
## ride sets this back to false.
var seat_locked := false
var _seat_offset := Vector3.ZERO
var _walk_seat: Sittable
var _walk_time := 0.0
## /sit takes a free seat this close (flat metres) instead of the floor
const SIT_REACH := 2.5
## close enough (flat, to the seat's stand point) to sit straight down; the walk gives up after WALK_TO_SEAT_TIME
const SEAT_REACH := 0.45
const WALK_TO_SEAT_TIME := 6.0
## posture strength while sitting on a seat (upright, a little relaxed)
const SEATED_POSTURE := 0.6


func _ready() -> void:
	add_to_group(&"player")
	ShuttleTerminal.ensure_ashfall.call_deferred(get_tree())     # (the shuttle up to Outpost-42, the Recall Beacon's innkeepers)
	Telegraph.keep_off(self)                          # (ground telegraphs paint the floor under you, not your legs)
	collision_layer |= PLAYER_LAYER    # layer 1 (world) as before, plus its own for trigger / pickup / interior areas
	_camera.current = true
	_arm.add_excluded_object(get_rid())
	floor_snap_length = step_height + 0.1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_class_id = _start_class()
	shield = AbsorbShield.new(self)
	if not CharacterStore.active.is_empty():
		set_appearance(CharacterStore.appearance_of(CharacterStore.active))      # the character being played
		_fit_capsule()
	elif CharacterCatalog.model_for(character_section) != "":
		set_model(CharacterCatalog.model_for(character_section))
		_fit_capsule()
	elif character_section != "":                                                    # (the current default look)
		set_appearance(CharacterAppearance.default_for(String(CharacterCatalog.get_value(character_section, "body", "masculine"))))
		_fit_capsule()
	_setup_body_clips()
	_setup_air_clips()
	_setup_social_clips()
	_anim.active = true
	stats = PlayerStats.new(_class_id)
	var ql := QuestLog.instance()
	_equip_starter_weapon()
	_equip_starter_outfit()
	_apply_gear_visuals()
	stats.recompute(ql.xp, ql.gear)
	max_health = stats.max_health
	health = max_health
	resource = ResourcePool.new(stats.resource_data(), stats.resource_max)
	abilities = AbilitySystem.new()
	abilities.name = "Abilities"
	abilities.caster = self
	add_child(abilities)
	abilities.load_class(stats)
	abilities.cast_started.connect(_on_cast_started)
	abilities.cast_finished.connect(_on_cast_ended)
	abilities.cast_interrupted.connect(func(a: Ability, _r: String) -> void: _on_cast_ended(a))
	abilities.cast_finished.connect(_on_gather_cast_done.bind(true))
	abilities.cast_interrupted.connect(func(a: Ability, _r: String) -> void: _on_gather_cast_done(a, false))
	ql.stats_changed.connect(_on_progress_changed)
	ql.equipment_changed.connect(_on_gear_changed)
	ql.progress_reset.connect(_on_progress_reset)
	_apply_class_look()


## The save's class (dev switcher), else the character's, else the roster's.
func _start_class() -> String:
	var saved := QuestLog.instance().player_class
	if saved != "" and PlayerStats.class_table().has(saved):
		return saved
	if PlayerStats.class_table().has(String(CharacterStore.active.get("class", ""))):
		return String(CharacterStore.active.class)
	return String(CharacterCatalog.get_value(character_section, "class", "operator")) if character_section != "" else "operator"


## Switches class in place (dev F9): stats, resource, abilities and bar (each class keeps its own layout), starter
## weapon (the old class's starter goes, the new one's is equipped), held item and stances. Saved with the progress.
func set_class(class_id: String) -> void:
	if not PlayerStats.class_table().has(class_id) or class_id == stats.class_id:
		return
	abilities.interrupt_cast()
	abilities.stop_auto_attack()
	var ql := QuestLog.instance()
	var old_starter := String(stats.class_data.get("starter_weapon", {}).get("item_name", ""))
	var w := ql.gear.get_item("primary_weapon")
	_class_id = class_id
	stats = PlayerStats.new(class_id)
	if w and w.item_name == old_starter:
		ql.gear.slots["primary_weapon"] = null
	ql.set_player_class(class_id)
	_equip_starter_weapon()
	_equip_starter_outfit()
	stats.recompute(ql.xp, ql.gear)
	max_health = stats.max_health
	health = max_health
	resource = ResourcePool.new(stats.resource_data(), stats.resource_max)
	abilities.load_class(stats)
	_apply_class_look()
	health_changed.emit(health, max_health)
	class_changed.emit()
	ql.equipment_changed.emit()
	ql.notify.emit("[dev] Class: %s" % String(stats.class_data.get("display_name", class_id)), "system")


## Dev F9: Operator -> Soldier -> Corpsman -> ...
func cycle_class() -> void:
	var ids: Array[String] = []
	for k in PlayerStats.class_table():
		if PlayerStats.class_table()[k] is Dictionary and PlayerStats.class_table()[k].has("abilities"):
			ids.append(String(k))
	set_class(ids[(ids.find(stats.class_id) + 1) % ids.size()])


## Held item, cast emitter, combat stance clip and run speed for the class.
func _apply_class_look() -> void:
	_refresh_held()
	var model := _visual.get_node_or_null(^"Model") as Node3D
	if model:
		_attach_cast_emitter(model)
	var loco := (_anim.tree_root as AnimationNodeBlendTree).get_node(&"loco") as AnimationNodeStateMachine
	var idle := loco.get_node(&"Idle") as AnimationNodeBlendTree
	(idle.get_node(&"armed") as AnimationNodeAnimation).animation = StringName(stats.class_data.get("idle_combat", "Idle_Gun"))
	_apply_weapon_clips()
	_speed_factor = float(stats.class_data.get("move_speed", BASE_MOVE_SPEED)) / BASE_MOVE_SPEED


## The held item for the class (data/classes.json held_item, else the roster's [player] held_item).
func held_item_id() -> String:
	var data: Dictionary = PlayerStats.class_table().get(_class_id, {})
	return String(data.get("held_item", CharacterCatalog.get_value(character_section, "held_item", "")))


## The class's starter weapon (data/classes.json starter_weapon), if the weapon slot is empty (as 2D).
func _equip_starter_weapon() -> void:
	var sw: Dictionary = stats.class_data.get("starter_weapon", {})
	if sw.is_empty() or QuestLog.instance().gear.get_item("primary_weapon") != null:
		return
	var d := sw.duplicate()
	d["slot_type"] = "primary_weapon"
	d["rarity"] = Item.Rarity.STANDARD_ISSUE
	QuestLog.instance().gear.equip_new(Item.from_dict(d))


## The class's starter outfit (data/classes.json starter_outfit: its recruit Chest / Legs / Boots), once per class and
## save: into the slots that are empty (a character made before clothing became gear gets it on its next load too).
func _equip_starter_outfit() -> void:
	var ql := QuestLog.instance()
	var flag := "starter_outfit:" + stats.class_id
	if ql.flags.get(flag, false):
		return
	for it in PlayerStats.starter_outfit(stats.class_id):
		ql.gear.equip_new(it)
	ql.set_flag(flag)


func is_dead() -> bool:
	return _dead or ghost


## Where enemies aim (chest).
func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.25


## Where line-of-sight checks look from: eye height above the feet (stable, unlike the animated muzzle).
func los_origin() -> Vector3:
	return global_position + Vector3.UP * EYE_HEIGHT


## Where shots and muzzle effects leave from: the held weapon's Socket_Muzzle, else near the held prop, else the right
## hand area.
func muzzle_position() -> Vector3:
	var muzzle := GearCatalog.muzzle(_hand) if _hand and is_instance_valid(_hand) else null
	if muzzle:
		return muzzle.global_position
	if _hand and is_instance_valid(_hand):
		return _hand.global_position + (-_visual.global_basis.z) * 0.22 + Vector3.UP * 0.06
	return global_position + Vector3.UP * 1.35 + (-_visual.global_basis.z) * 0.4


## AbilitySystem callback for every attack. `effect_source` (the ability's): cast_hand = a spell -- the cast
## animation, the emitter flares and an energy bolt flies from it (the left hand) to the target; otherwise the
## animation (`animation`, else the class's attack_animation: shoot = gun shot with a tracer, or a glowing dart when
## the class has a dart projectile; melee = a weapon swing with sparks on the target; cast = cast with a beam) with
## shots leaving from the weapon's Socket_Muzzle. Turns to face the target.
func on_shot(target: Node, is_ability: bool, color := Color(), animation := "", effect_source := "weapon_muzzle") -> void:
	_since_combat = 0.0
	_face_target_time = 0.8
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else (target as Node3D).global_position
	var c := color if color != Color() else (Color(1.0, 0.45, 0.2) if is_ability else Color(1.0, 0.8, 0.4))
	if effect_source == "cast_hand":
		_fire(&"cast")
		_flare_emitter()
		CombatFX.bolt(get_tree().current_scene, cast_hand_position(), to, _spell_color(c))
		return
	var kind := animation if animation != "" else String(stats.class_data.get("attack_animation", "shoot"))
	if kind == "melee":
		_fire(&"melee")
		CombatFX.sparks(get_tree().current_scene, to, 20 if is_ability else 8, c, 3.5, 0.4)
		return
	if kind == "cast":
		_fire(&"cast")
		CombatFX.tracer(get_tree().current_scene, muzzle_position(), to, c, 0.06, 0.2)
		CombatFX.sparks(get_tree().current_scene, to, 16, c, 3.0, 0.45)
		return
	_fire(&"shoot")
	var projectile: Dictionary = stats.class_data.get("projectile", {})
	if String(projectile.get("type", "")) == "dart":
		var dc: Array = projectile.get("color", [0.35, 1.0, 0.4])
		CombatFX.dart(get_tree().current_scene, muzzle_position(), to, Color(dc[0], dc[1], dc[2]), 1.6 if is_ability else 1.0)
	elif is_ability:
		CombatFX.tracer(get_tree().current_scene, muzzle_position(), to, c, 0.07, 0.18)
		CombatFX.sparks(get_tree().current_scene, to, 18, c, 4.0, 0.45)
	else:
		CombatFX.tracer(get_tree().current_scene, muzzle_position(), to, Color(1.0, 0.92, 0.6), 0.025, 0.07)
		CombatFX.sparks(get_tree().current_scene, to, 6, Color(1.0, 0.8, 0.4), 2.5, 0.3)


## AbilitySystem callback for heals / shields / ally buffs. cast_hand: the cast animation, the emitter flares and a
## nanite stream runs from it (the left hand) to `target` (to your own chest on yourself) in the class's spell_color;
## otherwise the animation and a beam from the weapon's muzzle to `target`, or a glow on yourself.
func on_support(target: Node3D, color: Color, animation := "", effect_source := "weapon_muzzle") -> void:
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP * 1.3
	if target != self:
		_face_target_time = 0.8
	if effect_source == "cast_hand":
		_fire(&"cast")
		_flare_emitter()
		CombatFX.nanite_stream(get_tree().current_scene, cast_hand_position(), to, _spell_color(color))
		return
	_fire(StringName(animation) if animation != "" else &"cast")
	if target != self:
		CombatFX.tracer(get_tree().current_scene, muzzle_position(), to, color, 0.05, 0.3)
	CombatFX.sparks(get_tree().current_scene, to, 16, color, 2.0, 0.6)


## Where cast_hand spells leave: the cast emitter's Socket_Emitter, else the left hand, else the muzzle.
func cast_hand_position() -> Vector3:
	if _emitter and is_instance_valid(_emitter):
		return _emitter.global_position
	var model := _visual.get_node_or_null(^"Model") as Node3D
	var sk := model.get_node_or_null(^"%GeneralSkeleton") as Skeleton3D if model else null
	if sk and sk.find_bone("LeftHand") >= 0:
		return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
	return muzzle_position()


func _spell_color(fallback: Color) -> Color:
	var sc: Array = stats.class_data.get("spell_color", [])
	return Color(sc[0], sc[1], sc[2]) if sc.size() >= 3 else fallback


## The class's cast emitter prop ("CastEmitter", data/classes.json cast_emitter) on `model`, replacing any other;
## none for classes without one. Its GEAR_Fluid materials become per-instance so they can glow up while casting.
func _attach_cast_emitter(model: Node3D) -> void:
	for old in model.find_children("CastEmitter", "", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	_emitter = null
	_emitter_glows.clear()
	var settings: Dictionary = stats.class_data.get("cast_emitter", {})
	if settings.is_empty():
		return
	var att := GearCatalog.attach_prop(model, settings, "CastEmitter")
	if att == null:
		return
	_emitter = att.find_child("Socket_Emitter", true, false) as Node3D
	for mi: MeshInstance3D in att.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if base and base.resource_name == "GEAR_Fluid":
				var m := base.duplicate() as StandardMaterial3D
				mi.set_surface_override_material(i, m)
				_emitter_glows.append(m)
	_set_emitter_glow(float(settings.get("glow_casting" if _casting_spell else "glow_idle", 0.6)), 0.0)


## Current GEAR_Fluid emission energy of the cast emitter (verify scripts read it).
func emitter_glow() -> float:
	return _emitter_glows[0].emission_energy_multiplier if not _emitter_glows.is_empty() else 0.0


func _set_emitter_glow(energy: float, seconds: float) -> void:
	if _emitter_tween:
		_emitter_tween.kill()
	if _emitter_glows.is_empty():
		return
	if seconds <= 0.0:
		for m in _emitter_glows:
			m.emission_energy_multiplier = energy
		return
	_emitter_tween = create_tween().set_parallel()
	for m in _emitter_glows:
		_emitter_tween.tween_property(m, "emission_energy_multiplier", energy, seconds)


## A spell leaves the emitter: a bright flash fading back to idle (or to the casting glow mid-cast).
func _flare_emitter() -> void:
	var settings: Dictionary = stats.class_data.get("cast_emitter", {})
	if _emitter_glows.is_empty():
		return
	for m in _emitter_glows:
		m.emission_energy_multiplier = float(settings.get("glow_casting", 3.5)) * 1.6
	_set_emitter_glow(float(settings.get("glow_casting" if _casting_spell else "glow_idle", 0.6)), 0.45)


## A cast-bar spell (cast_hand) starts: the emitter glows up and the channel pose blends in until it ends.
func _on_cast_started(ability: Ability) -> void:
	if ability.effect_source != "cast_hand":
		return
	_casting_spell = true
	_set_emitter_glow(float(stats.class_data.get("cast_emitter", {}).get("glow_casting", 3.5)), 0.2)


func _on_cast_ended(ability: Ability) -> void:
	if ability.effect_source != "cast_hand" or not _casting_spell:
		return
	_casting_spell = false
	_set_emitter_glow(float(stats.class_data.get("cast_emitter", {}).get("glow_idle", 0.6)), 0.4)


## A two-handed weapon: the left hand on its foregrip while the rifle is up (the combat stance standing, every shot),
## off it while running with the rifle down, reloading or striking with the knife; a reload as combat ends.
func _update_rifle(delta: float, in_combat: bool, combat_blend: float) -> void:
	_reload_left = maxf(_reload_left - delta, 0.0)
	if _rifle and _was_in_combat and not in_combat and not is_dead() and _anim.has_animation(&"Rifle_Reload"):
		_fire(&"reload")
		_reload_left = _anim.get_animation(&"Rifle_Reload").length
	_was_in_combat = in_combat
	if _rifle_grip == null or not is_instance_valid(_rifle_grip):
		return
	var want := 0.0
	if _reload_left <= 0.0 and not bool(_anim.get("parameters/melee/active")):      # (a knife strike swings the rifle off)
		var pb := _anim.get("parameters/loco/playback") as AnimationNodeStateMachinePlayback
		var standing := pb != null and pb.get_current_node() == &"Idle"
		want = 1.0 if bool(_anim.get("parameters/shoot/active")) else (combat_blend if standing else 0.0)
	_rifle_grip.weight = move_toward(_rifle_grip.weight, want, delta * 6.0)


## Fires one of the upper-body one-shots (shoot / melee / cast / reload; tools/build_player_anim.gd).
## AbilitySystem: `ability` is going off. Its clip (data/ability_juice.json) replaces what the next one-shot plays:
## "shoot" keeps the gun pipeline; a spell clip (Cast_*, or any clip of an ability that casts) plays in the cast slot,
## any other in the melee slot (upper body) -- every ability animates.
func begin_ability(ability: Ability) -> void:
	_ability_clip = String(CombatJuice.entry(ability.ability_name).get("clip", ""))
	if _ability_clip != "" and _ability_clip != "shoot" and not _anim.has_animation(StringName(_ability_clip)):
		_ability_clip = ""                       # (a library without the clip: the old behaviour)
	_ability_fired = false


func end_ability(_ability: Ability) -> void:
	if _ability_clip != "" and not _ability_fired and not _dead:
		_fire(&"cast" if _ability_clip.begins_with("Cast_") else &"melee")      # a self buff / shout / escape
	_ability_clip = ""
	_ability_fired = false


## The clips the melee / cast one-shots play when no ability says otherwise.
const MELEE_CLIP := &"Sword_Slash"


func _fire(one_shot: StringName) -> void:
	var root := _anim.tree_root as AnimationNodeBlendTree
	if _ability_clip != "":
		_ability_fired = true
		if _ability_clip == "shoot":
			one_shot = &"shoot"
		else:
			one_shot = &"cast" if one_shot == &"cast" or _ability_clip.begins_with("Cast_") else &"melee"
			(root.get_node(StringName(String(one_shot) + "_clip")) as AnimationNodeAnimation).animation = StringName(_ability_clip)
	elif one_shot == &"melee":
		(root.get_node(&"melee_clip") as AnimationNodeAnimation).animation = MELEE_CLIP
	elif one_shot == &"cast":
		(root.get_node(&"cast_clip") as AnimationNodeAnimation).animation = &"Cast_Release" if _anim.has_animation(&"Cast_Release") else &"Interact"
	if one_shot == &"shoot":
		_anim.set("parameters/shoot_pick/blend_amount", 1.0 if anim_ground_speed > 0.5 else 0.0)
	_anim.set("parameters/%s/request" % one_shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func apply_absorb_shield(amount: float, duration: float) -> void:
	shield.apply(amount, duration, 1.0)


## `damage_type` "physical" (claws, blades, slugs) is reduced by Armor (and Aegis Plating); other types (energy, acid)
## aren't.
func take_damage(amount: float, source_name := "Unknown", _source: Node = null, damage_type := "physical") -> void:
	if is_dead() or god_mode:
		return
	_since_combat = 0.0
	_rest_bonus_left = 0.0               # combat ends eating / drinking
	Mount.dismount(self)                 # (and riding)
	var avoid := stats.avoidance()
	if damage_type == "physical" and _source != null and not avoid.is_empty():
		var roll := randf()
		if roll < float(avoid.get("dodge", 0.0)):
			abilities.on_avoid()
			FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 0.8, "Dodge", Color(0.85, 0.85, 0.8))
			Chat.instance().combat("You dodge %s's attack." % source_name)
			return
		if roll < float(avoid.get("dodge", 0.0)) + float(avoid.get("block", 0.0)):
			abilities.on_avoid()
			amount *= 1.0 - float(avoid.get("block_reduction", 0.4))
			FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 0.8, "Block", Color(0.85, 0.85, 0.8))
	if damage_type == "physical":
		amount *= 1.0 - stats.armor_reduction()
		var aegis: Dictionary = stats.relic_effects.get("aegis", {})
		if not aegis.is_empty():
			amount *= 1.0 - float(aegis.get("reduction", 0.1))
	amount = shield.absorb(amount * (1.0 - abilities.damage_reduction()))       # (not rounded: a 5% reduction of a 9-point hit counts)
	if amount <= 0.0:
		return                      # fully absorbed: no interrupt, no Rage, no hit (2D)
	abilities.interrupt_cast()
	resource.on_damage_taken()
	abilities.on_hit_taken()
	health = maxf(health - amount, 0.0)
	FloatingText3D.spawn_player_hit(self, aim_point() + Vector3.UP * 0.8, amount)
	CombatJuice.player_hurt(self, amount, max_health)
	Chat.instance().combat("%s hits you for %.0f." % [source_name, amount])
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die(source_name)


## Out-of-combat health regeneration, fraction of max health per second (data/classes.json health_regen, times a
## food / drink rest bonus while one lasts).
func health_regen_rate() -> float:
	var base := float(PlayerStats.class_table().get("health_regen", {}).get("out_of_combat_per_second", 0.006))
	return base * (_rest_bonus if _rest_bonus_left > 0.0 else 1.0)


## Hook for food / drink consumables (not in yet): out-of-combat regeneration x `multiplier` for `seconds`, ended by
## combat like eating in WoW.
func set_rest_bonus(multiplier: float, seconds: float) -> void:
	_rest_bonus = multiplier
	_rest_bonus_left = seconds


func heal(amount: float) -> void:
	if is_dead():
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


func _die(source_name: String) -> void:
	stop_emote()
	_dead = true
	anim_dead = true
	abilities.stop_auto_attack()
	Targeting.instance().clear_target()
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e.has_method("drop_aggro_on"):
			e.drop_aggro_on(self)
	QuestLog.instance().notify.emit("You were killed by %s." % source_name, "system")
	Mount.dismount(self, true)
	died.emit()
	GhostRun.on_death(self)              # (the body stays; release, a companion's resurrection or the medic: GhostRun)


## Released (GhostRun.release): a spirit at the graveyard `xf`.
func become_ghost(xf: Transform3D) -> void:
	Outpost42City._put(self, xf)
	_dead = false
	ghost = true
	anim_dead = false
	velocity = Vector3.ZERO
	health = 0.0
	health_changed.emit(health, max_health)


## Back to life at `at` with `fraction` of max health (GhostRun: your body, the medic, a companion).
func revive_at(at: Vector3, fraction: float) -> void:
	global_position = at + Vector3.UP * 0.1
	velocity = Vector3.ZERO
	health = max_health * clampf(fraction, 0.05, 1.0)
	shield.clear()
	resource.set_current(resource.maximum * float(stats.resource_data().get("start_fraction", 1.0)))
	_dead = false
	ghost = false
	anim_dead = false
	_since_combat = 99.0
	health_changed.emit(health, max_health)


## Back to PlayerSpawn_Gate (or where you are) at full health -- or, inside a dungeon instance (a node in group
## "respawn_override": Underdeep), at its entrance.
func respawn() -> void:
	var scene := get_tree().current_scene
	var spawn: Node3D = scene.find_child("PlayerSpawn_Gate", true, false) as Node3D if scene else null
	var override := get_tree().get_first_node_in_group(&"respawn_override")
	if override and override.has_method("respawn_transform"):
		global_transform = override.respawn_transform(self)
	elif spawn:
		global_transform = spawn.global_transform
	velocity = Vector3.ZERO
	health = max_health
	shield.clear()
	resource.set_current(resource.maximum * float(stats.resource_data().get("start_fraction", 1.0)))
	_dead = false
	ghost = false
	anim_dead = false
	_since_combat = 99.0
	GhostRun.clear(get_tree())
	health_changed.emit(health, max_health)


func _on_progress_changed() -> void:
	var old := stats.level
	var old_max := max_health
	if stats.recompute(QuestLog.instance().xp, QuestLog.instance().gear) and stats.level > old:
		max_health = stats.max_health
		health = max_health
		resource.set_maximum(stats.resource_max)
		QuestLog.instance().notify.emit("You reached level %d!" % stats.level, "system")
		if stats.talents() and Talents.points_for_level(stats.level) > Talents.points_for_level(old):
			QuestLog.instance().notify.emit("You have a talent point to spend (N).", "system")
		var fresh := abilities.newly_trainable(old, stats.level)
		if not fresh.is_empty():
			var trainer := String(Talents.trainer_for_class(stats.class_id)).trim_prefix("NPC_")
			QuestLog.instance().notify.emit("New at your trainer%s: %s." % [(" (%s)" % trainer) if trainer != "" else "",
				", ".join(PackedStringArray(fresh.map(func(a: Ability) -> String: return a.ability_name + ((" (Rank %d)" % a.rank) if a.rank > 1 else ""))))], "system")
		health_changed.emit(health, max_health)
	elif not is_equal_approx(stats.max_health, old_max):
		max_health = stats.max_health          # talents (Iron Constitution, attributes) changed it
		health = clampf(health * max_health / maxf(old_max, 1.0), 1.0, max_health) if not _dead else health
		resource.set_maximum(stats.resource_max)
		health_changed.emit(health, max_health)


## New game (QuestLog.reset()): back to level 1 with the starter weapon and starter outfit, the default bar and a
## fresh resource.
func _on_progress_reset() -> void:
	var start := _start_class()
	var switched := start != stats.class_id
	if switched:
		_class_id = start
		stats = PlayerStats.new(start)
		_apply_class_look()
	_equip_starter_weapon()
	_equip_starter_outfit()
	_apply_gear_visuals()
	stats.recompute(QuestLog.instance().xp, QuestLog.instance().gear)
	max_health = stats.max_health
	health = max_health
	resource = ResourcePool.new(stats.resource_data(), stats.resource_max)
	abilities.load_class(stats)
	if switched:
		class_changed.emit()        # (after the new resource exists: the HUD binds to it)
	health_changed.emit(health, max_health)


## Buffs changed our attributes or max health (Battle Cry, Rally: AbilitySystem._sync_buff_stats()): they follow, health
## keeps its fraction (Rally heals the gain itself).
func refresh_stats() -> void:
	var frac := health / maxf(max_health, 1.0)
	stats.recompute(QuestLog.instance().xp, QuestLog.instance().gear)
	max_health = stats.max_health
	health = clampf(max_health * frac, 1.0, max_health) if not _dead else health
	resource.set_maximum(stats.resource_max)
	health_changed.emit(health, max_health)


## Gear changed: attributes, max health and the resource max follow (health keeps its fraction).
func _on_gear_changed() -> void:
	var frac := health / maxf(max_health, 1.0)
	stats.recompute(QuestLog.instance().xp, QuestLog.instance().gear)
	max_health = stats.max_health
	health = clampf(max_health * frac, 1.0, max_health) if not _dead else health
	resource.set_maximum(stats.resource_max)
	health_changed.emit(health, max_health)
	_refresh_held()              # a new weapon (or rarity) shows in the hand
	_apply_gear_visuals()        # armour over the creator's look (or the look back when it comes off)


## Replaces Visual/Model with a catalog model (no-op if it's already that scene, apart from re-fitting it).
func set_model(model_id: String) -> void:
	if model_id == "":
		return
	var old := _visual.get_node_or_null(^"Model") as Node3D
	var path := CharacterCatalog.scene_path(model_id)
	if old and old.scene_file_path == path:
		CharacterCatalog.fit(old, path, float(CharacterCatalog.get_value(character_section, "height", 1.8)),
				String(CharacterCatalog.config().get_value("model." + model_id, "forward", "+z")))
		_attach_held_item(old)
		return
	var model := CharacterCatalog.instantiate_model(model_id, float(CharacterCatalog.get_value(character_section, "height", 1.8)))
	if model == null:
		return
	if old:
		_visual.remove_child(old)
		old.queue_free()
	model.name = "Model"
	_visual.add_child(model)
	_visual.move_child(model, 0)
	_anim.root_node = _anim.get_path_to(model)
	_anim.clear_caches()
	_attach_held_item(model)
	if stats:
		_attach_cast_emitter(model)


## Replaces Visual/Model with a character built from `app` (the character creator's look), with the held item, cast
## emitter and equipped gear on it.
func set_appearance(app: CharacterAppearance) -> void:
	appearance = app
	var model := CharacterBuilder.build(app, float(CharacterCatalog.get_value(character_section, "height", 1.8)))
	if model == null:
		return
	var old := _visual.get_node_or_null(^"Model") as Node3D
	if old:
		_visual.remove_child(old)
		old.queue_free()
	model.name = "Model"
	_visual.add_child(model)
	_visual.move_child(model, 0)
	_anim.root_node = _anim.get_path_to(model)
	_anim.clear_caches()
	_attach_held_item(model)
	if stats:
		_attach_cast_emitter(model)
	_apply_gear_visuals()


## Equipped armour / helmets / back items over a creator-built model (CharacterGear); roster models have no layers.
func _apply_gear_visuals() -> void:
	var model := _visual.get_node_or_null(^"Model") as Node3D
	if model and CharacterBuilder.appearance_of(model):
		CharacterGear.apply(model, QuestLog.instance().gear)


## [player] held_item from the config (e.g. "pistol") on a BoneAttachment3D, once per model.
## Re-attaches what the hand should hold now (the equipped weapon's catalog model, else the class prop).
func _refresh_held() -> void:
	var model := _visual.get_node_or_null(^"Model") as Node3D
	if model == null:
		return
	for old in model.find_children("Held_*", "", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	_hand = null
	_rifle_grip = null
	_attach_held_item(model)
	_apply_weapon_clips()


## The weapon's clips: a two-handed weapon (gear catalog two_handed) stands, shoots and reloads with the Rifle_* clips
## (tools/build_rifle_clips.gd) and RifleGrip on the left hand; anything else keeps the class's combat stance and the
## pistol shots (Gun_Shoot, Run_Shoot). Libraries without the rifle clips (v4 bodies) keep the pistol ones.
func _apply_weapon_clips() -> void:
	if _anim == null or stats == null:
		return
	var w := QuestLog.instance().gear.get_item("primary_weapon")
	_rifle = w != null and GearCatalog.is_two_handed(w.gear_id) and _anim.has_animation(&"Rifle_Idle")
	var root := _anim.tree_root as AnimationNodeBlendTree
	var idle := (root.get_node(&"loco") as AnimationNodeStateMachine).get_node(&"Idle") as AnimationNodeBlendTree
	(idle.get_node(&"armed") as AnimationNodeAnimation).animation = &"Rifle_Idle" if _rifle else StringName(stats.class_data.get("idle_combat", "Idle_Gun"))
	(root.get_node(&"stand_shot") as AnimationNodeAnimation).animation = &"Rifle_Shoot" if _rifle else &"Gun_Shoot"
	(root.get_node(&"run_shot") as AnimationNodeAnimation).animation = &"Rifle_Run_Shoot" if _rifle else &"Run_Shoot"
	if root.has_node(&"reload_clip"):
		(root.get_node(&"reload_clip") as AnimationNodeAnimation).animation = &"Rifle_Reload" if _rifle and _anim.has_animation(&"Rifle_Reload") else &"Interact"
	# the spell clips (tools/anim/import_ual_clips.gd: Quaternius' CC0 casting) where the library has them
	(root.get_node(&"channel_clip") as AnimationNodeAnimation).animation = &"Cast_Channel" if _anim.has_animation(&"Cast_Channel") else &"Interact"
	(root.get_node(&"cast_clip") as AnimationNodeAnimation).animation = &"Cast_Release" if _anim.has_animation(&"Cast_Release") else &"Interact"


## True while the held weapon is two-handed (the Rifle_* clips play).
func holds_rifle() -> bool:
	return _rifle


## The RifleGrip on the left hand, while a two-handed weapon is held (tests).
func rifle_grip() -> RifleGrip:
	return _rifle_grip


## The equipped weapon's model from the gear catalog (in its rarity's look) if it has one, else the class's held prop
## ([item.*] in data/npc_roster.cfg).
func _attach_held_item(model: Node3D) -> void:
	var w := QuestLog.instance().gear.get_item("primary_weapon") if stats else null
	if w and GearCatalog.has_model(w.gear_id):
		var tier := GearCatalog.tier_for_rarity(w.rarity)
		var current := model.find_child("Held_" + w.gear_id, true, false)
		if current and current.get_child_count() > 0 and current.get_child(0).get_meta(&"tier", "") == tier:
			_hand = current
			_rifle_grip = model.find_child("RifleGrip", true, false) as RifleGrip
			return
		_hand = GearCatalog.attach(model, w.gear_id, tier)
		_rifle_grip = RifleGrip.setup(model.get_node_or_null("%GeneralSkeleton") as Skeleton3D, _hand, w.gear_id)
		return
	var item := held_item_id()
	if w and GearCatalog.has(w.gear_id) and GearCatalog.item(w.gear_id).has("held_prop"):
		item = String(GearCatalog.item(w.gear_id).held_prop)      # catalogued for its stats, no model yet
	if item == "":
		return
	var existing := model.find_child("Held_" + item, true, false) as Node3D
	_hand = existing if existing else CharacterCatalog.attach_held_item(model, item)


func _fit_capsule() -> void:
	var shape := ($CollisionShape3D as CollisionShape3D).shape as CapsuleShape3D
	var h := float(CharacterCatalog.get_value(character_section, "height", 1.8))
	shape.radius = float(CharacterCatalog.get_value(character_section, "capsule_radius", shape.radius))
	shape.height = h
	($CollisionShape3D as CollisionShape3D).position.y = h * 0.5


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not (_lmb or _rmb):
		_hover_cursor(event.position)
	if event is InputEventMouseMotion and (_lmb or _rmb):
		_drag_px += event.relative.length()
		_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		_arm.rotation.x = clampf(_arm.rotation.x - event.relative.y * mouse_sensitivity, deg_to_rad(-70.0), deg_to_rad(35.0))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_arm.spring_length = maxf(min_zoom, _arm.spring_length - 0.5)
			MOUSE_BUTTON_WHEEL_DOWN:
				_arm.spring_length = minf(max_zoom, _arm.spring_length + 0.5)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				_button_down(event.button_index, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if Targeting.instance().current_target:
				Targeting.instance().clear_target()
				abilities.stop_auto_attack()
		elif event.physical_keycode == KEY_TAB and not is_dead():
			Targeting.instance().cycle_target(global_position)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_9 and not is_dead():
			abilities.try_use_ability(event.physical_keycode - KEY_1)
		elif event.physical_keycode == KEY_F9 and OS.is_debug_build() and not is_dead():
			cycle_class()                 # dev: test every class on the same save


## Releases come through _input: the press started over the world, so the release belongs to the camera even if the
## (hidden) cursor is over a panel by then.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		if (event.button_index == MOUSE_BUTTON_LEFT and _lmb) or (event.button_index == MOUSE_BUTTON_RIGHT and _rmb):
			_button_up(event.button_index)


func _process(delta: float) -> void:
	_channel = move_toward(_channel, 1.0 if _casting_spell else 0.0, delta * 6.0)
	_anim.set(&"parameters/channel/blend_amount", _channel)
	# a release we never saw (focus lost mid-drag): let go of the camera
	if _lmb and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_button_up(MOUSE_BUTTON_LEFT, false)
	if _rmb and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_button_up(MOUSE_BUTTON_RIGHT, false)
	if _restore_frames > 0 and not (_lmb or _rmb):
		_restore_frames -= 1
		_restore_cursor()


func _button_down(button: MouseButton, pos: Vector2) -> void:
	if not (_lmb or _rmb):
		_press_pos = pos
		_press_window = DisplayServer.mouse_get_position() - DisplayServer.window_get_position()
		_restore_frames = 0
		_drag_px = 0.0
		_chord = false
		_move_yaw = _pivot.global_rotation.y
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_chord = true
	if button == MOUSE_BUTTON_LEFT:
		_lmb = true
	else:
		_rmb = true


func _button_up(button: MouseButton, can_click := true) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_lmb = false
	else:
		_rmb = false
	if _rmb:
		return
	if _lmb:                                       # right let go, left still orbiting: keep the new heading
		_move_yaw = _pivot.global_rotation.y
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_restore_cursor()
	_restore_frames = 2       # Windows re-centres a cursor released from capture after this frame: warp again
	if can_click and not _chord and _drag_px < click_drag_px:
		_click(button, _press_pos)


## The cursor back on the spot where the camera drag started (in OS window pixels, so the canvas stretch can't skew it).
func _restore_cursor() -> void:
	DisplayServer.warp_mouse(_press_window)


## Is the camera being turned / orbited with a mouse button?
func is_mouse_turning() -> bool:
	return _lmb or _rmb


## A click at `pos` (viewport pixels). Left: select the enemy / NPC under the cursor, or clear the target on empty
## ground. Right: attack an enemy, talk to an NPC / terminal, loot a corpse.
func _click(button: MouseButton, pos: Vector2) -> void:
	if is_dead():
		return
	var tgt := Targeting.instance()
	var picked := tgt.pick_any(_camera, pos)
	if button == MOUSE_BUTTON_LEFT:
		if picked and not picked.is_in_group(&"loot") and not picked is FishingSpot and not picked is Gatherable:
			tgt.select_target(picked)
			if not Targeting.is_hostile(picked):
				abilities.stop_auto_attack()
		elif picked == null:
			tgt.clear_target()
			abilities.stop_auto_attack()
		return
	if picked == null:
		return
	if Targeting.is_hostile(picked):
		tgt.select_target(picked)
		abilities.start_auto_attack()
	elif picked is LootCorpse:
		_loot(picked)
	elif picked is Sittable:
		sit_on(picked)
	elif picked is Gatherable:
		gather(picked)
	elif picked is FishingSpot:
		if (picked as FishingSpot).in_reach(self):
			picked.interact()
		else:
			QuestLog.instance().notify.emit("Get closer to the water.", "system")
	elif picked.is_in_group(&"interactable"):
		_talk(picked)


func _talk(npc: Node) -> void:
	Targeting.instance().select_target(npc)
	abilities.stop_auto_attack()
	if Interaction.instance().dialogue_active:
		return
	if Interaction.flat_distance(self, npc) > float(npc.interact_range) + 1.5:
		QuestLog.instance().notify.emit("You are too far away.", "system")
		return
	npc.interact()


func _loot(corpse: LootCorpse) -> void:
	if not corpse.in_reach(self):
		QuestLog.instance().notify.emit("You are too far away to loot that.", "system")
		return
	var window := get_tree().get_first_node_in_group(&"loot_window")
	if window:
		window.open(corpse)


func _physics_process(delta: float) -> void:
	_since_combat += delta
	_face_target_time = maxf(_face_target_time - delta, 0.0)
	var regen: Dictionary = PlayerStats.class_table().get("health_regen", {})
	_rest_bonus_left = maxf(_rest_bonus_left - delta, 0.0)
	if not is_dead() and _since_combat > float(regen.get("delay", 6.0)) and health < max_health:
		heal(max_health * health_regen_rate() * delta)
	if not _dead:
		resource.regen_multiplier = 1.0 + stats.recovery_pct() / 100.0     # Recovery
		resource.process(delta)
		shield.process(delta)
	if _dead:
		velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
		velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
		if not is_on_floor():
			velocity.y -= _gravity * delta
		move_and_slide()
		_update_animation(delta)
		return
	var wants_move := not ChatBox.typing and (Input.get_vector("move_left", "move_right", "move_up", "move_down").length() > 0.1 or (_lmb and _rmb))
	var wants_jump := Input.is_physical_key_pressed(KEY_SPACE) and not Interaction.instance().dialogue_active and not ChatBox.typing 		and not FishingSpot.reeling()                  # (Space reels in the catch minigame)
	if seat:
		if (wants_move or wants_jump) and not seat_locked:
			stop_emote()                                 # moving or jumping stands up
		else:
			velocity = Vector3.ZERO                      # sitting: held on the seat (it overlaps the furniture: no physics)
			if is_instance_valid(seat):
				global_position = seat.global_position + _seat_offset    # (a moving seat carries the sitter)
			_visual.global_rotation.y = seat.global_rotation.y
			_update_animation(delta)
			return
	if _walk_seat and (wants_move or wants_jump or not is_instance_valid(_walk_seat)):
		_walk_seat = null                                # a key takes over from the walk to a seat
	if _walk_gather and (wants_move or wants_jump or not is_instance_valid(_walk_gather)):
		_walk_gather = null
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif wants_jump:   # Space advances dialogue
		velocity.y = jump_velocity
		abilities.interrupt_cast()
		stop_emote()

	var input := Vector2.ZERO if ChatBox.typing or FishingSpot.reeling() else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if auto_run:
		if input.y > 0.1 or seat or _walk_seat or Interaction.instance().dialogue_active:
			auto_run = false                             # (Back cancels it; so does sitting down or a conversation)
		else:
			input.y = -1.0
			input = input.limit_length(1.0)
	if _lmb and _rmb:
		input.y = -1.0                                  # both mouse buttons: run forward
		input = input.limit_length(1.0)
	if _rmb or not _lmb:
		_move_yaw = _pivot.global_rotation.y             # left-button orbit alone leaves the heading where it was
	var dir := Basis(Vector3.UP, _move_yaw) * Vector3(input.x, 0.0, input.y)
	dir.y = 0.0
	dir = dir.normalized()
	if _walk_seat:
		dir = _walk_to_seat(delta)
	elif _walk_gather:
		dir = _walk_to_gather(delta)
	if dir.length() > 0.1:
		abilities.interrupt_cast()                       # moving breaks a cast (WoW)
		stop_emote()                                     # and an emote
	elif abilities.is_casting():
		_face_target_time = maxf(_face_target_time, 0.2)  # face the target while charging
	var speed := (walk_speed if Input.is_action_pressed("walk") else run_speed) * abilities.speed_multiplier() * _speed_factor
	if ghost:
		speed *= GhostRun.GHOST_SPEED
	speed *= Mount.speed_factor(self)
	if sprinting():
		speed *= sanctuary_sprint
	var move := dir * speed
	velocity.x = move_toward(velocity.x, move.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, move.z, acceleration * delta)

	_try_step_up(delta)
	move_and_slide()

	var target := Targeting.instance().current_target as Node3D
	if _face_target_time > 0.0 and target and is_instance_valid(target) and dir.length() < 0.1:
		dir = (target.global_position - global_position) * Vector3(1, 0, 1)     # turn to shoot when standing still
	elif _rmb and dir.length() < 0.1:
		dir = -_pivot.global_basis.z * Vector3(1, 0, 1)                         # right-button turn: face the camera way
	if dir.length() > 0.1:
		var local_dir := global_basis.inverse() * dir     # Visual's yaw is relative to the body
		var yaw := atan2(-local_dir.x, -local_dir.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, yaw, 1.0 - exp(-turn_speed * delta))
	_update_animation(delta)


## Sprinting: Ctrl held, running (not walking), in a sanctuary.
func sprinting() -> bool:
	return not ChatBox.typing and Input.is_action_pressed("sprint") and not Input.is_action_pressed("walk") 		and is_inside_tree() and Outpost42City.in_sanctuary(get_tree())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mount") and not event.is_echo() and not ChatBox.typing:
		Mount.toggle(self)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("auto_run") and not event.is_echo() and not ChatBox.typing and not _dead:
		auto_run = not auto_run
		if auto_run and seat and not seat_locked:
			stop_emote()                                 # (stands up and runs)
		get_viewport().set_input_as_handled()


func _update_animation(delta: float) -> void:
	var ground := Vector2(velocity.x, velocity.z).length()
	if Mount.is_mounted(self):
		ground = 0.0                   # (riding: stood on the deck, holding the bars -- the bike does the moving)
	anim_ground_speed = ground
	anim_run_blend = clampf(inverse_lerp(walk_speed, run_speed, ground), 0.0, 1.0)
	anim_grounded = is_on_floor()
	anim_vertical_speed = velocity.y
	anim_air_time = 0.0 if anim_grounded else anim_air_time + delta
	if anim_grounded and ground > 0.6:              # footsteps: one per stride (CombatJuice / Sfx)
		_stride += ground * delta
		if _stride >= lerpf(STRIDE_WALK, STRIDE_RUN, anim_run_blend):
			_stride = 0.0
			CombatJuice.footstep(self)
	else:
		_stride = 0.7
	# stride matching: play the clips as fast as the body actually moves
	_anim.set("parameters/loco/Walk/speed/scale", clampf(ground / walk_clip_speed, 0.6, 1.8))
	_anim.set("parameters/loco/Run/speed/scale", clampf(ground / run_clip_speed, 0.6, 1.8))
	var in_combat := abilities != null and (abilities.auto_attack_enabled or _since_combat < 5.0)
	var combat_now := float(_anim.get("parameters/loco/Idle/combat/blend_amount"))
	_anim.set("parameters/loco/Idle/combat/blend_amount", move_toward(combat_now, 1.0 if in_combat else 0.0, delta * 3.0))
	_update_rifle(delta, in_combat, combat_now)
	# the emote layer: in while a clip emote plays, out after
	if emote != "" and emote != "gather" and abilities and abilities.is_casting():
		stop_emote()
	if _emote_left > 0.0:
		_emote_left -= delta
		if _emote_left <= 0.0:
			stop_emote()
	if emote == "fishing" and _fish_hold_left > 0.0:
		_fish_hold_left -= delta
		if _fish_hold_left <= 0.0:
			_play_emote_clip(FISH_HOLD_CLIP)            # (the cast / the strike done: the rod held out)
	var clip_on := emote != "" and _emote_pose == null
	_emote_blend = move_toward(_emote_blend, 1.0 if clip_on else 0.0, delta * 5.0)
	_anim.set(&"parameters/emote/blend_amount", _emote_blend)
	var posture := PostureModifier.of(_visual.get_node_or_null(^"Model"))
	if posture:
		posture.set_target(SEATED_POSTURE if seat else PostureModifier.POSED if emote != "" \
			else PostureModifier.COMBAT if in_combat else 1.0)


## Plays an emote (Chat's /wave /sit /dance /cheer /point; `variant` picks a dance, 1-based, 0 = any). Returns false
## when it can't (dead, in the air, casting, an unknown emote).
func play_emote(id: String, variant := 0) -> bool:
	if is_dead() or not is_on_floor() or (abilities and abilities.is_casting()) or not id in Chat.EMOTES:
		return false
	stop_emote()
	var sk := _skeleton()
	match id:
		"sit":
			if sk == null:
				return false
			var near := Sittable.nearest_free(get_tree(), global_position, SIT_REACH)
			if near:
				return sit_on(near)                  # a free seat close by: walk over and sit on it
			var sit := SitPoseModifier.new()       # the cantina patrons' pose, on the floor: legs out in front
			sit.hip_height = 0.13
			sit.hip_back = 0.0
			sit.thigh_angle_deg = 85.0
			sit.knee_angle_deg = 12.0
			sit.anchor = _visual
			_emote_pose = sit
		"cheer", "dance":
			var dances := dance_clips()
			if id == "dance" and not dances.is_empty():
				var pick := variant - 1 if variant >= 1 and variant <= dances.size() else randi() % dances.size()
				_play_emote_clip(dances[pick])
			elif sk == null:
				return false
			else:
				var pose := EmotePoseModifier.new()
				pose.mode = id
				_emote_pose = pose
		_:
			var spec: Array = EMOTE_CLIPS[id]
			if not _anim.has_animation(spec[0]):
				return false
			_play_emote_clip(spec[0])
			_emote_left = float(spec[1]) if float(spec[1]) > 0.0 else _anim.get_animation(spec[0]).length
	if _emote_pose:
		_emote_pose.name = "EmotePose"
		sk.add_child(_emote_pose)
	emote = id
	return true


## Ends the emote playing (moving, jumping, a cast, dying); off a seat, standing up in front of it.
func stop_emote() -> void:
	if seat:
		var s := seat
		seat = null
		if is_instance_valid(s):
			s.release(self)
			global_position = _floor_below(s.stand_point())
		velocity = Vector3.ZERO
	emote = ""
	_emote_left = 0.0
	if _emote_pose and is_instance_valid(_emote_pose):
		if _emote_pose.get_parent():
			_emote_pose.get_parent().remove_child(_emote_pose)     # (so the next one gets the name now)
		_emote_pose.queue_free()
	_emote_pose = null


## Sits on `s`: straight down when standing at it, else walks over first (_walk_to_seat). False if it's taken or
## the player can't (dead, in the air, casting).
func sit_on(s: Sittable) -> bool:
	if is_dead() or s == null or not is_on_floor() or (abilities and abilities.is_casting()):
		return false
	if not s.is_free() and s.occupant != self:
		QuestLog.instance().notify.emit("Someone is already sitting there.", "system")
		return false
	if seat == s:
		return true
	stop_emote()
	abilities.stop_auto_attack()
	if Interaction.flat_distance(self, s) > s.interact_range + 0.2 and _flat(global_position, s.stand_point()) > SEAT_REACH:
		_walk_seat = s
		_walk_time = WALK_TO_SEAT_TIME
		return true
	return _sit_now(s)


## Stands up off the seat (F on it again, or moving / jumping).
func stand_up() -> void:
	if seat:
		stop_emote()


## The chair pose on `s`: hips on the seat, facing its way; the body held there until standing up.
func _sit_now(s: Sittable) -> bool:
	_walk_seat = null
	var sk := _skeleton()
	if sk == null or not s.take(self):
		return false
	seat = s
	global_position = _floor_below(s.global_position) if not s.has_meta(&"carried") else s.global_position + Vector3.DOWN * 0.45
	_seat_offset = global_position - s.global_position
	velocity = Vector3.ZERO
	_visual.global_rotation.y = s.global_rotation.y
	var sit := SitPoseModifier.new()               # the seated patrons' pose
	sit.anchor = s
	_emote_pose = sit
	_emote_pose.name = "EmotePose"
	sk.add_child(_emote_pose)
	emote = "sit"
	return true


## Walking to the seat being sat on: the direction to its stand point; sits on arrival. Gives up after
## WALK_TO_SEAT_TIME (sitting anyway if it got close: the seat snaps into place).
func _walk_to_seat(delta: float) -> Vector3:
	var s := _walk_seat
	_walk_time -= delta
	var to := s.stand_point() - global_position
	to.y = 0.0
	if to.length() <= SEAT_REACH or (_walk_time <= 0.0 and to.length() < 2.0):
		_sit_now(s)
		return Vector3.ZERO
	if _walk_time <= 0.0:
		_walk_seat = null
		QuestLog.instance().notify.emit("You can't reach that seat.", "system")
		return Vector3.ZERO
	return to.normalized()


## The floor straight under `p` (p itself if there's none): standing spots by a seat.
func _floor_below(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 3.0, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else p


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The dance clips (the "social" library's, sorted), "social/<name>" each.
func dance_clips() -> Array[StringName]:
	var out: Array[StringName] = []
	if _anim.has_animation_library(&"social"):
		var names := _anim.get_animation_library(&"social").get_animation_list()
		names.sort()
		for n in names:
			if String(n).to_lower().begins_with("dance"):
				out.append(StringName("social/" + String(n)))
	return out


func _play_emote_clip(clip: StringName) -> void:
	var root := _anim.tree_root as AnimationNodeBlendTree
	(root.get_node(&"emote_clip") as AnimationNodeAnimation).animation = clip
	_anim.set(&"parameters/emote_seek/seek_request", 0.0)


# ------------------------------------------------------------------ gathering (Gatherable)
## Gathers `g` (right-click / F on it): walks over if it's out of reach, then kneels to it with its cast bar
## ("Gathering...": moving or taking damage interrupts). False when it can't (not needed, dead, busy).
func gather(g: Gatherable) -> bool:
	if is_dead() or g == null or not is_instance_valid(g):
		return false
	if not g.can_interact():
		QuestLog.instance().notify.emit(g.refusal(), "system")
		return false
	if FishingSpot.active() or (abilities and abilities.is_casting()):
		return false
	stop_emote()
	abilities.stop_auto_attack()
	if _flat(global_position, g.global_position) > GATHER_REACH:
		_walk_gather = g
		_walk_time = WALK_TO_GATHER_TIME
		return true
	return _gather_now(g)


func _walk_to_gather(delta: float) -> Vector3:
	var g := _walk_gather
	_walk_time -= delta
	var to := g.global_position - global_position
	to.y = 0.0
	if to.length() <= GATHER_REACH * 0.85:
		_walk_gather = null
		_gather_now(g)
		return Vector3.ZERO
	if _walk_time <= 0.0 or not g.can_interact():
		_walk_gather = null
		if _walk_time <= 0.0:
			QuestLog.instance().notify.emit("You can't reach that.", "system")
		return Vector3.ZERO
	return to.normalized()


func _gather_now(g: Gatherable) -> bool:
	velocity.x = 0.0
	velocity.z = 0.0
	face_point(g.global_position)
	_gathering = g
	emote = "gather"
	_play_emote_clip(GATHER_CLIP)
	_gather_cast = abilities.start_action(g.verb(), g.cast_seconds())
	return true


## Is the player gathering now (the cast running)?
func is_gathering() -> bool:
	return _gathering != null and abilities.is_casting() and abilities.active_cast.get("ability") == _gather_cast


func _on_gather_cast_done(a: Ability, finished: bool) -> void:
	if a == null or a != _gather_cast:
		return
	var g := _gathering
	_gathering = null
	_gather_cast = null
	if emote == "gather":
		stop_emote()
	if finished and g and is_instance_valid(g):
		g.complete()


## The gather hand while the cursor is over something you can gather (else the normal arrow).
func _hover_cursor(pos: Vector2) -> void:
	var picked := Targeting.instance().pick_any(_camera, pos)
	var on := picked is Gatherable and (picked as Gatherable).can_interact()
	if on == _gather_cursor_on:
		return
	_gather_cursor_on = on
	if on and ResourceLoader.exists(GATHER_CURSOR):
		Input.set_custom_mouse_cursor(load(GATHER_CURSOR), Input.CURSOR_ARROW, Vector2(15, 2))
	else:
		Input.set_custom_mouse_cursor(null)


## Is the gather cursor showing (tests)?
func gather_cursor_on() -> bool:
	return _gather_cursor_on


# ------------------------------------------------------------------ fishing (FishingSpot)
## The rod (an equipped Tool with a gear model) in the hand instead of the weapon, until release_rod().
func hold_rod(rod_item: Item) -> void:
	release_rod()
	var model := _visual.get_node_or_null(^"Model") as Node3D
	if model == null or rod_item == null or not GearCatalog.has_model(rod_item.gear_id):
		return
	for old in model.find_children("Held_*", "", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	_hand = null
	_rod = GearCatalog.attach(model, rod_item.gear_id, GearCatalog.tier_for_rarity(rod_item.rarity))


## Puts the rod away: the weapon back in the hand.
func release_rod() -> void:
	if _rod and is_instance_valid(_rod):
		_rod.get_parent().remove_child(_rod)
		_rod.queue_free()
		_rod = null
		_refresh_held()
	_rod = null


func holding_rod() -> bool:
	return _rod != null and is_instance_valid(_rod)


## Where the fishing line leaves: the held rod's Socket_Tip, else above the right hand.
func rod_tip() -> Vector3:
	if holding_rod():
		var tip := _rod.find_child("Socket_Tip", true, false) as Node3D
		if tip:
			return tip.global_position
	return global_position + Vector3.UP * 1.5 + (-_visual.global_basis.z) * 0.6


## Turns the body to face `p` (standing still: the cast faces the water).
func face_point(p: Vector3) -> void:
	var d := (p - global_position) * Vector3(1, 0, 1)
	if d.length() < 0.01:
		return
	var local_dir := global_basis.inverse() * d
	_visual.rotation.y = atan2(-local_dir.x, -local_dir.z)


## The fishing body (placeholders until fishing clips are added): "cast" (a swing, then the rod held out), "wait" /
## "reel" (held out), "hook" (a strike, then held out), "" (done).
func fishing_pose(phase: String) -> void:
	if phase == "":
		if emote == "fishing":
			stop_emote()
		return
	if is_dead():
		return
	if emote != "fishing":
		stop_emote()
		emote = "fishing"
	var clip := {"cast": &"Sword_Slash", "hook": &"Interact"}.get(phase, FISH_HOLD_CLIP) as StringName
	if not _anim.has_animation(clip):
		clip = FISH_HOLD_CLIP
	_play_emote_clip(clip)
	_fish_hold_left = _anim.get_animation(clip).length * 0.85 if clip != FISH_HOLD_CLIP and _anim.has_animation(clip) else 0.0


func _skeleton() -> Skeleton3D:
	var model := _visual.get_node_or_null(^"Model") as Node3D
	return model.get_node_or_null(^"%GeneralSkeleton") as Skeleton3D if model else null


## The scene's AnimationTree is saved with the shared clip library; the body version in use may have its own (the v6
## bodies: CharacterCatalog.animation_library()), with the same clip names, so the tree plays it as it is.
func _setup_body_clips() -> void:
	var lib := CharacterCatalog.animation_library()
	if _anim.has_animation_library(&"") and _anim.get_animation_library(&"") != lib:
		_anim.remove_animation_library(&"")
		_anim.add_animation_library(&"", lib)


## Adds the "social" library (Mixamo dances baked by tools/import_mixamo_clips.gd) when there is one.
func _setup_social_clips() -> void:
	var path := CharacterCatalog.social_library_path()
	if not _anim.has_animation_library(&"social") and path != "":
		_anim.add_animation_library(&"social", load(path))


## Adds the "air" library the Jump / Fall / Land states play from.
func _setup_air_clips() -> void:
	var player: AnimationMixer = _anim
	if player.has_animation_library(&"air"):
		return
	var lib := air_library
	if lib == null:
		# Placeholders until Mixamo clips are retargeted: short holds of the Idle pose.
		lib = AnimationLibrary.new()
		var idle := player.get_animation(&"Idle")
		for spec in [[&"Jump", 0.35, Animation.LOOP_NONE], [&"Falling_Idle", idle.length, Animation.LOOP_LINEAR],
				[&"Falling_To_Landing", 0.2, Animation.LOOP_NONE]]:
			var a := idle.duplicate() as Animation
			a.length = spec[1]
			a.loop_mode = spec[2]
			a.set_meta(&"placeholder", true)
			lib.add_animation(spec[0], a)
		print("[player] Jump/Fall/Land use Idle placeholders (no Mixamo air clips yet)")
	player.add_animation_library(&"air", lib)


## Lifts the body onto ledges up to step_height (door thresholds, pad rim, kerbs).
func _try_step_up(delta: float) -> void:
	if not is_on_floor():
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length() < 0.0001 or not test_move(global_transform, motion):
		return
	var up := Vector3.UP * step_height
	if test_move(global_transform, up):
		return
	var raised := global_transform.translated(up)
	if test_move(raised, motion):
		return
	global_position += up
