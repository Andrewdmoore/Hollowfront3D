class_name ItemSlot
extends Panel
## One bag / loot slot (the 2D bag_slot.gd in the frontier HUD style): a dark well; an item shows as its icon (gear with
## a model: GearCatalog.icon(), the model on a rarity-tinted rounded square) or else a rarity-rimmed plate with its
## initials, and its stack count. Hovering shows the item tooltip (2D tooltip.gd _describe_item(): name in
## its rarity colour, slot type and rarity, stat bonuses, use line, stack, sell value). Emits `pressed` with the mouse
## button. Quest items (QuestLog.quest_items, not Items) show with set_quest_item().
## Bag slots (index >= 0) are drag sources for the gear slots (GearSlot) and take equipped gear dropped on them
## (unequip); activate() is the bags' right-click: use a consumable, equip gear.

signal pressed(slot: ItemSlot, button: MouseButton)

const QUEST_COLOR := Color(1.0, 0.85, 0.4)

var item: Item
var index := -1
var _quest_name := ""
var _quest_count := 0
var _glyph: Label
var _count: Label
var _icon: TextureRect


func _init(size_px := 60.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
	_icon = TextureRect.new()
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.visible = false
	add_child(_icon)
	_glyph = UIKit.label("", int(size_px * 0.36), UIKit.TEXT, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_glyph)
	_count = UIKit.label("", int(size_px * 0.25), UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_count.offset_right = -4
	_count.offset_top = size_px * 0.5
	add_child(_count)
	gui_input.connect(_on_gui_input)
	set_item(null)


func set_item(new_item: Item, new_index := -1) -> void:
	item = new_item
	index = new_index
	_quest_name = ""
	if item == null:
		_show("", UIKit.METAL_DARK, 0, false)
	else:
		_show(item.item_name, QUEST_COLOR if item.slot_type == "quest" else item.get_rarity_color(),
			item.stack_count if item.is_stackable() else 1, true)


func set_quest_item(item_name: String, count: int) -> void:
	item = null
	index = -1
	_quest_name = item_name
	_quest_count = count
	_show(item_name, QUEST_COLOR, count, true)


func is_empty() -> bool:
	return item == null and _quest_name == ""


func _show(item_name: String, col: Color, count: int, filled: bool) -> void:
	var sb := UIKit.box(Color(0.03, 0.033, 0.036, 0.95), col if filled else UIKit.METAL_DARK, 2 if filled else 1, 5.0, 0.0)
	if filled:
		sb.bg_color = col.darkened(0.78)
	add_theme_stylebox_override("panel", sb)
	tooltip_text = item_name                      # non-empty: Godot asks _make_custom_tooltip() for the panel
	mouse_filter = Control.MOUSE_FILTER_STOP if filled else Control.MOUSE_FILTER_PASS
	var initials := ""
	for w in item_name.split(" ", false):
		initials += w.substr(0, 1)
	_glyph.text = initials.substr(0, 2).to_upper()
	_glyph.add_theme_color_override("font_color", col)
	_count.text = str(count) if count > 1 else ""
	_icon.texture = GearCatalog.icon(item) if filled and item else null
	if filled and ((item and item.slot_type == "quest") or (item == null and _quest_name != "")):
		_icon.texture = QuestItems.icon(item.item_name if item else _quest_name)      # (quest items: their own icons)
	_icon.visible = _icon.texture != null
	_icon.modulate = Color(1.0, 0.45, 0.42) if filled and item and item.is_gear() and not item.can_equip_at(_player_level()) else Color.WHITE
	_glyph.visible = not _icon.visible
	if _icon.visible:                              # the icon brings its own rarity frame
		add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 9.0, 0.0))


## The icon shown (null: the initials plate), for tests.
func icon_texture() -> Texture2D:
	return _icon.texture if _icon.visible else null


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not is_empty() \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		pressed.emit(self, event.button_index)
		accept_event()


## Bag right-click (2D bag_slot.gd): sells it while a vendor's shop is open (ShopWindow), else uses a consumable,
## equips gear (swapping out what was there).
static func activate(index: int, player: Node) -> void:
	var ql := QuestLog.instance()
	var it := ql.bags.get_item(index)
	if it == null:
		return
	var shop := (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"shop_window")
	var bank := (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"bank_window")
	if bank and bank.is_open():
		bank.deposit(index)                       # (the vault's open: store it -- Bank)
	elif shop and shop.is_open():
		shop.sell_from_bags(index)
	elif it.is_consumable():
		ql.bags.use_item(index, player)
	elif Equipment.is_equippable(it):
		ql.gear.equip_from(ql.bags, index)


func _get_drag_data(_pos: Vector2) -> Variant:
	if item == null or index < 0:
		return null
	set_drag_preview(ItemSlot.drag_preview(item))
	return {"source": "bag", "index": index, "item": item}


func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return index >= 0 and data is Dictionary and data.get("source") == "gear"


func _drop_data(_pos: Vector2, data: Variant) -> void:
	var ql := QuestLog.instance()
	if not ql.gear.unequip_to(ql.bags, String(data.slot_type)):
		ql.notify.emit("Your bags are full.", "system")


## The rarity-tinted icon that follows the mouse while dragging an item.
static func drag_preview(it: Item) -> Control:
	var p := ItemSlot.new(52.0)
	p.set_item(it)
	p.modulate.a = 0.85
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _make_custom_tooltip(_for_text: String) -> Object:
	if item:
		var hint := "Right-click to equip" if Equipment.is_equippable(item) and index >= 0 else ""
		return ItemSlot.tooltip_for(item, hint)
	if _quest_name != "":
		var lines := quest_item_lines(_quest_name)
		lines.insert(1, ["Count: %d" % _quest_count, UIKit.TEXT])
		return ItemSlot.tooltip_lines(_quest_name, QUEST_COLOR, lines, QuestItems.icon(_quest_name))
	return null


## A quest item's tooltip lines: "Quest Item", the quest it's for, its line, and that it can't be sold or destroyed
## while its quest is open.
static func quest_item_lines(item_name: String) -> Array:
	var lines: Array = [["Quest Item", QUEST_COLOR]]
	var q := QuestItems.quest_of(item_name)
	if q != "":
		lines.append(["Quest: %s" % QuestData.get_quest_data(q).get("title", q), UIKit.TEXT])
	var d := String(QuestItems.entry(QuestItems.id_named(item_name)).get("desc", ""))
	if d != "":
		lines.append([d, UIKit.AMBER_DIM.lightened(0.3)])
	lines.append(["Can't be sold or destroyed while its quest is open", UIKit.TEXT_DIM])
	return lines


## The tooltip body for `item` (also used by the loot window rows): slot and rarity, item level, weapon damage / speed /
## DPS, every stat (secondary ratings with what they're worth at your level), a Relic's effect, then -- for gear that
## isn't the equipped piece -- the difference from what's equipped in that slot (green better, red worse).
static func tooltip_for(it: Item, hint := "") -> Control:
	if it.slot_type == "quest":
		return tooltip_lines(it.item_name, QUEST_COLOR, quest_item_lines(it.item_name), QuestItems.icon(it.item_name))
	var lines: Array = [["%s  ·  %s" % [it.get_slot_type_name(), it.get_rarity_name()], UIKit.TEXT_DIM]]
	if it.item_level > 0:
		lines.append(["Item Level %d" % it.item_level, UIKit.AMBER_DIM])
	if it.is_gear():                                 # red when you're too low a level to wear it
		lines.append(["Requires Level %d" % it.required_level(), UIKit.TEXT_DIM if it.can_equip_at(_player_level()) else UIKit.HEALTH_ENEMY])
	if it.is_consumable() and it.effect_type == "heal":
		lines.append(["Restores %.0f HP" % it.effect_amount, UIKit.HEALTH])
		lines.append(["Right-click to use", UIKit.TEXT_DIM])
	elif it.is_consumable() and it.effect_type == "regen":
		lines.append(["Restores %.0f HP over %.0f s" % [it.effect_amount, Item.REGEN_TIME], UIKit.HEALTH])
		lines.append(["Right-click to use", UIKit.TEXT_DIM])
	elif it.is_consumable() and it.effect_type == "bag":
		lines.append(["Bag  ·  %d slots" % int(it.effect_amount), UIKit.TEXT])
		lines.append(["Right-click to equip in a free bag slot", UIKit.TEXT_DIM])
	if it.description != "":
		var dl := it.description
		lines.append([dl, UIKit.AMBER_DIM.lightened(0.3)])
	if it.weapon_speed > 0.0:
		var r := it.damage_range()
		lines.append(["%.0f - %.0f Damage      Speed %.2f" % [r.x, r.y, it.weapon_speed], UIKit.TEXT])
		lines.append(["(%.1f damage per second)" % it.dps(), UIKit.TEXT_DIM])
	var level := _player_level()
	for s in Item.ALL_STATS:
		var v := float(it.get(s))
		if v == 0.0:
			continue
		lines.append(["+%.0f %s%s" % [v, stat_label(s), _stat_worth(s, v, level)], UIKit.CYAN if s in ["power", "precision", "vitality", "synapse"] else UIKit.HEALTH.lightened(0.2)])
	if it.relic_effect != "":
		var fx := GearCatalog.relic_effect(it.relic_effect)
		lines.append(["Relic: %s -- %s" % [fx.get("name", it.relic_effect), fx.get("text", "")], Item.RARITY_COLORS[Item.Rarity.RELIC]])
	var cmp := compare_lines(it)
	if not cmp.is_empty():
		var eq := QuestLog.instance().gear.get_item(it.slot_type)
		lines.append(["vs equipped %s:" % (eq.item_name if eq else "(empty slot)"), UIKit.TEXT_DIM])
		lines.append_array(cmp)
	if it.is_stackable() and it.stack_count > 1:
		lines.append(["Stack: %d / %d" % [it.stack_count, it.get_max_stack()], UIKit.TEXT])
	lines.append(["Sell: %d Credits" % it.get_sell_value(), UIKit.AMBER_DIM])
	if hint != "":
		lines.append([hint, UIKit.TEXT_DIM])
	return tooltip_lines(it.item_name, it.get_rarity_color(), lines, GearCatalog.icon(it))


## "Might" / "Critical Strike" for a stat id.
static func stat_label(stat_id: String) -> String:
	return Item.SECONDARY_NAMES.get(stat_id, PlayerStats.attribute_name(stat_id))


## [text, colour] lines: how `it` differs from the equipped item in its slot, per stat and DPS (green = gain, red =
## loss); none for non-gear, or the equipped item itself.
static func compare_lines(it: Item) -> Array:
	var out: Array = []
	if not it.is_gear() or it.is_consumable():
		return out
	var eq := QuestLog.instance().gear.get_item(it.slot_type)
	if eq == it:
		return out
	var level := _player_level()
	for s in Item.ALL_STATS:
		var d := float(it.get(s)) - (float(eq.get(s)) if eq else 0.0)
		if absf(d) >= 0.5:
			out.append(["%+.0f %s%s" % [d, stat_label(s), _stat_worth(s, d, level, true)], UIKit.HEALTH if d > 0.0 else UIKit.HEALTH_ENEMY])
	if it.weapon_speed > 0.0 or (eq and eq.weapon_speed > 0.0):
		var dd := it.dps() - (eq.dps() if eq else 0.0)
		if absf(dd) >= 0.05:
			out.append(["%+.1f damage per second" % dd, UIKit.HEALTH if dd > 0.0 else UIKit.HEALTH_ENEMY])
	return out


## " (+3.1%)" for a rating at `level` (Armor: physical reduction), "" for flat stats.
static func _stat_worth(stat_id: String, rating: float, level: int, signed := false) -> String:
	var pct := 0.0
	match stat_id:
		"haste", "crit", "recovery":
			pct = PlayerStats.rating_to_percent(stat_id, rating, level)
		"armor":
			pct = signf(rating) * PlayerStats.armor_to_reduction(absf(rating), level) * 100.0
		_:
			return ""
	return (" (%+.1f%%)" if signed else " (%.1f%%)") % pct


static func _player_level() -> int:
	var p := (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"player")
	return int(p.stats.level) if p and p.get("stats") else 1


## A title in `color` over [text, colour] lines, sized for 1080p; `icon` (an item's) beside the title.
static func tooltip_lines(title: String, color: Color, lines: Array, icon: Texture2D = null) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.custom_minimum_size.x = 220
	var head := UIKit.label(title, 21, color, "head_bold")
	if icon:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var tr := TextureRect.new()
		tr.name = "Icon"
		tr.texture = icon
		tr.custom_minimum_size = Vector2(48, 48)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)
		head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(head)
		vb.add_child(row)
	else:
		vb.add_child(head)
	for l: Array in lines:
		vb.add_child(UIKit.label(String(l[0]), 18, l[1], "medium"))
	return vb
