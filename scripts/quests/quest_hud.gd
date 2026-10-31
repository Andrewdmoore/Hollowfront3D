extends CanvasLayer
## On-screen quest HUD: the quest tracker on the right under the minimap (ported from the 2D quest_tracker.gd;
## click a quest title to collapse / expand its objectives, the header collapses the whole list). Quest events and story
## lines (QuestLog.notify) go to the chat box (Chat, as the 2D build printed them to chat). XP shows on the combat HUD's
## XP bar and Credits on the character sheet; readout_text() still reports both. The zone's last quest turned in
## (QuestLog.zone_completed) brings up the "Zone complete" banner across the top of the screen for a few seconds.
## Inside a dungeon (Underdeep.current) the tracker leads with the run's objectives -- "Defeat Containment Warden K-7
## 0/1", the optional boss marked, the done ones green -- and where to go for the next one.

const MAX_TRACKED := 4
const TRACKER_WIDTH := 330.0
## Top of the tracker: just under the minimap's name plate.
const TRACKER_TOP := 336.0
const COL_HEADER := UIKit.CYAN
const COL_TITLE_MAIN := UIKit.AMBER
const COL_TITLE_SIDE := Color(0.55, 0.9, 0.7, 1)
const COL_OBJECTIVE := UIKit.TEXT
const COL_COMPLETE := Color(0.4, 0.88, 0.42, 1)
const COL_EMPTY := UIKit.TEXT_DIM

var _log: QuestLog
var _tracker: Control
var _list: VBoxContainer
var _lines := PackedStringArray()
var _collapsed := {}
var _all_collapsed := false
var _root: Control
var _dungeon_sig := ""
var _dungeon_t := 0.0
## The "Zone complete" banner (hidden until QuestLog.zone_completed).
var banner: Control
const BANNER_TIME := 7.0


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)
	_root = root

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

	_log = QuestLog.instance()
	_log.quest_state_changed.connect(func(_id: String) -> void: _refresh_tracker())
	_log.zone_completed.connect(show_zone_complete)
	Chat.instance()                     # (picks up QuestLog.notify)
	_refresh_tracker()


## The "Zone complete" moment: a gold plate across the top of the screen, the zone's name, a line of thanks; it
## fades in, holds and fades out.
func show_zone_complete(zone_name: String) -> void:
	if banner and is_instance_valid(banner):
		banner.queue_free()
	banner = Control.new()
	banner.name = "ZoneCompleteBanner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.offset_left = -430.0
	banner.offset_right = 430.0
	banner.offset_top = 150.0
	banner.offset_bottom = 300.0
	_root.add_child(banner)
	var f := UIKit.decorate(banner, UIKit.AMBER, true)
	f.fill = Color(0.06, 0.05, 0.03, 0.88)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(v)
	v.add_child(UIKit.label("ZONE COMPLETE", 46, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label(zone_name.to_upper(), 24, UIKit.TEXT, "head", HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UIKit.label("Every story told, every debt paid. Something below is still singing.", 17, UIKit.TEXT_DIM, "medium", HORIZONTAL_ALIGNMENT_CENTER))
	banner.modulate.a = 0.0
	var tw := banner.create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.8)
	tw.tween_interval(BANNER_TIME)
	tw.tween_property(banner, "modulate:a", 0.0, 1.2)
	tw.tween_callback(banner.hide)


func _process(delta: float) -> void:
	_dungeon_t -= delta
	if _dungeon_t > 0.0:
		return
	_dungeon_t = 0.25
	var sig := _dungeon_signature()
	if sig != _dungeon_sig:
		_dungeon_sig = sig
		_refresh_tracker()


## What the dungeon section shows, as a string (it's redrawn when this changes).
func _dungeon_signature() -> String:
	var u := Underdeep.current(get_tree())
	if u == null:
		return ""
	return str(u.get_instance_id()) + JSON.stringify(u.objectives())


## A message in the chat box (its channel by kind: Chat.NOTIFY_CHANNELS).
func show_message(text: String, kind: String = "system") -> void:
	Chat.instance().notify(text, kind)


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
	_add_dungeon()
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


## The dungeon's objectives, first in the tracker while the player is inside one.
func _add_dungeon() -> void:
	var u := Underdeep.current(get_tree())
	if u == null:
		return
	_lines.append(Underdeep.DISPLAY_NAME.to_upper())
	_list.add_child(_line(Underdeep.DISPLAY_NAME.to_upper() + "  ·  DUNGEON", 18, UIKit.AMBER))
	if _all_collapsed:
		return
	var hint := ""
	for o in u.objectives():
		var text := Underdeep.objective_line(o)
		_lines.append("  " + text)
		_list.add_child(_line(text, 17, COL_COMPLETE if o.done else (COL_EMPTY if o.optional else COL_OBJECTIVE), 18.0))
		if o.next:
			hint = String(o.hint)
	if hint != "":
		_lines.append("  " + hint)
		_list.add_child(_line(hint, 15, UIKit.TEXT_DIM, 18.0))
	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(sep)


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
