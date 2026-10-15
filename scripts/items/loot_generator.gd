class_name LootGenerator
extends RefCounted
## Random loot (ported from the 2D project's loot_generator.gd): a DROP_CHANCE roll for a random piece of gear
## scaled to the enemy's level, with weighted rarities, rarity name prefixes and stat bonuses. Primary weapons also get
## damage range, attack speed and their type's stat bonus from data/gear_catalog.json weapon_rules (by the base name and
## rarity), so every equippable weapon can auto-attack. 3D addition: roll() puts
## together everything one kill leaves in its corpse -- Credits, the enemy type's loot_table materials
## (data/enemy_types.json, ported from the 2D enemy_types.gd) and the gear roll -- as 2D _award_kill_rewards() did.

## Chance an enemy drops an item on death. Edit this to change drop rates.
const DROP_CHANCE: float = 0.4

const SLOT_TYPES: Array[String] = [
	"headgear", "neural_link", "shoulders",
	"chestplate", "gloves", "belt",
	"legs", "boots", "implant",
	"augment", "primary_weapon", "offhand",
]

const BASE_NAMES: Dictionary = {
	"headgear": ["Helm", "Visor", "Headguard", "Circlet"],
	"neural_link": ["Cortex Link", "Neuro-Tap", "Mind Wire", "Synapse Jack"],
	"shoulders": ["Pauldrons", "Spaulders", "Shoulder Plates", "Mantle"],
	"chestplate": ["Plating", "Vest", "Chestguard", "Carapace"],
	"gloves": ["Gauntlets", "Grips", "Handguards", "Mitts"],
	"belt": ["Belt", "Girdle", "Sash", "Waistguard"],
	"legs": ["Greaves", "Leg Guards", "Trousers", "Leggings"],
	"boots": ["Boots", "Treads", "Sabatons", "Stompers"],
	"implant": ["Cortex Implant", "Bio-Node", "Nerve Graft", "Stim Port"],
	"augment": ["Augment Core", "Insignia", "Charm", "Rune"],
	"primary_weapon": ["Blade", "Rifle", "Cannon", "Battle Axe", "Pulse Pistol"],
	"offhand": ["Buckler", "Focus Orb", "Shield Cell", "Sidearm"],
}

const RARITY_PREFIXES: Dictionary = {
	Item.Rarity.POOR: ["Crude", "Worn", "Cracked"],
	Item.Rarity.COMMON: ["Standard", "Issued", "Basic"],
	Item.Rarity.UNCOMMON: ["Reinforced", "Sturdy", "Tuned"],
	Item.Rarity.RARE: ["Advanced", "Hardened", "Precision"],
	Item.Rarity.EPIC: ["Masterwork", "Pristine", "Superior"],
	Item.Rarity.LEGENDARY: ["Mythic", "Ascendant", "Eternal"],
}

## Relative odds for each rarity (higher = more common). Edit these to retune drop odds.
const RARITY_WEIGHTS: Dictionary = {
	Item.Rarity.POOR: 10.0,
	Item.Rarity.COMMON: 45.0,
	Item.Rarity.UNCOMMON: 30.0,
	Item.Rarity.RARE: 10.0,
	Item.Rarity.EPIC: 4.0,
	Item.Rarity.LEGENDARY: 1.0,
}

## Stat bonus multiplier applied per rarity tier, on top of the per-level base.
const RARITY_STAT_MULTIPLIERS: Dictionary = {
	Item.Rarity.POOR: 0.5,
	Item.Rarity.COMMON: 1.0,
	Item.Rarity.UNCOMMON: 1.5,
	Item.Rarity.RARE: 2.0,
	Item.Rarity.EPIC: 3.0,
	Item.Rarity.LEGENDARY: 4.5,
}

## How many distinct stats get a bonus, by rarity.
const RARITY_STAT_COUNT: Dictionary = {
	Item.Rarity.POOR: 1,
	Item.Rarity.COMMON: 1,
	Item.Rarity.UNCOMMON: 2,
	Item.Rarity.RARE: 2,
	Item.Rarity.EPIC: 3,
	Item.Rarity.LEGENDARY: 3,
}

const STAT_NAMES: Array[String] = ["power", "precision", "vitality", "synapse"]

## Each point of enemy level adds this much to a stat bonus, before the rarity multiplier.
const BASE_STAT_PER_LEVEL: float = 1.0


## Builds a random item appropriate for an enemy of `enemy_level`.
static func generate_item(enemy_level: int) -> Item:
	var item := Item.new()
	item.slot_type = SLOT_TYPES[randi() % SLOT_TYPES.size()]
	item.rarity = _roll_rarity()

	var prefixes: Array = RARITY_PREFIXES[item.rarity]
	var base_names: Array = BASE_NAMES[item.slot_type]
	item.item_name = "%s %s" % [prefixes[randi() % prefixes.size()], base_names[randi() % base_names.size()]]

	var stat_count: int = RARITY_STAT_COUNT[item.rarity]
	var multiplier: float = RARITY_STAT_MULTIPLIERS[item.rarity]

	var available_stats: Array = STAT_NAMES.duplicate()
	available_stats.shuffle()

	for i in min(stat_count, available_stats.size()):
		var bonus: float = round(max(1.0, enemy_level * BASE_STAT_PER_LEVEL * multiplier * randf_range(0.8, 1.2)))
		item.set(available_stats[i], bonus)

	if item.slot_type == "primary_weapon":
		GearCatalog.apply_weapon_rule(item, GearCatalog.weapon_kind_for(item.item_name), enemy_level)

	return item


static func _roll_rarity() -> Item.Rarity:
	var total: float = 0.0
	for weight in RARITY_WEIGHTS.values():
		total += weight

	var roll: float = randf() * total
	var cumulative: float = 0.0
	for rarity in RARITY_WEIGHTS:
		cumulative += RARITY_WEIGHTS[rarity]
		if roll < cumulative:
			return rarity

	return Item.Rarity.COMMON


## What one kill of `enemy_type` at `level` leaves behind: {"credits": int, "items": Array[Item]}.
static func roll(enemy_type: String, level: int) -> Dictionary:
	var data := EnemyTypes.get_enemy_data(enemy_type)
	var items: Array[Item] = []
	for entry: Dictionary in data.get("loot_table", []):
		if randf() < float(entry.get("chance", 0.0)):
			items.append(Item.from_dict(entry))
	if randf() < DROP_CHANCE:
		items.append(generate_item(level))
	return {"credits": randi_range(int(data.get("credit_reward_min", 0)), int(data.get("credit_reward_max", 0))), "items": items}
