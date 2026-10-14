class_name GearSlot
extends ItemSlot
## One equipment slot on the character sheet (ported from the 2D gear_slot.gd): shows what's equipped in `slot_type`
## (QuestLog.gear) with the item tooltip, or the slot's name when empty. Right-click unequips into the bags; drop a
## bag item of the matching slot type on it to equip it; drag it onto the bags to unequip.

var slot_type := "primary_weapon"
var _placeholder: Label


func _init(type := "primary_weapon", size_px := 60.0) -> void:
	super(size_px)
	slot_type = type
	_placeholder = UIKit.label(String(Equipment.LABELS.get(type, type)).replace(" ", "\n"), 12, UIKit.TEXT_DIM, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_placeholder.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(_placeholder)
	pressed.connect(func(_s: ItemSlot, button: MouseButton) -> void:
		if button == MOUSE_BUTTON_RIGHT:
			_unequip())


func refresh() -> void:
	set_item(QuestLog.instance().gear.get_item(slot_type))
	_placeholder.visible = item == null
	mouse_filter = Control.MOUSE_FILTER_STOP
	if item == null:
		tooltip_text = String(Equipment.LABELS.get(slot_type, slot_type))


func _make_custom_tooltip(for_text: String) -> Object:
	if item == null:
		return ItemSlot.tooltip_lines(for_text, UIKit.TEXT_DIM, [["Empty", UIKit.TEXT_DIM]])
	return ItemSlot.tooltip_for(item, "Right-click to unequip")


func _get_drag_data(_pos: Vector2) -> Variant:
	if item == null:
		return null
	set_drag_preview(ItemSlot.drag_preview(item))
	return {"source": "gear", "slot_type": slot_type, "item": item}


func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("source") == "bag" and (data.item as Item).slot_type == slot_type


func _drop_data(_pos: Vector2, data: Variant) -> void:
	var ql := QuestLog.instance()
	ql.gear.equip_from(ql.bags, int(data.index))


func _unequip() -> void:
	var ql := QuestLog.instance()
	if item and not ql.gear.unequip_to(ql.bags, slot_type):
		ql.notify.emit("Your bags are full.", "system")
