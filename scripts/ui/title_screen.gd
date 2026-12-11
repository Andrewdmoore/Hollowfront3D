class_name TitleScreen
extends Node3D
## The game's first screen (res://scenes/title/title_screen.tscn): Outpost-42 (Outpost42) in orbit over Ashfall
## (OrbitView: the ashen, dusty planet's curve below with its orange-brown haze on the horizon, the ringed gas giant of
## the Reaches' sky far off, stars and a faint nebula, the sun's glare).
## The camera drifts slowly round the station; its rings turn, its lights blink, ships come and go at its docks, and a
## courier and the Ashfall shuttle fly past on loops. Glow, no shadows but the sun's, one light.
## The menu (UIKit's frontier look, cleaner): the HOLLOWFRONT logo, Play (-> character select), Settings (the game's
## SettingsPanel: its Replay Intro too), Quit; the version in the corner. Mouse, keyboard (up / down, Enter,
## Esc) and controller (the ui_* actions) all work; a soft blip on hover / focus, a chime on choosing. It fades in on
## launch and out to character select. Music: assets/audio/music/title_theme.mp3 if it's there (looped, faded in and
## out, on the Music bus: Settings' volume), else silence.

const CHARACTER_SELECT := "res://scenes/ui/character_select.tscn"
const MUSIC := "res://assets/audio/music/title_theme.mp3"
## The camera's drift: an orbit round the station (radius, height, angular speed rad/s) with slow swells in both.
const ORBIT_RADIUS := 820.0
const ORBIT_HEIGHT := 70.0
const ORBIT_SPEED := 0.018
## The station sits right of the menu: the camera aims this far (m) to the station's left.
const AIM_OFFSET := 230.0
const FADE_IN := 1.8
const FADE_OUT := 0.9
## Tests: play this instead of MUSIC (the music's path through the bus and the fade without a track in the repo).
static var music_override: AudioStream

var orbit: OrbitView
var station: Outpost42
var camera: Camera3D
var sun: DirectionalLight3D
var planet: MeshInstance3D
var atmosphere: MeshInstance3D
var flybys: Array[Dictionary] = []
var buttons := {}
var menu: Control
var logo: Label
var version_label: Label
var overlay: ColorRect
var settings: SettingsPanel
var music: AudioStreamPlayer
## Where the menu is going (tests): "", "play", "quit".
var leaving := ""
## Seconds of the camera's drift (tests set it to look round).
var drift := 0.0
## The camera drifts on its own (the render tool turns it off to frame its own shots).
var auto_camera := true
var _hover_sfx: AudioStreamPlayer
var _choose_sfx: AudioStreamPlayer
var _quiet := true                     # no blip for the first focus (the menu grabbing it on launch)
var _opened := "play"                   # the last panel's button: the focus goes back there when it closes


func _ready() -> void:
	_build_world()
	_build_ui()
	_start_music()
	_fade_in()


# ------------------------------------------------------------------ the scene

func _build_world() -> void:
	orbit = OrbitView.new()
	orbit.name = "Orbit"
	add_child(orbit)
	station = orbit.station
	sun = orbit.sun
	planet = orbit.planet
	atmosphere = orbit.atmosphere
	camera = OrbitView.make_camera()
	add_child(camera)
	camera.current = true
	# passes laid out from the camera (x right, y up, z ahead, m) when each starts, so they cross the view; the
	# shuttle climbs from Ashfall to the station
	_add_flyby("courier", Vector3(-300, 30, 140), Vector3(460, 110, 1000), 26.0, 3.0)
	_add_flyby("shuttle", Vector3(-160, -170, 190), Vector3.INF, 44.0, 12.0)
	_add_flyby("courier", Vector3(700, 160, 1150), Vector3(-760, 90, 520), 34.0, 30.0)
	_place_camera()


## A ship flying a straight pass in `dur` s from `a` to `b` -- both from the camera as the pass starts (b INF: to the
## station) -- then out of sight a while and round again.
func _add_flyby(kind: String, a: Vector3, b: Vector3, dur: float, delay: float) -> void:
	var ship := Outpost42.make_ship(kind)
	ship.name = "Flyby_%d_%s" % [flybys.size(), kind]
	ship.visible = false
	add_child(ship)
	flybys.append({"ship": ship, "a_cam": a, "b_cam": b, "a": Vector3.ZERO, "b": Vector3.ZERO, "dur": dur, "t": -delay,
		"rest": 14.0 + flybys.size() * 6.0, "started": false})


func _from_camera(v: Vector3) -> Vector3:
	var bs := camera.global_basis
	return camera.global_position + bs.x * v.x + bs.y * v.y - bs.z * v.z


func _process(delta: float) -> void:
	drift += delta
	if auto_camera:
		_place_camera()
	if leaving == "" and not panel_open() and get_viewport().gui_get_focus_owner() == null:
		(buttons[_opened] as Button).grab_focus()          # (a panel closed by its own X / Esc: the menu keeps the keys)
	for f in flybys:
		f.t += delta
		var ship: Node3D = f.ship
		if f.t < 0.0:
			ship.visible = false
			continue
		if not f.started:
			f.started = true
			f.a = _from_camera(f.a_cam)
			f.b = station.global_position + Vector3(0, -60, 0) if f.b_cam == Vector3.INF else _from_camera(f.b_cam)
		var k: float = f.t / f.dur
		if k > 1.0:
			ship.visible = false
			if f.t > f.dur + f.rest:
				f.t = 0.0
				f.started = false
			continue
		ship.visible = true
		var p: Vector3 = (f.a as Vector3).lerp(f.b, k)
		ship.look_at_from_position(p, f.b, Vector3.UP)


func _place_camera() -> void:
	var a := 2.2 + drift * ORBIT_SPEED
	var r := ORBIT_RADIUS + 110.0 * sin(drift * 0.031)
	var h := ORBIT_HEIGHT + 90.0 * sin(drift * 0.023 + 1.0)
	var pos := Vector3(cos(a) * r, h, sin(a) * r)
	var look := Vector3(0.0, 40.0, 0.0)
	var right := (look - pos).cross(Vector3.UP).normalized()
	camera.look_at_from_position(pos, look - right * AIM_OFFSET, Vector3.UP)


# ------------------------------------------------------------------ the menu

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 5
	add_child(ui)
	var root := Control.new()
	root.name = "Root"
	root.theme = load("res://assets/ui/ui_theme.tres")
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	var shade := TextureRect.new()                                 # a soft dark wash behind the menu, for reading
	shade.name = "Shade"
	var g := Gradient.new()
	g.set_color(0, Color(0.01, 0.015, 0.03, 0.82))
	g.set_color(1, Color(0.01, 0.015, 0.03, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 1100.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	menu = Control.new()
	menu.name = "Menu"
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu)
	_build_logo(menu)
	var list := VBoxContainer.new()
	list.name = "Buttons"
	list.position = Vector2(132, 548)
	list.size = Vector2(420, 260)
	list.add_theme_constant_override("separation", 6)
	menu.add_child(list)
	for spec in [["play", "PLAY"], ["settings", "SETTINGS"], ["quit", "QUIT"]]:
		var b := _menu_button(spec[1])
		b.name = String(spec[0]).capitalize()
		list.add_child(b)
		buttons[spec[0]] = b
		b.pressed.connect(choose.bind(spec[0]))
	version_label = UIKit.label("v%s%s" % [ProjectSettings.get_setting("application/config/version", "0"),
		"  TESTER BUILD" if Chat.tester_build() else ""], 18, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	version_label.name = "Version"
	version_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version_label.position = Vector2(1920 - 260, 1080 - 50)
	version_label.size = Vector2(220, 28)
	menu.add_child(version_label)
	var hint := UIKit.label("↑ ↓  choose     ENTER  select     ESC  back", 16, UIKit.TEXT_DIM, "mono")
	hint.name = "Hint"
	hint.position = Vector2(136, 1080 - 50)
	menu.add_child(hint)
	settings = SettingsPanel.new()
	add_child(settings)
	overlay = ColorRect.new()
	overlay.name = "Fade"
	overlay.color = Color(0, 0, 0, 1)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := CanvasLayer.new()
	top.layer = 20
	add_child(top)
	top.add_child(overlay)
	_hover_sfx = _sfx(_tone([1500.0, 1900.0], 0.055, 0.22), -16.0)
	_choose_sfx = _sfx(_tone([900.0, 1350.0, 1800.0], 0.16, 0.3), -12.0)


func _build_logo(parent: Control) -> void:
	var shadow := UIKit.label("HOLLOWFRONT", 128, Color(0.0, 0.0, 0.0, 0.55), "head_bold")
	shadow.name = "LogoShadow"
	shadow.position = Vector2(126, 196)
	parent.add_child(shadow)
	logo = UIKit.label("HOLLOWFRONT", 128, Color.WHITE, "head_bold")
	logo.name = "Logo"
	logo.position = Vector2(120, 188)
	logo.add_theme_constant_override("outline_size", 0)
	parent.add_child(logo)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/logo_gradient.gdshader")
	logo.material = mat
	logo.resized.connect(func() -> void:
		mat.set_shader_parameter(&"height", logo.size.y)
		mat.set_shader_parameter(&"width", logo.size.x))
	# the teal emblem bar under it (the 2D art's): two rails, a chevron mark in the middle
	var bar := _EmblemBar.new()
	bar.name = "Emblem"
	bar.position = Vector2(126, 360)
	bar.size = Vector2(880, 40)
	parent.add_child(bar)
	var sub := UIKit.label("O R B I T   O V E R   A S H F A L L", 22, UIKit.CYAN, "head")
	sub.name = "Subtitle"
	sub.position = Vector2(132, 410)
	parent.add_child(sub)


func _menu_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 62)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", UIKit.font("head"))
	b.add_theme_font_size_override("font_size", 34)
	b.add_theme_color_override("font_color", UIKit.TEXT)
	b.add_theme_color_override("font_hover_color", UIKit.AMBER)
	b.add_theme_color_override("font_focus_color", UIKit.AMBER)
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.85, 0.5))
	b.add_theme_color_override("font_hover_pressed_color", Color(1.0, 0.85, 0.5))
	var empty := StyleBoxFlat.new()
	empty.bg_color = Color(0, 0, 0, 0)
	empty.content_margin_left = 22.0
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(UIKit.CYAN.r, UIKit.CYAN.g, UIKit.CYAN.b, 0.10)
	lit.border_width_left = 4
	lit.border_color = UIKit.AMBER
	lit.content_margin_left = 30.0
	lit.shadow_color = Color(1.0, 0.6, 0.2, 0.18)                  # the glow
	lit.shadow_size = 10
	for s in ["normal", "disabled"]:
		b.add_theme_stylebox_override(s, empty)
	for s in ["hover", "focus", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(s, lit)
	b.mouse_entered.connect(func() -> void:
		if b.is_visible_in_tree() and not b.disabled:
			b.grab_focus())
	b.focus_entered.connect(func() -> void:
		if not _quiet:
			_hover_sfx.play())
	return b


# ------------------------------------------------------------------ choosing

## The menu's choices: play, settings, quit.
func choose(what: String) -> void:
	if leaving != "":
		return
	_choose_sfx.play()
	match what:
		"play":
			_leave("play")
		"quit":
			_leave("quit")
		"settings":
			_opened = what
			settings.panel.position = Vector2(640, 520)
			settings.panel.visible = true
			settings.focus_first()


## Closes Settings, back to the menu's buttons.
func close_panels() -> void:
	var was := settings.panel.visible
	settings.panel.visible = false
	if was:
		(buttons["settings"] as Button).grab_focus()


func panel_open() -> bool:
	return settings.panel.visible


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and panel_open():
		close_panels()
		get_viewport().set_input_as_handled()


func _leave(what: String) -> void:
	leaving = what
	for b in buttons.values():
		(b as Button).disabled = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(overlay, "color:a", 1.0, FADE_OUT)
	if music:
		tw.tween_property(music, "volume_db", -40.0, FADE_OUT)
	tw.chain().tween_callback(func() -> void:
		if what == "quit":
			get_tree().quit()
		else:
			get_tree().change_scene_to_file(CHARACTER_SELECT))


func _fade_in() -> void:
	overlay.color.a = 1.0
	menu.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(overlay, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(menu, "modulate:a", 1.0, 1.2).set_delay(FADE_IN * 0.5)
	(buttons["play"] as Button).grab_focus()
	_quiet = false


# ------------------------------------------------------------------ sound

func _start_music() -> void:
	var stream := music_override
	if stream == null and ResourceLoader.exists(MUSIC):
		stream = load(MUSIC) as AudioStream
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	GameSettings.apply_music_volume()
	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.stream = stream
	music.bus = GameSettings.MUSIC_BUS
	music.volume_db = -40.0
	add_child(music)
	music.play()
	create_tween().tween_property(music, "volume_db", 0.0, 3.0).set_trans(Tween.TRANS_SINE)


func _sfx(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


## A short soft blip: the notes in turn (Hz), `length` s, fading out.
static func _tone(notes: Array, length: float, level: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * length)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var f: float = notes[mini(int(t * notes.size()), notes.size() - 1)]
		phase += TAU * f / rate
		var env := minf(t * 40.0, 1.0) * pow(1.0 - t, 2.0)
		data.encode_s16(i * 2, int(clampf(sin(phase) * env * level, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


## The teal bar under the logo: two rails with a chevron emblem between them.
class _EmblemBar:
	extends Control

	func _draw() -> void:
		var c := Color(0.36, 0.82, 0.95, 0.95)
		var dim := Color(0.36, 0.82, 0.95, 0.35)
		var mid := size.x * 0.5
		var y := size.y * 0.5
		draw_line(Vector2(0, y - 3), Vector2(mid - 46, y - 3), c, 3.0)
		draw_line(Vector2(mid + 46, y - 3), Vector2(size.x, y - 3), c, 3.0)
		draw_line(Vector2(20, y + 4), Vector2(mid - 52, y + 4), dim, 2.0)
		draw_line(Vector2(mid + 52, y + 4), Vector2(size.x - 20, y + 4), dim, 2.0)
		var emblem := PackedVector2Array([Vector2(mid - 36, y - 12), Vector2(mid + 36, y - 12), Vector2(mid + 22, y + 14), Vector2(mid - 22, y + 14)])
		draw_colored_polygon(emblem, Color(0.05, 0.12, 0.16, 0.95))
		emblem.append(emblem[0])
		draw_polyline(emblem, c, 2.0)
		draw_polyline(PackedVector2Array([Vector2(mid - 14, y - 5), Vector2(mid, y + 7), Vector2(mid + 14, y - 5)]), Color(1.0, 0.68, 0.22), 3.0)
