class_name AbilitySystem
extends Node
## Ability bar + auto-attack for one caster (ported from the 2D ability_system.gd; in 2D it was an autoload for the
## local player, here it's a child node of the caster). 9 slots with per-slot cooldowns, a 1 s global cooldown,
## right-click auto-attack on the current target with the equipped weapon (weapon_speed / weapon_damage), stat
## scaling, crits (precision / 500, x1.8). 3D addition: line-of-sight check against the world.
## The caster must provide: stats (PlayerStats), global_position, muzzle_position(), on_shot(target, is_ability).
## Implemented ability types: "damage" (target_type "enemy"). Others print "not implemented" until ported.

signal combat_warning(text: String)
signal cooldowns_changed

const SLOT_COUNT := 9
const DEFAULT_SPREAD := 0.15
const GCD_DURATION := 1.0
const CRIT_MULTIPLIER := 1.8
const WORLD_LAYER := 1

var caster  # the caster node (dynamic: stats, muzzle_position(), on_shot())
var slots: Array = []
var cooldowns: Array = []
var gcd_remaining := 0.0
var auto_attack_enabled := false
## {"item_name", "weapon_speed", "weapon_damage"} (the 2D Item fields auto-attack reads)
var weapon: Dictionary = {}

var _auto_attack_timer := 0.0
var _out_of_range_notified := false


func _ready() -> void:
	slots.resize(SLOT_COUNT)
	cooldowns.resize(SLOT_COUNT)
	for i in SLOT_COUNT:
		cooldowns[i] = 0.0
	if caster == null:
		caster = get_parent()


## Fills the bar from the caster's class abilities (slot order) and equips its starter weapon.
func load_class(class_data: Dictionary) -> void:
	weapon = class_data.get("starter_weapon", {})
	var list: Array = class_data.get("abilities", [])
	for i in SLOT_COUNT:
		slots[i] = Ability.from_dict(list[i]) if i < list.size() else null
		cooldowns[i] = 0.0
	cooldowns_changed.emit()


func _process(delta: float) -> void:
	for i in SLOT_COUNT:
		if cooldowns[i] > 0.0:
			cooldowns[i] = maxf(cooldowns[i] - delta, 0.0)
	gcd_remaining = maxf(gcd_remaining - delta, 0.0)
	_process_auto_attack(delta)


# ------------------------------------------------------------------ auto-attack (as 2D)

func start_auto_attack() -> void:
	if not auto_attack_enabled:
		auto_attack_enabled = true
		_out_of_range_notified = false
		# first shot comes quickly instead of after a full weapon swing
		_auto_attack_timer = maxf(_auto_attack_timer, float(weapon.get("weapon_speed", 2.0)) - 0.35)


func stop_auto_attack() -> void:
	auto_attack_enabled = false
	_out_of_range_notified = false


func _process_auto_attack(delta: float) -> void:
	_auto_attack_timer += delta
	if not auto_attack_enabled:
		return
	var target := Targeting.instance().current_target
	if not Targeting.is_hostile(target) or (target.has_method("is_dead") and target.is_dead()):
		stop_auto_attack()         # (also a friendly target: an NPC selected with a left-click)
		return
	var speed := float(weapon.get("weapon_speed", 0.0))
	if speed <= 0.0 or _auto_attack_timer < speed:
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
	var base_dmg := float(weapon.get("weapon_damage", 1.0))
	var rolled := randf_range(base_dmg * (1.0 - DEFAULT_SPREAD), base_dmg * (1.0 + DEFAULT_SPREAD))
	var amount: float = rolled * (1.0 + caster.stats.stat(String(caster.stats.class_data.get("auto_attack_scaling", "power"))) / 100.0)
	_hit(target, amount, false)


# ------------------------------------------------------------------ abilities

## Uses the ability in slot `index` (keys 1-9). Returns true if it fired.
func try_use_ability(index: int) -> bool:
	if index < 0 or index >= SLOT_COUNT or slots[index] == null:
		return false
	var ability: Ability = slots[index]
	if cooldowns[index] > 0.0:
		combat_warning.emit("%s is not ready yet" % ability.ability_name)
		return false
	if gcd_remaining > 0.0:
		combat_warning.emit("Not ready yet")
		return false
	if ability.type != "damage" or ability.target_type != "enemy":
		combat_warning.emit("%s: not implemented yet" % ability.ability_name)
		return false
	var target := Targeting.instance().current_target
	if target == null or not is_instance_valid(target) or (target.has_method("is_dead") and target.is_dead()):
		combat_warning.emit("No target")
		return false
	if not Targeting.is_hostile(target):
		combat_warning.emit("Invalid target")
		return false
	if caster.global_position.distance_to((target as Node3D).global_position) > ability.cast_range:
		combat_warning.emit("Out of range")
		return false
	if not has_line_of_sight(target):
		combat_warning.emit("Target not in line of sight")
		return false
	var lo := ability.amount_min if ability.amount_min >= 0.0 else ability.amount * (1.0 - DEFAULT_SPREAD)
	var hi := ability.amount_max if ability.amount_max >= 0.0 else ability.amount * (1.0 + DEFAULT_SPREAD)
	var amount := randf_range(lo, hi)
	if ability.damage_scaling != "none":
		amount *= 1.0 + caster.stats.stat(ability.damage_scaling) / 100.0
	_hit(target, amount, true)
	cooldowns[index] = ability.cooldown
	gcd_remaining = GCD_DURATION
	cooldowns_changed.emit()
	start_auto_attack()            # using an attack on a target engages it, as in WoW
	return true


func has_line_of_sight(target: Node) -> bool:
	var from: Vector3 = caster.muzzle_position()
	var to: Vector3 = target.aim_point() if target.has_method("aim_point") else (target as Node3D).global_position
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER, [caster.get_rid()])
	return caster.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _hit(target: Node, amount: float, is_ability: bool) -> void:
	var is_crit: bool = randf() < caster.stats.precision / 500.0
	if is_crit:
		amount *= CRIT_MULTIPLIER
	amount = roundf(amount)
	caster.on_shot(target, is_ability)
	if target.has_method("take_damage"):
		target.take_damage(amount, is_crit, caster)
