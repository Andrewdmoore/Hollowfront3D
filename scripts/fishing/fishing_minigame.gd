class_name FishingMinigame
extends CanvasLayer
## The catch minigame (the 2D project's fishing_minigame.gd, Stardew-style) as a HUD overlay in the frontier look: a
## tall gauge of green pool water with the catch zone (hold Space or the left mouse button to lift it, let go and it
## sinks), the catch darting up and down as a fish icon in its own colour, and the progress meter beside it -- keep
## the fish in the zone and it fills, lose it and it drains; full = caught, empty = it got away. Difficulty is the
## catch's rarity preset (data/fishing.json minigame.presets: how fast the fish darts and how often it turns); the zone
## grows with the Angling level and the rod (Angling.zone_size()). The FishingSpot starts it and listens for caught /
## escaped. While it runs it takes the mouse buttons and Esc (Esc gives up: the fish escapes).
## Tests drive it: `press` (-1 = the real input; 0 / 1 = forced), step(delta) by hand with `manual` set, and `rng`.

signal caught
signal escaped

const BAR := Vector2(64, 380)
const METER_W := 16.0
const POOL_TOP := Color(0.1, 0.32, 0.12)
const POOL_DEEP := Color(0.02, 0.07, 0.035)
const ZONE := Color(0.45, 1.0, 0.4, 0.32)
const ZONE_EDGE := Color(0.6, 1.0, 0.55, 0.9)

var active := false
## -1 reads Space / the left mouse button; 0 or 1 forces it (tests).
var press := -1
## Tests step it themselves (step(delta)) instead of _process.
var manual := false
var rng := RandomNumberGenerator.new()

var fish_pos := 0.5
var zone_pos := 0.4
var zone_size := 0.2
var progress := 0.3
var difficulty := "easy"
var _fish_target := 0.5
var _fish_speed := 1.0
var _fish_timer := 1.0
var _t_min := 1.0
var _t_max := 2.0
var _zone_vel := 0.0
var _tune: Dictionary = {}
var _color := Color(0.55, 1.0, 0.6)
var _time := 0.0

var _panel: Panel
var _gauge: Control
var _title: Label
var _sub: Label
var _hint: Label
var _result: Label
var _result_left := 0.0


func _ready() -> void:
	layer = 7
	_panel = Panel.new()
	_panel.name = "FishingPanel"
	_panel.theme = load("res://assets/ui/ui_theme.tres")
	_panel.add_theme_stylebox_override("panel", UIKit.box(UIKit.GUNMETAL, UIKit.METAL, 2, UIKit.CHAMFER, 10.0))
	_panel.size = Vector2(300, BAR.y + 170)
	_panel.position = Vector2(1920 * 0.5 + 170, (1080 - _panel.size.y) * 0.5 + 10)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	UIKit.decorate(_panel, Color(0.5, 1.0, 0.45))
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 16
	vb.offset_right = -16
	vb.offset_top = 12
	vb.offset_bottom = -12
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(vb)
	_title = UIKit.label("REEL IT IN", 22, Color(0.6, 1.0, 0.5), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_title)
	_sub = UIKit.label("", 16, UIKit.AMBER, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_sub)
	var c := CenterContainer.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(c)
	_gauge = Control.new()
	_gauge.name = "Gauge"
	_gauge.custom_minimum_size = Vector2(BAR.x + 14 + METER_W, BAR.y)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	c.add_child(_gauge)
	_hint = UIKit.label("Hold SPACE or the left mouse button to lift the zone", 14, UIKit.TEXT_DIM, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_hint)
	_result = UIKit.label("", 30, Color(0.6, 1.0, 0.5), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_result.position = Vector2(1920 * 0.5 - 400, 200)
	_result.size = Vector2(800, 60)
	_result.add_theme_constant_override("outline_size", 8)
	_result.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_result.visible = false
	add_child(_result)
	_panel.visible = false


## Starts a fight with `entry` (a data/fishing.json catch) at `zone` (Angling.zone_size()).
func start(entry: Dictionary, zone: float) -> void:
	_tune = Angling.data().get("minigame", {})
	difficulty = String(entry.get("difficulty", "easy"))
	var preset: Dictionary = _tune.get("presets", {}).get(difficulty, {"speed": 1.0, "t_min": 1.5, "t_max": 3.0})
	_fish_speed = float(preset.speed)
	_t_min = float(preset.t_min)
	_t_max = float(preset.t_max)
	zone_size = zone
	var col: Array = entry.get("color", [0.55, 1.0, 0.6])
	_color = Color(col[0], col[1], col[2])
	fish_pos = 0.5
	_fish_target = rng.randf_range(0.1, 0.9)
	_fish_timer = rng.randf_range(_t_min, _t_max)
	zone_pos = 0.4
	_zone_vel = 0.0
	progress = float(_tune.get("start", 0.3))
	_time = 0.0
	var wraith := String(entry.get("id", "")) == Angling.WRAITH
	_title.text = "THE TANK WRAITH" if wraith else "REEL IT IN"
	_title.add_theme_color_override("font_color", Item.RARITY_COLORS[Item.Rarity.RELIC] if wraith else Color(0.6, 1.0, 0.5))
	_sub.text = {"easy": "A tug on the line", "medium": "Something's fighting", "hard": "Something BIG",
		"legendary": "SHE'S FIGHTING"}.get(difficulty, "A tug on the line")
	_sub.add_theme_color_override("font_color", {"easy": UIKit.TEXT, "medium": UIKit.CYAN, "hard": UIKit.AMBER,
		"legendary": Item.RARITY_COLORS[Item.Rarity.RELIC]}.get(difficulty, UIKit.TEXT))
	active = true
	_panel.visible = true
	_gauge.queue_redraw()


func stop() -> void:
	active = false
	_panel.visible = false


## A line over the gauge's spot for a moment ("CAUGHT! Filter-Eel", "IT GOT AWAY").
func show_result(text: String, color: Color, seconds := 2.5) -> void:
	_result.text = text
	_result.add_theme_color_override("font_color", color)
	_result.visible = true
	_result_left = seconds


func result_text() -> String:
	return _result.text if _result.visible else ""


func is_pressing() -> bool:
	if press >= 0:
		return press == 1
	return Input.is_physical_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


## Is the fish inside the catch zone now?
func fish_in_zone() -> bool:
	return fish_pos >= zone_pos and fish_pos <= zone_pos + zone_size


func _process(delta: float) -> void:
	if _result_left > 0.0:
		_result_left -= delta
		_result.modulate.a = clampf(_result_left / 0.6, 0.0, 1.0)
		if _result_left <= 0.0:
			_result.visible = false
	if active and not manual:
		step(delta)


## One tick of the fight (2D _process): the fish darts towards a new depth every so often, the zone rises while held
## and sinks otherwise, progress fills in the zone and drains out of it.
func step(delta: float) -> void:
	if not active:
		return
	_time += delta
	_fish_timer -= delta
	if _fish_timer <= 0.0:
		_fish_target = rng.randf_range(0.05, 0.95)
		_fish_timer = rng.randf_range(_t_min, _t_max)
	fish_pos = move_toward(fish_pos, _fish_target, _fish_speed * delta)
	if is_pressing():
		_zone_vel += float(_tune.get("lift", 3.5)) * delta
	else:
		_zone_vel -= float(_tune.get("gravity", 1.8)) * delta
	var vmax := float(_tune.get("max_velocity", 2.5))
	_zone_vel = clampf(_zone_vel, -vmax, vmax) * float(_tune.get("damping", 0.92))
	zone_pos = clampf(zone_pos + _zone_vel * delta, 0.0, 1.0 - zone_size)
	if zone_pos <= 0.0 or zone_pos >= 1.0 - zone_size:
		_zone_vel = 0.0
	if fish_in_zone():
		progress += float(_tune.get("fill", 0.4)) * delta
	else:
		progress -= float(_tune.get("drain", 0.25)) * delta
	progress = clampf(progress, 0.0, 1.0)
	_gauge.queue_redraw()
	if progress >= 1.0:
		stop()
		caught.emit()
	elif progress <= 0.0:
		stop()
		escaped.emit()


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		get_viewport().set_input_as_handled()        # (the reel, not the camera)
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		progress = 0.0
		stop()
		escaped.emit()


# ------------------------------------------------------------------ drawing
func _draw_gauge() -> void:
	var g := _gauge
	var bar := Rect2(Vector2.ZERO, BAR)
	# the well: rim, then pool water darkening with depth, scanlines, a few rising bubbles
	g.draw_rect(bar.grow(3.0), UIKit.METAL_DARK)
	var steps := 24
	for i in steps:
		var t := float(i) / steps
		g.draw_rect(Rect2(0, BAR.y * t, BAR.x, BAR.y / steps + 1.0), POOL_TOP.lerp(POOL_DEEP, t))
	var y := 0.0
	while y < BAR.y:
		g.draw_line(Vector2(0, y), Vector2(BAR.x, y), Color(0.5, 1.0, 0.5, 0.04), 1.0)
		y += 4.0
	for k in 5:
		var by := fposmod(BAR.y - (_time * (22.0 + k * 9.0) + k * 77.0), BAR.y)
		g.draw_circle(Vector2(8.0 + k * 11.0, by), 1.5 + (k % 2), Color(0.6, 1.0, 0.55, 0.25))
	# the catch zone
	var zy := BAR.y - (zone_pos + zone_size) * BAR.y
	var zr := Rect2(3, zy, BAR.x - 6, zone_size * BAR.y)
	var lit := fish_in_zone() and active
	g.draw_rect(zr, Color(ZONE, ZONE.a * (1.6 if lit else 1.0)))
	g.draw_rect(zr, ZONE_EDGE if lit else Color(ZONE_EDGE, 0.5), false, 2.0)
	for k in 3:
		g.draw_line(Vector2(zr.position.x + 6, zr.position.y + 4 + k * 3), Vector2(zr.end.x - 6, zr.position.y + 4 + k * 3), Color(1, 1, 1, 0.12), 1.0)
	# the fish: a little silhouette in its colour, wiggling, glowing when it's in the zone
	var fy := BAR.y - fish_pos * BAR.y
	var c := Vector2(BAR.x * 0.5, fy)
	var wig := sin(_time * 14.0) * 0.18
	var body := PackedVector2Array()
	for a in range(0, 360, 30):
		var r := deg_to_rad(a)
		body.append(c + Vector2(cos(r) * 13.0, sin(r) * 6.5).rotated(wig))
	var tail := PackedVector2Array([c + Vector2(10, 0).rotated(wig), c + Vector2(21, -7).rotated(wig * 2.0), c + Vector2(21, 7).rotated(wig * 2.0)])
	if lit:
		g.draw_circle(c, 15.0, Color(_color, 0.25))
	g.draw_colored_polygon(tail, _color.darkened(0.2))
	g.draw_colored_polygon(body, _color)
	g.draw_polyline(body + PackedVector2Array([body[0]]), Color(0, 0, 0, 0.7), 1.5)
	g.draw_circle(c + Vector2(-7, -1.5).rotated(wig), 1.8, Color(0.02, 0.02, 0.02))
	# the progress meter: red to green, filling from the bottom
	var m := Rect2(BAR.x + 14, 0, METER_W, BAR.y)
	g.draw_rect(m.grow(3.0), UIKit.METAL_DARK)
	g.draw_rect(m, Color(0.03, 0.035, 0.04))
	var fill := Color(0.9, 0.3, 0.2).lerp(Color(0.35, 0.95, 0.35), progress)
	g.draw_rect(Rect2(m.position.x, BAR.y * (1.0 - progress), METER_W, BAR.y * progress), fill)
	for k in range(1, 10):
		g.draw_line(Vector2(m.position.x, BAR.y * k / 10.0), Vector2(m.end.x, BAR.y * k / 10.0), Color(0, 0, 0, 0.45), 1.0)
