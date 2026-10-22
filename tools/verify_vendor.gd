extends SceneTree
## Trader Sol's shop (scripts/items/vendor.gd, scripts/ui/shop_window.gd, data/vendors.json) in outpost_test.tscn:
##  - talking to her opens the shop (straight away, or through the dialogue's Trade button when she has quest business),
##    the bags open beside it; walking away closes it
##  - the stock: the ragged line's weapons and armour in three level bands (1-4, 4-7, 7-10: item level 4 / 7 / 10,
##    Standard-Issue and Field-Tested), consumables (medkit, stims, rations), bag upgrades and crafting / fishing
##    supplies; the same goods every visit
##  - prices scale with level and rarity (the same piece costs more in a higher band, Field-Tested more than
##    Standard-Issue), buying costs the price and puts it in the bags (shift-click: five of a stackable), can't buy
##    without the Credits
##  - a bag upgrade makes the bags bigger (and the bags panel shows it, and the save keeps it)
##  - selling pays the sell value (the tab's Sell, a right-click in the bags, Sell Junk), and the buyback tab keeps the
##    last 12 sold (newest first) for what they sold for
## Run: godot --headless --path . -s res://tools/verify_vendor.gd

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true


func _initialize() -> void:
	if not TestEnv.start(self, "verify_vendor"):
		return
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 15:
		await physics_frame
	var spawner: NpcSpawner = scene.get_node("Npcs")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var box = scene.get_node("DialogueBox")
	var shop: ShopWindow = scene.get_node("ShopWindow")
	var bags: BagsPanel = scene.get_node("Bags")
	var ql := QuestLog.instance()
	var sol := spawner.spawned.get("NPC_Vendor") as Npc3D
	player.global_position = sol.global_position + (-sol.global_basis.z) * 1.8 + Vector3.UP * 0.1
	await _frames(5)

	# ---- opening
	sol.interact()
	await _frames(4)
	var via := "straight away"
	if not shop.is_open() and box.is_open():
		while box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
			box._advance()
		var trade: Button = box.get_node("Root/Panel/Info/Buttons/TradeButton")
		via = "the Trade button (visible=%s)" % trade.visible
		if trade.visible:
			trade.pressed.emit()
			await _frames(3)
	_check(shop.is_open() and bags.is_open() and not box.is_open() and Interaction.instance().current == sol,
		"talking to Sol opens her shop (%s), the bags beside it" % via)
	var v := shop.vendor
	if v == null:
		quit(1)
		return

	# ---- the stock
	var bands := {}
	var cats := {}
	for e in v.stock:
		cats[e.category] = int(cats.get(e.category, 0)) + 1
		if not (e.band as Array).is_empty():
			var it: Item = e.item
			var key := "%d-%d" % [e.band[0], e.band[1]]
			if not bands.has(key):
				bands[key] = {"weapons": 0, "armor": 0, "levels": {}, "tiers": {}}
			bands[key][("weapons" if it.slot_type == "primary_weapon" else "armor")] += 1
			bands[key].levels[it.item_level] = true
			bands[key].tiers[it.get_rarity_name()] = true
	var band_ok := bands.size() == 3
	for k in ["1-4", "4-7", "7-10"]:
		band_ok = band_ok and bands.has(k) and bands[k].weapons >= 3 and bands[k].armor >= 6 and bands[k].levels.size() == 1 \
			and bands[k].levels.has(int(k.split("-")[1])) and bands[k].tiers.size() == 2
	_check(band_ok, "gear by level band: %s" % [bands])
	var names := v.stock.map(func(e: Dictionary) -> String: return (e.item as Item).item_name)
	var goods_ok := names.has("Field Medkit") and names.has("Health Stim") and names.has("Adrenal Stim") and names.has("Ration Pack") \
		and names.has("Patched Satchel") and names.has("Hauler's Pack") and names.has("Scrap Wire") and names.has("Glow Lure") and names.has("Bait Grubs")
	_check(goods_ok and cats.has("Consumables") and cats.has("Bags") and cats.has("Supplies"), "goods: %s" % [cats])
	var again := Vendor.new()
	again._build("NPC_Vendor", (JSON.parse_string(FileAccess.get_file_as_string(Vendor.DATA)) as Dictionary).NPC_Vendor)
	var same := again.stock.size() == v.stock.size()
	for i in mini(again.stock.size(), v.stock.size()):
		same = same and (again.stock[i].item as Item).to_dict() == (v.stock[i].item as Item).to_dict()
	_check(same, "the same goods every visit (%d entries)" % v.stock.size())

	# ---- prices
	var by := {}
	for e in v.stock:
		var it: Item = e.item
		if it.gear_id != "":
			by["%s|%d|%s" % [it.gear_id, it.item_level, it.get_rarity_id()]] = int(e.price)
	var lvl_ok := int(by.get("taped_sidearm|10|standard_issue", 0)) > int(by.get("taped_sidearm|7|standard_issue", 0)) \
		and int(by.get("taped_sidearm|7|standard_issue", 0)) > int(by.get("taped_sidearm|4|standard_issue", 0))
	var tier_ok := int(by.get("taped_sidearm|4|field_tested", 0)) > int(by.get("taped_sidearm|4|standard_issue", 0))
	_check(lvl_ok and tier_ok, "prices scale: Taped Sidearm level 4 / 7 / 10 = %d / %d / %d, Field-Tested level 4 = %d" % [
		by.get("taped_sidearm|4|standard_issue", 0), by.get("taped_sidearm|7|standard_issue", 0), by.get("taped_sidearm|10|standard_issue", 0),
		by.get("taped_sidearm|4|field_tested", 0)])

	# ---- buying
	ql.credits = 0
	ql.grant(0.0, 0)
	var medkit := _index(v, "Field Medkit")
	var err := v.buy(medkit)
	_check(err != "" and ql.bags.count_of("Field Medkit") == 0, "no Credits, no medkit (\"%s\")" % err)
	ql.grant(0.0, 5000)
	var c0 := ql.credits
	err = v.buy(medkit)
	var price := int(v.stock[medkit].price)
	_check(err == "" and ql.credits == c0 - price and ql.bags.count_of("Field Medkit") == 1, "bought a Field Medkit for %d" % price)
	var stim := _index(v, "Health Stim")
	c0 = ql.credits
	v.buy(stim, 5)
	_check(ql.bags.count_of("Health Stim") == 5 and ql.credits == c0 - 5 * int(v.stock[stim].price), "five Health Stims at once")
	var gear_i := -1
	for i in v.stock.size():
		if (v.stock[i].item as Item).gear_id == "rebar_cosh" and (v.stock[i].item as Item).item_level == 7:
			gear_i = i
			break
	v.buy(gear_i)
	var cosh: Item = null
	for it in ql.bags.slots:
		if it and it.gear_id == "rebar_cosh":
			cosh = it
	_check(cosh != null and cosh != v.stock[gear_i].item and cosh.item_level == 7 and cosh.weapon_damage > 0.0,
		"bought a level 7 %s (its own copy, weapon stats %.0f dmg)" % [cosh.item_name if cosh else "?", cosh.weapon_damage if cosh else 0.0])

	# ---- a bag: it goes into the first free bag slot (bottom right) and adds its slots
	v.buy(_index(v, "Patched Satchel"))
	var sat := -1
	for i in ql.bags.capacity():
		if ql.bags.get_item(i) and ql.bags.get_item(i).item_name == "Patched Satchel":
			sat = i
	ql.bags.use_item(sat, player)
	await _frames(3)
	bags._refresh()
	var grid: GridContainer = bags.panel.find_child("Grid", true, false)
	var bag1: GridContainer = bags.panel.find_child("Bag1", true, false)
	var saved := ql.to_save_dict()
	var other := Inventory.new()
	other.from_list(saved.inventory)
	other.bags_from_list(saved.bags_equipped)
	var legacy := Inventory.new()                  # a save from before the bag slots: a 28-slot backpack
	var old_list: Array = []
	old_list.resize(28)
	legacy.from_list(old_list)
	legacy.bags_from_list([])
	_check(ql.bags.capacity() == 24 and ql.bags.bags_equipped[0] != null and ql.bags.bags_equipped[0].item_name == "Patched Satchel"
			and ql.bags.count_of("Patched Satchel") == 0 and grid.get_child_count() == 20 and bag1 != null and bag1.get_child_count() == 4
			and other.capacity() == 24 and other.bags_equipped[0] != null and legacy.capacity() == 28 and legacy.bags_equipped[0].item_name == "Hauler's Pack",
		"the Patched Satchel goes into bag slot 1: bags of %d (backpack %d + bag %d), the save keeps %d, an old 28-slot save gets a %s" % [
			ql.bags.capacity(), grid.get_child_count(), bag1.get_child_count() if bag1 else 0, other.capacity(),
			legacy.bags_equipped[0].item_name if legacy.bags_equipped[0] else "-"])
	ql.bags.unequip_bag(0)
	_check(ql.bags.capacity() == 20 and ql.bags.count_of("Patched Satchel") == 1 and ql.bags.bags_equipped[0] == null,
		"an empty bag comes off back into the bags (%d slots)" % ql.bags.capacity())
	ql.bags.equip_bag(ql.bags.slots.find(ql.bags.slots.filter(func(s: Variant) -> bool: return s != null and s.item_name == "Patched Satchel")[0]))
	await _frames(2)

	# ---- selling
	shop.show_tab("sell")
	await _frames(2)
	var sell_rows := shop.rows().size()
	var cosh_at := ql.bags.slots.find(cosh)
	c0 = ql.credits
	var pay := Vendor.sell_price(cosh)
	ItemSlot.activate(cosh_at, player)                  # a right-click in the bags while the shop is open
	_check(sell_rows == ql.bags.used_slots() + 1 and ql.credits == c0 + pay and not ql.bags.slots.has(cosh) and v.buyback[0] == cosh,
		"right-click in the bags sells the cosh for %d (sell tab listed %d items)" % [pay, sell_rows])
	var junk := Item.new()
	junk.item_name = "Bent Servo"
	junk.slot_type = "junk"
	junk.sell_value = 7
	junk.stack_count = 3
	ql.bags.add_item(junk)
	c0 = ql.credits
	(shop.panel.find_child("SellJunk", true, false) as Button).pressed.emit()
	_check(ql.credits == c0 + 21 and ql.bags.count_of("Bent Servo") == 0, "Sell Junk: 3 Bent Servos for 21")

	# ---- buyback
	for i in 13:
		v.buy(_index(v, "Scrap Wire"))
		var at := -1
		for k in ql.bags.capacity():
			if ql.bags.get_item(k) and ql.bags.get_item(k).item_name == "Scrap Wire":
				at = k
		v.sell(at)
	_check(v.buyback.size() == 12 and v.buyback[0].item_name == "Scrap Wire", "buyback keeps the last 12 (%d)" % v.buyback.size())
	var med_at := -1
	for k in ql.bags.capacity():
		if ql.bags.get_item(k) and ql.bags.get_item(k).item_name == "Field Medkit":
			med_at = k
	var med := ql.bags.get_item(med_at)
	var med_pay := v.sell(med_at)
	shop.show_tab("buyback")
	await _frames(2)
	c0 = ql.credits
	err = v.buy_back(0)
	_check(err == "" and ql.credits == c0 - med_pay and ql.bags.count_of("Field Medkit") == 1 and shop.rows().size() >= 1 and med != null,
		"bought the medkit back for what it sold for (%d)" % med_pay)

	# ---- tabs / filters, walking away
	shop.show_tab("buy")
	shop.set_filter("Gear 7-10")
	await _frames(2)
	var rows := shop.rows()
	var only := rows.all(func(r: Dictionary) -> bool: return (r.item as Item).item_level == 10)
	shop.set_filter("")
	await _frames(2)
	_check(not rows.is_empty() and only and shop.rows().size() == v.stock.size(), "the Buy tab's filters (Gear 7-10: %d rows; All: %d)" % [rows.size(), shop.rows().size()])
	player.global_position = sol.global_position + (-sol.global_basis.z) * 8.0 + Vector3.UP * 0.1
	await _frames(10)
	_check(not shop.is_open() and Interaction.instance().current == null, "walking away closes the shop")

	print("[vendor] all ok: ", _ok)
	QuestLog.instance().reset()
	quit(0 if _ok else 1)


func _index(v: Vendor, item_name: String) -> int:
	for i in v.stock.size():
		if (v.stock[i].item as Item).item_name == item_name:
			return i
	return -1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(cond: bool, what: String) -> void:
	print("[vendor]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
