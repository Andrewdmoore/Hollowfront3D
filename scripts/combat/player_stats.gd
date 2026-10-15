class_name PlayerStats
extends RefCounted
## Player level and attributes (port of the 2D player.gd _recompute_stats() / gain_xp(), without talents): level from
## total XP (2D curve: 100 * level XP per level); each primary attribute = class base + growth * (level - 1) + gear
## (Equipment.get_bonus()); derived: max_health = base_health + Vitality * 5, crit chance = Reflex / 500, the class
## resource's max (+ Synapse when it scales_with_synapse), +1% damage per point of an ability's scaling stat, and
## Healing Power (gear) added flat to every heal.
## Internal stat ids are 2D's (power / precision / vitality / synapse); players see the 2D names (Might / Reflex /
## Vitality / Synapse, data/classes.json attribute_names). Class data from data/classes.json.

const CLASSES := "res://data/classes.json"
const STATS: Array[String] = ["power", "precision", "vitality", "synapse"]
const CRIT_PER_PRECISION := 1.0 / 500.0

var class_id := "operator"
var class_data: Dictionary = {}
var level := 1
var power := 0.0
var precision := 0.0
var vitality := 0.0
var synapse := 0.0
var max_health := 100.0
## Flat amount added to every heal (gear: Item.healing_power, e.g. the Scrap Injector's rarity rows).
var healing_power := 0.0
## The class resource's max (Focus / Rage / Energy).
var resource_max := 100.0
## stat id -> bonus from equipped gear (as last recomputed)
var gear_bonus := {}

static var _classes: Dictionary = {}


static func class_table() -> Dictionary:
	if _classes.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CLASSES))
		_classes = parsed if parsed is Dictionary else {}
	return _classes


## "Might" for "power" etc.
static func attribute_name(stat_id: String) -> String:
	return String(class_table().get("attribute_names", {}).get(stat_id, stat_id.capitalize()))


func _init(id := "operator") -> void:
	class_id = id
	class_data = class_table().get(id, class_table().get("operator", {}))
	recompute(0.0)


## Level for a total XP amount (2D: xp_to_next_level = 100 * level).
static func level_for_xp(total_xp: float) -> int:
	var lvl := 1
	var rest := total_xp
	while rest >= 100.0 * lvl:
		rest -= 100.0 * lvl
		lvl += 1
	return lvl


## Total XP at which `lvl` is reached.
static func xp_for_level(lvl: int) -> float:
	var total := 0.0
	for l in range(1, lvl):
		total += 100.0 * l
	return total


## XP into the current level and the amount needed for the next one.
static func xp_progress(total_xp: float) -> Vector2:
	var lvl := level_for_xp(total_xp)
	return Vector2(total_xp - xp_for_level(lvl), 100.0 * lvl)


## Recomputes level and stats from total XP and the equipped gear (an Equipment, or null). True if the level changed.
func recompute(total_xp: float, gear: Equipment = null) -> bool:
	var old := level
	level = level_for_xp(total_xp)
	var base: Dictionary = class_data.get("stat_base", {})
	var growth: Dictionary = class_data.get("stat_growth", {})
	var n := level - 1
	for s in STATS:
		gear_bonus[s] = gear.get_bonus(s) if gear else 0.0
		set(s, float(base.get(s, 0.0)) + float(growth.get(s, 0.0)) * n + gear_bonus[s])
	max_health = float(class_data.get("base_health", 100.0)) + vitality * 5.0
	healing_power = gear.get_bonus("healing_power") if gear else 0.0
	var res := resource_data()
	resource_max = float(res.get("max", 100.0)) + (synapse if res.get("scales_with_synapse", false) else 0.0)
	return level != old


func stat(stat_name: String) -> float:
	return float(get(stat_name)) if stat_name in STATS else 0.0


## Base crit chance from Reflex (buffs add on top, AbilitySystem.crit_chance()).
func crit_chance() -> float:
	return precision * CRIT_PER_PRECISION


func resource_data() -> Dictionary:
	return class_data.get("resource", {})


func resource_name() -> String:
	return String(resource_data().get("name", "Focus"))


func resource_color() -> Color:
	var c: Array = resource_data().get("color", [0.9, 0.8, 0.3])
	return Color(c[0], c[1], c[2])


## The class's abilities, built from the data (in data order).
func class_abilities() -> Array[Ability]:
	var out: Array[Ability] = []
	for d: Dictionary in class_table().get("general_abilities", []) + class_data.get("abilities", []):
		out.append(Ability.from_dict(d))
	return out
