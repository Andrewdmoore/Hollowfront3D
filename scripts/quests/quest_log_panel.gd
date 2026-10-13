extends CanvasLayer
## Quest journal (ported from the 2D quest_log_panel.gd, sizes x1.5 for 1080p): grouped quest list on the left,
## details (giver, flavor line, description, live progress, rewards) on the right, ABANDON / TRACK / CLOSE below.
## L toggles, Esc closes. The 2D Fishing Log tab is left out until fishing is ported.

const S := 1.5
const COL_CYAN := Color(0.35, 0.75, 0.95, 1.0)
const COL_GOLD := Color(1.0, 0.85, 0.2, 1.0)
const COL_GREEN := Color(0.55, 0.9, 0.7, 1.0)
const COL_AMBER := Color(1.0, 0.70, 0.2, 1.0)
const COL_TEXT := Color(0.85, 0.85, 0.9, 1.0)
const COL_SUBTEXT := Color(0.6, 0.6, 0.65, 1.0)
const COL_DIM := Color(0.4, 0.4, 0.45, 1.0)
const COL_SEP := Color(0.35, 0.75, 0.95, 0.18)
const COL_HOVER_ROW := Color(0.15, 0.20, 0.30, 1.0)
const COL_SEL_ROW := Color(0.18, 0.26, 0.40, 1.0)
const COL_GRP_BG := Color(0.10, 0.12, 0.18, 1.0)
const COL_GRP_HOVER := Color(0.14, 0.18, 0.26, 1.0)
const RARITY_COLORS := {"poor": Color(0.6, 0.6, 0.6), "common": Color(0.95, 0.95, 0.95), "uncommon": Color(0.3, 0.9, 0.3),
	"rare": Color(0.3, 0.55, 1.0), "epic": Color(0.7, 0.35, 0.95), "legendary": Color(1.0, 0.55, 0.1)}
const QUEST_GROUPS: Array = [
	{"label": "Act 1: The Quiet Perimeter", "filter": "main"},
	{"label": "Ashfall Station", "filter": "side"},
]

var panel: Panel
var _left_list: VBoxContainer
var _right_content: VBoxContainer
var _abandon_btn: Button
var _track_btn: Button
var _selected_quest := ""
var _group_collapsed := {}
var _quest_btns := {}
var _restore_capture := false
var _log: QuestLog


func _ready() -> void:
	layer = 6
	panel = Panel.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -570
	panel.offset_right = 570
	panel.offset_top = -400
	panel.offset_bottom = 380
	panel.visible = false
	add_child(panel)
	_build_ui_children()
	_log = QuestLog.instance()
	_log.quest_state_changed.connect(func(_id: String) -> void:
		if panel.visible:
			_refresh_quests_pane())


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		_refresh_quests_pane()
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_restore_capture = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	panel.visible = false
	if _restore_capture:
		_restore_capture = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_quest_log") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ construction (as 2D)

func _build_ui_children() -> void:
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(side, int(8 * S))
	for side in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, int(6 * S))
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)
	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", int(4 * S))
	margin.add_child(root_vbox)

	var header := HBoxContainer.new()
	root_vbox.add_child(header)
	var title := Label.new()
	title.text = "JOURNAL"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", int(15 * S))
	title.add_theme_color_override("font_color", COL_GOLD)
	header.add_child(title)
	var hint := Label.new()
	hint.text = "[L]"
	hint.add_theme_font_size_override("font_size", int(11 * S))
	hint.add_theme_color_override("font_color", COL_SUBTEXT)
	header.add_child(hint)

	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 0)
	root_vbox.add_child(content)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 224 * S
	content.add_child(left)
	var lscroll := ScrollContainer.new()
	lscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(lscroll)
	_left_list = VBoxContainer.new()
	_left_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_list.add_theme_constant_override("separation", 1)
	lscroll.add_child(_left_list)
	var vsep := VSeparator.new()
	var vsty := StyleBoxFlat.new()
	vsty.bg_color = COL_SEP
	vsty.set_content_margin(SIDE_LEFT, 1)
	vsty.set_content_margin(SIDE_RIGHT, 1)
	vsep.add_theme_stylebox_override("separator", vsty)
	content.add_child(vsep)
	var rmargin := MarginContainer.new()
	rmargin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rmargin.add_theme_constant_override("margin_left", int(10 * S))
	content.add_child(rmargin)
	var rscroll := ScrollContainer.new()
	rscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rmargin.add_child(rscroll)
	_right_content = VBoxContainer.new()
	_right_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_content.add_theme_constant_override("separation", int(6 * S))
	rscroll.add_child(_right_content)

	root_vbox.add_child(_hsep())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(6 * S))
	root_vbox.add_child(row)
	_abandon_btn = _make_action_btn("ABANDON")
	_abandon_btn.pressed.connect(_on_abandon_pressed)
	row.add_child(_abandon_btn)
	_track_btn = _make_action_btn("TRACK")
	_track_btn.tooltip_text = "Every active quest is tracked for now (pin/unpin comes later, as in 2D)."
	row.add_child(_track_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var close_btn := _make_action_btn("CLOSE  [Esc]")
	close_btn.pressed.connect(close)
	row.add_child(close_btn)


# ------------------------------------------------------------------ quest pane (as 2D)

func _refresh_quests_pane() -> void:
	_quest_btns.clear()
	for child in _left_list.get_children():
		_left_list.remove_child(child)
		child.queue_free()
	var tracked := _log.get_tracked_quest_ids()
	if _selected_quest.is_empty() or not tracked.has(_selected_quest):
		_selected_quest = tracked[0] if not tracked.is_empty() else ""
	var any_group := false
	for group in QUEST_GROUPS:
		var gq: Array = []
		for qid in tracked:
			var qt := String(QuestData.get_quest_data(qid).get("quest_type", "main"))
			if (group.filter == "main" and qt != "side") or (group.filter == "side" and qt == "side"):
				gq.append(qid)
		if gq.is_empty():
			continue
		any_group = true
		_build_group_header(group.label, gq.size())
		if not _group_collapsed.get(group.label, false):
			for qid in gq:
				_build_quest_row(qid)
	if not any_group:
		_left_list.add_child(_label("No active quests.", 12, COL_DIM))
	_refresh_quest_detail()
	_update_bottom_buttons()


func _build_group_header(glabel: String, count: int) -> void:
	var collapsed: bool = _group_collapsed.get(glabel, false)
	var btn := Button.new()
	btn.text = "%s  %s  (%d)" % ["▶" if collapsed else "▼", glabel, count]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", int(11 * S))
	btn.add_theme_color_override("font_color", COL_CYAN)
	var n := StyleBoxFlat.new()
	n.bg_color = COL_GRP_BG
	n.set_content_margin_all(5 * S)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = COL_GRP_HOVER
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("focus", n)
	btn.pressed.connect(func() -> void:
		_group_collapsed[glabel] = not _group_collapsed.get(glabel, false)
		_refresh_quests_pane())
	_left_list.add_child(btn)


func _build_quest_row(quest_id: String) -> void:
	var data := QuestData.get_quest_data(quest_id)
	var complete := _log.get_state(quest_id) == QuestLog.STATE_COMPLETE
	var side := String(data.get("quest_type", "main")) == "side"
	var btn := Button.new()
	btn.text = ("  !  " if complete else "  ") + String(data.get("title", quest_id))
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", int(12 * S))
	btn.add_theme_color_override("font_color", COL_AMBER if complete else (COL_GREEN if side else COL_GOLD))
	_apply_row_style(btn, quest_id == _selected_quest)
	btn.pressed.connect(func() -> void: _select_quest(quest_id))
	_left_list.add_child(btn)
	_quest_btns[quest_id] = btn


func _select_quest(quest_id: String) -> void:
	_selected_quest = quest_id
	for qid in _quest_btns:
		_apply_row_style(_quest_btns[qid], qid == quest_id)
	_refresh_quest_detail()
	_update_bottom_buttons()


func _refresh_quest_detail() -> void:
	for child in _right_content.get_children():
		_right_content.remove_child(child)
		child.queue_free()
	if _selected_quest.is_empty():
		_right_content.add_child(_label("Select a quest.", 12, COL_DIM))
		return
	var data := QuestData.get_quest_data(_selected_quest)
	var complete := _log.get_state(_selected_quest) == QuestLog.STATE_COMPLETE
	var side := String(data.get("quest_type", "main")) == "side"
	_right_content.add_child(_label(String(data.get("title", _selected_quest)), 16, COL_AMBER if complete else (COL_GREEN if side else COL_GOLD)))
	var giver := String(data.get("giver", ""))
	if not giver.is_empty():
		_right_content.add_child(_label("Given by:   " + giver, 11, COL_SUBTEXT))
	var dialogue: Dictionary = data.get("dialogue", {})
	var flavor: Array = dialogue.get("ready", []) if complete else dialogue.get("in_progress", [])
	if not flavor.is_empty():
		_right_content.add_child(_hsep())
		_right_content.add_child(_label("\"%s\"" % flavor[0], 11, COL_SUBTEXT))
	var desc := String(data.get("description", ""))
	if not desc.is_empty():
		_right_content.add_child(_hsep())
		_right_content.add_child(_label(desc, 12, COL_TEXT))
	var obj := _log.get_objective_text(_selected_quest)
	if not obj.is_empty():
		_right_content.add_child(_label(obj, 12, Color(0.6, 0.85, 1.0)))
	var rewards: Dictionary = data.get("rewards", {})
	var xp := float(rewards.get("xp", 0.0))
	var credits := int(rewards.get("credits", 0))
	var item: Dictionary = rewards.get("item", {})
	if xp > 0.0 or credits > 0 or not item.is_empty():
		_right_content.add_child(_hsep())
		_right_content.add_child(_label("Rewards:", 12, COL_CYAN))
		if xp > 0.0:
			_right_content.add_child(_label("  +%.0f XP" % xp, 12, COL_TEXT))
		if credits > 0:
			_right_content.add_child(_label("  +%d Credits" % credits, 12, COL_TEXT))
		if not item.is_empty():
			_right_content.add_child(_label("  " + String(item.get("item_name", "Unknown Item")), 12,
					RARITY_COLORS.get(String(item.get("rarity", "common")), COL_TEXT)))


func _on_abandon_pressed() -> void:
	if _selected_quest.is_empty():
		return
	_log.abandon(_selected_quest)
	_selected_quest = ""
	_refresh_quests_pane()


func _update_bottom_buttons() -> void:
	var can_act := not _selected_quest.is_empty()
	_abandon_btn.modulate.a = 1.0 if can_act else 0.35
	_track_btn.modulate.a = 1.0 if can_act else 0.35


# ------------------------------------------------------------------ style helpers (as 2D, scaled)

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", int(size * S))
	l.add_theme_color_override("font_color", color)
	return l


func _hsep() -> HSeparator:
	var sep := HSeparator.new()
	var sty := StyleBoxFlat.new()
	sty.bg_color = COL_SEP
	sty.set_content_margin(SIDE_TOP, 1)
	sty.set_content_margin(SIDE_BOTTOM, 1)
	sep.add_theme_stylebox_override("separator", sty)
	return sep


func _make_action_btn(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.add_theme_font_size_override("font_size", int(11 * S))
	btn.add_theme_color_override("font_color", COL_TEXT)
	var sty := StyleBoxFlat.new()
	sty.bg_color = Color(0.10, 0.13, 0.18, 1.0)
	sty.border_color = Color(0.3, 0.5, 0.65, 0.5)
	sty.set_border_width_all(1)
	sty.set_corner_radius_all(3)
	sty.set_content_margin_all(5 * S)
	btn.add_theme_stylebox_override("normal", sty)
	var h := sty.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.16, 0.20, 0.28, 1.0)
	h.border_color = COL_CYAN
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	return btn


func _apply_row_style(btn: Button, selected: bool) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = COL_SEL_ROW if selected else Color(0, 0, 0, 0)
	n.set_content_margin_all(4 * S)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = COL_SEL_ROW if selected else COL_HOVER_ROW
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("focus", n)
