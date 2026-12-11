class_name MmoWindow
extends CanvasLayer
## The shared shell of the MMO systems' windows (reputation, achievements, quartermaster, vault): a panel in the HUD's
## window frame (UIWindow: header, drag, saved position, Esc closes the newest), toggled by its input action (empty:
## opened by something else), redrawn by refresh() whenever it opens.

var panel: Control
var content: Control
var _action := ""


func build(id: String, title: String, key: String, action: String, size: Vector2, accent := UIKit.AMBER) -> Control:
	layer = 6
	_action = action
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = (Vector2(1920, 1080) - size) * 0.5
	panel.size = size
	panel.visible = false
	add_child(panel)
	content = UIWindow.frame(panel, id, title, key, accent, close)
	return content


func is_open() -> bool:
	return panel != null and panel.visible


func toggle() -> void:
	if is_open():
		close()
	else:
		show_window()


func show_window() -> void:
	panel.visible = true
	UIWindow.raise(panel)
	refresh()


func close() -> void:
	if panel:
		panel.visible = false


func refresh() -> void:
	pass


func _unhandled_input(event: InputEvent) -> void:
	if _action != "" and event.is_action_pressed(_action) and not event.is_echo() and not ChatBox.typing \
			and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


static func clear(c: Node) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


## A dark card row with a thin border (a faction, an achievement, a reward).
static func card(min_h := 64.0, border := UIKit.METAL_DARK) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, min_h)
	p.add_theme_stylebox_override(&"panel", UIKit.box(Color(0.05, 0.055, 0.062, 0.92), border, 1, 5.0, 10.0))
	return p
