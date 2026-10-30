class_name BossBar
extends CanvasLayer
## The boss fight HUD (scripts/combat/boss_encounter.gd):
##   top centre  the boss's name and title over a wide health bar in the HUD's boss trim, the percentage, and a marker
##               (a tick with its percentage) at every phase change still ahead -- crossed ones dim
##   middle      the raid warning: a big line for an ability you must react to ("The Maw inhales deeply...!"), with a
##               fill bar under it that runs down to the moment it lands
##   intro       a title card the first time you walk into an arena: the name large, the title under it, fading out
## One per scene (instance()); a fight shows / hides it.

const WIDTH := 560.0
const BAR_H := 22.0

var _panel: Control
var _name: Label
var _title: Label
var _bar: ProgressBar
var _pct: Label
var _ticks: Array = []          # [ColorRect, Label, fraction]
var _warn: Label
var _warn_bar: ProgressBar
var _warn_left := 0.0
var _warn_total := 1.0
var _card: Control
var _card_name: Label
var _card_title: Label
var _card_left := 0.0
var shown := false
var boss_name := ""


static func instance(tree: SceneTree) -> BossBar:
	var b := tree.get_first_node_in_group(&"boss_bar") as BossBar
	if b == null:
		b = BossBar.new()
		tree.current_scene.add_child(b)
	return b


func _ready() -> void:
	name = "BossBar"
	layer = 12
	add_to_group(&"boss_bar")
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# ---- the bar
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.add_theme_stylebox_override("panel", UIKit.box(UIKit.GUNMETAL, UIKit.BOSS_TRIM, 2, 6.0))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	root.add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)          # (in the tree first: anchors set outside it go wrong)
	_panel.offset_left = -(WIDTH + 28.0) * 0.5
	_panel.offset_right = (WIDTH + 28.0) * 0.5
	_panel.offset_top = 14.0
	_panel.offset_bottom = 14.0 + 76.0
	_name = UIKit.label("", 19, UIKit.BOSS_TRIM, "head_bold", HORIZONTAL_ALIGNMENT_LEFT)
	_name.name = "Name"
	_name.position = Vector2(14, 5)
	_name.size = Vector2(WIDTH * 0.6, 24)
	_panel.add_child(_name)
	_title = UIKit.label("", 12, UIKit.TEXT_DIM, "label", HORIZONTAL_ALIGNMENT_RIGHT)
	_title.name = "Title"
	_title.position = Vector2(14 + WIDTH * 0.4, 9)
	_title.size = Vector2(WIDTH * 0.6, 20)
	_panel.add_child(_title)
	_bar = UIKit.bar(UIKit.HEALTH_ENEMY)
	_bar.name = "Health"
	_bar.position = Vector2(14, 34)
	_bar.size = Vector2(WIDTH, BAR_H)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_panel.add_child(_bar)
	_pct = UIKit.label("", 13, UIKit.TEXT, "label", HORIZONTAL_ALIGNMENT_CENTER)
	_pct.name = "Percent"
	_pct.position = Vector2(14, 35)
	_pct.size = Vector2(WIDTH, BAR_H)
	_panel.add_child(_pct)
	# ---- the raid warning
	_warn = UIKit.label("", 30, Color(1.0, 0.42, 0.25), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_warn.name = "Warning"
	_warn.anchor_left = 0.0
	_warn.anchor_right = 1.0
	_warn.anchor_top = 0.24
	_warn.anchor_bottom = 0.24
	_warn.offset_bottom = 40.0
	_warn.add_theme_constant_override("outline_size", 8)
	_warn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_warn.visible = false
	root.add_child(_warn)
	_warn_bar = UIKit.bar(Color(1.0, 0.42, 0.25))
	_warn_bar.name = "WarningTimer"
	_warn_bar.anchor_left = 0.5
	_warn_bar.anchor_right = 0.5
	_warn_bar.anchor_top = 0.24
	_warn_bar.anchor_bottom = 0.24
	_warn_bar.offset_left = -170.0
	_warn_bar.offset_right = 170.0
	_warn_bar.offset_top = 46.0
	_warn_bar.offset_bottom = 54.0
	_warn_bar.max_value = 1.0
	_warn_bar.step = 0.0
	_warn_bar.visible = false
	root.add_child(_warn_bar)
	# ---- the intro card
	_card = Control.new()
	_card.name = "Intro"
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	root.add_child(_card)
	_card_name = UIKit.label("", 44, UIKit.BOSS_TRIM, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_card_name.name = "CardName"
	_card_name.anchor_right = 1.0
	_card_name.anchor_top = 0.33
	_card_name.anchor_bottom = 0.33
	_card_name.offset_bottom = 56.0
	_card_name.add_theme_constant_override("outline_size", 10)
	_card_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_card.add_child(_card_name)
	_card_title = UIKit.label("", 18, UIKit.TEXT, "label", HORIZONTAL_ALIGNMENT_CENTER)
	_card_title.name = "CardTitle"
	_card_title.anchor_right = 1.0
	_card_title.anchor_top = 0.33
	_card_title.anchor_bottom = 0.33
	_card_title.offset_top = 58.0
	_card_title.offset_bottom = 84.0
	_card_title.add_theme_constant_override("outline_size", 6)
	_card_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_card.add_child(_card_title)


## Shows the bar for a fight: `phases` are the health fractions where it changes (markers on the bar).
func show_boss(display_name: String, title: String, phases: Array) -> void:
	shown = true
	boss_name = display_name
	_name.text = display_name
	_title.text = title
	for t in _ticks:
		(t[0] as Node).queue_free()
		(t[1] as Node).queue_free()
	_ticks.clear()
	for f in phases:
		var tick := ColorRect.new()
		tick.name = "Phase_%d" % roundi(float(f) * 100.0)
		tick.color = UIKit.BOSS_TRIM
		tick.size = Vector2(3, BAR_H + 8)
		tick.position = Vector2(14 + WIDTH * float(f) - 1.5, 30)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(tick)
		var lab := UIKit.label("%d%%" % roundi(float(f) * 100.0), 10, UIKit.BOSS_TRIM, "label", HORIZONTAL_ALIGNMENT_CENTER)
		lab.position = Vector2(14 + WIDTH * float(f) - 20, 57)
		lab.size = Vector2(40, 14)
		_panel.add_child(lab)
		_ticks.append([tick, lab, float(f)])
	set_health(1.0)
	_panel.visible = true


func hide_boss() -> void:
	shown = false
	_panel.visible = false
	_warn.visible = false
	_warn_bar.visible = false
	_warn_left = 0.0


func set_health(fraction: float) -> void:
	_bar.value = clampf(fraction, 0.0, 1.0)
	_pct.text = "%d%%" % ceili(clampf(fraction, 0.0, 1.0) * 100.0)
	for t in _ticks:
		var past: bool = fraction <= float(t[2])
		(t[0] as ColorRect).color = Color(UIKit.BOSS_TRIM, 0.35 if past else 1.0)
		(t[1] as Label).modulate.a = 0.4 if past else 1.0


## The health shown (tests).
func health_shown() -> float:
	return _bar.value


## A raid warning: `text` big in the middle; a bar runs down over `seconds` (the time until it lands).
func warn(text: String, seconds: float, color := Color(1.0, 0.42, 0.25)) -> void:
	_warn.text = text
	_warn.add_theme_color_override("font_color", color)
	_warn.visible = true
	_warn_bar.visible = seconds > 0.0
	_warn_total = maxf(seconds, 0.01)
	_warn_left = maxf(seconds, 1.5)


func warning_text() -> String:
	return _warn.text if _warn.visible else ""


## The arena's title card.
func intro(display_name: String, title: String) -> void:
	_card_name.text = display_name
	_card_title.text = title
	_card.visible = true
	_card.modulate.a = 0.0
	_card_left = 4.0


func intro_text() -> String:
	return _card_name.text if _card.visible else ""


func _process(delta: float) -> void:
	if _warn_left > 0.0:
		_warn_left -= delta
		_warn_bar.value = clampf(_warn_left / _warn_total, 0.0, 1.0)
		_warn.modulate.a = clampf(_warn_left / 0.4, 0.0, 1.0)
		if _warn_left <= 0.0:
			_warn.visible = false
			_warn_bar.visible = false
	if _card_left > 0.0:
		_card_left -= delta
		_card.modulate.a = clampf(minf((4.0 - _card_left) / 0.6, _card_left / 0.9), 0.0, 1.0)
		if _card_left <= 0.0:
			_card.visible = false
