extends CanvasLayer
## On-screen quest HUD: the quest tracker on the right under the minimap (ported from the 2D quest_tracker.gd;
## click a quest title to collapse / expand its objectives, the header collapses the whole list) and a short message
## feed for quest events and story lines (the 2D build printed those to chat). XP shows on the combat HUD's XP bar
## and Credits on the character sheet; readout_text() still reports both.

const MAX_TRACKED := 4
const MAX_MESSAGES := 6
const MESSAGE_SECONDS := 7.0
const TRACKER_WIDTH := 330.0
## Top of the tracker: just under the minimap's name plate.
const TRACKER_TOP := 336.0
const COL_HEADER := UIKit.CYAN
const COL_TITLE_MAIN := UIKit.AMBER
const COL_TITLE_SIDE := Color(0.55, 0.9, 0.7, 1)
const COL_OBJECTIVE := UIKit.TEXT
const COL_COMPLETE := Color(0.4, 0.88, 0.42, 1)
const COL_EMPTY := UIKit.TEXT_DIM
const COL_KIND := {"system": UIKit.AMBER, "loot": Color(0.55, 0.9, 0.7), "story": UIKit.TEXT}

var _log: QuestLog
var _tracker: Control
var _list: VBoxContainer
var _feed: VBoxContainer
var _lines := PackedStringArray()
var _collapsed := {}
var _all_collapsed := false


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	_tracker = Control.new()
	_tracker.name = "QuestTracker"
	_tracker.anchor_left = 1.0
	_tracker.anchor_right = 1.0
	_tracker.offset_left = -TRACKER_WIDTH - 24.0
	_tracker.offset_right = -24.0
	_tracker.offset_top = TRACKER_TOP
	_tracker.offset_bottom = TRACKER_TOP + 100.0
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_tracker)
	var f := UIKit.decorate(_tracker, UIKit.CYAN, false)
	f.fill = Color(0.05, 0.055, 0.06, 0.55)          # subtle: the world stays readable behind it
	f.scanlines = false
	_list = VBoxContainer.new()
	_list.position = Vector2(12, 8)
	_list.size = Vector2(TRACKER_WIDTH - 24.0, 80)
	_list.add_theme_constant_override("separation", 2)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.add_child(_list)

	_feed = VBoxContainer.new()
	_feed.name = "Messages"
	_feed.position = Vector2(24, 560)
	_feed.size = Vector2(700, 300)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 3)
	root.add_child(_feed)

	_log = QuestLog.instance()
	_log.quest_state_changed.connect(func(_id: String) -> void: _refresh_tracker())
	_log.notify.connect(show_message)
	_refresh_tracker()


func show_message(text: String, kind: String = "system") -> void:
	var row := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.025, 0.03, 0.55)
	sb.border_color = COL_KIND.get(kind, COL_OBJECTIVE)
	sb.border_width_left = 3
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var l := UIKit.label(text, 20, COL_KIND.get(kind, COL_OBJECTIVE), "medium")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 660
	row.add_child(l)
	_feed.add_child(row)
	while _feed.get_child_count() > MAX_MESSAGES:
		_feed.get_child(0).free()
	var tw := row.create_tween()
	tw.tween_interval(MESSAGE_SECONDS)
	tw.tween_property(row, "modulate:a", 0.0, 1.0)
	tw.tween_callback(row.queue_free)


## The tracker's text lines (header, titles, "  objective"), whether or not they're collapsed.
func tracker_lines() -> PackedStringArray:
	return _lines


func readout_text() -> String:
	return "XP  %d        Credits  %d" % [int(_log.xp), _log.credits]


## Same wording as the 2D tracker.
func _refresh_tracker() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_lines = PackedStringArray()
	var ids := _log.get_tracked_quest_ids()
	var header := _title_button(("+ " if _all_collapsed else "- ") + "QUESTS", "head_bold", 17, COL_HEADER)
	header.pressed.connect(func() -> void:
		_all_collapsed = not _all_collapsed
		_refresh_tracker())
	if ids.size() > 0:
		var count := UIKit.label("%d" % ids.size(), 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
		count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		header.add_child(count)
	_list.add_child(header)
	_lines.append("QUEST TRACKER")
	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(sep)
	if ids.is_empty():
		_lines.append("No active quests")
		_list.add_child(_line("No active quests", 17, COL_EMPTY))
	for i in mini(ids.size(), MAX_TRACKED):
		var id := ids[i]
		var data := QuestData.get_quest_data(id)
		var complete := _log.get_state(id) == QuestLog.STATE_COMPLETE
		var side := String(data.get("quest_type", "main")) == "side"
		var title := ("[Side] " if side else "") + String(data.get("title", id)) + (" - Ready!" if complete else "")
		var obj := _log.get_objective_text(id)
		_lines.append(title)
		if not obj.is_empty():
			_lines.append("  " + obj)
		if _all_collapsed:
			continue
		var folded: bool = _collapsed.get(id, false)
		var btn := _title_button(("+ " if folded else "- ") + title, "bold", 19,
				COL_COMPLETE if complete else (COL_TITLE_SIDE if side else COL_TITLE_MAIN))
		btn.pressed.connect(func() -> void:
			_collapsed[id] = not _collapsed.get(id, false)
			_refresh_tracker())
		_list.add_child(btn)
		if not folded and not obj.is_empty():
			_list.add_child(_line(obj, 17, COL_COMPLETE if complete else COL_OBJECTIVE, 18.0))
	if ids.size() > MAX_TRACKED and not _all_collapsed:
		_lines.append("  +%d more..." % (ids.size() - MAX_TRACKED))
		_list.add_child(_line("+%d more..." % (ids.size() - MAX_TRACKED), 16, COL_EMPTY, 18.0))
	_fit_tracker.call_deferred()


func _fit_tracker() -> void:
	_list.size.y = 0.0
	_tracker.offset_bottom = TRACKER_TOP + _list.get_combined_minimum_size().y + 18.0


## A flat clickable line (quest title / header): no button plate, brightens on hover.
func _title_button(text: String, kind: String, size: int, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size = Vector2(TRACKER_WIDTH - 24.0, size + 8)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, empty)
	b.add_theme_font_override("font", UIKit.font(kind))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", color)
	b.add_theme_color_override("font_hover_color", color.lightened(0.3))
	b.add_theme_color_override("font_pressed_color", color)
	b.add_theme_color_override("font_hover_pressed_color", color.lightened(0.3))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	b.add_theme_constant_override("outline_size", 4)
	return b


func _line(text: String, size: int, color: Color, indent := 0.0) -> Control:
	var l := UIKit.label(text, size, color, "medium")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = TRACKER_WIDTH - 24.0 - indent
	if indent <= 0.0:
		return l
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", int(indent))
	m.add_child(l)
	return m
