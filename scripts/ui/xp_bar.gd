class_name XpBar
extends Control
## WoW-style experience bar: a thin strip across the whole bottom of the screen, 20 segments with tick marks (taller
## every 5th), amber fill. Hovering it shows "Level X — current/needed (percent)".

const SEGMENTS := 20

var level := 1
var current := 0.0
var needed := 100.0
var _text: Label
var _hover := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_text = UIKit.label("", 14, Color(1, 0.95, 0.85), "mono", HORIZONTAL_ALIGNMENT_CENTER)
	_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text.offset_top = -1
	_text.visible = false
	add_child(_text)
	mouse_entered.connect(func() -> void: _set_hover(true))
	mouse_exited.connect(func() -> void: _set_hover(false))


func set_progress(lvl: int, cur: float, need: float) -> void:
	if lvl == level and is_equal_approx(cur, current) and is_equal_approx(need, needed):
		return
	level = lvl
	current = cur
	needed = maxf(need, 1.0)
	_text.text = text()
	queue_redraw()


## "Level X — current/needed (percent)"
func text() -> String:
	return "Level %d — %d/%d (%.1f%%)" % [level, int(current), int(needed), 100.0 * current / needed]


func _set_hover(on: bool) -> void:
	_hover = on
	_text.visible = on
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.022, 0.025, 0.96))
	var frac := clampf(current / needed, 0.0, 1.0)
	if frac > 0.0:
		draw_rect(Rect2(0, 2, w * frac, h - 3), UIKit.AMBER_DIM.lerp(UIKit.AMBER, 0.55))
		draw_rect(Rect2(0, 2, w * frac, 2), UIKit.AMBER.lightened(0.3))
		draw_line(Vector2(w * frac, 2), Vector2(w * frac, h - 1), Color(1, 0.95, 0.75, 0.9), 2.0)
	for i in range(1, SEGMENTS):
		var x := roundf(w * i / SEGMENTS)
		var major := i % 5 == 0
		draw_line(Vector2(x, 1 if major else 3), Vector2(x, h - (1 if major else 3)), Color(0, 0, 0, 0.85), 2.0)
		draw_line(Vector2(x + 1, 3), Vector2(x + 1, h - 3), Color(1, 1, 1, 0.07), 1.0)
	draw_line(Vector2(0, 0.5), Vector2(w, 0.5), UIKit.METAL, 1.0)
	draw_line(Vector2(0, h - 0.5), Vector2(w, h - 0.5), UIKit.METAL_DARK, 1.0)
	if _hover:
		draw_rect(Rect2(0, 0, w, h), Color(1, 1, 1, 0.05))
