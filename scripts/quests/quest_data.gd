class_name QuestData
extends RefCounted
## Quest definitions from data/quests.json (ported from the 2D project's quest_data.gd).
##
##   id, title, giver (the NPC's display_name), turn_in_to (optional: a different NPC the finished quest is handed in to;
##   the Wanted Board's bounties go to Warden Kael), description, prerequisite (quest id or ""),
##   quest_type ("main" / "side"), repeatable, requires_systems (3D: not offered until those exist),
##   level, xp_kills (rewards.xp = xp_kills same-level kills: KillXP.same_level(level), rounded to 5),
##   rewards {xp, credits, item}, dialogue {available, in_progress, ready},
##   auto_turn_in (handed in the moment its objective is done: the ready lines come over the radio), auto_accept
##   (offered and taken the moment its prerequisite is turned in: the available lines over the radio), dungeon (a
##   dungeon's quest, not the zone's: "underdeep"), turn_in_note (a line shown when it's handed in),
##   objective — one of:
##     {"type": "none"}                                         completes on accept
##     {"type": "kill", "target": <enemy id or "any_drone">, "count": N, "objective_label"?}
##     {"type": "kill_collect", "target", "count", "item": {item_name...}, "complete_text"}
##                                                              kill N; the last kill drops `item` (quest item),
##                                                              handed over on turn-in
##     {"type": "collect", "target": <collectible type>, "count": N, "objective_label"?}
##     {"type": "location", "id": <QuestTrigger3D location_id>, "label", "complete_text", "story_lines"}
##     {"type": "talk", "npc": <display_name>, "label", "complete_text", "lines"?}         (new in 3D)
##                                                              speak to that NPC
##     {"type": "deliver", "item": <quest item name>, "count": N, "npc": <display_name>,
##      "label", "complete_text"}                                 (new in 3D)
##                                                              carry N of the item (from a collect / kill_collect
##                                                              or given on accept via "give_on_accept") to the NPC

const PATH := "res://data/quests.json"

static var _quests: Dictionary = {}
static var _order: Array[String] = []
static var _enemy_names: Dictionary = {}
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		push_error("QuestData: can't parse " + PATH)
		return
	_enemy_names = parsed.get("enemy_names", {})
	for q: Dictionary in parsed.get("quests", []):
		register(q)


## Adds (or replaces) a quest definition at runtime.
static func register(data: Dictionary) -> void:
	_ensure()
	var id := String(data["id"])
	if not _quests.has(id):
		_order.append(id)
	_quests[id] = data


static func unregister(quest_id: String) -> void:
	_quests.erase(quest_id)
	_order.erase(quest_id)


static func get_quest_data(quest_id: String) -> Dictionary:
	_ensure()
	return _quests.get(quest_id, {})


## The quest's reward item (null if none): its item level is the quest's level unless the data gives one -- a
## reward is always wearable by whoever earns it.
static func reward_item(quest_id: String) -> Item:
	var data := get_quest_data(quest_id)
	var row: Dictionary = (data.get("rewards", {}) as Dictionary).get("item", {})
	if row.is_empty():
		return null
	row = row.duplicate()
	if not row.has("item_level"):
		row["item_level"] = maxi(int(data.get("level", 1)), 1)
	return Item.from_dict(row)


static func get_quest_ids() -> Array[String]:
	_ensure()
	return _order


## Quest ids offered / turned in by the NPC with this display name, in definition order.
static func get_quests_for_giver(npc_name: String) -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for id in _order:
		if String(_quests[id].get("giver", "")) == npc_name:
			out.append(id)
	return out


## Who takes the finished quest: turn_in_to if set, else the giver.
static func turn_in_npc(quest_id: String) -> String:
	var data := get_quest_data(quest_id)
	return String(data.get("turn_in_to", data.get("giver", "")))


## Quest ids another NPC gave that are handed in to the NPC with this display name.
static func get_quests_turned_in_to(npc_name: String) -> Array[String]:
	_ensure()
	var out: Array[String] = []
	for id in _order:
		if String(_quests[id].get("turn_in_to", "")) == npc_name and String(_quests[id].get("giver", "")) != npc_name:
			out.append(id)
	return out


static func enemy_display_name(enemy_id: String) -> String:
	_ensure()
	return String(_enemy_names.get(enemy_id, enemy_id.capitalize()))
