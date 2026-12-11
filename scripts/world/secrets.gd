class_name Secrets
extends RefCounted
## The Ashen Reaches' secrets and exploration (data/secrets.json), progress kept as QuestLog flags so it saves with
## the character:
##   discover(key)   a Discovery_<key> trigger: "Discovered: <name>", exploration XP (discovery_xp_kills same-level
##                   kills), revealed on the zone map (flag discovered:<key>; QuestLog.discovered)
##   find_echo(n)    Ash Echo n (1..12, the Foundry Collapse logs): flag echo:<n>; all twelve -> echoes_reward (XP and
##                   the Ash-Echo Receiver), once (flag echoes_complete)
##   find_verse(n)   Kassius' verse fragment n (1..5): flag verse:<n>
##   open_cache(n)   Cache_<n>: Credits and caches.items rolled items (min_rarity..max_rarity) into the bags, once
##   inspect_egg(k)  an easter egg (flag egg:<mesh>)
##   inspect_lore(k) a Lore_<key> trace of Kessler Deepworks (the stash, the relay screen): flag lore:<key>
## The texts follow docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md. Echoes and verses are numbered by the story; each says
## which EchoLog_ / KassiusVerse_ marker it lies at (echo_for_marker(), verse_for_marker()).

const PATH := "res://data/secrets.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func _ql() -> QuestLog:
	return QuestLog.instance()


static func _player_level() -> int:
	return PlayerStats.level_for_xp(_ql().xp)


# ------------------------------------------------------------------ discoveries

static func discovery_name(key: String) -> String:
	return String(data().get("discoveries", {}).get(key, key.capitalize()))


## The named places of the Ashen Reaches (city: Outpost-42's, the O42_ keys: scripts/world/o42_places.gd).
static func discovery_keys(city := false) -> Array:
	return data().get("discoveries", {}).keys().filter(func(k: String) -> bool: return k.begins_with("O42_") == city)


static func is_discovered(key: String) -> bool:
	return bool(_ql().flags.get("discovered:" + key, false))


static func discovered_count(city := false) -> int:
	return discovery_keys(city).filter(func(k: String) -> bool: return is_discovered(k)).size()


## Has the player been up to Outpost-42 (its places show in the journal from then on)?
static func flags_any_city() -> bool:
	return bool(_ql().flags.get("visited_outpost42", false))


## The exploration XP one discovery gives at the player's level.
static func discovery_xp() -> float:
	return roundf(KillXP.same_level(_player_level()) * float(data().get("discovery_xp_kills", 1.5)))


## First visit to a named location: announces it, grants exploration XP, reveals it on the zone map. Returns true the
## first time only.
static func discover(key: String) -> bool:
	if is_discovered(key):
		return false
	var ql := _ql()
	var xp := discovery_xp()
	ql.set_flag("discovered:" + key)
	ql.grant(xp, 0)
	ql.notify.emit("Discovered: %s (+%.0f XP)" % [discovery_name(key), xp], "system")
	ql.discovered.emit(key)
	# (no place names are spoken -- the zone label shows them; a landmark with a story tells it, once: VoiceLore)
	if not VoiceOver.instance().is_speaking():
		VoiceLore.play_once("landmark." + key)
	return true


# ------------------------------------------------------------------ Ash Echoes

static func echo_count() -> int:
	return data().get("echoes", []).size()


static func echo(n: int) -> Dictionary:
	var all: Array = data().get("echoes", [])
	return all[n - 1] if n >= 1 and n <= all.size() else {}


## The echo lying at EchoLog_<marker> (0 if none).
static func echo_for_marker(marker: int) -> int:
	var all: Array = data().get("echoes", [])
	for i in all.size():
		if int(all[i].get("marker", i + 1)) == marker:
			return i + 1
	return 0


static func has_echo(n: int) -> bool:
	return bool(_ql().flags.get("echo:%d" % n, false))


static func echoes_found() -> int:
	return range(1, echo_count() + 1).filter(func(n: int) -> bool: return has_echo(n)).size()


## Picks up Ash Echo n. Returns true the first time. Finding the last one gives the reward.
static func find_echo(n: int) -> bool:
	if has_echo(n) or echo(n).is_empty():
		return false
	var ql := _ql()
	ql.set_flag("echo:%d" % n)
	ql.notify.emit("Ash Echo recovered: %s (%d / %d)" % [echo(n).title, echoes_found(), echo_count()], "loot")
	if echoes_found() == echo_count() and not ql.flags.get("echoes_complete", false):
		_echoes_reward()
	return true


static func _echoes_reward() -> void:
	var ql := _ql()
	var r: Dictionary = data().get("echoes_reward", {})
	ql.set_flag("echoes_complete")
	var xp := roundf(KillXP.same_level(_player_level()) * float(r.get("xp_kills", 10)))
	ql.grant(xp, 0)
	var item := Item.from_dict(r.get("item", {}))
	var got := ql.bags.add_item(item)
	ql.notify.emit("All twelve Ash Echoes found. The story of the Foundry is yours. (+%.0f XP%s)" % [xp,
		", " + item.item_name if got else ""], "system")
	if not got:
		ql.notify.emit("Your bags are full: %s is lost." % item.item_name, "system")


# ------------------------------------------------------------------ Kassius' verses

static func verse_count() -> int:
	return data().get("verses", []).size()


static func verse(n: int) -> String:
	var all: Array = data().get("verses", [])
	return String(all[n - 1].get("text", "")) if n >= 1 and n <= all.size() else ""


## The verse scratched at KassiusVerse_<marker> (0 if none).
static func verse_for_marker(marker: int) -> int:
	var all: Array = data().get("verses", [])
	for i in all.size():
		if int(all[i].get("marker", i + 1)) == marker:
			return i + 1
	return 0


static func has_verse(n: int) -> bool:
	return bool(_ql().flags.get("verse:%d" % n, false))


static func verses_found() -> int:
	return range(1, verse_count() + 1).filter(func(n: int) -> bool: return has_verse(n)).size()


static func find_verse(n: int) -> bool:
	if has_verse(n) or verse(n) == "":
		return false
	_ql().set_flag("verse:%d" % n)
	_ql().notify.emit("A fragment of Kassius' song (%d / %d)" % [verses_found(), verse_count()], "loot")
	_ql().record_secret("verse")          # (Kassius' "The Song Beneath the Ash")
	return true


# ------------------------------------------------------------------ caches and eggs

## Cache n of `kind` ("cache": the Reaches' six; "o42cache": the Outpost-42 Underdecks' stashes, data/secrets.json
## o42_caches) opened yet?
static func cache_opened(n: int, kind := "cache") -> bool:
	return bool(_ql().flags.get("%s:%d" % [kind, n], false))


static func caches_opened() -> int:
	return range(1, 7).filter(func(n: int) -> bool: return cache_opened(n)).size()


## Opens Cache_n: Credits and rolled items into the bags, once. Returns what it gave ({} if already open).
static func open_cache(n: int, kind := "cache") -> Dictionary:
	if cache_opened(n, kind):
		return {}
	var ql := _ql()
	var spec: Dictionary = data().get("caches" if kind == "cache" else "o42_caches", {})
	var cr: Array = spec.get("credits", [40, 90])
	var credits := randi_range(int(cr[0]), int(cr[1]))
	var lo := Item.RARITY_IDS.values().find(String(spec.get("min_rarity", "field_tested")))
	var hi := Item.RARITY_IDS.values().find(String(spec.get("max_rarity", "reclaimed")))
	var items: Array[Item] = []
	for i in int(spec.get("items", 2)):
		var rarity: int = Item.RARITY_IDS.keys()[randi_range(lo, hi)]
		items.append(LootGenerator.generate_item(maxi(int(spec.get("level", 7)), _player_level()), rarity))
	ql.set_flag("%s:%d" % [kind, n])
	ql.grant(0.0, credits)
	var names: Array[String] = []
	for it in items:
		if ql.bags.add_item(it):
			names.append(it.item_name)
		else:
			ql.notify.emit("Your bags are full: %s is lost." % it.item_name, "system")
	ql.notify.emit("Cache opened: %d Credits%s" % [credits, (", " + ", ".join(names)) if not names.is_empty() else ""], "loot")
	return {"credits": credits, "items": items}


static func egg(key: String) -> Array:
	return data().get("eggs", {}).get(key, ["?", "?"])


static func inspect_egg(key: String) -> void:
	_ql().set_flag("egg:" + key)


# ------------------------------------------------------------------ Kessler's traces

static func lore(key: String) -> Array:
	return data().get("lore", {}).get(key, ["?", "?"])


static func inspect_lore(key: String) -> void:
	_ql().set_flag("lore:" + key)


## The lines the Relay Station's live screen cycles through.
static func screen_lines() -> Array:
	return data().get("screen_loop", [])
