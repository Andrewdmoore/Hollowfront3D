class_name BagsPanel
extends CanvasLayer
## The bags (ported from the 2D bag.gd), toggled with B ("toggle_bags"; Esc closes): the Inventory's slots (20, more
## with bag upgrades) in a grid 5 wide, quest items below, Credits at the bottom. Hover for the item tooltip, right-click a consumable to use
## it or gear to equip it, drag gear onto the character sheet's slots. Bottom right, above the XP bar, like WoW's backpack.

const COLUMNS := 5
const SLOT := 60.0

var panel: Control
var _grid: GridContainer
var _quest_row: HFlowContainer
var _quest_head: Label
var _credits: Label
var _slots: Array[ItemSlot] = []


func _ready() -> void:
	layer = 6
	add_to_group(&"bags_panel")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -404
	panel.offset_right = -24
	panel.offset_top = -600
	panel.offset_bottom = -132
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.AMBER)

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 18)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	m.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	var title := UIKit.label("BAGS", 24, UIKit.AMBER, "head_bold")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UIKit.label("[B]", 16, UIKit.TEXT_DIM, "mono"))
	vb.add_child(HSeparator.new())
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(_grid)
	_fit_slots(Inventory.BAG_SIZE)
	_quest_head = UIKit.label("QUEST ITEMS", 15, UIKit.CYAN, "head")
	vb.add_child(_quest_head)
	_quest_row = HFlowContainer.new()
	_quest_row.add_theme_constant_override("h_separation", 6)
	_quest_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(_quest_row)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)
	vb.add_child(HSeparator.new())
	var cr := HBoxContainer.new()
	vb.add_child(cr)
	var cl := UIKit.label("CREDITS", 19, UIKit.TEXT_DIM, "bold")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	_credits = UIKit.label("0", 22, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	cr.add_child(_credits)

	var ql := QuestLog.instance()
	ql.inventory_changed.connect(_refresh)
	ql.stats_changed.connect(_refresh)
	ql.quest_state_changed.connect(func(_id: String) -> void: _refresh())


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


func open() -> void:
	panel.visible = true
	_refresh()


func close() -> void:
	panel.visible = false


func slot(index: int) -> ItemSlot:
	return _slots[index]


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_bags") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


## One ItemSlot per bag slot (bag upgrades add rows; the panel grows upwards).
func _fit_slots(n: int) -> void:
	while _slots.size() < n:
		var s := ItemSlot.new(SLOT)
		s.pressed.connect(_on_slot_pressed)
		_grid.add_child(s)
		_slots.append(s)
	while _slots.size() > n:
		var s: ItemSlot = _slots.pop_back()
		s.queue_free()
	panel.offset_top = -600 - ceili(float(n - Inventory.BAG_SIZE) / COLUMNS) * (SLOT + 6)


func _refresh() -> void:
	if not panel.visible:
		return
	var ql := QuestLog.instance()
	_fit_slots(ql.bags.capacity())
	for i in _slots.size():
		_slots[i].set_item(ql.bags.get_item(i), i)
	for c in _quest_row.get_children():
		c.queue_free()
	for item_name in ql.quest_items:
		var s := ItemSlot.new(48.0)
		s.set_quest_item(String(item_name), int(ql.quest_items[item_name]))
		_quest_row.add_child(s)
	_quest_head.visible = not ql.quest_items.is_empty()
	_credits.text = str(ql.credits)


func _on_slot_pressed(s: ItemSlot, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT and s.index >= 0:
		ItemSlot.activate(s.index, get_tree().get_first_node_in_group(&"player"))
		_refresh()
