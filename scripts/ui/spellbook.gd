class_name Spellbook
extends CanvasLayer
## The spellbook (ported from the 2D spellbook.gd / spellbook_slot.gd), toggled with P ("toggle_spellbook"; Esc
## closes): every ability of the player's class, sorted by unlock level, one tab per spec route (abilities with a
## spec_id; "General" for the rest, so a class's routes get their own tabs once they exist in the data). Each entry:
## icon, name, cost / cast / range / cooldown line, and either the level it unlocks at (dimmed, can't be dragged) or
## "drag to your bar". Drag an unlocked entry onto an action-bar slot to place it there. Hover for the tooltip.

const W := 560.0
const H := 640.0

var panel: Control
var _title: Label
var _tabs: HBoxContainer
var _list: VBoxContainer
var _tab := ""
var _player: Node


## One spellbook entry; drag source for the action bar.
class SpellEntry extends PanelContainer:
	var ability: Ability
	var locked := false
	var caster: Node

	func _get_drag_data(_pos: Vector2) -> Variant:
		if locked:
			return null
		set_drag_preview(ActionSlot.drag_preview(ability))
		return {"source": "spellbook", "ability": ability}

	func _make_custom_tooltip(_for_text: String) -> Object:
		return ability.tooltip(caster.stats, caster.resource.display_name, caster.stats.level) if caster else ability.tooltip(null)


func _ready() -> void:
	layer = 6
	add_to_group(&"spellbook")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 60
	panel.offset_right = 60 + W
	panel.offset_top = -H * 0.5
	panel.offset_bottom = H * 0.5
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.CYAN)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 20)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	m.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	_title = UIKit.label("SPELLBOOK", 26, UIKit.CYAN, "head_bold")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	header.add_child(UIKit.label("[P]", 16, UIKit.TEXT_DIM, "mono"))
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	vb.add_child(_tabs)
	vb.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	vb.add_child(UIKit.label("Drag an ability onto your action bar. Drag it off the bar to clear the slot.", 15, UIKit.TEXT_DIM, "medium"))
	QuestLog.instance().stats_changed.connect(func() -> void:
		if panel.visible:
			_refresh())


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


## The entry for `ability_name` (tests), or null.
func entry(ability_name: String) -> SpellEntry:
	for e in _list.get_children():
		if e is SpellEntry and (e as SpellEntry).ability.ability_name == ability_name:
			return e
	return null


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_spellbook") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	if _player == null or _player.get("abilities") == null:
		return
	var known: Array[Ability] = _player.abilities.known
	var level: int = _player.stats.level
	_title.text = "SPELLBOOK  ·  %s" % String(_player.stats.class_data.get("display_name", "")).to_upper()
	# tabs: General + one per spec route that has abilities
	var tab_ids: Array[String] = [""]
	for a in known:
		if a.spec_id != "" and not tab_ids.has(a.spec_id):
			tab_ids.append(a.spec_id)
	if not tab_ids.has(_tab):
		_tab = ""
	for c in _tabs.get_children():
		c.queue_free()
	var routes: Dictionary = _player.stats.class_data.get("routes", {})
	for id in tab_ids:
		var b := Button.new()
		b.text = "GENERAL" if id == "" else String(routes.get(id, {}).get("display_name", id.capitalize())).to_upper()
		b.toggle_mode = true
		b.button_pressed = id == _tab
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_tab = id
			_refresh())
		_tabs.add_child(b)
	_tabs.visible = tab_ids.size() > 1
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var shown := known.filter(func(a: Ability) -> bool: return a.spec_id == _tab)
	shown.sort_custom(func(a: Ability, b: Ability) -> bool: return a.unlock_level < b.unlock_level)
	for a: Ability in shown:
		_list.add_child(_entry(a, level))


func _entry(a: Ability, level: int) -> SpellEntry:
	var e := SpellEntry.new()
	e.ability = a
	e.caster = _player
	e.locked = not a.is_unlocked(level)
	e.tooltip_text = a.ability_name
	e.mouse_default_cursor_shape = Control.CURSOR_ARROW if e.locked else Control.CURSOR_DRAG
	e.add_theme_stylebox_override("panel", UIKit.box(Color(0.04, 0.045, 0.05, 0.9), UIKit.METAL_DARK if e.locked else UIKit.CYAN_DIM, 1, 6.0, 8.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_child(h)
	var icon := ActionSlot.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.key_text = ""
	h.add_child(icon)
	icon.ready.connect(icon.set_ability.bind(a))          # (its labels exist once it's in the tree)
	if e.locked:
		icon.ready.connect(icon.set_state.bind(0.0, "", "locked"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(vb)
	vb.add_child(UIKit.label(a.ability_name, 22, UIKit.TEXT_DIM if e.locked else a.icon_color.lightened(0.2), "head_bold"))
	var bits := PackedStringArray()
	if a.cost > 0.0:
		bits.append("%.0f %s" % [a.cost, _player.resource.display_name])
	bits.append("%.1f sec cast" % a.cast_time if a.cast_time > 0.0 else "Instant")
	if a.cast_range > 0.0:
		bits.append("%.0f m" % a.cast_range)
	bits.append("%.0fs cd" % a.cooldown)
	vb.add_child(UIKit.label("  ·  ".join(bits), 16, UIKit.TEXT_DIM, "medium"))
	vb.add_child(UIKit.label("Requires level %d" % a.unlock_level if e.locked else "Drag to your bar",
			16, UIKit.HEALTH_ENEMY.lightened(0.2) if e.locked else UIKit.AMBER_DIM, "bold"))
	e.modulate = Color(1, 1, 1, 0.55) if e.locked else Color.WHITE
	return e
