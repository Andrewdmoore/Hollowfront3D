class_name AchievementToast
extends CanvasLayer
## The "Achievement earned" popup (game-feel: a short overshoot pop, a hold, a fade): top centre, one at a time from a
## queue, HOLD seconds each. Listens to Achievements.earned_hook. Tweens run on real time, so hit-stop and pauses
## never freeze it.

const HOLD := 3.6
var _queue: Array[Dictionary] = []
var _card: PanelContainer
var _name: Label
var _sub: Label
var _badge: AchievementsPanel.Badge
var _busy := false
var shown: Array[String] = []


func _ready() -> void:
	layer = 9
	add_to_group(&"achievement_toast")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_card = PanelContainer.new()
	_card.name = "Toast"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override(&"panel", UIKit.box(Color(0.07, 0.06, 0.04, 0.95), UIKit.AMBER, 2, 6.0, 12.0))
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.offset_left = -270
	_card.offset_right = 270
	_card.offset_top = 14           # (the free strip between the player frame and the minimap, clear of windows)
	_card.pivot_offset = Vector2(270, 40)
	root.add_child(_card)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	_card.add_child(hb)
	_badge = AchievementsPanel.Badge.new()
	_badge.lit = true
	_badge.custom_minimum_size = Vector2(56, 56)
	hb.add_child(_badge)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	hb.add_child(vb)
	vb.add_child(UIKit.label("ACHIEVEMENT EARNED", 14, UIKit.CYAN, "head_bold"))
	_name = UIKit.label("", 24, UIKit.AMBER, "head_bold")
	vb.add_child(_name)
	_sub = UIKit.label("", 15, UIKit.TEXT, "medium")
	vb.add_child(_sub)
	_card.visible = false
	Achievements.earned_hook.append(push)


func _exit_tree() -> void:
	Achievements.earned_hook.erase(push)


func push(e: Dictionary) -> void:
	_queue.append(e)
	shown.append(String(e.id))
	if not _busy:
		_next()


func is_showing() -> bool:
	return _card.visible


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var e: Dictionary = _queue.pop_front()
	_name.text = String(e.name)
	_badge.points = int(e.get("points", 0))
	_badge.queue_redraw()
	_sub.text = "%d points%s" % [int(e.get("points", 0)), ("  ·  Title: %s" % String(e.title)) if e.has("title") else ""]
	_card.visible = true
	_card.modulate.a = 0.0
	_card.scale = Vector2(0.7, 0.7)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_card, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(_card, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(HOLD)
	tw.tween_property(_card, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void:
		_card.visible = false
		_next())
