class_name QuestItems
extends RefCounted
## The quest item registry (data/quest_items.json): every item a quest has you gather, loot, read or carry, by id --
## its name (as QuestLog.quest_items holds it), kind (gather / use / story / drop / deliver), cast verb, world model
## and icon. Gatherables, corpses, the loot window, the bags' quest row and the quest log all look items up here.

const PATH := "res://data/quest_items.json"
const MODEL_DIR := "res://assets/props/quest_items"
const ICON_DIR := "res://assets/icons/quest"

static var _data: Dictionary = {}
static var _icons := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
		if _data.is_empty():
			push_error("QuestItems: can't parse " + PATH)
	return _data


static func ids() -> Array:
	return data().get("items", {}).keys()


static func entry(id: String) -> Dictionary:
	return data().get("items", {}).get(id, {})


## The id of the item a collect objective's `collect_type` gathers ("" if none).
static func for_collect(collect_type: String) -> String:
	var items: Dictionary = data().get("items", {})
	for id: String in items:
		if String(items[id].get("collect", "")) == collect_type:
			return id
	return ""


## The id of the item called `item_name` ("" if it isn't a quest item).
static func id_named(item_name: String) -> String:
	var items: Dictionary = data().get("items", {})
	for id: String in items:
		if String(items[id].get("name", "")) == item_name:
			return id
	return ""


static func item_name(id: String) -> String:
	return String(entry(id).get("name", id.capitalize()))


## Does gathering `id` put an item in your quest items? (A "use" object -- a beacon relit -- doesn't.)
static func gives_item(id: String) -> bool:
	return String(entry(id).get("kind", "")) != "use"


static func respawn(id: String) -> float:
	return float(entry(id).get("respawn", data().get("respawn", 30.0)))


static func cast_time() -> float:
	return float(data().get("cast_time", 1.5))


## The 64x64 icon of the item called `item_name` (or with that id), or null.
static func icon(name_or_id: String) -> Texture2D:
	var id := name_or_id if entry(name_or_id).size() > 0 else id_named(name_or_id)
	if id == "":
		return null
	if not _icons.has(id):
		var p := ICON_DIR.path_join(id + ".png")
		_icons[id] = load(p) if ResourceLoader.exists(p) else null
	return _icons[id]


static func model_path(id: String) -> String:
	return MODEL_DIR.path_join(id + ".glb")


## The item's world model on the palette atlas (null if it has none).
static func instantiate(id: String) -> Node3D:
	var p := model_path(id)
	if not ResourceLoader.exists(p):
		push_error("QuestItems: no model %s" % p)
		return null
	var m := (load(p) as PackedScene).instantiate() as Node3D
	GearCatalog.apply_tier(m, "standard_issue")
	m.name = "Model"
	return m


## A loot Item for a quest drop (slot "quest": it goes to the quest items, never the bags).
static func loot_item(id: String) -> Item:
	var it := Item.new()
	it.item_name = item_name(id)
	it.slot_type = "quest"
	it.description = String(entry(id).get("desc", ""))
	return it


## The quest that wants the item called `item_name` now (active, its objective not met), or "".
static func wanted_by(item_name_: String) -> String:
	var ql := QuestLog.instance()
	for quest_id in ql.get_tracked_quest_ids():
		if ql.get_state(quest_id) != QuestLog.STATE_ACTIVE:
			continue
		var o: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		var named := String(o.get("item", {}).get("item_name", "")) if o.get("item") is Dictionary else String(o.get("item", ""))
		if String(o.get("type", "")) == "collect":
			named = item_name(for_collect(String(o.get("target", ""))))
		if named == item_name_:
			return quest_id
	return ""


## The quest a quest item belongs to (for the tooltip: active or complete), or "".
static func quest_of(item_name_: String) -> String:
	var q := wanted_by(item_name_)
	if q != "":
		return q
	var ql := QuestLog.instance()
	for quest_id in QuestData.get_quest_ids():
		if ql.get_state(quest_id) != QuestLog.STATE_ACTIVE and ql.get_state(quest_id) != QuestLog.STATE_COMPLETE:
			continue
		var o: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
		if item_name_ in [String(o.get("item", {}).get("item_name", "")) if o.get("item") is Dictionary else String(o.get("item", "")),
				item_name(for_collect(String(o.get("target", "")))), String(o.get("give_on_accept", {}).get("item", ""))]:
			return quest_id
	return ""
