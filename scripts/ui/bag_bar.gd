class_name BagBar
extends Control
## WoW's bag slots, bottom right of the HUD: the backpack, then the three bag slots (Inventory.bags_equipped) that
## Trader Sol's bags go into. A click opens / closes the bags (BagsPanel); drop a bag from the bags on an empty slot
## to equip it; right-click an equipped bag to take it off (only when it's empty). The backpack shows the free slots
## left across all bags.

const SLOT := 46.0
const GAP := 6.0


## One bag slot (index -1 = the backpack).
class BagButton extends Control:
	var index := -1
	var _hover := false
	var _free: Label

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw())

	func _ready() -> void:
		_free = UIKit.label("", 13, UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
		_free.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_free.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_free.offset_right = -3
		_free.offset_bottom = -1
		add_child(_free)

	func bag() -> Item:
		return QuestLog.instance().bags.bags_equipped[index] if index >= 0 else null

	func refresh() -> void:
		var inv := QuestLog.instance().bags
		_free.text = "%d" % (inv.capacity() - inv.used_slots()) if index < 0 else ""
		var b := bag()
		tooltip_text = "Backpack" if index < 0 else (b.item_name if b else "Empty bag slot")
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var b := bag()
		var tex := UIIcons.ui("Backpack") if index < 0 else (UIIcons.ui(b.item_name) if b else UIIcons.ui("Bag Slot"))
		if tex:
			draw_texture_rect(tex, r, false, Color(1, 1, 1, 1.0 if (index < 0 or b) else 0.45))
		var bp := get_tree().get_first_node_in_group(&"bags_panel") if is_inside_tree() else null
		if bp and bp.is_open():
			draw_rect(r.grow(-1.0), Color(UIKit.AMBER, 0.9), false, 2.0)
		elif _hover:
			draw_rect(r.grow(-1.0), Color(1, 1, 1, 0.35), false, 1.0)

	func _make_custom_tooltip(_t: String) -> Object:
		var inv := QuestLog.instance().bags
		if index < 0:
			return UIKit.tooltip("Backpack  [B]\n%d slots  ·  %d free in all bags" % [Inventory.BAG_SIZE, inv.capacity() - inv.used_slots()])
		var b := bag()
		if b == null:
			return UIKit.tooltip("Empty bag slot\nDrop a bag here (Trader Sol sells them)")
		return UIKit.tooltip("%s\n%d slots\nRight-click to take it off (when empty)" % [b.item_name, Inventory.bag_size(b)])

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				MicroMenu.send_action("toggle_bags")
				accept_event()
			elif event.button_index == MOUSE_BUTTON_RIGHT and index >= 0 and bag():
				QuestLog.instance().bags.unequip_bag(index)
				accept_event()

	func _can_drop_data(_p: Vector2, data: Variant) -> bool:
		return index >= 0 and bag() == null and data is Dictionary and data.get("source") == "bag" \
			and Inventory.bag_size(data.get("item")) > 0

	func _drop_data(_p: Vector2, data: Variant) -> void:
		QuestLog.instance().bags.equip_bag(int(data.index), index)


var buttons: Array[BagButton] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(width(), SLOT)
	for i in Inventory.BAG_SLOTS + 1:
		var b := BagButton.new()
		b.name = "Backpack" if i == 0 else "BagSlot%d" % i
		b.index = i - 1
		# WoW order: the backpack on the far right, bag 1 next to it
		b.position = Vector2((Inventory.BAG_SLOTS - i) * (SLOT + GAP), 0)
		b.size = Vector2(SLOT, SLOT)
		add_child(b)
		buttons.append(b)
	var ql := QuestLog.instance()
	ql.inventory_changed.connect(refresh)
	ql.bags.changed.connect(refresh)
	refresh.call_deferred()


static func width() -> float:
	return (Inventory.BAG_SLOTS + 1) * (SLOT + GAP) - GAP


func refresh() -> void:
	for b in buttons:
		b.refresh()


func _process(_delta: float) -> void:
	for b in buttons:
		b.queue_redraw()            # (the open-bags highlight)
