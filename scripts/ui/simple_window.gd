class_name SimpleWindow
extends CanvasLayer
## A plain text window in the shared frame (UIWindow): Talents and Social / Party (placeholders until those systems are
## ported) and Help (the keybinds). Toggled by its input action; Esc closes it. CombatHud adds them.

var panel: Control
var _body: VBoxContainer


## id: the UIWindow id and node name; action: the toggle input action; lines: [text, colour, size] rows.
static func make(id: String, title: String, key: String, action: String, accent: Color, size: Vector2, lines: Array) -> SimpleWindow:
	var w := SimpleWindow.new()
	w.name = id.to_pascal_case() + "Window"
	w.set_meta(&"spec", [id, title, key, action, accent, size, lines])
	return w


func _ready() -> void:
	layer = 7
	var spec: Array = get_meta(&"spec")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	var size: Vector2 = spec[5]
	panel.position = (Vector2(1920, 1080) - size) * 0.5
	panel.size = size
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, spec[0], spec[1], spec[2], spec[4], close)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	for l: Array in spec[6]:
		var lab := UIKit.label(String(l[0]), int(l[2]) if l.size() > 2 else 17, l[1], "head_bold" if l.size() > 3 else "medium")
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(lab)


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	panel.visible = not panel.visible


func close() -> void:
	panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(String((get_meta(&"spec") as Array)[3])) and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()
