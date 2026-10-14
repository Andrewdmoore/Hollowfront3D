class_name ItemSlot
extends Panel
## One bag / loot slot (the 2D bag_slot.gd in the frontier HUD style): a dark well; an item shows as a rarity-rimmed
## plate with its initials and stack count. Hovering shows the item tooltip (2D tooltip.gd _describe_item(): name in
## its rarity colour, slot type and rarity, stat bonuses, use line, stack, sell value). Emits `pressed` with the mouse
## button. Quest items (QuestLog.quest_items, not Items) show with set_quest_item().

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


func _make_custom_tooltip(_for_text: String) -> Object:
	if item:
		return ItemSlot.tooltip_for(item)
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
	var bonuses := it.get_stat_bonuses()
	for stat_name in bonuses:
		var v: float = bonuses[stat_name]
		lines.append([("%.1f s %s" if stat_name == "Attack Speed" else "+%.0f %s") % [v, stat_name], UIKit.CYAN])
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
