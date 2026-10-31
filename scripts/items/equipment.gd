class_name Equipment
extends RefCounted
## Equipped gear (ported from the 2D player_data.gd `equipped` / equip_item() / unequip_item() / get_gear_bonus()):
## one Item or null per slot type in SLOTS. Equipping from the bags swaps the slot's previous item back into the same
## bag slot; unequipping needs a free bag slot. Gear stat bonuses feed PlayerStats.recompute(); the primary weapon's
## weapon_speed / weapon_damage drive auto-attack. QuestLog owns one (QuestLog.instance().gear) and saves it.

signal changed

## Slot type -> label, in the character sheet's order (2D LEFT_SLOTS, RIGHT_SLOTS, BOTTOM_SLOTS).
const LEFT := ["headgear", "neural_link", "shoulders", "back", "chestplate", "gloves"]
const RIGHT := ["belt", "legs", "boots", "implant", "augment"]
const BOTTOM := ["primary_weapon", "offhand", "tool"]
const LABELS := {"headgear": "Headgear", "neural_link": "Neural Link", "shoulders": "Shoulders", "chestplate": "Chest",
	"back": "Back", "gloves": "Gloves", "belt": "Belt", "legs": "Legs", "boots": "Boots", "implant": "Implant", "augment": "Augment",
	"primary_weapon": "Weapon", "offhand": "Offhand", "tool": "Tool"}

var slots := {}


func _init() -> void:
	for s in LEFT + RIGHT + BOTTOM:
		slots[s] = null


static func is_equippable(item: Item) -> bool:
	return item != null and LABELS.has(item.slot_type)


func get_item(slot_type: String) -> Item:
	return slots.get(slot_type)


## Sum of `stat` (power / precision / vitality / synapse) over everything equipped.
func get_bonus(stat: String) -> float:
	var total := 0.0
	for it: Item in slots.values():
		if it != null:
			total += float(it.get(stat))
	return total


## Equips bag item `index`; the slot's previous item takes its place in the bags. False if it isn't gear, or the
## character is below its required level (Item.required_level(): a message in chat).
func equip_from(bags: Inventory, index: int) -> bool:
	var item := bags.get_item(index)
	if not is_equippable(item):
		return false
	if not item.can_equip_at(character_level()):
		QuestLog.instance().notify.emit("You must be level %d to equip %s." % [item.required_level(), item.item_name], "system")
		return false
	var previous: Item = slots[item.slot_type]
	slots[item.slot_type] = item
	bags.slots[index] = previous
	bags.changed.emit()
	changed.emit()
	return true


## Moves the item in `slot_type` into the first free bag slot. False if the bags are full or the slot is empty.
func unequip_to(bags: Inventory, slot_type: String) -> bool:
	var item: Item = slots.get(slot_type)
	if item == null:
		return false
	var free := bags.slots.find(null)
	if free == -1:
		return false
	bags.slots[free] = item
	slots[slot_type] = null
	bags.changed.emit()
	changed.emit()
	return true


## Puts `item` straight into its slot (starter weapon). False if the slot is taken, or it's above the character's level.
func equip_new(item: Item) -> bool:
	if not is_equippable(item) or slots[item.slot_type] != null or not item.can_equip_at(character_level()):
		return false
	slots[item.slot_type] = item
	changed.emit()
	return true


## The level of the character wearing it (QuestLog's XP).
static func character_level() -> int:
	return PlayerStats.level_for_xp(QuestLog.instance().xp)


## Gear the character is too low a level for (a save from before required levels; a debug level-down) comes off into
## the bags. Returns the items moved; anything that doesn't fit (full bags) stays on.
func unequip_over_level(bags: Inventory, level: int) -> Array[Item]:
	var moved: Array[Item] = []
	for s in slots:
		var it: Item = slots[s]
		if it == null or it.can_equip_at(level):
			continue
		if unequip_to(bags, s):
			moved.append(it)
	return moved


func clear() -> void:
	for s in slots:
		slots[s] = null
	changed.emit()


func to_dict() -> Dictionary:
	var out := {}
	for s in slots:
		if slots[s] != null:
			out[s] = (slots[s] as Item).to_dict()
	return out


func from_dict(data: Dictionary) -> void:
	for s in slots:
		slots[s] = Item.from_dict(data[s]) if data.get(s) is Dictionary else null
	changed.emit()
