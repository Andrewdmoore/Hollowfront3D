class_name LoadingScreen
extends CanvasLayer
## A full-screen loading card (entering a dungeon instance: Underdeep.enter_instance): a dimmed render of the place,
## its name large, a line under it ("Dungeon -- Levels 12-14"), a tip, and a progress bar. finish() fades it out.

var _bar: ProgressBar
var _root: Control
var title := ""


static func show_for(tree: SceneTree, place: String, subtitle: String, tip: String, backdrop := "") -> LoadingScreen:
	var s := LoadingScreen.new()
	s.title = place
	tree.current_scene.add_child(s)
	s._build(place, subtitle, tip, backdrop)
	return s


func _build(place: String, subtitle: String, tip: String, backdrop: String) -> void:
	name = "LoadingScreen"
	layer = 60
	add_to_group(&"loading_screen")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.025, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	if backdrop != "" and ResourceLoader.exists(backdrop):
		var art := TextureRect.new()
		art.texture = load(backdrop) as Texture2D
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.modulate = Color(0.45, 0.5, 0.5)
		_root.add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var name_l := UIKit.label(place.to_upper(), 58, UIKit.BOSS_TRIM, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	name_l.name = "Place"
	name_l.anchor_right = 1.0
	name_l.anchor_top = 0.62
	name_l.anchor_bottom = 0.62
	name_l.offset_bottom = 70.0
	name_l.add_theme_constant_override("outline_size", 10)
	name_l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_root.add_child(name_l)
	var sub := UIKit.label(subtitle, 22, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	sub.name = "Subtitle"
	sub.anchor_right = 1.0
	sub.anchor_top = 0.62
	sub.anchor_bottom = 0.62
	sub.offset_top = 72.0
	sub.offset_bottom = 102.0
	_root.add_child(sub)
	var tip_l := UIKit.label(tip, 17, UIKit.TEXT_DIM, "label", HORIZONTAL_ALIGNMENT_CENTER)
	tip_l.name = "Tip"
	tip_l.anchor_right = 1.0
	tip_l.anchor_top = 1.0
	tip_l.anchor_bottom = 1.0
	tip_l.offset_top = -112.0
	tip_l.offset_bottom = -84.0
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_root.add_child(tip_l)
	_bar = UIKit.bar(UIKit.AMBER)
	_bar.name = "Progress"
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 1.0
	_bar.anchor_bottom = 1.0
	_bar.offset_left = -300.0
	_bar.offset_right = 300.0
	_bar.offset_top = -70.0
	_bar.offset_bottom = -58.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_root.add_child(_bar)


func set_progress(f: float) -> void:
	_bar.value = maxf(_bar.value, clampf(f, 0.0, 1.0))


func progress() -> float:
	return _bar.value


## Done: fills the bar, fades out, goes.
func finish() -> void:
	set_progress(1.0)
	remove_from_group(&"loading_screen")
	var tw := create_tween()
	tw.tween_interval(0.15)
	tw.tween_property(_root, "modulate:a", 0.0, 0.45)
	tw.tween_callback(queue_free)
