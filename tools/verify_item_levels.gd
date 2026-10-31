extends SceneTree
## Item level and required level (scripts/items/item.gd, equipment.gd, loot_generator.gd, quest_log.gd):
##  - every piece of gear has an item level: drops and vendor stock from their level, hand-made gear (starter outfits and
##    weapons, quest rewards, the dungeon's unique, a secret's reward) and saves from before from their stats
##    (Item.estimate_item_level(): the level LootGenerator would have needed for them), quest rewards from their quest
##  - the required level is REQUIRED_LEVEL_GAP under it (Relics: max level); the stat budget follows the item level
##  - the tooltip says "Item Level 12" and "Requires Level 10", red while you're below it
##  - you can't equip gear above your level (a chat message says why); at its level you can
##  - loading a save puts gear worn above the character's level back in the bags (and says so)
##  - drops come at about their area's level: the kill's level, kept within the area's band (the zone's, a dungeon's own)
## Run: godot --headless --path . -s res://tools/verify_item_levels.gd

const TestEnv := preload("res://tools/test_env.gd")


## Stands in for the player for the tooltip (its level).
class FakePlayer:
	extends Node3D
	var stats := {"level": 1}


var _ok := true
var _notes: Array[String] = []


func _initialize() -> void:
	if not TestEnv.start(self, "verify_item_levels"):
		return
	_run()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	await process_frame
	var ql := QuestLog.instance()
	ql.reset()
	ql.notify.connect(func(text: String, _kind: String) -> void: _notes.append(text))
	_generated()
	_estimates()
	_hand_made()
	await _tooltip(world)
	_equip(ql)
	_save(ql)
	_drops(world)
	print("[item levels] all ok: ", _ok)
	quit(0 if _ok else 1)


func _generated() -> void:
	print("[item levels] ---- generated gear")
	var bad := PackedStringArray()
	var n := 0
	for level in [1, 4, 9, 13, 20, 33, 40]:
		for r in Item.RARITY_IDS:
			for k in 6:
				var it := LootGenerator.generate_item(level, r)
				n += 1
				var want_req := PlayerStats.max_level() if it.rarity == Item.Rarity.RELIC else maxi(level - Item.REQUIRED_LEVEL_GAP, 1)
				var back := Item.from_dict(it.to_dict())
				if it.item_level != level or it.required_level() != want_req or back.item_level != level:
					bad.append("%s L%d ilvl %d req %d" % [it.item_name, level, it.item_level, it.required_level()])
	_check(bad.is_empty(), "%d generated pieces: item level = the level they were made for, required level %d under it (Relics: %d), kept through a save%s" % [
		n, Item.REQUIRED_LEVEL_GAP, PlayerStats.max_level(), "" if bad.is_empty() else " BAD " + ", ".join(bad.slice(0, 5))])
	# the stat budget follows the item level
	var lo := LootGenerator.generate_item(10, Item.Rarity.FIELD_TESTED, "chestplate")
	var hi := LootGenerator.generate_item(20, Item.Rarity.FIELD_TESTED, "chestplate")
	var top := func(it: Item) -> float: return maxf(maxf(it.power, it.precision), maxf(it.vitality, it.synapse))
	_check(is_equal_approx(top.call(hi), 2.0 * top.call(lo)) and hi.armor > lo.armor,
		"item level drives the stat budget: a Field-Tested chest at item level 20 has twice the attribute of one at 10 (%.0f vs %.0f), and more Armor (%.0f vs %.0f)" % [
			top.call(hi), top.call(lo), hi.armor, lo.armor])


## Gear saved without an item level gets one from its stats -- close to what it was made at.
func _estimates() -> void:
	print("[item levels] ---- item levels from stats")
	var n := 0
	var close := 0
	var worst := ""
	for level in [3, 6, 10, 14, 20, 30, 40]:
		for r in [Item.Rarity.STANDARD_ISSUE, Item.Rarity.FIELD_TESTED, Item.Rarity.RECLAIMED, Item.Rarity.PROTOTYPE]:
			for k in 8:
				var it := LootGenerator.generate_item(level, r)
				var d := it.to_dict()
				d.erase("item_level")
				var est := Item.from_dict(d).item_level
				n += 1
				if absi(est - level) <= 1:
					close += 1
				elif worst == "":
					worst = "%s (L%d) -> %d" % [it.item_name, level, est]
	_check(close >= n * 0.9, "an item without an item level gets one from its stats: %d of %d within a level of what they were made at%s" % [
		close, n, "" if worst == "" else " (e.g. %s)" % worst])


func _hand_made() -> void:
	print("[item levels] ---- hand-made gear")
	var rows := PackedStringArray()
	var all_ok := true
	for c in ["soldier", "operator", "corpsman"]:
		var list: Array[Item] = PlayerStats.starter_outfit(c)
		list.append(Item.from_dict(PlayerStats.class_table()[c].starter_weapon))
		for it in list:
			all_ok = all_ok and it.item_level >= 1 and it.required_level() == 1
	_check(all_ok, "every class's starter outfit and weapon: an item level, wearable at level 1")
	var quests_ok := true
	for id in QuestData.get_quest_ids():
		var it := QuestData.reward_item(id)
		if it == null or not it.is_gear():
			continue
		var lvl := int(QuestData.get_quest_data(id).get("level", 1))
		rows.append("%s: ilvl %d, req %d" % [it.item_name, it.item_level, it.required_level()])
		quests_ok = quests_ok and it.item_level == lvl and (it.can_equip_at(lvl) or it.rarity == Item.Rarity.RELIC)
	_check(quests_ok and rows.size() >= 4, "quest rewards come at their quest's level, wearable by whoever earns them: %s" % "; ".join(rows))
	var dl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dungeon_loot.json"))
	var tooth := Item.from_dict(dl.bosses.ud_the_maw.unique)
	_check(tooth.item_level >= Underdeep.LEVELS[0] and tooth.required_level() <= Underdeep.LEVELS[1],
		"The Maw's unique trinket: item level %d, requires %d (within the dungeon's %d-%d)" % [tooth.item_level, tooth.required_level(), Underdeep.LEVELS[0], Underdeep.LEVELS[1]])


func _tooltip(world: Node3D) -> void:
	print("[item levels] ---- the tooltip")
	var fake := FakePlayer.new()
	fake.add_to_group(&"player")
	world.add_child(fake)
	await process_frame
	var it := LootGenerator.generate_item(12, Item.Rarity.FIELD_TESTED, "boots")
	fake.stats.level = 9
	var low := _labels(ItemSlot.tooltip_for(it))
	fake.stats.level = 10
	var ok := _labels(ItemSlot.tooltip_for(it))
	_check(low.has("Item Level 12") and low.has("Requires Level 10") and low["Requires Level 10"] == UIKit.HEALTH_ENEMY and ok["Requires Level 10"] == UIKit.TEXT_DIM,
		"the tooltip: \"Item Level 12\", \"Requires Level 10\" -- red at level 9, plain at 10")
	fake.queue_free()
	await process_frame


func _labels(c: Control) -> Dictionary:
	var out := {}
	for l in c.find_children("*", "Label", true, false):
		out[(l as Label).text] = (l as Label).get_theme_color("font_color")
	c.free()
	return out


func _equip(ql: QuestLog) -> void:
	print("[item levels] ---- equipping")
	ql.reset()
	ql.grant(PlayerStats.xp_for_level(9), 0)
	var it := LootGenerator.generate_item(12, Item.Rarity.FIELD_TESTED, "boots")
	ql.bags.add_item(it)
	var i := ql.bags.slots.find(it)
	_notes.clear()
	var refused: bool = not ql.gear.equip_from(ql.bags, i) and ql.bags.slots[i] == it and ql.gear.get_item("boots") != it
	var said := _notes.any(func(t: String) -> bool: return t == "You must be level 10 to equip %s." % it.item_name)
	ql.grant(PlayerStats.xp_for_level(10) - ql.xp, 0)
	var worn: bool = ql.gear.equip_from(ql.bags, i) and ql.gear.get_item("boots") == it
	_check(refused and said and worn, "you can't equip gear above your level (level 9, it needs 10: refused, chat says why); at level 10 you can")


## A save from before (version 7): gear worn above the character's level comes off into the bags.
func _save(ql: QuestLog) -> void:
	print("[item levels] ---- old saves")
	var high := LootGenerator.generate_item(15, Item.Rarity.RECLAIMED, "chestplate").to_dict()
	var plain := {"item_name": "Old Belt", "slot_type": "belt", "rarity": "field_tested", "vitality": 5.0}
	ql.reset()
	_notes.clear()
	var data := {"version": 7, "xp": PlayerStats.xp_for_level(5), "equipped": {"chestplate": high, "belt": plain}, "inventory": []}
	ql.apply_save_dict(data)
	var chest := ql.bags.slots.filter(func(x: Item) -> bool: return x != null and x.item_name == String(high.item_name))
	var belt := ql.gear.get_item("belt")
	_check(ql.gear.get_item("chestplate") == null and chest.size() == 1 and belt != null and belt.item_level == 4 and belt.can_equip_at(5)
		and _notes.any(func(t: String) -> bool: return t.contains(String(high.item_name)) and t.contains("needs level 13")),
		"loading an old save at level 5: the item level 15 chest comes off into the bags (chat says so); an old belt with no item level gets one from its stats (%d) and stays on" % (belt.item_level if belt else 0))


func _drops(world: Node3D) -> void:
	print("[item levels] ---- drops")
	var in_band := true
	for lvl in range(10, 17):
		for x in 12:
			var d := LootGenerator.drop_level(lvl, Vector2i(12, 14), Vector3(x * 3.1, 0, x * 7.3))
			var hi := 14 + LootGenerator.BAND_SLACK + 2
			in_band = in_band and (d == clampi(lvl, 11, hi) or d == clampi(lvl - 1, 11, hi))
	var wastes := Leveling.centre("gate_wastes")
	var band := Leveling.band_at(wastes)
	var low_ok := true
	for k in 20:
		var r := LootGenerator.roll("ud_carapace_guard", 25, band, wastes + Vector3(k, 0, k * 2))
		for it: Item in r.items:
			if it.is_gear():
				low_ok = low_ok and it.item_level <= band.y + LootGenerator.BAND_SLACK + 2
	var marker := Node3D.new()
	marker.add_to_group(&"underdeep")
	world.add_child(marker)
	marker.global_position = Underdeep.ORIGIN
	var ud_band := LootGenerator.drop_band(self, Underdeep.ORIGIN + Vector3(60, -10, 40))
	marker.queue_free()
	_check(in_band and low_ok and ud_band == Vector2i(12, 14) and band == Vector2i(1, 3),
		"drops come at about their area's level: the kill's level or one under, kept to the band (Gate Wastes %s: a stray level-25 kill there drops level-%d-ish gear at most; inside the Underdeep its own %s)" % [
			band, band.y + LootGenerator.BAND_SLACK + 2, ud_band])


func _check(cond: bool, what: String) -> void:
	print("[item levels] %s %s" % ["  ok  " if cond else "  FAIL", what])
	if not cond:
		_ok = false
