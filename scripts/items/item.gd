class_name Item
extends Resource
## An inventory item (ported from the 2D project's item.gd): rarity with its colour / name / sell value, slot type,
## stat bonuses, weapon stats, stacking and consumable effects, and to_dict() / from_dict() for the save file.
## 3D addition: from_dict() also takes rarity names ("uncommon"), as data/quests.json and data/enemy_types.json use;
## gear_id names its 3D model in data/gear_catalog.json (GearCatalog), shown in its rarity's look when equipped; when
## that catalog entry has weapon_stats, the item's rarity row sets its weapon stats (damage range, attack speed and
## stat bonuses: Might, Reflex, Synapse, Healing Power) whenever it's built from data (starter weapon, loot, save), so
## the catalog is their one source.

enum Rarity { POOR, COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

const RARITY_NAMES: Dictionary = {
	Rarity.POOR: "Poor",
	Rarity.COMMON: "Common",
	Rarity.UNCOMMON: "Uncommon",
	Rarity.RARE: "Rare",
	Rarity.EPIC: "Epic",
	Rarity.LEGENDARY: "Legendary",
}

## Rarity -> display color, used for icon tinting, tooltip titles, and loot chat lines.
const RARITY_COLORS: Dictionary = {
	Rarity.POOR: Color(0.6, 0.6, 0.6),
	Rarity.COMMON: Color(1.0, 1.0, 1.0),
	Rarity.UNCOMMON: Color(0.3, 0.85, 0.3),
	Rarity.RARE: Color(0.3, 0.55, 0.95),
	Rarity.EPIC: Color(0.7, 0.3, 0.9),
	Rarity.LEGENDARY: Color(1.0, 0.6, 0.1),
}

const RARITY_SELL_VALUES: Dictionary = {
	Rarity.POOR: 2,
	Rarity.COMMON: 5,
	Rarity.UNCOMMON: 15,
	Rarity.RARE: 40,
	Rarity.EPIC: 100,
	Rarity.LEGENDARY: 250,
}

const BUY_MARKUP: int = 4

const STACKABLE_SLOT_TYPES: Array[String] = ["material", "consumable", "fish", "junk"]

const MAX_STACK_SIZE: int = 99

const SLOT_TYPE_NAMES: Dictionary = {
	"headgear": "Headgear",
	"neural_link": "Neural Link",
	"shoulders": "Shoulders",
	"chestplate": "Chestplate",
	"gloves": "Gloves",
	"belt": "Belt",
	"legs": "Legs",
	"boots": "Boots",
	"implant": "Implant",
	"augment": "Augment",
	"primary_weapon": "Primary Weapon",
	"offhand": "Offhand",
	"tool": "Tool",
	"fish": "Fish",
	"material": "Material",
	"consumable": "Consumable",
	"junk": "Junk",
}

const SLOT_MIGRATION: Dictionary = {
	"weapon": "primary_weapon",
	"helmet": "headgear",
	"armor": "chestplate",
	"trinket": "augment",
	"implant_1": "implant",
}

## Retired items, rewritten as their replacement when a save loads (by item_name; rarity and stack are kept, the
## listed fields replace the old ones, unlisted stats are cleared). The Corpsman's Scrap MedStaff became the Scrap
## Injector dart gun; the Soldier's Scrap Baton (saved before it had a catalog entry) gets its gear_id. Stats then come
## from data/gear_catalog.json weapon_stats for the kept rarity.
const ITEM_MIGRATION: Dictionary = {
	"Scrap MedStaff": {"item_name": "Scrap Injector", "gear_id": "scrap_injector", "slot_type": "primary_weapon"},
	"Scrap Baton": {"item_name": "Scrap Baton", "gear_id": "scrap_baton", "slot_type": "primary_weapon"},
}
## The stat bonuses a catalog weapon_stats row can carry (Item property names).
const WEAPON_ROW_STATS: Array[String] = ["power", "precision", "vitality", "synapse", "healing_power"]

## Predefined consumable items. Used by vendors and debug commands.
const CONSUMABLES: Dictionary = {
	"health_stim": {
		"item_name": "Health Stim",
		"slot_type": "consumable",
		"rarity": Rarity.COMMON,
		"effect_type": "heal",
		"effect_amount": 50.0,
		"sell_value": 5,
	},
	"shield_cell": {
		"item_name": "Shield Cell",
		"slot_type": "consumable",
		"rarity": Rarity.UNCOMMON,
		"effect_type": "heal",
		"effect_amount": 120.0,
		"sell_value": 15,
	},
}

@export var item_name: String = "Item"
## data/gear_catalog.json entry for its model ("" = none: weapons fall back to the class's held prop).
@export var gear_id: String = ""
@export var rarity: Rarity = Rarity.COMMON

@export var slot_type: String = "primary_weapon"

## Flat stat bonuses applied on top of base + level growth while equipped.
@export var power: float = 0.0
@export var precision: float = 0.0
@export var vitality: float = 0.0
@export var synapse: float = 0.0

## Pricing: if 0, derived from rarity via RARITY_SELL_VALUES.
@export var sell_value: int = 0

## Stacking: only applies to stackable slot types (material, consumable, etc.).
@export var stack_count: int = 1

## Weapon stats: weapon_speed is the auto-attack interval in seconds,
## weapon_damage is the base damage per swing. Both default to 0 for non-weapons.
@export var weapon_speed: float = 0.0
@export var weapon_damage: float = 0.0
## Explicit auto-attack damage range (rolled uniformly); 0 / 0 = weapon_damage +/- AbilitySystem.DEFAULT_SPREAD.
@export var weapon_damage_min: float = 0.0
@export var weapon_damage_max: float = 0.0
## Weapon type from the gear catalog's weapon_rules (generated weapons: "Rifle", "Blade", ...); "" for catalog items.
@export var weapon_kind: String = ""
## Flat amount added to every heal the wearer casts (direct heals and each heal-over-time tick), before crits.
@export var healing_power: float = 0.0

## Consumable effect: "" means not usable.
@export var effect_type: String = ""
@export var effect_amount: float = 0.0


func get_rarity_color() -> Color:
	return RARITY_COLORS.get(rarity, Color.WHITE)


func get_rarity_name() -> String:
	return RARITY_NAMES.get(rarity, "Common")


func get_slot_type_name() -> String:
	return SLOT_TYPE_NAMES.get(slot_type, slot_type.capitalize())


func is_stackable() -> bool:
	return slot_type in STACKABLE_SLOT_TYPES


func get_max_stack() -> int:
	return MAX_STACK_SIZE if is_stackable() else 1


func get_sell_value() -> int:
	if sell_value > 0:
		return sell_value
	return RARITY_SELL_VALUES.get(rarity, 5)


func get_buy_price() -> int:
	return get_sell_value() * BUY_MARKUP


func is_consumable() -> bool:
	return slot_type == "consumable" and effect_type != ""


## Returns {display_stat_name -> bonus} for every non-zero stat bonus on this item.
func get_stat_bonuses() -> Dictionary:
	var bonuses: Dictionary = {}
	if power != 0.0:
		bonuses["Might"] = power
	if precision != 0.0:
		bonuses["Reflex"] = precision
	if vitality != 0.0:
		bonuses["Vitality"] = vitality
	if synapse != 0.0:
		bonuses["Synapse"] = synapse
	if healing_power != 0.0:
		bonuses["Healing Power"] = healing_power
	if weapon_damage > 0.0:
		bonuses["Weapon Damage"] = weapon_damage
	if weapon_speed > 0.0:
		bonuses["Attack Speed"] = weapon_speed
	return bonuses


## Converts this item to a JSON-safe Dictionary for save files.
func to_dict() -> Dictionary:
	var data: Dictionary = {
		"item_name": item_name,
		"rarity": rarity,
		"slot_type": slot_type,
		"power": power,
		"precision": precision,
		"vitality": vitality,
		"synapse": synapse,
		"sell_value": sell_value,
	}
	if weapon_speed > 0.0:
		data["weapon_speed"] = weapon_speed
	if weapon_damage > 0.0:
		data["weapon_damage"] = weapon_damage
	if weapon_damage_max > 0.0:
		data["weapon_damage_min"] = weapon_damage_min
		data["weapon_damage_max"] = weapon_damage_max
	if healing_power != 0.0:
		data["healing_power"] = healing_power
	if weapon_kind != "":
		data["weapon_kind"] = weapon_kind
	if stack_count > 1:
		data["stack_count"] = stack_count
	if gear_id != "":
		data["gear_id"] = gear_id
	if effect_type != "":
		data["effect_type"] = effect_type
		data["effect_amount"] = effect_amount
	return data


## Reconstructs an Item from a Dictionary produced by to_dict().
static func from_dict(data: Dictionary) -> Item:
	if ITEM_MIGRATION.has(data.get("item_name", "")):
		var moved: Dictionary = (ITEM_MIGRATION[data.item_name] as Dictionary).duplicate()
		for k in ["rarity", "stack_count", "sell_value"]:
			if data.has(k):
				moved[k] = data[k]
		data = moved
	var item := Item.new()
	item.item_name = data.get("item_name", "Item")
	item.rarity = rarity_from(data.get("rarity", Rarity.COMMON))
	var raw_slot: String = data.get("slot_type", "primary_weapon")
	item.slot_type = SLOT_MIGRATION.get(raw_slot, raw_slot)
	item.power = float(data.get("power", 0.0))
	item.precision = float(data.get("precision", 0.0))
	item.vitality = float(data.get("vitality", 0.0))
	item.synapse = float(data.get("synapse", 0.0))
	item.sell_value = int(data.get("sell_value", 0))
	item.weapon_speed = float(data.get("weapon_speed", 0.0))
	item.weapon_damage = float(data.get("weapon_damage", 0.0))
	item.stack_count = int(data.get("stack_count", 1))
	item.gear_id = String(data.get("gear_id", ""))
	item.weapon_damage_min = float(data.get("weapon_damage_min", 0.0))
	item.weapon_damage_max = float(data.get("weapon_damage_max", 0.0))
	item.healing_power = float(data.get("healing_power", 0.0))
	item.weapon_kind = String(data.get("weapon_kind", ""))
	item.effect_type = data.get("effect_type", "")
	item.effect_amount = float(data.get("effect_amount", 0.0))
	item.apply_catalog_stats()
	if item.slot_type == "primary_weapon" and item.weapon_speed <= 0.0:
		item._fill_weapon_stats()
	return item


## An old drop saved before generated weapons had weapon stats: its type from its name, its level estimated from its
## biggest stat bonus (LootGenerator gave level x rarity multiplier), then the catalog's weapon_rules.
func _fill_weapon_stats() -> void:
	var kind := weapon_kind if weapon_kind != "" else GearCatalog.weapon_kind_for(item_name)
	var top := 0.0
	for s in ["power", "precision", "vitality", "synapse"]:
		top = maxf(top, float(get(s)))
	var mult := float(LootGenerator.RARITY_STAT_MULTIPLIERS.get(rarity, 1.0))
	GearCatalog.apply_weapon_rule(self, kind, maxi(1, roundi(top / maxf(mult, 0.01))))


## Weapon stats from the gear catalog's weapon_stats row for this item's rarity (no-op without one): damage range,
## attack speed and the row's stat bonuses (stats the row doesn't list are 0).
func apply_catalog_stats() -> void:
	var ws := GearCatalog.weapon_stats(gear_id, rarity)
	if ws.is_empty():
		return
	weapon_damage_min = float(ws.get("damage_min", 0.0))
	weapon_damage_max = float(ws.get("damage_max", 0.0))
	weapon_damage = (weapon_damage_min + weapon_damage_max) * 0.5
	weapon_speed = float(ws.get("weapon_speed", weapon_speed))
	for s in WEAPON_ROW_STATS:
		set(s, float(ws.get(s, 0.0)))


## A weapon's auto-attack damage range [min, max]: explicit, else weapon_damage +/- 15% (AbilitySystem.DEFAULT_SPREAD).
func damage_range() -> Vector2:
	if weapon_damage_max > 0.0:
		return Vector2(weapon_damage_min, weapon_damage_max)
	return Vector2(weapon_damage * 0.85, weapon_damage * 1.15)


## Average damage per second of a weapon's auto-attack (0 for non-weapons).
func dps() -> float:
	var r := damage_range()
	return (r.x + r.y) * 0.5 / weapon_speed if weapon_speed > 0.0 else 0.0


## "melee" / "ranged" from the gear catalog (the item's weapon_type, or its weapon_rules type), "" when it doesn't say.
func weapon_type() -> String:
	if GearCatalog.has(gear_id):
		return String(GearCatalog.item(gear_id).get("weapon_type", "ranged"))
	if weapon_kind != "":
		return String(GearCatalog.weapon_rule(weapon_kind).get("weapon_type", "ranged"))
	return ""


## A Rarity from an enum value or a rarity name ("poor" .. "legendary", any case).
static func rarity_from(value: Variant) -> Rarity:
	if value is String or value is StringName:
		for r in RARITY_NAMES:
			if String(RARITY_NAMES[r]).to_lower() == String(value).to_lower():
				return r
		return Rarity.COMMON
	return clampi(int(value), Rarity.POOR, Rarity.LEGENDARY) as Rarity


## Creates a consumable item from a CONSUMABLES template key.
static func create_consumable(consumable_id: String, count: int = 1) -> Item:
	var template: Dictionary = CONSUMABLES.get(consumable_id, {})
	if template.is_empty():
		return null
	var item := Item.new()
	item.item_name = template.get("item_name", "Consumable")
	item.slot_type = template.get("slot_type", "consumable")
	item.rarity = template.get("rarity", Rarity.COMMON)
	item.effect_type = template.get("effect_type", "")
	item.effect_amount = template.get("effect_amount", 0.0)
	item.sell_value = template.get("sell_value", 0)
	item.stack_count = count
	return item
