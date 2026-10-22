class_name UIKit
extends RefCounted
## Hollowfront's HUD look in one place: weathered gunmetal panels with chamfered (cut, not rounded) corners, thin
## metal borders with rivets, faint scanlines; amber for primary highlights, cyan for tech / info (the station lights).
## Fonts (SIL OFL, assets/ui/fonts/): Rajdhani for labels, Chakra Petch for headings, Share Tech Mono for numbers.
## ui_theme.tres (built by tools/build_ui_theme.gd) uses the same palette, so theme-driven panels match the
## code-built HUD. decorate(panel) swaps a Panel's flat stylebox for a HudFrame (grunge, bevel, rivets, scanlines).

const GUNMETAL := Color(0.085, 0.092, 0.1, 0.92)
const GUNMETAL_DARK := Color(0.045, 0.05, 0.056, 0.95)
const METAL := Color(0.34, 0.36, 0.38, 1.0)
const METAL_LIGHT := Color(0.56, 0.58, 0.6, 1.0)
const METAL_DARK := Color(0.16, 0.17, 0.18, 1.0)
const AMBER := Color(1.0, 0.68, 0.22, 1.0)
const AMBER_DIM := Color(0.62, 0.42, 0.15, 1.0)
const CYAN := Color(0.36, 0.82, 0.95, 1.0)
const CYAN_DIM := Color(0.2, 0.45, 0.55, 1.0)
const TEXT := Color(0.88, 0.87, 0.84, 1.0)
const TEXT_DIM := Color(0.58, 0.58, 0.56, 1.0)
const HEALTH := Color(0.33, 0.72, 0.28, 1.0)
const HEALTH_ENEMY := Color(0.78, 0.18, 0.14, 1.0)
const BOSS_TRIM := Color(0.95, 0.72, 0.25, 1.0)
const ELITE_TRIM := Color(0.75, 0.78, 0.82, 1.0)
## Class resource bar colours (WoW-style).
const RESOURCE_COLORS := {"focus": Color(0.95, 0.55, 0.15), "rage": Color(0.78, 0.14, 0.12), "energy": Color(0.95, 0.85, 0.22)}
const CHAMFER := 8.0

static var _fonts := {}
static var _body_icons := {}
static var _grunge: ImageTexture


static func font(kind := "label") -> Font:
	if not _fonts.has(kind):
		var path: String = {"label": "Rajdhani-SemiBold.ttf", "bold": "Rajdhani-Bold.ttf", "medium": "Rajdhani-Medium.ttf",
				"head": "ChakraPetch-SemiBold.ttf", "head_bold": "ChakraPetch-Bold.ttf", "mono": "ShareTechMono-Regular.ttf"}[kind]
		var f := load("res://assets/ui/fonts/" + path) as FontFile
		_fonts[kind] = f
	return _fonts[kind]


## A tileable worn-metal texture: low-frequency mottling, fine grain and a few long scratches (generated once).
## A body type's symbol for the creator's buttons (white, antialiased, tinted by the button's icon colours): the male
## sign (a ring with an arrow out to the upper right) for "masculine", the female sign (a ring over a cross) for
## "feminine". Cached per body and size.
static func body_icon(body: String, size := 40) -> ImageTexture:
	var k := "%s_%d" % [body, size]
	if _body_icons.has(k):
		return _body_icons[k]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var s := float(size)
	var w := s * 0.085                                          # stroke half-width
	var male := body == "masculine"
	var c := Vector2(s * 0.42, s * 0.58) if male else Vector2(s * 0.5, s * 0.38)
	var r := s * 0.21
	var segs: Array = []
	if male:
		var tip := Vector2(s * 0.84, s * 0.16)
		var d := (tip - c).normalized()
		segs = [[c + d * r, tip], [tip, tip - Vector2(s * 0.24, 0)], [tip, tip + Vector2(0, s * 0.24)]]
	else:
		var top := c + Vector2(0, r)
		segs = [[top, Vector2(c.x, s * 0.92)], [Vector2(c.x - s * 0.15, s * 0.78), Vector2(c.x + s * 0.15, s * 0.78)]]
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5)
			var dist := absf(p.distance_to(c) - r)
			for sg: Array in segs:
				dist = minf(dist, _seg_dist(p, sg[0], sg[1]))
			var a := clampf(w + 0.5 - dist, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	_body_icons[k] = ImageTexture.create_from_image(img)
	return _body_icons[k]


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func grunge() -> ImageTexture:
	if _grunge:
		return _grunge
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_LA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.02
	var fine := FastNoiseLite.new()
	fine.seed = 11
	fine.frequency = 0.35
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var v := PackedFloat32Array()
	v.resize(n * n)
	for y in n:
		for x in n:
			# tileable: blend the noise with its wrapped copies
			var fx := float(x) / n
			var fy := float(y) / n
			var a := noise.get_noise_2d(x, y) * (1 - fx) * (1 - fy) + noise.get_noise_2d(x - n, y) * fx * (1 - fy) \
					+ noise.get_noise_2d(x, y - n) * (1 - fx) * fy + noise.get_noise_2d(x - n, y - n) * fx * fy
			v[y * n + x] = 0.5 + 0.35 * a + 0.12 * fine.get_noise_2d(x, y)
	for s in 22:                                        # scratches: thin bright lines with a dark edge
		var p := Vector2(rng.randf() * n, rng.randf() * n)
		var ang := rng.randf_range(-0.5, 0.5) + (PI if rng.randf() < 0.5 else 0.0)
		var length := rng.randf_range(12.0, 70.0)
		for t in int(length):
			var q := p + Vector2(cos(ang), sin(ang)) * t
			var xi := posmod(int(q.x), n)
			var yi := posmod(int(q.y), n)
			v[yi * n + xi] = minf(1.0, v[yi * n + xi] + 0.35)
			var yd := posmod(yi + 1, n)
			v[yd * n + xi] = maxf(0.0, v[yd * n + xi] - 0.15)
	for y in n:
		for x in n:
			var g := clampf(v[y * n + x], 0.0, 1.0)
			img.set_pixel(x, y, Color(g, g, g, 1.0))
	_grunge = ImageTexture.create_from_image(img)
	return _grunge


## Theme-style chamfered stylebox (corner_detail 1 = a straight cut instead of a rounded corner).
static func box(bg := GUNMETAL, border := METAL, border_width := 2, chamfer := CHAMFER, margin := 8.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(int(chamfer))
	s.corner_detail = 1
	s.anti_aliasing = true
	s.set_content_margin_all(margin)
	return s


## Swaps a Panel's stylebox for a HudFrame drawn underneath its children.
static func decorate(panel: Control, accent := AMBER, rivets := true) -> HudFrame:
	if panel is Panel:
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var f := HudFrame.new()
	f.name = "HudFrame"
	f.accent = accent
	f.rivets = rivets
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(f)
	panel.move_child(f, 0)
	return f


## A label in the HUD's style. kind: label / bold / head / mono.
static func label(text: String, size: int, color := TEXT, kind := "label", align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


## A flat chamfered bar (health / resource / XP): dark well, coloured fill with a lighter top edge.
static func bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.022, 0.025, 0.95)
	bg.border_color = METAL_DARK
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(3)
	bg.corner_detail = 1
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.border_color = color.lightened(0.35)
	fill.border_width_top = 2
	fill.set_corner_radius_all(3)
	fill.corner_detail = 1
	fill.set_expand_margin_all(-1)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


## A tooltip body for plain text: the first line as a title, the rest dimmer (the HUD's buttons' tooltips).
static func tooltip(text: String) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	var lines := text.split("\n")
	for i in lines.size():
		var l := label(lines[i], 19 if i == 0 else 16, AMBER if i == 0 else TEXT_DIM, "head_bold" if i == 0 else "medium")
		vb.add_child(l)
	return vb


## A window tab (Character / Proficiencies ..., the collections' categories): toggle button, amber when selected.
static func tab_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_override("font", font("head"))
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", TEXT_DIM)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.add_theme_color_override("font_pressed_color", AMBER)
	b.add_theme_color_override("font_hover_pressed_color", AMBER)
	var normal := box(Color(0.04, 0.045, 0.05, 0.9), METAL_DARK, 1, 5.0, 10.0)
	var hover := box(Color(0.07, 0.075, 0.085, 0.95), METAL, 1, 5.0, 10.0)
	var pressed := box(Color(0.09, 0.075, 0.05, 0.95), AMBER_DIM, 1, 5.0, 10.0)
	pressed.border_width_bottom = 3
	pressed.border_color = AMBER
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	return b


## A collapsible section's header ("▾  OFFENSE"): a flat toggle button, open to start with.
static func section_button(text: String) -> Button:
	var b := Button.new()
	b.text = "▾  " + text
	b.toggle_mode = true
	b.button_pressed = true
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", font("head_bold"))
	b.add_theme_font_size_override("font_size", 17)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, CYAN)
	var line := StyleBoxFlat.new()
	line.bg_color = Color(0, 0, 0, 0)
	line.border_color = Color(CYAN_DIM, 0.6)
	line.border_width_bottom = 1
	line.set_content_margin_all(4)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, line)
	return b
