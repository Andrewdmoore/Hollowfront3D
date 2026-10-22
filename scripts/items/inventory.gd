class_name Inventory
extends RefCounted
## The player's bags (ported from the 2D player_data.gd inventory): BAG_SIZE slots holding an Item or null; stackable
## items merge into existing stacks first. QuestLog owns one (QuestLog.instance().bags) and saves it with the rest of
## the progress. Consumables are used with a right-click. The bags start at BAG_SIZE slots and grow with bag upgrades
## (Item effect "bag", bought from Trader Sol) up to MAX_SIZE; the size is saved (to_list() is the whole array).

signal changed

const BAG_SIZE := 20
const MAX_SIZE := 32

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
		"regen":
			if player.health >= player.max_health:
				QuestLog.instance().notify.emit("Already at full health.", "system")
				return false
			var ticks := 6
			for i in ticks:
				player.get_tree().create_timer(Item.REGEN_TIME / ticks * (i + 1)).timeout.connect(func() -> void:
					if is_instance_valid(player) and not (player.has_method("is_dead") and player.is_dead()):
						player.heal(item.effect_amount / ticks))
			QuestLog.instance().notify.emit("Ate %s: health returns over %.0f seconds." % [item.item_name, Item.REGEN_TIME], "system")
		"bag":
			var want := mini(int(item.effect_amount), MAX_SIZE)
			if slots.size() >= want:
				QuestLog.instance().notify.emit("Your bags are already that big.", "system")
				return false
			slots.resize(want)
			QuestLog.instance().notify.emit("Your bags now hold %d items." % want, "system")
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


## How many slots the bags have now.
func capacity() -> int:
	return slots.size()


## Back to the starting size, empty (a new character / another save).
func reset_slots() -> void:
	slots.clear()
	slots.resize(BAG_SIZE)


func to_list() -> Array:
	return slots.map(func(s: Variant) -> Variant: return (s as Item).to_dict() if s != null else null)


func from_list(list: Array) -> void:
	slots.clear()
	slots.resize(clampi(list.size(), BAG_SIZE, MAX_SIZE))
	for i in mini(list.size(), slots.size()):
		if list[i] is Dictionary:
			slots[i] = Item.from_dict(list[i])
	changed.emit()
