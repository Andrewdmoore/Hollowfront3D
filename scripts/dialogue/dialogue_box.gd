extends CanvasLayer
## NPC dialogue box + Wanted Board panel (the bounty terminal: quests whose giver is BOARD_GIVER, each with its name,
## level in its difficulty colour, SOLO / GROUP tag, description, last-known location, reward and an Accept / Claim
## button; open bounties show their progress; the daily bounties claimed today wait for tomorrow: QuestLog.today()). Ported from the 2D project's npc_dialog.gd: same flow (Continue through
## lines, Accept/Decline on a quest offer, Turn In when a quest is ready, Close at the end).
## Quest lines come from QuestLog / data/quests.json (any NPC whose display_name is a quest giver); everything else
## (portrait, fishing / vendor / trainer lines) from data/npc_dialogue.json.
## The entry is the NPC's dialogue_id (roster `dialogue`: the guards share "Guard", both Kassius sections
## "NPC_Kassius"); "lines_day" / "lines_night" come before "lines" for an NPC with that roster schedule; type "guard"
## says one line of repeat_one_of. Vendors (data/vendors.json): with nothing quest-related to say they open their
## shop straight away (ShopWindow, the greeting in its header); otherwise the last line has a Trade button.
## Pip (type "fishing") teaches Angling on the first meeting: his first_meeting lines, the Rusty Fishing Rod handed
## over when gift_line shows (Angling.teach(); bags full: nothing learned, talk to him again); later he hands over a
## spare when you've lost yours, and from hint_level Angling hints at the Tank Wraith until Pip's quest is offered.
## An NPC with "cook" (Tamsin) has a Cook button on the last line while you carry raw fish (Angling.cook_all()).
## A profession trainer (data/professions.json "trainer": Tamsin, Grit Malloy, Sage Okafor, Tess Varga) has a
## Professions button on the last line: their ProfessionTrainerWindow.
## Both are in the shared window frame (UIWindow: the NPC's name / WANTED BOARD in the header, drag it, the position
## is kept). Space = Continue / Accept / Turn In, Esc = Decline / Close (the newest window first). The mouse is freed while a panel is open so buttons can be
## clicked, and recaptured afterwards. Walking away closes everything (Interaction.instance().force_close).
## Voice-over (VoiceOver): each line is spoken in the NPC's voice as it comes up (auto-play setting) and stops when the
## next line comes, the window closes or gives way to another; Replay says the current line again.

const DATA := "res://data/npc_dialogue.json"
const BOARD_GIVER := "Wanted Board"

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
## The Wanted Board's bounty rows (built in code under the board's Body).
var _bounties: VBoxContainer
## The hub of the board that was opened (Terminal3D.hub): it lists only the bounties in that hub's region; "" lists all.
var _board_hub := ""
## Opens the vendor's shop (shown on the last line when the NPC is a vendor).
var _trade_button: Button
var _npc: Node
var _vendor := false
## Opens the trainer's window (shown on the last line when the NPC is a class trainer: Talents.trainer_class()).
var _train_button: Button
var _trainer := false
## A profession trainer (Professions.taught_by): the Professions button opens their window (ProfessionTrainerWindow).
var _prof_button: Button
## A faction quartermaster's rewards (Reputation; QuartermasterWindow), and whether this NPC is one.
var _qm_button: Button
var _qm := ""
var _prof_trainer := false
## Cooks the raw fish in the bags (shown on the last line when the NPC cooks: Tamsin).
var _cook_button: Button
## Says the current line again (shown when it has a voice: VoiceOver).
var _replay_button: Button
## The voice of each line (VoiceOver.conversation_voices: the NPC's, the narrator's, whoever is patched through).
var _line_voices: Array = []
var _cook := false
## The line index that hands over the rod (Pip's first meeting); -1 = none.
var _gift_line := -1


func _ready() -> void:
	_panel.visible = false
	_board.visible = false
	_trade_button = _close_button.duplicate() as Button
	_trade_button.name = "TradeButton"
	_trade_button.text = "Trade"
	_close_button.get_parent().add_child(_trade_button)
	_close_button.get_parent().move_child(_trade_button, _close_button.get_index())
	_trade_button.pressed.connect(_open_shop)
	_train_button = _close_button.duplicate() as Button
	_train_button.name = "TrainButton"
	_train_button.text = "Train"
	_close_button.get_parent().add_child(_train_button)
	_close_button.get_parent().move_child(_train_button, _close_button.get_index())
	_train_button.pressed.connect(_open_training)
	_prof_button = _close_button.duplicate() as Button
	_prof_button.name = "ProfessionsButton"
	_prof_button.text = "Professions"
	_close_button.get_parent().add_child(_prof_button)
	_close_button.get_parent().move_child(_prof_button, _close_button.get_index())
	_prof_button.pressed.connect(_open_professions)
	_qm_button = _close_button.duplicate() as Button
	_qm_button.name = "QuartermasterButton"
	_qm_button.text = "Rewards"
	_close_button.get_parent().add_child(_qm_button)
	_close_button.get_parent().move_child(_qm_button, _close_button.get_index())
	_qm_button.pressed.connect(_open_quartermaster)
	_cook_button = _close_button.duplicate() as Button
	_cook_button.name = "CookButton"
	_cook_button.text = "Cook"
	_close_button.get_parent().add_child(_cook_button)
	_close_button.get_parent().move_child(_cook_button, _close_button.get_index())
	_cook_button.pressed.connect(_on_cook)
	_replay_button = _close_button.duplicate() as Button
	_replay_button.name = "ReplayButton"
	_replay_button.text = "Replay"
	_replay_button.tooltip_text = "Hear this line again"
	_close_button.get_parent().add_child(_replay_button)
	_close_button.get_parent().move_child(_replay_button, 0)
	_replay_button.pressed.connect(func() -> void: _speak(true))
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
	_bounties = VBoxContainer.new()
	_bounties.name = "Bounties"
	_bounties.add_theme_constant_override("separation", 12)
	_bounties.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()             # (seven bounties and Vex: more than fits)
	scroll.name = "BountyScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_bounties)
	var box := _board.get_node("Box")
	box.add_child(scroll)
	box.move_child(scroll, box.get_node("Body").get_index() + 1)
	QuestLog.instance().quest_state_changed.connect(func(_id: String) -> void:
		if _board.visible:
			refresh_board())


## Frontier HUD look (UIKit): framed gunmetal panels, Chakra Petch names / titles, Rajdhani body text, amber
## primary buttons (Accept / Turn In).
func _apply_style() -> void:
	UIWindow.frame(_panel, "dialogue", "", "", UIKit.AMBER, _close, false)
	UIWindow.frame(_board, "wanted_board", "WANTED BOARD", "", UIKit.HEALTH_ENEMY, _close, false)
	_name_label.visible = false                 # (the header shows the name)
	(_board.get_node("Box/Title") as Label).visible = false
	var frame := _portrait.get_parent() as Panel
	frame.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.025, 0.03, 0.96), UIKit.METAL, 2, 8.0, 0.0))
	_placeholder_label.add_theme_color_override("font_color", Color(UIKit.CYAN_DIM, 0.45))
	_placeholder_label.add_theme_font_override("font", UIKit.font("head_bold"))
	_name_label.add_theme_font_override("font", UIKit.font("head_bold"))
	_name_label.add_theme_color_override("font_color", UIKit.AMBER)
	_body_label.add_theme_font_override("font", UIKit.font("medium"))
	_body_label.add_theme_font_size_override("font_size", 17)
	_body_label.add_theme_color_override("font_color", UIKit.TEXT)
	for b in [_accept_button, _turn_in_button, _trade_button, _cook_button, _prof_button]:
		b.add_theme_color_override("font_color", UIKit.AMBER)
	var box := _board.get_node("Box")
	(box.get_node("Title") as Label).add_theme_font_override("font", UIKit.font("head_bold"))
	(box.get_node("Title") as Label).add_theme_color_override("font_color", UIKit.AMBER)
	(box.get_node("Subtitle") as Label).add_theme_font_override("font", UIKit.font("head"))
	(box.get_node("Subtitle") as Label).add_theme_color_override("font_color", UIKit.CYAN)
	(box.get_node("Body") as Label).add_theme_font_override("font", UIKit.font("medium"))
	for b in [_continue_button, _accept_button, _decline_button, _close_button, _turn_in_button]:
		b.add_theme_font_size_override("font_size", 15)        # (the compact dialogue box: ~70% of the old one)
	for b in [_continue_button, _accept_button, _decline_button, _close_button, _turn_in_button, _board_close]:
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, 35.0)


func is_open() -> bool:
	return _panel.visible or _board.visible


func current_text() -> String:
	return _body_label.text


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if _panel.visible and event is InputEventKey and event.pressed and not event.echo \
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
	var entry: Dictionary = _data.get(String(npc.get("dialogue_id")) if npc.get("dialogue_id") else id, {})
	_npc = npc
	_vendor = Vendor.is_vendor(id)
	_trainer = Talents.trainer_class(id) != ""
	_prof_trainer = not Professions.taught_by(id).is_empty()
	_qm = Reputation.quartermaster_of(id)
	_name_label.text = String(npc.display_name)
	UIWindow.of(_panel).set_title(String(npc.display_name).to_upper())
	_show_portrait(String(entry.get("portrait", "")))
	_build_conversation(id, String(npc.display_name), entry)
	_line_voices = VoiceOver.conversation_voices(VoiceCast.for_section(id), _lines)
	QuestLog.instance().set_flag("met:" + id)
	if _vendor and _end_action == "none" and _quest_free:
		var shop := get_tree().get_first_node_in_group(&"shop_window")
		if shop and shop.open(npc, String(_lines[0])):
			VoiceOver.instance().say_for_npc(npc, String(_lines[0]))
			return
	_line_index = 0
	_body_label.text = String(_lines[0])
	_panel.visible = true
	_line_shown()
	_refresh_buttons()


func _on_terminal_interacted(terminal: Node) -> void:
	_board_hub = String(terminal.get("hub")) if terminal and terminal.get("hub") != null else ""
	var sub := _board.get_node_or_null("Box/Subtitle") as Label
	if sub:                               # (each hub's board: "<hub>  —  Bounty Terminal")
		sub.text = "%s  —  Bounty Terminal" % String(Leveling.hub(_board_hub).get("name", "Ashfall Station"))
	refresh_board()
	_board.visible = true


## Rebuilds the bounty list: every Wanted Board quest that's posted (available), open (with progress) or ready to
## claim; turned-in ones drop off. Body says so when nothing is posted.
func refresh_board() -> void:
	var ql := QuestLog.instance()
	for c in _bounties.get_children():
		_bounties.remove_child(c)
		c.queue_free()
	var shown := 0
	var ids := QuestData.get_quests_for_giver(BOARD_GIVER)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return int(QuestData.get_quest_data(a).get("level", 1)) < int(QuestData.get_quest_data(b).get("level", 1)))
	for quest_id in ids:
		if _board_hub != "" and Leveling.hub_of_area(String(QuestData.get_quest_data(quest_id).get("area", ""))) != _board_hub:
			continue
		var state := ql.get_state(quest_id)
		var claimed_today := state == QuestLog.STATE_TURNED_IN and String(QuestData.get_quest_data(quest_id).get("reset", "")) == "daily" 				and not ql.is_reset_due(quest_id)
		if not (ql.is_available(quest_id) or state == QuestLog.STATE_ACTIVE or state == QuestLog.STATE_COMPLETE or claimed_today):
			continue
		_bounties.add_child(_bounty_row(quest_id, -1 if claimed_today else (QuestLog.STATE_NOT_STARTED if ql.is_available(quest_id) else state)))
		shown += 1
	var body := _board.get_node("Box/Body") as Label
	body.visible = shown == 0
	body.text = "No bounties posted.

Check back once the Watch has a name worth paying for."


func _bounty_row(quest_id: String, state: int) -> Control:
	var data := QuestData.get_quest_data(quest_id)
	var row := PanelContainer.new()
	row.name = "Bounty_" + quest_id
	row.add_theme_stylebox_override("panel", UIKit.box(Color(0.05, 0.055, 0.06, 0.95), UIKit.METAL, 1, 6.0, 12.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	row.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var bounty: Dictionary = data.get("bounty", {})
	var lvl := int(data.get("level", 1))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(UIKit.label(String(data.get("title", quest_id)).trim_prefix("Wanted: ").to_upper(), 22, UIKit.HEALTH_ENEMY, "head_bold"))
	var lv := UIKit.label("LEVEL %d%s" % [lvl, " ELITE" if not bounty.is_empty() else ""], 16, KillXP.con_color(lvl, QuestLog.instance().player_level()), "bold")
	lv.name = "Level"
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lv)
	if not bounty.is_empty():
		var group := String(bounty.get("tag", "solo")) == "group"
		var tag := UIKit.label("[GROUP]" if group else "[SOLO]", 16, UIKit.CYAN if group else UIKit.TEXT_DIM, "bold")
		tag.name = "Tag"
		tag.tooltip_text = "Bring friends: tough for one." if group else "A tough fight, but one you can take alone."
		tag.mouse_filter = Control.MOUSE_FILTER_PASS
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tag)
	var desc_text := String(data.get("description", ""))
	if bounty.has("location"):
		desc_text = desc_text.split(" Last seen:")[0]
	var desc := UIKit.label(desc_text, 16, UIKit.TEXT, "medium")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	if bounty.has("location"):
		var where := UIKit.label("Last seen: " + String(bounty.location), 15, UIKit.AMBER_DIM, "bold")
		where.name = "LastSeen"
		v.add_child(where)
	var rewards: Dictionary = data.get("rewards", {})
	var status := "Reward: %d Credits, %.0f XP%s" % [int(rewards.get("credits", 0)), float(rewards.get("xp", 0.0)),
			"   ·   a new bounty every day" if String(data.get("reset", "")) == "daily" else ""]
	if state == -1:
		status = "Claimed today. The Watch posts a new bounty tomorrow."
	elif state == QuestLog.STATE_ACTIVE:
		status = "Open bounty -- %s" % QuestLog.instance().get_objective_text(quest_id)
	elif state == QuestLog.STATE_COMPLETE:
		status = "Target confirmed. Claim your reward." if QuestData.turn_in_npc(quest_id) == BOARD_GIVER \
			else "Target confirmed. Report to %s." % QuestData.turn_in_npc(quest_id)
	v.add_child(UIKit.label(status, 16, UIKit.AMBER if state != QuestLog.STATE_ACTIVE else UIKit.CYAN, "label"))
	var b := Button.new()
	b.name = "Action"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(130, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_color_override("font_color", UIKit.AMBER)
	if state == QuestLog.STATE_COMPLETE and QuestData.turn_in_npc(quest_id) != BOARD_GIVER:
		b.text = "Report in"
		b.disabled = true
	elif state == QuestLog.STATE_COMPLETE:
		b.text = "Claim"
		b.pressed.connect(func() -> void: QuestLog.instance().turn_in(quest_id))
	elif state == QuestLog.STATE_ACTIVE:
		b.text = "Accepted"
		b.disabled = true
	elif state == -1:
		b.text = "Claimed"
		b.disabled = true
	else:
		b.text = "Accept"
		b.pressed.connect(func() -> void: QuestLog.instance().accept_quest(quest_id))
	h.add_child(b)
	return row


## Picks the lines for this NPC: talk / deliver objectives aimed at them first, then their quests (ready to turn in,
## in progress, available: same priority as the 2D _setup_quest_dialogue), then their usual lines by type.
## _quest_free: nothing quest-related was said (a vendor can go straight to its shop).
var _quest_free := true


func _build_conversation(id: String, npc_name: String, entry: Dictionary) -> void:
	var ql := QuestLog.instance()
	_end_action = "none"
	_active_quest = ""
	_gift_line = -1
	_cook = entry.get("cook", false) and not Angling.cookable().is_empty()
	_lines = []
	var standing_line := Reputation.greeting(Reputation.npc_faction(id))     # (by your standing: nothing at Neutral)
	if standing_line != "":
		_lines.append(standing_line)
	_lines.append_array(ql.record_talk(npc_name))
	_lines.append_array(_optional_lines(id, entry))
	_quest_free = _lines.size() == (1 if standing_line != "" else 0)
	var npc_type := String(entry.get("type", "flavor"))
	var first_meeting: Array = entry.get("first_meeting", [])
	if npc_type == "fishing" and not first_meeting.is_empty() and not Angling.knows():
		_gift_line = _lines.size() + int(entry.get("gift_line", first_meeting.size() - 1))
		_lines.append_array(first_meeting)            # Pip teaches before he asks for anything (as 2D)
		return
	if npc_type == "fishing" and not Angling.has_any_rod() and Angling.teach():
		_lines.append(String(Angling.data().get("teach", {}).get("regift", "Here, take a spare.")))
	if _setup_quest_dialogue(npc_name):
		_quest_free = false
		return
	if _cook:
		_lines.append(String(entry.get("cook_line", "Got something for the pot?")))
		_quest_free = false
		return
	match npc_type:
		"questgiver":
			_lines.append("Nothing else for you right now. Stay safe out there.")
		"fishing":
			var pool: Array = entry.get("repeat_one_of", [])
			if Angling.level() >= int(entry.get("hint_level", 99)) and ql.get_state(String(entry.get("hint_quest", ""))) == QuestLog.STATE_NOT_STARTED:
				pool = entry.get("hint_one_of", pool)    # (the Tank Wraith, before Pip's ready to ask)
			_lines.append(pool.pick_random() if not pool.is_empty() else "...")
		"vendor":
			var greet: Array = entry.get("greeting_one_of", [])
			if not greet.is_empty():
				_lines.append(greet.pick_random())
			_lines.append_array(entry.get("lines", []))
		"guard":
			var pool: Array = entry.get("repeat_one_of", [])
			_lines.append(pool.pick_random() if not pool.is_empty() else "Move along.")
		_:
			var sched := String(CharacterCatalog.get_value(id, "schedule", ""))
			_lines.append_array(entry.get("lines_" + sched, []) if sched != "" else [])
			_lines.append_array(entry.get("lines", []))
	if _lines.is_empty():
		_lines = ["..."]


## npc_dialogue.json "optional": [{flag, lines}]: lines an NPC says once, the next time you talk after the flag is set
## (something you found: Iri on the Quarantine Clinic, Mira once you have all twelve Ash Echoes). Optional depth,
## never required (docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md).
func _optional_lines(id: String, entry: Dictionary) -> Array:
	var ql := QuestLog.instance()
	var out: Array = []
	for o: Dictionary in entry.get("optional", []):
		var said := "said:%s:%s" % [id, String(o.get("flag", ""))]
		if ql.flags.get(String(o.get("flag", "")), false) and not ql.flags.get(said, false):
			out.append_array(o.get("lines", []))
			ql.set_flag(said)
	return out


## Ported from the 2D npc_dialog.gd: first quest of this giver that is ready, in progress, or available.
## Quests another NPC gave but this one takes in (turn_in_to: the Wanted Board's bounty, reported to Kael) come first.
func _setup_quest_dialogue(npc_name: String) -> bool:
	var ql := QuestLog.instance()
	for quest_id in QuestData.get_quests_turned_in_to(npc_name):
		if ql.get_state(quest_id) == QuestLog.STATE_COMPLETE:
			var ready: Array = QuestData.get_quest_data(quest_id).get("dialogue", {}).get("ready", [])
			_lines.append_array(ready if not ready.is_empty() else ["Good work."])
			_end_action = "turn_in"
			_active_quest = quest_id
			return true
	for quest_id in QuestData.get_quests_for_giver(npc_name):
		var dialogue: Dictionary = QuestData.get_quest_data(quest_id).get("dialogue", {})
		match ql.get_state(quest_id):
			QuestLog.STATE_COMPLETE:
				if QuestData.turn_in_npc(quest_id) != npc_name:
					continue                  # (handed in to someone else)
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
		_line_shown()
		_refresh_buttons()


## A line came up: Pip's rod line hands the rod over (and teaches Angling).
func _line_shown() -> void:
	_speak()
	if _line_index == _gift_line:
		_gift_line = -1
		Angling.teach()


func _refresh_buttons() -> void:
	var is_last := _line_index >= _lines.size() - 1
	_continue_button.visible = not is_last
	_accept_button.visible = is_last and _end_action == "accept_decline"
	_decline_button.visible = is_last and _end_action == "accept_decline"
	_close_button.visible = is_last and _end_action == "none"
	_turn_in_button.visible = is_last and _end_action == "turn_in"
	_trade_button.visible = is_last and _vendor and _end_action != "turn_in"
	_train_button.visible = is_last and _trainer and _end_action != "turn_in"
	_cook_button.visible = is_last and _cook and _end_action != "turn_in"      # (beside a quest offer too)
	_prof_button.visible = is_last and _prof_trainer and _end_action != "turn_in"
	_qm_button.visible = is_last and _qm != "" and _end_action != "turn_in"
	_replay_button.visible = _line_voice() != ""


## The Trade button: the dialogue gives way to the vendor's shop (the conversation stays open).
func _open_shop() -> void:
	var shop := get_tree().get_first_node_in_group(&"shop_window")
	if shop and _npc and is_instance_valid(_npc):
		_hide_all()
		shop.open(_npc)


## The Rewards button: the faction quartermaster's window (the conversation stays open).
func _open_quartermaster() -> void:
	var w := get_tree().get_first_node_in_group(&"quartermaster_window")
	if w and _npc and is_instance_valid(_npc):
		_hide_all()
		w.open(_npc, _qm)


## The Train button: the dialogue gives way to the trainer's window (the conversation stays open).
func _open_training() -> void:
	var w := get_tree().get_first_node_in_group(&"trainer_window")
	if w and _npc and is_instance_valid(_npc):
		_hide_all()
		w.open(_npc, String(_lines[0]) if not _lines.is_empty() else "")


## The Professions button: the dialogue gives way to the profession trainer's window (the conversation stays open).
func _open_professions() -> void:
	var w := get_tree().get_first_node_in_group(&"profession_trainer")
	if w and _npc and is_instance_valid(_npc):
		_hide_all()
		w.open(_npc, String(_lines[0]) if not _lines.is_empty() else "")


## The Cook button: the NPC (Tamsin) cooks every raw fish in the bags into its dish.
func _on_cook() -> void:
	var made := Angling.cook_all()
	if not made.is_empty():
		QuestLog.instance().notify.emit("%s cooks your catch: %s." % [_name_label.text, ", ".join(made)], "loot")
	_close()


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


## Says the current line in the NPC's voice (`force`: even with auto-play off -- the Replay button).
func _speak(force := false) -> bool:
	var v := _line_voice()
	if v == "":
		VoiceOver.instance().stop()
		return false
	return VoiceOver.instance().say(v, String(_lines[_line_index]), force)


## The voice the current line has a file in ("" if none): its conversation voice, else the NPC's or the narrator's.
func _line_voice() -> String:
	if _line_index >= _lines.size():
		return ""
	var t := String(_lines[_line_index])
	if _line_index < _line_voices.size() and VoiceOver.has_line(String(_line_voices[_line_index]), t):
		return String(_line_voices[_line_index])
	return VoiceOver.npc_line_voice(_npc, t)


## The line being said (tests: verify_voice).
func current_line() -> String:
	return String(_lines[_line_index]) if _line_index < _lines.size() else ""


func _hide_all() -> void:
	if _panel.visible or _board.visible:
		VoiceOver.instance().stop()
	_panel.visible = false
	_board.visible = false


func _show_portrait(path: String) -> void:
	var has := path != "" and ResourceLoader.exists(path)
	_portrait.texture = load(path) if has else null
	_portrait.visible = has
	_placeholder_label.visible = not has
