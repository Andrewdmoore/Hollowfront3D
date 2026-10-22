class_name AbilitySystem
extends Node
## Abilities + auto-attack for one caster (ported from the 2D ability_system.gd; in 2D an autoload for the local
## player, here a child of the caster):
##  - the class's abilities (PlayerStats.class_abilities()), level-gated by unlock_level; 9 bar slots (keys 1-9)
##    holding any unlocked ability, arranged by dragging from the spellbook; the layout is saved per class
##    (QuestLog.bar_layout_for())
##  - cooldowns (per ability, so moving it on the bar doesn't reset them; `cooldowns` mirrors them per slot), a 1 s
##    global cooldown (GCD) after every ability, costs in the class resource
##  - cast times: a cast bar runs first; taking damage, moving or pressing another ability key interrupts it (no
##    effect, cost or cooldown, but the GCD stays spent, as 2D); the target is re-checked when it lands
##  - damage with stat scaling (+1% per point of the ability's scaling stat), crits (Reflex / 500 + buffs, x1.8),
##    execute / hard-CC bonuses, bonus threat, and slow / root / freeze riders on the target (EnemyDrone)
##  - the DoT engine: ticking damage-over-time effects (refresh on recast, "ramp" and "drain" subtypes, spread to a
##    nearby enemy when the target dies)
##  - area damage (around the caster or the target, every enemy in aoe_radius, each with its own crit roll)
##  - heals, the heal-over-time engine (HoTs tick on their target) and absorb shields (AbsorbShield on the target),
##    on "ally" targets: the selected friendly target if it has health (NPCs, future party members), else the caster;
##    healing makes every enemy fighting the healed target hate the healer for half the amount healed (2D heal threat)
##  - buffs (crit chance, move speed, damage reduction) with timers, on the caster or an ally with its own
##    AbilitySystem, and Holo-Decoy-style aggro drops
##  - WoW-style auto-attack with the equipped weapon (QuestLog.gear primary_weapon): its damage range every
##    weapon_speed seconds, scaled by the class's auto_attack_scaling (main attribute). The general "Attack" ability
##    (type auto_attack) toggles it on the current target, a right-click on an enemy starts it, and attacks that aren't
##    spells (effect_source weapon_muzzle / self: gun shots, Crush, Plasma Bash, Shockwave) start it if it's off. Out
##    of range / no line of sight warns once and keeps trying. A cast bar pauses a ranged weapon's swing timer until it
##    ends; a melee swing timer keeps running but the swing waits for the cast. Moving doesn't stop it.
##  - secondary stats (PlayerStats, from gear): Healing Power adds to heals, HoT ticks and absorb shields; Potency to
##    tech / spell damage (DoT ticks and cast_hand damage); Haste shortens casts, the auto-attack interval, DoT / HoT
##    tick intervals and the GCD (down to secondary_stats.gcd_floor); Critical Strike adds crit chance (damage and
##    heals); Relic effects: echo (auto-attacks may strike twice), siphon (damage heals you), bulwark (stronger heals /
##    shields), overclock (cast-bar abilities refund part of their cost)
## The caster provides: stats (PlayerStats), resource (ResourcePool), global_position, muzzle_position(),
## on_shot(target, is_ability, color, animation, effect_source), on_support(target, color, animation, effect_source)
## (effect_source: the ability's weapon_muzzle / cast_hand / self), get_rid(). Implemented
## ability types: damage, aoe_damage, damage_over_time, heal, heal_over_time, absorb_shield, buff, escape; the spec-route
## types (chain_heal, dot_detonate, dot_pandemic, trap) warn "not implemented yet" until talents are ported.

signal combat_warning(text: String)
signal cooldowns_changed
## The bar's abilities changed (drag from the spellbook, swap, clear, class load).
signal bar_changed
signal cast_started(ability: Ability)
signal cast_finished(ability: Ability)
signal cast_interrupted(ability: Ability, reason: String)
## A buff started or ran out (buff bar).
signal buffs_changed

const SLOT_COUNT := 9
const DEFAULT_SPREAD := 0.15
## Ability types whose amounts Healing Power adds to.
const HEAL_TYPES: Array[String] = ["heal", "heal_over_time", "absorb_shield"]
## Ability types that deal damage (Potency adds to the tech ones: Ability.is_tech()).
const DAMAGE_TYPES: Array[String] = ["damage", "aoe_damage", "damage_over_time"]
const GCD_DURATION := 1.0
const CRIT_MULTIPLIER := 1.8
const WORLD_LAYER := 1
## Enemies that lost the caster to a Holo-Decoy don't pick it back up for this long (they chase the decoy).
const DECOY_IGNORE := 4.0
## Healing makes enemies fighting the healed target add this fraction of the amount healed as threat on the healer.
const HEAL_THREAT_RATIO := 0.5
const IMPLEMENTED_TYPES: Array[String] = ["damage", "aoe_damage", "damage_over_time", "heal", "heal_over_time",
	"absorb_shield", "buff", "escape", "auto_attack"]

var caster  # the caster node (dynamic: stats, resource, muzzle_position(), on_shot())
## Every ability the class has (unlocked or not), data order.
var known: Array[Ability] = []
var slots: Array = []
## Seconds left per bar slot (mirrors the ability's cooldown; read-only, use set_cooldown()).
var cooldowns: Array = []
var gcd_remaining := 0.0
var auto_attack_enabled := false
## {ability, index, target, elapsed}, or empty when nothing is being cast. The cast bar reads it.
var active_cast: Dictionary = {}
## slot index -> seconds its buff / DoT has left (the bar slot glows, as 2D)
var active_slot_buffs: Dictionary = {}
## Active self buffs: {ability, remaining}.
var buffs: Array = []

## Active damage-over-time effects: {target, ability, tick_interval, tick_timer, remaining, ramp_multiplier}.
var _dots: Array = []
## Active heal-over-time effects: {target, ability, tick_timer, remaining}.
var _hots: Array = []
## ability name -> seconds of cooldown left
var _cd: Dictionary = {}
var _auto_attack_timer := 0.0
## Echo Strike extra hits so far (tests).
var echo_strikes := 0
var _out_of_range_notified := false


func _ready() -> void:
	add_to_group(&"ability_systems")
	slots.resize(SLOT_COUNT)
	cooldowns.resize(SLOT_COUNT)
	cooldowns.fill(0.0)
	if caster == null:
		caster = get_parent()


## Loads the caster's class abilities: the bar starts with the level-1 abilities (as 2D), then the saved layout.
func load_class(stats: PlayerStats) -> void:
	known = stats.class_abilities()
	var starting := known.filter(func(a: Ability) -> bool: return a.unlock_level <= 1)
	for i in SLOT_COUNT:
		slots[i] = starting[i] if i < starting.size() else null
	_cd.clear()
	active_slot_buffs.clear()
	buffs.clear()
	_dots.clear()
	_hots.clear()
	active_cast = {}
	gcd_remaining = 0.0
	auto_attack_enabled = false
	var layout: Array = QuestLog.instance().bar_layout_for(stats.class_id)
	if not layout.is_empty():
		for i in mini(layout.size(), SLOT_COUNT):
			var a := find_ability(String(layout[i]))
			slots[i] = a if a and a.is_unlocked(_level()) else null
	for i in SLOT_COUNT:
		cooldowns[i] = 0.0
	bar_changed.emit()
	cooldowns_changed.emit()


func find_ability(ability_name: String) -> Ability:
	for a in known:
		if a.ability_name == ability_name:
			return a
	return null


## Abilities the caster's level has unlocked that aren't on the bar yet.
func newly_unlocked(old_level: int, new_level: int) -> Array[Ability]:
	return known.filter(func(a: Ability) -> bool: return a.unlock_level > old_level and a.unlock_level <= new_level)


## Drops `ability` into bar slot `index` (from the spellbook). Refused while it's level-locked.
func set_slot(index: int, ability: Ability) -> bool:
	if ability and not ability.is_unlocked(_level()):
		combat_warning.emit("Requires level %d" % ability.unlock_level)
		return false
	slots[index] = ability
	active_slot_buffs.erase(index)
	_bar_edited()
	return true


func swap_slots(a: int, b: int) -> void:
	var ab = slots[a]
	slots[a] = slots[b]
	slots[b] = ab
	_bar_edited()


func clear_slot(index: int) -> void:
	slots[index] = null
	active_slot_buffs.erase(index)
	_bar_edited()


func _process(delta: float) -> void:
	for k in _cd.keys():
		_cd[k] -= delta
		if _cd[k] <= 0.0:
			_cd.erase(k)
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	gcd_remaining = maxf(gcd_remaining - delta, 0.0)
	for k in active_slot_buffs.keys():
		active_slot_buffs[k] -= delta
		if active_slot_buffs[k] <= 0.0:
			active_slot_buffs.erase(k)
	var expired := false
	for i in range(buffs.size() - 1, -1, -1):
		buffs[i].remaining -= delta
		if buffs[i].remaining <= 0.0:
			buffs.remove_at(i)
			expired = true
	if expired:
		buffs_changed.emit()
	_process_auto_attack(delta)
	_process_dots(delta)
	_process_hots(delta)
	_process_cast(delta)


# ------------------------------------------------------------------ queries

func is_casting() -> bool:
	return not active_cast.is_empty()


## Crit chance now: Reflex / 500 plus active buffs (Target Acquired).
func crit_chance() -> float:
	var c: float = caster.stats.crit_chance()
	for b in buffs:
		c += (b.ability as Ability).crit_bonus
	return c


## Move speed multiplier from active buffs.
func speed_multiplier() -> float:
	var m := 1.0
	for b in buffs:
		m *= (b.ability as Ability).speed_multiplier
	return m


## Incoming damage reduction from active buffs (the strongest), capped at 90% as 2D.
func damage_reduction() -> float:
	var dr := 0.0
	for b in buffs:
		dr = maxf(dr, (b.ability as Ability).damage_reduction)
	return minf(dr, 0.9)


## Seconds of cooldown `ability` has left.
func cooldown_left(ability: Ability) -> float:
	return float(_cd.get(ability.ability_name, 0.0)) if ability else 0.0


func set_cooldown(ability: Ability, seconds: float) -> void:
	if seconds > 0.0:
		_cd[ability.ability_name] = seconds
	else:
		_cd.erase(ability.ability_name)
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	cooldowns_changed.emit()


## The HoTs ticking on `target`.
func get_hots_on_target(target: Node) -> Array:
	return _hots.filter(func(h: Dictionary) -> bool: return is_instance_valid(h.target) and h.target == target)


## A buff cast on us by someone (an ally's Adrenal Boost): same as our own.
func add_buff(ability: Ability) -> void:
	for i in range(buffs.size() - 1, -1, -1):        # recasting refreshes rather than stacks
		if buffs[i].ability.ability_name == ability.ability_name:
			buffs.remove_at(i)
	buffs.append({"ability": ability, "remaining": ability.duration})
	buffs_changed.emit()


## The DoTs ticking on `target`.
func get_dots_on_target(target: Node) -> Array:
	return _dots.filter(func(d: Dictionary) -> bool: return is_instance_valid(d.target) and d.target == target)


## The equipped weapon (QuestLog.gear primary_weapon), or null.
func weapon() -> Item:
	return QuestLog.instance().gear.get_item("primary_weapon")


## Line of sight from the caster's eyes (los_origin(); WoW checks from the head), not from the weapon: the animated
## muzzle hangs by the leg in the idle gun pose, where a dune between it and the target would block a shot the
## character can plainly see.
func has_line_of_sight(target: Node) -> bool:
	var from: Vector3 = caster.los_origin() if caster.has_method("los_origin") else caster.muzzle_position()
	var to: Vector3 = target.aim_point() if target.has_method("aim_point") else (target as Node3D).global_position
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER, [caster.get_rid()])
	return caster.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# ------------------------------------------------------------------ auto-attack (as 2D, WoW toggle)

## The Attack ability: stops auto-attack if it's on, else starts it on the current target (a hostile one that's
## alive; range and line of sight are checked swing by swing, so it can be switched on from afar). True if it's on.
func toggle_auto_attack() -> bool:
	if auto_attack_enabled:
		stop_auto_attack()
		return false
	var target := Targeting.instance().current_target
	if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		combat_warning.emit("No target")
		return false
	if not Targeting.is_hostile(target):
		combat_warning.emit("Invalid target")
		return false
	if weapon() == null or weapon().weapon_speed <= 0.0:
		combat_warning.emit("No weapon equipped")
		return false
	start_auto_attack()
	return true


## Melee weapon (swings keep their timer through casts) or ranged (paused by a cast bar): the weapon's catalog
## weapon_type, else the class's attack_animation.
func is_melee() -> bool:
	var w := weapon()
	var t := w.weapon_type() if w else ""
	if t != "":
		return t == "melee"
	return String(caster.stats.class_data.get("attack_animation", "shoot")) == "melee"


## Swing timer for the HUD: {"elapsed", "duration", "paused"} (duration 0 without a weapon).
func swing_timer() -> Dictionary:
	var w := weapon()
	var dur := attack_interval()
	return {"elapsed": minf(_auto_attack_timer, dur), "duration": dur, "paused": is_casting() and not is_melee()}


func start_auto_attack() -> void:
	if not auto_attack_enabled:
		auto_attack_enabled = true
		_out_of_range_notified = false
		# first shot comes quickly instead of after a full weapon swing
		var w := weapon()
		_auto_attack_timer = maxf(_auto_attack_timer, (attack_interval() if w else 2.0) - 0.35)


func stop_auto_attack() -> void:
	auto_attack_enabled = false
	_out_of_range_notified = false


## A weapon attack or strike (not a spell) engages its target: auto-attack starts if it's off.
func _engage(ability: Ability) -> void:
	if ability.effect_source != "cast_hand":
		start_auto_attack()


func _process_auto_attack(delta: float) -> void:
	if auto_attack_enabled and is_casting() and not is_melee():
		return                     # a cast bar pauses a ranged weapon's swing timer; it resumes when the cast ends
	_auto_attack_timer += delta
	if not auto_attack_enabled:
		return
	var target := Targeting.instance().current_target
	if not Targeting.is_hostile(target) or (target.has_method("is_dead") and target.is_dead()):
		stop_auto_attack()         # (also a friendly target: an NPC selected with a left-click)
		return
	var w := weapon()
	if w == null or w.weapon_speed <= 0.0 or _auto_attack_timer < attack_interval() or is_casting():
		return
	var aa_range: float = float(caster.stats.class_data.get("auto_attack_range", 30.0))
	var distance: float = caster.global_position.distance_to((target as Node3D).global_position)
	if distance > aa_range:
		if not _out_of_range_notified:
			_out_of_range_notified = true
			combat_warning.emit("Out of range")
		return
	if not has_line_of_sight(target):
		if not _out_of_range_notified:
			_out_of_range_notified = true
			combat_warning.emit("Target not in line of sight")
		return
	_auto_attack_timer = 0.0
	_out_of_range_notified = false
	var dr := w.damage_range()
	var rolled := randf_range(dr.x, dr.y)
	var amount: float = rolled * (1.0 + caster.stats.stat(String(caster.stats.class_data.get("auto_attack_scaling", "power"))) / 100.0)
	var is_crit := randf() < crit_chance()
	if is_crit:
		amount *= CRIT_MULTIPLIER
	caster.on_shot(target, false, Color(), "")
	_damage(target, roundf(amount), is_crit)
	var echo := _relic("echo")
	if not echo.is_empty() and randf() < float(echo.get("chance", 0.2)) and Targeting.is_hostile(target) \
			and not (target.has_method("is_dead") and target.is_dead()):
		echo_strikes += 1                      # Echo Strike: the weapon strikes again at once
		caster.on_shot(target, false, Color(), "")
		_damage(target, roundf(amount), is_crit)


## Seconds between auto-attacks: the weapon's speed, shortened by Haste.
func attack_interval() -> float:
	var w := weapon()
	return w.weapon_speed / _haste() if w and w.weapon_speed > 0.0 else 0.0


## A cast bar's length: the ability's cast time, shortened by Haste.
func cast_duration(ability: Ability) -> float:
	return ability.cast_time / _haste()


## The global cooldown: GCD_DURATION shortened by Haste, never below secondary_stats.gcd_floor.
func gcd_duration() -> float:
	var floor_s := float(PlayerStats.secondary_table().get("gcd_floor", 0.75))
	return maxf(GCD_DURATION / _haste(), floor_s)


func _haste() -> float:
	return caster.stats.haste_mult() if caster and caster.get("stats") and caster.stats.has_method("haste_mult") else 1.0


## An equipped Relic effect's data ({} if none).
func _relic(id: String) -> Dictionary:
	return caster.stats.relic_effects.get(id, {}) if caster and caster.get("stats") and "relic_effects" in caster.stats else {}


# ------------------------------------------------------------------ using abilities

## Uses the ability in slot `index` (keys 1-9, a click on the bar). Returns true if it fired or started casting.
func try_use_ability(index: int) -> bool:
	if index < 0 or index >= SLOT_COUNT or slots[index] == null:
		return false
	var ability: Ability = slots[index]
	if ability.type == "auto_attack":           # Attack: a toggle, off the GCD, doesn't cancel a cast (WoW)
		return toggle_auto_attack()
	if is_casting():
		interrupt_cast("Cancelled")       # another ability key cancels the cast in progress (2D)
		return false
	if not ability.is_unlocked(_level()):
		combat_warning.emit("Requires level %d" % ability.unlock_level)
		return false
	if not IMPLEMENTED_TYPES.has(ability.type):
		combat_warning.emit("%s: not implemented yet" % ability.ability_name)
		return false
	if cooldown_left(ability) > 0.0:
		combat_warning.emit("%s is not ready yet" % ability.ability_name)
		return false
	if gcd_remaining > 0.0:
		combat_warning.emit("Not ready yet")
		return false
	if ability.cost > 0.0 and not caster.resource.has(ability.cost):
		combat_warning.emit("Not enough %s" % caster.resource.display_name)
		return false
	var target: Node = null
	if _needs_enemy(ability):
		target = Targeting.instance().current_target
		var problem := _target_problem(ability, target)
		if problem != "":
			combat_warning.emit(problem)
			return false
	elif ability.target_type == "ally":
		target = friendly_target()
		var problem := _ally_problem(ability, target)
		if problem != "":
			combat_warning.emit(problem)
			return false
	gcd_remaining = gcd_duration()
	if ability.cast_time > 0.0:
		active_cast = {"ability": ability, "index": index, "target": target, "elapsed": 0.0}
		cast_started.emit(ability)
		cooldowns_changed.emit()
		return true
	_dispatch(ability, index, target)
	return true


## Cancels the cast in progress: no effect, no cost, no cooldown. Called when the caster takes damage or moves, or
## another ability key is pressed.
func interrupt_cast(reason := "Interrupted") -> void:
	if not is_casting():
		return
	var ability: Ability = active_cast.ability
	active_cast = {}
	cast_interrupted.emit(ability, reason)


func _process_cast(delta: float) -> void:
	if not is_casting():
		return
	active_cast.elapsed += delta
	var ability: Ability = active_cast.ability
	if _needs_enemy(ability) and not Targeting.is_hostile(active_cast.target):
		interrupt_cast("Target lost")
		return
	if active_cast.elapsed < cast_duration(ability):
		return
	var cast := active_cast
	active_cast = {}
	var problem := ""
	if _needs_enemy(ability):
		problem = _target_problem(ability, cast.target)
	elif ability.target_type == "ally":
		if not is_instance_valid(cast.target):
			cast.target = caster
		problem = _ally_problem(ability, cast.target)
	if problem != "":
		combat_warning.emit(problem)
		cast_interrupted.emit(ability, problem)
		return
	_dispatch(ability, cast.index, cast.target)
	var oc := _relic("overclock")
	if not oc.is_empty() and ability.cost > 0.0:
		caster.resource.current = minf(caster.resource.current + ability.cost * float(oc.get("refund", 0.25)), caster.resource.maximum)
		caster.resource.changed.emit(caster.resource.current, caster.resource.maximum)
	cast_finished.emit(ability)


## Does `ability` need a hostile target? (Area damage around the caster doesn't.)
func _needs_enemy(ability: Ability) -> bool:
	return ability.target_type == "enemy" and not (ability.type == "aoe_damage" and ability.aoe_around_self)


## The "ally" target: the selected friendly target if it has health (an NPC, a party member), else the caster (2D
## _resolve_friendly_target()).
func friendly_target() -> Node3D:
	var t := Targeting.instance().current_target
	if t and is_instance_valid(t) and not Targeting.is_hostile(t) and "health" in t and t.has_method("heal"):
		return t as Node3D
	return caster


func _ally_problem(ability: Ability, target: Node3D) -> String:
	if target != caster and ability.cast_range > 0.0 and caster.global_position.distance_to(target.global_position) > ability.cast_range:
		return "Out of range"
	return ""


## Why `target` can't take `ability` now ("" if it can).
func _target_problem(ability: Ability, target: Node) -> String:
	if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		return "No target"
	if not Targeting.is_hostile(target):
		return "Invalid target"
	if ability.cast_range > 0.0 and caster.global_position.distance_to((target as Node3D).global_position) > ability.cast_range:
		return "Out of range"
	if not has_line_of_sight(target):
		return "Target not in line of sight"
	return ""


func _dispatch(ability: Ability, index: int, target: Node) -> void:
	set_cooldown(ability, ability.cooldown)
	caster.resource.spend(ability.cost)
	match ability.type:
		"damage":
			_use_damage(ability, target)
		"aoe_damage":
			_use_aoe(ability, target)
		"damage_over_time":
			_use_dot(ability, index, target)
		"heal":
			_use_heal(ability, target if target else caster)
		"heal_over_time":
			_use_hot(ability, index, target if target else caster)
		"absorb_shield":
			_use_shield(ability, target if target else caster)
		"buff":
			_use_buff(ability, index, target if target else caster)
		"escape":
			_use_escape(ability)
	cooldowns_changed.emit()


func _use_damage(ability: Ability, target: Node) -> void:
	var r := _scale_amount(ability)
	var amount: float = r.amount
	if ability.execute_bonus > 0.0 and target.has_method("get_health_fraction") and target.get_health_fraction() <= 0.3:
		amount *= 1.0 + ability.execute_bonus
	if ability.hard_cc_bonus > 0.0 and target.has_method("is_hard_controlled") and target.is_hard_controlled():
		amount *= 1.0 + ability.hard_cc_bonus      # checked before this hit's own CC lands, as 2D
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	_damage(target, roundf(amount), r.is_crit)
	if ability.bonus_threat_multiplier > 0.0 and target.has_method("add_threat"):
		target.add_threat(caster, amount * ability.bonus_threat_multiplier)
	_apply_control(ability, target)
	if ability.interrupts and target.has_method("interrupt_cast") and target.interrupt_cast(caster):
		Chat.instance().combat("You interrupt %s." % String(target.get("enemy_name")))
	_engage(ability)               # a weapon attack on a target engages it, as in WoW


## Slow / root / freeze riders (2D _apply_control_effects(), without the talent bonuses).
func _apply_control(ability: Ability, target: Node) -> void:
	if ability.slow_amount > 0.0 and target.has_method("apply_slow"):
		target.apply_slow(minf(ability.slow_amount, 0.95), ability.slow_duration)
	if ability.root_duration > 0.0 and target.has_method("apply_root"):
		target.apply_root(ability.root_duration)
	if ability.freeze_duration > 0.0 and target.has_method("apply_freeze"):
		target.apply_freeze(ability.freeze_duration)


## Shockwave / Frag Grenade: every enemy within aoe_radius of the caster (aoe_around_self) or of the target takes
## its own damage roll; each hit builds Rage and applies the ability's control riders (2D _use_aoe_damage()).
func _use_aoe(ability: Ability, target: Node) -> void:
	var centre: Vector3 = caster.global_position if ability.aoe_around_self else (target as Node3D).global_position
	caster.on_shot(target if target else caster, true, ability.icon_color, ability.animation, ability.effect_source)
	CombatFX.shockwave(get_tree().current_scene, centre, ability.aoe_radius, ability.icon_color)
	var hits := 0
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			continue
		if centre.distance_to((e as Node3D).global_position) <= ability.aoe_radius:
			var r := _scale_amount(ability)
			var amount: float = r.amount
			if ability.hard_cc_bonus > 0.0 and e.has_method("is_hard_controlled") and e.is_hard_controlled():
				amount *= 1.0 + ability.hard_cc_bonus
			_damage(e, roundf(amount), r.is_crit)
			_apply_control(ability, e)
			hits += 1
	if hits == 0:
		combat_warning.emit("%s: no enemies in range" % ability.ability_name)
	else:
		var t: Node = target if target else Targeting.instance().current_target
		if t and Targeting.is_hostile(t):
			_engage(ability)           # Shockwave around you engages your selected enemy


## A direct heal on `target` (self, NPC, party member).
func _use_heal(ability: Ability, target: Node3D) -> void:
	var r := _scale_amount(ability)
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	_heal(target, roundf(r.amount), r.is_crit)


## Regen Field: heals `target` every tick_interval for duration (2D _use_hot()); recasting refreshes it.
func _use_hot(ability: Ability, index: int, target: Node3D) -> void:
	for i in range(_hots.size() - 1, -1, -1):
		if _hots[i].target == target and _hots[i].ability.ability_name == ability.ability_name:
			_hots.remove_at(i)
	_hots.append({"target": target, "ability": ability, "tick_timer": 0.0, "remaining": ability.duration,
		"tick_interval": ability.tick_interval / _haste()})
	active_slot_buffs[index] = ability.duration
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	buffs_changed.emit()


func _process_hots(delta: float) -> void:
	for i in range(_hots.size() - 1, -1, -1):
		var hot: Dictionary = _hots[i]
		var target: Variant = hot.target          # (Variant: the target may have been freed)
		if not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
			_hots.remove_at(i)
			continue
		hot.remaining -= delta
		hot.tick_timer += delta
		if hot.tick_timer >= hot.tick_interval - 0.0001:
			hot.tick_timer -= hot.tick_interval
			var r := _scale_amount(hot.ability)
			_heal(target, roundf(r.amount), r.is_crit)
		if hot.remaining <= 0.0001:
			_hots.remove_at(i)
			buffs_changed.emit()


## Mending Pulse-style shield: `target` absorbs the scaled amount of damage for duration (2D _use_absorb_shield()).
func _use_shield(ability: Ability, target: Node3D) -> void:
	var r := _scale_amount(ability)
	caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	if target.has_method("apply_absorb_shield"):
		target.apply_absorb_shield(roundf(r.amount), ability.duration)


## Buffs land on `target` if it has its own AbilitySystem (a party member), else on the caster (2D: ally buffs fall
## back to yourself without a friendly target).
func _use_buff(ability: Ability, index: int, target: Node3D) -> void:
	var on: AbilitySystem = self
	if target != caster and target.get("abilities") is AbilitySystem:
		on = target.abilities
		caster.on_support(target, ability.icon_color, ability.animation, ability.effect_source)
	elif ability.target_type == "ally":
		caster.on_support(caster, ability.icon_color, ability.animation, ability.effect_source)
	on.add_buff(ability)
	if on == self:
		active_slot_buffs[index] = ability.duration
	var at: Vector3 = (on.caster as Node3D).global_position
	CombatFX.sparks(get_tree().current_scene, at + Vector3.UP * 1.2, 20, ability.icon_color, 2.5, 0.5)


## Holo-Decoy: every enemy fighting the caster drops it (and leaves it alone for the ability's duration, else
## DECOY_IGNORE seconds, unless the caster hits it); a hologram
## of the caster lingers where it stood.
func _use_escape(ability: Ability) -> void:
	var hold := ability.duration if ability.duration > 0.0 else DECOY_IGNORE
	var dropped := 0
	if ability.aggro_drop:
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if e.has_method("drop_aggro_on") and e.has_method("has_threat_on") and e.has_threat_on(caster):
				e.drop_aggro_on(caster)
				dropped += 1
			if e.has_method("ignore_target"):
				e.ignore_target(caster, hold)
	CombatFX.hologram(get_tree().current_scene, caster.global_position, ability.icon_color, hold)
	if Targeting.instance().current_target and Targeting.is_hostile(Targeting.instance().current_target):
		stop_auto_attack()
	QuestLog.instance().notify.emit("%s deployed: %d %s lost interest." % [ability.ability_name, dropped, "enemy" if dropped == 1 else "enemies"], "story")


# ------------------------------------------------------------------ DoT engine (as 2D, without talent bonuses)

func _use_dot(ability: Ability, index: int, target: Node) -> void:
	for i in range(_dots.size() - 1, -1, -1):          # recasting the same DoT on the same target refreshes it
		if _dots[i].target == target and _dots[i].ability.ability_name == ability.ability_name:
			_dots.remove_at(i)
	_add_dot(ability, target)
	active_slot_buffs[index] = ability.duration
	caster.on_shot(target, true, ability.icon_color, ability.animation, ability.effect_source)
	if target.has_method("notice"):
		target.notice(caster)      # the tracer hit lands no damage yet, but the target knows who fired it
	_engage(ability)


func _add_dot(ability: Ability, target: Node) -> void:
	_dots.append({"target": target, "ability": ability, "tick_interval": ability.tick_interval / _haste(), "tick_timer": 0.0,
		"remaining": ability.duration, "ramp_multiplier": 1.0})


func _process_dots(delta: float) -> void:
	var i := _dots.size() - 1
	while i >= 0:
		if i >= _dots.size():          # a tick that killed its target can shrink the list (notify_enemy_died)
			i -= 1
			continue
		var dot: Dictionary = _dots[i]
		var target: Variant = dot.target          # (Variant: the target may have been freed)
		if not is_instance_valid(target) or target.is_queued_for_deletion() or (target.has_method("is_dead") and target.is_dead()):
			_dots.remove_at(i)
			i -= 1
			continue
		dot.remaining -= delta
		dot.tick_timer += delta
		if dot.tick_timer >= dot.tick_interval - 0.0001:
			dot.tick_timer -= dot.tick_interval
			var ab: Ability = dot.ability
			var r := _scale_amount(ab)
			var amount: float = r.amount
			if ab.dot_subtype == "ramp":
				amount *= dot.ramp_multiplier
				dot.ramp_multiplier = minf(dot.ramp_multiplier + ab.ramp_rate, ab.ramp_cap)
			amount = roundf(amount)
			if ab.dot_subtype == "drain" and ab.drain_fraction > 0.0 and caster.has_method("heal"):
				caster.heal(roundf(amount * ab.drain_fraction))       # before the hit, so a killing tick still heals
			_damage(target, amount, r.is_crit)
		if i < _dots.size() and is_same(_dots[i], dot) and dot.remaining <= 0.0001:
			_dots.remove_at(i)
		i -= 1


## An enemy died: its DoTs go, and those that spread jump to the nearest uninfected enemy in reach (2D).
func notify_enemy_died(enemy: Node) -> void:
	var dying: Array = []
	for i in range(_dots.size() - 1, -1, -1):
		if _dots[i].target == enemy:
			dying.append(_dots[i])
			_dots.remove_at(i)
	var from := (enemy as Node3D).global_position
	for dot in dying:
		var ab: Ability = dot.ability
		if not ab.spreads_on_death or ab.spread_radius <= 0.0:
			continue
		var best: Node3D = null
		for c in get_tree().get_nodes_in_group(&"enemies"):
			if c == enemy or not is_instance_valid(c) or (c.has_method("is_dead") and c.is_dead()):
				continue
			var d := from.distance_to((c as Node3D).global_position)
			if d <= ab.spread_radius and (best == null or d < from.distance_to(best.global_position)) and get_dots_on_target(c).all(
					func(x: Dictionary) -> bool: return x.ability.ability_name != ab.ability_name):
				best = c
		if best:
			_add_dot(ab, best)


# ------------------------------------------------------------------ shared

## Rolls `ability`'s amount (explicit range or +/-15%), scales it by the caster's stat (+1% per point), adds the
## caster's Healing Power to heals / HoT ticks / absorb shields (Bulwark Matrix makes those 15% stronger) and Potency to
## tech damage, and rolls the crit (x1.8; Critical Strike counts for heals too): {"amount", "is_crit"} (unrounded).
func _scale_amount(ability: Ability) -> Dictionary:
	var lo := ability.amount_min if ability.amount_min >= 0.0 else ability.amount * (1.0 - DEFAULT_SPREAD)
	var hi := ability.amount_max if ability.amount_max >= 0.0 else ability.amount * (1.0 + DEFAULT_SPREAD)
	var amount: float = randf_range(lo, hi) * (1.0 + caster.stats.stat(ability.damage_scaling) / 100.0)
	if ability.type in HEAL_TYPES:
		amount += caster.stats.healing_power
		var bulwark := _relic("bulwark")
		if not bulwark.is_empty():
			amount *= 1.0 + float(bulwark.get("bonus", 0.15))
	elif ability.type in DAMAGE_TYPES and ability.is_tech():
		amount += caster.stats.potency
	var is_crit := ability.guaranteed_crit or randf() < crit_chance()
	if is_crit:
		amount *= CRIT_MULTIPLIER
	return {"amount": amount, "is_crit": is_crit}


## Heals `target` by up to `amount`; shows the amount actually healed and makes the enemies fighting the target hate
## the caster for half of it (2D _generate_heal_threat()). Returns the amount healed.
func _heal(target: Node, amount: float, is_crit: bool) -> float:
	var before: float = target.health
	target.heal(amount)
	var healed: float = float(target.health) - before
	if healed > 0.0:
		var at: Vector3 = target.call("aim_point") if target.has_method("aim_point") else (target as Node3D).global_position + Vector3.UP * 1.3
		FloatingText3D.spawn_heal(target, at + Vector3.UP * 0.8, healed, is_crit)
		for e in get_tree().get_nodes_in_group(&"enemies"):
			if e.has_method("has_threat_on") and e.has_threat_on(target):
				e.add_threat(caster, healed * HEAL_THREAT_RATIO)
	return healed


func _damage(target: Node, amount: float, is_crit: bool) -> void:
	if target.has_method("take_damage"):
		target.take_damage(amount, is_crit, caster)
		caster.resource.on_damage_dealt()
		var siphon := _relic("siphon")
		if not siphon.is_empty() and caster.has_method("heal"):
			caster.heal(amount * float(siphon.get("fraction", 0.08)))      # Nanite Siphon


func _level() -> int:
	return int(caster.stats.level) if caster and caster.get("stats") else 1


func _bar_edited() -> void:
	for i in SLOT_COUNT:
		cooldowns[i] = cooldown_left(slots[i])
	QuestLog.instance().set_bar_layout(String(caster.stats.class_id), slots.map(func(a: Variant) -> String: return (a as Ability).ability_name if a else ""))
	bar_changed.emit()
	cooldowns_changed.emit()
