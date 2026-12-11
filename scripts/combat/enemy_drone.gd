class_name EnemyDrone
extends CharacterBody3D
## A hostile mob: the drones, and (locomotion "ground") the Brood and frontier wildlife; CinderRat builds a human on
## the same AI. WoW-style:
##   IDLE      wander near the spawn point. Aggro when the player is within aggro_range() -- the type's aggro_radius
##             scaled by the level gap (smaller against higher-level players, a few metres for gray mobs) -- AND in
##             line of sight (no aggro through walls). Pulling one alerts idle neighbours within social_aggro_radius
##             that can see it, and its camp mates within camp_pull_radius
##   AGGRO     fight the target the threat table picks; the current target keeps it until someone else has 110% of its
##             threat (in melee reach) / 130% (further away), as in WoW.
##             melee  ("melee") each takes a free slot on a ring round the target at attack range (EnemyDrone._rings:
##                    slots relaxed apart so bodies never overlap, kept from frame to frame so nobody shuffles; a
##                    crowded ring spills onto an outer one), walks there and swings from it
##             ranged ("ranged_kiter") holds a spot at about preferred_range with line of sight; picks a new one when
##                    the target gets out of the band or out of sight, spots kept clear of the others'
##             attacks only in range, facing the target (turning is smooth and rate-limited) and planted: a wind-up
##             (the Attack clip, played no longer than the swing timer) and the damage on the clip's impact frame
##             (attack_impact, the fraction of the clip where the blow is fully extended; drones: DRONE_WINDUP with a
##             lunge / charge); shots leave from the muzzle (drone guns, the Rat's weapon socket, muzzle_bone).
##             Casters (data cast: name, time) show a cast bar over their head and in the target frame first;
##             interrupt_cast() (an `interrupts` ability, a freeze) stops it and locks them out for a moment
##   RETURNING evade: past leash_range, or when the target can't be reached (no path for UNREACHABLE_TIME, or stuck
##             STUCK_LIMIT checks running): threat wiped, healed to full, immune ("Evade"), runs home, no re-aggro
##             until it's there; if stuck on the way it's put back at its spawn
##   DEAD      sparks, the model drops (drones: a tumbling wreck; ground creatures play Death where they stand),
##             kill credit; the body becomes a LootCorpse (stays lootable, LootCorpse.LOOT_LINGER)
## Movement: its own navmesh path queries + waypoint following (all mobs share QUERIES_PER_FRAME; a NavigationAgent3D
## per mob cost ~2 ms a query on the Ashen Reaches mesh), steering with arrival slow-down, acceleration limits and
## avoidance of the other mobs and the player (looks ahead and steps round them; pushes apart only on contact), so
## nothing jitters, stacks or shoves. Mobs pass through the player physically (a collision exception): they never
## body-block or push it. Drones hover at hover_height, bob, and strafe a little round their spot while fighting.
## Collision: layer ENEMY_LAYER (picked by Targeting), mask = world only.
## Control effects: apply_slow() (the stronger slow wins, refreshes), apply_root() (can't move, still attacks),
## apply_freeze() (can't move or attack; cancels a swing or cast); a blue chill tint shows while any is on.
## Holo-Decoy: ignore_target() keeps the player off this mob's aggro list for a few seconds after drop_aggro_on().
## Dungeon hooks (The Underdeep, scripts/world/underdeep.gd): `held` hands the mob to a script (a boss fight, a burrowed
## Lurker) -- its own AI stands aside, steer_to() / face_point() move it; nav_map_rid (the dungeon's own navigation
## map), loot_roll (a boss's themed table instead of LootGenerator.roll), scale_stats() (party size), `immune`
## (burrowed: no damage, not targetable), behavior "inert" (an egg sac: never moves or attacks), and the elite
## mechanic's incoming() (a Carapace Guard's frontal block). Elites and bosses wear a silver / gold tag and bar frame.

signal died(drone: EnemyDrone)
## A blow / shot landed (or whiffed: target out of reach at the impact). info: clip (the attack clip's position at
## the impact, s; -1 without a clip), impact (where the impact frame is, s), windup (s from the swing's start).
signal struck(target: Node, info: Dictionary)

enum State { IDLE, AGGRO, RETURNING, DEAD }

const ENEMY_LAYER := 4
const WORLD_LAYER := 1
const WANDER_SPEED_FACTOR := 0.35
const WANDER_ARRIVE := 0.6
## Turning: radians per second for a 0.5 m body (bigger bodies turn slower), and the cone it must face to attack.
const TURN_RATE := 7.0
const FACE_CONE := 0.5
const FLASH_TIME := 0.12
const INITIAL_AGGRO_THREAT := 1.0
## Elites and bosses shake off roots and freezes this much faster (their durations scale by it).
const ELITE_CONTROL := 0.5
## Idle drones further than this from the player stop thinking / animating (checked twice a second) and further than
## HIDE_DISTANCE aren't drawn: with camps all over the Ashen Reaches most of them are out of sight at any time.
const DORMANT_DISTANCE := 110.0
const HIDE_DISTANCE := 170.0
## A chasing drone re-paths when its target has moved this far (each query searches the zone navmesh).
const REPATH_DISTANCE := 2.0
const QUERIES_PER_FRAME := 2
const WAYPOINT_REACHED := 0.8
const PATH_SEARCH_MAX_POLYGONS := 2048     # chase scale: drones leash at ~40 m
const PATH_SEARCH_MAX_DISTANCE := 120.0
const ANIM_BLEND := 0.18
## Steering: close enough to a spot to stand, acceleration (m/s^2), and the gap kept between bodies.
const ARRIVE := 0.2
const ACCEL := 16.0
const BODY_GAP := 0.3
## Extra room (m, between bodies) a mob leaves when it steps round another mob on its way somewhere.
const PASS_BERTH := 0.45
## The player's body (its capsule) for rings and avoidance.
const TARGET_RADIUS := 0.4
## Melee rings: rebuilt every RING_TICKS physics ticks; a mob more than SLOT_SLACK from its slot (or touching another)
## walks on before it swings (after SLOT_PATIENCE seconds it swings from where it is, if it's in reach).
const RING_TICKS := 15
const SLOT_SLACK := 0.35
const SLOT_PATIENCE := 2.5
## Drones: the wind-up before a shot / ram lands, and the sideways strafe round their spot (m, rad/s).
const DRONE_WINDUP := 0.4
const STRAFE := 0.35
const STRAFE_RATE := 1.3
## The Attack clip plays at most this share of the swing timer.
const SWING_SHARE := 0.9
## Ranged spots: the band held (fractions of preferred_range / attack_range) and how long a spot is tried.
const BAND_NEAR := 0.45
const BAND_FAR := 0.95
const SPOT_TIME := 3.0
## Evade: path ends this far (flat m) from the target = unreachable; for this long = evade. Stuck = moved less than
## STUCK_MOVE in a STUCK_CHECK while trying to move, STUCK_LIMIT times running.
const UNREACHABLE_GAP := 2.0
const UNREACHABLE_TIME := 3.0
const STUCK_CHECK := 1.0
const STUCK_MOVE := 0.25
const STUCK_LIMIT := 3
const EVADE_SPEED := 1.4
const EVADE_TIMEOUT := 25.0
## WoW's threat rule: take a new target only past this share of the current one's threat.
const THREAT_SWITCH_MELEE := 1.1
const THREAT_SWITCH_RANGED := 1.3
## Aggro radius per level of difference (fraction of the type's radius), and its limits.
const AGGRO_PER_LEVEL := 0.06
const AGGRO_MIN := 0.3
const AGGRO_MAX := 1.6
## After an interrupt: no swing or cast for this long.
const INTERRUPT_LOCKOUT := 3.0
const CAST_COLOR := Color(1.0, 0.72, 0.2)

static var _query_frame := -1
static var _queries_left := 0
## Melee rings: target instance id -> {"tick", "angles": {mob id: rad}, "radii": {mob id: m}}
static var _rings := {}

@export var enemy_type := "sentry_drone"
## 0 = the type's default level.
@export var level := 0

var enemy_name := "Drone"
var max_health := 30.0
var health := 30.0
var attack_damage := 5.0
var move_speed := 2.0
var attack_range := 3.0
var attack_interval := 1.0
## Where the blow lands in the Attack clip (fraction of its length).
var attack_impact := 0.5
## Casters: {"name", "time"} -- the attack is a cast first (cast bar, interruptible).
var cast: Dictionary = {}
## "physical" (claws, rams: Armor reduces it) or "energy" (laser / acid shots); data damage_type, else by behavior.
var damage_type := "physical"
var preferred_range := 0.0
var aggro_radius := 10.0
var leash_range := 30.0
var behavior := "melee"
## Tougher than its level (data elite): x2 kill XP.
var elite := false
## The EnemySpawnPoint that keeps it (its camp: pulling one pulls the idle camp mates within camp_pull_radius).
var camp: Node
## A bounty elite's signature move (data mechanic; scripts/combat/elite_mechanic.gd), else null.
var elite_mechanic: EliteMechanic
var credit_reward_min := 1
var credit_reward_max := 3
var hover_height := 1.5
## Centre of the body (collision sphere, aim point, nameplate base) above the node's origin.
var body_height := 1.5
var ground := false
var projectile_color := Color(1.0, 0.7, 0.2)
## Ground creatures' death spray (Brood ichor; the Cinder Rats bleed).
var ichor_color := Color(0.65, 0.95, 0.25)

var state := State.IDLE
var spawn_position := Vector3.ZERO
## Idle wandering around spawn_position (0 = enemy_types.json wander_radius); set before adding to the tree.
var wander_radius := 0.0
## target instance id -> threat (single player today; ready for allies / party)
var threat_table: Dictionary = {}
## Who it may notice by sight (proximity aggro); invalid = anyone. A dungeon boss only notices someone inside its room
## (BossEncounter.inside). Being hit always pulls.
var aggro_gate: Callable
## Never evades for being stuck or cut off (a dungeon boss in its sealed arena: BossEncounter sets it; its leash and
## the encounter's wipe check still apply).
var no_stuck_evade := false
## A script drives it (a boss fight, a burrow): its own AI stands aside (still animated, still controlled).
var held := false
## Takes no damage and can't be targeted (a burrowed Lurker, a boss under the floor).
var immune := false
## The navigation map it paths on (a dungeon's own); invalid = NavTiles / the world's.
var nav_map_rid := RID()
## Rolls the corpse's loot instead of LootGenerator.roll(enemy_type, level) (a boss's themed table): -> {credits, items}.
var loot_roll := Callable()
## Turn rate (rad/s) before the size slow-down: a Carapace Guard turns slowly, so its flank can be found.
var turn_rate := TURN_RATE

var _model: Node3D
var _optic: Node3D
var _spin: Node3D
## The turret (data parts "aim") that pitches to the target; its glowing muzzles ("aim_extra") ride on it (rig_turret).
var _aim: Array[Node3D] = []
var _muzzle: Node3D
## Ground creatures: the skeleton and the bone shots leave from (data muzzle_bone).
var _skeleton: Skeleton3D
var _muzzle_bone := -1
## Current navigation path (world points) and the waypoint being flown to.
var nav_path := PackedVector3Array()
var _path_index := 0
var _query := NavigationPathQueryParameters3D.new()
var _query_result := NavigationPathQueryResult3D.new()
var _nameplate: Label3D
var _bar_bg: MeshInstance3D
var _bar_fill: MeshInstance3D
var _cast_bg: MeshInstance3D
var _cast_fill: MeshInstance3D
var _cast_label: Label3D
var _ring: MeshInstance3D
var _elite_tag: Label3D
var _bar_trim: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []
var _wander_target := Vector3.ZERO
var _wander_timer := 0.0
var _flash_timer := 0.0
var _t := 0.0
var _dormant := false
var _dormant_check := 0.0
var _bob_phase := 0.0
var _last_path_target := Vector3.INF
var _killer: Node = null
var _anim: AnimationPlayer
var _anim_lock := 0.0
# control effects (seconds left) and the active slow's strength
var _slow_timer := 0.0
var _slow_amount := 0.0
var _root_timer := 0.0
var _freeze_timer := 0.0
## Asleep (Neural Jolt, Sedate): like frozen, but any damage wakes it.
var _sleep_timer := 0.0
## Player debuffs by name: {"weaken", "attack_slow", "vulnerability", "time"} (Intimidating Roar, Shockwave, Mark Target).
var _debuffs: Dictionary = {}
## data/enemy_types.json category ("drone", "brood", "wildlife", "cinder_rat"; creature_type() groups them).
var category := "drone"
## A venomous bite: {"damage", "interval", "duration", "kind"} (data poison), else empty.
var poison: Dictionary = {}
var _chill_mat: StandardMaterial3D
## instance id -> seconds this drone won't aggro on that node (Holo-Decoy)
var _ignore: Dictionary = {}
## The target being fought (sticky: see THREAT_SWITCH_*).
var _target_id := 0
var _player_excepted := false
# the swing: cooldown left, winding up (impact pending), the clip time of the impact, a fallback timer
var _swing_cd := 0.0
var _winding := false
var _impact_clip := -1.0
var _impact_left := 0.0
var _windup_t := 0.0
var _strike_target: Node3D
# the cast in progress
var _casting := false
var _cast_elapsed := 0.0
var _cast_flash := 0.0
var _cast_target: Node3D
# drone lunge / recoil (model z offset) and the charge glow
var _lunge := 0.0
var _jolt := 0.0                      # flyers' hit-react (1 at the hit, decays)
var _jolt_side := 1.0
# melee: time spent in reach but away from the slot
var _off_slot := 0.0
# ranged: the spot held, and how long it's still tried
var _spot := Vector3.INF
var _spot_timer := 0.0
var _anchor := Vector3.INF
## Directions away from the bodies touching this one (this frame's avoidance).
var _contacts: Array[Vector3] = []
# reach / stuck bookkeeping
var _path_gap := 0.0
var _unreachable := 0.0
var _stuck_clock := 0.0
var _stuck_from := Vector3.ZERO
var _stuck_count := 0
var _evade_time := 0.0


func _ready() -> void:
	Telegraph.keep_off(self)                          # (ground telegraphs paint the floor under it, not its legs)
	var data := EnemyTypes.get_enemy_data(enemy_type)
	var scaling: Dictionary = EnemyTypes.get_value("level_scaling", {})
	enemy_name = String(data.get("display_name", "Drone"))
	max_health = float(data.get("max_health", 30.0))
	attack_damage = float(data.get("damage", 5.0))
	move_speed = float(data.get("move_speed", 2.0))
	attack_range = float(data.get("attack_range", 3.0))
	attack_interval = float(data.get("attack_interval", 1.0))
	attack_impact = float(data.get("attack_impact", attack_impact))
	cast = data.get("cast", {})
	preferred_range = float(data.get("preferred_range", attack_range * 0.6))
	aggro_radius = float(data.get("aggro_radius", 10.0))
	leash_range = float(data.get("leash_range", 30.0))
	behavior = String(data.get("behavior", "melee"))
	damage_type = String(data.get("damage_type", "physical" if behavior == "melee" else "energy"))
	elite = bool(data.get("elite", false)) or bool(data.get("boss", false))
	credit_reward_min = int(data.get("credit_reward_min", 1))
	credit_reward_max = int(data.get("credit_reward_max", 3))
	category = String(data.get("category", "drone"))
	poison = data.get("poison", {})
	hover_height = float(data.get("hover_height", 1.5))
	ground = String(data.get("locomotion", "hover")) in ["ground", "humanoid"]
	body_height = float(data.get("body_height", hover_height)) * float(data.get("scale", 1.0))
	if ground:
		hover_height = 0.0       # stands on whatever is below
	var pc: Array = data.get("projectile_color", [])
	if pc.size() == 3:
		projectile_color = Color(pc[0], pc[1], pc[2])
	if level <= 0:
		level = int(data.get("level", 1))
	max_health *= 1.0 + (level - 1) * (float(scaling.get("health", 0.15)) + (float(scaling.get("elite_health", 0.0)) if elite else 0.0))
	attack_damage *= 1.0 + (level - 1) * float(scaling.get("damage", 0.1))
	health = max_health
	spawn_position = global_position
	_wander_target = spawn_position
	_bob_phase = randf() * TAU

	collision_layer = ENEMY_LAYER
	collision_mask = WORLD_LAYER
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _body_radius()
	cs.shape = sphere
	# (kept clear of the ground: a sphere dipping into a dune slope makes move_and_slide deflect it sideways)
	cs.position.y = maxf(body_height, sphere.radius + 0.25)
	add_child(cs)

	_model = _build_model(data)
	_model.name = "Model"
	add_child(_model)
	var parts: Dictionary = data.get("parts", {})
	_optic = _model.find_child(String(parts.get("optic", "-")), true, false) as Node3D
	_spin = _model.find_child(String(parts.get("spin", "-")), true, false) as Node3D
	var turret := rig_turret(_model, parts)
	if turret:
		_aim.append(turret)
		_muzzle = _model.find_child(String(parts.get("aim_extra", "-")), true, false) as Node3D
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_skeleton = skeletons[0]
		_muzzle_bone = _skeleton.find_bone(String(data.get("muzzle_bone", "-")))
	if ground:
		var players := _model.find_children("*", "AnimationPlayer", true, false)
		if _anim == null and not players.is_empty():
			_anim = players[0]
		if _anim:
			# the clips advance with the AI (physics ticks): the impact frame is read off the playing clip
			_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
			for clip in ["Idle", "Walk", "Run"]:
				if _anim.has_animation(clip):
					_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			for clip in ["Attack", "Hit", "Death"]:
				if _anim.has_animation(clip):
					_anim.get_animation(clip).loop_mode = Animation.LOOP_NONE
			if _anim.has_animation("Idle"):
				_anim.play("Idle")
				_anim.seek(randf() * _anim.current_animation_length, true)
	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.albedo_color = Color(1, 1, 1, 0.55)
	_chill_mat = _flash_mat.duplicate() as StandardMaterial3D
	_chill_mat.albedo_color = Color(0.45, 0.75, 1.0, 0.35)

	_query.path_search_max_polygons = PATH_SEARCH_MAX_POLYGONS
	_query.path_search_max_distance = PATH_SEARCH_MAX_DISTANCE

	_build_nameplate(sphere.radius)
	add_to_group(&"enemies")
	if data.get("mechanic") is Dictionary:
		elite_mechanic = EliteMechanic.new()
		elite_mechanic.setup(self, data["mechanic"])
		add_child(elite_mechanic)
	_pick_new_wander_target()
	Targeting.instance().target_changed.connect(_on_target_changed)


## The type's model (data scene, scaled by data scale; data model "egg_sac": built in code). CinderRat builds a human
## instead (and sets _anim).
func _build_model(data: Dictionary) -> Node3D:
	if String(data.get("model", "")) == "egg_sac":
		return BroodMatronFight.egg_sac_model()          # (no glb: built in code)
	var model := (load(String(data.get("scene", ""))) as PackedScene).instantiate() as Node3D
	model.scale *= float(data.get("scale", 1.0))
	return model


func is_dead() -> bool:
	return state == State.DEAD


## Running home after a leash / reset: immune, no aggro.
func is_evading() -> bool:
	return state == State.RETURNING


## Where shots should aim (body centre).
func aim_point() -> Vector3:
	return global_position + Vector3.UP * (body_height + (_model.position.y if _model and not ground else 0.0))


func get_health_fraction() -> float:
	return health / max_health


# ------------------------------------------------------------------ per-frame

## The navigation map it queries: its home tile's (NavTiles: a small map, so its path / closest-point look-ups don't
## scan the whole zone's mesh), the world's until that's built.
func nav_map() -> RID:
	if nav_map_rid.is_valid():
		return nav_map_rid
	return NavTiles.map_for(spawn_position, get_world_3d().navigation_map)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if not _player_excepted:
		var p := get_tree().get_first_node_in_group(&"player") as PhysicsBody3D
		if p:
			add_collision_exception_with(p)      # mobs never body-block or push the player
			_player_excepted = true
	_tick_control(delta)
	if state == State.IDLE:
		_dormant_check -= delta
		if _dormant_check <= 0.0:
			_dormant_check = randf_range(0.4, 0.6)
			var player := get_tree().get_first_node_in_group(&"player") as Node3D
			var d := global_position.distance_to(player.global_position) if player else 0.0
			var was_dormant := _dormant
			_dormant = d > DORMANT_DISTANCE
			visible = d < HIDE_DISTANCE
			if _anim and _dormant != was_dormant:
				_anim.active = not _dormant      # far-off creatures don't pose their skeletons either
		if _dormant:
			return
	elif _dormant:
		_dormant = false
		visible = true
		if _anim:
			_anim.active = true
	_t += delta
	if held:
		_tick_swing_clock(delta)
		_animate(delta)
		return
	match state:
		State.IDLE:
			_process_idle(delta)
		State.AGGRO:
			_process_aggro(delta)
		State.RETURNING:
			_process_returning(delta)
	_animate(delta)


## While held: the swing timer still runs down (a script may let it swing: try_attack()).
func _tick_swing_clock(delta: float) -> void:
	if state == State.AGGRO:
		var target := _get_attack_target()
		if target:
			_tick_swing(delta, target)


func _process_idle(delta: float) -> void:
	if behavior == "inert":
		return
	var target := _find_aggro_target()
	if target:
		_enter_aggro(target)
		return
	_wander_timer -= delta
	if _wander_timer <= 0.0 or _flat(global_position, _wander_target) < WANDER_ARRIVE:
		_pick_new_wander_target()
	if _flat(global_position, _wander_target) > WANDER_ARRIVE:
		_move_toward(_wander_target, _speed() * WANDER_SPEED_FACTOR)
	else:
		_move_toward(global_position, 0.0)


func _process_aggro(delta: float) -> void:
	var target := _get_attack_target()
	if target == null or _leashed(target):
		_enter_returning()
		return
	if elite_mechanic and elite_mechanic.busy():
		return                                  # a charge / slam drives it this frame
	if behavior == "inert":
		return
	_tick_swing(delta, target)
	if state != State.AGGRO:
		return
	if _winding or _casting:
		_move_toward(global_position, 0.0)      # planted for the swing / cast
		_face(target, delta)
		return
	_fight(delta, target)


## This frame's fighting (the swing is handled): melee ring or ranged spot. CinderRat adds fleeing, cover, Vex.
func _fight(delta: float, target: Node3D) -> void:
	if behavior == "melee":
		_fight_melee(delta, target)
	else:
		_fight_ranged(delta, target)


func _fight_melee(delta: float, target: Node3D) -> void:
	var slot := melee_slot(target)
	if not ground:
		var side := Vector3(slot.z - target.global_position.z, 0, target.global_position.x - slot.x).normalized()
		slot += side * STRAFE * sin(_t * STRAFE_RATE + _bob_phase)
	var off := _flat(global_position, slot)
	var reach := in_reach(target)
	# a slot further round the ring: walk the outer lane round the others, then step in (never through them)
	var tp := target.global_position
	var a_me := atan2(global_position.x - tp.x, global_position.z - tp.z)
	var diff := angle_difference(a_me, atan2(slot.x - tp.x, slot.z - tp.z))
	var lane := _flat(slot, tp) + _body_radius() * 2.0 + BODY_GAP
	var dest := slot
	var alone: bool = (_rings.get(target.get_instance_id(), {}) as Dictionary).get("angles", {}).size() <= 1
	if not alone and absf(diff) > 0.45 and _flat(global_position, tp) < lane + 0.3:      # (alone: nobody to go round)
		var a := a_me + clampf(diff, -0.8, 0.8)
		dest = tp + Vector3(sin(a), 0, cos(a)) * lane
	if reach and _off_slot > SLOT_PATIENCE:
		# in reach and its slot still out of the way (round the far side, or nowhere to stand): it stops walking, turns
		# to the target and swings from where it is (until the target steps out of reach)
		_move_toward(global_position, 0.0)
		_face(target, delta)
		_try_attack(target)
		_check_reach(delta, true)
		return
	if off > ARRIVE:
		_move_toward(dest, _speed(), target)
	else:
		_move_toward(global_position, 0.0)
	if off > 3.0:
		_face_moving(delta)
	else:
		_face(target, delta)
	var settled := (off <= SLOT_SLACK and not _touching()) or _speed() <= 0.0      # (rooted: it swings from where it stands)
	_off_slot = _off_slot + delta if reach and not settled else 0.0
	if reach and (settled or _off_slot > SLOT_PATIENCE):
		_try_attack(target)
	_check_reach(delta, reach)


func _fight_ranged(delta: float, target: Node3D) -> void:
	var dist := _flat(global_position, target.global_position)
	var los := has_line_of_fire(global_position, target)
	var in_band := dist <= attack_range * BAND_FAR and dist >= preferred_range * BAND_NEAR and los
	_spot_timer -= delta
	if in_band and (_spot == Vector3.INF or _flat(global_position, _spot) < 1.0 or _spot_timer <= 0.0) 			and (_anchor != Vector3.INF or not _crowded(global_position, 0.5)):
		if _spot != Vector3.INF or _anchor == Vector3.INF:
			_anchor = global_position          # good where it stands: hold here
		_spot = Vector3.INF
		if ground:
			_move_toward(global_position, 0.0)
		else:                                  # drones drift a little from side to side
			var side := Vector3(_anchor.z - target.global_position.z, 0, target.global_position.x - _anchor.x).normalized()
			_move_toward(_anchor + side * STRAFE * sin(_t * STRAFE_RATE + _bob_phase), _speed() * 0.4)
		_face(target, delta)
		_try_attack(target)
		_check_reach(delta, true)
		return
	_anchor = Vector3.INF
	if _spot == Vector3.INF or _spot_timer <= 0.0:
		_spot = pick_ranged_spot(target)
		_spot_timer = SPOT_TIME
	_move_toward(_spot, _speed())
	if _flat(global_position, _spot) < 3.0 or dist < attack_range:
		_face(target, delta)
	else:
		_face_moving(delta)
	_check_reach(delta, dist <= attack_range and los)


func _process_returning(delta: float) -> void:
	_evade_time += delta
	if _flat(global_position, spawn_position) <= WANDER_ARRIVE * 2.0:
		_move_toward(global_position, 0.0)
		_enter_idle()
		return
	if _stuck_count >= STUCK_LIMIT or _evade_time > EVADE_TIMEOUT:
		global_position = spawn_position         # wedged on the way back: put it home (WoW does)
		velocity = Vector3.ZERO
		_enter_idle()
		return
	_move_toward(spawn_position, move_speed * EVADE_SPEED)
	_face_moving(delta)


# ------------------------------------------------------------------ targets / threat

func _find_aggro_target() -> Node3D:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if _aggroes_on(player):
		return player
	if get_tree().has_group(&"companions"):          # AI companions walking with the player (/party)
		for c in get_tree().get_nodes_in_group(&"companions"):
			if _aggroes_on(c as Node3D):
				return c as Node3D
	return null


func _aggroes_on(who: Node3D) -> bool:
	if who == null or (who.has_method("is_dead") and who.is_dead()) or _ignore.has(who.get_instance_id()):
		return false
	if who.get("abilities") is AbilitySystem and (who.abilities as AbilitySystem).is_stealthed():
		return false                     # Camo Field
	if aggro_gate.is_valid() and not aggro_gate.call(who):
		return false                     # a boss: only someone in its room
	return global_position.distance_to(who.global_position) <= aggro_range(who) and has_line_of_fire(global_position, who)


## The aggro radius against `who` (WoW: about a yard less per level the player is above the mob, more per level
## below; gray mobs only notice you up close).
func aggro_range(who: Node) -> float:
	var their := int(who.stats.level) if who and "stats" in who and who.stats else level
	var f := clampf(1.0 + (level - their) * AGGRO_PER_LEVEL, AGGRO_MIN, AGGRO_MAX)
	if KillXP.is_gray(level, their):
		f = AGGRO_MIN
	return aggro_radius * f


## Who it's fighting now (null when not in a fight).
func current_target() -> Node3D:
	return _alive(_target_id) if state == State.AGGRO else null


func _get_attack_target() -> Node3D:
	var best: Node3D = null
	var best_threat := 0.0
	for id in threat_table:
		var n := _alive(id)
		if n and threat_table[id] > best_threat:
			best_threat = threat_table[id]
			best = n
	var current := _alive(_target_id) if threat_table.has(_target_id) else null
	if current and best and best != current:
		var mult := THREAT_SWITCH_MELEE if _flat(global_position, best.global_position) <= attack_range + 0.5 else THREAT_SWITCH_RANGED
		if best_threat <= float(threat_table[_target_id]) * mult:
			best = current                      # not enough to pull it off the current target
	_target_id = best.get_instance_id() if best else 0
	return best


func _alive(id: int) -> Node3D:
	if id == 0 or not is_instance_id_valid(id):
		return null
	var n := instance_from_id(id) as Node3D
	if n == null or not n.is_inside_tree() or (n.has_method("is_dead") and n.is_dead()):
		return null
	return n


func _enter_aggro(trigger: Node3D, alert_neighbors := true) -> void:
	if state == State.RETURNING or state == State.DEAD:
		return                                 # evading: nothing pulls it back until it's home
	var was := state
	state = State.AGGRO
	if was != State.AGGRO:
		_swing_cd = randf_range(0.0, 0.3)
		_unreachable = 0.0
		_stuck_count = 0
		_spot = Vector3.INF
	if trigger and not threat_table.has(trigger.get_instance_id()):
		threat_table[trigger.get_instance_id()] = INITIAL_AGGRO_THREAT
	if alert_neighbors:
		var social := float(EnemyTypes.get_value("social_aggro_radius", 8.3))
		var camp_r := float(EnemyTypes.get_value("camp_pull_radius", 22.0))
		for other in get_tree().get_nodes_in_group(&"enemies"):
			if other == self or not other is EnemyDrone or (other as EnemyDrone).state != State.IDLE:
				continue
			if (other as EnemyDrone).aggro_gate.is_valid():
				continue                      # a boss isn't pulled by its neighbours' fights
			if trigger and (other as EnemyDrone)._ignore.has(trigger.get_instance_id()):
				continue                      # still fooled by a Holo-Decoy: a camp mate's call doesn't undo it
			var dist := global_position.distance_to(other.global_position)
			var mate: bool = camp != null and is_instance_valid(camp) and (other as EnemyDrone).camp == camp
			if (mate and dist <= camp_r) or (dist <= social and _sees(other)):
				(other as EnemyDrone)._enter_aggro(trigger, false)


## Evade: threat wiped, full health, immune, home.
func _enter_returning() -> void:
	state = State.RETURNING
	_cancel_swing()
	_cancel_cast()
	threat_table.clear()
	_target_id = 0
	health = max_health
	_update_bar()
	_evade_time = 0.0
	_stuck_count = 0
	_unreachable = 0.0
	_last_path_target = Vector3.INF


func _enter_idle() -> void:
	state = State.IDLE
	health = max_health
	threat_table.clear()
	_target_id = 0
	_stuck_count = 0
	_update_bar()
	_pick_new_wander_target()


func _pick_new_wander_target() -> void:
	var r := wander_radius if wander_radius > 0.0 else float(EnemyTypes.get_value("wander_radius", 5.0))
	_wander_target = spawn_position + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
	_wander_timer = randf_range(2.0, 5.0)


## Past the leash: it (or its target) is too far from home.
func _leashed(target: Node3D) -> bool:
	return _flat(target.global_position, spawn_position) > leash_range or _flat(global_position, spawn_position) > leash_range


## Can't get at the target (no path / stuck) for too long while it can't attack: evade.
func _check_reach(delta: float, can_attack: bool) -> void:
	if can_attack:
		_unreachable = 0.0
		return
	_unreachable = _unreachable + delta if _path_gap > UNREACHABLE_GAP else 0.0
	if _unreachable > UNREACHABLE_TIME or _stuck_count >= STUCK_LIMIT:
		if no_stuck_evade:
			_stuck_count = 0                   # a boss in its sealed arena: it keeps coming (its encounter decides a wipe)
			_unreachable = 0.0
			_last_path_target = Vector3.INF
			return
		_enter_returning()


## Drops `node` from the threat table (e.g. the player died or respawned, Holo-Decoy); returns home if nobody is left.
func drop_aggro_on(node: Node) -> void:
	threat_table.erase(node.get_instance_id())
	if threat_table.is_empty() and state == State.AGGRO:
		_enter_returning()


func has_threat_on(node: Node) -> bool:
	return threat_table.has(node.get_instance_id())


## Extra threat (bonus_threat_multiplier abilities).
func add_threat(node: Node, amount: float) -> void:
	if state == State.RETURNING:
		return
	threat_table[node.get_instance_id()] = float(threat_table.get(node.get_instance_id(), 0.0)) + amount


## `node`'s threat times `factor` (Mask Signature: 0.5 halves it).
func scale_threat(node: Node, factor: float) -> void:
	var id := node.get_instance_id()
	if threat_table.has(id):
		threat_table[id] = float(threat_table[id]) * factor


## Something hit us without damage yet (a DoT's first tick is still to come): fight it.
func notice(node: Node3D) -> void:
	if state == State.DEAD or state == State.RETURNING:
		return
	_ignore.erase(node.get_instance_id())
	if not threat_table.has(node.get_instance_id()):
		threat_table[node.get_instance_id()] = INITIAL_AGGRO_THREAT
	if state != State.AGGRO:
		_enter_aggro(node)


## Won't aggro on `node` for `seconds` (Holo-Decoy: it chases the decoy instead). Hitting it again ends that.
func ignore_target(node: Node, seconds: float) -> void:
	_ignore[node.get_instance_id()] = seconds


# ------------------------------------------------------------------ line of sight

## Eye height above the feet (line-of-sight rays).
func _eye_height() -> float:
	return body_height + 0.2 if ground else body_height


## A clear line from this mob standing at `from` to `target` (nothing of the world in between)?
func has_line_of_fire(from: Vector3, target: Node3D) -> bool:
	var eye := from + Vector3.UP * _eye_height()
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP
	var skip: Array[RID] = [get_rid()]
	if target is CollisionObject3D:
		skip.append((target as CollisionObject3D).get_rid())      # (the player is on the world layer too)
	var q := PhysicsRayQueryParameters3D.create(eye, to, WORLD_LAYER, skip)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _sees(other: Node3D) -> bool:
	return has_line_of_fire(global_position, other)


# ------------------------------------------------------------------ melee rings

## Uses a slot on its target's ring (melee mobs that aren't running away).
func uses_ring() -> bool:
	return behavior == "melee"


## Close enough to hit `target`: flat distance centre to centre, and not a storey above or below.
func in_reach(target: Node3D) -> bool:
	return _flat(global_position, target.global_position) <= attack_range + 0.1 		and absf(target.global_position.y - global_position.y) <= maxf(2.0, attack_range)


## This mob's slot round `target` (world point): every melee mob fighting it gets its own, spread round the ring so
## bodies never overlap.
func melee_slot(target: Node3D) -> Vector3:
	var tid := target.get_instance_id()
	var tick := Engine.get_physics_frames()
	var ring: Dictionary = _rings.get(tid, {})
	if ring.is_empty() or tick - int(ring.tick) >= RING_TICKS or not ring.angles.has(get_instance_id()):
		ring = _build_ring(target, ring)
		_rings[tid] = ring
	var a: float = ring.angles.get(get_instance_id(), 0.0)
	var r: float = ring.radii.get(get_instance_id(), attack_range * 0.7)
	return target.global_position + Vector3(sin(a), 0, cos(a)) * r


## The slots of every melee mob on `target`: each wants the bearing it had (or comes from), at ~70% of its reach;
## neighbours closer than their bodies + BODY_GAP are relaxed apart round the ring, slots off the navmesh or behind
## something solid slide along; a crowded ring first widens to the edge of everyone's reach, and only when that's
## full do the later arrivals wait one body further out. Radii carry over from the last build (no flip-flopping
## between rows) until someone leaves.
func _build_ring(target: Node3D, old: Dictionary) -> Dictionary:
	var tp := target.global_position
	var members: Array[EnemyDrone] = []
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var m := e as EnemyDrone
		if m and m.state == State.AGGRO and m.uses_ring() and m._target_id == target.get_instance_id():
			members.append(m)
	if not members.has(self):
		members.append(self)
	members.sort_custom(func(x: EnemyDrone, y: EnemyDrone) -> bool: return x.get_instance_id() < y.get_instance_id())
	var old_angles: Dictionary = old.get("angles", {})
	var old_radii: Dictionary = old.get("radii", {}) if int(old.get("count", 0)) <= members.size() else {}
	var n := members.size()
	var ang: Array[float] = []
	var rad: Array[float] = []
	var reach: Array[float] = []
	var body: Array[float] = []
	for m in members:
		var b := m._body_radius() + (STRAFE if not m.ground else 0.0)
		var inner := TARGET_RADIUS + m._body_radius() + 0.1
		var id := m.get_instance_id()
		body.append(b)
		reach.append(maxf(m.attack_range - 0.1, inner))
		rad.append(float(old_radii[id]) if old_radii.has(id) else maxf(minf(m.attack_range * 0.7, m.attack_range - 0.15), inner))
		ang.append(float(old_angles[id]) if old_angles.has(id) else atan2(m.global_position.x - tp.x, m.global_position.z - tp.z))
	var map := nav_map()
	var nav_ready := NavigationServer3D.map_get_iteration_id(map) > 0
	var space := get_world_3d().direct_space_state
	for ring_pass in 10:
		for it in 48:
			var moved := false
			for i in n:
				for j in range(i + 1, n):
					var pi := Vector2(sin(ang[i]), cos(ang[i])) * rad[i]
					var pj := Vector2(sin(ang[j]), cos(ang[j])) * rad[j]
					var need := body[i] + body[j] + BODY_GAP
					var d := pi.distance_to(pj)
					if d >= need:
						continue
					var diff := angle_difference(ang[i], ang[j])
					var s := signf(diff) if absf(diff) > 0.0001 else 1.0
					var push := (need - d) / maxf((rad[i] + rad[j]) * 0.5, 0.1) * 0.6 + 0.002
					ang[i] -= push * s
					ang[j] += push * s
					moved = true
			if not moved:
				break
		# slots that can't be stood on (off the navmesh, behind a wall from the target) slide on round the ring
		var blocked := false
		for i in n:
			var p := tp + Vector3(sin(ang[i]), 0, cos(ang[i])) * rad[i]
			var bad := false
			if nav_ready:
				var np := NavigationServer3D.map_get_closest_point(map, p)
				bad = _flat(np, p) > 0.5 or absf(np.y - tp.y) > 1.5
			if not bad:
				var skip: Array[RID] = [members[i].get_rid()]
				if target is CollisionObject3D:
					skip.append((target as CollisionObject3D).get_rid())
				var q := PhysicsRayQueryParameters3D.create(tp + Vector3.UP * 0.6, p + Vector3.UP * 0.6, WORLD_LAYER, skip)
				bad = not space.intersect_ray(q).is_empty()
			if bad:
				ang[i] += 0.45 * (1.0 if i % 2 == 0 else -1.0)
				blocked = true
		# a crowded ring: widen it to the edge of reach; when that's full too, whoever still overlaps steps out a row
		var crowded: Array[int] = []
		for i in n:
			for j in range(i + 1, n):
				var pi := Vector2(sin(ang[i]), cos(ang[i])) * rad[i]
				var pj := Vector2(sin(ang[j]), cos(ang[j])) * rad[j]
				if pi.distance_to(pj) < body[i] + body[j] + BODY_GAP - 0.01:
					crowded.append(j)
		var overlap := not crowded.is_empty()
		if overlap:
			var widened := false
			for i in n:
				if rad[i] < reach[i] - 0.001:
					rad[i] = minf(rad[i] + 0.2, reach[i])
					widened = true
			if not widened:
				rad[crowded[0]] += body[crowded[0]] * 2.0 + BODY_GAP
		if not overlap and not blocked:
			break
	var out := {"tick": Engine.get_physics_frames(), "angles": {}, "radii": {}, "count": n}
	for i in n:
		out.angles[members[i].get_instance_id()] = wrapf(ang[i], -PI, PI)
		out.radii[members[i].get_instance_id()] = rad[i]
	if _rings.size() > 64:                       # forget rings of targets nobody fights any more
		for k in _rings.keys():
			if Engine.get_physics_frames() - int(_rings[k].tick) > 600:
				_rings.erase(k)
	return out


## A firing spot at about preferred_range with a clear line to `target`, on the navmesh, near home, away from the
## other mobs and their spots. Falls back to halfway towards the target.
func pick_ranged_spot(target: Node3D) -> Vector3:
	var tp := target.global_position
	var map := nav_map()
	var nav_ready := NavigationServer3D.map_get_iteration_id(map) > 0
	var bearing := atan2(global_position.x - tp.x, global_position.z - tp.z)
	var dist := clampf(preferred_range, 3.0, attack_range * 0.85)
	for k in 9:
		var ang := bearing + 0.35 * ceilf(k / 2.0) * (1.0 if k % 2 == 0 else -1.0)
		var p := tp + Vector3(sin(ang), 0, cos(ang)) * dist
		if nav_ready:
			p = NavigationServer3D.map_get_closest_point(map, p)
		if _flat(p, spawn_position) > leash_range * 0.9 or not has_line_of_fire(p, target) or _crowded(p):
			continue
		if camp != null and BossEncounter.room_at(get_tree(), p) != null:
			continue                              # a camp's mob keeps out of a boss's room (it isn't its fight)
		return p
	var toward := (tp - global_position) * Vector3(1, 0, 1)
	return global_position + toward.normalized() * minf(toward.length() * 0.5, 4.0)


## Body to body with another mob?
func _touching() -> bool:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var m := e as EnemyDrone
		if m and m != self and _flat(m.global_position, global_position) < _body_radius() + m._body_radius():
			return true
	return false


## Another mob (or its spot) is within `gap` of `p` (between bodies): too close to stand there too.
func _crowded(p: Vector3, gap := 1.0) -> bool:
	for e in get_tree().get_nodes_in_group(&"enemies"):
		var m := e as EnemyDrone
		if m == null or m == self or m.state == State.DEAD:
			continue
		var need := _body_radius() + m._body_radius() + gap
		if _flat(m.global_position, p) < need or (m._spot != Vector3.INF and _flat(m._spot, p) < need):
			return true
	return false


# ------------------------------------------------------------------ control effects (as 2D enemy.gd)

## The stronger slow wins; the same or stronger refreshes the duration, a weaker one is ignored.
func apply_slow(amount: float, duration: float) -> void:
	if state == State.DEAD or state == State.RETURNING or (_slow_timer > 0.0 and amount < _slow_amount):
		return
	_slow_amount = amount
	_slow_timer = duration
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Slowed", Color(0.55, 0.8, 1.0))


## Can't move, can still attack. (Elites: ELITE_CONTROL of the duration.)
func apply_root(duration: float) -> void:
	if state == State.DEAD or state == State.RETURNING:
		return
	_root_timer = maxf(_root_timer, duration * (ELITE_CONTROL if elite else 1.0))
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Rooted", Color(0.55, 0.8, 1.0))


## Can't move or attack (a swing or cast in progress is lost). Overrides slow / root while it lasts; they keep ticking
## underneath. (Elites: ELITE_CONTROL of the duration, and a swing they're winding up isn't lost.)
func apply_freeze(duration: float) -> void:
	if state == State.DEAD or state == State.RETURNING:
		return
	_freeze_timer = maxf(_freeze_timer, duration * (ELITE_CONTROL if elite else 1.0))
	if not elite:
		_cancel_swing()
	interrupt_cast(null, false)
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Frozen", Color(0.55, 0.8, 1.0))


## Asleep: can't move or act until `duration` runs out or anything damages it. (Elites: ELITE_CONTROL of the duration.)
func apply_sleep(duration: float) -> void:
	if state == State.DEAD or state == State.RETURNING:
		return
	_sleep_timer = maxf(_sleep_timer, duration * (ELITE_CONTROL if elite else 1.0))
	_cancel_swing()
	interrupt_cast(null, false)
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Asleep", Color(0.7, 0.6, 1.0))


func is_asleep() -> bool:
	return _sleep_timer > 0.0


## What it is, for abilities that only work on some (Sedate: beasts and humanoids): "mech" (drones), "beast" (the Brood,
## wildlife), "humanoid" (Cinder Rats).
func creature_type() -> String:
	match category:
		"brood", "wildlife":
			return "beast"
		"cinder_rat":
			return "humanoid"
	return "mech"


## A player's debuff for `seconds`: {"weaken": it deals that much less damage, "attack_slow": its attacks come that
## much slower, "vulnerability": it takes that much more damage}. Recasting refreshes it.
func apply_debuff(debuff_name: String, effects: Dictionary, seconds: float) -> void:
	if state == State.DEAD:
		return
	_debuffs[debuff_name] = effects.merged({"time": seconds}, true)
	var words := PackedStringArray()
	if float(effects.get("weaken", 0.0)) > 0.0:
		words.append("Weakened")
	if float(effects.get("attack_slow", 0.0)) > 0.0:
		words.append("Staggered")
	if float(effects.get("vulnerability", 0.0)) > 0.0:
		words.append("Marked")
	if not words.is_empty():
		FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.3, " ".join(words), Color(1.0, 0.7, 0.4))


## The strongest of its debuffs' `key` (they don't stack with each other).
func debuff_value(key: String) -> float:
	var v := 0.0
	for d: Dictionary in _debuffs.values():
		v = maxf(v, float(d.get(key, 0.0)))
	return v


func debuffs() -> Dictionary:
	return _debuffs


## Thrown `distance` m along `dir` (Scatter Shot), kept on the navmesh, then dazed (frozen) for `daze` s. Elites
## stand their ground (half the distance).
func knock_back(dir: Vector3, distance: float, daze: float) -> void:
	if state == State.DEAD or state == State.RETURNING:
		return
	var flat := (dir * Vector3(1, 0, 1)).normalized()
	var to := global_position + flat * distance * (ELITE_CONTROL if elite else 1.0)
	var map := nav_map()
	if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0:
		var p := NavigationServer3D.map_get_closest_point(map, to)
		to = Vector3(p.x, to.y if not ground else p.y, p.z)
	global_position = to
	velocity = Vector3.ZERO
	apply_freeze(daze)


func is_controlled() -> bool:
	return _slow_timer > 0.0 or _root_timer > 0.0 or _freeze_timer > 0.0 or _sleep_timer > 0.0


func is_hard_controlled() -> bool:
	return _root_timer > 0.0 or _freeze_timer > 0.0 or _sleep_timer > 0.0


## Seconds left: {"slow", "slow_amount", "root", "freeze", "sleep"} (target frame debuffs, tests).
func control_state() -> Dictionary:
	return {"slow": _slow_timer, "slow_amount": _slow_amount, "root": _root_timer, "freeze": _freeze_timer, "sleep": _sleep_timer}


## Move speed now: 0 while rooted / frozen / asleep, slowed by the active slow.
func _speed() -> float:
	if _root_timer > 0.0 or _freeze_timer > 0.0 or _sleep_timer > 0.0:
		return 0.0
	return move_speed * (1.0 - _slow_amount if _slow_timer > 0.0 else 1.0)


func _tick_control(delta: float) -> void:
	_root_timer = maxf(_root_timer - delta, 0.0)
	_freeze_timer = maxf(_freeze_timer - delta, 0.0)
	_sleep_timer = maxf(_sleep_timer - delta, 0.0)
	for k in _debuffs.keys():
		_debuffs[k].time -= delta
		if _debuffs[k].time <= 0.0:
			_debuffs.erase(k)
	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow_timer = 0.0
			_slow_amount = 0.0
	for k in _ignore.keys():
		_ignore[k] -= delta
		if _ignore[k] <= 0.0:
			_ignore.erase(k)


# ------------------------------------------------------------------ attacks

## Faces `target` within FACE_CONE?
func is_facing(target: Node3D) -> bool:
	var to := (target.global_position - global_position) * Vector3(1, 0, 1)
	if to.length() < 0.05:
		return true
	var fwd := -global_basis.z * Vector3(1, 0, 1)
	return absf(fwd.signed_angle_to(to, Vector3.UP)) <= FACE_CONE


## Swings (or starts its cast) if the swing timer is up, it faces the target and isn't frozen. True if it did.
func _try_attack(target: Node3D) -> bool:
	if _swing_cd > 0.0 or _freeze_timer > 0.0 or _sleep_timer > 0.0 or _winding or _casting or not is_facing(target):
		return false
	if behavior != "melee" and not has_line_of_fire(global_position, target):
		return false
	if not cast.is_empty():
		_start_cast(target)
	else:
		_start_swing(target)
	return true


## How long the attack animation plays: the clip at its own pace, sped up to fit SWING_SHARE of the swing timer.
func attack_duration() -> float:
	if _anim and _anim.has_animation("Attack"):
		return minf(_anim.get_animation("Attack").length, attack_interval * SWING_SHARE)
	return DRONE_WINDUP + 0.25


## Where the impact frame is in the Attack clip (s of clip time; -1 without a clip).
func impact_time() -> float:
	return _anim.get_animation("Attack").length * attack_impact if _anim and _anim.has_animation("Attack") else -1.0


func _start_swing(target: Node3D) -> void:
	_winding = true
	_strike_target = target
	_swing_cd = attack_interval * (1.0 + debuff_value("attack_slow"))
	_windup_t = 0.0
	if _anim and _anim.has_animation("Attack"):
		var length := _anim.get_animation("Attack").length
		var speed := length / attack_duration()
		_play_once("Attack", speed)
		_impact_clip = length * attack_impact
		_impact_left = _impact_clip / speed + 0.1      # (fallback, should the clip be cut off)
	else:
		_impact_clip = -1.0
		_impact_left = DRONE_WINDUP


func _cancel_swing() -> void:
	_winding = false
	_strike_target = null


## Swing timer, the wind-up (the blow lands when the playing Attack clip reaches its impact frame) and casts.
func _tick_swing(delta: float, target: Node3D) -> void:
	_swing_cd = maxf(_swing_cd - delta, 0.0)
	if _casting:
		_cast_elapsed += delta
		if _cast_target == null or not is_instance_valid(_cast_target) or _cast_target != target:
			_cancel_cast()
		elif _cast_elapsed >= float(cast.get("time", 1.0)):
			_casting = false
			_update_cast_bar()
			_start_swing(target)                  # the throw / spit: its impact frame releases the effect
		else:
			_update_cast_bar()
	if not _winding:
		return
	_windup_t += delta
	_impact_left -= delta
	var hit := _impact_left <= 0.0
	if _impact_clip >= 0.0 and _anim and _anim.current_animation == "Attack":
		hit = _anim.current_animation_position >= _impact_clip - 0.0001
	if hit:
		var t := _strike_target
		var clip_pos := _anim.current_animation_position if _impact_clip >= 0.0 and _anim and _anim.current_animation == "Attack" else -1.0
		_winding = false
		_strike_target = null
		if t and is_instance_valid(t):
			_strike(t)
			struck.emit(t, {"clip": clip_pos, "impact": _impact_clip, "windup": _windup_t})


func _start_cast(target: Node3D) -> void:
	_casting = true
	_cast_elapsed = 0.0
	_cast_target = target
	_swing_cd = attack_interval * (1.0 + debuff_value("attack_slow"))
	_update_cast_bar()


func _cancel_cast() -> void:
	if _casting:
		_casting = false
		_update_cast_bar()


func is_casting() -> bool:
	return _casting


## {"name", "elapsed", "time", "interrupted" (s the red bar still shows)} -- the target frame's cast bar.
func cast_progress() -> Dictionary:
	return {"name": String(cast.get("name", "")), "elapsed": _cast_elapsed, "time": float(cast.get("time", 0.0)),
		"casting": _casting, "interrupted": _cast_flash}


## Stops the cast in progress (an interrupting ability, a freeze): no effect, INTERRUPT_LOCKOUT before it tries
## again. True if there was one.
func interrupt_cast(_source: Node = null, show := true) -> bool:
	if not _casting:
		return false
	_casting = false
	_swing_cd = maxf(_swing_cd, INTERRUPT_LOCKOUT)
	_cast_flash = 0.8
	_update_cast_bar()
	if show:
		FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.2, "Interrupted", Color(1.0, 0.35, 0.3))
	return true


## Where shots leave from: the drone's gun muzzle, the creature's muzzle bone, else the front of the body.
func muzzle_point() -> Vector3:
	if not _aim.is_empty():
		return (_muzzle if _muzzle else _aim[0]).global_position + (-global_basis.z) * 0.3
	if _skeleton and _muzzle_bone >= 0:
		return _skeleton.global_transform * _skeleton.get_bone_global_pose(_muzzle_bone).origin + (-global_basis.z) * 0.25
	if _optic:
		return _optic.global_position
	return aim_point() + (-global_basis.z) * (_body_radius() + 0.1)


## The blow / shot lands now (the impact frame).
func _strike(target: Node3D) -> void:
	if state == State.DEAD or not is_inside_tree() or not is_instance_valid(target):
		return
	if target.has_method("is_dead") and target.is_dead():
		return
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP
	var scene := get_tree().current_scene
	if behavior != "melee":
		if not has_line_of_fire(global_position, target):
			return                              # it ducked behind something during the wind-up
		var color := projectile_color if ground else Color(1.0, 0.7, 0.2)
		CombatFX.tracer(scene, muzzle_point(), to, color, 0.05 if enemy_type == "heavy_drone" else (0.06 if ground else 0.03))
		if ground:
			CombatFX.sparks(scene, to, 10, projectile_color, 2.5, 0.4)
		_lunge = 0.15                           # recoil
	else:
		if _flat(global_position, target.global_position) > attack_range * 1.35:
			return        # stepped out of reach during the wind-up
		if ground:
			CombatFX.sparks(scene, to, 6, Color(1.0, 0.35, 0.2), 2.0, 0.3)
		else:
			CombatFX.tracer(scene, muzzle_point(), to, Color(1.0, 0.25, 0.15), 0.05 if enemy_type == "heavy_drone" else 0.03)
			_lunge = -0.4                       # the ram
	CombatJuice.enemy_attack(self)
	if target.has_method("take_damage"):
		target.take_damage(attack_damage * (1.0 - debuff_value("weaken")), enemy_name, self, damage_type)
	if not poison.is_empty() and target.get("abilities") is AbilitySystem and not (target.has_method("is_dead") and target.is_dead()):
		(target.abilities as AbilitySystem).apply_debuff_dot(String(poison.get("name", "Venom")), String(poison.get("kind", "poison")),
			float(poison.get("damage", 1.0)) * (1.0 + float(level - 1) * 0.1), float(poison.get("interval", 2.0)), float(poison.get("duration", 8.0)))


func _play_once(clip: String, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_anim.speed_scale = 1.0
	_anim.play(clip, ANIM_BLEND, speed)
	_anim_lock = _anim.get_animation(clip).length / speed


# ------------------------------------------------------------------ damage / death

func take_damage(amount: float, is_crit := false, source: Node = null) -> void:
	if state == State.DEAD or immune:
		return
	if elite_mechanic:
		amount = elite_mechanic.incoming(amount, source)
	if state == State.RETURNING:
		FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 0.6, "Evade", Color(1.0, 1.0, 0.6))
		return
	amount = roundf(amount * (1.0 + debuff_value("vulnerability")))       # (Mark Target: from everyone)
	_sleep_timer = 0.0                                                   # damage wakes a sleeper
	FloatingText3D.spawn_damage(self, aim_point() + Vector3.UP * 0.6, amount, is_crit)
	CombatJuice.hit(self, amount, is_crit, source)
	if not ground:
		_jolt = 1.0 if is_crit else 0.6                                 # flyers' hit-react: knocked askew
		_jolt_side = -1.0 if randf() < 0.5 else 1.0
	if source and source.is_in_group(&"player"):                        # the combat log
		Chat.instance().combat("You %s %s for %.0f." % ["crit" if is_crit else "hit", enemy_name, amount])
	CombatMeter.add_damage(source, minf(amount, health))
	health = maxf(health - amount, 0.0)
	_flash_timer = FLASH_TIME
	if source:
		threat_table[source.get_instance_id()] = float(threat_table.get(source.get_instance_id(), 0.0)) + amount
		_ignore.erase(source.get_instance_id())
		_killer = source
	_update_bar()
	if ground and health > 0.0 and _anim and _anim.current_animation != "Attack" and not _winding:
		_play_once("Hit")
	if state != State.AGGRO and source is Node3D:
		_enter_aggro(source)
	if health <= 0.0:
		_die()


func _die() -> void:
	state = State.DEAD
	velocity = Vector3.ZERO
	_cancel_swing()
	_cancel_cast()
	remove_from_group(&"enemies")
	collision_layer = 0
	if Targeting.instance().current_target == self:
		Targeting.instance().clear_target()
	_nameplate.visible = false
	_bar_bg.visible = false
	_bar_fill.visible = false
	_ring.visible = false
	if _elite_tag:
		_elite_tag.visible = false
		_bar_trim.visible = false
	var scene := get_tree().current_scene
	var centre := aim_point()
	var by_player := Party.is_member(_killer)          # the player, or a companion fighting with them
	CombatJuice.killed(self, by_player, _killer != null and is_instance_valid(_killer) and _killer.is_in_group(&"player"))
	var corpse := LootCorpse.new()
	corpse.name = "Corpse_%s" % name
	var loot: Dictionary = {}
	if by_player:
		loot = loot_roll.call() if loot_roll.is_valid() else LootGenerator.roll(enemy_type, level,
			LootGenerator.drop_band(get_tree(), global_position), global_position)
		for qn in QuestLog.instance().quest_drops(enemy_type, global_position):     # quest items: real loot
			if not loot.has("items"):
				loot["items"] = []
			(loot["items"] as Array).append(QuestItems.loot_item(QuestItems.id_named(qn)) if QuestItems.id_named(qn) != "" \
				else Item.from_dict({"item_name": qn, "slot_type": "quest"}))
		var drops := Professions.corpse_drops(enemy_type, EnemyTypes.get_enemy_data(enemy_type), level)   # meat, recipes
		if not drops.is_empty():
			if not loot.has("items"):
				loot["items"] = []
			(loot["items"] as Array).append_array(drops)
		if String(EnemyTypes.get_enemy_data(enemy_type).get("category", "")) == "drone":
			corpse.salvage_skill = Professions.drone_skill(level)        # (a Salvaging character strips the wreck)
	if ground:
		CombatFX.sparks(scene, centre, 24, ichor_color, 3.5, 0.7)      # ichor
		corpse.setup(_model, loot, enemy_name, body_height, maxf(_body_radius() + 0.3, 0.8))
		_drop_corpse(scene, corpse)
	else:
		CombatFX.sparks(scene, centre, 40, Color(1.0, 0.6, 0.2), 6.0, 0.9)
		CombatFX.smoke(scene, centre)
		corpse.setup(_model, loot, enemy_name, 0.6, maxf(_body_radius() + 0.4, 1.0))
		_drop_wreck(scene, corpse)
	if by_player:
		_award_kill_rewards()
	for s in get_tree().get_nodes_in_group(&"ability_systems"):
		s.notify_enemy_died(self)          # DoTs on us end (and spreading ones jump)
	died.emit(self)
	queue_free()


## As 2D _award_kill_rewards(): quest credit and XP. The Credits and items are rolled into the corpse instead
## (LootGenerator.roll(), right-click to loot), as WoW does it.
func _award_kill_rewards() -> void:
	var ql := QuestLog.instance()
	ql.record_kill(enemy_type, global_position)
	var xp := KillXP.for_kill(PlayerStats.level_for_xp(ql.xp), level, elite)
	Reputation.on_kill(enemy_type, get_tree())
	Mmo.count("kills")
	Mmo.count("kills:" + enemy_type)
	Mmo.count("kills_cat:" + String(EnemyTypes.get_enemy_data(enemy_type).get("category", "")))
	if enemy_type in ["ud_the_maw", "the_maw"] and get_tree().get_nodes_in_group(&"companions").is_empty():
		ql.set_flag("solo_maw")
	if elite:
		Mmo.count("kills_elite")
	if xp > 0.0:
		var bonus := Rested.kill_bonus(xp)                 # rested: as much again, out of the pool
		if bonus > 0.0:
			Mmo.count("rested_xp", int(bonus))
		ql.grant(xp + bonus, 0)
		ql.notify.emit("%s was defeated! (+%.0f XP%s)" % [enemy_name, xp + bonus, (", %.0f rested" % bonus) if bonus > 0.0 else ""], "xp")
	else:
		ql.notify.emit("%s was defeated!" % enemy_name, "xp")      # gray: no XP


func _body_radius() -> float:
	return float(EnemyTypes.get_enemy_data(enemy_type).get("body_radius", 0.5))


## Collision / spacing radius (tests, rings).
func body_radius() -> float:
	return _body_radius()


## The model falls out of the air as a tumbling wreck, optic dark, and lies there as `corpse` (which fades it out).
func _drop_wreck(scene: Node, corpse: LootCorpse) -> void:
	var xf := _model.global_transform
	var q := PhysicsRayQueryParameters3D.create(xf.origin + Vector3.UP * 3.0, xf.origin + Vector3.DOWN * 10.0, WORLD_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var ground_y: float = hit.position.y if not hit.is_empty() else global_position.y
	scene.add_child(corpse)
	corpse.global_position = Vector3(xf.origin.x, ground_y, xf.origin.z)
	remove_child(_model)
	corpse.add_child(_model)
	_model.global_transform = xf
	for mi in _meshes:
		mi.material_overlay = null
	if _optic:
		_optic.visible = false
	var drop := ground_y - (xf.origin.y + hover_height) + 0.35
	var landed := _model.global_position + Vector3.UP * (drop + hover_height * 0.5)
	# the drone node is freed right after this: the tween lives on the model and must not call back into the drone
	var tw := _model.create_tween()
	tw.tween_property(_model, "global_position:y", _model.global_position.y + drop, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_model, "rotation", _model.rotation + Vector3(randf_range(-0.9, 0.9), randf_range(-1.5, 1.5), randf_range(0.5, 1.2)), 0.7)
	tw.tween_callback(CombatFX.sparks.bind(scene, landed, 16, Color(1, 0.5, 0.2), 3.0, 0.6))


## Ground creatures: the model stays where it fell and plays Death, lying there as `corpse` (which fades it out).
func _drop_corpse(scene: Node, corpse: LootCorpse) -> void:
	var xf := _model.global_transform
	scene.add_child(corpse)
	corpse.global_position = xf.origin
	remove_child(_model)
	corpse.add_child(_model)
	_model.global_transform = xf
	for mi in _meshes:
		mi.material_overlay = null
	if _anim and _anim.has_animation("Death"):
		_anim.speed_scale = 1.0
		_anim.play("Death", 0.1)


# ------------------------------------------------------------------ movement / visuals

## Steers towards `point` at up to `speed` along a navmesh path: slows into the last stretch, accelerates smoothly,
## steps round the other mobs and the player (never through them), and keeps the hover height. speed 0 = come to a
## stop where it is.
func _move_toward(point: Vector3, speed: float, _target: Node3D = null) -> void:
	var delta := get_physics_process_delta_time()
	var desired := Vector3.ZERO
	if speed > 0.0:
		var map := nav_map()
		var dir := Vector3.ZERO
		var final_leg := true
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			if _last_path_target.distance_to(point) > REPATH_DISTANCE and _take_query():
				_query.map = map
				_query.start_position = global_position
				_query.target_position = point
				NavigationServer3D.query_path(_query, _query_result)
				nav_path = _query_result.path
				_path_index = 0
				_last_path_target = point
				_path_gap = _flat(nav_path[nav_path.size() - 1], point) if not nav_path.is_empty() else INF
				if not nav_path.is_empty() and absf(nav_path[nav_path.size() - 1].y - point.y) > 2.5 + hover_height:
					_path_gap = INF
			var wp := _next_waypoint(point)
			final_leg = _flat(wp, point) < 0.05 or _path_index >= nav_path.size() - 1
			dir = (wp - global_position) * Vector3(1, 0, 1)
		else:
			dir = (point - global_position) * Vector3(1, 0, 1)
			_path_gap = 0.0
		var dist := _flat(global_position, point)
		var want := speed
		if final_leg:
			want = minf(speed, dist * 3.0)            # arrive: slow into the spot instead of overshooting it
			if dist < ARRIVE * 0.5:
				want = 0.0
		if dir.length() > 0.02:
			desired = dir.normalized() * want
		desired = _avoid(desired)
		_track_stuck(delta, dist)
	else:
		_stuck_clock = 0.0
		desired = _avoid(Vector3.ZERO)
	var flat_v := Vector3(velocity.x, 0, velocity.z).move_toward(desired, ACCEL * delta)
	for n in _contacts:                          # bodies in contact: nothing of the velocity goes into them
		var inward := -flat_v.dot(n)
		if inward > 0.0:
			flat_v += n * inward
	var vel := flat_v
	# hover: hold hover_height over whatever is below
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * (hover_height + 0.5),
			global_position + Vector3.DOWN * 6.0, WORLD_LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		vel.y = clampf((hit.position.y - global_position.y) * 6.0, -4.0, 4.0)
	velocity = vel
	move_and_slide()


## Scripts (a boss fight): walk towards `point` at `speed` along the navmesh (0: stop where it is).
func steer_to(point: Vector3, speed: float) -> void:
	_move_toward(point, speed)


## Scripts: turn towards `point` (rate-limited, as the AI turns).
func face_point(point: Vector3, delta: float) -> void:
	_turn_to((point - global_position) * Vector3(1, 0, 1), delta)


## Scripts: a normal swing at `target` if it's in reach and the swing timer is ready (true if one started).
func try_attack(target: Node3D) -> bool:
	return in_reach(target) and _try_attack(target)


## A drone model's turret (data parts "aim"), with every part mounted on it -- its glowing muzzles ("aim_extra") --
## made its children (keeping where they are), so whatever turns the turret (combat pitching it at a target, the intro
## cinematic swinging it) turns its glows with it. Returns the turret (null: the model has none). Every drone type
## (Sentry: no turret; Gun, Heavy, the bounty drones on those models) goes through here.
static func rig_turret(model: Node3D, parts: Dictionary) -> Node3D:
	var turret := model.find_child(String(parts.get("aim", "-")), true, false) as Node3D
	if turret == null:
		return null
	var extra := model.find_child(String(parts.get("aim_extra", "-")), true, false) as Node3D
	if extra and extra.get_parent() != turret:
		extra.reparent(turret, true)
	return turret


## The party-size scaling it carries now (Underdeep.scaling: health, damage multipliers; ONE = unscaled).
var party_scale := Vector2.ONE


## Re-sizes it for a party: from the scaling it carries (party_scale) to `s` -- its health keeps its fraction (a wounded
## mob stays as wounded), its damage follows. The Underdeep calls it when the party's size changes (out of combat only).
func rescale_party(s: Vector2) -> void:
	if s.is_equal_approx(party_scale) or party_scale.x <= 0.0 or party_scale.y <= 0.0:
		return
	var frac := health / max_health if max_health > 0.0 else 1.0
	max_health *= s.x / party_scale.x
	health = max_health * frac
	attack_damage *= s.y / party_scale.y
	party_scale = s
	_update_bar()


## Party scaling (a dungeon instance): health and damage times these, health refilled.
func scale_stats(health_mult: float, damage_mult: float) -> void:
	max_health *= health_mult
	health = max_health
	attack_damage *= damage_mult
	_update_bar()


## Avoidance: looks ahead along `desired` and steps round mobs and the player in the way; on contact it slides round
## the other body (no velocity into it) and eases apart -- only then, so mobs standing in their slots stay still.
func _avoid(desired: Vector3) -> Vector3:
	var me := global_position * Vector3(1, 0, 1)
	var r := _body_radius()
	var out := desired
	var speed := desired.length()
	var fwd := desired / speed if speed > 0.01 else Vector3.ZERO
	_contacts.clear()
	var others: Array = get_tree().get_nodes_in_group(&"enemies")
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player:
		others = others + [player]
	for o in others:
		if o == self or not (o == player or o is EnemyDrone):
			continue
		var other := o as Node3D
		var orad := TARGET_RADIUS if other == player else (other as EnemyDrone)._body_radius()
		var off := me - other.global_position * Vector3(1, 0, 1)
		var d := off.length()
		var need := r + orad + 0.05
		if d > need + 2.5:
			continue
		if d < need:                             # touching: no further in (slide round it) and step apart
			var away := off / d if d > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, float(get_instance_id() % 628) / 100.0)
			_contacts.append(away)
			var inward := -out.dot(away)
			if inward > 0.0:
				out += away * inward
				if speed > 0.01 and out.length() < speed * 0.5:      # head-on: go round (on the outer side), not stop
					var tangent := away.cross(Vector3.UP)
					var outward := (me - player.global_position * Vector3(1, 0, 1)).normalized() if player else Vector3.ZERO
					if tangent.dot(desired + outward * speed) < 0.0:
						tangent = -tangent
					out += tangent * speed
			out += away * (need - d) * 5.0
			continue
		if speed <= 0.01:
			continue
		var rel := -off                          # towards the other
		var along := rel.dot(fwd)
		if along <= 0.0 or along > need + 1.5 + speed * 0.4:
			continue
		var perp := rel - fwd * along
		var pd := perp.length()
		var berth := need + (0.0 if other == player else PASS_BERTH)     # (walking past another mob: a little room)
		if pd >= berth:
			continue
		var side := -perp / pd if pd > 0.01 else fwd.cross(Vector3.UP) * (1.0 if get_instance_id() % 2 == 0 else -1.0)
		out += side * speed * (1.0 - pd / berth) * 1.2
	if speed > 0.01 and out.length() > speed * 1.2:
		out = out.normalized() * speed * 1.2
	return out


## Counts STUCK_CHECK windows in which it barely moved while trying to (re-paths each time). Held up by another mob's
## body (a pack crowding the tank) isn't stuck: it's waiting its turn, not wedged in the rock.
func _track_stuck(delta: float, dist: float) -> void:
	if dist < 1.0 or _speed() <= 0.0 or not _contacts.is_empty():
		_stuck_clock = 0.0
		_stuck_count = 0
		return
	if _stuck_clock == 0.0:
		_stuck_from = global_position
	_stuck_clock += delta
	if _stuck_clock >= STUCK_CHECK:
		if _flat(global_position, _stuck_from) < STUCK_MOVE:
			_stuck_count += 1
			_last_path_target = Vector3.INF      # try a fresh path
		else:
			_stuck_count = 0
		_stuck_clock = 0.0


## Mobs stuck this many checks running (tests).
func stuck_checks() -> int:
	return _stuck_count


## Next point to fly to along nav_path (skipping waypoints already reached). Straight at `destination` without a
## path, or for the last stretch once the path's end is reached (the destination may have shifted < REPATH_DISTANCE
## since the query).
func _next_waypoint(destination: Vector3) -> Vector3:
	if nav_path.is_empty():
		return destination
	while _path_index < nav_path.size() - 1 and _flat(global_position, nav_path[_path_index]) < WAYPOINT_REACHED:
		_path_index += 1
	var end := nav_path[nav_path.size() - 1]
	if _path_index == nav_path.size() - 1 and _flat(global_position, end) < WAYPOINT_REACHED * 2.0 \
			and _flat(end, destination) < REPATH_DISTANCE:
		return destination      # (an off-mesh destination -- inside a wreck, say -- stays at the path's end)
	return nav_path[_path_index]


## One of this physics frame's shared path queries, if any are left.
func _take_query() -> bool:
	var frame := Engine.get_physics_frames()
	if frame != _query_frame:
		_query_frame = frame
		_queries_left = QUERIES_PER_FRAME
	if _queries_left <= 0:
		return false
	_queries_left -= 1
	return true


## Turns towards `target` (rate-limited, eased at the end: no snapping, no spinning).
func _face(target: Node3D, delta: float) -> void:
	_turn_to((target.global_position - global_position) * Vector3(1, 0, 1), delta)


## Turns towards where it's going.
func _face_moving(delta: float) -> void:
	var v := Vector3(velocity.x, 0, velocity.z)
	if v.length() > 0.3:
		_turn_to(v, delta)


func _turn_to(look_dir: Vector3, delta: float) -> void:
	if look_dir.length() < 0.05:
		return
	var yaw := atan2(-look_dir.x, -look_dir.z)
	var diff := angle_difference(rotation.y, yaw)
	var rate := turn_rate / maxf(_body_radius() / 0.5, 1.0) * (0.0 if _freeze_timer > 0.0 or _sleep_timer > 0.0 else 1.0)
	rotation.y += clampf(diff * minf(1.0, 12.0 * delta), -rate * delta, rate * delta)


func _animate(delta: float) -> void:
	if ground:
		_animate_clips(delta)
	else:
		_model.position.y = 0.12 * sin(_t * 2.2 + _bob_phase)
		if _winding and behavior == "melee":
			_lunge = lerpf(_lunge, 0.18, 1.0 - exp(-8.0 * delta))      # draws back before the ram
		else:
			_lunge = lerpf(_lunge, 0.0, 1.0 - exp(-6.0 * delta))
		_model.position.z = _lunge
		_jolt = maxf(_jolt - delta * 4.0, 0.0)
		_model.rotation.z = 0.35 * _jolt_side * _jolt * _jolt
		_model.position.y += 0.08 * _jolt
		if _optic:
			var glow := 1.0 + (0.35 * clampf(_windup_t / DRONE_WINDUP, 0.0, 1.0) if _winding else 0.0)
			_optic.scale = _optic.scale.lerp(Vector3.ONE * glow, 1.0 - exp(-12.0 * delta))
	if state != State.AGGRO:
		_face_moving(delta)
	var target := _get_attack_target() if state == State.AGGRO else null
	if not ground:
		var lean := clampf(Vector3(velocity.x, 0, velocity.z).length() / maxf(move_speed, 0.1), 0.0, 1.0)
		_model.rotation.x = lerpf(_model.rotation.x, -0.18 * lean, 1.0 - exp(-4.0 * delta))
	if _spin:
		_spin.rotate_object_local(Vector3(0, 0, 1), delta * (6.0 if state == State.AGGRO else 1.5))
	for a in _aim:
		var pitch := 0.0
		if target:
			var to: Vector3 = (target.call("aim_point") if target.has_method("aim_point") else target.global_position) - a.global_position
			pitch = atan2(to.y, Vector2(to.x, to.z).length())
		a.rotation.x = lerpf(a.rotation.x, pitch, 1.0 - exp(-6.0 * delta))
	if _flash_timer > 0.0:
		_flash_timer -= delta
		_flash_mat.albedo_color.a = 0.55 * clampf(_flash_timer / FLASH_TIME, 0.0, 1.0)
	var overlay := _flash_mat if _flash_timer > 0.0 else (_chill_mat if is_controlled() else null)
	if _meshes and _meshes[0].material_overlay != overlay:
		for mi in _meshes:
			mi.material_overlay = overlay
	if _cast_flash > 0.0:
		_cast_flash -= delta
		_update_cast_bar()
	var player := get_tree().get_first_node_in_group(&"player")
	if player and "stats" in player:
		_nameplate.modulate = DifficultyColors.get_color(level, player.stats.level)


## Idle / Walk / Run by ground speed (playback rate follows the speed) unless a one-shot clip is playing.
func _animate_clips(delta: float) -> void:
	if _anim == null:
		return
	_anim_lock -= delta
	if _anim_lock > 0.0:
		return
	var speed := Vector3(velocity.x, 0, velocity.z).length()
	var clip := "Idle"
	var rate := 1.0
	if speed > 0.25:
		if speed < move_speed * 0.6 and _anim.has_animation("Walk"):
			clip = "Walk"
			rate = clampf(speed / maxf(move_speed * WANDER_SPEED_FACTOR, 0.1), 0.6, 1.8)
		else:
			clip = "Run" if _anim.has_animation("Run") else "Walk"
			rate = clampf(speed / maxf(move_speed, 0.1), 0.7, 1.6)
	elif _anim.current_animation in ["Walk", "Run"] and speed > 0.1:
		return                                 # (hysteresis: don't flick to Idle and back while easing to a stop)
	_anim.speed_scale = rate
	if _anim.current_animation != clip:
		_anim.play(clip, ANIM_BLEND)


## Shows / hides the nameplate, bars and tag (a burrowed Lurker shows nothing).
func set_plate_visible(on: bool) -> void:
	_nameplate.visible = on
	if _elite_tag:
		_elite_tag.visible = on
	if on:
		_update_bar()
	else:
		_bar_bg.visible = false
		_bar_fill.visible = false
		if _bar_trim:
			_bar_trim.visible = false


## The model node (scripts: a burrow sinks it).
func model() -> Node3D:
	return _model


## Plays a one-shot clip of the model (scripts: a roar, an attack) if it has it.
func play_clip(clip: String, speed := 1.0) -> void:
	_play_once(clip, speed)


## The clip a ground creature is showing ("" for drones).
func current_clip() -> String:
	return _anim.current_animation if _anim else ""


func _build_nameplate(radius: float) -> void:
	var top := body_height + radius + 0.55
	_nameplate = Label3D.new()
	_nameplate.text = "%s [L%d]" % [enemy_name, level]
	_nameplate.position.y = top + 0.18
	_nameplate.font_size = 40
	_nameplate.outline_size = 12
	_nameplate.pixel_size = 0.0045
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_nameplate)
	var data := EnemyTypes.get_enemy_data(enemy_type)
	var rank := "boss" if data.get("boss", false) else ("elite" if elite else "")
	if rank != "":
		# the elite frame: a silver (elite) / gold (boss) tag over the name and a trim round the health bar
		var trim := UIKit.BOSS_TRIM if rank == "boss" else UIKit.ELITE_TRIM
		_elite_tag = Label3D.new()
		_elite_tag.name = "EliteTag"
		_elite_tag.text = "-- BOSS --" if rank == "boss" else "-- ELITE --"
		_elite_tag.position.y = top + 0.42
		_elite_tag.font_size = 26
		_elite_tag.outline_size = 10
		_elite_tag.pixel_size = 0.0045
		_elite_tag.modulate = trim
		_elite_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(_elite_tag)
		_bar_trim = _bar_quad(trim, 2.0)
		_bar_trim.position.y = top
		(_bar_trim.mesh as QuadMesh).size = Vector2(1.06, 0.14)
	_bar_bg = _bar_quad(Color(0.05, 0.05, 0.06, 0.85), 1.0)
	_bar_bg.position.y = top
	_bar_fill = _bar_quad(Color(0.9, 0.2, 0.2, 1.0), 0.0)
	_bar_fill.position.y = top
	_update_bar()
	# the cast bar, over the nameplate
	_cast_bg = _bar_quad(Color(0.05, 0.05, 0.06, 0.85), 1.0)
	_cast_bg.position.y = top + 0.42
	_cast_fill = _bar_quad(CAST_COLOR, 0.0)
	_cast_fill.position.y = top + 0.42
	_cast_label = Label3D.new()
	_cast_label.position.y = top + 0.56
	_cast_label.font_size = 30
	_cast_label.outline_size = 10
	_cast_label.pixel_size = 0.0045
	_cast_label.modulate = CAST_COLOR
	_cast_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_cast_label)
	_update_cast_bar()
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius + 0.25
	torus.outer_radius = radius + 0.38
	torus.rings = 24
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(1.0, 0.25, 0.2)
	torus.material = rm
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.08, 1)
	_ring.position.y = 0.08
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _bar_quad(color: Color, offset: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 0.09)
	q.center_offset = Vector3(0, 0, offset * 0.001)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.no_depth_test = true
	m.render_priority = int(offset == 0.0) - int(offset >= 2.0)
	m.albedo_color = color
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## As 2D: the bar shows only once damaged. The fill shrinks from the right.
func _update_bar() -> void:
	if _bar_fill == null:
		return
	var ratio := clampf(health / max_health, 0.0, 1.0)
	var damaged := health < max_health
	_bar_bg.visible = damaged
	_bar_fill.visible = damaged and ratio > 0.0
	if _bar_trim:
		_bar_trim.visible = damaged
	(_bar_fill.mesh as QuadMesh).size.x = maxf(ratio, 0.001)
	(_bar_fill.mesh as QuadMesh).center_offset.x = -(1.0 - ratio) * 0.5


## The cast bar over the head: amber, filling while it casts; red and full for a moment when interrupted.
func _update_cast_bar() -> void:
	if _cast_fill == null:
		return
	var shown := _casting or _cast_flash > 0.0
	_cast_bg.visible = shown
	_cast_fill.visible = shown
	_cast_label.visible = shown
	if not shown:
		return
	var ratio := 1.0 if not _casting else clampf(_cast_elapsed / maxf(float(cast.get("time", 1.0)), 0.01), 0.0, 1.0)
	((_cast_fill.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = CAST_COLOR if _casting else Color(0.9, 0.2, 0.15)
	(_cast_fill.mesh as QuadMesh).size.x = maxf(ratio, 0.001)
	(_cast_fill.mesh as QuadMesh).center_offset.x = -(1.0 - ratio) * 0.5
	_cast_label.text = String(cast.get("name", "")) if _casting else "Interrupted"
	_cast_label.modulate = CAST_COLOR if _casting else Color(1.0, 0.35, 0.3)


func _on_target_changed(_target: Node) -> void:
	_refresh_ring()


func _refresh_ring() -> void:
	if _ring and is_inside_tree():          # (the target can go while the scene is torn down: drones already out)
		_ring.visible = Targeting.instance().current_target == self and state != State.DEAD
		var player := get_tree().get_first_node_in_group(&"player")
		if player and "stats" in player:
			(( _ring.mesh as TorusMesh).material as StandardMaterial3D).albedo_color = DifficultyColors.get_color(level, player.stats.level)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
