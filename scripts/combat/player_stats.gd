class_name PlayerStats
extends RefCounted
## Player level and attributes (port of the 2D player.gd _recompute_stats() / gain_xp(), without talents): level from
## total XP (2D curve: 100 * level XP per level); each primary attribute = class base + growth * (level - 1) + gear
## (Equipment.get_bonus()); derived: max_health = base_health + Vitality * 5, crit chance = Reflex / 500, the class
## resource's max (+ Synapse when it scales_with_synapse), +1% damage per point of an ability's scaling stat, and
## Healing Power (gear) added flat to every heal. Secondary stats from gear (data/classes.json secondary_stats): Potency
## and Healing Power are flat; Haste, Critical Strike and Recovery ratings become percentages and Armor a physical damage
## reduction, all worth less per point as the level rises; Relic effects come from the equipped Relics. Levels stop at
## max_level.
## Levels follow data/classes.json xp_table up to max_level.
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
## Flat amount added to every heal and absorb shield (gear: Item.healing_power, e.g. the Scrap Injector's rarity rows).
var healing_power := 0.0
## Flat amount added to tech / spell damage (gear: Item.potency).
var potency := 0.0
## Gear ratings (see haste_pct() / crit_pct() / recovery_pct() / armor_reduction()).
var haste_rating := 0.0
var crit_rating := 0.0
var recovery_rating := 0.0
var armor := 0.0
## Attribute points from talents (stat_<attr> effects), per attribute.
var talent_bonus: Dictionary = {}
## Attribute points and max health (fraction) from active buffs (Battle Cry, Neural Boost, Rally: AbilitySystem sets
## them, then the caster recomputes).
var buff_bonus: Dictionary = {}
var buff_health_pct := 0.0
## A Talents to use instead of the QuestLog's (the talent window's preview).
var talent_override: Talents
## Equipped Relics' effects: id -> its data/gear_catalog.json relic_effects entry (each counts once).
var relic_effects: Dictionary = {}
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


## The level cap (data/classes.json max_level).
## The class's starter outfit (data/classes.json starter_outfit): its recruit Chest / Legs / Boots as Standard-Issue Items.
static func starter_outfit(class_id: String) -> Array[Item]:
	var out: Array[Item] = []
	for d: Dictionary in class_table().get(class_id, {}).get("starter_outfit", []):
		var row := d.duplicate()
		row["rarity"] = Item.Rarity.STANDARD_ISSUE
		out.append(Item.from_dict(row))
	return out


static func max_level() -> int:
	return int(class_table().get("max_level", 60))


## data/classes.json secondary_stats (conversions).
static func secondary_table() -> Dictionary:
	return class_table().get("secondary_stats", {})


## A Haste / Critical Strike / Recovery rating as a percentage at `lvl`: rating / (rating_per_percent + per_level x
## (lvl - 1)).
static func rating_to_percent(stat_id: String, rating: float, lvl: int) -> float:
	var c: Dictionary = secondary_table().get(stat_id, {})
	return rating / maxf(float(c.get("rating_per_percent", 1.0)) + float(c.get("per_level", 0.0)) * (lvl - 1), 0.01)


## Armor -> fraction of physical damage removed at `lvl`: armor / (armor + constant + per_level x lvl), capped.
static func armor_to_reduction(armor_value: float, lvl: int) -> float:
	var c: Dictionary = secondary_table().get("armor", {})
	if armor_value <= 0.0:
		return 0.0
	return minf(armor_value / (armor_value + float(c.get("constant", 40.0)) + float(c.get("per_level", 12.0)) * lvl), float(c.get("cap", 0.75)))


## "Might" for "power" etc.
static func attribute_name(stat_id: String) -> String:
	return String(class_table().get("attribute_names", {}).get(stat_id, stat_id.capitalize()))


func _init(id := "operator") -> void:
	class_id = id
	class_data = class_table().get(id, class_table().get("operator", {}))
	recompute(0.0)


## XP to go from `lvl` to `lvl` + 1 (data/classes.json xp_table: Classic WoW's, 400 at level 1 ... 209,800 at 59).
static func xp_to_next(lvl: int) -> float:
	var t: Array = class_table().get("xp_table", [400])
	return float(t[clampi(lvl - 1, 0, t.size() - 1)])


## The XP curve saves before version 4 used (100 x L x (1 + (L - 1)^2 / 600)), to find their level when migrating.
static func legacy_xp_to_next(lvl: int) -> float:
	return roundf(100.0 * lvl * (1.0 + pow(lvl - 1, 2.0) / 600.0))


## Level for a total XP amount (capped at max_level).
static func level_for_xp(total_xp: float) -> int:
	var lvl := 1
	var rest := total_xp
	while lvl < max_level() and rest >= xp_to_next(lvl):
		rest -= xp_to_next(lvl)
		lvl += 1
	return lvl


## Total XP at which `lvl` is reached.
static func xp_for_level(lvl: int) -> float:
	var total := 0.0
	for l in range(1, lvl):
		total += xp_to_next(l)
	return total


## XP into the current level and the amount needed for the next one.
static func xp_progress(total_xp: float) -> Vector2:
	var lvl := level_for_xp(total_xp)
	return Vector2(total_xp - xp_for_level(lvl), xp_to_next(lvl))


## Recomputes level and stats from total XP and the equipped gear (an Equipment, or null). True if the level changed.
func recompute(total_xp: float, gear: Equipment = null) -> bool:
	var old := level
	level = level_for_xp(total_xp)
	var base: Dictionary = class_data.get("stat_base", {})
	var growth: Dictionary = class_data.get("stat_growth", {})
	var n := level - 1
	var tal := talents()
	for s in STATS:
		gear_bonus[s] = gear.get_bonus(s) if gear else 0.0
		talent_bonus[s] = tal.value("stat_" + s) if tal else 0.0
		set(s, float(base.get(s, 0.0)) + float(growth.get(s, 0.0)) * n + gear_bonus[s] + talent_bonus[s] + float(buff_bonus.get(s, 0.0)))
	max_health = (float(class_data.get("base_health", 100.0)) + vitality * 5.0) * (1.0 + (tal.value("max_health_pct") if tal else 0.0) + buff_health_pct)
	healing_power = gear.get_bonus("healing_power") if gear else 0.0
	potency = gear.get_bonus("potency") if gear else 0.0
	haste_rating = gear.get_bonus("haste") if gear else 0.0
	crit_rating = gear.get_bonus("crit") if gear else 0.0
	recovery_rating = gear.get_bonus("recovery") if gear else 0.0
	armor = (gear.get_bonus("armor") if gear else 0.0) * (1.0 + (tal.value("armor_pct") if tal else 0.0))
	relic_effects.clear()
	if gear:
		for it: Item in gear.slots.values():
			if it and it.relic_effect != "" and not GearCatalog.relic_effect(it.relic_effect).is_empty():
				relic_effects[it.relic_effect] = GearCatalog.relic_effect(it.relic_effect)
	var res := resource_data()
	resource_max = float(res.get("max", 100.0)) + (synapse if res.get("scales_with_synapse", false) else 0.0)
	return level != old


func stat(stat_name: String) -> float:
	return float(get(stat_name)) if stat_name in STATS else 0.0


## Base crit chance: Reflex plus Critical Strike rating (buffs add on top, AbilitySystem.crit_chance()).
func crit_chance() -> float:
	return precision * CRIT_PER_PRECISION + crit_pct() / 100.0


## Haste % (casts, auto-attack, DoT / HoT ticks, GCD).
func haste_pct() -> float:
	return rating_to_percent("haste", haste_rating, level)


## Critical Strike % from gear rating (damage and heals).
func crit_pct() -> float:
	return rating_to_percent("crit", crit_rating, level)


## Recovery % (resource regeneration).
func recovery_pct() -> float:
	return rating_to_percent("recovery", recovery_rating, level)


## Fraction of physical damage Armor removes.
func armor_reduction() -> float:
	return armor_to_reduction(armor, level)


## Haste as a speed multiplier (1.2 = 20% faster).
func haste_mult() -> float:
	return 1.0 + haste_pct() / 100.0


func resource_data() -> Dictionary:
	return class_data.get("resource", {})


func resource_name() -> String:
	return String(resource_data().get("name", "Focus"))


func resource_color() -> Color:
	var c: Array = resource_data().get("color", [0.9, 0.8, 0.3])
	return Color(c[0], c[1], c[2])


## The class's talents (QuestLog's, unless `talent_override` is set: a preview), or null if the class has no trees.
func talents() -> Talents:
	if talent_override:
		return talent_override
	if Talents.trees_for(class_id).is_empty():
		return null
	return QuestLog.instance().talents_for(class_id)


## Every spec ability of the class (data/classes.json spec_abilities), learned or not, in data order.
func spec_abilities() -> Array[Ability]:
	var out: Array[Ability] = []
	for d: Dictionary in class_data.get("spec_abilities", []):
		out.append(Ability.from_dict(d))
	return out


## The class's spec ids (its two talent trees), data order.
func specs() -> Array:
	return class_data.get("specs", {}).keys()


## The class's abilities, built from the data (in data order), every rank of each (Ability.expand_ranks()).
func class_abilities() -> Array[Ability]:
	var out: Array[Ability] = []
	for d: Dictionary in class_table().get("general_abilities", []) + class_data.get("abilities", []):
		out.append_array(Ability.expand_ranks(d))
	return out


## The class's avoidance (data/classes.json avoidance: dodge / block chances; a block takes block_reduction off the
## hit), {} for a class without.
func avoidance() -> Dictionary:
	return class_data.get("avoidance", {})
