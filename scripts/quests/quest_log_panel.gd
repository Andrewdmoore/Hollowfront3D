extends CanvasLayer
## Quest journal (ported from the 2D quest_log_panel.gd, sizes x1.5 for 1080p): the quest list on the left, grouped
## by area in the order you travel them (data/leveling.json path; the Wanted Board's bounties last), each row "[level]
## title" in its difficulty colour (KillXP.con_color: red / orange / yellow / green / gray against your level); details
## (giver, area, flavor line, description, live progress, rewards) on the right, ABANDON / TRACK / CLOSE below; the
## zone's progress (quests turned in of all of them) under the list.
## L toggles (the micro-menu's Quest Log button), Esc closes. Shared window frame (UIWindow), theme buttons. The 2D Fishing Log tab is left out until fishing is ported.

const S := 1.5
const COL_CYAN := UIKit.CYAN
const COL_GOLD := UIKit.AMBER
const COL_GREEN := Color(0.55, 0.9, 0.7, 1.0)
const COL_AMBER := Color(0.4, 0.88, 0.42, 1.0)     # ready to turn in
const COL_TEXT := UIKit.TEXT
const COL_SUBTEXT := UIKit.TEXT_DIM
const COL_DIM := Color(0.42, 0.42, 0.42, 1.0)
const COL_SEP := Color(0.34, 0.36, 0.38, 0.55)
const COL_HOVER_ROW := Color(0.14, 0.135, 0.12, 0.9)
const COL_SEL_ROW := Color(0.2, 0.16, 0.09, 0.95)
const COL_GRP_BG := Color(0.05, 0.055, 0.06, 0.95)
const COL_GRP_HOVER := Color(0.1, 0.11, 0.12, 0.95)
const BOUNTY_GROUP := "Wanted Board"

var panel: Panel
var _left_list: VBoxContainer
var _right_content: VBoxContainer
var _abandon_btn: Button
var _track_btn: Button
var _replay_btn: Button
var _selected_quest := ""
var _group_collapsed := {}
var _quest_btns := {}
var _log: QuestLog
var _zone_label: Label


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
	_build_ui_children(UIWindow.frame(panel, "quest_log", "QUEST LOG", "L", UIKit.AMBER, close))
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


func close() -> void:
	if panel.visible:
		VoiceOver.instance().stop()
	panel.visible = false


## The selected quest's offer, said again in its giver's voice (the REPLAY button). False if it has no voice.
func replay() -> bool:
	var v := _replay_voice()
	if v == "":
		return false
	return VoiceOver.instance().say_all(v, QuestData.get_quest_data(_selected_quest).get("dialogue", {}).get("available", []), true)


func _replay_voice() -> String:
	if _selected_quest.is_empty():
		return ""
	var data := QuestData.get_quest_data(_selected_quest)
	var v := VoiceCast.for_name(String(data.get("giver", "")))
	for l in data.get("dialogue", {}).get("available", []):
		if VoiceOver.has_line(v, String(l)):
			return v
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_quest_log") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ construction (as 2D)

## The panel's content (in the window frame's content area: UIWindow).
func _build_ui_children(frame_content: Control) -> void:
	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", int(4 * S))
	frame_content.add_child(root_vbox)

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
	_zone_label = _label("", 10, COL_SUBTEXT)
	_zone_label.name = "ZoneProgress"
	left.add_child(_zone_label)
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
	_replay_btn = _make_action_btn("REPLAY")
	_replay_btn.name = "ReplayButton"
	_replay_btn.tooltip_text = "Hear the quest giver tell it again"
	_replay_btn.pressed.connect(replay)
	row.add_child(_replay_btn)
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
	for group in groups(tracked):
		any_group = true
		_build_group_header(group.label, group.quests.size())
		if not _group_collapsed.get(group.label, false):
			for qid in group.quests:
				_build_quest_row(qid)
	if not any_group:
		_left_list.add_child(_label("No active quests.", 12, COL_DIM))
	var zp := _log.zone_progress()
	_zone_label.text = ("%s: ZONE COMPLETE" if _log.is_zone_complete() else "%s: %d / %d quests") % ([QuestLog.ZONE_NAME.to_upper()] if _log.is_zone_complete() else [QuestLog.ZONE_NAME, zp.x, zp.y])
	_zone_label.add_theme_color_override("font_color", COL_GOLD if _log.is_zone_complete() else COL_SUBTEXT)
	_refresh_quest_detail()
	_update_bottom_buttons()


## The quest groups for `quest_ids`: [{label, quests}] by area along the zone's path (then any other area), the
## Wanted Board's bounties last; within a group by level.
static func groups(quest_ids: Array) -> Array:
	var by_area := {}
	var bounties: Array = []
	for qid in quest_ids:
		var data := QuestData.get_quest_data(qid)
		if data.has("bounty"):
			bounties.append(qid)
			continue
		var area := String(data.get("area", ""))
		if not by_area.has(area):
			by_area[area] = []
		by_area[area].append(qid)
	var order: Array = Leveling.path().duplicate()
	for a in by_area:
		if not order.has(a):
			order.append(a)
	var out: Array = []
	var by_level := func(a: String, b: String) -> bool:
		return int(QuestData.get_quest_data(a).get("level", 1)) < int(QuestData.get_quest_data(b).get("level", 1))
	for a in order:
		if by_area.has(a):
			var list: Array = by_area[a]
			list.sort_custom(by_level)
			var l := Leveling.levels(a) if a != "" else Vector2i(1, 1)
			var name := String(Leveling.area(a).get("name", "Other")) if a != "" else "Other"
			out.append({"label": "%s  (%d-%d)" % [name, l.x, l.y] if l.x != l.y else name, "quests": list})
	if not bounties.is_empty():
		bounties.sort_custom(by_level)
		out.append({"label": BOUNTY_GROUP, "quests": bounties})
	return out


func _build_group_header(glabel: String, count: int) -> void:
	var collapsed: bool = _group_collapsed.get(glabel, false)
	var btn := Button.new()
	btn.text = "%s  %s  (%d)" % ["+" if collapsed else "-", glabel.to_upper(), count]
	btn.add_theme_font_override("font", UIKit.font("head"))
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", int(11 * S))
	btn.add_theme_color_override("font_color", COL_CYAN)
	var n := StyleBoxFlat.new()
	n.bg_color = COL_GRP_BG
	n.border_color = UIKit.CYAN_DIM
	n.border_width_left = 3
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
	btn.name = "Quest_" + quest_id
	var lvl := int(data.get("level", 1))
	btn.text = ("  ?  " if complete else "  ") + "[%d]%s %s" % [lvl, "" if side else "*", String(data.get("title", quest_id))]
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", int(12 * S))
	btn.add_theme_color_override("font_color", COL_AMBER if complete else KillXP.con_color(lvl, _log.player_level()))
	btn.tooltip_text = "Level %d%s" % [lvl, "  (main story)" if not side else ""]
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
	var area := String(data.get("area", ""))
	var lvl := int(data.get("level", 1))
	var where := "Level %d" % lvl
	if area != "":
		where += "   ·   " + String(Leveling.area(area).get("name", area))
	var lv_label := _label(where, 11, KillXP.con_color(lvl, _log.player_level()))
	lv_label.name = "QuestLevel"
	_right_content.add_child(lv_label)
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
	var qitem := _log.quest_item_of(_selected_quest)       # the item it has you gather / loot / carry: icon, Quest Item tag
	if qitem == "":
		qitem = String(data.get("objective", {}).get("give_on_accept", {}).get("item", ""))
	if qitem != "":
		var qrow := HBoxContainer.new()
		qrow.name = "QuestItem"
		qrow.add_theme_constant_override("separation", 8)
		var qslot := ItemSlot.new(40.0)
		qslot.set_quest_item(qitem, int(_log.quest_items.get(qitem, 0)))
		qrow.add_child(qslot)
		var ql := _label("%s   (Quest Item%s)" % [qitem, ", carried: %d" % int(_log.quest_items[qitem]) if _log.quest_items.has(qitem) else ""], 12, ItemSlot.QUEST_COLOR)
		ql.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ql.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qrow.add_child(ql)
		_right_content.add_child(qrow)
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
		if not item.is_empty():               # the reward as an item slot: its icon and the full tooltip on hover
			var it := QuestData.reward_item(_selected_quest)
			var row := HBoxContainer.new()
			row.name = "RewardItem"
			row.add_theme_constant_override("separation", 8)
			var slot := ItemSlot.new(40.0)
			slot.set_item(it)
			row.add_child(slot)
			var l := _label(it.item_name, 12, it.get_rarity_color())
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			_right_content.add_child(row)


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
	_replay_btn.disabled = _replay_voice() == ""
	_replay_btn.modulate.a = 0.35 if _replay_btn.disabled else 1.0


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
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size.y = 40
	return btn


func _apply_row_style(btn: Button, selected: bool) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = COL_SEL_ROW if selected else Color(0, 0, 0, 0)
	n.border_color = UIKit.AMBER
	n.border_width_left = 3 if selected else 0
	n.set_content_margin_all(4 * S)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = COL_SEL_ROW if selected else COL_HOVER_ROW
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", h)
	btn.add_theme_stylebox_override("focus", n)
