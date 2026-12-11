class_name Reputation
extends RefCounted
## Faction standing (WoW's reputation), data/factions.json: the Ashfall Settlers, Kessler Deepworks, the Outpost-42
## Citizenry, the Free Prospectors and the Cinder Rats (hostile: capped below Unfriendly). Ranks Hated -> Exalted by
## standing; quests (by the hub of the giver: Ashfall -> Settlers, Breaker's Yard / Waystation -> Prospectors, the
## Underdeep -> Kessler, the city -> Citizenry), kills (Cinder Rats raise the frontier factions and sink the Rats; the
## Underdeep's creatures and bosses raise Kessler) and the city's odd-jobs (CityJobs.add_rep -> the Citizenry) grant it.
## Each friendly faction's quartermaster (QuartermasterWindow) sells rank-gated rewards; NPCs greet you by standing
## (greeting()). State: QuestLog.mmo.rep {faction id: standing}.

const DATA := "res://data/factions.json"
static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = v if v is Dictionary else {}
	return _data


static func ids() -> Array:
	return data().get("factions", {}).keys()


static func info(id: String) -> Dictionary:
	return data().get("factions", {}).get(id, {})


static func faction_name(id: String) -> String:
	return String(info(id).get("name", id))


static func ranks() -> Array:
	return data().get("ranks", [])


## Standing now (the faction's start until it changes).
static func standing(id: String) -> int:
	return int(Mmo.section("rep").get(id, int(info(id).get("start", 0))))


static func ceiling(id: String) -> int:
	return int(info(id).get("cap", int(data().get("max", 12000)) - 1))


## Rank index (0 = Hated .. 7 = Exalted) of a standing.
static func rank_index_of(value: int) -> int:
	var r := 0
	var rs := ranks()
	for i in rs.size():
		if value >= int(rs[i][1]):
			r = i
	return r


static func rank_index(id: String) -> int:
	return rank_index_of(standing(id))


static func rank_name(id: String) -> String:
	return String(ranks()[rank_index(id)][0])


static func rank_index_named(rank: String) -> int:
	var rs := ranks()
	for i in rs.size():
		if String(rs[i][0]) == rank:
			return i
	return 0


## Progress inside the current rank: Vector2(into it, its width).
static func progress(id: String) -> Vector2:
	var rs := ranks()
	var i := rank_index(id)
	var lo := int(rs[i][1])
	var hi := int(rs[i + 1][1]) if i + 1 < rs.size() else int(data().get("max", 12000))
	return Vector2(standing(id) - lo, hi - lo)


static func rank_color(index: int) -> Color:
	return [Color(0.8, 0.15, 0.1), Color(0.95, 0.3, 0.2), Color(0.95, 0.55, 0.2), Color(0.95, 0.85, 0.3),
		Color(0.35, 0.85, 0.35), Color(0.3, 0.8, 0.6), Color(0.3, 0.75, 0.9), Color(0.6, 0.5, 1.0)][clampi(index, 0, 7)]


## Changes standing with `id` by `amount` (clamped to the faction's floor and cap); announces the gain and any new rank.
static func gain(id: String, amount: int, quiet := false) -> void:
	if amount == 0 or info(id).is_empty():
		return
	var ql := QuestLog.instance()
	var before := standing(id)
	var after := clampi(before + amount, int(data().get("min", -3000)), ceiling(id))
	if after == before:
		return
	Mmo.section("rep")[id] = after
	ql.mark_changed()
	if quiet:
		return
	ql.notify.emit("%s reputation %s%d." % [faction_name(id), "+" if after > before else "", after - before], "rep")
	var r0 := rank_index_of(before)
	var r1 := rank_index_of(after)
	if r1 != r0:
		ql.notify.emit("You are now %s with %s." % [String(ranks()[r1][0]), faction_name(id)], "system")
		if r1 > r0 and not bool(info(id).get("hostile", false)) and r1 >= rank_index_named("Friendly"):
			var qm := String(info(id).get("quartermaster", ""))
			if qm != "":
				ql.notify.emit("New rewards at %s." % String(CharacterCatalog.get_value(qm, "display_name", qm)), "system")


# ------------------------------------------------------------------ what grants it

## The faction a quest's rewards go to ("" for none).
static func quest_faction(quest_id: String) -> String:
	var q := QuestData.get_quest_data(quest_id)
	var gains: Dictionary = data().get("gains", {})
	var area := String(q.get("area", ""))
	if quest_id.contains("underdeep") or area.begins_with("underdeep") or String(q.get("poi", "")).contains("Underdeep"):
		return String(gains.get("underdeep_quest_faction", "kessler"))
	var giver := String(q.get("giver", ""))
	var hub := Leveling.hub_of_giver(giver)
	if hub == "":
		hub = Leveling.hub_of_area(area)
	if hub == "" and giver.begins_with("O42"):
		return String(gains.get("city_quest_faction", "citizenry"))
	for id: String in ids():
		if hub != "" and hub in info(id).get("hubs", []):
			return id
	return ""


static func quest_amount(quest_id: String) -> int:
	var g: Dictionary = data().get("gains", {})
	var lvl := int(QuestData.get_quest_data(quest_id).get("level", 1))
	return int(g.get("quest_base", 150)) + int(g.get("quest_per_level", 15)) * lvl


## A quest was turned in.
static func on_quest(quest_id: String) -> void:
	var f := quest_faction(quest_id)
	if f != "":
		gain(f, quest_amount(quest_id))


## The player's party killed an `enemy_type`.
static func on_kill(enemy_type: String, tree: SceneTree) -> void:
	var in_dungeon := tree != null and Underdeep.current(tree) != null
	var boss := bool(EnemyTypes.get_enemy_data(enemy_type).get("boss", false))
	var matched := false
	for rule: Dictionary in data().get("gains", {}).get("kills", []):
		var hit := false
		if rule.has("prefix"):
			hit = enemy_type.begins_with(String(rule.prefix))
		elif rule.has("area"):
			hit = in_dungeon and String(rule.area) == "underdeep"
		elif rule.has("boss"):
			hit = boss
		elif rule.get("default", false):
			hit = not matched
		if hit:
			matched = true
			for f: String in rule.rep:
				gain(f, int(rule.rep[f]), true)
	QuestLog.instance().stats_changed.emit()


## City odd-jobs and stories (CityJobs.add_rep): the Citizenry.
static func on_odd_job(city_rep: int) -> void:
	gain(String(data().get("gains", {}).get("city_quest_faction", "citizenry")), city_rep * int(data().get("gains", {}).get("odd_job_multiplier", 12)))


## Save version 9: standing from the quests already turned in and the city reputation already earned (quiet).
static func retro(ql: QuestLog) -> void:
	for quest_id in QuestData.get_quest_ids():
		if ql.get_state(quest_id) == QuestLog.STATE_TURNED_IN:
			var f := quest_faction(quest_id)
			if f != "":
				gain(f, quest_amount(quest_id), true)
	var city := int(ql.flags.get("o42_rep", 0))
	if city > 0:
		gain("citizenry", city * int(data().get("gains", {}).get("odd_job_multiplier", 12)), true)


# ------------------------------------------------------------------ NPCs

## The faction an NPC (roster id) belongs to ("" for none).
static func npc_faction(npc_id: String) -> String:
	var nf: Dictionary = data().get("npc_factions", {})
	for id: String in ids():
		if String(info(id).get("quartermaster", "")) == npc_id:
			return id
	for p: String in nf.get("prefix", {}):
		if npc_id.begins_with(p):
			return String(nf.prefix[p])
	var hub := Leveling.hub_of_giver(String(CharacterCatalog.get_value(npc_id, "display_name", "")))
	if hub == "":
		hub = String(CharacterCatalog.get_value(npc_id, "hub", ""))
	return String(nf.get("hubs", {}).get(hub, ""))


## How an NPC of `faction` greets you at your standing: "" when they've nothing special to say (Neutral).
static func greeting(faction: String) -> String:
	if faction == "":
		return ""
	var g: Dictionary = data().get("greetings", {}).get(faction, {})
	var r := rank_index(faction)
	if r >= rank_index_named("Revered"):
		return String(g.get("revered", g.get("warm", "")))
	if r >= rank_index_named("Friendly"):
		return String(g.get("warm", ""))
	if r < rank_index_named("Neutral"):
		return String(g.get("cold", ""))
	return ""


static func is_quartermaster(npc_id: String) -> bool:
	return quartermaster_of(npc_id) != ""


static func quartermaster_of(npc_id: String) -> String:
	if npc_id == "":
		return ""
	for id: String in ids():
		if String(info(id).get("quartermaster", "")) == npc_id:
			return id
	return ""


## A reward entry as an Item (null for a title).
static func reward_item(e: Dictionary) -> Item:
	match String(e.get("kind", "")):
		"recipe":
			return Professions.item(String(e.get("id", "")))
		"gear", "cosmetic":
			var cosmetic := String(e.kind) == "cosmetic"
			var resume := randi()
			seed(hash("qm|" + String(e.get("name", ""))))
			var it := LootGenerator.generate_item(int(e.get("level", 1)), Item.rarity_from(String(e.get("rarity", "standard_issue"))),
				String(e.get("slot", "")), "", Item.Rarity.RELIC, String(e.get("gear_id", "")))
			seed(resume)
			it.item_name = String(e.get("name", it.item_name))
			if cosmetic:
				for s in ["power", "precision", "vitality", "synapse"]:
					it.set(s, 0.0)
				it.item_level = 1
				it.description = "Cosmetic: worn for the look. A reward of reputation."
			return it
	return null


## Buys reward `index` of `faction`'s quartermaster: "" on success, else why not.
static func buy_reward(faction: String, index: int) -> String:
	var list: Array = info(faction).get("rewards", [])
	if index < 0 or index >= list.size():
		return "Nothing there."
	var e: Dictionary = list[index]
	if rank_index(faction) < rank_index_named(String(e.get("rank", "Neutral"))):
		return "Requires %s with %s." % [String(e.get("rank", "")), faction_name(faction)]
	var ql := QuestLog.instance()
	var price := int(e.get("price", 0))
	if ql.credits < price:
		return "You can't afford that."
	if String(e.kind) == "title":
		if Achievements.has_title(String(e.title)):
			return "You already hold that title."
		ql.grant(0.0, -price)
		Achievements.grant_title(String(e.title))
		return ""
	var it := reward_item(e)
	if it == null:
		return "The quartermaster can't find it."
	if not ql.bags.can_add(it):
		return "Your bags are full."
	ql.bags.add_item(it)
	ql.grant(0.0, -price)
	ql.notify.emit("Bought %s for %d Credits." % [it.item_name, price], "loot")
	return ""
