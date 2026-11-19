extends SceneTree
## Professions (scripts/professions/, data/professions.json) on the outpost scene, headless:
##   data       every profession, node type, recipe and item consistent; every item's icon and every prop's model
##   world      the resource nodes from the zone .blend (ProfNode_*): every type placed, in its band's country; the three
##              new trainers spawned and the Professions button in their dialogue (Tamsin's too)
##   learning   the trainer window: majors (two at most; a third refused), Cooking as a secondary on top, ranks
##              (Journeyman needs skill 50 and level 8, Credits paid), unlearning
##   gathering  a node is hidden until you know its profession, then lit; a gather cast puts its yield in the bags and
##              raises the skill (an orange node); below its skill it refuses; worked, it's gone until its respawn;
##              a looted drone's wreck can be salvaged once
##   skill-ups  the colours (orange / yellow / green / grey), grey gives nothing, the rank's cap stops it
##   crafting   the crafting window (K): a queued craft of two (two casts), materials taken, products made, a skill-up;
##              missing materials refused; a field-made gear piece of an existing family
##   recipes    bought from a trainer (Credits), learned from a recipe item (used from the bags), quest rewards and drops
##              in the data
##   products   a tonic heals, a draught restores the resource, food is refused in combat and gives Well Fed, a stim's
##              buff, the scanner marks nodes, the turret deploys and shoots, a plating kit upgrades the chest piece once
##   economy    Sol stocks Station Spice and buys materials; the Proficiencies tab shows the skills; a save keeps them
## Run: godot --headless --path . -s res://tools/verify_professions.gd

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []


func _initialize() -> void:
	if not TestEnv.start(self, "verify_professions"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	await _frames(30)
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	_scene.get_node("Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	await _data()
	await _world()
	await _learning()
	await _gathering()
	await _skill_ups()
	await _crafting()
	await _recipes()
	await _products()
	await _economy()
	print("[prof] %s" % ("ALL PASS" if _ok else "SOME CHECKS FAILED"))
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ data
func _data() -> void:
	print("[prof] ---- the data")
	var d := Professions.data()
	_check(Professions.ids().size() == 5 and Professions.max_major() == 2
		and Professions.ids().filter(func(p: String) -> bool: return Professions.is_major(p)).size() == 4 and not Professions.is_major("cooking"),
		"five professions: Salvaging, Botany, Chemistry, Field Engineering (majors, two at most) and Cooking (secondary)")
	var zone_ranks := Professions.ranks().filter(func(r: Dictionary) -> bool: return not bool(r.get("master_only", false)))
	_check(int(zone_ranks[-1].cap) == 150 and int(Professions.ranks()[-1].cap) == 225 and bool(Professions.ranks()[-1].get("master_only", false)),
		"skill 1-150 in this zone, Expert (225) from Outpost-42's masters (%s)" % [Professions.ranks().map(func(r: Dictionary) -> String: return "%s %d" % [r.name, r.cap])])
	var bad := []
	for rid: String in d.recipes:
		var r: Dictionary = d.recipes[rid]
		if not Professions.ids().has(String(r.profession)) or int(r.skill) < 1 or int(r.skill) > 150:
			bad.append(rid)
		for k: String in r.get("materials", {}):
			if Professions.item_spec(k).is_empty() and Angling.catches().filter(func(c: Dictionary) -> bool: return String(c.name) == k).is_empty():
				bad.append("%s:%s" % [rid, k])
		for k: String in r.get("makes", {}):
			if Professions.item_spec(k).is_empty():
				bad.append("%s->%s" % [rid, k])
		if r.has("gear") and not GearCatalog.data().families.has(String(r.gear.family)):
			bad.append("%s gear" % rid)
	for id: String in d.items:
		var s: Dictionary = d.items[id]
		if String(s.get("effect_type", "")) == "recipe" and Professions.recipe(String(s.teaches)).is_empty():
			bad.append("teaches " + id)
	_check(bad.is_empty(), "every recipe's profession, skill, materials and products exist; every recipe item teaches a recipe (%d recipes) %s" % [d.recipes.size(), bad])
	var no_icon: Array = d.items.keys().filter(func(id: String) -> bool: return UIIcons.ui(Professions.item(id).item_name) == null)
	_check(no_icon.is_empty(), "every material and product has its icon (%d) %s" % [d.items.size(), no_icon])
	var models := ["scrap_heap", "ferrite_vein", "hauler_wreck", "sporeleaf_patch", "dune_thistle", "ashblossom", "glowcap", "deployable_turret"]
	var no_model: Array = models.filter(func(m: String) -> bool: return Professions.prop(m) == null)
	_check(no_model.is_empty(), "every node's model (and the turret's) %s" % [no_model])


# ------------------------------------------------------------------ world
func _world() -> void:
	print("[prof] ---- the world")
	var by_type := {}
	var outside := []
	for n: ResourceNode in _nodes():
		by_type[n.node_type] = int(by_type.get(n.node_type, 0)) + 1
		var band: Array = Professions.node_info(n.node_type).get("band", [1, 13])
		var here := Leveling.band_at(n.global_position)            # (the area's band there, else the hub's wild band)
		if here.y < int(band[0]) - 2 or here.x > int(band[1]) + 2:
			outside.append("%s@%d-%d" % [n.name, here.x, here.y])
	var types: Array = Professions.data().nodes.keys().filter(func(t: String) -> bool: return not Professions.node_info(t).get("corpse", false))
	_check(types.all(func(t: String) -> bool: return int(by_type.get(t, 0)) >= 5), "every node type placed across the Reaches (from the zone .blend): %s" % [by_type])
	_check(outside.is_empty(), "each in its level band's country %s" % [outside])
	var on_ground: bool = _nodes().all(func(n: ResourceNode) -> bool: return absf(n.global_position.y) < 80.0)
	_check(on_ground, "every node dropped onto the ground")
	var box := _scene.get_node("DialogueBox")
	for id in ["NPC_ScrapBoss", "NPC_Botanist", "NPC_Engineer", "NPC_Tamsin"]:
		var npc := _npc(id)
		if npc == null:
			_check(false, "%s spawned" % id)
			continue
		_player.global_position = npc.global_position + Vector3(0, 0.3, 1.5)
		await _frames(10)
		npc.interact()
		await _frames(2)
		while not box.get("_continue_button").visible == false or int(box.get("_line_index")) < (box.get("_lines") as Array).size() - 1:
			if int(box.get("_line_index")) >= (box.get("_lines") as Array).size() - 1:
				break
			box.call("_advance")
		await _frames(1)
		var btn: Button = box.get("_prof_button")
		_check(btn.visible, "%s (%s): the Professions button (teaches %s)" % [String(npc.display_name), id, Professions.taught_by(id)])
		box.call("_close")
		await _frames(2)


# ------------------------------------------------------------------ learning
func _learning() -> void:
	print("[prof] ---- learning")
	var w: ProfessionTrainerWindow = get_first_node_in_group(&"profession_trainer")
	_ql.credits = 500
	w.open(_npc("NPC_Botanist"))
	_check(w.is_open() and w.rows().filter(func(r: Dictionary) -> bool: return r.kind == "rank").size() == 2,
		"Sage Okafor's window: Botany and Chemistry, each with its rank row")
	_check(w.learn("botany") == "" and Professions.knows("botany") and Professions.skill("botany") == 1 and Professions.cap("botany") == 75 and _ql.credits == 490,
		"learn Botany: Apprentice (to 75), skill 1, 10 Credits")
	w.close()
	w.open(_npc("NPC_ScrapBoss"))
	_check(w.learn("salvaging") == "" and Professions.knows("salvaging"), "learn Salvaging: two majors")
	w.close()
	w.open(_npc("NPC_Botanist"))
	var third := w.learn("chemistry")
	_check(third.contains("2 major") and not Professions.knows("chemistry"), "a third major is refused: \"%s\"" % third)
	w.close()
	w.open(_npc("NPC_Tamsin"))
	_check(w.learn("cooking") == "" and Professions.knows("cooking"), "Cooking (secondary) on top of two majors, from Tamsin")
	var jm := Professions.learn_problem("cooking", 10, 999)
	_check(jm.contains("Cooking 50"), "Journeyman needs skill 50: \"%s\"" % jm)
	Professions.set_skill("cooking", 50)
	_check(Professions.learn_problem("cooking", 5, 999).contains("level 8") and w.learn("cooking") != "" or Professions.cap("cooking") == 150,
		"and level 8")
	_player.stats.level = 10
	var paid := _ql.credits
	_check(w.learn("cooking") == "" and Professions.cap("cooking") == 150 and _ql.credits == paid - 60, "Journeyman Cooking: up to 150, 60 Credits")
	w.close()
	w.open(_npc("NPC_ScrapBoss"))
	w.unlearn("salvaging")
	_check(not Professions.knows("salvaging") and Professions.majors_known().size() == 1, "Unlearn: Salvaging forgotten, one major")
	w.learn("salvaging")
	w.close()


# ------------------------------------------------------------------ gathering
func _gathering() -> void:
	print("[prof] ---- gathering")
	Professions.unlearn("botany")
	var leaf := _nearest("sporeleaf_patch")
	_player.global_position = leaf.global_position + Vector3(1.0, 0.4, 0.0)
	await _frames(10)
	_check(not leaf.highlighted() and not leaf.can_interact() and leaf.refusal().contains("Botany"), "unknown to a non-botanist (no light, no name): \"%s\"" % leaf.refusal())
	Professions.learn("botany")
	await _frames(3)
	_check(leaf.highlighted() and leaf.can_interact() and leaf.color_name() == "orange", "a botanist sees it lit, orange to skill 1")
	var before := _ql.bags.count_of("Sporeleaf Frond")
	_player.gather(leaf)
	await _frames(3)
	_check(_player.is_gathering(), "right-click: the gather cast (\"%s\", %.1f s)" % [leaf.verb(), leaf.cast_seconds()])
	await _frames(int(leaf.cast_seconds() * 60.0) + 30)
	_check(_ql.bags.count_of("Sporeleaf Frond") > before and Professions.skill("botany") == 2 and leaf.taken,
		"gathered: %d Sporeleaf Frond, Botany 1 -> %d, the patch gone" % [_ql.bags.count_of("Sporeleaf Frond") - before, Professions.skill("botany")])
	leaf.set("_respawn_left", 0.05)
	await _frames(10)
	_check(not leaf.taken and leaf.can_interact(), "it grows back after its respawn (%.0f s)" % leaf.respawn_time)
	var vein := _nearest("ferrite_vein")
	_check(not vein.can_interact() and vein.refusal() == "Requires Salvaging 50.", "a Ferrite Vein at Salvaging 1: \"%s\"" % vein.refusal())
	# a looted drone's wreck
	var corpse := LootCorpse.new()
	corpse.salvage_skill = Professions.drone_skill(2)
	corpse.setup(Node3D.new(), {}, "Gun Drone", 0.6, 1.0)
	_scene.add_child(corpse)
	corpse.global_position = _player.global_position + Vector3(1.5, 0, 0)
	await _frames(5)
	var wreck: ResourceNode = corpse.salvage_node
	_check(wreck != null and wreck.single_use and wreck.skill_needed() == 10 and not wreck.can_interact(),
		"a looted drone (level 2) leaves wreckage needing Salvaging %d" % (wreck.skill_needed() if wreck else -1))
	Professions.set_skill("salvaging", 10)
	var servos := _ql.bags.count_of("Servo Motor") + _ql.bags.count_of("Scrap Metal") + _ql.bags.count_of("Circuit Board")
	_check(wreck.complete() and _ql.bags.count_of("Servo Motor") + _ql.bags.count_of("Scrap Metal") + _ql.bags.count_of("Circuit Board") > servos
		and not wreck.can_interact(), "salvaged once: drone parts in the bags, then nothing more")


# ------------------------------------------------------------------ skill-ups
func _skill_ups() -> void:
	print("[prof] ---- skill-ups")
	_check([Professions.color(10, 1), Professions.color(20, 1), Professions.color(35, 1), Professions.color(60, 1)] == ["orange", "yellow", "green", "grey"],
		"colours by skill over the requirement: orange < 15, yellow < 30, green < 45, grey")
	Professions.set_skill("botany", 70)
	_check(Professions.try_skill_up("botany", 1) == 0 and Professions.skill("botany") == 70, "grey: no skill-up")
	Professions.set_skill("botany", 75)
	_check(Professions.try_skill_up("botany", 70) == 0 and Professions.skill("botany") == 75, "the Apprentice cap (75) stops it")
	var n := 0
	for i in 40:
		Professions.set_skill("botany", 20)              # (19 over the requirement: yellow)
		n += Professions.try_skill_up("botany", 1)
	_check(n > 15 and n < 40, "yellow: some, not all (%d of 40)" % n)


# ------------------------------------------------------------------ crafting
func _crafting() -> void:
	print("[prof] ---- crafting")
	var w: CraftingWindow = get_first_node_in_group(&"crafting_window")
	Professions.unlearn("salvaging")
	Professions.learn("chemistry")
	_check(Professions.knows_recipe("sporeleaf_tonic") and not Professions.knows_recipe("thistle_draught"), "learning Chemistry teaches its first recipe (Sporeleaf Tonic)")
	_ql.bags.add_item(Professions.item("sporeleaf_frond", 5))
	var fronds := _ql.bags.count_of("Sporeleaf Frond")
	var press := InputEventAction.new()
	press.action = "toggle_crafting"
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(3)
	if not w.is_open():
		w.open("chemistry")
	w.show_tab("chemistry")
	w.select("sporeleaf_tonic")
	_check(w.is_open() and w.rows().size() >= 1 and int(w.rows()[0].can) == fronds / 2, "the crafting window (K): Chemistry, Sporeleaf Tonic, %d can be made" % int(w.rows()[0].can))
	var skill := Professions.skill("chemistry")
	_check(w.craft("sporeleaf_tonic", 2) == "" and w.crafting() and w.queue_left == 1, "Craft x2: a cast, one more queued")
	await _frames(int(Professions.cast_time("sporeleaf_tonic") * 60.0 * 2) + 60)
	_check(_ql.bags.count_of("Sporeleaf Tonic") == 2 and _ql.bags.count_of("Sporeleaf Frond") == fronds - 4 and Professions.skill("chemistry") == skill + 2 and not w.crafting(),
		"two casts: 2 Sporeleaf Tonic, 4 fronds used, Chemistry %d -> %d" % [skill, Professions.skill("chemistry")])
	_ql.bags.remove_named("Sporeleaf Frond", 99)
	_check(w.craft("sporeleaf_tonic") == "Missing materials.", "no fronds: refused")
	w.close()
	if Professions.majors_known().size() < 2:
		Professions.learn("field_engineering")
	Professions.set_skill("field_engineering", 50)
	Professions.learn_recipe("scrap_headgear")
	_ql.bags.add_item(Professions.item("scrap_metal", 6))
	_ql.bags.add_item(Professions.item("copper_wire", 2))
	var made := Professions.craft("scrap_headgear")
	var g: Item = made[0] if made.size() == 1 else null
	_check(g != null and g.slot_type == "headgear" and g.rarity == Item.Rarity.FIELD_TESTED and GearCatalog.has(g.gear_id)
		and (GearCatalog.data().families.scrap.armor as Dictionary).values().has(g.gear_id),
		"Field Engineering makes a Field-Tested Scrap headgear piece of that gear family (its catalog look) (%s: %s, %s, %s)" % [
			g.item_name if g else "-", g.slot_type if g else "-", g.get_rarity_name() if g else "-", g.gear_id if g else "-"])


# ------------------------------------------------------------------ recipes
func _recipes() -> void:
	print("[prof] ---- recipes")
	var w: ProfessionTrainerWindow = get_first_node_in_group(&"profession_trainer")
	Professions.set_skill("chemistry", 30)
	_ql.credits = 100
	w.open(_npc("NPC_Botanist"))
	_check(w.buy_recipe("thistle_draught") == "" and Professions.knows_recipe("thistle_draught") and _ql.credits == 85, "bought from the trainer: Thistle Draught, 15 Credits")
	_check(w.buy_recipe("ashblossom_salve").contains("Chemistry 60"), "a recipe above your skill is refused")
	w.close()
	Professions.set_skill("chemistry", 110)
	_ql.bags.add_item(Professions.item("formula_berserker_stim"))
	var i := _bag_index("Formula: Berserker Stim")
	_check(_ql.bags.use_item(i, _player) and Professions.knows_recipe("berserker_stim") and _ql.bags.count_of("Formula: Berserker Stim") == 0,
		"a recipe item (a drop) used from the bags teaches it")
	var rewards: Array = ["tamsins_pantry", "salvage_rights", "deep_fever"].filter(func(q: String) -> bool:
		var it := QuestData.reward_item(q)
		return it != null and it.effect_type == "recipe" and not Professions.spec_by_name(it.item_name).is_empty())
	_check(rewards.size() == 3, "quest rewards: three recipe items (%s)" % [rewards])
	var drops := 0
	seed(5)
	for k in 400:
		drops += Professions.corpse_drops("cinder_scavenger", EnemyTypes.get_enemy_data("cinder_scavenger"), 5).filter(func(it: Item) -> bool: return it.effect_type == "recipe").size()
	_check(drops > 5, "drops: the Cinder Rats carry the turret schematic now and then (%d in 400 kills)" % drops)
	var meat := 0
	for k in 100:
		meat += Professions.corpse_drops("ashback", EnemyTypes.get_enemy_data("ashback"), 6).filter(func(it: Item) -> bool: return it.item_name == "Ashback Flank").size()
	_check(meat > 50, "cooking meat from wildlife (%d Ashback Flank in 100)" % meat)


# ------------------------------------------------------------------ products
func _products() -> void:
	print("[prof] ---- products")
	_player.health = _player.max_health * 0.5
	var hp: float = _player.health
	_ql.bags.add_item(Professions.item("sporeleaf_tonic"))
	_check(_ql.bags.use_item(_bag_index("Sporeleaf Tonic"), _player) and _player.health > hp, "a tonic heals (%.0f -> %.0f)" % [hp, _player.health])
	_player.resource.set_current(0.0)
	_ql.bags.add_item(Professions.item("thistle_draught"))
	_check(_ql.bags.use_item(_bag_index("Thistle Draught"), _player) and _player.resource.current >= 39.0, "a draught restores the class resource")
	_ql.bags.add_item(Professions.item("ashback_roast"))
	_player.abilities.auto_attack_enabled = true
	var refused: bool = not _ql.bags.use_item(_bag_index("Ashback Roast"), _player) and _messages[-1].contains("combat")
	_player.abilities.auto_attack_enabled = false
	await _frames(400)
	var ate := _ql.bags.use_item(_bag_index("Ashback Roast"), _player)
	var fed: bool = _player.abilities.buffs.any(func(b: Dictionary) -> bool: return (b.ability as Ability).ability_name == "Well Fed" and (b.ability as Ability).stat_bonus.get("vitality", 0) == 4)
	_check(refused and ate and fed, "food: refused in combat; out of it, health over time and Well Fed (+4 Vitality)")
	_ql.bags.add_item(Professions.item("focus_stim"))
	_ql.bags.use_item(_bag_index("Focus Stim"), _player)
	_check(_player.abilities.buffs.any(func(b: Dictionary) -> bool: return (b.ability as Ability).haste_bonus > 0.1), "a combat stim: its haste buff")
	_ql.bags.add_item(Professions.item("survey_scanner"))
	var near: int = _nodes().filter(func(n: ResourceNode) -> bool: return n.global_position.distance_to(_player.global_position) <= 150.0).size()
	Professions.unlearn("botany")
	_check(_ql.bags.use_item(_bag_index("Survey Scanner"), _player) and _nodes().filter(func(n: ResourceNode) -> bool: return n.scanned()).size() == near and near > 0,
		"the Survey Scanner marks the %d nodes within 150 m (even unknown ones)" % near)
	_ql.bags.add_item(Professions.item("deployable_turret"))
	_check(_ql.bags.use_item(_bag_index("Deployable Turret"), _player) and get_nodes_in_group(&"turrets").size() == 1, "the Deployable Turret deploys")
	var turret: ScrapTurret = get_nodes_in_group(&"turrets")[0]
	var drone := EnemyDrone.new()
	drone.name = "TestDrone"
	drone.enemy_type = "sentry_drone"
	drone.level = 1
	drone.process_mode = Node.PROCESS_MODE_DISABLED              # (a target dummy: it doesn't fight back)
	drone.position = turret.global_position + Vector3(5, 0.5, 0)
	_scene.add_child(drone)
	await physics_frame
	drone.max_health = 5000.0
	drone.health = 5000.0
	await _frames(150)
	_check(turret.shots > 0 and drone.health < 5000.0, "and shoots the enemy in range (%d shots, %.0f damage)" % [turret.shots, 5000.0 - drone.health])
	drone.queue_free()
	var chest := LootGenerator.generate_item(3, Item.Rarity.STANDARD_ISSUE, "chestplate")
	_ql.gear.slots["chestplate"] = chest
	var armor := chest.armor
	_ql.bags.add_item(Professions.item("scrap_plating_kit", 2))
	var once := _ql.bags.use_item(_bag_index("Scrap Plating Kit"), _player)
	var twice := _ql.bags.use_item(_bag_index("Scrap Plating Kit"), _player)
	var saved := Item.from_dict(chest.to_dict())
	_check(once and not twice and chest.armor == armor + 6 and saved.upgrade_armor == 6, "a Scrap Plating Kit: +6 Armor on the chest piece, once, kept in the save")


# ------------------------------------------------------------------ economy, UI, save
func _economy() -> void:
	print("[prof] ---- economy, proficiencies, save")
	var sol := Vendor.for_npc("NPC_Vendor")
	_check(sol.stock.any(func(s: Dictionary) -> bool: return (s.item as Item).item_name == "Station Spice"), "Sol stocks Station Spice")
	_check(Vendor.sell_price(Professions.item("ferrite_ore", 10)) == 30, "materials sell to Sol (10 Ferrite Ore: 30 Credits)")
	var it := Professions.item("scrap_metal", 60)
	var merged := Professions.item("scrap_metal", 60)
	_check(it.is_stackable() and it.get_max_stack() == 99 and merged.slot_type == "material", "materials stack in the bags (to 99)")
	if not Professions.knows("botany"):
		Professions.learn("botany")
	Professions.set_skill("botany", 33)
	var sheet := _scene.find_child("CharacterSheet", true, false)
	if sheet:
		sheet.call("show_tab", "Proficiencies")
		await _frames(2)
		_check(String(sheet.call("profession_text", "botany")).begins_with("33 / 75"), "the Proficiencies tab: \"%s\"" % String(sheet.call("profession_text", "botany")))
	else:
		_check(false, "the character sheet")
	var saved := _ql.to_save_dict()
	_ql.professions.clear()
	_ql.apply_save_dict(saved)
	_check(Professions.skill("botany") == 33 and Professions.knows_recipe("thistle_draught"), "a save keeps the skills and recipes")


# ------------------------------------------------------------------ helpers
func _nodes() -> Array:
	return get_nodes_in_group(&"resource_nodes").filter(func(n: Node) -> bool: return n is ResourceNode and not (n as ResourceNode).single_use)


func _nearest(kind: String) -> ResourceNode:
	var best: ResourceNode = null
	for n: ResourceNode in _nodes():
		if n.node_type == kind and (best == null or n.global_position.length() < best.global_position.length()):
			best = n
	return best


func _npc(id: String) -> Node3D:
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == id:
			return n
	return null


func _bag_index(item_name: String) -> int:
	for i in _ql.bags.slots.size():
		var it: Item = _ql.bags.slots[i]
		if it and it.item_name == item_name:
			return i
	return -1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print("[prof] %s %s" % ["PASS" if ok else "FAIL", what])
	_ok = _ok and ok
