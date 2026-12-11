class_name Bank
extends RefCounted
## The personal vault (WoW's bank), shared by every character on this PC: its own file (PATH), not a character's save.
## Opened at a vault terminal (BankTerminal): Outpost-42's bank on the Grand Concourse (the whole vault) and Ashfall's
## strongbox by the Trade Deck (the first ASHFALL_SLOTS only). BASE slots to start; ROW more for each upgrade bought
## (ROW_COSTS Credits, rising). Right-click a bag item to store it while the vault is open; right-click a vault item
## to take it back.
## Written atomically (a .tmp, the last good file kept as .bak, read back if the main one is damaged: save-systems).

const PATH := "user://bank.json"
const VERSION := 1
const BASE := 24
const ROW := 8
const ROW_COSTS := [150, 400, 900, 1800, 3500]
const ASHFALL_SLOTS := 12

## Tests point this elsewhere.
## The vault file: bank.json beside the characters folder (user://bank.json; the test sandbox moves CharacterStore.root,
## and the vault with it -- a static path set from the sandbox didn't hold).
static func file() -> String:
	return CharacterStore.root.get_base_dir().path_join("bank.json")
static var _slots: Array = []
static var _rows := 0
static var _loaded := false
## Fired after any change (the window redraws).
static var changed_hook: Array[Callable] = []


static func _ensure() -> void:
	if not _loaded:
		load_vault()


static func load_vault() -> void:
	_loaded = true
	_slots = []
	_rows = 0
	var data := {}
	for p in [file(), file() + ".bak"]:
		if FileAccess.file_exists(p):
			var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if v is Dictionary and (v as Dictionary).has("version"):
				data = v
				break
	if int(data.get("version", VERSION)) > VERSION:
		push_warning("Bank: %s is from a newer version; not touching it." % file())
		data = {}
	_rows = clampi(int(data.get("rows", 0)), 0, ROW_COSTS.size())
	_slots.resize(capacity())
	var list: Array = data.get("slots", [])
	for i in mini(list.size(), _slots.size()):
		if list[i] is Dictionary:
			_slots[i] = Item.from_dict(list[i])


static func save_vault() -> Error:
	var data := {"version": VERSION, "rows": _rows, "slots": _slots.map(func(s: Variant) -> Variant:
		return (s as Item).to_dict() if s != null else null)}
	var path := file()
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Bank: can't write %s" % tmp)
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak"))
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path + ".bak"))
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))


static func _changed() -> void:
	save_vault()
	QuestLog.instance().save_game()         # (at once, with the vault: a crash between the two would dupe or lose items)
	for cb in changed_hook:
		if cb.is_valid():
			cb.call()


static func capacity() -> int:
	return BASE + ROW * _rows


static func rows_bought() -> int:
	_ensure()
	return _rows


static func slots() -> Array:
	_ensure()
	return _slots


static func get_item(i: int) -> Item:
	_ensure()
	return _slots[i] if i >= 0 and i < _slots.size() else null


static func next_row_cost() -> int:
	_ensure()
	return int(ROW_COSTS[_rows]) if _rows < ROW_COSTS.size() else -1


## Buys the next row of slots: "" on success, else why not.
static func buy_row() -> String:
	_ensure()
	var cost := next_row_cost()
	if cost < 0:
		return "Your vault is as big as it gets."
	var ql := QuestLog.instance()
	if ql.credits < cost:
		return "You can't afford that (%d Credits)." % cost
	ql.grant(0.0, -cost)
	_rows += 1
	_slots.resize(capacity())
	ql.notify.emit("Vault upgraded: %d slots." % capacity(), "system")
	_changed()
	return ""


## Moves bag slot `bag_index` into the vault (the first `limit` slots: Ashfall's strongbox), merging stacks. "" or why not.
static func deposit(bag_index: int, limit := -1) -> String:
	_ensure()
	var ql := QuestLog.instance()
	var it := ql.bags.get_item(bag_index)
	if it == null:
		return "Nothing there."
	if it.slot_type == "quest":
		return "Quest items stay with you."
	var n := capacity() if limit < 0 else mini(limit, capacity())
	if it.is_stackable():
		for i in n:
			var e: Item = _slots[i]
			if e and e.item_name == it.item_name and e.is_stackable() and e.stack_count < e.get_max_stack():
				var moved := mini(e.get_max_stack() - e.stack_count, it.stack_count)
				e.stack_count += moved
				it.stack_count -= moved
				if it.stack_count <= 0:
					break
		if it.stack_count <= 0:
			ql.bags.remove_at(bag_index)
			_changed()
			return ""
	for i in n:
		if _slots[i] == null:
			_slots[i] = it
			ql.bags.remove_at(bag_index)
			_changed()
			return ""
	ql.bags.changed.emit()
	return "Your vault is full."


## Takes vault slot `i` back into the bags. "" or why not.
static func withdraw(i: int) -> String:
	_ensure()
	var it := get_item(i)
	if it == null:
		return "Nothing there."
	var ql := QuestLog.instance()
	if not ql.bags.can_add(it):
		return "Your bags are full."
	_slots[i] = null
	ql.bags.add_item(it)
	_changed()
	return ""


static func used() -> int:
	_ensure()
	return _slots.filter(func(s: Variant) -> bool: return s != null).size()


## Tests: forget the loaded vault (the next call reads the file again).
static func reload() -> void:
	_loaded = false
