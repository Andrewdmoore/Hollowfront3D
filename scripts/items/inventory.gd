class_name Inventory
extends RefCounted
## The player's bags (ported from the 2D player_data.gd inventory): BAG_SIZE slots holding an Item or null; stackable
## items merge into existing stacks first. QuestLog owns one (QuestLog.instance().bags) and saves it with the rest of
## the progress. Consumables are used with a right-click. The backpack has BAG_SIZE slots; the three bag slots (WoW's,
## bottom right of the HUD) take bags (Item effect "bag", bought from Trader Sol: effect_amount = the slots it adds).
## `slots` is one flat array: the backpack's, then each equipped bag's in bag-slot order (bag_range()). Equipping a bag
## (right-click it, or drop it on a bag slot) adds its slots; a bag only comes off empty. Saved: to_list() (every slot)
## and bags_to_list(); saves from before the bag slots (a bigger backpack) get the bag that makes up the difference.

signal changed

const BAG_SIZE := 20
const BAG_SLOTS := 3
const MAX_SIZE := BAG_SIZE + BAG_SLOTS * 12

var slots: Array = []
## The equipped bags (Item or null), bag slots 1..3.
var bags_equipped: Array = [null, null, null]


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


## Takes up to `count` items named `item_name` out of the bags (stack by stack); returns how many went.
func remove_named(item_name: String, count: int) -> int:
	var left := count
	for i in slots.size():
		var it: Item = slots[i]
		if left <= 0:
			break
		if it == null or it.item_name != item_name:
			continue
		var take := mini(left, it.stack_count)
		it.stack_count -= take
		left -= take
		if it.stack_count <= 0:
			slots[i] = null
	if left < count:
		changed.emit()
	return count - left


func used_slots() -> int:
	return slots.filter(func(s: Variant) -> bool: return s != null).size()


## Right-click in the bags: uses a consumable on the player (as 2D use_consumable); profession products go through
## Professions.use(). False if nothing happened.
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
			if player.health >= player.max_health and CityFood.buff_for(item.item_name).is_empty():
				QuestLog.instance().notify.emit("Already at full health.", "system")
				return false
			var ticks := 6
			for i in ticks:
				player.get_tree().create_timer(Item.REGEN_TIME / ticks * (i + 1)).timeout.connect(func() -> void:
					if is_instance_valid(player) and not (player.has_method("is_dead") and player.is_dead()):
						player.heal(item.effect_amount / ticks))
			QuestLog.instance().notify.emit("Ate %s: health returns over %.0f seconds." % [item.item_name, Item.REGEN_TIME], "system")
			if CityFood.apply(item.item_name, player):
				QuestLog.instance().notify.emit("You feel %s." % String(CityFood.buff_for(item.item_name)[0]).trim_prefix("Well Fed: ").to_lower() if not String(CityFood.buff_for(item.item_name)[0]).begins_with("Well Fed") else "You feel Well Fed.", "system")
		"toy":
			if not CityFood.use_toy(item.item_name, player):
				return false
		"bag":
			return equip_bag(index)
		"recall":
			return RecallBeacon.activate(player)        # (never used up: the beacon stays in the bags)
		_:                                        # (profession products: energy, buffs, food, gadgets, recipes)
			if not Professions.use(item, player):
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
	bags_equipped = [null, null, null]


## How many slots a bag item adds.
static func bag_size(item: Item) -> int:
	return int(item.effect_amount) if item and item.effect_type == "bag" else 0


## [first index, count] of bag slot k's slots in `slots` (k 0..2; count 0 when the slot is empty).
func bag_range(k: int) -> Vector2i:
	var start := BAG_SIZE
	for i in k:
		start += bag_size(bags_equipped[i])
	return Vector2i(start, bag_size(bags_equipped[k]))


## Which bag (-1 = the backpack, 0..2 = a bag slot) slot `index` belongs to.
func bag_of(index: int) -> int:
	for k in BAG_SLOTS:
		var r := bag_range(k)
		if index >= r.x and index < r.x + r.y:
			return k
	return -1


## Puts the bag item at bag index `index` in bag slot `k` (-1: the first free one); its slots open at once.
func equip_bag(index: int, k := -1) -> bool:
	var item := get_item(index)
	if bag_size(item) <= 0:
		return false
	if k < 0:
		k = bags_equipped.find(null)
	if k < 0 or k >= BAG_SLOTS or bags_equipped[k] != null:
		QuestLog.instance().notify.emit("No free bag slot." if k < 0 else "That bag slot is taken.", "system")
		return false
	var bag := item
	if item.stack_count > 1:
		item.stack_count -= 1
		bag = Item.from_dict(item.to_dict())
		bag.stack_count = 1
	else:
		slots[index] = null
	var start := bag_range(k).x
	bags_equipped[k] = bag
	for i in bag_size(bag):
		slots.insert(start, null)
	QuestLog.instance().notify.emit("%s equipped: your bags hold %d items." % [bag.item_name, slots.size()], "system")
	changed.emit()
	return true


## Takes the bag out of bag slot k into the bags (it must be empty, and there must be a free slot for it elsewhere).
func unequip_bag(k: int) -> bool:
	var bag: Item = bags_equipped[k]
	if bag == null:
		return false
	var r := bag_range(k)
	for i in range(r.x, r.x + r.y):
		if slots[i] != null:
			QuestLog.instance().notify.emit("Empty the %s first." % bag.item_name, "system")
			return false
	var free := -1
	for i in slots.size():
		if slots[i] == null and (i < r.x or i >= r.x + r.y):
			free = i
			break
	if free < 0:
		QuestLog.instance().notify.emit("Your bags are full.", "system")
		return false
	for i in r.y:
		slots.remove_at(r.x)
	if free > r.x:
		free -= r.y
	slots[free] = bag
	bags_equipped[k] = null
	changed.emit()
	return true


func bags_to_list() -> Array:
	return bags_equipped.map(func(b: Variant) -> Variant: return (b as Item).to_dict() if b != null else null)


## Restores the bag slots (after from_list()). A save from before them -- a backpack grown past BAG_SIZE, no bags --
## gets the bags that make up the difference (Item.CONSUMABLES' bags: 12 / 8 / 4 slots).
func bags_from_list(list: Array) -> void:
	bags_equipped = [null, null, null]
	for k in mini(list.size(), BAG_SLOTS):
		if list[k] is Dictionary:
			bags_equipped[k] = Item.from_dict(list[k])
	if list.is_empty():
		var extra := slots.size() - BAG_SIZE
		var k := 0
		for id in ["frame_pack", "haulers_pack", "patched_satchel"]:
			var n := bag_size(Item.create_consumable(id))
			while extra >= n and n > 0 and k < BAG_SLOTS:
				bags_equipped[k] = Item.create_consumable(id)
				extra -= n
				k += 1
	var want := BAG_SIZE
	for b in bags_equipped:
		want += bag_size(b)
	slots.resize(want)
	changed.emit()


func to_list() -> Array:
	return slots.map(func(s: Variant) -> Variant: return (s as Item).to_dict() if s != null else null)


func from_list(list: Array) -> void:
	slots.clear()
	slots.resize(clampi(list.size(), BAG_SIZE, MAX_SIZE))
	for i in mini(list.size(), slots.size()):
		if list[i] is Dictionary:
			slots[i] = Item.from_dict(list[i])
	changed.emit()
