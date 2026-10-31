class_name LootWindow
extends CanvasLayer
## The loot window (WoW-style), opened by right-clicking a LootCorpse in reach: the corpse's name, one row per entry
## (Credits, then items in their rarity colours, with the item tooltip), LOOT ALL. Click a row to take it. Closes with
## Esc, the X, when the corpse is emptied or gone, or when the player walks out of reach. Shared window frame
## (UIWindow), opened by the mouse. Group "loot_window".

const ROW_H := 56.0

var panel: Control
var corpse: LootCorpse
var _window: UIWindow
var _rows: VBoxContainer
var _loot_all: Button


class LootRow extends Button:
	var item: Item
	var credits := 0

	func _make_custom_tooltip(_for_text: String) -> Object:
		return ItemSlot.tooltip_for(item, "Click to loot") if item else null


func _ready() -> void:
	layer = 7
	add_to_group(&"loot_window")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(300, 300)
	panel.size = Vector2(340, 200)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "loot", "LOOT", "", UIKit.AMBER, close)
	_window = UIWindow.of(panel)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 6)
	content.add_child(vb)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 4)
	vb.add_child(_rows)
	_loot_all = Button.new()
	_loot_all.name = "LootAll"
	_loot_all.text = "LOOT ALL"
	_loot_all.custom_minimum_size.y = 38
	_loot_all.pressed.connect(loot_all)
	vb.add_child(_loot_all)


func is_open() -> bool:
	return panel.visible


## Opens on `c`, next to the mouse (kept on screen).
func open(c: LootCorpse) -> void:
	if corpse and is_instance_valid(corpse) and corpse.emptied.is_connected(close):
		corpse.emptied.disconnect(close)
	corpse = c
	corpse.emptied.connect(close)
	_window.set_title(corpse.display_name().to_upper())
	_rebuild()
	panel.visible = true
	var vp := panel.get_viewport_rect().size
	var at := panel.get_viewport().get_mouse_position() + Vector2(24, -40)
	panel.position = Vector2(clampf(at.x, 8, vp.x - panel.size.x - 8), clampf(at.y, 8, vp.y - panel.size.y - 8))


func close() -> void:
	panel.visible = false
	if corpse and is_instance_valid(corpse) and corpse.emptied.is_connected(close):
		corpse.emptied.disconnect(close)
	corpse = null


func loot_all() -> void:
	if corpse and is_instance_valid(corpse):
		corpse.loot_all()
	if panel.visible:
		_rebuild()


## Row texts as shown ("12 Credits", "Scrap Metal", ...).
func row_texts() -> PackedStringArray:
	var out := PackedStringArray()
	for r in _rows.get_children():
		out.append(String(r.get_meta(&"label", "")))
	return out


func _process(_delta: float) -> void:
	if not panel.visible:
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if corpse == null or not is_instance_valid(corpse) or corpse.is_fading() or not corpse.in_reach(player) \
			or (player and player.has_method("is_dead") and player.is_dead()):
		close()


func _rebuild() -> void:
	for r in _rows.get_children():
		_rows.remove_child(r)
		r.queue_free()
	if corpse.credits > 0:
		_add_row(null, corpse.credits)
	for it in corpse.items:
		_add_row(it, 0)
	panel.size = Vector2(340, UIWindow.HEADER + 6.0 + UIWindow.PAD + 48 + _rows.get_child_count() * (ROW_H + 4) + 8)


func _add_row(it: Item, credits: int) -> void:
	var row := LootRow.new()
	row.item = it
	row.credits = credits
	row.custom_minimum_size = Vector2(0, ROW_H)
	row.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	row.focus_mode = Control.FOCUS_NONE
	row.tooltip_text = it.item_name if it else ""
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 4
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(h)
	var icon := ItemSlot.new(48.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := ""
	var col := UIKit.AMBER
	if it:
		icon.set_item(it)
		text = it.item_name + (" x%d" % it.stack_count if it.stack_count > 1 else "")
		col = it.get_rarity_color()
		if it.slot_type == "quest":            # quest loot: always shown, picked out in quest gold
			col = ItemSlot.QUEST_COLOR
			text += "  (Quest)"
			row.set_meta(&"quest", true)
			for st in ["normal", "hover", "pressed"]:
				row.add_theme_stylebox_override(st, UIKit.box(Color(0.22, 0.17, 0.05, 0.9) if st == "normal" else Color(0.32, 0.25, 0.08, 0.95),
					ItemSlot.QUEST_COLOR, 2, 4.0, 2.0))
	else:
		icon.set_quest_item("Credits", 0)
		text = "%d Credits" % credits
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var l := UIKit.label(text, 20, col, "bold")
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	h.add_child(l)
	row.set_meta(&"label", text)
	row.pressed.connect(_take.bind(row))
	_rows.add_child(row)


func _take(row: LootRow) -> void:
	if corpse == null or not is_instance_valid(corpse):
		return
	if row.item == null:
		corpse.take_credits()
	else:
		corpse.take_item(corpse.items.find(row.item))
	if panel.visible:
		_rebuild()
