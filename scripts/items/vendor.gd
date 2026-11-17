class_name Vendor
extends RefCounted
## A vendor's shop (WoW-style), from data/vendors.json by roster section: what it sells, buying, selling and buyback.
##  - stock: the ragged line by level band (weapons and armour at the band's top item level, Standard-Issue and some
##    Field-Tested, generated once from a fixed seed: the same goods every visit) and the goods list (consumables,
##    bag upgrades, crafting / fishing supplies). Each entry: {item (a template, never handed out), category, price}.
##  - buy(): Credits for a copy in the bags (stackables in any count); sell(): a bag item for its sell value x stack,
##    onto the buyback list (the last `buyback`, newest first); buy_back(): it returns for what it sold for.
## Credits and bags are the QuestLog's (saved with the character); the buyback list lasts the session, as in WoW.

const DATA := "res://data/vendors.json"

static var _shops := {}

var id := ""
var markup := 4
var buyback_size := 12
var stock: Array[Dictionary] = []
var buyback: Array[Item] = []
var categories: Array[String] = []


## The shop of roster section `npc_id` (one per vendor for the session); null if it sells nothing.
static func for_npc(npc_id: String) -> Vendor:
	if _shops.has(npc_id):
		return _shops[npc_id]
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if not all is Dictionary or not (all as Dictionary).has(npc_id):
		return null
	var v := Vendor.new()
	v._build(npc_id, all[npc_id])
	_shops[npc_id] = v
	return v


static func is_vendor(npc_id: String) -> bool:
	return for_npc(npc_id) != null


func _build(npc_id: String, data: Dictionary) -> void:
	id = npc_id
	markup = int(data.get("markup", Item.BUY_MARKUP))
	buyback_size = int(data.get("buyback", 12))
	var resume := randi()                      # (a fixed seed for the stock, then the game's own randomness again)
	var rarities: Dictionary = data.get("band_rarities", {"standard_issue": []})
	for band: Array in data.get("bands", []):
		var cat := "Gear %d-%d" % [int(band[0]), int(band[1])]
		categories.append(cat)
		for gid: String in _ragged_line():
			var slot := String(GearCatalog.item(gid).get("slot", ""))
			for rid: String in rarities:
				var only: Array = rarities[rid]
				if not only.is_empty() and not slot in only:
					continue
				seed(hash("%s|%s|%d|%s" % [npc_id, gid, int(band[1]), rid]))
				var it := LootGenerator.generate_item(int(band[1]), Item.rarity_from(rid), slot, "", Item.Rarity.RELIC, gid)
				_add(it, cat, band)
	seed(resume)
	for g: Dictionary in data.get("goods", []):
		var it := Item.create_consumable(String(g.get("id", "")))
		if it == null:                           # (profession reagents: data/professions.json items)
			it = Professions.item(String(g.get("id", "")))
		if it == null:
			push_warning("Vendor %s: no stock item %s" % [npc_id, g.get("id")])
			continue
		var cat := String(g.get("category", "Goods"))
		if not cat in categories:
			categories.append(cat)
		_add(it, cat, [])


func _add(it: Item, cat: String, band: Array) -> void:
	stock.append({"item": it, "category": cat, "price": price_of(it), "band": band})


## The ragged line's catalog ids in a stable order: weapons first, then armour by slot.
static func _ragged_line() -> Array[String]:
	var out: Array[String] = []
	for slot in ["primary_weapon", "chestplate", "legs", "boots", "gloves", "shoulders", "headgear"]:
		var ids := LootGenerator.ragged_ids(slot)
		ids.sort()
		for i in ids:
			out.append(String(i))
	return out


## Buy price of one (stackables: per item).
func price_of(it: Item) -> int:
	return maxi(1, it.get_sell_value() * markup)


## What selling `it` pays (the whole stack).
static func sell_price(it: Item) -> int:
	return it.get_sell_value() * (it.stack_count if it.is_stackable() else 1)


func entries(category := "") -> Array[Dictionary]:
	if category == "":
		return stock
	return stock.filter(func(e: Dictionary) -> bool: return e.category == category)


## Buys `count` of stock entry `index`. "" on success, else why not.
func buy(index: int, count := 1) -> String:
	if index < 0 or index >= stock.size():
		return "Nothing there."
	var e: Dictionary = stock[index]
	var tmpl: Item = e.item
	count = clampi(count, 1, tmpl.get_max_stack())
	var cost := int(e.price) * count
	var ql := QuestLog.instance()
	if ql.credits < cost:
		return "You can't afford that."
	var it := Item.from_dict(tmpl.to_dict())
	it.stack_count = count
	if not ql.bags.can_add(it):
		return "Your bags are full."
	ql.bags.add_item(it)
	ql.grant(0.0, -cost)
	ql.notify.emit("Bought %s%s for %d Credits." % [tmpl.item_name, " x%d" % count if count > 1 else "", cost], "loot")
	return ""


## Sells the item in bag slot `bag_index`; returns the Credits paid (0: nothing sold).
func sell(bag_index: int) -> int:
	var ql := QuestLog.instance()
	var it := ql.bags.get_item(bag_index)
	if it == null:
		return 0
	var pay := sell_price(it)
	ql.bags.remove_at(bag_index)
	buyback.push_front(it)
	if buyback.size() > buyback_size:
		buyback.resize(buyback_size)
	ql.grant(0.0, pay)
	ql.notify.emit("Sold %s%s for %d Credits." % [it.item_name, " x%d" % it.stack_count if it.stack_count > 1 else "", pay], "loot")
	return pay


## Sells every junk item (slot "junk") in the bags; returns the Credits paid.
func sell_junk() -> int:
	var total := 0
	var ql := QuestLog.instance()
	for i in ql.bags.capacity():
		var it := ql.bags.get_item(i)
		if it and it.slot_type == "junk":
			total += sell(i)
	return total


## Buys back buyback entry `index` for what it sold for. "" on success, else why not.
func buy_back(index: int) -> String:
	if index < 0 or index >= buyback.size():
		return "Nothing there."
	var it := buyback[index]
	var cost := sell_price(it)
	var ql := QuestLog.instance()
	if ql.credits < cost:
		return "You can't afford that."
	if not ql.bags.can_add(it):
		return "Your bags are full."
	buyback.remove_at(index)
	ql.bags.add_item(it)
	ql.grant(0.0, -cost)
	ql.notify.emit("Bought back %s for %d Credits." % [it.item_name, cost], "loot")
	return ""
