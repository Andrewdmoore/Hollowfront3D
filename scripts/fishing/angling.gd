class_name Angling
extends RefCounted
## Angling, the fishing proficiency (ported from the 2D project's PlayerData fishing fields, fishing_panel.gd and
## catch_database.gd; data in data/fishing.json). Pip teaches it and gifts the Rusty Fishing Rod (teach()); a rod in
## the Tool slot (a gear catalog item with an "angling" entry: its bonuses) lets you fish at his pool (FishingSpot).
## The state lives in the save, QuestLog.angling: {"known", "level", "xp", "log": {catch id: count}}.
##   roll()          a catch for the player's level (weights shift with level, as 2D), the rod's rare bonus on top
##   land(entry)     a landed catch: into the bags (a fish, salvage, a lore find, junk), its XP, the log -- or, for the
##                   Tank Wraith, the she_rises quest's objective (the bait goes); returns what happened, for the HUD
##   zone_size()     the minigame's catch zone for the player's level and rod
##   cook_all()      Tamsin cooks every raw fish in the bags into its dish (data dishes)

const PATH := "res://data/fishing.json"
const WRAITH := "tank_wraith"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
		if _data.is_empty():
			push_error("Angling: can't parse " + PATH)
	return _data


static func _state() -> Dictionary:
	return QuestLog.instance().angling


static func knows() -> bool:
	return bool(_state().get("known", false))


static func level() -> int:
	return int(_state().get("level", 1))


static func xp() -> float:
	return float(_state().get("xp", 0.0))


static func max_level() -> int:
	return int(data().get("max_level", 25))


## XP to go from `lvl` to the next (2D: 25 + 15 x level).
static func threshold(lvl := -1) -> float:
	var l := level() if lvl < 0 else lvl
	return float(data().get("level_base", 25.0)) + float(data().get("level_step", 15.0)) * l


## Adds Angling XP; returns the levels gained (each announced). Nothing past max_level.
static func gain_xp(amount: float) -> int:
	var st := _state()
	var lvl := level()
	var cur := xp() + amount
	var gained := 0
	while lvl < max_level() and cur >= threshold(lvl):
		cur -= threshold(lvl)
		lvl += 1
		gained += 1
		QuestLog.instance().notify.emit("Angling increased to %d!" % lvl, "system")
	if lvl >= max_level():
		cur = 0.0
	st["level"] = lvl
	st["xp"] = cur
	QuestLog.instance()._queue_save()
	return gained


## Sets the level outright (dev /angling, tests).
static func set_level(lvl: int) -> void:
	var st := _state()
	st["known"] = true
	st["level"] = clampi(lvl, 1, max_level())
	st["xp"] = 0.0
	QuestLog.instance()._queue_save()


static func catches() -> Array:
	return data().get("catches", [])


static func catch_entry(id: String) -> Dictionary:
	for c: Dictionary in catches():
		if String(c.id) == id:
			return c
	return {}


## Times `id` has been caught (0: not in the log yet).
static func caught(id: String) -> int:
	return int(_state().get("log", {}).get(id, 0))


static func log_size() -> int:
	return (_state().get("log", {}) as Dictionary).size()


static func log_total() -> int:
	return catches().size()


## Counts a catch in the log; true when it's a new entry.
static func record(id: String) -> bool:
	var st := _state()
	if not st.has("log"):
		st["log"] = {}
	var is_new := not (st.log as Dictionary).has(id)
	st.log[id] = caught(id) + 1
	return is_new


# ------------------------------------------------------------------ the rod

## The equipped Tool if it's a fishing rod (its catalog entry has "angling"), else null.
static func rod() -> Item:
	var t := QuestLog.instance().gear.get_item("tool")
	return t if t and not rod_bonus(t).is_empty() else null


## A rod's bonuses (gear catalog items.<id>.angling: zone, bite, rare); {} for anything that isn't a rod.
static func rod_bonus(it: Item) -> Dictionary:
	if it == null or not GearCatalog.has(it.gear_id):
		return {}
	return GearCatalog.item(it.gear_id).get("angling", {})


## A rod equipped or anywhere in the bags (Pip hands out a spare otherwise).
static func has_any_rod() -> bool:
	if rod():
		return true
	for it: Item in QuestLog.instance().bags.slots:
		if it and not rod_bonus(it).is_empty():
			return true
	return false


## Pip teaches Angling and gives the Rusty Fishing Rod (false: the bags are full -- nothing learned; talk to him
## again). Already known: just the rod, if the player has none.
static func teach() -> bool:
	var ql := QuestLog.instance()
	if knows() and has_any_rod():
		return true
	var rod_item := Item.from_dict(data().get("teach", {}).get("rod", {}))
	if not ql.bags.add_item(rod_item):
		ql.notify.emit("Your bags are full! Make some room and talk to Pip again.", "system")
		return false
	var st := _state()
	if not knows():
		st["known"] = true
		st["level"] = maxi(level(), 1)
		ql.notify.emit("You learn Angling. Equip the Rusty Fishing Rod in your Tool slot, then fish at Pip's pool.", "system")
	ql.notify.emit("Received: %s" % rod_item.item_name, "loot")
	ql._queue_save()
	return true


# ------------------------------------------------------------------ catching

## The catch zone (a fraction of the bar) for the player's level and rod.
static func zone_size(lvl := -1) -> float:
	var m: Dictionary = data().get("minigame", {})
	var l := level() if lvl < 0 else lvl
	var z := float(m.get("zone_base", 0.2)) + float(m.get("zone_per_level", 0.02)) * maxi(l - 1, 0)
	z += float(rod_bonus(rod()).get("zone", 0.0))
	return minf(z, float(m.get("zone_max", 0.45)) + float(rod_bonus(rod()).get("zone", 0.0)))


## Seconds until a bite [min, max], scaled by the rod (the Lucky Lure bites faster).
static func bite_wait(wraith := false) -> Vector2:
	var w: Array = data().get("wraith", {}).get("bite_wait", [4.0, 7.0]) if wraith else data().get("bite_wait", [2.5, 6.0])
	var k := float(rod_bonus(rod()).get("bite", 1.0))
	return Vector2(float(w[0]) * k, float(w[1]) * k)


## A weighted catch for the player's Angling level (2D _roll_catch: junk thins out, field-tested and reclaimed catches
## grow with level; the rod's rare bonus adds to reclaimed ones). Entries above the level or with weight 0 never come.
static func roll(rng: RandomNumberGenerator = null, lvl := -1, pool := "pips_pool") -> Dictionary:
	var l := level() if lvl < 0 else lvl
	var rare_bonus := float(rod_bonus(rod()).get("rare", 0.0))
	var picks: Array = []
	var total := 0.0
	for c: Dictionary in catches():
		if float(c.get("weight", 0)) <= 0.0 or l < int(c.get("min_level", 1)) or String(c.get("pool", "pips_pool")) != pool:
			continue
		var w := float(c.weight)
		match String(c.rarity):
			"reclaimed":
				w += l * 1.0 + rare_bonus
			"field_tested":
				w += l * 0.5
		if String(c.kind) == "junk":
			w = maxf(w - l * 1.5, 1.0)
		picks.append([c, w])
		total += w
	var r := (rng.randf() if rng else randf()) * total
	for p: Array in picks:
		r -= float(p[1])
		if r < 0.0:
			return p[0]
	return picks[0][0] if not picks.is_empty() else {}


## The bag item for a catch entry.
static func make_item(c: Dictionary) -> Item:
	var it := Item.new()
	it.item_name = String(c.name)
	it.rarity = Item.rarity_from(String(c.rarity))
	it.slot_type = String(c.get("slot", "fish"))
	it.sell_value = int(c.get("sell", 0))
	if c.has("desc"):
		it.description = String(c.desc)
		return it
	match String(c.get("kind", "fish")):
		"fish":
			it.description = "Fresh from Pip's pool. Sol buys it; Tamsin cooks it."
		"lore":
			it.description = "Fished from Pip's pool. Its story is in your Fishing log (J)."
		"junk":
			it.description = "Junk. Sol will take it off your hands."
		_:
			it.description = "Salvage from Pip's pool. Sol buys it."
	return it


## Is the Tank Wraith waiting for the player: she_rises active, the Writhing Bait carried, not caught yet?
static func wraith_ready() -> bool:
	var ql := QuestLog.instance()
	var w: Dictionary = data().get("wraith", {})
	return ql.get_state(String(w.get("quest", "she_rises"))) == QuestLog.STATE_ACTIVE \
		and int(ql.quest_items.get(String(w.get("bait", "Writhing Bait")), 0)) > 0


## A landed catch. Returns {"entry", "item" (null for the Wraith), "stored" (into the bags), "new", "xp",
## "levels"}. The Wraith goes to the quest (she_rises: complete; the bait used up) and the log, not the bags.
static func land(c: Dictionary) -> Dictionary:
	var ql := QuestLog.instance()
	var out := {"entry": c, "item": null, "stored": false, "new": false, "xp": 0.0, "levels": 0}
	var gain := float(data().get("xp", {}).get(String(c.get("difficulty", "easy")), 15.0))
	if String(c.id) == WRAITH:
		ql.take_quest_item(String(data().get("wraith", {}).get("bait", "Writhing Bait")), 1)
		out["new"] = record(WRAITH)
		out["stored"] = true
		ql.record_fish(WRAITH)
	else:
		var it := make_item(c)
		out["item"] = it
		if not ql.bags.add_item(it):
			ql.notify.emit("Your bags are full! The %s slips back into the pool." % it.item_name, "system")
			return out
		out["stored"] = true
		out["new"] = record(String(c.id))
		ql.record_fish(String(c.id))
	out["xp"] = gain
	out["levels"] = gain_xp(gain)
	return out


# ------------------------------------------------------------------ Tamsin

## The dish a raw catch (by item name) cooks into, as an Item, or null.
static func dish_for(item_name: String, count := 1) -> Item:
	for c: Dictionary in catches():
		if String(c.name) == item_name:
			var d: Dictionary = data().get("dishes", {}).get(String(c.id), {})
			if d.is_empty():
				return null
			var it := Item.new()
			it.item_name = String(d.item_name)
			it.slot_type = "consumable"
			it.rarity = Item.rarity_from(String(c.rarity))
			it.effect_type = String(d.get("effect_type", "regen"))
			it.effect_amount = float(d.get("effect_amount", 60.0))
			it.sell_value = int(d.get("sell_value", 2))
			it.description = String(d.get("description", ""))
			it.stack_count = count
			return it
	return null


## Raw fish in the bags Tamsin can cook (item name -> count).
static func cookable() -> Dictionary:
	var out := {}
	for it: Item in QuestLog.instance().bags.slots:
		if it and dish_for(it.item_name) != null:
			out[it.item_name] = int(out.get(it.item_name, 0)) + it.stack_count
	return out


## Tamsin cooks every raw fish in the bags into its dish. Returns the dishes made ("Grilled Filter-Eel x3", ...).
static func cook_all() -> Array[String]:
	var ql := QuestLog.instance()
	var made: Array[String] = []
	var raw := cookable()
	for item_name: String in raw:
		var n := ql.bags.remove_named(item_name, int(raw[item_name]))
		var dish := dish_for(item_name, n)
		ql.bags.add_item(dish)           # (the raw stack's slot just came free: the dish always fits)
		made.append("%s x%d" % [dish.item_name, n])
	return made
