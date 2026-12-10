class_name ChatBox
extends Control
## The WoW-style chat box (CombatHud adds it bottom left, over the XP bar): a compact panel in the HUD theme -- tabs
## (General: everything; Say: say and emotes; System; Combat: the combat log; Loot), a scrolling history in small
## type (about LINES lines at the default size, each channel in its colour: Chat.CHANNELS) and, while typing, an input
## line. Enter opens the input, Enter sends (Chat.submit: text is said, /commands run), Esc cancels. Idle, the panel
## and its text fade out; a new message, the mouse over it or typing bring it back. The grip in its top right corner
## resizes it (kept in GameSettings chat_size). Said lines also show as speech bubbles over the speaker's head
## (size-to-fit, a few seconds).
## While the input is open, `typing` is set: the player doesn't move or jump on the keys typed.

const FONT := 15
const LINES := 6
const DEFAULT_SIZE := Vector2(440, 190)
const MIN_SIZE := Vector2(300, 112)
const MAX_SIZE := Vector2(900, 620)
const TABS := {"general": "General", "say": "Say", "system": "System", "combat": "Combat", "loot": "Loot"}
## Seconds without a message (mouse away, not typing) before it fades, and how long the fade takes
const IDLE_SECONDS := 12.0
const FADE_SECONDS := 1.5
const BUBBLE_WIDTH := 260.0

## The chat input is open (the player ignores movement keys meanwhile).
static var typing := false

var tab := "general"
var _chat: Chat
var _panel: PanelContainer
var _history: RichTextLabel
var _line: LineEdit
var _tabs := {}
var _grip: Control
var _idle := 0.0
var _resizing := false
var _bubbles: Array = []        # [node, panel, seconds left]
var _bubble_layer: Control


func _ready() -> void:
	_chat = Chat.instance()
	_chat.message_added.connect(_on_message)
	_chat.cleared.connect(_refresh)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var saved: Variant = GameSettings.instance().get_value("chat_size")
	size = DEFAULT_SIZE
	if saved is Vector2:
		size = (saved as Vector2).clamp(MIN_SIZE, MAX_SIZE)
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UIKit.GUNMETAL_DARK, 0.62)
	sb.border_color = Color(UIKit.METAL_DARK, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	sb.corner_detail = 1
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_panel.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	v.add_child(row)
	for id: String in TABS:
		var b := Button.new()
		b.text = TABS[id]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override(&"font_size", 13)
		b.custom_minimum_size = Vector2(0, 20)
		b.pressed.connect(func() -> void: set_tab(id))
		row.add_child(b)
		_tabs[id] = b
	_history = RichTextLabel.new()
	_history.bbcode_enabled = true
	_history.scroll_active = true
	_history.scroll_following = true
	_history.selection_enabled = false
	_history.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_history.add_theme_font_size_override(&"normal_font_size", FONT)
	_history.add_theme_constant_override(&"line_separation", 1)
	_history.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.85))
	_history.add_theme_constant_override(&"outline_size", 3)
	_history.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(_history)
	_line = LineEdit.new()
	_line.visible = false
	_line.max_length = Chat.MAX_TEXT
	_line.placeholder_text = "Say something, or /help"
	_line.add_theme_font_size_override(&"font_size", FONT)
	_line.custom_minimum_size.y = 24
	_line.text_submitted.connect(func(t: String) -> void: submit(t))
	_line.gui_input.connect(_on_input_key)
	v.add_child(_line)
	_grip = Control.new()
	_grip.custom_minimum_size = Vector2(14, 14)
	_grip.size = Vector2(14, 14)
	_grip.mouse_default_cursor_shape = Control.CURSOR_BDIAGSIZE
	_grip.tooltip_text = "Drag to resize"
	_grip.gui_input.connect(_on_grip)
	_grip.draw.connect(func() -> void:
		for i in 3:
			var o := 4.0 + i * 4.0
			_grip.draw_line(Vector2(14 - o, 0), Vector2(14, o), Color(UIKit.METAL_LIGHT, 0.8), 1.0))
	add_child(_grip)
	resized.connect(_layout)
	_layout()
	_bubble_layer = Control.new()
	_bubble_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_layer.top_level = true
	_bubble_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bubble_layer)
	set_tab("general")


func _layout() -> void:
	_grip.position = Vector2(size.x - 14, 0)


## Shows a tab ("general", "say", "system", "combat", "loot").
func set_tab(id: String) -> void:
	if not TABS.has(id):
		return
	tab = id
	for t: String in _tabs:
		_tabs[t].set_pressed_no_signal(t == id)
	_refresh()
	_wake()


func _refresh() -> void:
	_history.clear()
	for m in _chat.for_tab(tab):
		_append(m)


func _append(m: Dictionary) -> void:
	var c: Color = Chat.CHANNELS.get(String(m.channel), {}).get("color", UIKit.TEXT)
	_history.push_color(c)
	_history.add_text(Chat.line(m))
	_history.pop()
	_history.newline()


func _on_message(m: Dictionary) -> void:
	if tab == "general" or String(Chat.CHANNELS.get(String(m.channel), {}).get("tab", "")) == tab:
		_append(m)
	if String(m.channel) == "say":
		var who := _speaker(String(m.sender_id))
		if who:
			bubble(who, String(m.text))
	_wake()


## The node a message's sender is (the local player; an NPC for "npc:<spawn id>" -- Pip's fishing reactions; remote
## players later).
func _speaker(sender_id: String) -> Node3D:
	if sender_id == Chat.local_id():
		return get_tree().get_first_node_in_group(&"player") as Node3D
	if sender_id.begins_with("npc:"):
		for n in get_tree().get_nodes_in_group(&"interactable"):
			if String(n.get("npc_id")) == sender_id.substr(4):
				return n as Node3D
	return null


## Opens the input line (Enter).
func open_input(prefill := "") -> void:
	typing = true
	_line.visible = true
	_line.text = prefill
	_line.grab_focus()
	_line.caret_column = prefill.length()
	_wake()


## Sends what was typed (Enter in the input) and closes the input.
func submit(text: String) -> Dictionary:
	var m := _chat.submit(text)
	cancel_input()
	return m


## Closes the input without sending (Esc).
func cancel_input() -> void:
	typing = false
	_line.text = ""
	_line.release_focus()
	_line.visible = false
	_idle = 0.0


func is_input_open() -> bool:
	return _line.visible


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or typing:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit or Interaction.instance().dialogue_active:
			return
		open_input()
		get_viewport().set_input_as_handled()


func _on_input_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		cancel_input()
		_line.accept_event()


func _on_grip(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_resizing = event.pressed
		if not event.pressed:
			GameSettings.instance().set_value("chat_size", size)
		_grip.accept_event()
	elif event is InputEventMouseMotion and _resizing:
		resize_by(Vector2(event.relative.x, -event.relative.y))
		_grip.accept_event()


## Grows / shrinks the box from its top right (its bottom left stays put), within MIN_SIZE..MAX_SIZE.
func resize_by(d: Vector2) -> void:
	var bottom := position.y + size.y
	var s := (size + d).clamp(MIN_SIZE, MAX_SIZE)
	size = s
	position.y = bottom - s.y
	_wake()


## How many history lines show at the current size (the ~LINES lines of the default).
func visible_lines() -> int:
	var line_h := _history.get_theme_font("normal_font").get_height(FONT) + 1.0
	return int(_history.size.y / line_h)


## The shown tab's lines, as text.
func history_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for m in _chat.for_tab(tab):
		out.append(Chat.line(m))
	return out


## The panel's current opacity (1 awake .. 0 faded).
func opacity() -> float:
	return _panel.modulate.a


func _wake() -> void:
	_idle = 0.0


func _process(delta: float) -> void:
	var hover := get_global_rect().has_point(get_global_mouse_position())
	if typing or hover or _resizing:
		_idle = 0.0
	else:
		_idle += delta
	var target := 1.0 if _idle < IDLE_SECONDS else 0.0
	var a := move_toward(_panel.modulate.a, target, delta / FADE_SECONDS if target == 0.0 else delta * 6.0)
	_panel.modulate.a = a
	_grip.modulate.a = a
	_update_bubbles(delta)


## A speech bubble over `who`'s head: `text` in a small panel sized to fit (wrapping at BUBBLE_WIDTH), for a few seconds.
func bubble(who: Node3D, text: String) -> void:
	for b: Array in _bubbles.duplicate():          # (one bubble per speaker: the new line replaces the old)
		if is_instance_valid(b[0]) and b[0] == who:
			(b[1] as Control).queue_free()
			_bubbles.erase(b)
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.95, 0.9, 0.92)
	sb.border_color = Color(UIKit.METAL_DARK, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 14)
	l.add_theme_color_override(&"font_color", Color(0.1, 0.1, 0.12))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var font := l.get_theme_font("font")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	if w > BUBBLE_WIDTH:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = BUBBLE_WIDTH
	p.add_child(l)
	_bubble_layer.add_child(p)
	p.reset_size()
	_bubbles.append([who, p, 3.5 + text.length() * 0.06])
	_update_bubbles(0.0)


## The bubbles showing: [text, size, on screen].
func bubbles() -> Array:
	var out := []
	for b: Array in _bubbles:
		var p: Control = b[1]
		out.append([(p.get_child(0) as Label).text, p.size, p.visible])
	return out


func _update_bubbles(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for b: Array in _bubbles.duplicate():
		var p: Control = b[1]
		b[2] -= delta
		if b[2] <= 0.0 or not is_instance_valid(b[0]):      # (its speaker gone: freed with the city, or the crowd's)
			p.queue_free()
			_bubbles.erase(b)
			continue
		var who: Node3D = b[0]
		p.modulate.a = clampf(b[2] / 0.4, 0.0, 1.0)
		var head := who.global_position + Vector3.UP * 2.15
		if cam == null or cam.is_position_behind(head):
			p.visible = false
			continue
		p.visible = true
		p.reset_size()
		p.position = cam.unproject_position(head) - Vector2(p.size.x * 0.5, p.size.y)
