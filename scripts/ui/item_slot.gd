class_name ItemSlot
extends Panel
## One bag / loot slot (the 2D bag_slot.gd in the frontier HUD style): a dark well; an item shows as a rarity-rimmed
## plate with its initials and stack count. Hovering shows the item tooltip (2D tooltip.gd _describe_item(): name in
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


func _init(size_px := 60.0) -> void:
	custom_minimum_size = Vector2(size_px, size_px)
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
		_show(item.item_name, item.get_rarity_color(), item.stack_count if item.is_stackable() else 1, true)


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


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not is_empty() \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		pressed.emit(self, event.button_index)
		accept_event()


## Bag right-click (2D bag_slot.gd): uses a consumable, equips gear (swapping out what was there).
static func activate(index: int, player: Node) -> void:
	var ql := QuestLog.instance()
	var it := ql.bags.get_item(index)
	if it == null:
		return
	if it.is_consumable():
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
		return ItemSlot.tooltip_lines(_quest_name, QUEST_COLOR, [["Quest Item", UIKit.TEXT_DIM],
				["Count: %d" % _quest_count, UIKit.TEXT]])
	return null


## The tooltip body for `item` (also used by the loot window rows).
static func tooltip_for(it: Item, hint := "") -> Control:
	var lines: Array = [["%s  ·  %s" % [it.get_slot_type_name(), it.get_rarity_name()], UIKit.TEXT_DIM]]
	if it.is_consumable() and it.effect_type == "heal":
		lines.append(["Restores %.0f HP" % it.effect_amount, UIKit.HEALTH])
		lines.append(["Right-click to use", UIKit.TEXT_DIM])
	if it.weapon_speed > 0.0:
		var r := it.damage_range()
		lines.append(["%.0f - %.0f Damage      Speed %.2f" % [r.x, r.y, it.weapon_speed], UIKit.TEXT])
		lines.append(["(%.1f damage per second)" % it.dps(), UIKit.TEXT_DIM])
	var bonuses := it.get_stat_bonuses()
	for stat_name in bonuses:
		if stat_name in ["Weapon Damage", "Attack Speed"]:
			continue
		lines.append(["+%.0f %s" % [bonuses[stat_name], stat_name], UIKit.CYAN])
	if it.is_stackable() and it.stack_count > 1:
		lines.append(["Stack: %d / %d" % [it.stack_count, it.get_max_stack()], UIKit.TEXT])
	lines.append(["Sell: %d Credits" % it.get_sell_value(), UIKit.AMBER_DIM])
	if hint != "":
		lines.append([hint, UIKit.TEXT_DIM])
	return tooltip_lines(it.item_name, it.get_rarity_color(), lines)


## A title in `color` over [text, colour] lines, sized for 1080p.
static func tooltip_lines(title: String, color: Color, lines: Array) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.custom_minimum_size.x = 220
	vb.add_child(UIKit.label(title, 21, color, "head_bold"))
	for l: Array in lines:
		vb.add_child(UIKit.label(String(l[0]), 18, l[1], "medium"))
	return vb
