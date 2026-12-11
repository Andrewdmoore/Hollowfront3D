class_name Professions
extends RefCounted
## Professions (data/professions.json), after the 2D gamebook's life-skill suite.
##   gathering   Salvaging (scrap heaps, ferrite veins, hauler wrecks, looted drone corpses) and Botany (Sporeleaf, Dune
##               Thistle, Ashblossom, Glowcap): ResourceNode in the world, right-click, a cast bar, materials into the bags
##   crafting    Chemistry (tonics, energy draughts, combat stims), Field Engineering (gear upgrades, consumables,
##               gadgets: the survey scanner and a deployable turret, and field-made pieces of existing gear families),
##               Cooking (Tamsin: buff food)
## A character learns up to MAX_MAJOR major professions (Salvaging, Botany, Chemistry, Field Engineering); Cooking (and
## Angling, scripts/fishing/angling.gd) are secondary: anyone can learn them. Skill 1-150 here, in ranks bought from
## the profession's trainer (Apprentice to 75, Journeyman to 150). Every gather and craft can raise the skill by the
## difficulty colour of what was worked (color()). Recipes come from trainers (Credits), recipe items (drops, quest
## rewards: used from the bags) -- the first recipes of a profession come free with it.
## State in the save: QuestLog.professions = {"known": {id: {"skill", "rank"}}, "recipes": [recipe ids]}.
## Materials and products are Items (item()); their effects run through use() (Inventory.use_item).

const PATH := "res://data/professions.json"
const SCANNER_TIME := 120.0
const TURRET_DAMAGE := 14.0
const TURRET_INTERVAL := 1.0
const TURRET_RANGE := 16.0

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func ids() -> Array:
	return data().get("professions", {}).keys()


static func info(id: String) -> Dictionary:
	return data().get("professions", {}).get(id, {})


static func display_name(id: String) -> String:
	return String(info(id).get("name", id.capitalize()))


static func is_major(id: String) -> bool:
	return bool(info(id).get("major", false))


static func max_major() -> int:
	return int(data().get("max_major", 2))


static func ranks() -> Array:
	return data().get("ranks", [])


## The trainer of `id` (roster section).
static func trainer_of(id: String) -> String:
	return String(info(id).get("trainer", ""))


## The professions a trainer (roster section) teaches.
static func taught_by(npc_id: String) -> Array:
	return ids().filter(func(p: String) -> bool: return trainer_of(p) == npc_id or master_of(p) == npc_id)


## Outpost-42's master trainer of `id` (data/professions.json master_trainer): teaches every rank, the master_only ones
## (Expert) too.
static func master_of(id: String) -> String:
	return String(info(id).get("master_trainer", ""))


## Is the open trainer window a master's (ProfessionTrainerWindow sets it; true when there's no window: tests)?
static var teaching_master := true


## A profession prop (assets/props/professions/<id>.glb: build_profession_props.py) with the props' Standard-Issue
## look (the gear library's palette, as quest items); null if missing.
static func prop(id: String) -> Node3D:
	var p := "res://assets/props/professions/%s.glb" % id
	if not ResourceLoader.exists(p):
		return null
	var m := (load(p) as PackedScene).instantiate() as Node3D
	GearCatalog.apply_tier(m, "standard_issue")
	m.name = "Model"
	return m


# ------------------------------------------------------------------ state

static func _state() -> Dictionary:
	var ql := QuestLog.instance()
	if not ql.professions.has("known"):
		ql.professions["known"] = {}
	if not ql.professions.has("recipes"):
		ql.professions["recipes"] = []
	return ql.professions


static func knows(id: String) -> bool:
	return _state().known.has(id)


static func skill(id: String) -> int:
	return int(_state().known.get(id, {}).get("skill", 0))


## The rank learned (1 = Apprentice ...; 0 = not learned).
static func rank(id: String) -> int:
	return int(_state().known.get(id, {}).get("rank", 0))


## The skill cap of the rank learned.
static func cap(id: String) -> int:
	var r := rank(id)
	return int(ranks()[r - 1].cap) if r > 0 and r <= ranks().size() else 0


static func majors_known() -> Array:
	return _state().known.keys().filter(func(p: String) -> bool: return is_major(p))


## Why `id`'s next rank can't be learned now ("" = it can): not a profession, two majors already, the skill or
## character level too low, at the top rank, too few Credits.
static func learn_problem(id: String, level: int, credits: int) -> String:
	if info(id).is_empty():
		return "Unknown profession."
	var r := rank(id)
	if r >= ranks().size():
		return "You've learned all there is to learn here."
	if r == 0 and is_major(id) and majors_known().size() >= max_major():
		return "You already know %d major professions (%s): unlearn one first." % [max_major(), ", ".join(majors_known().map(display_name))]
	var next: Dictionary = ranks()[r]
	if bool(next.get("master_only", false)) and not teaching_master:
		return "Only the master trainers of Outpost-42 teach %s %s." % [String(next.name), display_name(id)]
	if skill(id) < int(next.min_skill):
		return "Requires %s %d." % [display_name(id), int(next.min_skill)]
	if level < int(next.min_level):
		return "Requires level %d." % int(next.min_level)
	if credits < int(next.cost):
		return "Not enough Credits."
	return ""


## Learns `id`'s next rank (paid by the caller: the trainer window). The first rank starts the skill at 1 and teaches
## the profession's skill-1 recipes.
static func learn(id: String) -> void:
	var st := _state()
	if not st.known.has(id):
		st.known[id] = {"skill": 1, "rank": 0}
		for rid: String in recipes_for(id):
			if int(recipe(rid).skill) <= 1 and int(recipe(rid).get("cost", 0)) > 0:
				_add_recipe(rid)
	st.known[id].rank = int(st.known[id].rank) + 1
	QuestLog.instance().notify.emit("You learn %s (%s, up to %d)." % [display_name(id), String(ranks()[rank(id) - 1].name), cap(id)], "system")
	QuestLog.instance()._queue_save()


## Forgets `id` (skill and its recipes).
static func unlearn(id: String) -> void:
	var st := _state()
	st.known.erase(id)
	st.recipes = (st.recipes as Array).filter(func(r: String) -> bool: return String(recipe(r).get("profession", "")) != id)
	QuestLog.instance().notify.emit("You unlearn %s." % display_name(id), "system")
	QuestLog.instance()._queue_save()


## Sets a skill outright (tests, dev): learns the profession and the ranks it needs.
static func set_skill(id: String, value: int) -> void:
	var st := _state()
	if not st.known.has(id):
		st.known[id] = {"skill": 1, "rank": 1}
	var r := 1
	while r < ranks().size() and value > int(ranks()[r - 1].cap):
		r += 1
	st.known[id].rank = maxi(int(st.known[id].rank), r)
	st.known[id].skill = clampi(value, 1, cap(id))


# ------------------------------------------------------------------ skill-ups

## The difficulty colour of working something that needs `req` at skill `at`: orange, yellow, green or grey.
static func color(at: int, req: int) -> String:
	var c: Dictionary = data().get("skill_colors", {})
	var d := at - req
	if d < int(c.get("orange", 15)):
		return "orange"
	if d < int(c.get("yellow", 30)):
		return "yellow"
	if d < int(c.get("green", 45)):
		return "green"
	return "grey"


static func color_value(c: String) -> Color:
	return {"orange": Color(1.0, 0.5, 0.15), "yellow": Color(1.0, 0.9, 0.2), "green": Color(0.35, 0.9, 0.3)}.get(c, Color(0.6, 0.6, 0.6))


## The chance one gather / craft of `req` raises the skill now.
static func skill_up_chance(id: String, req: int) -> float:
	var c: Dictionary = data().get("skill_colors", {})
	match color(skill(id), req):
		"orange":
			return 1.0
		"yellow":
			return float(c.get("yellow_chance", 0.7))
		"green":
			return float(c.get("green_chance", 0.3))
	return 0.0


## Rolls a skill-up for working something of `req`; returns the points gained (0 / 1), announced.
static func try_skill_up(id: String, req: int) -> int:
	if not knows(id) or skill(id) >= cap(id):
		return 0
	if randf() >= skill_up_chance(id, req):
		return 0
	_state().known[id].skill = skill(id) + 1
	QuestLog.instance().notify.emit("Your skill in %s has increased to %d." % [display_name(id), skill(id)], "skill")
	QuestLog.instance()._queue_save()
	return 1


# ------------------------------------------------------------------ items

static func item_spec(id: String) -> Dictionary:
	return data().get("items", {}).get(id, {})


## The spec of an item by its name (profession items only; {} for anything else).
static func spec_by_name(item_name: String) -> Dictionary:
	for id: String in data().get("items", {}):
		if String(data().items[id].item_name) == item_name:
			return data().items[id]
	return {}


## A material / product as an Item (`count` in the stack).
static func item(id: String, count := 1) -> Item:
	var s := item_spec(id)
	if s.is_empty():
		return null
	var d := {"item_name": s.item_name, "slot_type": s.slot_type, "rarity": s.rarity, "sell_value": s.get("sell_value", 0),
		"description": s.get("description", ""), "stack_count": count}
	if s.has("effect_type"):
		d.effect_type = s.effect_type
		d.effect_amount = float(s.get("effect_amount", 1.0))
	return Item.from_dict(d)


## A material key's display name (an item id here, or already a name: Angling's fish).
static func material_name(key: String) -> String:
	var s := item_spec(key)
	return String(s.item_name) if not s.is_empty() else key


# ------------------------------------------------------------------ recipes

static func recipe(id: String) -> Dictionary:
	return data().get("recipes", {}).get(id, {})


static func recipes_for(prof: String) -> Array:
	return data().get("recipes", {}).keys().filter(func(r: String) -> bool: return String(recipe(r).profession) == prof)


static func knows_recipe(id: String) -> bool:
	return (_state().recipes as Array).has(id)


static func known_recipes(prof: String) -> Array:
	var out := recipes_for(prof).filter(func(r: String) -> bool: return knows_recipe(r))
	out.sort_custom(func(a: String, b: String) -> bool: return int(recipe(a).skill) < int(recipe(b).skill))
	return out


static func _add_recipe(id: String) -> void:
	if not knows_recipe(id):
		(_state().recipes as Array).append(id)


## The recipes `prof`'s trainer sells (cost > 0), cheapest first.
static func trainer_recipes(prof: String) -> Array:
	var out := recipes_for(prof).filter(func(r: String) -> bool: return int(recipe(r).get("cost", 0)) > 0)
	out.sort_custom(func(a: String, b: String) -> bool: return int(recipe(a).skill) < int(recipe(b).skill))
	return out


## Why recipe `id` can't be learned now ("" = it can). `credits` < 0: not bought (a recipe item).
static func recipe_problem(id: String, credits := -1) -> String:
	var r := recipe(id)
	if r.is_empty():
		return "Unknown recipe."
	if knows_recipe(id):
		return "Already known."
	var prof := String(r.profession)
	if not knows(prof):
		return "Requires %s." % display_name(prof)
	if skill(prof) < int(r.skill):
		return "Requires %s %d." % [display_name(prof), int(r.skill)]
	if credits >= 0 and credits < int(r.get("cost", 0)):
		return "Not enough Credits."
	return ""


## Learns recipe `id` (paid / its item used by the caller).
static func learn_recipe(id: String) -> void:
	_add_recipe(id)
	QuestLog.instance().notify.emit("You learn %s: %s." % [display_name(String(recipe(id).profession)), recipe_name(id)], "system")
	QuestLog.instance()._queue_save()


## A recipe's display name: its product's (or the gear piece it makes).
static func recipe_name(id: String) -> String:
	var r := recipe(id)
	if r.has("gear"):
		return "Field-Made %s %s" % [String(r.gear.family).replace("_", " ").capitalize(), String(r.gear.slot).capitalize()]
	for k: String in r.get("makes", {}):
		return material_name(k)
	return id


## How many times recipe `id` can be made from the bags now.
static func craftable_count(id: String) -> int:
	var bags := QuestLog.instance().bags
	var n := 999
	for k: String in recipe(id).get("materials", {}):
		n = mini(n, bags.count_of(material_name(k)) / int(recipe(id).materials[k]))
	return n


## Why recipe `id` can't be crafted now ("" = it can).
static func craft_problem(id: String) -> String:
	var r := recipe(id)
	if r.is_empty() or not knows_recipe(id):
		return "You don't know that recipe."
	if craftable_count(id) < 1:
		return "Missing materials."
	var out := _products(id, false)
	for it: Item in out:
		if not QuestLog.instance().bags.can_add(it):
			return "Your bags are full."
	return ""


## The items recipe `id` makes (gear: rolled now when `roll`, else a stand-in of its slot for the bag check).
static func _products(id: String, roll: bool) -> Array:
	var r := recipe(id)
	var out := []
	if r.has("gear"):
		var g: Dictionary = r.gear
		if roll:
			var it := LootGenerator.generate_item(int(g.level), Item.from_dict({"rarity": g.rarity}).rarity, String(g.slot), "",
				Item.Rarity.RELIC, "", String(g.family))
			out.append(it)
		else:
			var stand := Item.new()
			stand.slot_type = String(g.slot)
			out.append(stand)
		return out
	for k: String in r.get("makes", {}):
		out.append(item(k, int(r.makes[k])))
	return out


## Crafts recipe `id` once (the cast already done: the crafting window runs it): takes the materials, puts the
## product in the bags, rolls a skill-up. Returns the items made ([] if it couldn't).
static func craft(id: String) -> Array:
	if craft_problem(id) != "":
		return []
	var r := recipe(id)
	var bags := QuestLog.instance().bags
	for k: String in r.materials:
		bags.remove_named(material_name(k), int(r.materials[k]))
	var made := _products(id, true)
	for it: Item in made:
		bags.add_item(it)
	QuestLog.instance().notify.emit("You create: %s." % ", ".join(made.map(func(it: Item) -> String:
		return "[%s]%s" % [it.item_name, " x%d" % it.stack_count if it.stack_count > 1 else ""])), "loot")
	try_skill_up(String(r.profession), int(r.skill))
	Mmo.count("crafts")
	QuestLog.instance().inventory_changed.emit()
	return made


static func cast_time(id: String) -> float:
	return float(recipe(id).get("cast", 2.5))


# ------------------------------------------------------------------ gathering

static func node_info(id: String) -> Dictionary:
	return data().get("nodes", {}).get(id, {})


## Why the player can't work node type `id` (needing `req`) now ("" = they can).
static func gather_problem(id: String, req := -1) -> String:
	var n := node_info(id)
	var prof := String(n.get("profession", ""))
	var need := req if req >= 0 else int(n.get("skill", 1))
	if not knows(prof):
		return "Requires %s." % display_name(prof)
	if skill(prof) < need:
		return "Requires %s %d." % [display_name(prof), need]
	return ""


## The node was worked: its yield into the bags (what fits), a skill-up roll. Returns the items given. Each yield entry
## rolls its own chance; a node never comes up empty -- if every roll misses, its main yield (the first entry) is given.
static func gather(id: String, req := -1) -> Array:
	var n := node_info(id)
	var prof := String(n.get("profession", ""))
	var out := []
	var yields: Array = n.get("yield", [])
	var hits := []
	for y: Array in yields:
		if randf() <= float(y[3]):
			hits.append(y)
	if hits.is_empty() and not yields.is_empty():
		hits.append(yields[0])
	for y: Array in hits:
		var it := item(String(y[0]), randi_range(int(y[1]), int(y[2])))
		if it and QuestLog.instance().bags.add_item(it):
			out.append(it)
		elif it:
			QuestLog.instance().notify.emit("Your bags are full.", "system")
	if not out.is_empty():
		QuestLog.instance().notify.emit("You receive: %s." % ", ".join(out.map(func(it: Item) -> String:
			return "[%s]%s" % [it.item_name, " x%d" % it.stack_count if it.stack_count > 1 else ""])), "loot")
	try_skill_up(prof, req if req >= 0 else int(n.get("skill", 1)))
	Mmo.count("gathers")
	QuestLog.instance().inventory_changed.emit()
	return out


## The Salvaging skill a drone's corpse needs.
static func drone_skill(level: int) -> int:
	return maxi(1, (level - 1) * int(data().get("drone_skill_per_level", 10)))


## Extra corpse loot for a kill: cooking meat and recipe drops (enemy type id, its data).
static func corpse_drops(type_id: String, type_data: Dictionary, level: int) -> Array:
	var out := []
	for m: Dictionary in data().get("meat_drops", []):
		if String(m.enemy) == type_id and randf() < float(m.chance):
			out.append(item(String(m.item)))
	for r: Dictionary in data().get("recipe_drops", []):
		if String(type_data.get("category", "")) == String(r.enemy_category) and level >= int(r.get("min_level", 0)) \
				and randf() < float(r.chance):
			out.append(item(String(r.item)))
	return out


# ------------------------------------------------------------------ using products

## Uses a profession product from the bags on the player (Inventory.use_item hands over what it doesn't know):
## energy, a buff, food (regen out of combat, then the buff), the scanner, the turret, a gear upgrade, a recipe.
## True if it was used up.
static func use(it: Item, player: Node) -> bool:
	var s := spec_by_name(it.item_name)
	var ql := QuestLog.instance()
	match it.effect_type:
		"energy":
			var pool: ResourcePool = player.get("resource")
			if pool == null:
				return false
			pool.set_current(minf(pool.maximum, pool.current + it.effect_amount))
			ql.notify.emit("Used %s: +%.0f %s." % [it.item_name, it.effect_amount, pool.display_name], "system")
		"buff":
			_buff(player, s.get("buff", {}))
			ql.notify.emit("Used %s." % it.item_name, "system")
		"food":
			if player.abilities and (player.abilities.in_combat() or player.abilities.auto_attack_enabled):
				ql.notify.emit("You can't eat in combat.", "system")
				return false
			var ticks := 6
			for i in ticks:
				player.get_tree().create_timer(Item.REGEN_TIME / ticks * (i + 1)).timeout.connect(func() -> void:
					if is_instance_valid(player) and not (player.has_method("is_dead") and player.is_dead()):
						player.heal(it.effect_amount / ticks))
			_buff(player, s.get("buff", {}))
			ql.notify.emit("Ate %s: health returns over %.0f seconds; you feel Well Fed." % [it.item_name, Item.REGEN_TIME], "system")
		"scanner":
			var n := scan(player, it.effect_amount)
			ql.notify.emit("Survey Scanner: %d resource node%s within %.0f m marked." % [n, "" if n == 1 else "s", it.effect_amount], "system")
		"turret":
			deploy_turret(player, it.effect_amount)
			ql.notify.emit("Turret deployed.", "system")
		"upgrade":
			var chest: Item = ql.gear.slots.get("chestplate") if ql.gear else null
			if chest == null:
				ql.notify.emit("Equip a chest piece first.", "system")
				return false
			if chest.upgrade_armor > 0:
				ql.notify.emit("%s is already upgraded." % chest.item_name, "system")
				return false
			chest.upgrade_armor = int(it.effect_amount)
			chest.armor += int(it.effect_amount)
			ql.equipment_changed.emit()
			ql.notify.emit("%s: +%d Armor." % [chest.item_name, int(it.effect_amount)], "system")
		"recipe":
			var rid := String(s.get("teaches", ""))
			var p := recipe_problem(rid)
			if p != "":
				ql.notify.emit(p, "system")
				return false
			learn_recipe(rid)
		_:
			return false
	return true


static func _buff(player: Node, b: Dictionary) -> void:
	if b.is_empty() or player.get("abilities") == null:
		return
	var a := Ability.new()
	a.ability_name = String(b.get("name", "Buff"))
	a.type = "buff"
	a.target_type = "self"
	a.duration = float(b.get("duration", 60.0))
	a.stat_bonus = (b.get("stat_bonus", {}) as Dictionary).duplicate()
	a.haste_bonus = float(b.get("haste_bonus", 0.0))
	a.icon_color = Color(0.95, 0.75, 0.35)
	a.icon_texture = UIIcons.aura(a.ability_name)
	player.abilities.add_buff(a)


## Marks the resource nodes within `radius` m of the player (their highlight and minimap marker) for SCANNER_TIME s.
## Returns how many.
static func scan(player: Node3D, radius: float) -> int:
	var n := 0
	for node in player.get_tree().get_nodes_in_group(&"resource_nodes"):
		if node is Node3D and (node as Node3D).global_position.distance_to(player.global_position) <= radius:
			node.scanned_for(SCANNER_TIME)
			n += 1
	return n


## A scrap turret beside the player, shooting the nearest enemy every TURRET_INTERVAL s for `seconds`.
static func deploy_turret(player: Node3D, seconds: float) -> Node3D:
	var t := ScrapTurret.new()
	t.life = seconds
	t.owner_player = player
	player.get_parent().add_child(t)
	t.global_position = player.global_position + player.global_transform.basis.x * 1.2
	return t
