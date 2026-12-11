class_name Achievements
extends RefCounted
## Achievements and titles (data/achievements.json): eight categories (Quests, Exploration, Combat, Dungeons,
## Professions, Collections, City Life, Feats of Strength), each achievement worth points, some granting a title.
## Criteria are read from the character's progress (met()), re-checked whenever it changes (Mmo; QuestLog.changed) --
## nothing has to remember to "award" them. Earning one: a toast (AchievementToast), a chat line, its title unlocked.
## Titles show beside your name on the player frame (title_text()) and are chosen in the achievements panel; a
## quartermaster's Exalted title (Reputation) is a title too.
## State: QuestLog.mmo.ach {id: unix time}, QuestLog.mmo.title (the one shown), QuestLog.mmo.titles {extra titles}.

const DATA := "res://data/achievements.json"
static var _data := {}
## Fired for every achievement earned (the toast listens).
static var earned_hook: Array[Callable] = []


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = v if v is Dictionary else {}
	return _data


static func all() -> Array:
	return data().get("achievements", [])


static func categories() -> Array:
	return data().get("categories", [])


static func entry(id: String) -> Dictionary:
	for e: Dictionary in all():
		if String(e.id) == id:
			return e
	return {}


static func in_category(cat: String) -> Array:
	return all().filter(func(e: Dictionary) -> bool: return String(e.category) == cat)


static func has(id: String) -> bool:
	return Mmo.section("ach").has(id)


static func earned_at(id: String) -> float:
	return float(Mmo.section("ach").get(id, 0.0))


static func earned_count(cat := "") -> int:
	var n := 0
	for e: Dictionary in all():
		if (cat == "" or String(e.category) == cat) and has(String(e.id)):
			n += 1
	return n


static func points(cat := "") -> int:
	var n := 0
	for e: Dictionary in all():
		if (cat == "" or String(e.category) == cat) and has(String(e.id)):
			n += int(e.get("points", 0))
	return n


static func total_points(cat := "") -> int:
	var n := 0
	for e: Dictionary in all():
		if cat == "" or String(e.category) == cat:
			n += int(e.get("points", 0))
	return n


## The most recently earned (newest first), up to `n`.
static func recent(n := 5) -> Array:
	var got := all().filter(func(e: Dictionary) -> bool: return has(String(e.id)))
	got.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return earned_at(String(a.id)) > earned_at(String(b.id)))
	return got.slice(0, n)


# ------------------------------------------------------------------ titles

## Every title unlocked (achievements' and bought ones), sorted.
static func titles() -> Array:
	var out: Array = []
	for e: Dictionary in all():
		if e.has("title") and has(String(e.id)):
			out.append(String(e.title))
	for t in Mmo.section("titles"):
		if not t in out:
			out.append(String(t))
	out.sort()
	return out


static func has_title(t: String) -> bool:
	return t in titles()


static func grant_title(t: String) -> void:
	Mmo.section("titles")[t] = Mmo.now()
	QuestLog.instance().notify.emit("New title unlocked: %s. Choose it in the Achievements window (I)." % t, "system")
	QuestLog.instance().mark_changed()


static func current_title() -> String:
	var t := String(QuestLog.instance().mmo.get("title", ""))
	return t if has_title(t) else ""


static func set_title(t: String) -> void:
	QuestLog.instance().mmo["title"] = t if (t == "" or has_title(t)) else ""
	QuestLog.instance().mark_changed()
	QuestLog.instance().stats_changed.emit()


## As shown beside the name: "Mawslayer", "Hero of Ashfall"; a "the ..." title reads "<the Angler>".
static func title_text() -> String:
	var t := current_title()
	return "<%s>" % t if t != "" else ""


# ------------------------------------------------------------------ checking

## Checks every achievement not yet earned; `announce` = toast + chat for new ones (false: a save migration).
static func check_all(announce := true) -> Array[String]:
	var got: Array[String] = []
	var ach := Mmo.section("ach")
	for pass_i in 2:                  # (a second pass for the meta ones: "earn N achievements", "three titles")
		for e: Dictionary in all():
			var id := String(e.id)
			if ach.has(id):
				continue
			if met(e.get("criteria", {})):
				ach[id] = Mmo.now()
				got.append(id)
	if got.is_empty():
		return got
	QuestLog.instance().mark_changed()
	if announce:
		_announce(got)
	return got


## Checks achievements [from, to) of the list (Mmo sweeps them PER_FRAME a frame after a change: a full check costs
## ~3 ms, too much for one frame). Returns the ids earned.
static func check_range(from: int, to: int, announce := true) -> Array[String]:
	var got: Array[String] = []
	var ach := Mmo.section("ach")
	var list := all()
	for i in range(from, mini(to, list.size())):
		var e: Dictionary = list[i]
		var id := String(e.id)
		if not ach.has(id) and met(e.get("criteria", {})):
			ach[id] = Mmo.now()
			got.append(id)
	if not got.is_empty():
		QuestLog.instance().mark_changed()
		if announce:
			_announce(got)
	return got


static func _announce(got: Array[String]) -> void:
	for id in got:
		var e := entry(id)
		QuestLog.instance().notify.emit("Achievement earned: %s (%d points)%s" % [String(e.name), int(e.get("points", 0)),
			(". Title unlocked: %s" % String(e.title)) if e.has("title") else ""], "achievement")
		for cb in earned_hook:
			if cb.is_valid():
				cb.call(e)


## Progress towards an achievement: Vector2(have, need) for counted ones, (0/1, 1) otherwise.
static func progress(e: Dictionary) -> Vector2:
	var c: Dictionary = e.get("criteria", {})
	var n := float(c.get("n", 1))
	var v := _value(c)
	if v < 0.0:
		return Vector2(1.0 if met(c) else 0.0, 1.0)
	return Vector2(minf(v, n), n)


static func met(c: Dictionary) -> bool:
	var ql := QuestLog.instance()
	match String(c.get("t", "")):
		"quest":
			return ql.get_state(String(c.id)) == QuestLog.STATE_TURNED_IN
		"quest_active":
			return ql.get_state(String(c.id)) != QuestLog.STATE_NOT_STARTED
		"discover":
			for k in c.get("keys", []):
				if not Secrets.is_discovered(String(k)):
					return false
			return true
		"discover_all":
			var keys := Secrets.discovery_keys(bool(c.get("city", false)))
			return not keys.is_empty() and Secrets.discovered_count(bool(c.get("city", false))) >= keys.size()
		"zone_complete":
			return ql.is_zone_complete()
		"flag":
			return bool(ql.flags.get(String(c.key), false))
		"flag_value":
			return String(ql.flags.get(String(c.key), "")) == String(c.value)
		"angling_max":
			return Angling.knows() and Angling.level() >= Angling.max_level()
		"fish_caught":
			return Angling.caught(String(c.id)) > 0
		"mount":
			return Mount.owned()
		"deathless":
			return ql.player_level() >= int(c.level) and Mmo.stat("deaths") == 0
		"kills_all":
			for t in c.get("types", []):
				if Mmo.stat("kills:" + String(t)) <= 0:
					return false
			return true
		"rep":
			return Reputation.rank_index(String(c.faction)) >= Reputation.rank_index_named(String(c.rank))
		"shops_all":
			return not shop_ids().is_empty() and shops_visited() >= shop_ids().size()
	var v := _value(c)
	return v >= 0.0 and v >= float(c.get("n", 1))


## A counted criterion's current value (-1: not a counted one).
static func _value(c: Dictionary) -> float:
	var ql := QuestLog.instance()
	match String(c.get("t", "")):
		"quests":
			return float(maxi(Mmo.stat("quests"), _turned_in("")))
		"quests_prefix":
			return float(_turned_in(String(c.prefix)))
		"level":
			return float(ql.player_level())
		"discover_count":
			return float(Secrets.discovered_count(bool(c.get("city", false))))
		"caches":
			return float(Secrets.caches_opened())
		"stat":
			return float(Mmo.stat(String(c.key)))
		"stat_any":
			var best := 0
			for k in c.get("keys", []):
				best += Mmo.stat(String(k))
			return float(best)
		"rep_count":
			var n := 0
			for f: String in Reputation.ids():
				if not bool(Reputation.info(f).get("hostile", false)) and Reputation.rank_index(f) >= Reputation.rank_index_named(String(c.rank)):
					n += 1
			return float(n)
		"prof_known":
			return float(Professions.majors_known().size())
		"prof_skill":
			var best := 0
			for id: String in Professions.ids():
				if Professions.knows(id):
					best = maxi(best, Professions.skill(id))
			return float(best)
		"recipes":
			return float((ql.professions.get("recipes", []) as Array).size())
		"angling":
			return float(Angling.level()) if Angling.knows() else 0.0
		"fish_log":
			return float(Angling.log_size())
		"echoes":
			return float(Secrets.echoes_found())
		"verses":
			return float(Secrets.verses_found())
		"heard_all":
			return float(_flags_with("heard:" + String(c.prefix)))
		"flag_prefix":
			return float(_flags_with(String(c.prefix)))
		"flag_count":
			return float(int(ql.flags.get(String(c.key), 0)))
		"flag_value_count":
			var n := 0
			for k: String in ql.flags:
				if k.begins_with(String(c.prefix)) and String(ql.flags[k]) == String(c.value):
					n += 1
			return float(n)
		"titles":
			return float(titles().size())
		"achievements":
			return float(earned_count())
		"credits":
			return float(ql.credits)
		"shops":
			return float(shops_visited())
		"bank_rows":
			return float(Bank.rows_bought())
	return -1.0


## Outpost-42's shops: every O42_ vendor in data/vendors.json.
static var _shop_ids: Array = []
static func shop_ids() -> Array:
	if _shop_ids.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(Vendor.DATA))
		_shop_ids = (v as Dictionary).keys().filter(func(k: String) -> bool: return k.begins_with("O42_")) if v is Dictionary else []
	return _shop_ids


## The shops you've visited (talked to their keeper: the "met:" flag every conversation sets).
static func shops_visited() -> int:
	var n := 0
	for id: String in shop_ids():
		if QuestLog.instance().flags.get("met:" + id, false):
			n += 1
	return n


static func _flags_with(prefix: String) -> int:
	var n := 0
	for k: String in QuestLog.instance().flags:
		if k.begins_with(prefix) and QuestLog.instance().flags[k]:
			n += 1
	return n


static func _turned_in(prefix: String) -> int:
	var ql := QuestLog.instance()
	var n := 0
	for id in QuestData.get_quest_ids():
		if (prefix == "" or id.begins_with(prefix)) and ql.get_state(id) == QuestLog.STATE_TURNED_IN:
			n += 1
	return n
