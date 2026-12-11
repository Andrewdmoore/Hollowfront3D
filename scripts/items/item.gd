class_name Item
extends Resource
## An inventory item (ported from the 2D project's item.gd): rarity with its colour / name / sell value, slot type,
## stat bonuses, weapon stats, stacking and consumable effects, and to_dict() / from_dict() for the save file.
## Rarity is Hollowfront's five tiers (Standard-Issue, Field-Tested, Reclaimed, Prototype, Relic: the same ids as the gear
## catalog's tiers); from_dict() also takes tier ids / names (data files) and the old WoW names (poor .. legendary).
## Secondary stats (ratings, PlayerStats turns them into percentages): Potency, Haste, Critical Strike, Recovery, Armor
## and Healing Power; a Relic always carries one relic_effect (data/gear_catalog.json relic_effects).
## gear_id names its 3D model in data/gear_catalog.json (GearCatalog), shown in its rarity's look when equipped; when
## that catalog entry has weapon_stats, the item's rarity row sets its weapon stats (damage range, attack speed and
## stat bonuses: Might, Reflex, Synapse, Healing Power) whenever it's built from data (starter weapon, loot, save), so
## the catalog is their one source.

enum Rarity { STANDARD_ISSUE, FIELD_TESTED, RECLAIMED, PROTOTYPE, RELIC }

## Rarity -> tier id (data files, gear catalog tiers, saves' rarity names).
const RARITY_IDS: Dictionary = {
	Rarity.STANDARD_ISSUE: "standard_issue",
	Rarity.FIELD_TESTED: "field_tested",
	Rarity.RECLAIMED: "reclaimed",
	Rarity.PROTOTYPE: "prototype",
	Rarity.RELIC: "relic",
}

const RARITY_NAMES: Dictionary = {
	Rarity.STANDARD_ISSUE: "Standard-Issue",
	Rarity.FIELD_TESTED: "Field-Tested",
	Rarity.RECLAIMED: "Reclaimed",
	Rarity.PROTOTYPE: "Prototype",
	Rarity.RELIC: "Relic",
}

## Rarity -> display color, used for icon tinting, tooltip titles, and loot chat lines.
const RARITY_COLORS: Dictionary = {
	Rarity.STANDARD_ISSUE: Color(0.62, 0.62, 0.62),
	Rarity.FIELD_TESTED: Color(0.3, 0.85, 0.3),
	Rarity.RECLAIMED: Color(0.3, 0.55, 0.95),
	Rarity.PROTOTYPE: Color(0.7, 0.3, 0.9),
	Rarity.RELIC: Color(1.0, 0.6, 0.1),
}

const RARITY_SELL_VALUES: Dictionary = {
	Rarity.STANDARD_ISSUE: 3,
	Rarity.FIELD_TESTED: 15,
	Rarity.RECLAIMED: 40,
	Rarity.PROTOTYPE: 100,
	Rarity.RELIC: 250,
}

## The old six WoW-style rarities -> tiers: by name (data written before the rename) and by the old enum value (saves
## before version 3: QuestLog.apply_save_dict() rewrites their items' rarity through LEGACY_RARITY_VALUES).
const LEGACY_RARITY_NAMES: Dictionary = {"poor": Rarity.STANDARD_ISSUE, "common": Rarity.STANDARD_ISSUE,
	"uncommon": Rarity.FIELD_TESTED, "rare": Rarity.RECLAIMED, "epic": Rarity.PROTOTYPE, "legendary": Rarity.RELIC}
const LEGACY_RARITY_VALUES: Array = [Rarity.STANDARD_ISSUE, Rarity.STANDARD_ISSUE, Rarity.FIELD_TESTED, Rarity.RECLAIMED,
	Rarity.PROTOTYPE, Rarity.RELIC]

## Secondary stats: property -> display name (ratings; flat for potency / healing_power).
const SECONDARY_NAMES: Dictionary = {"potency": "Potency", "healing_power": "Healing Power", "haste": "Haste",
	"crit": "Critical Strike", "recovery": "Recovery", "armor": "Armor"}
## Every stat an item can carry (primaries, then secondaries).
const ALL_STATS: Array[String] = ["power", "precision", "vitality", "synapse", "potency", "healing_power", "haste", "crit", "recovery", "armor"]

const BUY_MARKUP: int = 4

const STACKABLE_SLOT_TYPES: Array[String] = ["material", "consumable", "fish", "junk"]

const MAX_STACK_SIZE: int = 99

const SLOT_TYPE_NAMES: Dictionary = {
	"headgear": "Headgear",
	"neural_link": "Neural Link",
	"shoulders": "Shoulders",
	"back": "Back",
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
	"quest": "Quest Item",
}

## Retired gear ids -> what a saved item becomes (the placeholder Salvager Helmet -> the Tactical Helmet).
const GEAR_MIGRATION: Dictionary = {"salvager_helmet": {"gear_id": "tactical_helmet", "from": "Salvager Helmet", "to": "Tactical Helmet"}}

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

## Gear's required level: this far below its item level ("Item Level 12" -> "Requires Level 10").
const REQUIRED_LEVEL_GAP := 2

## Gear's sell value grows this much per item level above 1 (a level 10 piece sells for 3.7x a level 1 one).
const SELL_PER_LEVEL := 0.3

## Predefined stock items (consumables, bag upgrades, crafting and fishing supplies), by id. Used by vendors
## (data/vendors.json) and debug commands. effect_type: "heal" (at once), "regen" (effect_amount HP over REGEN_TIME:
## rations), "bag" (a bag for one of the three bag slots: effect_amount more slots; Inventory.equip_bag()).
const REGEN_TIME := 12.0
const CONSUMABLES: Dictionary = {
	"health_stim": {
		"item_name": "Health Stim",
		"slot_type": "consumable",
		"rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "heal",
		"effect_amount": 50.0,
		"sell_value": 5,
	},
	"shield_cell": {
		"item_name": "Shield Cell",
		"slot_type": "consumable",
		"rarity": Rarity.FIELD_TESTED,
		"effect_type": "heal",
		"effect_amount": 120.0,
		"sell_value": 15,
	},
	"field_medkit": {
		"item_name": "Field Medkit", "slot_type": "consumable", "rarity": Rarity.FIELD_TESTED,
		"effect_type": "heal", "effect_amount": 150.0, "sell_value": 12,
		"description": "Sealed trauma kit: foam, staples, a stim. Restores a lot of health at once.",
	},
	"adrenal_stim": {
		"item_name": "Adrenal Stim", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "heal", "effect_amount": 80.0, "sell_value": 8,
		"description": "Jab it in the thigh. You'll feel fine. Mostly.",
	},
	"ration_pack": {
		"item_name": "Ration Pack", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 120.0, "sell_value": 3,
		"description": "Station-issue protein brick. Eat it out of a fight: health comes back over 12 seconds.",
	},
	"dried_ashfish": {
		"item_name": "Dried Ashfish", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 60.0, "sell_value": 2,
		"description": "Pip swears it's safe. Health comes back over 12 seconds.",
	},
	"patched_satchel": {
		"item_name": "Patched Satchel", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "bag", "effect_amount": 4.0, "sell_value": 20,
		"description": "4-slot bag. Use it, or drop it on a bag slot, to carry 4 more items.",
	},
	"haulers_pack": {
		"item_name": "Hauler's Pack", "slot_type": "consumable", "rarity": Rarity.FIELD_TESTED,
		"effect_type": "bag", "effect_amount": 8.0, "sell_value": 60,
		"description": "8-slot bag. Use it, or drop it on a bag slot, to carry 8 more items.",
	},
	"frame_pack": {
		"item_name": "Trader's Frame Pack", "slot_type": "consumable", "rarity": Rarity.RECLAIMED,
		"effect_type": "bag", "effect_amount": 12.0, "sell_value": 150,
		"description": "12-slot bag, Sol's own design. Use it, or drop it on a bag slot, to carry 12 more items.",
	},
	"scrap_wire": {
		"item_name": "Scrap Wire", "slot_type": "material", "rarity": Rarity.STANDARD_ISSUE, "sell_value": 1,
		"description": "Crafting material.",
	},
	"solder_spool": {
		"item_name": "Solder Spool", "slot_type": "material", "rarity": Rarity.STANDARD_ISSUE, "sell_value": 2,
		"description": "Crafting material.",
	},
	"coolant_gel": {
		"item_name": "Coolant Gel", "slot_type": "material", "rarity": Rarity.STANDARD_ISSUE, "sell_value": 2,
		"description": "Crafting material.",
	},
	"spare_line": {
		"item_name": "Spare Fishing Line", "slot_type": "material", "rarity": Rarity.STANDARD_ISSUE, "sell_value": 1,
		"description": "Fishing supply.",
	},
	"glow_lure": {
		"item_name": "Glow Lure", "slot_type": "material", "rarity": Rarity.FIELD_TESTED, "sell_value": 4,
		"description": "Fishing supply. Filter-Eels can't resist it, says Pip.",
	},
	"event_horizon": {
		"item_name": "Event Horizon", "slot_type": "consumable", "rarity": Rarity.FIELD_TESTED,
		"effect_type": "regen", "effect_amount": 90.0, "sell_value": 6,
		"description": "Nova Quill's signature: something blue, something burning. Health returns over 12 seconds.",
	},
	"orbital_lager": {
		"item_name": "Orbital Lager", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 50.0, "sell_value": 3,
		"description": "Brewed in the Underdecks, chilled in vacuum. Health returns over 12 seconds.",
	},
	"starlight_tea": {
		"item_name": "Starlight Tea", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 40.0, "sell_value": 2,
		"description": "Arboretum leaves, station water. Health returns over 12 seconds.",
	},
	"astro_burger": {
		"item_name": "Astro Burger", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 150.0, "sell_value": 6,
		"description": "The Retro Diner's double stack: vat beef, real cheese, a toasted bun. Health returns over 12 seconds.",
	},
	"comet_fries": {
		"item_name": "Comet Fries", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 70.0, "sell_value": 3,
		"description": "Hydroponic potatoes, a dusting of station spice. Health returns over 12 seconds.",
	},
	"nebula_shake": {
		"item_name": "Nebula Shake", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 80.0, "sell_value": 4,
		"description": "Purple, swirled, faintly glittering. Nobody asks what's in it. Health returns over 12 seconds.",
	},
	"noodle_bowl": {
		"item_name": "Noodle Bowl", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 100.0, "sell_value": 4,
		"description": "Hand-pulled noodles in a broth that's been simmering since the last refit. Health returns over 12 seconds.",
	},
	"recall_beacon": {
		"item_name": "Recall Beacon", "slot_type": "consumable", "rarity": Rarity.RECLAIMED,
		"effect_type": "recall", "effect_amount": 0.0, "sell_value": 0,
		"description": "A Kessler Deepworks transit beacon. Use: after a 10 second channel, return to where it's keyed (an innkeeper keys it). 15 minute cooldown. It never runs out.",
	},
	"dumplings": {
		"item_name": "Pork-Free Dumplings", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 90.0, "sell_value": 4,
		"description": "Six to a box, vat-protein and spring onion. Health returns over 12 seconds; Well Fed: +4 Power for 15 minutes.",
	},
	"skewers": {
		"item_name": "Grill Skewers", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 80.0, "sell_value": 3,
		"description": "Charred, glazed, on a reusable steel stick (please return the stick). Health returns over 12 seconds; Well Fed: +4 Precision for 15 minutes.",
	},
	"synth_sake": {
		"item_name": "Synth-Sake", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "regen", "effect_amount": 40.0, "sell_value": 3,
		"description": "Rice wine that has never met rice. Health returns over 12 seconds; Warm Inside: +3 Synapse for 10 minutes.",
	},
	"holo_ink": {
		"item_name": "Holo-Ink Tattoo", "slot_type": "consumable", "rarity": Rarity.FIELD_TESTED,
		"effect_type": "toy", "effect_amount": 0.0, "sell_value": 5,
		"description": "Vanity. A moving holo-tattoo for an hour: a little drone loops round your wrist.",
	},
	"hydro_rose": {
		"item_name": "Hydroponic Rose", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "toy", "effect_amount": 0.0, "sell_value": 2,
		"description": "Vanity. A real rose, grown under lamps. Wear it for half an hour.",
	},
	"disco_ball": {
		"item_name": "Pocket Disco Ball", "slot_type": "consumable", "rarity": Rarity.FIELD_TESTED,
		"effect_type": "toy", "effect_amount": 0.0, "sell_value": 4,
		"description": "Toy. Throw it up; it hangs there spinning. You will dance.",
	},
	"pulp_novel": {
		"item_name": "Pulp Novel Datachip", "slot_type": "consumable", "rarity": Rarity.STANDARD_ISSUE,
		"effect_type": "toy", "effect_amount": 0.0, "sell_value": 1,
		"description": "Reading. DEEP STATION BLUES, a noir in twelve chapters. Mostly ash and trouble.",
	},
	"bait_grubs": {
		"item_name": "Bait Grubs", "slot_type": "material", "rarity": Rarity.STANDARD_ISSUE, "sell_value": 1,
		"description": "Fishing supply. Still wriggling.",
	},
}

@export var item_name: String = "Item"
## data/gear_catalog.json entry for its model ("" = none: weapons fall back to the class's held prop).
@export var gear_id: String = ""
@export var rarity: Rarity = Rarity.STANDARD_ISSUE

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
## Flat amount added to every heal the wearer casts (direct heals, each heal-over-time tick, absorb shields), before
## crits.
@export var healing_power: float = 0.0
## Flat amount added to tech / spell damage (DoT ticks, cast_hand damage: Pulse ...), before crits.
@export var potency: float = 0.0
## Ratings, turned into percentages by level (PlayerStats, data/classes.json secondary_stats): faster casts / attacks /
## ticks / GCD, crit chance, resource regeneration, and Armor (physical damage reduction).
@export var haste: float = 0.0
@export var crit: float = 0.0
@export var recovery: float = 0.0
@export var armor: float = 0.0
## Item level: what its stat budget was built from (LootGenerator: budget = item level x per_level x the tier's
## mult; drops come at about their area's level). Every piece of gear has one -- hand-made gear (starter kits, quest
## rewards, saves from before) gets it from its stats when it loads (estimate_item_level()); 0 only for non-gear.
@export var item_level: int = 0
## Its stats were rolled (LootGenerator): a catalog weapon_stats row then only sets damage and speed, never the stats.
@export var rolled_stats: bool = false
## A Relic's special effect (data/gear_catalog.json relic_effects id); "" otherwise.
@export var relic_effect: String = ""
## Armour a Field Engineering plating kit added for good (already counted in `armor`; 0 = not upgraded: one per piece).
@export var upgrade_armor: int = 0

## Consumable effect: "" means not usable.
@export var effect_type: String = ""
@export var effect_amount: float = 0.0
## A line of flavour / use text for the tooltip ("" = none).
@export var description: String = ""


func get_rarity_color() -> Color:
	return RARITY_COLORS.get(rarity, Color.WHITE)


func get_rarity_name() -> String:
	return RARITY_NAMES.get(rarity, "Standard-Issue")


func get_rarity_id() -> String:
	return RARITY_IDS.get(rarity, "standard_issue")


func get_slot_type_name() -> String:
	return SLOT_TYPE_NAMES.get(slot_type, slot_type.capitalize())


func is_stackable() -> bool:
	return slot_type in STACKABLE_SLOT_TYPES


func get_max_stack() -> int:
	return MAX_STACK_SIZE if is_stackable() else 1


## What a vendor pays for one: the explicit sell_value, else by rarity -- and for gear, more per item level.
func get_sell_value() -> int:
	if sell_value > 0:
		return sell_value
	var base := int(RARITY_SELL_VALUES.get(rarity, 5))
	if is_gear() and item_level > 1:
		return roundi(base * (1.0 + SELL_PER_LEVEL * (item_level - 1)))
	return base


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
	for s2 in SECONDARY_NAMES:
		if float(get(s2)) != 0.0:
			bonuses[SECONDARY_NAMES[s2]] = float(get(s2))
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
	for s2 in SECONDARY_NAMES:
		if float(get(s2)) != 0.0:
			data[s2] = float(get(s2))
	if item_level > 0:
		data["item_level"] = item_level
	if rolled_stats:
		data["rolled_stats"] = true
	if relic_effect != "":
		data["relic_effect"] = relic_effect
	if upgrade_armor > 0:
		data["upgrade_armor"] = upgrade_armor
	if weapon_kind != "":
		data["weapon_kind"] = weapon_kind
	if stack_count > 1:
		data["stack_count"] = stack_count
	if gear_id != "":
		data["gear_id"] = gear_id
	if effect_type != "":
		data["effect_type"] = effect_type
		data["effect_amount"] = effect_amount
	if description != "":
		data["description"] = description
	return data


## Reconstructs an Item from a Dictionary produced by to_dict().
static func from_dict(data: Dictionary) -> Item:
	if ITEM_MIGRATION.has(data.get("item_name", "")):
		var moved: Dictionary = (ITEM_MIGRATION[data.item_name] as Dictionary).duplicate()
		for k in ["rarity", "stack_count", "sell_value", "relic_effect"]:
			if data.has(k):
				moved[k] = data[k]
		data = moved
	var item := Item.new()
	item.item_name = data.get("item_name", "Item")
	item.rarity = rarity_from(data.get("rarity", Rarity.STANDARD_ISSUE))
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
	if GEAR_MIGRATION.has(item.gear_id):
		var g: Dictionary = GEAR_MIGRATION[item.gear_id]
		item.gear_id = String(g.gear_id)
		item.item_name = item.item_name.replace(String(g.from), String(g.to))
	item.weapon_damage_min = float(data.get("weapon_damage_min", 0.0))
	item.weapon_damage_max = float(data.get("weapon_damage_max", 0.0))
	for s2 in SECONDARY_NAMES:
		item.set(s2, float(data.get(s2, 0.0)))
	item.item_level = int(data.get("item_level", 0))
	item.rolled_stats = bool(data.get("rolled_stats", false))
	item.relic_effect = String(data.get("relic_effect", ""))
	item.upgrade_armor = int(data.get("upgrade_armor", 0))
	item.weapon_kind = String(data.get("weapon_kind", ""))
	item.effect_type = data.get("effect_type", "")
	item.effect_amount = float(data.get("effect_amount", 0.0))
	item.description = String(data.get("description", ""))
	item.apply_catalog_stats()
	if item.slot_type == "primary_weapon" and item.weapon_speed <= 0.0:
		item._fill_weapon_stats()
	if item.gear_id == "" and item.weapon_kind != "":
		item.gear_id = String(GearCatalog.weapon_rule(item.weapon_kind).get("gear_id", ""))     # (drops saved before)
	if item.item_level > PlayerStats.max_level():
		item.item_level = PlayerStats.max_level()        # (made while the cap was 60)
	if item.rarity == Rarity.RELIC and item.rolled_stats and item.item_level < PlayerStats.max_level():
		item._demote_relic()
	if item.rarity == Rarity.RELIC and item.relic_effect == "" and item.is_gear():
		item.relic_effect = GearCatalog.relic_effect_for(item.item_name)      # every Relic carries one
	if item.is_gear() and item.item_level <= 0:
		item.item_level = item.estimate_item_level()       # (hand-made gear, saves from before item levels)
	return item


## A generated Relic from below max level (made while the cap was lower): it becomes a Prototype -- no relic effect,
## its "of <effect>" suffix gone and a Relic prefix swapped for "Prototype"; its stats stay.
func _demote_relic() -> void:
	rarity = Rarity.PROTOTYPE
	var fx := GearCatalog.relic_effect(relic_effect)
	var suffix := " " + String(fx.get("suffix", ""))
	if fx.has("suffix") and item_name.ends_with(suffix):
		item_name = item_name.trim_suffix(suffix)
	relic_effect = ""
	for p: String in LootGenerator.RARITY_PREFIXES[Rarity.RELIC]:
		if item_name.begins_with(p + " "):
			item_name = "Prototype " + item_name.trim_prefix(p + " ")
			break


## The level it takes to equip it: REQUIRED_LEVEL_GAP below its item level (at least 1), max level for a Relic;
## 0 for non-gear. Tools (fishing rods: a proficiency's, not a fighter's) need level 1 whatever their rarity.
func required_level() -> int:
	if not is_gear():
		return 0
	if slot_type == "tool":
		return 1
	if rarity == Rarity.RELIC:
		return PlayerStats.max_level()
	return clampi(item_level - REQUIRED_LEVEL_GAP, 1, PlayerStats.max_level())


## Can a character of `level` equip it?
func can_equip_at(level: int) -> bool:
	return required_level() <= level


## The item level its stats are worth (gear without one: hand-made pieces, saves from before item levels): the level
## LootGenerator would have needed to give its rarity these stats -- its biggest attribute (the whole budget; a
## hand-made weapon: its damage instead), else its Armor, else its biggest secondary; at least 1.
func estimate_item_level() -> int:
	var sb := GearCatalog.stat_budget()
	var mult := float(sb.get("tiers", {}).get(get_rarity_id(), {}).get("mult", 1.0)) * float(sb.get("per_level", 1.0))
	var est := 1.0
	var top := 0.0
	for s in ["power", "precision", "vitality", "synapse"]:
		top = maxf(top, float(get(s)))
	var slot_w := float(sb.get("armor_slots", {}).get(slot_type, 0.0))
	if weapon_speed > 0.0 and not (rolled_stats and top > 0.0):          # (a rolled weapon's attribute is the budget)
		var rules: Dictionary = GearCatalog.data().get("weapon_rules", {})
		var rule := GearCatalog.weapon_rule(weapon_kind if weapon_kind != "" else GearCatalog.weapon_kind_for(item_name))
		var dmul := float(rules.get("rarity_damage", {}).get(get_rarity_id(), 1.0))
		var base := (float(rule.get("damage_min", 5)) + float(rule.get("damage_max", 7))) * 0.5
		var r := damage_range()
		est = ((r.x + r.y) * 0.5 / maxf(dmul, 0.01) - base) / maxf(float(rule.get("damage_per_level", 0.5)), 0.01) + 1.0
	elif top > 0.0:
		est = top / maxf(mult, 0.01)
	elif armor > 0.0 and slot_w > 0.0:
		est = armor / maxf(float(sb.get("armor_per_level", 2.0)) * slot_w * mult / float(sb.get("per_level", 1.0)), 0.01)
	else:
		var sec := 0.0
		for s2 in SECONDARY_NAMES:
			sec = maxf(sec, float(get(s2)))
		est = sec / maxf(mult * float(sb.get("secondary_share", 0.7)), 0.01)
	return clampi(roundi(est), 1, PlayerStats.max_level())


## Equippable (not a material, consumable, fish or junk).
func is_gear() -> bool:
	return slot_type != "" and not is_stackable() and slot_type != "consumable" and slot_type != "quest"


## An old drop saved before generated weapons had weapon stats: its type from its name, its level estimated from its
## biggest stat bonus (LootGenerator gave level x rarity multiplier), then the catalog's weapon_rules.
func _fill_weapon_stats() -> void:
	var kind := weapon_kind if weapon_kind != "" else GearCatalog.weapon_kind_for(item_name)
	var top := 0.0
	for s in ["power", "precision", "vitality", "synapse"]:
		top = maxf(top, float(get(s)))
	var mult := float(GearCatalog.data().get("weapon_rules", {}).get("rarity_stat", {}).get(get_rarity_id(), 1.0))
	GearCatalog.apply_weapon_rule(self, kind, maxi(1, roundi(top / maxf(mult, 0.01))))


## Weapon stats from the gear catalog's weapon_stats row for this item's rarity (no-op without one): damage range,
## attack speed and the row's stat bonuses (stats the row doesn't list are 0) -- unless the stats were rolled (loot).
func apply_catalog_stats() -> void:
	var ws := GearCatalog.weapon_stats(gear_id, rarity)
	if ws.is_empty():
		return
	weapon_damage_min = float(ws.get("damage_min", 0.0))
	weapon_damage_max = float(ws.get("damage_max", 0.0))
	weapon_damage = (weapon_damage_min + weapon_damage_max) * 0.5
	weapon_speed = float(ws.get("weapon_speed", weapon_speed))
	if rolled_stats:
		return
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


## A Rarity from an enum value, a tier id / display name ("field_tested", "Field-Tested") or an old WoW rarity name
## ("uncommon"); unknown names are Standard-Issue.
static func rarity_from(value: Variant) -> Rarity:
	if value is String or value is StringName:
		var v := String(value).to_lower()
		for r in RARITY_IDS:
			if RARITY_IDS[r] == v or String(RARITY_NAMES[r]).to_lower() == v:
				return r
		return LEGACY_RARITY_NAMES.get(v, Rarity.STANDARD_ISSUE)
	return clampi(int(value), Rarity.STANDARD_ISSUE, Rarity.RELIC) as Rarity


## Creates a consumable item from a CONSUMABLES template key.
static func create_consumable(consumable_id: String, count: int = 1) -> Item:
	var template: Dictionary = CONSUMABLES.get(consumable_id, {})
	if template.is_empty():
		return null
	var item := Item.new()
	item.item_name = template.get("item_name", "Consumable")
	item.slot_type = template.get("slot_type", "consumable")
	item.rarity = template.get("rarity", Rarity.STANDARD_ISSUE)
	item.effect_type = template.get("effect_type", "")
	item.effect_amount = template.get("effect_amount", 0.0)
	item.sell_value = template.get("sell_value", 0)
	item.description = template.get("description", "")
	item.stack_count = count
	return item
