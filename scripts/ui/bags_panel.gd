class_name BagsPanel
extends CanvasLayer
## The bags, toggled with B ("toggle_bags") or a click on a bag slot (BagBar); in the shared window frame (UIWindow:
## drag it by its header, Esc closes it). One section per bag -- the backpack ("Grid", Inventory.BAG_SIZE slots), then
## each equipped bag ("Bag1".."Bag3", its own slots) -- 5 slots wide, quest items below, Credits at the bottom. Hover
## for the item tooltip (and, with the character window open, what equipping it would change), right-click a
## consumable to use it, gear to equip it, a bag to put it in a free bag slot; drag gear onto the character sheet's
## slots, a bag onto a bag slot. Opens above the bag slots, bottom right; grows upwards as bags are added.

const COLUMNS := 5
const SLOT := 60.0
const WIDTH := 5 * 60.0 + 4 * 6.0 + 2 * UIWindow.PAD
## the bottom edge it opens at (above the bag slots)
const BOTTOM := 1080.0 - 92.0

var panel: Control
var _sections: VBoxContainer
var _quest_row: HFlowContainer
var _quest_head: Label
var _credits: Label
var _slots: Array[ItemSlot] = []
var _vb: VBoxContainer
var _window: UIWindow


func _ready() -> void:
	layer = 6
	add_to_group(&"bags_panel")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(1920.0 - 24.0 - WIDTH, BOTTOM - 520.0)
	panel.size = Vector2(WIDTH, 520.0)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "bags", "BAGS", "B", UIKit.AMBER, close)
	_window = UIWindow.of(panel)
	_vb = VBoxContainer.new()
	_vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vb.add_theme_constant_override("separation", 8)
	content.add_child(_vb)
	_sections = VBoxContainer.new()
	_sections.name = "Sections"
	_sections.add_theme_constant_override("separation", 6)
	_vb.add_child(_sections)
	_quest_head = UIKit.label("QUEST ITEMS", 15, UIKit.CYAN, "head")
	_vb.add_child(_quest_head)
	_quest_row = HFlowContainer.new()
	_quest_row.add_theme_constant_override("h_separation", 6)
	_quest_row.add_theme_constant_override("v_separation", 6)
	_vb.add_child(_quest_row)
	_vb.add_child(HSeparator.new())
	var cr := HBoxContainer.new()
	_vb.add_child(cr)
	var cl := UIKit.label("CREDITS", 19, UIKit.TEXT_DIM, "bold")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	_credits = UIKit.label("0", 22, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	cr.add_child(_credits)

	var ql := QuestLog.instance()
	ql.inventory_changed.connect(_refresh)
	ql.stats_changed.connect(_refresh)
	ql.bags.changed.connect(_refresh)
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


## Every bag slot shown (backpack first, then the bags in order), for tests.
func all_slots() -> Array[ItemSlot]:
	return _slots


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_bags") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


## Rebuilds the sections for the bags equipped now (the backpack, then bag slots 1..3), keeping slot nodes.
func _fit_sections() -> void:
	var inv := QuestLog.instance().bags
	var want := [["Grid", "BACKPACK", Inventory.BAG_SIZE]]
	for k in Inventory.BAG_SLOTS:
		var b: Item = inv.bags_equipped[k]
		if b:
			want.append(["Bag%d" % (k + 1), b.item_name.to_upper(), Inventory.bag_size(b)])
	var key := str(want)
	if _sections.get_meta(&"key", "") == key:
		return
	_sections.set_meta(&"key", key)
	for c in _sections.get_children():
		_sections.remove_child(c)
		c.queue_free()
	_slots.clear()
	for w: Array in want:
		var head := UIKit.label(String(w[1]), 14, UIKit.TEXT_DIM if w[0] == "Grid" else UIKit.CYAN, "head")
		_sections.add_child(head)
		var grid := GridContainer.new()
		grid.name = w[0]
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		_sections.add_child(grid)
		for i in int(w[2]):
			var s := ItemSlot.new(SLOT)
			s.pressed.connect(_on_slot_pressed)
			s.mouse_entered.connect(func() -> void: _compare(s.item))
			s.mouse_exited.connect(func() -> void: _compare(null))
			grid.add_child(s)
			_slots.append(s)


## The character window's what-would-change rows while a bag item is hovered.
func _compare(item: Item) -> void:
	var sheet := get_tree().get_first_node_in_group(&"character_sheet")
	if sheet and sheet.is_open():
		sheet.compare_with(item)


func _refresh() -> void:
	if not panel.visible:
		return
	var ql := QuestLog.instance()
	_fit_sections()
	for i in _slots.size():
		_slots[i].set_item(ql.bags.get_item(i), i)
	for c in _quest_row.get_children():
		c.queue_free()
	for item_name in ql.quest_items:
		var s := ItemSlot.new(48.0)
		s.set_quest_item(String(item_name), int(ql.quest_items[item_name]))
		_quest_row.add_child(s)
	_quest_head.visible = not ql.quest_items.is_empty()
	_quest_row.visible = not ql.quest_items.is_empty()
	_credits.text = str(ql.credits)
	_window.set_title("BAGS  ·  %d / %d" % [ql.bags.used_slots(), ql.bags.capacity()])
	# grow / shrink to the content, keeping the bottom edge where it is
	_resize.call_deferred()


func _resize() -> void:
	var h := UIWindow.HEADER + 6.0 + _vb.get_combined_minimum_size().y + UIWindow.PAD
	var bottom := panel.position.y + panel.size.y
	panel.size.y = h
	panel.position.y = clampf(bottom - h, 0.0, 1080.0 - h)


func _on_slot_pressed(s: ItemSlot, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT and s.index >= 0:
		ItemSlot.activate(s.index, get_tree().get_first_node_in_group(&"player"))
		_refresh()
