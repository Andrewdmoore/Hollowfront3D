class_name CharacterSheet
extends CanvasLayer
## Character sheet, toggled with C ("toggle_character"; Esc closes): class, level and stats on the left, XP progress
## and Credits, and the bags grid on the right -- the Inventory's slots (QuestLog.bags: loot and reward items, with
## their tooltips; right-click uses a consumable) followed by quest items with their counts. B opens the bags alone
## (BagsPanel).

const BAG_COLUMNS := 5
const BAG_SLOTS := 20
const SLOT := 60.0

var panel: Control
var _title: Label
var _stats: VBoxContainer
var _xp: Label
var _xp_bar: ProgressBar
var _credits: Label
var _bags: GridContainer


func _ready() -> void:
	layer = 6
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -400
	panel.offset_right = 400
	panel.offset_top = -280
	panel.offset_bottom = 280
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.AMBER)

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 22)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	_title = UIKit.label("CHARACTER", 26, UIKit.AMBER, "head_bold")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	header.add_child(UIKit.label("[C]", 16, UIKit.TEXT_DIM, "mono"))
	vb.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 24)
	vb.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 340
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	left.add_child(UIKit.label("ATTRIBUTES", 17, UIKit.CYAN, "head"))
	_stats = VBoxContainer.new()
	_stats.add_theme_constant_override("separation", 2)
	left.add_child(_stats)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(spacer)
	left.add_child(UIKit.label("EXPERIENCE", 17, UIKit.CYAN, "head"))
	_xp_bar = UIKit.bar(UIKit.AMBER)
	_xp_bar.custom_minimum_size.y = 16
	left.add_child(_xp_bar)
	_xp = UIKit.label("", 17, UIKit.TEXT, "mono")
	left.add_child(_xp)
	left.add_child(HSeparator.new())
	var cr := HBoxContainer.new()
	left.add_child(cr)
	var cl := UIKit.label("CREDITS", 20, UIKit.TEXT_DIM, "bold")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	_credits = UIKit.label("0", 24, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	cr.add_child(_credits)

	cols.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(UIKit.label("BAGS", 17, UIKit.CYAN, "head"))
	_bags = GridContainer.new()
	_bags.name = "Bags"
	_bags.columns = BAG_COLUMNS
	_bags.add_theme_constant_override("h_separation", 6)
	_bags.add_theme_constant_override("v_separation", 6)
	right.add_child(_bags)

	var ql := QuestLog.instance()
	ql.stats_changed.connect(_refresh)
	ql.quest_state_changed.connect(func(_id: String) -> void: _refresh())
	ql.inventory_changed.connect(_refresh)


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		_refresh()


func close() -> void:
	panel.visible = false


## The Credits figure as shown.
func credits_text() -> String:
	return _credits.text


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_character") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	var ql := QuestLog.instance()
	var lvl := PlayerStats.level_for_xp(ql.xp)
	var prog := PlayerStats.xp_progress(ql.xp)
	_xp_bar.max_value = prog.y
	_xp_bar.value = prog.x
	_xp.text = "Level %d — %d/%d (%.1f%%)" % [lvl, int(prog.x), int(prog.y), 100.0 * prog.x / prog.y]
	_credits.text = str(ql.credits)

	for c in _stats.get_children():
		c.queue_free()
	var player := get_tree().get_first_node_in_group(&"player")
	var stats: PlayerStats = player.get("stats") if player else null
	if stats:
		_title.text = "%s  ·  LEVEL %d" % [String(stats.class_data.get("display_name", "Operator")).to_upper(), stats.level]
		for row in [["Health", stats.max_health], ["Power", stats.power], ["Precision", stats.precision],
				["Vitality", stats.vitality], ["Synapse", stats.synapse]]:
			_stats.add_child(_stat_row(row[0], "%d" % int(row[1])))

	for c in _bags.get_children():
		c.queue_free()
	var quest_names := ql.quest_items.keys()
	var total := maxi(BAG_SLOTS, ceili(float(Inventory.BAG_SIZE + quest_names.size()) / BAG_COLUMNS) * BAG_COLUMNS)
	for i in total:
		var s := ItemSlot.new(SLOT)
		if i < Inventory.BAG_SIZE:
			s.set_item(ql.bags.get_item(i), i)
			s.pressed.connect(_on_slot_pressed)
		elif i - Inventory.BAG_SIZE < quest_names.size():
			var item_name := String(quest_names[i - Inventory.BAG_SIZE])
			s.set_quest_item(item_name, int(ql.quest_items[item_name]))
		_bags.add_child(s)


func _stat_row(stat_name: String, value: String) -> Control:
	var h := HBoxContainer.new()
	var n := UIKit.label(stat_name, 20, UIKit.TEXT, "medium")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	h.add_child(UIKit.label(value, 20, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT))
	return h


func _on_slot_pressed(s: ItemSlot, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT and s.index >= 0:
		QuestLog.instance().bags.use_item(s.index, get_tree().get_first_node_in_group(&"player"))
