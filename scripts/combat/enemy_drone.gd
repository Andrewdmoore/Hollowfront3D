class_name EnemyDrone
extends CharacterBody3D
## A hostile drone. AI ported from the 2D enemy.gd:
##   IDLE      wander near the spawn point; aggro when the player comes within aggro_radius (and alert idle
##             neighbours within social_aggro_radius)
##   AGGRO     attack the highest-threat target: "melee" closes to attack_range, "ranged_kiter" shoots from range
##             and backs off inside preferred_range; leash (give up) when the target is leash_range from the spawn
##   RETURNING path home (re-aggro if someone comes close); on arrival: full heal, threat cleared, back to IDLE
##   DEAD      sparks + smoke, the model drops as a tumbling wreck, kill credit (quests, XP); the wreck becomes a
##             LootCorpse holding the Credits and items rolled for the kill (right-click to loot)
## 3D: moves on the navigation mesh (its own path queries + waypoint following, falls back to direct moves before the
## map is ready), hovers at hover_height over whatever is below, bobs, turns to face, aims its guns / cannon at the
## target. Path queries are on demand only (new destination, or the target moved REPATH_DISTANCE) and all drones
## share a budget of QUERIES_PER_FRAME: on the ~50k-polygon Ashen Reaches navmesh one query costs ~2 ms, and a
## NavigationAgent3D per drone did that work far more often.
## Collision: layer ENEMY_LAYER (picked by Targeting), mask = world only.
## Control effects (ported from 2D enemy.gd): apply_slow() (the stronger slow wins, refreshes), apply_root() (can't
## move, still attacks), apply_freeze() (can't move or attack); a blue chill tint shows while any is on. Holo-Decoy:
## ignore_target() keeps the player off this drone's aggro list for a few seconds after drop_aggro_on().
## Ground creatures (type locomotion "ground": the Brood and frontier wildlife) use the same AI but walk on the ground
## and play their model's clips: Idle / Walk / Run by speed, Attack (the blow lands STRIKE_AT through the clip), Hit
## when damaged, Death leaves a corpse (a LootCorpse, like the drones' wrecks).
## Subclasses: CinderRat (locomotion "humanoid": a character-system human, walks like a ground creature) builds its own
## model in _build_model(); EnemySpawnPoint.create_enemy() picks the class.

signal died(drone: EnemyDrone)

enum State { IDLE, AGGRO, RETURNING, DEAD }

const ENEMY_LAYER := 4
const WORLD_LAYER := 1
const WANDER_SPEED_FACTOR := 0.35
const WANDER_ARRIVE := 0.6
const SEPARATION_RADIUS := 1.6
const SEPARATION_FORCE := 1.2
const TURN_SPEED := 5.0
const FLASH_TIME := 0.12
const INITIAL_AGGRO_THREAT := 1.0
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
## Ground creatures: where in the Attack clip the blow lands, and the cross-fade between clips.
const STRIKE_AT := 0.45
const ANIM_BLEND := 0.18

static var _query_frame := -1
static var _queries_left := 0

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

var _model: Node3D
var _optic: Node3D
var _spin: Node3D
var _aim: Array[Node3D] = []
## Current navigation path (world points) and the waypoint being flown to.
var nav_path := PackedVector3Array()
var _path_index := 0
var _query := NavigationPathQueryParameters3D.new()
var _query_result := NavigationPathQueryResult3D.new()
var _nameplate: Label3D
var _bar_bg: MeshInstance3D
var _bar_fill: MeshInstance3D
var _ring: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []
var _attack_timer := 0.0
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
var _chill_mat: StandardMaterial3D
## instance id -> seconds this drone won't aggro on that node (Holo-Decoy)
var _ignore: Dictionary = {}


func _ready() -> void:
	var data := EnemyTypes.get_enemy_data(enemy_type)
	var scaling: Dictionary = EnemyTypes.get_value("level_scaling", {})
	enemy_name = String(data.get("display_name", "Drone"))
	max_health = float(data.get("max_health", 30.0))
	attack_damage = float(data.get("damage", 5.0))
	move_speed = float(data.get("move_speed", 2.0))
	attack_range = float(data.get("attack_range", 3.0))
	attack_interval = float(data.get("attack_interval", 1.0))
	preferred_range = float(data.get("preferred_range", attack_range * 0.6))
	aggro_radius = float(data.get("aggro_radius", 10.0))
	leash_range = float(data.get("leash_range", 30.0))
	behavior = String(data.get("behavior", "melee"))
	damage_type = String(data.get("damage_type", "physical" if behavior == "melee" else "energy"))
	elite = bool(data.get("elite", false)) or bool(data.get("boss", false))
	credit_reward_min = int(data.get("credit_reward_min", 1))
	credit_reward_max = int(data.get("credit_reward_max", 3))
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
	max_health *= 1.0 + (level - 1) * float(scaling.get("health", 0.15))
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
	cs.position.y = body_height
	add_child(cs)

	_model = _build_model(data)
	_model.name = "Model"
	add_child(_model)
	var parts: Dictionary = data.get("parts", {})
	_optic = _model.find_child(String(parts.get("optic", "-")), true, false) as Node3D
	_spin = _model.find_child(String(parts.get("spin", "-")), true, false) as Node3D
	for key in ["aim", "aim_extra"]:
		var n := _model.find_child(String(parts.get(key, "-")), true, false) as Node3D
		if n:
			_aim.append(n)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
	if ground:
		var players := _model.find_children("*", "AnimationPlayer", true, false)
		if _anim == null and not players.is_empty():
			_anim = players[0]
		if _anim:
			for clip in ["Idle", "Walk", "Run"]:
				if _anim.has_animation(clip):
					_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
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
	_pick_new_wander_target()
	Targeting.instance().target_changed.connect(_on_target_changed)


## The type's model (data scene, scaled by data scale). CinderRat builds a human instead (and sets _anim).
func _build_model(data: Dictionary) -> Node3D:
	var model := (load(String(data.get("scene", ""))) as PackedScene).instantiate() as Node3D
	model.scale *= float(data.get("scale", 1.0))
	return model


func is_dead() -> bool:
	return state == State.DEAD


## Where shots should aim (body centre).
func aim_point() -> Vector3:
	return global_position + Vector3.UP * (body_height + (_model.position.y if _model and not ground else 0.0))


func get_health_fraction() -> float:
	return health / max_health


# ------------------------------------------------------------------ per-frame

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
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
	match state:
		State.IDLE:
			_process_idle(delta)
		State.AGGRO:
			_process_aggro(delta)
		State.RETURNING:
			_process_returning(delta)
	_animate(delta)


func _process_idle(delta: float) -> void:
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
	if target == null or _flat(target.global_position, spawn_position) > leash_range:
		_enter_returning()
		return
	var distance := _flat(global_position, target.global_position)
	if behavior == "ranged_kiter":
		if distance > attack_range:
			_move_toward(target.global_position, _speed())
			_attack_timer = 0.0
			return
		if distance < preferred_range:
			var away := (global_position - target.global_position) * Vector3(1, 0, 1)
			_move_toward(global_position + away.normalized() * 2.0, _speed())
		else:
			_move_toward(global_position, 0.0)
	else:
		if distance > attack_range:
			_move_toward(target.global_position, _speed())
			_attack_timer = 0.0
			return
		_move_toward(global_position, 0.0)
	if _freeze_timer > 0.0:
		return                          # frozen: no attacks either
	_attack_timer += delta
	if _attack_timer >= attack_interval:
		_attack_timer = 0.0
		_attack(target)


func _process_returning(_delta: float) -> void:
	var target := _find_aggro_target()
	if target:
		_enter_aggro(target)
		return
	if _flat(global_position, spawn_position) <= WANDER_ARRIVE * 2.0:
		_move_toward(global_position, 0.0)
		_enter_idle()
		return
	_move_toward(spawn_position, _speed() * 1.25)


# ------------------------------------------------------------------ targets / threat (as 2D)

func _find_aggro_target() -> Node3D:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null or (player.has_method("is_dead") and player.is_dead()) or _ignore.has(player.get_instance_id()):
		return null
	if global_position.distance_to(player.global_position) <= aggro_radius:
		return player
	return null


func _get_attack_target() -> Node3D:
	var best: Node3D = null
	var best_threat := 0.0
	for id in threat_table:
		var n := instance_from_id(id) as Node3D
		if n == null or not is_instance_valid(n) or (n.has_method("is_dead") and n.is_dead()):
			continue
		if threat_table[id] > best_threat:
			best_threat = threat_table[id]
			best = n
	return best


func _enter_aggro(trigger: Node3D, alert_neighbors := true) -> void:
	state = State.AGGRO
	_attack_timer = 0.0
	if trigger and not threat_table.has(trigger.get_instance_id()):
		threat_table[trigger.get_instance_id()] = INITIAL_AGGRO_THREAT
	if alert_neighbors:
		var social := float(EnemyTypes.get_value("social_aggro_radius", 8.3))
		var camp_r := float(EnemyTypes.get_value("camp_pull_radius", 22.0))
		for other in get_tree().get_nodes_in_group(&"enemies"):
			if other == self or not other is EnemyDrone or (other as EnemyDrone).state != State.IDLE:
				continue
			if trigger and (other as EnemyDrone)._ignore.has(trigger.get_instance_id()):
				continue                      # still fooled by a Holo-Decoy: a camp mate's call doesn't undo it
			var dist := global_position.distance_to(other.global_position)
			var mate: bool = camp != null and is_instance_valid(camp) and (other as EnemyDrone).camp == camp
			if dist <= social or (mate and dist <= camp_r):
				(other as EnemyDrone)._enter_aggro(trigger, false)


func _enter_returning() -> void:
	state = State.RETURNING
	_attack_timer = 0.0


func _enter_idle() -> void:
	state = State.IDLE
	health = max_health
	threat_table.clear()
	_update_bar()
	_pick_new_wander_target()


func _pick_new_wander_target() -> void:
	var r := wander_radius if wander_radius > 0.0 else float(EnemyTypes.get_value("wander_radius", 5.0))
	_wander_target = spawn_position + Vector3(randf_range(-r, r), 0, randf_range(-r, r))
	_wander_timer = randf_range(2.0, 5.0)


## Drops `node` from the threat table (e.g. the player died or respawned, Holo-Decoy); returns home if nobody is left.
func drop_aggro_on(node: Node) -> void:
	threat_table.erase(node.get_instance_id())
	if threat_table.is_empty() and state == State.AGGRO:
		_enter_returning()


func has_threat_on(node: Node) -> bool:
	return threat_table.has(node.get_instance_id())


## Extra threat (bonus_threat_multiplier abilities).
func add_threat(node: Node, amount: float) -> void:
	threat_table[node.get_instance_id()] = float(threat_table.get(node.get_instance_id(), 0.0)) + amount


## Something hit us without damage yet (a DoT's first tick is still to come): fight it.
func notice(node: Node3D) -> void:
	if state == State.DEAD:
		return
	_ignore.erase(node.get_instance_id())
	if not threat_table.has(node.get_instance_id()):
		threat_table[node.get_instance_id()] = INITIAL_AGGRO_THREAT
	if state != State.AGGRO:
		_enter_aggro(node)


## Won't aggro on `node` for `seconds` (Holo-Decoy: it chases the decoy instead). Hitting it again ends that.
func ignore_target(node: Node, seconds: float) -> void:
	_ignore[node.get_instance_id()] = seconds


# ------------------------------------------------------------------ control effects (as 2D enemy.gd)

## The stronger slow wins; the same or stronger refreshes the duration, a weaker one is ignored.
func apply_slow(amount: float, duration: float) -> void:
	if state == State.DEAD or (_slow_timer > 0.0 and amount < _slow_amount):
		return
	_slow_amount = amount
	_slow_timer = duration
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Slowed", Color(0.55, 0.8, 1.0))


## Can't move, can still attack.
func apply_root(duration: float) -> void:
	if state == State.DEAD:
		return
	_root_timer = maxf(_root_timer, duration)
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Rooted", Color(0.55, 0.8, 1.0))


## Can't move or attack. Overrides slow / root while it lasts; they keep ticking underneath.
func apply_freeze(duration: float) -> void:
	if state == State.DEAD:
		return
	_freeze_timer = maxf(_freeze_timer, duration)
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.0, "Frozen", Color(0.55, 0.8, 1.0))


func is_controlled() -> bool:
	return _slow_timer > 0.0 or _root_timer > 0.0 or _freeze_timer > 0.0


func is_hard_controlled() -> bool:
	return _root_timer > 0.0 or _freeze_timer > 0.0


## Seconds left: {"slow", "slow_amount", "root", "freeze"} (target frame debuffs, tests).
func control_state() -> Dictionary:
	return {"slow": _slow_timer, "slow_amount": _slow_amount, "root": _root_timer, "freeze": _freeze_timer}


## Move speed now: 0 while rooted / frozen, slowed by the active slow.
func _speed() -> float:
	if _root_timer > 0.0 or _freeze_timer > 0.0:
		return 0.0
	return move_speed * (1.0 - _slow_amount if _slow_timer > 0.0 else 1.0)


func _tick_control(delta: float) -> void:
	_root_timer = maxf(_root_timer - delta, 0.0)
	_freeze_timer = maxf(_freeze_timer - delta, 0.0)
	if _slow_timer > 0.0:
		_slow_timer -= delta
		if _slow_timer <= 0.0:
			_slow_timer = 0.0
			_slow_amount = 0.0
	for k in _ignore.keys():
		_ignore[k] -= delta
		if _ignore[k] <= 0.0:
			_ignore.erase(k)


func _attack(target: Node3D) -> void:
	if ground:
		_ground_attack(target)
		return
	var from := _optic.global_position if _optic else aim_point()
	if not _aim.is_empty():
		from = (_aim.back() as Node3D).global_position + (-global_basis.z) * 0.3
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP
	var color := Color(1.0, 0.25, 0.15) if behavior == "melee" else Color(1.0, 0.7, 0.2)
	CombatFX.tracer(get_tree().current_scene, from, to, color, 0.05 if enemy_type == "heavy_drone" else 0.03)
	if target.has_method("take_damage"):
		target.take_damage(attack_damage, enemy_name, self, damage_type)


## Ground creatures: play the Attack clip (sped up if the attack interval is shorter); the blow lands at the strike.
func _ground_attack(target: Node3D) -> void:
	var length := 0.6
	var speed := 1.0
	if _anim and _anim.has_animation("Attack"):
		length = _anim.get_animation("Attack").length
		speed = maxf(1.0, length / maxf(attack_interval * 0.95, 0.1))
		_play_once("Attack", speed)
	get_tree().create_timer(length / speed * STRIKE_AT, false).timeout.connect(_strike.bind(target))


func _strike(target: Node3D) -> void:
	if state == State.DEAD or not is_inside_tree() or not is_instance_valid(target):
		return
	if target.has_method("is_dead") and target.is_dead():
		return
	var to: Vector3 = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP
	if behavior != "melee":
		var from := aim_point() + (-global_basis.z) * 0.6 + Vector3.UP * body_height * 0.4
		CombatFX.tracer(get_tree().current_scene, from, to, projectile_color, 0.06)
		CombatFX.sparks(get_tree().current_scene, to, 10, projectile_color, 2.5, 0.4)
	else:
		if _flat(global_position, target.global_position) > attack_range * 1.35:
			return        # stepped out of reach during the wind-up
		CombatFX.sparks(get_tree().current_scene, to, 6, Color(1.0, 0.35, 0.2), 2.0, 0.3)
	if target.has_method("take_damage"):
		target.take_damage(attack_damage, enemy_name, self, damage_type)


func _play_once(clip: String, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	_anim.speed_scale = 1.0
	_anim.play(clip, ANIM_BLEND, speed)
	_anim_lock = _anim.get_animation(clip).length / speed


# ------------------------------------------------------------------ damage / death

func take_damage(amount: float, is_crit := false, source: Node = null) -> void:
	if state == State.DEAD:
		return
	FloatingText3D.spawn_damage(self, aim_point() + Vector3.UP * 0.6, amount, is_crit)
	if source and source.is_in_group(&"player"):                        # the combat log
		Chat.instance().combat("You %s %s for %.0f." % ["crit" if is_crit else "hit", enemy_name, amount])
	health = maxf(health - amount, 0.0)
	_flash_timer = FLASH_TIME
	if source:
		threat_table[source.get_instance_id()] = float(threat_table.get(source.get_instance_id(), 0.0)) + amount
		_ignore.erase(source.get_instance_id())
		_killer = source
	_update_bar()
	if ground and health > 0.0 and _anim and _anim.current_animation != "Attack":
		_play_once("Hit")
	if state != State.AGGRO and source is Node3D:
		_enter_aggro(source)
	if health <= 0.0:
		_die()


func _die() -> void:
	state = State.DEAD
	remove_from_group(&"enemies")
	collision_layer = 0
	if Targeting.instance().current_target == self:
		Targeting.instance().clear_target()
	_nameplate.visible = false
	_bar_bg.visible = false
	_bar_fill.visible = false
	_ring.visible = false
	var scene := get_tree().current_scene
	var centre := aim_point()
	var by_player := _killer != null and is_instance_valid(_killer) and _killer.is_in_group(&"player")
	var corpse := LootCorpse.new()
	corpse.name = "Corpse_%s" % name
	var loot := LootGenerator.roll(enemy_type, level) if by_player else {}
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
	ql.record_kill(enemy_type)
	var xp := KillXP.for_kill(PlayerStats.level_for_xp(ql.xp), level, elite)
	if xp > 0.0:
		ql.grant(xp, 0)
		ql.notify.emit("%s was defeated! (+%.0f XP)" % [enemy_name, xp], "xp")
	else:
		ql.notify.emit("%s was defeated!" % enemy_name, "xp")      # gray: no XP


func _body_radius() -> float:
	return float(EnemyTypes.get_enemy_data(enemy_type).get("body_radius", 0.5))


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

func _move_toward(point: Vector3, speed: float) -> void:
	var dir := Vector3.ZERO
	if speed > 0.0:
		var map := get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			if _last_path_target.distance_to(point) > REPATH_DISTANCE and _take_query():
				_query.map = map
				_query.start_position = global_position
				_query.target_position = point
				NavigationServer3D.query_path(_query, _query_result)
				nav_path = _query_result.path
				_path_index = 0
				_last_path_target = point
			dir = (_next_waypoint(point) - global_position) * Vector3(1, 0, 1)
		else:
			dir = (point - global_position) * Vector3(1, 0, 1)
	var vel := dir.normalized() * speed if dir.length() > 0.05 else Vector3.ZERO
	vel += _separation()
	# hover: hold hover_height over whatever is below
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * (hover_height + 0.5),
			global_position + Vector3.DOWN * 6.0, WORLD_LAYER, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		vel.y = clampf((hit.position.y - global_position.y) * 6.0, -4.0, 4.0)
	velocity = vel
	move_and_slide()


## Next point to fly to along nav_path (skipping waypoints already reached). Straight at `destination` without a
## path, or for the last stretch once the path's end is reached (the destination may have shifted < REPATH_DISTANCE
## since the query).
func _next_waypoint(destination: Vector3) -> Vector3:
	if nav_path.is_empty():
		return destination
	while _path_index < nav_path.size() - 1 and _flat(global_position, nav_path[_path_index]) < WAYPOINT_REACHED:
		_path_index += 1
	var end := nav_path[nav_path.size() - 1]
	if _path_index == nav_path.size() - 1 and _flat(global_position, end) < WAYPOINT_REACHED 			and _flat(end, destination) < REPATH_DISTANCE:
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


func _separation() -> Vector3:
	var push := Vector3.ZERO
	for other in get_tree().get_nodes_in_group(&"enemies"):
		if other == self:
			continue
		var off := (global_position - (other as Node3D).global_position) * Vector3(1, 0, 1)
		var d := off.length()
		if d < SEPARATION_RADIUS:
			push += (off / d if d > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, get_instance_id() % 360)) * (1.0 - d / SEPARATION_RADIUS)
	return push * SEPARATION_FORCE


func _animate(delta: float) -> void:
	if ground:
		_animate_clips(delta)
	else:
		_model.position.y = 0.12 * sin(_t * 2.2 + _bob_phase)
	var look_dir := Vector3.ZERO
	var target := _get_attack_target() if state == State.AGGRO else null
	if target:
		look_dir = (target.global_position - global_position) * Vector3(1, 0, 1)
	elif Vector3(velocity.x, 0, velocity.z).length() > 0.1:
		look_dir = Vector3(velocity.x, 0, velocity.z)
	if look_dir.length() > 0.01:
		var yaw := atan2(-look_dir.x, -look_dir.z)
		rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-TURN_SPEED * delta))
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
	if speed > 0.15:
		if speed < move_speed * 0.6 and _anim.has_animation("Walk"):
			clip = "Walk"
			rate = clampf(speed / maxf(move_speed * WANDER_SPEED_FACTOR, 0.1), 0.6, 1.8)
		else:
			clip = "Run" if _anim.has_animation("Run") else "Walk"
			rate = clampf(speed / maxf(move_speed, 0.1), 0.7, 1.6)
	_anim.speed_scale = rate
	if _anim.current_animation != clip:
		_anim.play(clip, ANIM_BLEND)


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
	_bar_bg = _bar_quad(Color(0.05, 0.05, 0.06, 0.85), 1.0)
	_bar_bg.position.y = top
	_bar_fill = _bar_quad(Color(0.9, 0.2, 0.2, 1.0), 0.0)
	_bar_fill.position.y = top
	_update_bar()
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
	m.render_priority = int(offset == 0.0)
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
	(_bar_fill.mesh as QuadMesh).size.x = maxf(ratio, 0.001)
	(_bar_fill.mesh as QuadMesh).center_offset.x = -(1.0 - ratio) * 0.5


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
