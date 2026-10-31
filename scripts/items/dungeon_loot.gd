class_name DungeonLoot
extends RefCounted
## The Underdeep's loot (data/dungeon_loot.json; see its _about): a boss's themed table -- Reclaimed / Prototype only,
## one piece for the looter's class and one from the whole table, its materials, The Maw's unique trinket -- and the
## dungeon's chests. Pieces are LootGenerator items (model, weapon rules, stat budget at the drop's level) given the
## table's name, with their whole primary budget moved onto the entry's attribute.

const PATH := "res://data/dungeon_loot.json"
const PRIMARIES: Array[String] = ["power", "precision", "vitality", "synapse"]

static var _data: Dictionary = {}


static func table() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


## The class the loot is for (the player's).
static func looter_class() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	for p in Party.members(tree):
		if p.get("stats"):
			return String(p.stats.class_id)
	return "soldier"


## What `boss_type` (killed at `level`) leaves in its corpse: {"credits", "items"}.
static func boss_roll(boss_type: String, level: int) -> Dictionary:
	var t: Dictionary = table().get("bosses", {}).get(boss_type, {})
	var items: Array[Item] = []
	var entries: Array = t.get("items", [])
	var cls := looter_class()
	var mine := entries.filter(func(e: Dictionary) -> bool: return String(e.get("class", "any")) == cls)
	var first: Dictionary = mine.pick_random() if not mine.is_empty() else (entries.pick_random() if not entries.is_empty() else {})
	if not first.is_empty():
		var fam := String(t.get("family", ""))               # the boss's gear family (its set's looks)
		items.append(make(first, level, _rarity(float(t.get("prototype_chance", 0.3))), fam))
		var rest := entries.filter(func(e: Dictionary) -> bool: return e != first)
		if not rest.is_empty():
			items.append(make(rest.pick_random(), level, _rarity(float(t.get("prototype_chance", 0.3))), fam))
	for m: Dictionary in t.get("materials", []):
		if randf() < float(m.get("chance", 0.0)):
			items.append(Item.from_dict(m))
	if t.has("unique"):
		items.append(Item.from_dict(t.unique))
	var cr: Array = t.get("credits", [0, 0])
	return {"credits": randi_range(int(cr[0]), int(cr[1])), "items": items}


## What Chest_<index> (1-based) holds at `level`.
static func chest_roll(index: int, level: int) -> Dictionary:
	var chests: Array = table().get("chests", [])
	var c: Dictionary = chests[clampi(index - 1, 0, chests.size() - 1)] if not chests.is_empty() else {}
	var items: Array[Item] = []
	for i in int(c.get("pieces", 1)):
		var r := _rarity(float(c.get("prototype_chance", 0.0)))
		items.append(LootGenerator.generate_item(level, r, "", "", Item.Rarity.PROTOTYPE))
	for m: Dictionary in c.get("materials", []):
		if randf() < float(m.get("chance", 0.0)):
			items.append(Item.from_dict(m))
	var cr: Array = c.get("credits", [10, 20])
	return {"credits": randi_range(int(cr[0]), int(cr[1])), "items": items}


static func chest_name(index: int) -> String:
	var chests: Array = table().get("chests", [])
	return String((chests[clampi(index - 1, 0, chests.size() - 1)] as Dictionary).get("name", "Chest")) if not chests.is_empty() else "Chest"


static func _rarity(prototype_chance: float) -> Item.Rarity:
	return Item.Rarity.PROTOTYPE if randf() < prototype_chance else Item.Rarity.RECLAIMED


## A table entry made at `level` and `rarity`: its name, its slot / base, its budget on its primary.
static func make(entry: Dictionary, level: int, rarity: Item.Rarity, family := "") -> Item:
	var it := LootGenerator.generate_item(level, rarity, String(entry.get("slot", "")), String(entry.get("base", "")), Item.Rarity.PROTOTYPE,
		"", family)
	var want := String(entry.get("primary", ""))
	if want in PRIMARIES:
		var have := ""
		for s in PRIMARIES:
			if have == "" or float(it.get(s)) > float(it.get(have)):
				have = s
		if have != want and float(it.get(have)) > 0.0:
			var v := float(it.get(have))
			it.set(have, float(it.get(want)))
			it.set(want, v)
	it.item_name = String(entry.get("name", it.item_name))
	return it
