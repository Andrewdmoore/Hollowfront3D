class_name MicroMenu
extends Control
## WoW's micro-menu, right of the action bar: a row of small icon buttons (UIIcons.ui art) for the windows -- Character,
## Spellbook, Talents, Quest Log, Collections, Reputation, Achievements, Map, Social, Settings, Help. A click sends the window's input action
## (as its key would), the tooltip names its keybind, and a button stays lit while its window is open.

const BUTTON := 32.0         # (11 buttons between the action bar and the bag slots at 1920 x 1080)
const GAP := 2.0
## [icon / tooltip name, input action, window id (UIWindow), key]
const ENTRIES := [
	["Character", "toggle_character", "character", "C"],
	["Spellbook", "toggle_spellbook", "spellbook", "P"],
	["Talents", "toggle_talents", "talents", "N"],
	["Quest Log", "toggle_quest_log", "quest_log", "L"],
	["Collections", "toggle_collections", "collections", "J"],
	["Reputation", "toggle_reputation", "reputation", "U"],
	["Achievements", "toggle_achievements", "achievements", "I"],
	["Map", "toggle_map", "map", "M"],
	["Social", "toggle_social", "social", "Y"],
	["Settings", "toggle_settings", "settings", "O"],
	["Help", "toggle_help", "help", "H"],
]


## One micro-menu button: the icon in a thin metal ring, brighter on hover, amber-lit while its window is open.
class IconButton extends Control:
	var icon: Texture2D
	var action := ""
	var window_id := ""
	var tip := ""
	var lit := false
	var _hover := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void:
			_hover = true
			queue_redraw())
		mouse_exited.connect(func() -> void:
			_hover = false
			queue_redraw())

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			MicroMenu.send_action(action)
			accept_event()

	func _make_custom_tooltip(_t: String) -> Object:
		return UIKit.tooltip(tip)

	func set_lit(on: bool) -> void:
		if on != lit:
			lit = on
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if icon:
			draw_texture_rect(icon, r, false, Color(1, 1, 1) if (_hover or lit) else Color(0.82, 0.82, 0.82))
		if lit:
			draw_rect(r.grow(-1.0), Color(UIKit.AMBER, 0.9), false, 2.0)
		elif _hover:
			draw_rect(r.grow(-1.0), Color(1, 1, 1, 0.35), false, 1.0)


var buttons: Array[IconButton] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(width(), BUTTON)
	for i in ENTRIES.size():
		var e: Array = ENTRIES[i]
		var b := IconButton.new()
		b.name = "Micro" + String(e[0]).replace(" ", "")
		b.icon = UIIcons.ui(e[0])
		b.action = e[1]
		b.window_id = e[2]
		b.tip = "%s  [%s]" % [e[0] if e[0] != "Social" else "Social / Party", e[3]]
		b.tooltip_text = b.tip
		b.position = Vector2(i * (BUTTON + GAP), 0)
		b.size = Vector2(BUTTON, BUTTON)
		add_child(b)
		buttons.append(b)


static func width() -> float:
	return ENTRIES.size() * (BUTTON + GAP) - GAP


func _process(_delta: float) -> void:
	var open := {}
	for p in UIWindow.open_windows():
		var w := UIWindow.of(p)
		if w:
			open[w.id] = true
	for b in buttons:
		b.set_lit(open.has(b.window_id))


## Fires an input action as if its key was pressed (buttons and keys share one code path).
static func send_action(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)
