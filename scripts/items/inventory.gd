class_name Inventory
extends RefCounted
## The player's bags (ported from the 2D player_data.gd inventory): BAG_SIZE slots holding an Item or null; stackable
## items merge into existing stacks first. QuestLog owns one (QuestLog.instance().bags) and saves it with the rest of
## the progress. Gear can't be equipped yet (no equipment slots in 3D); consumables are used with a right-click.

signal changed

const BAG_SIZE := 20

var slots: Array = []


func _init() -> void:
	slots.resize(BAG_SIZE)


## Adds `item`, merging into stacks of the same name where there's room. False (nothing added) when the bags are full.
func add_item(item: Item) -> bool:
	if item == null:
		return false
	if not can_add(item):
		return false
	if item.is_stackable():
		for existing: Item in slots:
			if existing != null and existing.item_name == item.item_name and existing.is_stackable():
				var space := existing.get_max_stack() - existing.stack_count
				var moved := mini(space, item.stack_count)
				existing.stack_count += moved
				item.stack_count -= moved
				if item.stack_count <= 0:
					changed.emit()
					return true
	slots[slots.find(null)] = item
	changed.emit()
	return true


## True if add_item(item) would fit (an empty slot, or room left in matching stacks).
func can_add(item: Item) -> bool:
	if slots.has(null):
		return true
	if not item.is_stackable():
		return false
	var room := 0
	for existing: Item in slots:
		if existing != null and existing.item_name == item.item_name and existing.is_stackable():
			room += existing.get_max_stack() - existing.stack_count
	return room >= item.stack_count


func get_item(index: int) -> Item:
	return slots[index] if index >= 0 and index < slots.size() else null


func remove_at(index: int) -> Item:
	var item := get_item(index)
	if item:
		slots[index] = null
		changed.emit()
	return item


## Total count of items named `item_name` across all stacks.
func count_of(item_name: String) -> int:
	var n := 0
	for it: Item in slots:
		if it != null and it.item_name == item_name:
			n += it.stack_count
	return n


func used_slots() -> int:
	return slots.filter(func(s: Variant) -> bool: return s != null).size()


## Right-click in the bags: uses a consumable on the player (as 2D use_consumable). False if nothing happened.
func use_item(index: int, player: Node) -> bool:
	var item := get_item(index)
	if item == null or not item.is_consumable() or player == null:
		return false
	match item.effect_type:
		"heal":
			if player.health >= player.max_health:
				QuestLog.instance().notify.emit("Already at full health.", "system")
				return false
			player.heal(item.effect_amount)
			QuestLog.instance().notify.emit("Used %s, restored %.0f HP." % [item.item_name, item.effect_amount], "system")
		_:
			return false
	if item.stack_count > 1:
		item.stack_count -= 1
	else:
		slots[index] = null
	changed.emit()
	return true


func clear() -> void:
	slots.fill(null)
	changed.emit()


func to_list() -> Array:
	return slots.map(func(s: Variant) -> Variant: return (s as Item).to_dict() if s != null else null)


func from_list(list: Array) -> void:
	slots.fill(null)
	for i in mini(list.size(), BAG_SIZE):
		if list[i] is Dictionary:
			slots[i] = Item.from_dict(list[i])
	changed.emit()
