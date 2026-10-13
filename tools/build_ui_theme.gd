extends SceneTree
## Builds res://assets/ui/ui_theme.tres, the shared UI theme, from UIKit's palette and fonts: chamfered gunmetal
## panels / buttons / fields / tooltips with thin metal borders, amber hover / press, cyan focus and info, Rajdhani
## (labels), Chakra Petch (HeaderLabel), Share Tech Mono (MonoLabel).
## Run: godot --headless --path . -s res://tools/build_ui_theme.gd

const OUT := "res://assets/ui/ui_theme.tres"


func _init() -> void:
	var t := Theme.new()
	t.default_font = UIKit.font("label")
	t.default_font_size = 20

	t.set_stylebox("panel", "Panel", UIKit.box(UIKit.GUNMETAL, UIKit.METAL, 2, 10.0, 10.0))
	t.set_stylebox("panel", "PanelContainer", UIKit.box(UIKit.GUNMETAL, UIKit.METAL, 2, 10.0, 10.0))
	t.set_stylebox("panel", "PopupPanel", UIKit.box(UIKit.GUNMETAL_DARK, UIKit.METAL, 2, 8.0, 8.0))

	# buttons: dark plate, metal rim; amber on hover / press, cyan focus ring
	var bn := UIKit.box(Color(0.11, 0.12, 0.13, 0.95), UIKit.METAL, 1, 6.0, 8.0)
	bn.content_margin_left = 14.0
	bn.content_margin_right = 14.0
	var bh := bn.duplicate() as StyleBoxFlat
	bh.bg_color = Color(0.16, 0.15, 0.12, 0.98)
	bh.border_color = UIKit.AMBER
	var bp := bh.duplicate() as StyleBoxFlat
	bp.bg_color = Color(0.07, 0.07, 0.07, 1.0)
	bp.set_border_width_all(2)
	var bd := bn.duplicate() as StyleBoxFlat
	bd.bg_color = Color(0.07, 0.075, 0.08, 0.7)
	bd.border_color = UIKit.METAL_DARK
	var bf := UIKit.box(Color(0, 0, 0, 0), UIKit.CYAN, 1, 6.0, 8.0)
	bf.draw_center = false
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bp)
	t.set_stylebox("hover_pressed", "Button", bp)
	t.set_stylebox("disabled", "Button", bd)
	t.set_stylebox("focus", "Button", bf)
	t.set_font("font", "Button", UIKit.font("bold"))
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", UIKit.TEXT)
	t.set_color("font_hover_color", "Button", UIKit.AMBER)
	t.set_color("font_pressed_color", "Button", UIKit.AMBER)
	t.set_color("font_hover_pressed_color", "Button", UIKit.AMBER)
	t.set_color("font_focus_color", "Button", UIKit.TEXT)
	t.set_color("font_disabled_color", "Button", UIKit.TEXT_DIM)

	t.set_color("font_color", "Label", UIKit.TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 2)
	for v in [["HeaderLabel", "head", UIKit.AMBER, 24], ["MonoLabel", "mono", UIKit.TEXT, 18], ["InfoLabel", "label", UIKit.CYAN, 18]]:
		t.set_type_variation(v[0], "Label")
		t.set_font("font", v[0], UIKit.font(v[1]))
		t.set_color("font_color", v[0], v[2])
		t.set_font_size("font_size", v[0], v[3])

	var le := UIKit.box(Color(0.03, 0.035, 0.04, 0.95), UIKit.METAL_DARK, 1, 5.0, 6.0)
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = UIKit.CYAN
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", UIKit.TEXT)
	t.set_color("caret_color", "LineEdit", UIKit.AMBER)

	var pbg := UIKit.box(Color(0.02, 0.022, 0.025, 0.95), UIKit.METAL_DARK, 1, 3.0, 0.0)
	var pfill := UIKit.box(UIKit.AMBER, UIKit.AMBER.lightened(0.3), 0, 3.0, 0.0)
	pfill.border_width_top = 2
	t.set_stylebox("background", "ProgressBar", pbg)
	t.set_stylebox("fill", "ProgressBar", pfill)
	t.set_font("font", "ProgressBar", UIKit.font("mono"))

	# tooltips: dark plate, cyan rim (tech / info)
	t.set_stylebox("panel", "TooltipPanel", UIKit.box(Color(0.035, 0.04, 0.045, 0.96), UIKit.CYAN_DIM, 1, 6.0, 10.0))
	t.set_font("font", "TooltipLabel", UIKit.font("medium"))
	t.set_font_size("font_size", "TooltipLabel", 19)
	t.set_color("font_color", "TooltipLabel", UIKit.TEXT)
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0.8))

	for sep in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = Color(UIKit.METAL, 0.55)
		line.thickness = 1
		line.vertical = sep == "VSeparator"
		t.set_stylebox("separator", sep, line)
		t.set_constant("separation", sep, 8)
	for sb in ["VScrollBar", "HScrollBar"]:
		var track := UIKit.box(Color(0.03, 0.033, 0.036, 0.8), Color(0, 0, 0, 0), 0, 2.0, 0.0)
		track.set_content_margin_all(2.0)
		var grab := UIKit.box(UIKit.METAL, UIKit.METAL_LIGHT, 0, 2.0, 4.0)
		var grab_h := UIKit.box(UIKit.AMBER_DIM, UIKit.AMBER, 0, 2.0, 4.0)
		t.set_stylebox("scroll", sb, track)
		t.set_stylebox("grabber", sb, grab)
		t.set_stylebox("grabber_highlight", sb, grab_h)
		t.set_stylebox("grabber_pressed", sb, grab_h)

	var err := ResourceSaver.save(t, OUT)
	print("[theme] saved %s err=%d" % [OUT, err])
	quit()
