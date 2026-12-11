class_name Companion
extends CharacterBody3D
## An AI party member (CompanionParty: /party in debug builds -- built so it can become an optional "solo dungeon"
## party later). Made from the same systems as the player:
##   body      a CharacterBuilder human (seeded look), its class's starter outfit worn and its weapon in the hand,
##             the shared humanoid clips (idle in its class's combat stance, run, the class's attack, death)
##   kit       PlayerStats at its leader's level, its spec's talents spent (setup(): as a player chasing the capstone
##             would), gear made for that level (LootGenerator, its class's main attribute), every class and spec
##             ability up to its level trained, its class resource -- and the player's own AbilitySystem running it
##             (combat_target(): whom the brain points it at; equipped_weapon(): its own; knows_ability())
##   combat    takes hits as the player does (dodge / block, Armor, shields, damage reduction), heals, dies (stays down
##             until the party is out of combat: CompanionParty revives it), and is in Party.members() -- the dungeon's
##             party scaling, bosses' mechanics and wipe checks count it
##   brain     CompanionBrain by role (tank / healer / dps): following, fighting, healing, dodging
## Moves on the navigation map under it (a dungeon instance's own, else the zone's) and never body-blocks anyone
## (collision_layer 0: it walks on the world, nothing walks into it).

signal health_changed(health: float, max_health: float)
signal died

const RUN_SPEED := 5.2
const JUMP_VELOCITY := 5.6
const ACCEL := 30.0
const TURN := 10.0
const REPATH := 0.4
## Out-of-combat regeneration, as the player's (data/classes.json health_regen).
const REGEN_DELAY := 6.0
## Names by spec (the party frames, the nameplate).
const NAMES := {"vanguard": "Tova Brannick", "biosmith": "Ezra Lind", "starblade": "Kai Mercer", "marksman": "Sable Quint",
	"plaguebringer": "Maren Holt", "suppressor": "Rook Ashby"}
const MAIN_SLOTS := ["headgear", "shoulders", "chestplate", "gloves", "belt", "legs", "boots", "neural_link", "implant", "augment"]
## The weapon each class carries (LootGenerator base names) and the tank's shield.
const WEAPON_BASE := {"soldier": "Blade", "operator": "Pulse Pistol", "corpsman": "Scrap Injector"}
const CLIPS := {"Run": "Run", "Hit": "HitRecieve", "Death": "Death"}

var _ability_clip := ""
var _ability_fired := false
var _stride := 0.0
var spec := ""
var role := "dps"
var display_name := ""
var class_id := ""
var leader: Node3D
var stats: PlayerStats
var abilities: AbilitySystem
var resource: ResourcePool
var shield: AbsorbShield
var gear := Equipment.new()
var health := 100.0
var max_health := 100.0
## Whom it fights or heals now (set by the brain; the AbilitySystem asks combat_target()).
var target: Node3D
var brain: CompanionBrain
var talents: Talents
var model: Node3D
var _dead := false
var _anim: AnimationPlayer
var _anim_lock := 0.0
var _hand: Node3D
var _nameplate: Label3D
var _dest := Vector3.INF
var _speed := 0.0
var _path := PackedVector3Array()
var _path_i := 0
## The path was cut short at a waiting boss's room (_clip_path): it stops at its end instead of going on to _dest.
var _clipped := false
## How long (s) its way has been stopped at a waiting boss's room (CompanionParty: past CLIPPED_CATCH_UP it catches up).
var clipped_for := 0.0
var _path_for := Vector3.INF
var _repath := 0.0
var _since_hit := 99.0
var _face := Vector3.INF
## Holding a spot (the brain: in cover from a roar): move_to() is ignored until it lets go.
var pinned := false
## Hits taken by what hit it (tests: did it stay out of the roar?).
var hits_by := {}


## Makes it: `spec_id` (vanguard, biosmith ...), at `level`, following `who`; `seed` picks its look.
func setup(spec_id: String, level: int, who: Node3D, seed: int) -> void:
	spec = spec_id
	leader = who
	class_id = spec_class(spec_id)
	display_name = String(NAMES.get(spec_id, spec_id.capitalize()))
	name = "Companion_" + spec_id.capitalize()
	var sd: Dictionary = PlayerStats.class_table()[class_id].specs[spec_id]
	var r := String(sd.get("role", "")).to_lower()
	role = "tank" if r == "tank" else ("healer" if r == "healer" else "dps")
	stats = PlayerStats.new(class_id)
	talents = Talents.new(class_id)
	stats.talent_override = talents
	stats.level = level
	_spend_talents(level)
	_make_gear(level)
	stats.recompute(PlayerStats.xp_for_level(level), gear)
	max_health = stats.max_health
	health = max_health
	set_meta(&"seed", seed)


## The class a spec belongs to ("" if none).
static func spec_class(spec_id: String) -> String:
	for c in PlayerStats.class_table():
		var d: Variant = PlayerStats.class_table()[c]
		if d is Dictionary and (d as Dictionary).get("specs", {}).has(spec_id):
			return String(c)
	return ""


## The spec's colour (classes.json specs.<id>.color).
func spec_color() -> Color:
	var c: Array = PlayerStats.class_table()[class_id].specs[spec].get("color", [0.8, 0.8, 0.8])
	return Color(c[0], c[1], c[2])


func spec_name() -> String:
	return String(PlayerStats.class_table()[class_id].specs[spec].get("display_name", spec.capitalize()))


func _spend_talents(level: int) -> void:
	for i in Talents.points_for_level(level):
		var best: Dictionary = {}
		var best_score := -1
		for n: Dictionary in Talents.tree(spec).nodes:
			if not talents.can_add(spec, String(n.id), level):
				continue
			var score := int(n.tier) * 10 + (5 if n.has("ability") else 0)
			if score > best_score:
				best = n
				best_score = score
		if best.is_empty():
			return
		talents.add(spec, String(best.id), level)


## Gear for its level, what questing to it would have left you wearing: every armour slot Field-Tested (most drops and
## rewards on the way), the weapon Reclaimed from level 10 (the piece you'd have upgraded); the budget's attribute moved
## onto its class's main one (a tank keeps a share as Vitality); the chest, legs and boots wear its class's starter
## outfit's look. (Not dungeon gear: the Underdeep is tuned for a party in this.)
func _make_gear(level: int) -> void:
	var rarity := Item.Rarity.FIELD_TESTED
	var main := String(PlayerStats.class_table()[class_id].get("auto_attack_scaling", "power"))
	var looks := {}
	for it in PlayerStats.starter_outfit(class_id):
		looks[it.slot_type] = it.gear_id
	for slot in MAIN_SLOTS:
		var it := LootGenerator.generate_item(level, rarity, slot, "", Item.Rarity.RECLAIMED)
		_focus_stats(it, main)
		if looks.has(slot):
			it.gear_id = String(looks[slot])
		gear.slots[slot] = it
	var w := LootGenerator.generate_item(level, Item.Rarity.RECLAIMED if level >= 10 else rarity, "primary_weapon",
		String(WEAPON_BASE.get(class_id, "")), Item.Rarity.RECLAIMED)
	_focus_stats(w, main)
	gear.slots["primary_weapon"] = w
	if role == "tank":
		var sh := LootGenerator.generate_item(level, rarity, "offhand", "Buckler", Item.Rarity.RECLAIMED)
		_focus_stats(sh, main)
		gear.slots["offhand"] = sh


func _focus_stats(it: Item, main: String) -> void:
	var total := 0.0
	for s in PlayerStats.STATS:
		total += float(it.get(s))
		it.set(s, 0.0)
	if role == "tank":
		it.set(main, roundf(total * 0.6))
		it.vitality = roundf(total * 0.6)
	else:
		it.set(main, total)
		it.vitality = roundf(total * 0.3)


func _ready() -> void:
	add_to_group(&"companions")
	add_to_group(&"party")
	collision_layer = 0                     # walks on the world; nothing walks into it
	collision_mask = 1
	floor_snap_length = 0.6
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	shield = AbsorbShield.new(self)
	resource = ResourcePool.new(stats.resource_data(), stats.resource_max)
	_build_model()
	abilities = AbilitySystem.new()
	abilities.name = "Abilities"
	abilities.caster = self
	abilities.persist_layout = false
	add_child(abilities)
	abilities.load_class(stats)
	brain = CompanionBrain.new(self)
	Telegraph.keep_off(self)


func _build_model() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(get_meta(&"seed", 1))
	var body := "feminine" if rng.randf() < 0.45 else "masculine"
	var app := CharacterAppearance.default_for(body)
	app.head = CinderRat._pick(rng, CharacterParts.parts_for(body, "head"))
	app.hair = CinderRat._pick(rng, CharacterParts.parts_for(body, "hair"))
	app.brows = CinderRat._pick(rng, CharacterParts.parts_for(body, "brows", ["player"], app.head))
	app.facial_hair = ""
	app.scar = ""
	app.face_paint = ""
	app.eyewear = ""
	app.piercing = ""
	app.skin_tone = CharacterAppearance.SKIN_TONES[rng.randi() % CharacterAppearance.SKIN_TONES.size()]
	app.hair_color = CharacterAppearance.pick_hair(rng)
	model = CharacterBuilder.build(app)
	model.name = "Model"
	add_child(model)
	model.rotation.y = PI
	CharacterGear.apply(model, gear)
	var w := equipped_weapon()
	if w and GearCatalog.has_model(w.gear_id):
		_hand = GearCatalog.attach(model, w.gear_id, GearCatalog.tier_for_rarity(w.rarity))
	else:
		var prop := String(PlayerStats.class_table()[class_id].get("held_item", ""))
		if prop != "":
			_hand = CharacterCatalog.attach_held_item(model, prop)
	var cd: Dictionary = PlayerStats.class_table()[class_id]
	var melee := String(cd.get("attack_animation", "shoot")) == "melee"
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	model.add_child(_anim)
	_anim.root_node = NodePath("..")
	var src := CharacterCatalog.animation_library()
	var lib := AnimationLibrary.new()
	var want := CLIPS.duplicate()
	want["Idle"] = String(cd.get("idle_combat", "Idle_Gun"))
	want["Attack"] = "Sword_Slash" if melee else "Gun_Shoot"
	want["Cast"] = "Cast_Channel" if String(cd.get("attack_animation", "")) != "melee" and src.has_animation("Cast_Channel") \
		and class_id == "corpsman" else "Idle_Gun_Pointing"
	# a two-handed weapon: the rifle stance, shot and aim, the left hand on the foregrip while the rifle is up
	if w and GearCatalog.is_two_handed(w.gear_id) and src.has_animation("Rifle_Idle"):
		want["Idle"] = "Rifle_Idle"
		want["Attack"] = "Rifle_Shoot"
		want["Cast"] = "Rifle_Aim"
		var grip := RifleGrip.setup(model.get_node_or_null("%GeneralSkeleton") as Skeleton3D, _hand, w.gear_id)
		if grip:
			_anim.current_animation_changed.connect(func(clip) -> void:
				if is_instance_valid(grip):
					grip.weight = 1.0 if String(clip) in ["Idle", "Attack", "Cast"] else 0.0)
	for clip: String in want:
		if src.has_animation(want[clip]):
			var a := src.get_animation(want[clip]).duplicate() as Animation
			a.loop_mode = Animation.LOOP_LINEAR if clip in ["Idle", "Run", "Cast"] else Animation.LOOP_NONE
			lib.add_animation(clip, a)
	for e: Dictionary in CombatJuice.instance().juice.values():     # every ability's own clip (begin_ability)
		var c := String(e.get("clip", ""))
		if c != "" and c != "shoot" and not lib.has_animation(c) and src.has_animation(c):
			lib.add_animation(c, src.get_animation(c))
	_anim.add_animation_library(&"", lib)
	_anim.play("Idle")
	_nameplate = Label3D.new()
	_nameplate.name = "Nameplate"
	_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_nameplate.font_size = 34
	_nameplate.outline_size = 10
	_nameplate.pixel_size = 0.005
	_nameplate.modulate = Color(0.55, 1.0, 0.6)
	_nameplate.text = display_name
	_nameplate.position.y = 2.15
	add_child(_nameplate)


# ------------------------------------------------------------------ what the AbilitySystem asks of a caster

func combat_target() -> Node:
	return target if target and is_instance_valid(target) else null


func equipped_weapon() -> Item:
	return gear.get_item("primary_weapon")


## Every class ability up to its level, every rank (all trained); spec abilities of its own spec.
func knows_ability(a: Ability) -> bool:
	return a.unlock_level <= stats.level and (a.spec_id == "" or a.spec_id == spec)


func is_dead() -> bool:
	return _dead


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.25


func los_origin() -> Vector3:
	return global_position + Vector3.UP * 1.6


func muzzle_position() -> Vector3:
	var muzzle := GearCatalog.muzzle(_hand) if _hand and is_instance_valid(_hand) else null
	if muzzle:
		return muzzle.global_position
	return global_position + Vector3.UP * 1.35 + _forward() * 0.4


func cast_hand_position() -> Vector3:
	return global_position + Vector3.UP * 1.3 + _forward() * 0.35


func get_health_fraction() -> float:
	return health / maxf(max_health, 1.0)


func on_shot(t: Node, is_ability: bool, color := Color(), animation := "", effect_source := "weapon_muzzle") -> void:
	_since_hit = 0.0
	var to: Vector3 = t.call("aim_point") if t.has_method("aim_point") else (t as Node3D).global_position
	_face = to
	var c := color if color != Color() else (Color(1.0, 0.45, 0.2) if is_ability else Color(1.0, 0.8, 0.4))
	var scene := get_tree().current_scene
	if effect_source == "cast_hand":
		_play_once("Attack")
		CombatFX.bolt(scene, cast_hand_position(), to, c)
		return
	var kind := animation if animation != "" else String(stats.class_data.get("attack_animation", "shoot"))
	_play_once("Attack")
	if kind == "melee":
		CombatFX.sparks(scene, to, 14 if is_ability else 6, c, 3.0, 0.35)
	else:
		CombatFX.tracer(scene, muzzle_position(), to, c if is_ability else Color(1.0, 0.92, 0.6), 0.04 if is_ability else 0.02, 0.1)


func on_support(t: Node3D, color: Color, _animation := "", _effect_source := "weapon_muzzle") -> void:
	var to: Vector3 = t.call("aim_point") if t.has_method("aim_point") else t.global_position + Vector3.UP * 1.3
	if t != self:
		_face = to
		CombatFX.nanite_stream(get_tree().current_scene, cast_hand_position(), to, color)
	else:
		CombatFX.sparks(get_tree().current_scene, to, 10, color, 2.0, 0.5)
	_play_once("Attack")


func apply_absorb_shield(amount: float, duration: float) -> void:
	shield.apply(amount, duration, 1.0)


func take_damage(amount: float, source_name := "Unknown", source: Node = null, damage_type := "physical") -> void:
	if _dead:
		return
	_since_hit = 0.0
	var avoid := stats.avoidance()
	if damage_type == "physical" and source != null and not avoid.is_empty():
		var roll := randf()
		if roll < float(avoid.get("dodge", 0.0)):
			abilities.on_avoid()
			return
		if roll < float(avoid.get("dodge", 0.0)) + float(avoid.get("block", 0.0)):
			abilities.on_avoid()
			amount *= 1.0 - float(avoid.get("block_reduction", 0.4))
	if damage_type == "physical":
		amount *= 1.0 - stats.armor_reduction()
	amount = shield.absorb(amount * (1.0 - abilities.damage_reduction()))
	if amount <= 0.0:
		return
	resource.on_damage_taken()
	abilities.on_hit_taken()
	hits_by[source_name] = int(hits_by.get(source_name, 0)) + 1
	health = maxf(health - amount, 0.0)
	FloatingText3D.spawn_player_hit(self, aim_point() + Vector3.UP * 0.8, amount)
	health_changed.emit(health, max_health)
	if health <= 0.0:
		_die(source_name)


func heal(amount: float) -> void:
	if _dead:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


## Back up (a revive, or the party regrouping after a fight): `fraction` of its health, its resource refilled.
func revive(fraction := 1.0) -> void:
	_dead = false
	health = max_health * clampf(fraction, 0.05, 1.0)
	shield.clear()
	resource.set_current(resource.maximum * float(stats.resource_data().get("start_fraction", 1.0)))
	_anim.play("Idle")
	_nameplate.modulate = Color(0.55, 1.0, 0.6)
	health_changed.emit(health, max_health)


func _die(source_name: String) -> void:
	_dead = true
	target = null
	abilities.interrupt_cast()
	abilities.stop_auto_attack()
	velocity = Vector3.ZERO
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e.has_method("drop_aggro_on"):
			e.drop_aggro_on(self)
	_anim.play("Death")
	_nameplate.modulate = Color(0.6, 0.6, 0.6)
	Chat.instance().notify("%s was killed by %s." % [display_name, source_name], "system")
	died.emit()


## Buffs changed its attributes (Battle Cry, Rally): max health follows, health keeps its fraction.
func refresh_stats() -> void:
	var frac := get_health_fraction()
	stats.recompute(PlayerStats.xp_for_level(stats.level), gear)
	max_health = stats.max_health
	health = clampf(max_health * frac, 1.0, max_health) if not _dead else health
	resource.set_maximum(stats.resource_max)
	health_changed.emit(health, max_health)


# ------------------------------------------------------------------ movement (the brain says where)

## Runs to `point` (on the navigation map) at `speed_scale` of a run; INF stops.
func move_to(point: Vector3, speed_scale := 1.0) -> void:
	if pinned:
		return
	_dest = point
	_speed = RUN_SPEED * speed_scale * abilities.speed_multiplier()


## `p` (a path), cut short where it would walk into the room of a boss still waiting there that its leader hasn't gone
## into (the shortest way round a fight can run through a boss's hall: walking in would pull the boss) -- it stops at
## the edge instead, and the brain picks its next spot.
func _clip_path(p: PackedVector3Array) -> PackedVector3Array:
	_clipped = false
	if p.size() < 2 or leader == null or not is_instance_valid(leader):
		return p
	var rooms: Array[BossEncounter] = []
	for e in get_tree().get_nodes_in_group(&"boss_encounter"):
		var f := e as BossEncounter
		if f and f.stage == BossEncounter.Stage.WAITING and not f.inside(leader.global_position) and not f.inside(global_position):
			rooms.append(f)
	if rooms.is_empty():
		return p
	var out := PackedVector3Array([p[0]])
	for i in range(1, p.size()):
		var n := maxi(1, ceili(p[i - 1].distance_to(p[i])))
		for k in range(1, n + 1):
			var q := p[i - 1].lerp(p[i], float(k) / n)
			if rooms.any(func(f: BossEncounter) -> bool: return f.inside(q)):
				_clipped = true
				return out
			if k == n:
				out.append(q)
			elif k % 2 == 0:
				out.append(q)                       # (samples kept: the cut lands near the edge)
	return out


## Is `p` inside the room of a boss still waiting there that its leader hasn't gone into (while it's outside it)?
## Walking in would pull the boss: a companion never does (its path stops at the edge, its dodges and spots avoid it).
func off_limits(p: Vector3) -> bool:
	if leader == null or not is_instance_valid(leader):
		return false
	for e in get_tree().get_nodes_in_group(&"boss_encounter"):
		var f := e as BossEncounter
		if f and f.stage == BossEncounter.Stage.WAITING and f.inside(p) and not f.inside(leader.global_position) and not f.inside(global_position):
			return true
	return false


## Its way to where it's going stops at a waiting boss's room (_clip_path).
func path_clipped() -> bool:
	return _clipped and moving()


func stop() -> void:
	_dest = Vector3.INF


## Turns towards `point` while standing.
func face(point: Vector3) -> void:
	_face = point


func jump() -> void:
	if is_on_floor() and not _dead:
		velocity.y = JUMP_VELOCITY


func moving() -> bool:
	return _dest != Vector3.INF and Vector2(_dest.x - global_position.x, _dest.z - global_position.z).length() > 0.4


## Puts it at `p` (following the leader through a portal, a regroup).
func teleport(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO
	_path = PackedVector3Array()
	_path_for = Vector3.INF
	_dest = Vector3.INF


## The navigation map under it: a dungeon instance's own while it's in one, else the world's.
func nav_map() -> RID:
	var u := Underdeep.current(get_tree())
	if u and u.global_position.distance_to(global_position) < Underdeep.EXTENT and u.nav_map().is_valid():
		return u.nav_map()
	return NavTiles.map_for(global_position, get_world_3d().navigation_map)


## `p` on the navigation map (p itself if there's none near).
func on_mesh(p: Vector3, within := 3.0) -> Vector3:
	var map := nav_map()
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return p
	var q := NavigationServer3D.map_get_closest_point(map, p)
	return q if q != Vector3.ZERO and q.distance_to(p) <= within else p


func _forward() -> Vector3:
	return model.global_basis.z if model else -global_basis.z          # (the model faces +Z, turned by PI)


func _physics_process(delta: float) -> void:
	_since_hit += delta
	_anim_lock = maxf(_anim_lock - delta, 0.0)
	if not _dead:
		resource.regen_multiplier = 1.0 + stats.recovery_pct() / 100.0
		resource.process(delta)
		shield.process(delta)
		if _since_hit > REGEN_DELAY and health < max_health and not abilities.in_combat():
			heal(max_health * 0.02 * delta)
		brain.tick(delta)
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	var flat := Vector3.ZERO
	if not _dead and moving():
		_repath -= delta
		if _repath <= 0.0 or _path_for.distance_to(_dest) > 1.0:
			_repath = REPATH
			_path_for = _dest
			var map := nav_map()
			_path = _clip_path(NavigationServer3D.map_get_path(map, global_position, _dest, true) if map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0 else PackedVector3Array())
			_path_i = 0
		var wp := _dest
		while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 0.5:
			_path_i += 1
		if _path_i < _path.size():
			wp = _path[_path_i]
		elif _clipped:
			wp = global_position                    # at the room's edge: no further
		flat = (wp - global_position) * Vector3(1, 0, 1)
		if flat.length() > 0.01 and off_limits(global_position + flat.normalized() * 0.6):
			flat = Vector3.ZERO                     # the next step is into a waiting boss's room: not a step further
		var left := Vector2(wp.x - global_position.x, wp.z - global_position.z).length() if _clipped else Vector2(_dest.x - global_position.x, _dest.z - global_position.z).length()
		flat = flat.normalized() * minf(_speed, left * 4.0)
		if abilities.is_casting() and not abilities.active_cast.ability.channel:
			abilities.interrupt_cast("Moved")       # moving breaks a cast, as it does the player's
	clipped_for = clipped_for + delta if path_clipped() else 0.0
	var hv := Vector3(velocity.x, 0, velocity.z).move_toward(flat, ACCEL * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	var gs := Vector2(velocity.x, velocity.z).length()
	if gs > 0.6 and is_on_floor():                  # footsteps, a little quieter than the player's
		_stride += gs * delta
		if _stride >= 1.2:
			_stride = 0.0
			CombatJuice.footstep(self, -4.0)
	# facing: where it's going, else what it's shooting at
	var look := flat if flat.length() > 0.3 else ((_face - global_position) * Vector3(1, 0, 1) if _face != Vector3.INF else Vector3.ZERO)
	if look.length() > 0.05 and not _dead:
		var yaw := atan2(-look.x, -look.z)
		model.rotation.y = lerp_angle(model.rotation.y, yaw + PI, 1.0 - exp(-TURN * delta))
	if not _dead and _anim_lock <= 0.0:
		var want := "Run" if Vector2(velocity.x, velocity.z).length() > 0.6 else ("Cast" if abilities.is_casting() else "Idle")
		if _anim.current_animation != want and _anim.has_animation(want):
			_anim.play(want, 0.15)


## AbilitySystem: `ability` is going off -- its clip (data/ability_juice.json) is what the next Attack plays; a self
## buff with no shot plays it at end_ability.
func begin_ability(ability: Ability) -> void:
	_ability_clip = String(CombatJuice.entry(ability.ability_name).get("clip", ""))
	if _ability_clip == "shoot" or (_anim and not _anim.has_animation(_ability_clip)):
		_ability_clip = ""
	_ability_fired = false


func end_ability(_ability: Ability) -> void:
	if _ability_clip != "" and not _ability_fired:
		_play_once("Attack")
	_ability_clip = ""


func _play_once(clip: String) -> void:
	if clip == "Attack" and _ability_clip != "":
		_ability_fired = true
		clip = _ability_clip
	if _anim and _anim.has_animation(clip) and not _dead:
		_anim.play(clip, 0.08)
		_anim_lock = minf(_anim.get_animation(clip).length, 0.8)
