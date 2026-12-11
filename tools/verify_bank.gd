extends "res://tools/mmo_verify_base.gd"
## The vault (Bank, docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_bank.gd
## Runs in the test sandbox (its own bank.json, never the player's). Covers: Outpost-42's vault kiosk at the reserved
## bank spot and Ashfall's strongbox by Trader Sol; 24 slots to start, rows of 8 bought for Credits (refused when
## short, the price climbing, a cap); depositing from the bags (stacks merge, quest items refused, a full vault
## refuses) and withdrawing (full bags refuse); the strongbox reaches only the first 12 slots; the window (opening it
## opens the bags, a bag click deposits); written to its own file at once with a .bak; shared: a second character on
## the PC sees the same vault, and a reload reads it back.


func _initialize() -> void:
	if not begin("verify_bank", "bank"):
		return
	_run()


func _run() -> void:
	await load_zone()
	await _kiosks()
	_rows()
	_deposit_withdraw()
	await _window()
	_shared()
	finish()


func _junk(n := 1, stack := false) -> Item:
	var it := LootGenerator.generate_item(5, -1, "gloves") if not stack else Item.new()
	if stack:
		it.item_name = "Scrap Coil"
		it.slot_type = "material"
		it.stack_count = n
	return it


func _kiosks() -> void:
	print("[bank] ---- kiosks")
	check(Bank.file().begins_with(TestEnv.dir()), "the sandbox's own vault file (%s)" % Bank.file())
	var ks := get_nodes_in_group(&"interactable").filter(func(n: Node) -> bool: return n is MmoKiosk and n.kind == "bank_small")
	check(ks.size() == 1, "Ashfall's strongbox stands in the station")
	if ks.size() == 1:
		var sol := _scene.get_node("Npcs/NPC_Vendor") as Node3D
		check((ks[0] as Node3D).global_position.distance_to(sol.global_position) < 4.0, "beside Trader Sol")
	var src := FileAccess.get_file_as_string("res://scripts/mmo/mmo_world.gd")
	check(src.contains("Reserved_Bank") and src.contains("\"bank\""), "Outpost-42's vault goes on the city's Reserved_Bank spot")


func _rows() -> void:
	print("[bank] ---- slots")
	check(Bank.capacity() == 24 and Bank.rows_bought() == 0 and Bank.used() == 0, "a new vault: 24 empty slots")
	_ql.credits = 100
	check(Bank.buy_row() != "" and Bank.capacity() == 24 and _ql.credits == 100, "a row refused without the Credits (%d needed)" % Bank.next_row_cost())
	_ql.credits = 100000
	var c0 := _ql.credits
	check(Bank.buy_row() == "" and Bank.capacity() == 32 and _ql.credits == c0 - 150, "a row of 8 for 150 Credits: 32 slots")
	check(Bank.next_row_cost() > 150, "the next costs more (%d)" % Bank.next_row_cost())
	while Bank.next_row_cost() > 0:
		Bank.buy_row()
	check(Bank.capacity() == 24 + 8 * Bank.ROW_COSTS.size() and Bank.buy_row() != "", "it stops at %d slots" % Bank.capacity())


func _deposit_withdraw() -> void:
	print("[bank] ---- deposit and withdraw")
	_ql.bags.clear()
	var g := _junk()
	_ql.bags.add_item(g)
	var bi := _ql.bags.slots.find(g) if "slots" in _ql.bags else 0
	check(Bank.deposit(bi) == "" and Bank.used() == 1 and _ql.bags.slots.find(g) < 0, "gloves from the bags into the vault")
	_ql.bags.add_item(_junk(12, true))
	Bank.deposit(_ql.bags.slots.find_custom(func(i: Item) -> bool: return i != null and i.item_name == "Scrap Coil"))
	_ql.bags.add_item(_junk(5, true))
	Bank.deposit(_ql.bags.slots.find_custom(func(i: Item) -> bool: return i != null and i.item_name == "Scrap Coil"))
	var coils := Bank.slots().filter(func(i: Variant) -> bool: return i != null and (i as Item).item_name == "Scrap Coil")
	check(coils.size() == 1 and (coils[0] as Item).stack_count == 17, "stacks merge (12 + 5 Scrap Coil in one slot)")
	var q := Item.new()
	q.item_name = "Writhing Bait"
	q.slot_type = "quest"
	_ql.bags.add_item(q)
	check(Bank.deposit(_ql.bags.slots.find(q)).contains("Quest"), "quest items stay with you")
	_ql.bags.remove_at(_ql.bags.slots.find(q))
	var wi := Bank.slots().find(g)
	check(Bank.withdraw(wi) == "" and _ql.bags.slots.find(g) >= 0 and Bank.used() == 1, "withdrawing puts them back in the bags")
	# the strongbox: only the first 12
	for i in Bank.capacity():
		if Bank.slots()[i] == null and i < Bank.ASHFALL_SLOTS:
			Bank.slots()[i] = _junk()
	var gi := _ql.bags.slots.find(g)
	check(Bank.deposit(gi, Bank.ASHFALL_SLOTS).contains("full") and Bank.capacity() > Bank.used(),
		"the strongbox reaches only the first %d slots (full there, room in the rest)" % Bank.ASHFALL_SLOTS)
	check(Bank.deposit(gi) == "", "the city vault reaches them all")


func _window() -> void:
	print("[bank] ---- the window")
	var w := get_first_node_in_group(&"bank_window") as BankWindow
	var k := get_nodes_in_group(&"interactable").filter(func(n: Node) -> bool: return n is MmoKiosk and n.kind == "bank_small")
	teleport((k[0] as Node3D).global_position + Vector3(0, 0, 1.2))
	await frames(3)
	(k[0] as MmoKiosk).interact()
	await frames(3)
	check(w.is_open() and w.usable() == Bank.ASHFALL_SLOTS, "the strongbox opens the vault window, 12 slots usable")
	var bags := get_first_node_in_group(&"bags_panel")
	check(bags == null or bags.visible, "and the bags beside it")
	check(_ql.flags.get("bank_opened", false) == true, "(the vault achievement's flag)")
	await shot("bank_strongbox")
	w.close()
	w.open(null, -1)
	await frames(3)
	check(w.find_child("Vault_%d" % (Bank.capacity() - 1), true, false) != null, "the city vault shows all %d" % Bank.capacity())
	var it := _junk()
	_ql.bags.add_item(it)
	var used0 := Bank.used()
	w.deposit(_ql.bags.slots.find(it))
	check(Bank.used() == used0 + 1, "a bag click with the window open deposits")
	await shot("bank_vault")
	w.close()


func _shared() -> void:
	print("[bank] ---- shared across characters")
	check(FileAccess.file_exists(Bank.file()) and FileAccess.file_exists(Bank.file() + ".bak"), "written to its own file at once, keeping a .bak")
	var n := Bank.used()
	var cap := Bank.capacity()
	var keep := String(CharacterStore.active.get("id", ""))
	var rec := CharacterStore.create("Vaultsister", "operator", CharacterAppearance.default_for("masculine"))
	check(not rec.has("error"), "a second character on this PC")
	CharacterStore.play(String(rec.id))
	_ql.use_save(CharacterStore.save_path(String(rec.id)))
	Bank.reload()
	check(Bank.used() == n and Bank.capacity() == cap, "sees the same vault: %d items, %d slots" % [Bank.used(), Bank.capacity()])
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Bank.file()))
	check(int(raw.get("version", 0)) == 1 and (raw.slots as Array).size() == cap, "the file: version 1, every slot")
	if keep != "":
		CharacterStore.play(String(keep))
	_ql.use_save(QuestLog.save_path)
