class_name ShuttleFlight
extends CanvasLayer
## Travel between Ashfall Station and Outpost-42 (docs/OUTPOST42.md):
##   fly_up()     the Ashfall shuttle's flight up the Well: a short cutscene in its own world (OrbitView: the title
##                screen's station, Ashfall below, the space sky) -- the shuttle climbing out of the haze, then the station
##                filling the view as it comes in to dock -- with the "Up the Well" music (MUSIC, if it's there) and
##                captions; the city loads behind it (Outpost42City.prepare) and the player steps out at Spawn_Arrival;
##                the first time, the honour ceremony on the Docks stage (O42Ceremony) starts
##   fly_down()   the shuttle home from the Docks pad: the station falling away, down into Ashfall's haze; the player at
##                the landing pad (IntroCinematic.ARRIVAL), the city freed
##   beacon_*()   the Recall Beacon's jumps (RecallBeacon): a loading screen instead of the flight
## Esc / Space / Enter skip the flight (it still waits for the city). Tests: skip_cutscene (no film at all).

const MUSIC := "res://assets/audio/music/up_the_well.mp3"
const DURATION := 14.0
const SHUTTLE_SCALE := 1.4

static var skip_cutscene := false
static var _busy := false

var up := true
var _view: SubViewport
var _orbit: OrbitView
var _ship: Node3D
var _cam: Camera3D
var _caption: Label
var _sub: Label
var _fade: ColorRect
var _music: AudioStreamPlayer
var _t := 0.0
var _skipped := false
var _p := []                  # the shuttle's curve: 4 control points (orbit-view space)


static func busy() -> bool:
	return _busy


## Up the Well: the flight, the city, the arrival (and the first time, the ceremony).
static func fly_up(tree: SceneTree, player: Node3D) -> void:
	if _busy:
		return
	_busy = true
	var city := Outpost42City.instance(tree)
	var flight: ShuttleFlight = null
	if not skip_cutscene:
		flight = ShuttleFlight.new()
		flight.up = true
		tree.current_scene.add_child(flight)
	city.prepare((city.markers["Spawn_Arrival"].xform as Transform3D).origin)
	if flight:
		await flight.play(city)
	while not city.is_prepared:
		await tree.process_frame
	city.enter(player, "Spawn_Arrival")
	QuestLog.instance().set_flag("flown_up_the_well")
	if flight:
		await flight.fade_away()
	_busy = false
	if city.ceremony and city.ceremony.has_method("on_arrival"):
		city.ceremony.on_arrival()


## Down the Well, from the Docks: the flight, then the landing pad at Ashfall; the city goes.
static func fly_down(tree: SceneTree, player: Node3D) -> void:
	if _busy:
		return
	var city := Outpost42City.current(tree)
	if city == null:
		return
	_busy = true
	var flight: ShuttleFlight = null
	if not skip_cutscene:
		flight = ShuttleFlight.new()
		flight.up = false
		tree.current_scene.add_child(flight)
		await flight.play(null)
	city.leave(player, landing_pad())
	if flight:
		await flight.fade_away()
	QuestLog.instance().notify.emit("The shuttle settles on Ashfall's pad in a cloud of ash. Home.", "story")
	_busy = false


## Where the shuttle sets you down at Ashfall: the pad, facing the Command Post (as the intro).
static func landing_pad() -> Transform3D:
	var at := IntroCinematic.ARRIVAL
	var to := Vector3(-2.0, at.y, -6.0)
	var f := (to - at).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), at)


## The Concourse spot the beacon brings you to: in front of the Concierge.
static func concierge_point(city: Outpost42City) -> Transform3D:
	var n := "NPC_Concierge"
	if not city.has_marker(n):
		return city.marker_xform("Spawn_Arrival")
	var xf := city.marker_xform(n)
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized()
	return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), xf.origin + f * 2.4)


static func beacon_to_city(tree: SceneTree, player: Node3D) -> void:
	if _busy:
		return
	_busy = true
	var screen := LoadingScreen.show_for(tree, Outpost42City.DISPLAY_NAME, "Capital  --  Sanctuary", "The Recall Beacon pulls you up the Well in a heartbeat. Kessler engineering.",
		"res://assets/renders/outpost42/ingame/concourse.png")
	var shown := Time.get_ticks_msec()
	var city := Outpost42City.instance(tree)
	var at := city.to_local(concierge_point(city).origin)
	await city.prepare(at, func(f: float) -> void: screen.set_progress(f * 0.95))
	while Time.get_ticks_msec() - shown < Outpost42City.MIN_LOADING * 1000.0:
		await tree.process_frame
	city.enter(player, "Spawn_Arrival")
	Outpost42City._put(player, concierge_point(city))
	screen.finish()
	_busy = false


static func beacon_to_ashfall(tree: SceneTree, player: Node3D, to: Transform3D) -> void:
	var city := Outpost42City.current(tree)
	if city == null or _busy:
		return
	_busy = true
	var screen := LoadingScreen.show_for(tree, "Ashfall Station", "The Ashen Reaches", "Home, such as it is.", "")
	await tree.create_timer(Outpost42City.MIN_LOADING).timeout
	city.leave(player, to)
	screen.finish()
	_busy = false


# ------------------------------------------------------------------ the film

func _ready() -> void:
	name = "ShuttleFlight"
	layer = 70
	add_to_group(&"shuttle_flight")
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(box)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.size = get_viewport().get_visible_rect().size
	box.add_child(_view)
	_orbit = OrbitView.new()
	_view.add_child(_orbit)
	_orbit.station.traffic = false
	_cam = OrbitView.make_camera()
	_view.add_child(_cam)
	_cam.current = true
	_ship = Outpost42.make_ship("shuttle")
	_ship.scale = Vector3.ONE * SHUTTLE_SCALE
	_view.add_child(_ship)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.7, 0.4)
	glow.light_energy = 3.0
	glow.omni_range = 30.0
	glow.position = Vector3(0, 0, 8)
	_ship.add_child(glow)
	_caption = UIKit.label("", 44, UIKit.BOSS_TRIM, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.offset_top = -190
	_caption.offset_bottom = -130
	_caption.offset_left = -600
	_caption.offset_right = 600
	_caption.add_theme_constant_override("outline_size", 10)
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_caption.modulate.a = 0.0
	add_child(_caption)
	_sub = UIKit.label("", 20, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_sub.offset_top = -126
	_sub.offset_bottom = -96
	_sub.offset_left = -600
	_sub.offset_right = 600
	_sub.modulate.a = 0.0
	add_child(_sub)
	var hint := UIKit.label("[Esc] Skip", 15, UIKit.TEXT_DIM, "label", HORIZONTAL_ALIGNMENT_RIGHT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -220
	hint.offset_top = -44
	hint.offset_right = -24
	hint.offset_bottom = -20
	add_child(hint)
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_fade)
	if ResourceLoader.exists(MUSIC):
		_music = AudioStreamPlayer.new()
		_music.stream = load(MUSIC)
		_music.bus = GameSettings.MUSIC_BUS
		_music.volume_db = -6.0
		add_child(_music)
	# the curve: up from Ashfall's haze to the dock's mouth, or out of it and down
	var dock: Node3D = _orbit.station.docks[0] if not _orbit.station.docks.is_empty() else _orbit.station
	var out := (dock.global_basis.x * Vector3(1, 0, 1)).normalized()
	if out.length() < 0.1:
		out = Vector3.RIGHT
	var mouth := dock.global_position + out * 12.0
	var low := mouth + out * 900.0 + Vector3(0, -2600.0, 0) + out.cross(Vector3.UP) * 600.0
	if up:
		_p = [low, low + Vector3(0, 1700, 0), mouth + out * 500.0 + Vector3(0, 80, 0), mouth]
	else:
		_p = [mouth, mouth + out * 500.0 + Vector3(0, 60, 0), low + Vector3(0, 1700, 0), low]


func _bezier(t: float) -> Vector3:
	var u := 1.0 - t
	return u * u * u * _p[0] + 3.0 * u * u * t * _p[1] + 3.0 * u * t * t * _p[2] + t * t * t * _p[3]


## Plays the flight (and, going up, holds on the station until `city` is ready).
func play(city: Outpost42City) -> void:
	if _music:
		_music.play()
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 1.0)
	_say("THE ASHFALL SHUTTLE" if up else "DOWN THE WELL", "Up the Well, to Outpost-42" if up else "Home to Ashfall Station", 1.2)
	while _t < DURATION and not _skipped:
		await get_tree().process_frame
		_t += get_process_delta_time()
		_frame(clampf(_t / DURATION, 0.0, 1.0))
		if up and _t > DURATION * 0.55 and _caption.text != "OUTPOST-42":
			_say("OUTPOST-42", "The capital in orbit. Kessler Deepworks welcomes you.", 0.0)
	if up and city:
		while not city.is_prepared:
			_sub.text = "Docking..."
			await get_tree().process_frame
	var out := create_tween()
	out.tween_property(_fade, "color:a", 1.0, 0.6)
	await out.finished


func _say(a: String, b: String, delay: float) -> void:
	_caption.text = a
	_sub.text = b
	var tw := create_tween()
	_caption.modulate.a = 0.0
	_sub.modulate.a = 0.0
	tw.tween_interval(delay)
	tw.tween_property(_caption, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(_sub, "modulate:a", 1.0, 0.8)


func _frame(k: float) -> void:
	var e := k * k * (3.0 - 2.0 * k)
	var p := _bezier(e)
	var ahead := _bezier(minf(e + 0.01, 1.0))
	_ship.global_position = p
	if ahead.distance_to(p) > 0.05:
		_ship.look_at(ahead, Vector3.UP)
	var dir := (ahead - p).normalized() if ahead.distance_to(p) > 0.05 else -_ship.global_basis.z
	var side := dir.cross(Vector3.UP).normalized()
	if (up and k < 0.55) or (not up and k > 0.45):
		# the chase: behind and beside the shuttle, Ashfall's curve below
		var at := p - dir * 70.0 + side * 30.0 + Vector3.UP * 14.0
		_cam.global_position = at
		_cam.look_at(p + dir * 40.0, Vector3.UP)
		_cam.fov = 58.0
	else:
		# the wide: from beside the dock, the station big in frame and the shuttle crossing it
		var dock_pos: Vector3 = _p[3] if up else _p[0]
		var cam := dock_pos + side * 380.0 + Vector3.UP * 120.0 - dir * 260.0
		_cam.global_position = cam
		_cam.look_at(p.lerp(dock_pos, 0.35), Vector3.UP)
		_cam.fov = 50.0


func fade_away() -> void:
	if _music:
		var mt := create_tween()
		mt.tween_property(_music, "volume_db", -40.0, 1.2)
	_view.get_parent().visible = false
	_caption.visible = false
	_sub.visible = false
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.8)
	await tw.finished
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		_skipped = true
		get_viewport().set_input_as_handled()
