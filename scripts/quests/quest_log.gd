class_name QuestLog
extends Node
## Quest progress for the player (ported from the 2D project's quest_log.gd): not started / active / complete
## (objective met, ready to turn in) / turned in, per-quest progress, plus what the 2D build kept elsewhere and the
## 3D build doesn't have yet: XP and Credits counters (until the stat system is ported), a quest-item bag
## (kill_collect drops, deliveries) and small dialogue flags. It also owns the player's bags (`bags`, an Inventory:
## loot and quest reward items), equipped gear (`gear`, an Equipment), the ability bar layout per class
## (`bar_layouts`) and the player's class when it was changed in play (`player_class`, dev F9 switcher) so they're
## saved with the rest of the progress.
## Saved to SAVE_PATH as JSON after every change and loaded on first use.
## Access: QuestLog.instance() (created under /root on first use, works in tool runs too).

signal quest_state_changed(quest_id: String)
signal stats_changed
## The bags' contents changed (loot, rewards, used items).
signal inventory_changed
## Gear was equipped / unequipped (stats change).
signal equipment_changed
## reset() wiped all progress (new game): the player re-equips its starter weapon and reloads its bar.
signal progress_reset
## Short on-screen messages ("Quest accepted: ...", story lines) for the HUD feed.
signal notify(text: String, kind: String)
## A named location was discovered for the first time (Secrets.discover): the zone map reveals it.
signal discovered(key: String)
## Talent points were committed or reset, or a spec ability was trained (AbilitySystem reloads what it knows).
signal talents_changed
## Every quest of the zone is turned in (once per character): the HUD's "Zone complete" moment.
signal zone_completed(zone_name: String)
## Anything in the progress changed (fires with every queued save): achievements re-check (Mmo).
signal changed

const STATE_NOT_STARTED := 0
const STATE_ACTIVE := 1
const STATE_COMPLETE := 2
const STATE_TURNED_IN := 3
## 2: the general "Attack" ability joined every class's bar (slot 1; older bars shift right, see migrate_bar()).
## 3: Hollowfront's five rarity tiers replaced the six WoW rarities: items saved before store the old enum value
## (migrate_item_rarities()).
## 4: the XP table became Classic WoW's (data/classes.json xp_table): a save keeps its level and its progress into it,
## re-expressed in the new table (migrate_xp()).
## 7: The Underdeep (Batch 8b): the old "find the sealed tunnel" quest's id into_the_underdeep went to the dungeon's
## quest (kill The Maw); the tunnel quest is the_sealed_tunnel now and a save's progress on it moves across.
## 9: the MMO systems (Mmo: rested XP, reputation, achievements and titles, the mount, death state) in "mmo"; an old
## save gets its standing from the quests it turned in and the achievements it already earned (Mmo.migrate()).
const SAVE_VERSION := 9
## Systems the 3D build has; quests listing other requires_systems aren't offered.
const PORTED_SYSTEMS: Array[String] = []

## Override before first instance() (verify scripts use their own file).
static var save_path := "user://hollowfront3d_save.json"
## The day number daily quests (the Wanted Board's bounties) reset on: days since the Unix epoch (UTC), or this when
## >= 0 (tests).
static var day_override := -1
## The zone the quest log's quests belong to (all of data/quests.json today).
const ZONE_NAME := "The Ashen Reaches"
const ZONE_FLAG := "zone_complete:ashen_reaches"
static var _instance: QuestLog

var xp := 0.0
var credits := 0
## quest_id -> {"state": int, "progress": int}
var _quests: Dictionary = {}
## quest item name -> count
var quest_items: Dictionary = {}
## the player's bags
var bags := Inventory.new()
## the player's equipped gear
var gear := Equipment.new()
## class id -> ability names on bar slots 1-9 ("" = empty); no entry = the class's default bar
var bar_layouts: Dictionary = {}
## The player's class if it was switched in play (dev F9); "" = data/npc_roster.cfg [player] class.
var player_class := ""
## free-form persistent flags (e.g. "met:NPC_Pip")
var flags: Dictionary = {}
## class id -> its Talents (talents_for(); saved as node id -> rank)
var talents: Dictionary = {}
## class id -> spec ability names bought from a class trainer
var trained: Dictionary = {}
## Angling, the fishing proficiency (Angling: {"known", "level", "xp", "log": {catch id: count}}).
var angling: Dictionary = {}
## Professions (Professions: {"known": {id: {"skill", "rank"}}, "recipes": [recipe ids]}).
var professions: Dictionary = {}
## The MMO systems' per-character state (Mmo: rested, rep, ach, title, stats, mount, death).
var mmo: Dictionary = {}
var _save_queued := false
## wants_collect()'s answers (cleared whenever a quest's state or progress changes).
var _want_cache := {}


static func instance() -> QuestLog:
	if _instance == null or not is_instance_valid(_instance):
		_instance = QuestLog.new()
		_instance.name = "QuestLog"
		_instance.bags.changed.connect(_instance._on_bags_changed)
		_instance.gear.changed.connect(_instance._on_gear_changed)
		_instance.load_game()
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
		Mmo.instance()
	return _instance


# ------------------------------------------------------------------ state queries (as 2D)

func get_state(quest_id: String) -> int:
	return int(_quests.get(quest_id, {}).get("state", STATE_NOT_STARTED))


func get_progress(quest_id: String) -> int:
	return int(_quests.get(quest_id, {}).get("progress", 0))


## Today's day number (daily quests reset when it changes).
static func today() -> int:
	return day_override if day_override >= 0 else int(Time.get_unix_time_from_system() / 86400.0)


## The player's level (from the XP total).
func player_level() -> int:
	return PlayerStats.level_for_xp(xp)


## A daily quest turned in on an earlier day: offered again.
func is_reset_due(quest_id: String) -> bool:
	var data := QuestData.get_quest_data(quest_id)
	return String(data.get("reset", "")) == "daily" and get_state(quest_id) == STATE_TURNED_IN \
		and int(_quests.get(quest_id, {}).get("day", -1)) < today()


## Not started (or a daily quest whose day has turned), prerequisite (if any) turned in, the player at its min_level,
## and every system it needs exists in this build.
func is_available(quest_id: String) -> bool:
	if get_state(quest_id) != STATE_NOT_STARTED and not is_reset_due(quest_id):
		return false
	var data := QuestData.get_quest_data(quest_id)
	if player_level() < int(data.get("min_level", 1)):
		return false
	if Angling.level() < int(data.get("min_angling", 0)) or (data.has("min_angling") and not Angling.knows()):
		return false                      # (Pip's legendary line: an Angling level, not a character level)
	for system in data.get("requires_systems", []):
		if not PORTED_SYSTEMS.has(String(system)):
			return false
	var prerequisite := String(data.get("prerequisite", ""))
	return prerequisite.is_empty() or get_state(prerequisite) == STATE_TURNED_IN


## "ready" (something to turn in), "available" (something to accept) or "none" for the NPC with this name.
func get_giver_marker(npc_name: String) -> String:
	var has_available := false
	for quest_id in QuestData.get_quests_turned_in_to(npc_name):
		if get_state(quest_id) == STATE_COMPLETE:
			return "ready"
	for quest_id in QuestData.get_quests_for_giver(npc_name):
		if get_state(quest_id) == STATE_COMPLETE and QuestData.turn_in_npc(quest_id) == npc_name:
			return "ready"
		if is_available(quest_id):
			has_available = true
	return "available" if has_available else "none"


func get_tracked_quest_ids() -> Array[String]:
	var out: Array[String] = []
	for quest_id in QuestData.get_quest_ids():
		var s := get_state(quest_id)
		if s == STATE_ACTIVE or s == STATE_COMPLETE:
			out.append(quest_id)
	return out


func get_objective_text(quest_id: String) -> String:
	var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
	var obj_type := String(objective.get("type", ""))
	var progress := get_progress(quest_id)
	match obj_type:
		"kill", "kill_collect":
			var required := int(objective.get("count", 1))
			if progress >= required and obj_type == "kill_collect":
				return String(objective.get("complete_text", "Return to the quest giver."))
			var label := String(objective.get("objective_label", ""))
			if label.is_empty():
				label = "%ss destroyed" % QuestData.enemy_display_name(String(objective.get("target", "")))
			return "%s: %d/%d" % [label, mini(progress, required), required]
		"collect":
			var required := int(objective.get("count", 1))
			return "%s: %d/%d" % [objective.get("objective_label", "Items collected"), mini(progress, required), required]
		"secret":
			var required := int(objective.get("count", 1))
			return "%s: %d/%d" % [objective.get("objective_label", "Found"), mini(progress, required), required]
		"catch":
			if progress >= int(objective.get("count", 1)):
				return String(objective.get("complete_text", "Return to the quest giver."))
			return String(objective.get("label", "Catch it."))
		"location", "talk":
			if progress >= 1:
				return String(objective.get("complete_text", "Return to the quest giver."))
			return String(objective.get("label", "Reach the marked location." if obj_type == "location"
					else "Speak to %s." % objective.get("npc", "them")))
		"deliver":
			if progress >= 1:
				return String(objective.get("complete_text", "Return to the quest giver."))
			var item := String(objective.get("item", "item"))
			var need := int(objective.get("count", 1))
			var have := int(quest_items.get(item, 0))
			return "%s (%d/%d carried)" % [objective.get("label", "Deliver %s to %s." % [item, objective.get("npc", "them")]),
					mini(have, need), need]
		_:
			return ""


## Where the map should point for a tracked quest: {"location": <QuestTrigger3D id>} while the objective is out in the
## world (a location objective's id, or the quest's "poi" -- the zone point of interest its kills / pickups are at),
## {"npc": <giver display_name>} once it's ready to turn in, or {} when there's nothing to mark.
func get_objective_target(quest_id: String) -> Dictionary:
	var data := QuestData.get_quest_data(quest_id)
	var objective: Dictionary = data.get("objective", {})
	match get_state(quest_id):
		STATE_ACTIVE:
			if String(objective.get("type", "")) == "location":
				return {"location": String(objective.get("id", ""))}
			if not String(data.get("poi", "")).is_empty():
				return {"location": String(data["poi"])}
		STATE_COMPLETE:
			if not QuestData.turn_in_npc(quest_id).is_empty():
				return {"npc": QuestData.turn_in_npc(quest_id)}
	return {}


## Active quests whose objective is at zone point of interest `poi` (its "poi" field).
func get_quests_at_poi(poi: String) -> Array[String]:
	var out: Array[String] = []
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) == STATE_ACTIVE and String(QuestData.get_quest_data(quest_id).get("poi", "")) == poi:
			out.append(quest_id)
	return out


# ------------------------------------------------------------------ actions

## Accepts `quest_id`. Objective-less quests complete and turn in immediately (as 2D).
func accept_quest(quest_id: String) -> void:
	var data := QuestData.get_quest_data(quest_id)
	var objective: Dictionary = data.get("objective", {})
	notify.emit("Quest accepted: %s" % data.get("title", quest_id), "system")
	var give: Dictionary = objective.get("give_on_accept", {})
	if not give.is_empty():
		_add_item(String(give.get("item", "")), int(give.get("count", 1)))
	if String(objective.get("type", "none")) == "none":
		_set_state(quest_id, STATE_COMPLETE, 0)
		turn_in(quest_id)
	elif String(objective.get("type", "")) == "secret":
		# what was already found counts (Kassius' verses read before he asked)
		var have := _secrets_found(String(objective.get("kind", "")))
		var need := int(objective.get("count", 1))
		_set_state(quest_id, STATE_COMPLETE if have >= need else STATE_ACTIVE, mini(have, need))
		if have >= need:
			_objective_done(quest_id)
	else:
		_set_state(quest_id, STATE_ACTIVE, 0)


## Grants rewards and marks the quest turned in (no-op unless complete).
func turn_in(quest_id: String) -> void:
	if get_state(quest_id) != STATE_COMPLETE:
		return
	var data := QuestData.get_quest_data(quest_id)
	var objective: Dictionary = data.get("objective", {})
	var carried := quest_item_of(quest_id)            # (the items it had you gather or loot: handed over)
	if carried != "" and String(objective.get("type", "")) in ["kill_collect", "collect"]:
		_take_item(carried, int(objective.get("count", 1)))
	var rewards: Dictionary = data.get("rewards", {})
	var parts: Array[String] = []
	var gained_xp := float(rewards.get("xp", 0.0))
	if gained_xp > 0.0:
		xp += gained_xp
		parts.append("+%.0f XP" % gained_xp)
	var gained_credits := int(rewards.get("credits", 0))
	if gained_credits > 0:
		credits += gained_credits
		parts.append("+%d Credits" % gained_credits)
	var reward := QuestData.reward_item(quest_id)
	if reward:
		if bags.add_item(reward):
			parts.append(reward.item_name)
		else:
			notify.emit("Your bags are full: %s is lost." % reward.item_name, "system")
	Reputation.on_quest(quest_id)
	Mmo.count("quests")
	if gained_xp > 0.0 or gained_credits > 0:
		stats_changed.emit()
	notify.emit("Quest complete: %s%s" % [data.get("title", quest_id), (" (" + ", ".join(parts) + ")") if parts else ""], "system")
	if data.has("turn_in_note"):                     # (a stub: "Travel to Outpost-42: coming soon.")
		notify.emit(String(data.turn_in_note), "story")
	if String(data.get("reset", "")) == "daily":
		_set_state(quest_id, STATE_TURNED_IN, 0)
		_quests[quest_id]["day"] = today()        # offered again tomorrow (is_reset_due)
	elif data.get("repeatable", false):
		_set_state(quest_id, STATE_NOT_STARTED, 0)
	else:
		_set_state(quest_id, STATE_TURNED_IN, get_progress(quest_id))
		_check_zone_complete()
	for next_id in QuestData.get_quest_ids():          # a follow-up that comes over the radio (auto_accept)
		var next := QuestData.get_quest_data(next_id)
		if String(next.get("prerequisite", "")) == quest_id and next.get("auto_accept", false) and is_available(next_id):
			for line in next.get("dialogue", {}).get("available", []):
				notify.emit(String(line), "story")
			accept_quest(next_id)


## XP / Credits from outside quests (kills, looting). Counters until the stat system is ported.
func grant(gained_xp: float, gained_credits: int) -> void:
	xp += gained_xp
	credits += gained_credits
	stats_changed.emit()
	_queue_save()


## Drops an active quest (quest log ABANDON); the items it had you gather, loot or carry go with it.
func abandon(quest_id: String) -> void:
	var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
	for item_name in [quest_item_of(quest_id), String(objective.get("give_on_accept", {}).get("item", ""))]:
		if item_name != "" and quest_items.has(item_name):
			quest_items.erase(item_name)
			inventory_changed.emit()
	_quests.erase(quest_id)
	_want_cache.clear()
	quest_state_changed.emit(quest_id)
	_queue_save()


## An enemy of `enemy_type` died (at `at`). "*_drone" kills also count for "any_drone" targets (2D enemy.gd did this),
## and "cinder_*" kills (the Cinder Rats, Vex included) for "any_cinder_rat". An objective with an `area` (a
## data/leveling.json area) only counts kills inside that area (a little beyond its circle; Vector3.INF: no position,
## always counts).
func record_kill(enemy_type: String, at := Vector3.INF) -> void:
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		var obj_type := String(objective.get("type", ""))
		var target := String(objective.get("target", ""))
		if obj_type != "kill":
			continue                      # (kill_collect: the kill drops the item -- quest_drops() -- looting it counts)
		if target != enemy_type and not (target == "any_drone" and enemy_type.ends_with("_drone")) \
				and not (target == "any_cinder_rat" and enemy_type.begins_with("cinder_")):
			continue
		if not in_objective_area(objective, at):
			continue
		var required := int(objective.get("count", 1))
		var progress := mini(get_progress(quest_id) + 1, required)
		var done := progress >= required
		_set_state(quest_id, STATE_COMPLETE if done else STATE_ACTIVE, progress)
		if done:
			_objective_done(quest_id)


## The quest items a kill of `enemy_type` at `at` drops (item names): one for every active kill_collect objective it
## counts for (target, any_drone / any_cinder_rat, area) that still needs items. They go into the corpse's loot
## (EnemyDrone) and count when looted (loot_quest_item()).
func quest_drops(enemy_type: String, at := Vector3.INF) -> Array[String]:
	var out: Array[String] = []
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) != "kill_collect":
			continue
		var target := String(objective.get("target", ""))
		if target != enemy_type and not (target == "any_drone" and enemy_type.ends_with("_drone")) \
				and not (target == "any_cinder_rat" and enemy_type.begins_with("cinder_")):
			continue
		if not in_objective_area(objective, at) or get_progress(quest_id) >= int(objective.get("count", 1)):
			continue
		out.append(String(objective.get("item", {}).get("item_name", "")))
	return out


## A quest item was looted (a corpse's drop): it goes to the quest items and counts for the kill_collect objective
## that wants it. False when no active quest wants it any more (it's left where it was).
func loot_quest_item(item_name: String) -> bool:
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) != "kill_collect" or String(objective.get("item", {}).get("item_name", "")) != item_name:
			continue
		var required := int(objective.get("count", 1))
		if get_progress(quest_id) >= required:
			continue
		_add_item(item_name, 1)
		var progress := get_progress(quest_id) + 1
		_set_state(quest_id, STATE_COMPLETE if progress >= required else STATE_ACTIVE, progress)
		if progress >= required:
			_objective_done(quest_id)
		return true
	return false


## The quest item `quest_id` has you gather or loot (its name; "" if none): a kill_collect's item, a collect's item.
func quest_item_of(quest_id: String) -> String:
	var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
	match String(objective.get("type", "")):
		"kill_collect":
			return String(objective.get("item", {}).get("item_name", ""))
		"collect":
			var qi := QuestItems.for_collect(String(objective.get("target", "")))
			return QuestItems.item_name(qi) if qi != "" and QuestItems.gives_item(qi) else ""
		"deliver":
			return String(objective.get("item", ""))
	return ""


## The player entered a QuestTrigger3D tagged `location_id`.
func record_location(location_id: String) -> void:
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) != "location" or String(objective.get("id", "")) != location_id:
			continue
		_set_state(quest_id, STATE_COMPLETE, 1)
		for line in objective.get("story_lines", []):
			notify.emit(String(line), "story")
		_objective_done(quest_id)


## Does an active quest still want `collect_type` gathered (a collect objective not met yet)? Cached per type until a
## quest's state or progress changes (every Gatherable asks each frame).
func wants_collect(collect_type: String) -> bool:
	if _want_cache.has(collect_type):
		return _want_cache[collect_type]
	var want := false
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) == "collect" and String(objective.get("target", "")) == collect_type 				and get_progress(quest_id) < int(objective.get("count", 1)):
			want = true
			break
	_want_cache[collect_type] = want
	return want


## The player gathered a Gatherable of `collect_type` (or read Vex's ledger). Returns true if any quest wanted it.
func record_collect(collect_type: String) -> bool:
	var wanted := false
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		match String(objective.get("type", "")):
			"collect":
				if String(objective.get("target", "")) != collect_type:
					continue
				wanted = true
				var qi := QuestItems.for_collect(collect_type)
				if qi != "" and QuestItems.gives_item(qi):
					_add_item(QuestItems.item_name(qi), 1)
				var required := int(objective.get("count", 1))
				var progress := mini(get_progress(quest_id) + 1, required)
				_set_state(quest_id, STATE_COMPLETE if progress >= required else STATE_ACTIVE, progress)
				if progress >= required:
					for line in objective.get("story_lines", []):
						notify.emit(String(line), "story")
					_objective_done(quest_id)
			"deliver":
				if String(objective.get("item", "")) == collect_type:
					wanted = true
					_add_item(collect_type, 1)
					quest_state_changed.emit(quest_id)
	return wanted


## A catch was landed at a FishingSpot (Angling.land): "catch" objectives for that catch id count it.
func record_fish(catch_id: String) -> void:
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) != "catch" or String(objective.get("target", "")) != catch_id:
			continue
		var need := int(objective.get("count", 1))
		var have := mini(get_progress(quest_id) + 1, need)
		_set_state(quest_id, STATE_COMPLETE if have >= need else STATE_ACTIVE, have)
		if have >= need:
			_objective_done(quest_id)
	_queue_save()


## A secret of `kind` was found (Secrets: "verse" for Kassius' verses): "secret" objectives count it.
func record_secret(kind: String) -> void:
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("type", "")) != "secret" or String(objective.get("kind", "")) != kind:
			continue
		var need := int(objective.get("count", 1))
		var have := mini(_secrets_found(kind), need)
		_set_state(quest_id, STATE_COMPLETE if have >= need else STATE_ACTIVE, have)
		if have >= need:
			_objective_done(quest_id)


func _secrets_found(kind: String) -> int:
	match kind:
		"verse":
			return Secrets.verses_found()
		"echo":
			return Secrets.echoes_found()
	return 0


## Does a kill at `at` count for `objective` (its optional area)?
static func in_objective_area(objective: Dictionary, at: Vector3) -> bool:
	var area := String(objective.get("area", ""))
	if area == "" or at == Vector3.INF:
		return true
	var c := Leveling.centre(area)
	return Vector2(at.x - c.x, at.z - c.z).length() <= Leveling.radius(area) * 1.25 + 8.0


## The zone's quests: every quest that isn't repeatable and that this build can offer (requires_systems).
func zone_quest_ids() -> Array[String]:
	var out: Array[String] = []
	for quest_id in QuestData.get_quest_ids():
		var data := QuestData.get_quest_data(quest_id)
		if data.get("repeatable", false) or data.has("dungeon") or data.has("min_angling"):
			continue                          # (a dungeon's quests and Pip's Angling line aren't the zone's)
		var ok := true
		for system in data.get("requires_systems", []):
			ok = ok and PORTED_SYSTEMS.has(String(system))
		if ok:
			out.append(quest_id)
	return out


## [turned in, total] of the zone's quests.
func zone_progress() -> Vector2i:
	var ids := zone_quest_ids()
	return Vector2i(ids.filter(func(id: String) -> bool: return get_state(id) == STATE_TURNED_IN).size(), ids.size())


func is_zone_complete() -> bool:
	var p := zone_progress()
	return p.y > 0 and p.x == p.y


func _check_zone_complete() -> void:
	if flags.has(ZONE_FLAG) or not is_zone_complete():
		return
	set_flag(ZONE_FLAG)
	notify.emit("Zone complete: %s. Every story told, every debt paid." % ZONE_NAME, "story")
	zone_completed.emit(ZONE_NAME)


## The player started talking to the NPC with this display name. Completes "talk" objectives aimed at them and
## hands over "deliver" items they're owed. Returns lines for the dialogue to show first.
func record_talk(npc_name: String) -> Array[String]:
	var lines: Array[String] = []
	for quest_id in QuestData.get_quest_ids():
		if get_state(quest_id) != STATE_ACTIVE:
			continue
		var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if String(objective.get("npc", "")) != npc_name:
			continue
		match String(objective.get("type", "")):
			"talk":
				for l in objective.get("lines", []):
					lines.append(String(l))
				_set_state(quest_id, STATE_COMPLETE, 1)
				_objective_done(quest_id)
			"deliver":
				var item := String(objective.get("item", ""))
				var need := int(objective.get("count", 1))
				if int(quest_items.get(item, 0)) >= need:
					_take_item(item, need)
					lines.append("(You hand over %s%s.)" % [item, " x%d" % need if need > 1 else ""])
					_set_state(quest_id, STATE_COMPLETE, 1)
					_objective_done(quest_id)
	return lines


# ------------------------------------------------------------------ save / load

func to_save_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "quests": _quests.duplicate(true), "quest_items": quest_items.duplicate(),
		"inventory": bags.to_list(), "bags_equipped": bags.bags_to_list(), "equipped": gear.to_dict(), "bar_layouts": bar_layouts.duplicate(true), "player_class": player_class, "xp": xp, "credits": credits, "flags": flags.duplicate(),
		"talents": _talents_dict(), "trained": trained.duplicate(true), "angling": angling.duplicate(true),
		"professions": professions.duplicate(true), "mmo": mmo.duplicate(true)}


func apply_save_dict(data: Dictionary) -> void:
	_want_cache.clear()
	if int(data.get("version", 1)) < 3:
		data = migrate_item_rarities(data)
	_quests = {}
	for id in data.get("quests", {}):
		var q: Dictionary = data["quests"][id]
		_quests[String(id)] = {"state": int(q.get("state", 0)), "progress": int(q.get("progress", 0))}
		if q.has("day"):
			_quests[String(id)]["day"] = int(q["day"])
	if int(data.get("version", 1)) < 7 and _quests.has("into_the_underdeep"):
		_quests["the_sealed_tunnel"] = _quests["into_the_underdeep"]
		_quests.erase("into_the_underdeep")
	quest_items = {}
	for k in data.get("quest_items", {}):
		quest_items[String(k)] = int(data["quest_items"][k])
	bags.from_list(data.get("inventory", []))
	bags.bags_from_list(data.get("bags_equipped", []))
	gear.from_dict(data.get("equipped", {}))
	player_class = String(data.get("player_class", ""))
	bar_layouts = data.get("bar_layouts", {}).duplicate(true)
	if data.get("bar_layout") is Array and bar_layouts.is_empty():     # saves from before per-class layouts
		bar_layouts[player_class if player_class != "" else "operator"] = data["bar_layout"].duplicate()
	if int(data.get("version", 1)) < 2:
		for c in bar_layouts:
			bar_layouts[c] = migrate_bar(bar_layouts[c])
	for it in data.get("pending_items", []):        # saves from before the inventory port: rewards move into the bags
		if it is Dictionary:
			bags.add_item(Item.from_dict(it))
	xp = float(data.get("xp", 0.0))
	if int(data.get("version", 1)) < 4:
		xp = migrate_xp(xp)
	if int(data.get("version", 1)) < 5:
		xp = migrate_level_cap(xp)
	talents.clear()
	var td: Dictionary = data.get("talents", {})
	for c in td:
		talents_for(String(c)).from_dict(td[c])
	trained = data.get("trained", {}).duplicate(true)
	if int(data.get("version", 1)) < 6:
		migrate_trainer_kit(PlayerStats.level_for_xp(xp))
	credits = int(data.get("credits", 0))
	flags = data.get("flags", {}).duplicate()
	angling = (data.get("angling", {}) as Dictionary).duplicate(true)
	professions = (data.get("professions", {}) as Dictionary).duplicate(true)
	mmo = (data.get("mmo", {}) as Dictionary).duplicate(true) if data.get("mmo") is Dictionary else {}
	Mmo.migrate(self, int(data.get("version", 1)))
	Rested.on_load()
	# version 8: every piece of gear has an item level and a required level (Item.from_dict gave the old ones theirs);
	# anything worn above the character's level comes off into the bags
	var moved := gear.unequip_over_level(bags, PlayerStats.level_for_xp(xp))
	for it in moved:
		notify.emit("%s needs level %d: it's back in your bags." % [it.item_name, it.required_level()], "system")
	stats_changed.emit()


func save_game() -> void:
	_save_queued = false
	Rested.stamp()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_error("QuestLog: can't write %s (%s)" % [save_path, error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify(to_save_dict(), "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(save_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if parsed is Dictionary:
		apply_save_dict(parsed)
	else:
		push_warning("QuestLog: ignoring unreadable save %s" % save_path)


## Switches to another save file (a character's, CharacterStore.play()): the in-memory progress is replaced by that
## file's (empty if it doesn't exist yet); nothing is written or deleted.
func use_save(path: String) -> void:
	save_path = path
	_want_cache.clear()
	_quests.clear()
	quest_items.clear()
	bags.reset_slots()
	for slot in gear.slots:
		gear.slots[slot] = null
	bar_layouts.clear()
	player_class = ""
	flags.clear()
	talents.clear()
	trained.clear()
	angling.clear()
	professions.clear()
	mmo.clear()
	xp = 0.0
	credits = 0
	load_game()
	stats_changed.emit()
	inventory_changed.emit()
	equipment_changed.emit()
	quest_state_changed.emit("")


## Clears all progress (new game) and deletes the save file.
func reset() -> void:
	_quests.clear()
	_want_cache.clear()
	quest_items.clear()
	bags.reset_slots()            # (not bags.clear() / gear.clear(): those queue a save of the file being deleted)
	for slot in gear.slots:
		gear.slots[slot] = null
	bar_layouts.clear()
	player_class = ""
	flags.clear()
	talents.clear()
	trained.clear()
	angling.clear()
	professions.clear()
	mmo.clear()
	xp = 0.0
	credits = 0
	talents_changed.emit()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	stats_changed.emit()
	inventory_changed.emit()
	equipment_changed.emit()
	quest_state_changed.emit("")
	progress_reset.emit()


## Something outside QuestLog changed its state (QuestLog.mmo): saved with the rest at the end of the frame.
func mark_changed() -> void:
	_queue_save()


func set_flag(key: String, value: Variant = true) -> void:
	flags[key] = value
	_queue_save()


## Dev only (debug builds): F8 counts one kill for every active kill objective, to test kill quests until
## combat is ported.
func _unhandled_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F8:
		for quest_id in get_tracked_quest_ids():
			var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
			if get_state(quest_id) == STATE_ACTIVE and String(objective.get("type", "")) in ["kill", "kill_collect"]:
				var target := String(objective.get("target", ""))
				if String(objective.type) == "kill_collect":
					loot_quest_item(quest_item_of(quest_id))
				else:
					record_kill("sentry_drone" if target == "any_drone" else ("cinder_scavenger" if target == "any_cinder_rat" else target))
				notify.emit("[dev] counted a %s kill" % target, "story")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _save_queued:
			save_game()


# ------------------------------------------------------------------ internals

func _set_state(quest_id: String, state: int, progress: int) -> void:
	_quests[quest_id] = {"state": state, "progress": progress}
	_want_cache.clear()
	quest_state_changed.emit(quest_id)
	_queue_save()


func _objective_done(quest_id: String) -> void:
	var data := QuestData.get_quest_data(quest_id)
	notify.emit("Objective complete: %s" % data.get("title", quest_id), "system")
	if data.get("auto_turn_in", false):              # handed in over the radio the moment it's done
		for line in data.get("dialogue", {}).get("ready", []):
			notify.emit(String(line), "story")
		turn_in(quest_id)


func _add_item(item_name: String, count: int) -> void:
	if item_name.is_empty():
		return
	quest_items[item_name] = int(quest_items.get(item_name, 0)) + count
	inventory_changed.emit()              # (the bags' quest row)
	_queue_save()


## Takes quest items (the Tank Wraith eats the Writhing Bait).
func take_quest_item(item_name: String, count: int) -> void:
	_take_item(item_name, count)


func _take_item(item_name: String, count: int) -> void:
	var left := int(quest_items.get(item_name, 0)) - count
	if left > 0:
		quest_items[item_name] = left
	else:
		quest_items.erase(item_name)
	inventory_changed.emit()
	_queue_save()


## Total XP from a save before version 4 (the 100 x L x (1 + (L-1)^2 / 600) curve) re-expressed in the new XP table:
## the same level, the same fraction of the way to the next.
static func migrate_xp(old_xp: float) -> float:
	var lvl := 1
	var rest := old_xp
	while lvl < PlayerStats.max_level() and rest >= PlayerStats.legacy_xp_to_next(lvl):
		rest -= PlayerStats.legacy_xp_to_next(lvl)
		lvl += 1
	var frac := rest / PlayerStats.legacy_xp_to_next(lvl) if lvl < PlayerStats.max_level() else 0.0
	return PlayerStats.xp_for_level(lvl) + floorf(frac * PlayerStats.xp_to_next(lvl))


## A save from before the five tiers (version < 3) with every item's rarity rewritten: the old enum value (Poor 0 ..
## Legendary 5) or old name becomes its tier (Poor / Common -> Standard-Issue, Uncommon -> Field-Tested, Rare ->
## Reclaimed, Epic -> Prototype, Legendary -> Relic).
static func migrate_item_rarities(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	var fix := func(it: Variant) -> void:
		if it is Dictionary and it.has("rarity"):
			var r: Variant = it.rarity
			if r is String or r is StringName:
				it.rarity = Item.RARITY_IDS[Item.rarity_from(r)]
			else:
				it.rarity = Item.RARITY_IDS[Item.LEGACY_RARITY_VALUES[clampi(int(r), 0, Item.LEGACY_RARITY_VALUES.size() - 1)]]
	for it in out.get("inventory", []):
		fix.call(it)
	for it in out.get("pending_items", []):
		fix.call(it)
	for k in out.get("equipped", {}):
		fix.call(out.equipped[k])
	return out


## A version-1 bar (no Attack ability yet) with Attack in slot 1 and the rest shifted right up to the first empty
## slot, so nothing falls off; a bar with no empty slot keeps its layout (Attack stays in the spellbook).
static func migrate_bar(names: Array) -> Array:
	if names.has("Attack"):
		return names.duplicate()
	var out := names.duplicate()
	out.resize(maxi(out.size(), AbilitySystem.SLOT_COUNT))
	for i in out.size():
		if out[i] == null:
			out[i] = ""
	var gap := out.find("")
	if gap < 0:
		return names.duplicate()
	out.remove_at(gap)
	out.insert(0, "Attack")
	return out


## Saves from before the level-40 cap (version < 5): XP past level 40 is dropped, so the character is level 40 with
## an empty bar, not stuck partway to a level that no longer exists.
static func migrate_level_cap(old_xp: float) -> float:
	return minf(old_xp, PlayerStats.xp_for_level(PlayerStats.max_level()))


# ------------------------------------------------------------------ talents and trained spec abilities

func talents_for(class_id: String) -> Talents:
	if not talents.has(class_id):
		talents[class_id] = Talents.new(class_id)
	return talents[class_id]


func _talents_dict() -> Dictionary:
	var out := {}
	for c in talents:
		if not (talents[c] as Talents).ranks.is_empty():
			out[c] = (talents[c] as Talents).to_dict()
	return out


## Commits a previewed talent state (the talent window's Confirm). False if it isn't valid or spends points the
## character doesn't have.
func commit_talents(class_id: String, preview: Talents, level: int) -> bool:
	if not preview.is_valid() or preview.spent() > Talents.points_for_level(level):
		return false
	var t := talents_for(class_id)
	for id in t.ranks:
		if preview.rank(id) < t.rank(id):
			return false                  # (points only come back with a respec)
	t.ranks = preview.ranks.duplicate()
	t._dirty = true
	talents_changed.emit()
	stats_changed.emit()
	_queue_save()
	return true


## Resets the class's talents at its trainer for Talents.respec_cost(level) Credits. False if it can't be paid.
func respec(class_id: String, level: int) -> bool:
	var cost := Talents.respec_cost(level)
	if talents_for(class_id).spent() == 0 or credits < cost:
		return false
	credits -= cost
	talents_for(class_id).reset()
	talents_changed.emit()
	stats_changed.emit()
	notify.emit("Your talents are reset (%d Credits)." % cost, "system")
	_queue_save()
	return true


## `ability_name` is a rank key for ranks past the first (Ability.train_key(): "Crush (Rank 2)").
func has_trained(class_id: String, ability_name: String) -> bool:
	return Array(trained.get(class_id, [])).has(ability_name)


## Does the character know this class ability (rank)? Level-1 first ranks from the start, the rest once trained.
## (Spec abilities: AbilitySystem._known_for().)
func knows(class_id: String, a: Ability) -> bool:
	return a.is_free() or has_trained(class_id, a.train_key())


## Buys an ability or rank from a trainer (`ability_name`: its train key). The caller checks level, spec and price
## (TrainerWindow.train_problem()).
func train(class_id: String, ability_name: String, cost: int) -> bool:
	if credits < cost or has_trained(class_id, ability_name):
		return false
	credits -= cost
	var list: Array = trained.get(class_id, [])
	list.append(ability_name)
	trained[class_id] = list
	talents_changed.emit()
	stats_changed.emit()
	notify.emit("You learn %s." % ability_name, "system")
	_queue_save()
	return true


## Every class ability and rank up to `level` marked trained, free (tests and tools: a character who has kept up with
## the trainer; spec abilities with with_specs).
func train_class_kit(class_id: String, level: int, with_specs := false) -> void:
	var list: Array = trained.get(class_id, [])
	var ps := PlayerStats.new(class_id)
	var all := ps.class_abilities()
	if with_specs:
		all.append_array(ps.spec_abilities().filter(func(a: Ability) -> bool: return a.source == "trainer"))
	for a: Ability in all:
		if not a.is_free() and a.unlock_level <= level and not list.has(a.train_key()):
			list.append(a.train_key())
	trained[class_id] = list
	talents_changed.emit()


## The class abilities a character had by level before trainers taught them (save version < 6): kept, as trained.
const LEGACY_UNLOCKS := {"soldier": {"Shockwave": 7}, "corpsman": {"Triage": 3, "Regen Field": 5, "Adrenal Boost": 7},
	"operator": {"Holo-Decoy": 1, "Hotshot": 3, "Target Acquired": 5, "Rimeshot": 7}}


func migrate_trainer_kit(level: int) -> void:
	for c: String in LEGACY_UNLOCKS:
		var list: Array = trained.get(c, [])
		for n: String in LEGACY_UNLOCKS[c]:
			if level >= int(LEGACY_UNLOCKS[c][n]) and not list.has(n):
				list.append(n)
		if not list.is_empty():
			trained[c] = list


func bar_layout_for(class_id: String) -> Array:
	return bar_layouts.get(class_id, [])


func set_bar_layout(class_id: String, names: Array) -> void:
	bar_layouts[class_id] = names.duplicate()
	_queue_save()


func set_player_class(class_id: String) -> void:
	player_class = class_id
	_queue_save()


func _on_gear_changed() -> void:
	equipment_changed.emit()
	_queue_save()


func _on_bags_changed() -> void:
	inventory_changed.emit()
	_queue_save()


## Saves once at the end of the frame however many changes happened.
func _queue_save() -> void:
	changed.emit()
	if _save_queued:
		return
	_save_queued = true
	save_game.call_deferred()
