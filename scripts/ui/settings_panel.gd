class_name SettingsPanel
extends CanvasLayer
## Settings window, toggled with O ("toggle_settings"; the micro-menu's Settings button; Esc closes), in the shared
## window frame (UIWindow): a checkbox per GameSettings option and the music volume slider, applied and saved as soon
## as they change; Replay Intro (the intro cinematic again: IntroCinematic.replay). CombatHud and the title add it.

const W := 520.0
const LABELS := {"show_swing_timer": "Show swing timer (auto-attack, under the cast bar)"}

var panel: Control
var _boxes: Dictionary = {}
var _music: HSlider
var _music_value: Label
var replay: Button


func _ready() -> void:
	layer = 7
	name = "SettingsPanel"
	add_to_group(&"settings_panel")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	var h := UIWindow.HEADER + 214.0 + 40.0 * LABELS.size()
	panel.position = ((Vector2(1920, 1080) - Vector2(W, h)) * 0.5).floor()
	panel.size = Vector2(W, h)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "settings", "SETTINGS", "O", UIKit.CYAN, func() -> void: panel.visible = false)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	content.add_child(vb)
	vb.add_child(UIKit.label("INTERFACE", 17, UIKit.CYAN, "head"))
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
	vb.add_child(UIKit.label("AUDIO", 17, UIKit.CYAN, "head"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	row.add_child(UIKit.label("Music volume", 18, UIKit.TEXT, "medium"))
	_music = HSlider.new()
	_music.name = "MusicVolume"
	_music.min_value = 0.0
	_music.max_value = 1.0
	_music.step = 0.05
	_music.value = float(gs.get_value("music_volume"))
	_music.focus_mode = Control.FOCUS_NONE
	_music.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_music.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_music.value_changed.connect(func(v: float) -> void:
		gs.set_value("music_volume", v)
		_music_value.text = "%d%%" % roundi(v * 100.0))
	row.add_child(_music)
	_music_value = UIKit.label("%d%%" % roundi(_music.value * 100.0), 17, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_music_value.custom_minimum_size.x = 56
	row.add_child(_music_value)
	vb.add_child(UIKit.label("STORY", 17, UIKit.CYAN, "head"))
	replay = Button.new()
	replay.name = "ReplayIntro"
	replay.text = "Replay Intro"
	replay.focus_mode = Control.FOCUS_NONE
	replay.custom_minimum_size = Vector2(180, 34)
	replay.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	replay.pressed.connect(func() -> void: IntroCinematic.replay(get_tree()))
	vb.add_child(replay)
	gs.changed.connect(func(key: String, value: Variant) -> void:
		if _boxes.has(key):
			_boxes[key].set_pressed_no_signal(bool(value))
		elif key == "music_volume" and not is_equal_approx(_music.value, float(value)):
			_music.set_value_no_signal(float(value)))
	GameSettings.apply_music_volume()


## Keyboard / controller: its controls take focus, the first one has it (the title screen opens it this way; in the
## game it stays mouse-only so the keys keep playing).
func focus_first() -> void:
	var first: Control = null
	for c in [_boxes.values(), [_music, replay]]:
		for ctl: Control in c:
			ctl.focus_mode = Control.FOCUS_ALL
			if first == null:
				first = ctl
	if first:
		first.grab_focus()


func toggle() -> void:
	panel.visible = not panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_settings"):
		toggle()
		get_viewport().set_input_as_handled()
