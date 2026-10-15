class_name SettingsPanel
extends CanvasLayer
## Settings window, toggled with O ("toggle_settings", also the minimap's SET button; Esc closes): a checkbox per
## GameSettings option, applied and saved as soon as it's clicked. CombatHud adds it.

const W := 420.0
const LABELS := {"show_swing_timer": "Show swing timer (auto-attack, under the cast bar)"}

var panel: Control
var _boxes: Dictionary = {}


func _ready() -> void:
	layer = 7
	name = "SettingsPanel"
	add_to_group(&"settings_panel")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	var h := 96.0 + 40.0 * LABELS.size()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -W * 0.5
	panel.offset_right = W * 0.5
	panel.offset_top = -h * 0.5
	panel.offset_bottom = h * 0.5
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.CYAN)
	var vb := VBoxContainer.new()
	vb.position = Vector2(22, 18)
	vb.size = Vector2(W - 44, h - 36)
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	vb.add_child(UIKit.label("SETTINGS", 26, UIKit.CYAN, "head_bold"))
	var gs := GameSettings.instance()
	for key in LABELS:
		var cb := CheckBox.new()
		cb.name = key.to_pascal_case()
		cb.text = LABELS[key]
		cb.focus_mode = Control.FOCUS_NONE
		cb.button_pressed = gs.get_bool(key)
		cb.toggled.connect(func(on: bool) -> void: gs.set_value(key, on))
		vb.add_child(cb)
		_boxes[key] = cb
	gs.changed.connect(func(key: String, value: Variant) -> void:
		if _boxes.has(key):
			_boxes[key].set_pressed_no_signal(bool(value)))


func toggle() -> void:
	panel.visible = not panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_settings"):
		toggle()
		get_viewport().set_input_as_handled()
	elif panel.visible and event.is_action_pressed("ui_cancel"):
		panel.visible = false
		get_viewport().set_input_as_handled()
