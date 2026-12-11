class_name CinderRat
extends EnemyDrone
## A Cinder Rat: one of the human looters and mercenaries picking over the Ashen Reaches (enemy_types.json category
## cinder_rat, locomotion "humanoid"). The EnemyDrone AI on a character-system body:
##   model     CharacterBuilder human, seeded by the node name (the same slot looks the same after a respawn): a
##             random face, hair and skin unless the type's look fixes them, a war stripe, the ragged line worn (wear
##             and a random pick of wear_extra, at gear_tier; on a library with the type's pack_outfits -- v7 -- one of
##             them is the body and only wear's helmet / gloves / pauldrons / belt go over it), the type's weapon in the hand (GearCatalog.attach);
##             the shared humanoid clips under the names the AI plays (Idle = idle_clip, Attack = attack_clip, Hit,
##             Death, Walk, Run); scale for the Bruiser
##   patrol    patrol_points (set by the spawn point): idle Rats walk the route instead of milling about
##   call      aggro shouts for help: idle Cinder Rats within call_radius join in
##   cover     behavior "ranged_cover" (Gunners, Vex): shoot from points at preferred_range, close to something solid,
##             with a clear line of fire to the target, clear of the other Rats' spots; move to a new one every few
##             seconds, or when the shot is blocked
##   flee      once, under FLEE_BELOW health: flee_chance to run for FLEE_TIME (slower than a run, as in WoW) -- to the
##             nearest idle Cinder Rat within HELP_RANGE if there is one, pulling it and its mates in when it gets
##             there ("Help!"), else away from the target -- then back into the fight. The Brood and beasts never flee
##   attacks   the weapon's swing / shot lands on the clip's impact frame (IMPACT, per attack clip); shots and grenades
##             leave from the weapon's muzzle socket (the right hand without a weapon)
##   armor     the type's armor fraction of every hit is ignored (the Bruiser's scrap plate)
##   grenade   (Torchman) the attack is a FireGrenade: a ring where it lands, the blast telegraph seconds later
##   vex       (mechanic "vex", Vex Harrow) a smoke bomb and a jump to a new spot every smoke_interval seconds; at
##             half health he calls his guards (the types in guards). A reset (leash) sends the guards away.

const FLEE_BELOW := 0.3
const FLEE_TIME := 3.5
const FLEE_SPEED := 0.8
const HELP_RANGE := 40.0
## Running to a mate for help keeps the flight going this long at most.
const FLEE_HELP_MAX := 8.0
const COVER_REPICK := Vector2(4.0, 6.0)
## Seconds to reach a firing spot before picking another.
const TRAVEL_GIVE_UP := 6.0
const COVER_SAMPLES := 12
const EYE_HEIGHT := 1.45
const CALLS := ["Over here!", "Rats, on me!", "Fresh meat!", "Get 'em!", "Intruder!"]
const FLEE_SHOUTS := ["I'm out!", "Not worth it!", "Cover me!"]
## The humanoid clip each AI clip name plays when the type doesn't say.
const CLIPS := {"Idle": "Idle", "Walk": "Walk", "Run": "Run", "Attack": "Punch_Right", "Hit": "Hit_Chest", "Death": "Death_Fall"}
## Where CLIPS' source isn't in the library (v4 bodies: no Quaternius clips), the one it used to be.
const FALLBACK := {"Hit": "HitRecieve", "Death": "Death"}
## Where each attack clip's blow lands (fraction of the clip): the striking hand furthest forward (the slash's
## follow-through, the punch's full extension); the pistol fires on its first recoil frame.
const IMPACT := {"Sword_Slash": 0.33, "Punch_Right": 0.68, "Gun_Shoot": 0.1, "Rifle_Shoot": 0.05}

## Clip set per (idle clip, attack clip): duplicates, so the shared library's loop modes stay as they are.
static var _libraries := {}

var armor := 0.0
var call_radius := 16.0
var flee_chance := 0.0
var grenade: Dictionary = {}
var mechanic := ""
## World points the Rat walks in a loop while idle (EnemySpawnPoint.patrol_points); empty = wander as usual.
var patrol_points: Array[Vector3] = []
var fled := false
var guards: Array[EnemyDrone] = []
var guards_called := false

var _patrol_index := 0
var _flee_timer := 0.0
var _cover_point := Vector3.INF
var _cover_timer := 0.0
var _travel_timer := 0.0
var _smoke_interval := 14.0
var _smoke_timer := 0.0
## The idle Rat a fleeing one runs to for help.
var _help: CinderRat
var _fled_for := 0.0
var _weapon: Node3D


func _ready() -> void:
	var data := EnemyTypes.get_enemy_data(enemy_type)
	armor = clampf(float(data.get("armor", 0.0)), 0.0, 0.9)
	call_radius = float(data.get("call_radius", 16.0))
	flee_chance = float(data.get("flee_chance", 0.0))
	grenade = data.get("grenade", {})
	mechanic = String(data.get("mechanic", ""))
	_smoke_interval = float(data.get("smoke_interval", 14.0))
	_smoke_timer = _smoke_interval * 0.6
	attack_impact = float(IMPACT.get(String(data.get("attack_clip", "Punch_Right")), 0.5))
	ichor_color = Color(0.55, 0.06, 0.04)
	super._ready()


## The human: appearance, worn ragged gear, the weapon, the clip set.
func _build_model(data: Dictionary) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(name) + enemy_type)
	var body := String(data.get("body_type", "masculine" if rng.randf() < 0.7 else "feminine"))
	var app := CharacterAppearance.default_for(body)
	var look: Dictionary = data.get("look", {})
	app.head = CharacterParts.migrated(String(look.get("head", _pick(rng, CharacterParts.parts_for(body, "head")))))
	app.hair = CharacterParts.migrated(String(look.get("hair", "" if rng.randf() < 0.25 else _pick(rng, CharacterParts.parts_for(body, "hair")))))
	app.brows = _pick(rng, CharacterParts.parts_for(body, "brows", ["player"], app.head))
	app.facial_hair = CharacterParts.migrated(String(look.get("facial_hair", _pick(rng, CharacterParts.parts_for(body, "facial_hair", ["player"], app.head))
		if body == "masculine" and rng.randf() < 0.55 else "")))
	app.scar = CharacterParts.migrated(String(look.get("scar", _pick(rng, CharacterParts.parts_for(body, "scar", ["player"], app.head)) if rng.randf() < 0.4 else "")))
	app.face_paint = CharacterParts.fit(CharacterParts.migrated("%s_face_paint_war_stripe_standard" % body.left(1)), app.head)
	app.eyewear = ""
	app.piercing = ""
	app.skin_tone = CharacterAppearance.SKIN_TONES[rng.randi() % CharacterAppearance.SKIN_TONES.size()]
	app.hair_color = CharacterAppearance.pick_hair(rng)
	# the body under the gear: one of the type's pack outfits, where the library has it (v7)
	var outfits: Array = (data.get("pack_outfits", []) as Array).filter(func(o: String) -> bool:
		return CharacterParts.outfit_part(body, o, "torso") != "")
	var outfit := _pick(rng, outfits)
	if outfit != "":
		for slot in ["torso", "legs", "feet"]:
			var pid := CharacterParts.outfit_part(body, outfit, slot)
			if pid != "":
				app.set(slot, pid)
	var model := CharacterBuilder.build(app)
	var tier := String(data.get("gear_tier", "standard_issue"))
	var worn := {}
	var pieces: Array = data.get("wear", []).duplicate()
	if outfit != "":                              # (the outfit is the chest, legs and boots)
		pieces = pieces.filter(func(g: String) -> bool:
			return not String(GearCatalog.item(g).get("slot", "")) in ["chestplate", "legs", "boots"])
	for extra in data.get("wear_extra", []):
		if rng.randf() < 0.5:
			pieces.append(extra)
	for gear_id in pieces:
		var it := Item.new()
		it.gear_id = String(gear_id)
		it.slot_type = String(GearCatalog.item(it.gear_id).get("slot", "torso"))
		it.rarity = Item.rarity_from(tier)
		worn[it.slot_type] = it
	CharacterGear.apply(model, worn)
	var weapon := String(data.get("weapon", ""))
	if weapon != "" and GearCatalog.has(weapon):
		_weapon = GearCatalog.attach(model, weapon, String(data.get("weapon_tier", "standard_issue")))
	model.basis = model.basis.scaled(Vector3.ONE * float(data.get("scale", 1.0)))
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	model.add_child(_anim)
	_anim.root_node = NodePath("..")
	var idle := String(data.get("idle_clip", "Idle"))
	var attack := String(data.get("attack_clip", "Punch_Right"))
	# a two-handed weapon (a rifle, the scattergun): the rifle stance and shot, the left hand on its foregrip
	if _weapon and GearCatalog.is_two_handed(weapon) and CharacterCatalog.animation_library().has_animation("Rifle_Idle"):
		idle = "Rifle_Idle"
		attack = "Rifle_Shoot"
		var grip := RifleGrip.setup(model.get_node_or_null("%GeneralSkeleton") as Skeleton3D, _weapon, weapon)
		if grip:
			grip.weight = 1.0
	_anim.add_animation_library(&"", _clip_set(idle, attack))
	return model


static func _pick(rng: RandomNumberGenerator, ids: Array) -> String:
	return String(ids[rng.randi() % ids.size()]) if not ids.is_empty() else ""


static func _clip_set(idle: String, attack: String) -> AnimationLibrary:
	var key := idle + "|" + attack
	if _libraries.has(key):
		return _libraries[key]
	var src := CharacterCatalog.animation_library()
	var lib := AnimationLibrary.new()
	for clip: String in CLIPS:
		var from: String = {"Idle": idle, "Attack": attack}.get(clip, CLIPS[clip])
		if not src.has_animation(from):
			from = CLIPS[clip]
		if not src.has_animation(from):
			from = String(FALLBACK.get(clip, from))
		if src.has_animation(from):
			var a := src.get_animation(from).duplicate() as Animation
			a.loop_mode = Animation.LOOP_LINEAR if clip in ["Idle", "Walk", "Run"] else Animation.LOOP_NONE
			lib.add_animation(clip, a)
	_libraries[key] = lib
	return lib


# ------------------------------------------------------------------ AI

func _pick_new_wander_target() -> void:
	if patrol_points.is_empty():
		super._pick_new_wander_target()
		return
	_patrol_index = (_patrol_index + 1) % patrol_points.size()
	_wander_target = patrol_points[_patrol_index]
	_wander_timer = 30.0       # walk the leg (a stuck Rat moves on after this)


func _enter_aggro(trigger: Node3D, alert_neighbors := true) -> void:
	if state == State.RETURNING or state == State.DEAD:
		return
	var was_idle := state != State.AGGRO
	var callable: Array[CinderRat] = []
	if alert_neighbors and was_idle and call_radius > 0.0:
		for other in get_tree().get_nodes_in_group(&"enemies"):
			if other != self and other is CinderRat and (other as CinderRat).state == State.IDLE \
					and global_position.distance_to(other.global_position) <= call_radius:
				callable.append(other as CinderRat)
	super._enter_aggro(trigger, alert_neighbors)
	var posture := PostureModifier.of(_model)
	if posture:
		posture.set_target(PostureModifier.COMBAT)     # fighting: the attacks keep their lean
	for other in callable:
		if other.state != State.AGGRO:
			other._enter_aggro(trigger, false)
	if not callable.is_empty():
		shout(CALLS[randi() % CALLS.size()])


func _enter_idle() -> void:
	super._enter_idle()
	var posture := PostureModifier.of(_model)
	if posture:
		posture.set_target(1.0)
	fled = false
	_flee_timer = 0.0
	_help = null
	_cover_point = Vector3.INF
	if mechanic == "vex":
		_smoke_timer = _smoke_interval * 0.6
		guards_called = false
		for g in guards:
			if is_instance_valid(g) and not g.is_dead():
				g.queue_free()
		guards.clear()


func uses_ring() -> bool:
	return super.uses_ring() and _flee_timer <= 0.0


func _eye_height() -> float:
	return EYE_HEIGHT * float(EnemyTypes.get_enemy_data(enemy_type).get("scale", 1.0))


## Shots and grenades leave from the weapon's muzzle (the right hand without one).
func muzzle_point() -> Vector3:
	var m := GearCatalog.muzzle(_weapon) if _weapon and is_instance_valid(_weapon) else null
	if m:
		return m.global_position
	var sk := _model.find_child("GeneralSkeleton", true, false) as Skeleton3D if _model else null
	var hand := sk.find_bone("RightHand") if sk else -1
	if hand >= 0:
		return sk.global_transform * sk.get_bone_global_pose(hand).origin
	return aim_point() + Vector3.UP * 0.6 + (-global_basis.z) * 0.4


func _fight(delta: float, target: Node3D) -> void:
	if _flee_timer > 0.0:
		_flee_timer -= delta
		_fled_for += delta
		var dest := global_position + ((global_position - target.global_position) * Vector3(1, 0, 1)).normalized() * 4.0
		if _help and is_instance_valid(_help) and _help.state == State.IDLE:
			dest = _help.global_position
			if _fled_for < FLEE_HELP_MAX:
				_flee_timer = maxf(_flee_timer, 0.2)      # keeps running until it's close enough to be heard
			if _flat(global_position, dest) < call_radius:
				_call_for_help(target)
				_help = null
				_flee_timer = minf(_flee_timer, 1.0)
		_move_toward(dest, _speed() * FLEE_SPEED)
		_face_moving(delta)
		return
	if mechanic == "vex":
		_smoke_timer -= delta
		if _smoke_timer <= 0.0 and _freeze_timer <= 0.0:
			_smoke_timer = _smoke_interval
			smoke_and_reposition()
	if behavior == "ranged_cover":
		_process_cover(delta, target)
	else:
		super._fight(delta, target)


## Ranged Rats: hold a firing spot near cover; shoot only from it (and only with a clear line).
func _process_cover(delta: float, target: Node3D) -> void:
	# (a pick is ~100 rays and a dozen navmesh look-ups: it shares the mobs' per-frame query budget, so a whole room
	# of Rats noticing you at once spreads its picks over a few frames instead of stalling one)
	if (_cover_point == Vector3.INF or _cover_timer <= 0.0 or _flat(_cover_point, target.global_position) > attack_range) \
			and _take_query():
		_cover_point = pick_cover(target)
		_cover_timer = randf_range(COVER_REPICK.x, COVER_REPICK.y)
		_travel_timer = TRAVEL_GIVE_UP
	if _cover_point == Vector3.INF:      # (no pick yet: hold still a frame and face the target)
		_move_toward(global_position, 0.0)
		_face(target, delta)
		return
	_spot = _cover_point                 # (kept clear by the other mobs' spot picks)
	if _flat(global_position, _cover_point) > 0.9:
		_move_toward(_cover_point, _speed())
		_swing_cd = maxf(_swing_cd, minf(attack_interval * 0.5, 0.6))     # a moment to settle before the first shot
		if _flat(global_position, _cover_point) < 3.0:
			_face(target, delta)
		else:
			_face_moving(delta)
		_travel_timer -= delta
		if _travel_timer <= 0.0:
			_cover_timer = 0.0           # can't get there: another spot
		_check_reach(delta, false)
		return
	_cover_timer -= delta                # (the stay counts once there: it shoots before moving on)
	_move_toward(global_position, 0.0)
	_face(target, delta)
	_check_reach(delta, true)
	if _freeze_timer > 0.0 or _sleep_timer > 0.0 or _swing_cd > 0.0 or not is_facing(target):
		return
	if not has_line_of_fire(global_position, target):
		_cover_timer = 0.0           # blocked: find another spot
		return
	_try_attack(target)


## A firing spot for fighting `target`: on the navmesh, at about preferred_range, a clear line to the target, as close
## to walls / crates as can be found, not too far to walk. Falls back to a point straight towards the target.
func pick_cover(target: Node3D) -> Vector3:
	var tp := target.global_position
	var map := nav_map()
	var nav_ready := NavigationServer3D.map_get_iteration_id(map) > 0
	var bearing := atan2(global_position.x - tp.x, global_position.z - tp.z)
	var best := Vector3.INF
	var best_score := -INF
	for i in COVER_SAMPLES:
		var ang := bearing + randf_range(-1.3, 1.3)
		var dist := clampf(preferred_range + randf_range(-2.5, 2.5), 4.0, attack_range * 0.9)
		var p := tp + Vector3(sin(ang), 0, cos(ang)) * dist
		if nav_ready:
			p = NavigationServer3D.map_get_closest_point(map, p)
		if _flat(p, spawn_position) > leash_range * 0.8 or not has_line_of_fire(p, target) or _crowded(p):
			continue
		var score := cover_at(p) * 1.5 - _flat(global_position, p) * 0.12 - absf(_flat(p, tp) - preferred_range) * 0.3
		if score > best_score:
			best_score = score
			best = p
	if best == Vector3.INF:
		var toward := (tp - global_position) * Vector3(1, 0, 1)
		best = global_position + toward.normalized() * minf(toward.length() * 0.5, 4.0)
	return best


## How much is solid around `p` at waist height (0..8: short horizontal rays that hit the world).
func cover_at(p: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	var n := 0
	for i in 8:
		var dir := Vector3(sin(TAU * i / 8.0), 0, cos(TAU * i / 8.0))
		var from := p + Vector3.UP * 0.8
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 1.8, WORLD_LAYER, [get_rid()])
		if not space.intersect_ray(q).is_empty():
			n += 1
	return n


func _strike(target: Node3D) -> void:
	if grenade.is_empty() or state == State.DEAD or not is_inside_tree() or not is_instance_valid(target):
		super._strike(target)
		return
	FireGrenade.throw(get_tree().current_scene, muzzle_point(), target.global_position, float(grenade.get("radius", 3.2)),
		float(grenade.get("telegraph", 1.4)), attack_damage, enemy_name, self, projectile_color)


func take_damage(amount: float, is_crit := false, source: Node = null) -> void:
	if state == State.DEAD:
		return
	super.take_damage(amount * (1.0 - armor), is_crit, source)
	if state == State.DEAD:
		return
	var frac := health / max_health
	if not fled and frac < FLEE_BELOW and flee_chance > 0.0:
		fled = true
		if randf() < flee_chance:
			flee()
	if mechanic == "vex" and not guards_called and frac <= 0.5:
		call_guards()


## Runs from the fight for FLEE_TIME (then comes back): to the nearest idle Rat for help if one is near enough.
func flee() -> void:
	_flee_timer = FLEE_TIME
	_fled_for = 0.0
	_cancel_swing()
	_cancel_cast()
	_help = null
	var best := HELP_RANGE
	for other in get_tree().get_nodes_in_group(&"enemies"):
		if other != self and other is CinderRat and (other as CinderRat).state == State.IDLE:
			var d := _flat(global_position, (other as Node3D).global_position)
			if d < best:
				best = d
				_help = other
	shout(FLEE_SHOUTS[randi() % FLEE_SHOUTS.size()])


## Pulls the idle Cinder Rats within call_radius into the fight against `target`.
func _call_for_help(target: Node3D) -> void:
	var called := 0
	for other in get_tree().get_nodes_in_group(&"enemies"):
		if other != self and other is CinderRat and (other as CinderRat).state == State.IDLE \
				and _flat(global_position, (other as Node3D).global_position) <= call_radius:
			(other as CinderRat)._enter_aggro(target, false)
			called += 1
	if called > 0:
		shout("Help!")


func is_fleeing() -> bool:
	return _flee_timer > 0.0


## A line over the head (and, for named Rats, in the chat's say tab).
func shout(text: String) -> void:
	FloatingText3D.spawn_text(self, aim_point() + Vector3.UP * 1.3, text, Color(1.0, 0.62, 0.3))
	if elite:
		Chat.instance().post(Chat.message("say", text, enemy_name))


# ------------------------------------------------------------------ Vex Harrow

## Vex: a smoke bomb where he stands, and he's somewhere else 5-8 m away when it clears.
func smoke_and_reposition() -> void:
	var scene := get_tree().current_scene
	CombatFX.smoke(scene, global_position + Vector3.UP * 0.6, 34, 3.5)
	CombatFX.sparks(scene, global_position + Vector3.UP * 0.5, 18, Color(0.75, 0.75, 0.7), 3.0, 0.5)
	var map := nav_map()
	var dest := global_position
	for i in 8:
		var ang := randf() * TAU
		var p := global_position + Vector3(sin(ang), 0, cos(ang)) * randf_range(5.0, 8.0)
		if NavigationServer3D.map_get_iteration_id(map) > 0:
			p = NavigationServer3D.map_get_closest_point(map, p)
		if _flat(p, global_position) >= 4.0 and _flat(p, spawn_position) < leash_range * 0.7 and absf(p.y - global_position.y) < 2.0:
			dest = p
			break
	global_position = dest
	nav_path.clear()
	_last_path_target = Vector3.INF
	_cover_point = Vector3.INF
	_spot = Vector3.INF
	_anchor = Vector3.INF
	CombatFX.smoke(scene, dest + Vector3.UP * 0.6, 16, 2.0)
	shout(["Catch me if you can.", "Too slow!", "Over here, genius."][randi() % 3])


## Vex at half health: his guards come running (spawned beside him, straight into the fight).
func call_guards() -> void:
	guards_called = true
	shout("Guards! Get in here!")
	var data := EnemyTypes.get_enemy_data(enemy_type)
	var target := _get_attack_target()
	var i := 0
	for type in data.get("guards", []):
		var g := EnemySpawnPoint.create_enemy(String(type))
		g.name = "%s_Guard%d" % [name, i + 1]
		g.level = maxi(level - 2, 1)
		var ang := TAU * i / maxf(data.guards.size(), 1) + randf()
		g.position = global_position + Vector3(sin(ang), 0.3, cos(ang)) * 3.0
		get_parent().add_child(g)
		guards.append(g)
		if target:
			g.call_deferred("_enter_aggro", target, false)
		i += 1
