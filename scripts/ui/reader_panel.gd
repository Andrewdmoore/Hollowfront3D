class_name ReaderPanel
extends CanvasLayer
## A framed text panel for things you read or inspect in the world -- Ash Echo datapads, Kassius' verse fragments,
## easter eggs, Vex's ledger, an opened cache -- and for re-reading them from the collection panel (J). Esc, F or
## Close shuts it; walking away from what you're reading closes it too (Interaction.force_close).
## Access: ReaderPanel.instance() (created under /root on first use, like Interaction).

const WIDTH := 640.0

static var _instance: ReaderPanel

var _panel: Panel
var _title: Label
var _subtitle: Label
var _body: Label
var _close: Button


static func instance() -> ReaderPanel:
	if _instance == null or not is_instance_valid(_instance):
		_instance = ReaderPanel.new()
		_instance.name = "ReaderPanel"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


func _init() -> void:
	layer = 12
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)
	_panel = Panel.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -WIDTH * 0.5
	_panel.offset_right = WIDTH * 0.5
	_panel.offset_top = -230.0
	_panel.offset_bottom = 230.0
	root.add_child(_panel)
	UIKit.decorate(_panel, UIKit.CYAN)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30.0
	v.offset_right = -30.0
	v.offset_top = 22.0
	v.offset_bottom = -22.0
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	_title = UIKit.label("", 26, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_title)
	_subtitle = UIKit.label("", 16, UIKit.CYAN, "head", HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_subtitle)
	_body = UIKit.label("", 18, UIKit.TEXT, "medium")
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	_close = Button.new()
	_close.text = "Close  [Esc]"
	_close.custom_minimum_size = Vector2(200, 38)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(close)
	v.add_child(_close)
	_panel.visible = false


func _ready() -> void:
	Interaction.instance().force_close.connect(_on_force_close)


func is_open() -> bool:
	return _panel.visible


func text() -> String:
	return _body.text


func title() -> String:
	return _title.text


## Shows `body` under `title` (and a line of `subtitle`). `source`: the world object being read (it's kept as the
## Interaction's current node, so walking away closes the panel); null when opened from a menu.
func open(title_text: String, subtitle_text: String, body: String, source: Node = null) -> void:
	_title.text = title_text
	_subtitle.text = subtitle_text
	_subtitle.visible = subtitle_text != ""
	_body.text = body
	_panel.visible = true
	if source:
		Interaction.instance().open(source)


func close() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	Interaction.instance().close()


func _on_force_close() -> void:
	_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not _panel.visible:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact"):
		close()
		get_viewport().set_input_as_handled()
