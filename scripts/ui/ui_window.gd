class_name UIWindow
extends Control
## The one window frame every HUD window uses (bags, character, spellbook, quest log, collections, map, vendor, loot,
## dialogue, the Wanted Board, settings, talents / social / help): the HudFrame plate, a header bar (title in the
## window's accent, its keybind, a close button), then the window's content. The header drags the window; where it
## was left is kept (GameSettings "window:<id>") and restored next time. Esc closes the most recently opened (or
## clicked) window only -- one per press, newest first.
##   var content := UIWindow.frame(panel, "bags", "BAGS", "B", UIKit.AMBER, close)   # panel: the window's Control
## frame() turns the panel into a top-left-anchored, fixed-size window (its current rect), adds this node (the chrome)
## under it and returns the content area below the header. With reparent = false (scene-built windows: the dialogue
## box) nothing is reparented: the panel grows upwards by the header's height, its children start under it.
## make_resizable(minimum) adds a grip in the bottom-right corner; the size is kept like the place
## (GameSettings "window_size:<id>").

signal moved
signal resized_by_user

const HEADER := 44.0
const PAD := 16.0
const GRIP := 20.0

## Open windows, oldest first (their panels).
static var _open: Array[Control] = []

var panel: Control
var id := ""
var on_close: Callable
var header: Control
var title_label: Label
var key_label: Label
var close_button: Button
var _drag := false
var _drag_from := Vector2.ZERO
var grip: Control
var min_size := Vector2.ZERO
var _resizing := false


## Frames `panel` (already in the tree) as a window; returns the content area (reparent false: the panel itself, its
## children left where they are).
static func frame(p: Control, window_id: String, title: String, key := "", accent := UIKit.AMBER, close_cb := Callable(),
		reparent := true) -> Control:
	var w := UIWindow.new()
	w.name = "Window"
	w.panel = p
	w.id = window_id
	w.on_close = close_cb
	var r := p.get_rect()
	if not reparent:
		r.size.y += HEADER
		r.position.y -= HEADER
		for c in p.get_children():
			if c is Control:
				var cc := c as Control
				if cc.anchor_bottom > cc.anchor_top:
					cc.offset_top += HEADER        # (stretched: keep its bottom, start it under the header)
				else:
					cc.position.y += HEADER
	p.set_anchors_preset(Control.PRESET_TOP_LEFT)
	p.grow_horizontal = Control.GROW_DIRECTION_END
	p.grow_vertical = Control.GROW_DIRECTION_END
	p.position = r.position
	p.size = r.size
	if p is Panel:
		p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var hf := HudFrame.new()
	hf.name = "HudFrame"
	hf.accent = accent
	hf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.add_child(hf)
	p.move_child(hf, 0)
	w.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(w)
	p.move_child(w, 1)
	w._build(title, key, accent)
	var content: Control = p                  # (not reparenting: the panel's own children stay its content)
	if reparent:
		content = Control.new()
		content.name = "Content"
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = PAD
		content.offset_right = -PAD
		content.offset_top = HEADER + 6.0
		content.offset_bottom = -PAD + 2.0
		p.add_child(content)
	var saved: Variant = GameSettings.instance().get_value("window:" + window_id)
	if saved is Vector2:
		p.position = saved
		w._clamp()
	p.visibility_changed.connect(w._on_visibility)
	if p.visible:
		w._on_visibility()
	return content


## The window chrome of `p` (null if it isn't a UIWindow).
static func of(p: Control) -> UIWindow:
	return p.get_node_or_null("Window") as UIWindow


## The most recent open window's panel (null when none is open).
static func top() -> Control:
	for i in range(_open.size() - 1, -1, -1):
		if is_instance_valid(_open[i]) and _open[i].is_visible_in_tree():
			return _open[i]
	return null


static func open_windows() -> Array[Control]:
	var out: Array[Control] = []
	for c in _open:
		if is_instance_valid(c) and c.is_visible_in_tree():
			out.append(c)
	return out


## Puts `p` on top of the Esc order (a click on it, or opening it).
static func raise(p: Control) -> void:
	_open.erase(p)
	_open.append(p)


## Lets the window be resized (down to `minimum`, up to the screen) by dragging the grip in its bottom-right corner;
## restores the size it was left at.
func make_resizable(minimum: Vector2) -> void:
	min_size = minimum
	grip = Control.new()
	grip.name = "ResizeGrip"
	grip.tooltip_text = "Drag to resize"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	grip.offset_left = -GRIP - 2.0
	grip.offset_top = -GRIP - 2.0
	grip.offset_right = -2.0
	grip.offset_bottom = -2.0
	grip.draw.connect(func() -> void:
		for i in 3:
			var d := 5.0 + i * 5.0
			grip.draw_line(Vector2(GRIP - d, GRIP - 2.0), Vector2(GRIP - 2.0, GRIP - d), Color(UIKit.METAL_LIGHT, 0.7), 1.5))
	grip.gui_input.connect(_on_grip_input)
	panel.add_child(grip)                      # (last: over the content)
	var saved: Variant = GameSettings.instance().get_value("window_size:" + id)
	if saved is Vector2:
		set_window_size(saved)


## Sets the window's size, kept between min_size and the screen.
func set_window_size(s: Vector2) -> void:
	var vp := panel.get_viewport_rect().size
	panel.size = Vector2(clampf(s.x, min_size.x, maxf(min_size.x, vp.x)), clampf(s.y, min_size.y, maxf(min_size.y, vp.y)))
	_clamp()


func _on_grip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_resizing = true
			_drag_from = (event as InputEventMouse).global_position - panel.size
			raise(panel)
		elif _resizing:
			_resizing = false
			GameSettings.instance().set_value("window_size:" + id, panel.size)
			resized_by_user.emit()
		grip.accept_event()
	elif event is InputEventMouseMotion and _resizing:
		set_window_size((event as InputEventMouse).global_position - _drag_from)
		grip.accept_event()


func set_title(text: String) -> void:
	title_label.text = text


func _build(title: String, key: String, accent: Color) -> void:
	header = Control.new()
	header.name = "Header"
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_bottom = HEADER
	add_child(header)
	header.gui_input.connect(_on_header_input)
	var line := ColorRect.new()                   # the rule under the header
	line.color = Color(accent, 0.35)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_left = PAD
	line.offset_right = -PAD
	line.offset_top = -2
	header.add_child(line)
	title_label = UIKit.label(title, 22, accent, "head_bold")
	title_label.name = "Title"
	title_label.position = Vector2(PAD + 2, 6)
	title_label.size = Vector2(10, HEADER - 10)
	title_label.clip_text = true
	header.add_child(title_label)
	key_label = UIKit.label("[%s]" % key if key != "" else "", 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	key_label.name = "Key"
	key_label.anchor_left = 1.0
	key_label.anchor_right = 1.0
	key_label.offset_left = -PAD - 40 - 70
	key_label.offset_right = -PAD - 40
	key_label.offset_top = 8
	key_label.offset_bottom = HEADER - 6
	header.add_child(key_label)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "✕"
	close_button.tooltip_text = "Close (Esc)"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_override("font", UIKit.font("head_bold"))
	close_button.add_theme_font_size_override("font_size", 16)
	close_button.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	close_button.add_theme_color_override("font_hover_color", UIKit.HEALTH_ENEMY.lightened(0.3))
	for st in ["normal", "hover", "pressed"]:
		var b := UIKit.box(Color(0.03, 0.035, 0.04, 0.9) if st == "normal" else Color(0.12, 0.05, 0.04, 0.95),
				UIKit.METAL_DARK if st == "normal" else UIKit.HEALTH_ENEMY, 1, 4.0, 2.0)
		close_button.add_theme_stylebox_override(st, b)
	close_button.anchor_left = 1.0
	close_button.anchor_right = 1.0
	close_button.offset_left = -PAD - 30
	close_button.offset_right = -PAD
	close_button.offset_top = 8
	close_button.offset_bottom = 36
	close_button.pressed.connect(_request_close)
	header.add_child(close_button)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	if title_label:
		title_label.size.x = maxf(10.0, size.x - PAD * 2 - 130)


func _request_close() -> void:
	if on_close.is_valid():
		on_close.call()
	else:
		panel.visible = false


func _on_visibility() -> void:
	if panel.visible:
		raise(panel)
	else:
		_open.erase(panel)


func _on_header_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = true
			_drag_from = panel.get_global_mouse_position() - panel.position
			raise(panel)
		elif _drag:
			_drag = false
			GameSettings.instance().set_value("window:" + id, panel.position)
			moved.emit()
		header.accept_event()
	elif event is InputEventMouseMotion and _drag:
		panel.position = panel.get_global_mouse_position() - _drag_from
		_clamp()
		header.accept_event()


## Keeps the header on screen.
func _clamp() -> void:
	var vp := panel.get_viewport_rect().size
	panel.position = Vector2(clampf(panel.position.x, -panel.size.x + 120.0, vp.x - 120.0), clampf(panel.position.y, 0.0, vp.y - HEADER))


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and panel.is_visible_in_tree() and UIWindow.top() == panel:
		_request_close()
		get_viewport().set_input_as_handled()
