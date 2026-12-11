class_name BankWindow
extends MmoWindow
## The vault (Bank), opened at a vault terminal (MmoKiosk): a grid of its slots (ItemSlot: icon, tooltip), right-click
## one to take it into your bags; with the vault open, right-clicking a bag item stores it (ItemSlot.activate). The
## Ashfall strongbox shows only the first Bank.ASHFALL_SLOTS. BUY SLOTS adds a row (Bank.ROW_COSTS). The bags open
## beside it. Shared by every character on this PC.

const W := 640.0
const H := 600.0
const SLOT := 56.0
var limit := -1
var _who: Node3D
var _grid: GridContainer
var _info: Label
var _buy: Button
var _msg: Label
var _slots: Array[ItemSlot] = []


func _ready() -> void:
	add_to_group(&"bank_window")
	var c := build("bank", "VAULT", "", "", Vector2(W, H), UIKit.AMBER)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	c.add_child(vb)
	_info = UIKit.label("", 16, UIKit.TEXT, "medium")
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_info)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 8
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)
	_buy = Button.new()
	_buy.name = "BuySlots"
	_buy.custom_minimum_size = Vector2(240, 36)
	_buy.pressed.connect(func() -> void:
		_msg.text = Bank.buy_row()
		refresh())
	row.add_child(_buy)
	_msg = UIKit.label("", 15, UIKit.AMBER, "medium")
	_msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_msg)
	Bank.changed_hook.append(_on_bank_changed)
	QuestLog.instance().inventory_changed.connect(func() -> void:
		if is_open():
			refresh())
	Interaction.instance().force_close.connect(close)


func _exit_tree() -> void:
	Bank.changed_hook.erase(_on_bank_changed)


func _on_bank_changed() -> void:
	if is_open():
		refresh()


func open(who: Node3D, slot_limit := -1) -> void:
	_who = who
	limit = slot_limit
	UIWindow.of(panel).set_title(String(who.get("display_name") if who else "Vault").to_upper())
	_msg.text = ""
	QuestLog.instance().set_flag("bank_opened")
	show_window()
	var bags := get_tree().get_first_node_in_group(&"bags_panel")
	if bags and bags.has_method("open"):
		bags.open()


func close() -> void:
	super.close()
	if Interaction.instance().dialogue_active and _who and Interaction.instance().current == _who:
		Interaction.instance().close()


func usable() -> int:
	return Bank.capacity() if limit < 0 else mini(limit, Bank.capacity())


func refresh() -> void:
	var n := usable()
	_info.text = ("Your vault: %d / %d slots used. Shared by every character on this PC. Right-click a bag item to store it; right-click here to take it back." \
		% [Bank.used(), Bank.capacity()]) if limit < 0 else \
		("Ashfall's strongbox: the first %d slots of your vault (the rest are kept at Outpost-42's bank)." % n)
	while _slots.size() < n:
		var s := ItemSlot.new(SLOT)
		s.name = "Vault_%d" % _slots.size()
		s.pressed.connect(_on_slot)
		_grid.add_child(s)
		_slots.append(s)
	for i in _slots.size():
		_slots[i].visible = i < n
		if i < n:
			_slots[i].set_item(Bank.get_item(i), i)
	var cost := Bank.next_row_cost()
	_buy.visible = limit < 0
	_buy.text = ("BUY %d SLOTS (%d cr)" % [Bank.ROW, cost]) if cost >= 0 else "VAULT FULLY UPGRADED"
	_buy.disabled = cost < 0 or QuestLog.instance().credits < cost


func _on_slot(s: ItemSlot, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		_msg.text = Bank.withdraw(_slots.find(s))
		refresh()


## Right-click from the bags while open (ItemSlot.activate).
func deposit(bag_index: int) -> void:
	_msg.text = Bank.deposit(bag_index, limit)
	refresh()
