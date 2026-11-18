class_name LootGenerator
extends RefCounted
## Random loot (ported from the 2D project's loot_generator.gd, reworked for Hollowfront's tiers): a DROP_CHANCE roll for
## a random piece of gear at the enemy's level. 3D addition: roll() puts together everything one kill leaves in its
## corpse -- Credits, the enemy type's loot_table materials (data/enemy_types.json) and the gear roll -- as 2D
## _award_kill_rewards() did.
##
## A generated item (data/gear_catalog.json stat_budget, weapon_rules, relic_effects):
##  - rarity: one of the five tiers by weight, up to the kill's cap (an enemy's max_loot_rarity, else stat_budget.drop_cap:
##    Reclaimed in the starter zone; Prototype is for dungeon bosses); Relics only drop at max level (data/classes.json
##    max_level)
##  - a stat budget = item level x per_level x the tier's mult: the primary attribute gets all of it, each secondary
##    secondary_share of it. Standard-Issue: the primary only; Field-Tested: +1 secondary; Reclaimed: +2; Prototype: +2
##    on a bigger budget; Relic: like Prototype, plus a special effect (and "of <effect>" in its name)
##  - what it rolls depends on the slot / weapon type (profiles): guns Reflex + Critical Strike / Haste; melee weapons
##    Might + Critical Strike / Armor; injectors and caster gear (neural links, implants, Focus Orbs) Synapse + a
##    Healing Power profile ("Lifeline") or a Potency profile ("Blight"), sometimes both at reduced values
##    ("Lifeblight"); armour pieces any primary, Armor by slot and a pool of secondaries; augments a primary and a pool
##  - weapons also get damage range and attack speed: weapon_rules by type (Blade, Rifle ...), the Scrap Injector its
##    catalog weapon_stats row
##  - headgear is one of the gear library's headgear items (data/gear_catalog.json items with a "loot" entry: Hard Hat,
##    Tactical Helmet, ...): its model (gear_id), its name and its own stat profile (loot.primary / secondaries, Armor
##    scaled by loot.armor_scale)
##  - gear families (data/gear_catalog.json families; tools/blender/gear/families.py): a random drop comes from a
##    family -- the Ashen Reaches band its level falls in (Scrap 1-4, Salvager 5-8, Frontier Guard 9+), a Cinder Rat
##    kill's Cinder Rat gear, a dungeon boss table's set (Kessler Containment, Brood-Chitin) -- and takes the family's
##    piece for its slot (Headgear, Shoulders, Chest, Gloves, Legs, Boots, Belt: its model and name; a helmet's own stat
##    profile) or its weapon kind (Rifle, Pulse Pistol, Blade, Injector: rolled as that kind). Slots no family covers
##    (neural links, implants, augments, offhands) drop as before. A drop asked for by base name (or a gear id: vendors)
##    keeps it, unless a family is named too (a boss table's "Battle Axe" in Brood-Chitin: its cleaver, rolled as an
##    axe).

## Chance an enemy drops an item on death. Edit this to change drop rates.
const DROP_CHANCE: float = 0.4
## A drop's item level may sit this far past its area's band (an elite's level is the band's low end + elite_bonus).
const BAND_SLACK := 1

const SLOT_TYPES: Array[String] = [
	"headgear", "neural_link", "shoulders",
	"chestplate", "gloves", "belt",
	"legs", "boots", "implant",
	"augment", "primary_weapon", "offhand",
]

const BASE_NAMES: Dictionary = {
	"headgear": [],                    # the catalog's headgear items (headgear_ids())
	"neural_link": ["Cortex Link", "Neuro-Tap", "Mind Wire", "Synapse Jack"],
	"shoulders": ["Pauldrons", "Spaulders", "Shoulder Plates", "Mantle"],
	"chestplate": ["Plating", "Vest", "Chestguard", "Carapace"],
	"gloves": ["Gauntlets", "Grips", "Handguards", "Mitts"],
	"belt": ["Belt", "Girdle", "Sash", "Waistguard"],
	"legs": ["Greaves", "Leg Guards", "Trousers", "Leggings"],
	"boots": ["Boots", "Treads", "Sabatons", "Stompers"],
	"implant": ["Cortex Implant", "Bio-Node", "Nerve Graft", "Stim Port"],
	"augment": ["Augment Core", "Insignia", "Charm", "Rune"],
	"primary_weapon": ["Blade", "Rifle", "Cannon", "Battle Axe", "Pulse Pistol", "Scrap Injector"],
	"offhand": ["Buckler", "Focus Orb", "Shield Cell", "Sidearm"],
}

## Which stat profile (data/gear_catalog.json stat_budget.profiles) a slot / base name rolls.
const ARMOR_SLOTS: Array[String] = ["headgear", "shoulders", "chestplate", "gloves", "belt", "legs", "boots"]
const CASTER_SLOTS: Array[String] = ["neural_link", "implant"]
const CASTER_BASES: Array[String] = ["Scrap Injector", "Injector", "Focus Orb"]
const GUN_BASES: Array[String] = ["Rifle", "Cannon", "Pulse Pistol", "Sidearm"]
const MELEE_BASES: Array[String] = ["Blade", "Battle Axe"]
const SHIELD_BASES: Array[String] = ["Buckler", "Shield Cell"]
## The injector loot drop: the gear library's model and damage / speed rows.
const INJECTOR_GEAR_ID := "scrap_injector"
## Caster profile names in the item name.
const PROFILE_NAMES := {"healing": "Lifeline", "potency": "Blight", "hybrid": "Lifeblight"}

const RARITY_PREFIXES: Dictionary = {
	Item.Rarity.STANDARD_ISSUE: ["Standard", "Issued", "Salvaged"],
	Item.Rarity.FIELD_TESTED: ["Field-Tested", "Tuned", "Reinforced"],
	Item.Rarity.RECLAIMED: ["Reclaimed", "Hardened", "Restored"],
	Item.Rarity.PROTOTYPE: ["Prototype", "Experimental", "Pristine"],
	Item.Rarity.RELIC: ["Relic", "Ancient", "Ascendant"],
}


## A tier by its stat_budget weight, never above `max_rarity`; Relic only when `level` is the max level.
static func _roll_rarity(level: int, max_rarity: int = Item.Rarity.RELIC) -> Item.Rarity:
	var tiers: Dictionary = GearCatalog.stat_budget().get("tiers", {})
	var pool: Array = []
	var total := 0.0
	for r in Item.RARITY_IDS:
		if r > max_rarity or (r == Item.Rarity.RELIC and level < PlayerStats.max_level()):
			continue
		var w := float(tiers.get(Item.RARITY_IDS[r], {}).get("weight", 0.0))
		pool.append([r, w])
		total += w
	var roll := randf() * total
	for e in pool:
		roll -= float(e[1])
		if roll < 0.0:
			return e[0]
	return Item.Rarity.STANDARD_ISSUE


## Builds a random item for an enemy of `enemy_level` (`rarity` forces the tier, tests; -1 = roll, up to `max_rarity`;
## a Relic is only ever made at max level), optionally in `slot` with base name `base`. `ragged`: that ragged-line
## catalog item (levels 1-10; a vendor's stock: data/vendors.json) instead of a random one for the slot.
static func generate_item(enemy_level: int, rarity := -1, slot := "", base := "", max_rarity: int = Item.Rarity.RELIC, ragged := "",
		family := "") -> Item:
	var level := maxi(enemy_level, 1)
	var item := Item.new()
	item.slot_type = slot if slot != "" else SLOT_TYPES[randi() % SLOT_TYPES.size()]
	var r: Item.Rarity = _roll_rarity(level, max_rarity) if rarity < 0 else rarity as Item.Rarity
	if r == Item.Rarity.RELIC and level < PlayerStats.max_level():
		r = Item.Rarity.PROTOTYPE
	item.rarity = r
	item.item_level = level
	item.rolled_stats = true
	var names: Array = BASE_NAMES[item.slot_type] if item.slot_type != "headgear" else headgear_ids()
	var b: String = base if base != "" else String(names.pick_random()) if not names.is_empty() else "Helm"
	# the family's piece for the slot / weapon kind (its model, name and, for weapons, its weapon type); an asked-for
	# gear id (vendors: ragged) is that piece
	var ragged_id := ""
	var fam := family if family != "" else (family_for(level) if base == "" else "")
	if ragged != "" and GearCatalog.has(ragged):
		ragged_id = ragged
	elif fam != "":
		ragged_id = family_piece(fam, item.slot_type, base)
	if ragged_id != "":
		var rg := GearCatalog.item(ragged_id)
		item.gear_id = ragged_id
		if base == "":
			b = String(rg.get("weapon_kind", rg.get("display_name", b)))
	var sb := GearCatalog.stat_budget()
	var tier: Dictionary = sb.get("tiers", {}).get(item.get_rarity_id(), {})
	var budget := level * float(sb.get("per_level", 1.0)) * float(tier.get("mult", 1.0))
	var share := budget * float(sb.get("secondary_share", 0.7))
	var count := int(tier.get("secondaries", 0))
	var kind := _profile_kind(item.slot_type, b)
	var prof: Dictionary = sb.get("profiles", {}).get(kind, {})
	var armor_scale := 1.0
	if item.slot_type == "headgear" and ragged_id != "":
		prof = GearCatalog.item(ragged_id).get("loot", prof)
		armor_scale = float(prof.get("armor_scale", 1.0))
	elif item.slot_type == "headgear":
		var ids := headgear_ids()
		var hid := b if ids.has(b) else String(ids.pick_random()) if not ids.is_empty() else ""
		if hid != "":
			var hg := GearCatalog.item(hid)
			item.gear_id = hid
			b = String(hg.get("display_name", b))
			prof = hg.get("loot", prof)
			armor_scale = float(prof.get("armor_scale", 1.0))

	# weapons: damage range + speed
	if item.slot_type == "primary_weapon":
		if b == "Scrap Injector" and (item.gear_id == "" or not GearCatalog.weapon_stats(item.gear_id, item.rarity).is_empty()):
			if item.gear_id == "":
				item.gear_id = INJECTOR_GEAR_ID
			item.apply_catalog_stats()
		else:
			GearCatalog.apply_weapon_rule(item, GearCatalog.weapon_kind_for(b), level)
			for s in ["power", "precision", "vitality", "synapse"]:
				item.set(s, 0.0)          # the budget below sets the primary

	# primary attribute
	var primary := String((prof.get("primary", ["vitality"]) as Array).pick_random())
	item.set(primary, maxf(1.0, roundf(budget)))

	# secondaries
	var picked: Array[String] = []
	var profile_word := ""
	if kind == "caster" and count > 0:
		var hybrid := count >= 2 and randf() < float(prof.get("hybrid_chance", 0.15))
		if hybrid:
			var scale := float(prof.get("hybrid_scale", 0.6))
			item.healing_power = maxf(1.0, roundf(share * scale))
			item.potency = maxf(1.0, roundf(share * scale))
			picked.append_array(["healing_power", "potency"])
			profile_word = PROFILE_NAMES.hybrid
		else:
			var which := "healing" if randf() < 0.5 else "potency"
			var stat := String((prof.get(which, ["healing_power"]) as Array)[0])
			item.set(stat, maxf(1.0, roundf(share)))
			picked.append(stat)
			profile_word = PROFILE_NAMES[which]
	var pool: Array = (prof.get("secondaries", []) as Array).filter(func(x: String) -> bool: return not picked.has(x))
	pool.shuffle()
	while picked.size() < count and not pool.is_empty():
		var stat := String(pool.pop_back())
		item.set(stat, float(item.get(stat)) + maxf(1.0, roundf(share)))
		picked.append(stat)

	# armour pieces (and shields) carry Armor by slot
	var slot_w := float(sb.get("armor_slots", {}).get(item.slot_type, 0.0))
	if slot_w > 0.0 and (item.slot_type in ARMOR_SLOTS or b in SHIELD_BASES):
		item.armor += maxf(1.0, roundf(level * float(sb.get("armor_per_level", 2.0)) * slot_w * armor_scale * float(tier.get("mult", 1.0))))

	# name, Relic effect
	if ragged_id != "":
		var rg := GearCatalog.item(ragged_id)
		b = String(rg.get("display_name", b))
		item.weapon_kind = String(rg.get("weapon_kind", "")) if base == "" else item.weapon_kind
	var prefix := String((RARITY_PREFIXES[r] as Array).pick_random())
	item.item_name = "%s %s%s" % [prefix, (profile_word + " ") if profile_word != "" else "", b]
	if r == Item.Rarity.RELIC:
		item.relic_effect = String(GearCatalog.relic_effect_ids().pick_random())
		item.item_name += " " + String(GearCatalog.relic_effect(item.relic_effect).get("suffix", ""))
	return item


## The families (data/gear_catalog.json families).
static func families() -> Dictionary:
	var out: Dictionary = GearCatalog.data().get("families", {}).duplicate()
	out.erase("_about")
	return out


## The family a drop comes from: a Cinder Rat's kill (`enemy_type` of category cinder_rat: the Rats, Vex) is Cinder Rat
## gear, otherwise one of the Ashen Reaches band families (families with "band") whose levels it falls in -- two share
## a band (Salvager / Scavenger 5-8, Frontier Guard / Trooper 9-13, Frontier Guard / Spacer 12-13): either, at random
## -- past the last band, the one that starts highest.
static var _family_rng: RandomNumberGenerator


static func family_for(level: int, enemy_type := "") -> String:
	if enemy_type != "" and String(EnemyTypes.get_enemy_data(enemy_type).get("category", "")) == "cinder_rat":
		return "cinder_rat"
	var best := ""
	var best_lo := -1
	var hits := []
	var fams := families()
	for id: String in fams:
		var f: Dictionary = fams[id]
		if not f.get("band", false) or not _worn_here(f):
			continue
		var lv: Array = f.get("levels", [1, 1])
		if level >= int(lv[0]) and level <= int(lv[1]):
			hits.append(id)
		if level > int(lv[1]) and int(lv[0]) > best_lo:
			best = id
			best_lo = int(lv[0])
	if hits.size() > 1:
		# (its own generator: a draw from the global one shifted every later roll -- a seeded test's whole fight)
		if _family_rng == null:
			_family_rng = RandomNumberGenerator.new()
			_family_rng.seed = Time.get_ticks_usec()
		return String(hits[_family_rng.randi() % hits.size()])
	return String(hits[0]) if not hits.is_empty() else best


## Can the bodies in use wear the family? A pack family (POLYGON Sci-Fi Worlds pieces) only on a library that has its
## parts (v7): on the others it would drop as gear that shows nothing.
static func _worn_here(f: Dictionary) -> bool:
	if not f.get("pack", false):
		return true
	var chest := String(f.get("armor", {}).get("chestplate", ""))
	return CharacterParts.has_part(String(GearCatalog.attach_settings(chest).get("parts", {}).get("masculine", "")))


## A base name -> the family weapon kind that stands in for it (a Cannon is the family's rifle, an axe its blade).
const KIND_FOR_BASE := {"Rifle": "Rifle", "Cannon": "Rifle", "Pulse Pistol": "Pulse Pistol", "Sidearm": "Pulse Pistol",
	"Blade": "Blade", "Battle Axe": "Blade", "Scrap Injector": "Injector", "Injector": "Injector"}


## The family's piece (a catalog id) for `slot` -- a weapon: for `base`'s kind, else any of its weapons (a pack family
## without weapons: its "weapons_from" family's); "" if the family doesn't cover the slot.
static func family_piece(family: String, slot: String, base := "") -> String:
	var f: Dictionary = families().get(family, {})
	if f.is_empty():
		return ""
	if slot == "primary_weapon":
		if (f.get("weapons", {}) as Dictionary).is_empty() and f.has("weapons_from"):   # (a pack family: its band partner's)
			f = families().get(String(f.weapons_from), f)
		var w: Dictionary = f.get("weapons", {})
		if base != "":
			return String(w.get(KIND_FOR_BASE.get(base, ""), ""))
		return String(w.values().pick_random()) if not w.is_empty() else ""
	return String(f.get("armor", {}).get(slot, ""))


## The ragged line's catalog items (the Scrap family's, levels 1-4 loot) for `slot`.
static func ragged_ids(slot: String) -> Array:
	var out := []
	for id: String in GearCatalog.data().get("items", {}):
		var it := GearCatalog.item(id)
		if bool(it.get("ragged", false)) and String(it.get("slot", "")) == slot:
			out.append(id)
	return out


## The gear library's headgear items that drop as loot (catalog items in the headgear slot with a "loot" profile; the
## ragged helmet only drops at levels 1-10, through ragged_ids()).
static func headgear_ids() -> Array:
	var out := []
	var items: Dictionary = GearCatalog.data().get("items", {})
	for id in items:
		if String(items[id].get("slot", "")) == "headgear" and items[id].has("loot") and not items[id].get("ragged", false):
			out.append(String(id))
	return out


## The stat profile for a slot / base name: gun, melee, caster, armor or trinket.
static func _profile_kind(slot: String, base: String) -> String:
	if base in CASTER_BASES or slot in CASTER_SLOTS:
		return "caster"
	if base in GUN_BASES:
		return "gun"
	if base in MELEE_BASES or base in SHIELD_BASES:
		return "melee"
	if slot in ARMOR_SLOTS:
		return "armor"
	return "trinket"


## The best tier a kill of `enemy_type` can drop: its max_loot_rarity, else stat_budget.drop_cap.
static func max_rarity_for(enemy_type: String) -> Item.Rarity:
	return max_rarity_from(EnemyTypes.get_enemy_data(enemy_type))


static func max_rarity_from(enemy_data: Dictionary) -> Item.Rarity:
	return Item.rarity_from(enemy_data.get("max_loot_rarity", GearCatalog.stat_budget().get("drop_cap", "reclaimed")))


## What one kill of `enemy_type` at `level` leaves behind: {"credits": int, "items": Array[Item]}. The random gear
## drop's chance is the type's gear_chance (default DROP_CHANCE); a type with guaranteed_gear (a tier id) always drops
## one piece of that tier or the next one up (capped by max_loot_rarity) instead. `band`: the level band of where it
## died (drop_band()); the gear comes at about that area's level (drop_level()).
static func roll(enemy_type: String, level: int, band := Vector2i.ZERO, at := Vector3.ZERO) -> Dictionary:
	var data := EnemyTypes.get_enemy_data(enemy_type)
	level = drop_level(level, band, at)
	var items: Array[Item] = []
	for entry: Dictionary in data.get("loot_table", []):
		if randf() < float(entry.get("chance", 0.0)):
			items.append(Item.from_dict(entry))
	var fam := family_for(level, enemy_type)
	if data.has("guaranteed_gear"):        # bosses / rare elites: one piece of at least that tier, always
		var lo := Item.rarity_from(data.guaranteed_gear)
		var top := max_rarity_from(data)
		items.append(generate_item(level, randi_range(lo, maxi(lo, mini(top, lo + 1))), "", "", top, "", fam))
	elif randf() < float(data.get("gear_chance", DROP_CHANCE)):
		items.append(generate_item(level, -1, "", "", max_rarity_from(data), "", fam))
	return {"credits": randi_range(int(data.get("credit_reward_min", 0)), int(data.get("credit_reward_max", 0))), "items": items}


## The item level of a drop from a level-`level` kill in an area of level `band` ([low, high]; ZERO = unknown): about
## the area's level -- the kill's level, a level under it at some spots (by place, so no dice are spent), kept within
## the band (BAND_SLACK either side, elites' bonus above).
static func drop_level(level: int, band := Vector2i.ZERO, at := Vector3.ZERO) -> int:
	var lvl := level - absi(hash(Vector2i(roundi(at.x * 0.5), roundi(at.z * 0.5)))) % 2 if at != Vector3.ZERO else level
	if band != Vector2i.ZERO:
		lvl = clampi(lvl, band.x - BAND_SLACK, band.y + BAND_SLACK + int(Leveling.data().get("elite_bonus", 2)))
	return clampi(lvl, 1, PlayerStats.max_level())


## The level band of the place `at` (a dungeon instance's own levels inside one, else the zone's: Leveling.band_at).
static func drop_band(tree: SceneTree, at: Vector3) -> Vector2i:
	for d in tree.get_nodes_in_group(&"underdeep"):
		if (d as Node3D).global_position.distance_to(at) < Underdeep.EXTENT:
			return Vector2i(Underdeep.LEVELS[0], Underdeep.LEVELS[1])
	return Leveling.band_at(at)
