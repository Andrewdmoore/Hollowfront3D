extends CanvasLayer
## On-screen quest HUD: XP / Credits readout (top left), quest tracker (ported from the 2D quest_tracker.gd,
## 1.5x for 1080p) and a short message feed for quest events and story lines (the 2D build printed those to chat).

const MAX_TRACKED := 4
const MAX_MESSAGES := 6
const MESSAGE_SECONDS := 7.0
const COL_HEADER := Color(0.35, 0.75, 0.95, 1.0)
const COL_TITLE_MAIN := Color(1, 0.85, 0.2, 1)
const COL_TITLE_SIDE := Color(0.55, 0.9, 0.7, 1)
const COL_OBJECTIVE := Color(0.85, 0.85, 0.9, 1)
const COL_COMPLETE := Color(0.35, 0.85, 0.4, 1)
const COL_EMPTY := Color(0.5, 0.5, 0.55, 0.6)
const COL_KIND := {"system": Color(1, 0.85, 0.2), "loot": Color(0.55, 0.9, 0.7), "story": Color(0.85, 0.85, 0.9)}

var _log: QuestLog
var _readout: Label
var _tracker: Panel
var _list: VBoxContainer
var _feed: VBoxContainer


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	var stats := Panel.new()
	stats.name = "Stats"
	stats.position = Vector2(24, 124)
	stats.size = Vector2(420, 56)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_theme_stylebox_override("panel", _frame())
	root.add_child(stats)
	_readout = Label.new()
	_readout.name = "Readout"
	_readout.position = Vector2(16, 0)
	_readout.size = Vector2(390, 56)
	_readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_readout.add_theme_font_size_override("font_size", 22)
	_readout.add_theme_color_override("font_color", COL_TITLE_MAIN)
	stats.add_child(_readout)

	_tracker = Panel.new()
	_tracker.name = "QuestTracker"
	_tracker.position = Vector2(24, 196)
	_tracker.size = Vector2(420, 330)
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker.add_theme_stylebox_override("panel", _frame())
	root.add_child(_tracker)
	_list = VBoxContainer.new()
	_list.position = Vector2(12, 9)
	_list.size = Vector2(396, 312)
	_list.add_theme_constant_override("separation", 4)
	_tracker.add_child(_list)

	_feed = VBoxContainer.new()
	_feed.name = "Messages"
	_feed.position = Vector2(24, 560)
	_feed.size = Vector2(700, 300)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 4)
	root.add_child(_feed)

	_log = QuestLog.instance()
	_log.quest_state_changed.connect(func(_id: String) -> void: _refresh_tracker())
	_log.stats_changed.connect(_refresh_stats)
	_log.notify.connect(show_message)
	_refresh_stats()
	_refresh_tracker()


func show_message(text: String, kind: String = "system") -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 700
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", COL_KIND.get(kind, COL_OBJECTIVE))
	_shadow(l)
	_feed.add_child(l)
	while _feed.get_child_count() > MAX_MESSAGES:
		_feed.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(MESSAGE_SECONDS)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)


func tracker_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for c in _list.get_children():
		if c is Label and not c.is_queued_for_deletion():
			out.append((c as Label).text)
	return out


func readout_text() -> String:
	return _readout.text


func _refresh_stats() -> void:
	_readout.text = "XP  %d        Credits  %d" % [int(_log.xp), _log.credits]


## Same layout and wording as the 2D tracker.
func _refresh_tracker() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_list.add_child(_line("QUEST TRACKER", 18, COL_HEADER))
	var sep := HSeparator.new()
	var sep_style := StyleBoxFlat.new()
	sep_style.bg_color = Color(0.35, 0.75, 0.95, 0.2)
	sep_style.content_margin_top = 1.5
	sep_style.content_margin_bottom = 1.5
	sep.add_theme_stylebox_override("separator", sep_style)
	_list.add_child(sep)
	var ids := _log.get_tracked_quest_ids()
	if ids.is_empty():
		_list.add_child(_line("No active quests", 16, COL_EMPTY))
		_fit_tracker.call_deferred()
		return
	for i in mini(ids.size(), MAX_TRACKED):
		var id := ids[i]
		var data := QuestData.get_quest_data(id)
		var complete := _log.get_state(id) == QuestLog.STATE_COMPLETE
		var side := String(data.get("quest_type", "main")) == "side"
		var title := ("[Side] " if side else "") + String(data.get("title", id)) + (" - Ready!" if complete else "")
		_list.add_child(_line(title, 18, COL_COMPLETE if complete else (COL_TITLE_SIDE if side else COL_TITLE_MAIN)))
		var obj := _log.get_objective_text(id)
		if not obj.is_empty():
			_list.add_child(_line("  " + obj, 16, COL_OBJECTIVE))
	if ids.size() > MAX_TRACKED:
		_list.add_child(_line("  +%d more..." % (ids.size() - MAX_TRACKED), 15, COL_EMPTY))
	_fit_tracker.call_deferred()


func _fit_tracker() -> void:
	_tracker.size.y = _list.get_combined_minimum_size().y + 18.0


func _line(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 396
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_shadow(l)
	return l


func _shadow(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)


func _frame() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.07, 0.09, 0.8)
	s.set_border_width_all(1)
	s.border_color = Color(0.35, 0.75, 0.95, 0.2)
	s.set_corner_radius_all(6)
	return s
