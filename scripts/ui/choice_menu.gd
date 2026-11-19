class_name ChoiceMenu
extends CanvasLayer
## A small window of choices in the shared frame (UIWindow): the maglev's destinations (O42Tram), a lift's floors, the
## shuttle's "Fly to Outpost-42?" (ShuttleFlight). ChoiceMenu.open(tree, title, line, options, on_pick, source): one
## button per option, and Cancel; on_pick(index) -- or on_pick(-1) when cancelled, closed (Esc / X) or when the player
## walks more than WALK_AWAY from `source`. One at a time: opening another closes the first. Tests: current(tree).pick(i).

const WALK_AWAY := 6.0

var _panel: Control
var _on_pick := Callable()
var _source: Node3D
var _done := false
var options: Array[String] = []


static func current(tree: SceneTree) -> ChoiceMenu:
	return tree.get_first_node_in_group(&"choice_menu") as ChoiceMenu


static func open(tree: SceneTree, title: String, line: String, opts: Array[String], on_pick: Callable, source: Node3D = null,
		disabled: Array[int] = []) -> ChoiceMenu:
	var old := current(tree)
	if old:
		old.close()
	var m := ChoiceMenu.new()
	m._on_pick = on_pick
	m._source = source
	m.options = opts
	tree.current_scene.add_child(m)
	m._build(title, line, disabled)
	return m


func _build(title: String, line: String, disabled: Array[int]) -> void:
	name = "ChoiceMenu"
	layer = 8
	add_to_group(&"choice_menu")
	_panel = Control.new()
	_panel.name = "Panel"
	_panel.theme = load("res://assets/ui/ui_theme.tres")
	var h := 120.0 + 46.0 * (options.size() + 1)
	_panel.size = Vector2(440, h)
	_panel.position = Vector2(80, 180)
	add_child(_panel)
	var content := UIWindow.frame(_panel, "choice", title.to_upper(), "", UIKit.CYAN, close)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 6)
	content.add_child(vb)
	if line != "":
		var l := UIKit.label(line, 16, UIKit.TEXT_DIM, "medium")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(l)
	for i in options.size():
		var b := Button.new()
		b.name = "Option%d" % i
		b.text = options[i]
		b.custom_minimum_size = Vector2(0, 40)
		b.disabled = i in disabled
		b.pressed.connect(pick.bind(i))
		vb.add_child(b)
	var c := Button.new()
	c.name = "Cancel"
	c.text = "Cancel"
	c.custom_minimum_size = Vector2(0, 36)
	c.pressed.connect(close)
	vb.add_child(c)


func _process(_delta: float) -> void:
	if _source and is_instance_valid(_source):
		var p := Interaction.instance().get_player()
		if p and p.global_position.distance_to(_source.global_position) > WALK_AWAY:
			close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Picks option `i` (the buttons; tests).
func pick(i: int) -> void:
	if _done:
		return
	_done = true
	var cb := _on_pick
	queue_free()
	remove_from_group(&"choice_menu")
	if cb.is_valid():
		cb.call(i)


func close() -> void:
	if _done:
		return
	_done = true
	queue_free()
	remove_from_group(&"choice_menu")
	if _on_pick.is_valid():
		_on_pick.call(-1)
