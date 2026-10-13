extends CanvasLayer
## NPC dialogue box + Wanted Board panel. Ported from the 2D project's npc_dialog.gd: same flow (Continue through
## lines, Accept/Decline on a quest offer, Turn In when a quest is ready, Close at the end).
## Quest lines come from QuestLog / data/quests.json (any NPC whose display_name is a quest giver); everything else
## (portrait, fishing / vendor / trainer lines) from data/npc_dialogue.json.
## Space = Continue / Accept / Turn In, Esc = Decline / Close. The mouse is freed while a panel is open so buttons can be
## clicked, and recaptured afterwards. Walking away closes everything (Interaction.instance().force_close).

const DATA := "res://data/npc_dialogue.json"

@onready var _panel: Panel = $Root/Panel
@onready var _name_label: Label = $Root/Panel/Info/NameLabel
@onready var _body_label: Label = $Root/Panel/Info/BodyLabel
@onready var _continue_button: Button = $Root/Panel/Info/Buttons/ContinueButton
@onready var _accept_button: Button = $Root/Panel/Info/Buttons/AcceptButton
@onready var _decline_button: Button = $Root/Panel/Info/Buttons/DeclineButton
@onready var _close_button: Button = $Root/Panel/Info/Buttons/CloseButton
@onready var _turn_in_button: Button = $Root/Panel/Info/Buttons/TurnInButton
@onready var _portrait: TextureRect = $Root/Panel/PortraitFrame/Portrait
@onready var _placeholder_label: Label = $Root/Panel/PortraitFrame/Placeholder
@onready var _board: Panel = $Root/WantedBoard
@onready var _board_close: Button = $Root/WantedBoard/Box/CloseButton

var _data: Dictionary = {}
var _lines: Array = []
var _line_index := 0
## What to show after the last line: "none", "accept_decline" or "turn_in".
var _end_action := "none"
## The quest Accept / Decline / Turn In apply to.
var _active_quest := ""
var _restore_capture := false


func _ready() -> void:
	_panel.visible = false
	_board.visible = false
	_apply_style()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if parsed is Dictionary:
		_data = parsed
	else:
		push_error("DialogueBox: can't parse " + DATA)
	Interaction.instance().npc_interacted.connect(_on_npc_interacted)
	Interaction.instance().terminal_interacted.connect(_on_terminal_interacted)
	Interaction.instance().force_close.connect(_hide_all)
	_continue_button.pressed.connect(_advance)
	_accept_button.pressed.connect(_on_accept)
	_turn_in_button.pressed.connect(_on_turn_in)
	_decline_button.pressed.connect(_close)
	_close_button.pressed.connect(_close)
	_board_close.pressed.connect(_close)


## Frontier HUD look (UIKit): framed gunmetal panels, Chakra Petch names / titles, Rajdhani body text, amber
## primary buttons (Accept / Turn In).
func _apply_style() -> void:
	UIKit.decorate(_panel, UIKit.AMBER)
	UIKit.decorate(_board, UIKit.HEALTH_ENEMY)
	var frame := _portrait.get_parent() as Panel
	frame.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03, 0.96), UIKit.METAL, 2, 8.0, 0.0))
	_placeholder_label.add_theme_color_override("font_color", Color(UIKit.CYAN_DIM, 0.45))
	_placeholder_label.add_theme_font_override("font", UIKit.font("head_bold"))
	_name_label.add_theme_font_override("font", UIKit.font("head_bold"))
	_name_label.add_theme_color_override("font_color", UIKit.AMBER)
	_body_label.add_theme_font_override("font", UIKit.font("medium"))
	_body_label.add_theme_font_size_override("font_size", 24)
	_body_label.add_theme_color_override("font_color", UIKit.TEXT)
	for b in [_accept_button, _turn_in_button]:
		b.add_theme_color_override("font_color", UIKit.AMBER)
	var box := _board.get_node("Box")
	(box.get_node("Title") as Label).add_theme_font_override("font", UIKit.font("head_bold"))
	(box.get_node("Title") as Label).add_theme_color_override("font_color", UIKit.AMBER)
	(box.get_node("Subtitle") as Label).add_theme_font_override("font", UIKit.font("head"))
	(box.get_node("Subtitle") as Label).add_theme_color_override("font_color", UIKit.CYAN)
	(box.get_node("Body") as Label).add_theme_font_override("font", UIKit.font("medium"))
	for b in [_continue_button, _accept_button, _decline_button, _close_button, _turn_in_button, _board_close]:
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, 44.0)


func is_open() -> bool:
	return _panel.visible or _board.visible


func current_text() -> String:
	return _body_label.text


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif _panel.visible and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_SPACE:
		if _continue_button.visible:
			_advance()
		elif _accept_button.visible:
			_on_accept()
		elif _turn_in_button.visible:
			_on_turn_in()
		get_viewport().set_input_as_handled()


func _on_npc_interacted(npc: Node) -> void:
	var id := String(npc.npc_id)
	var entry: Dictionary = _data.get(id, {})
	_name_label.text = String(npc.display_name)
	_show_portrait(String(entry.get("portrait", "")))
	_build_conversation(id, String(npc.display_name), entry)
	QuestLog.instance().set_flag("met:" + id)
	_line_index = 0
	_body_label.text = String(_lines[0])
	_panel.visible = true
	_free_mouse()
	_refresh_buttons()


func _on_terminal_interacted(_terminal: Node) -> void:
	_board.visible = true
	_free_mouse()


## Picks the lines for this NPC: talk / deliver objectives aimed at them first, then their quests (ready to turn in,
## in progress, available: same priority as the 2D _setup_quest_dialogue), then their usual lines by type.
func _build_conversation(id: String, npc_name: String, entry: Dictionary) -> void:
	var ql := QuestLog.instance()
	_end_action = "none"
	_active_quest = ""
	_lines = []
	_lines.append_array(ql.record_talk(npc_name))
	var npc_type := String(entry.get("type", "flavor"))
	var first_meeting: Array = entry.get("first_meeting", [])
	if npc_type == "fishing" and not first_meeting.is_empty() and not ql.flags.has("met:" + id):
		_lines.append_array(first_meeting)            # Pip teaches before he asks for anything (as 2D)
		return
	if _setup_quest_dialogue(npc_name):
		return
	match npc_type:
		"questgiver":
			_lines.append("Nothing else for you right now. Stay safe out there.")
		"fishing":
			var pool: Array = entry.get("repeat_one_of", [])
			_lines.append(pool.pick_random() if not pool.is_empty() else "...")
		"vendor":
			var greet: Array = entry.get("greeting_one_of", [])
			if not greet.is_empty():
				_lines.append(greet.pick_random())
			_lines.append_array(entry.get("lines", []))
		_:
			_lines.append_array(entry.get("lines", []))
	if _lines.is_empty():
		_lines = ["..."]


## Ported from the 2D npc_dialog.gd: first quest of this giver that is ready, in progress, or available.
func _setup_quest_dialogue(npc_name: String) -> bool:
	var ql := QuestLog.instance()
	for quest_id in QuestData.get_quests_for_giver(npc_name):
		var dialogue: Dictionary = QuestData.get_quest_data(quest_id).get("dialogue", {})
		match ql.get_state(quest_id):
			QuestLog.STATE_COMPLETE:
				var ready: Array = dialogue.get("ready", [])
				_lines.append_array(ready if not ready.is_empty() else ["Thanks for taking care of that."])
				_end_action = "turn_in"
				_active_quest = quest_id
				return true
			QuestLog.STATE_ACTIVE:
				var lines: Array = dialogue.get("in_progress", [])
				_lines.append_array(lines if not lines.is_empty() else ["Get to it."])
				var objective_text := ql.get_objective_text(quest_id)
				if not objective_text.is_empty():
					_lines.append("Progress: %s" % objective_text)
				_active_quest = quest_id
				return true
		if ql.is_available(quest_id):
			var avail: Array = dialogue.get("available", [])
			_lines.append_array(avail if not avail.is_empty() else ["I might have something for you."])
			_end_action = "accept_decline"
			_active_quest = quest_id
			return true
	return false


func _advance() -> void:
	if _line_index < _lines.size() - 1:
		_line_index += 1
		_body_label.text = String(_lines[_line_index])
		_refresh_buttons()


func _refresh_buttons() -> void:
	var is_last := _line_index >= _lines.size() - 1
	_continue_button.visible = not is_last
	_accept_button.visible = is_last and _end_action == "accept_decline"
	_decline_button.visible = is_last and _end_action == "accept_decline"
	_close_button.visible = is_last and _end_action == "none"
	_turn_in_button.visible = is_last and _end_action == "turn_in"


func _on_accept() -> void:
	if _active_quest != "" and _end_action == "accept_decline":
		QuestLog.instance().accept_quest(_active_quest)
	_close()


func _on_turn_in() -> void:
	if _active_quest != "" and _end_action == "turn_in":
		QuestLog.instance().turn_in(_active_quest)
	_close()


func _close() -> void:
	_hide_all()
	Interaction.instance().close()


func _hide_all() -> void:
	_panel.visible = false
	_board.visible = false
	if _restore_capture:
		_restore_capture = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _free_mouse() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_restore_capture = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _show_portrait(path: String) -> void:
	var has := path != "" and ResourceLoader.exists(path)
	_portrait.texture = load(path) if has else null
	_portrait.visible = has
	_placeholder_label.visible = not has
