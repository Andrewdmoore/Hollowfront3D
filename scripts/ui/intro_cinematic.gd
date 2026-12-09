class_name IntroCinematic
extends Node
## The intro (res://scenes/intro/intro.tscn): an in-engine cinematic of ~100 s that plays once, when a new character
## first steps into the game (CharacterSelect.play: the record's intro_seen), and again from Settings > Replay Intro.
## Ten shots (data/intro.json: speaker and line each), filmed on our own sets:
##   1 black, a crackle of radio, a lone guitar note    6 close on a drone's optic, its gun swivelling to the dark
##   2 a starfield pan, Outpost-42 glittering             7 the station dark under Mira's broadcast
##   3 down past the station towards Ashfall             8 the shuttle's cabin: volunteers, the player among them
##   4 the ruined foundries in haze, the town's lights    9 the window: Ashfall rising out of the dust
##   5 drones on a ridge, red optics in the dark         10 the shuttle lands in a cloud of ash, the ramp drops
## Shots 1-3 are OrbitView (the title's space); from 4 on the set is the game itself (the outpost scene, loaded in the
## background from the first frame, at dusk: DUSK_HOUR, the amber glow on the horizon), so the last shot fades straight
## into play -- the clock left at that dusk -- the player standing at the
## foot of the shuttle's ramp on the landing pad, facing the Command Post, Mira's "!" waiting there. Skipping (hold
## Esc / Space / the controller's back button) or finishing always ends the same way (arrive()).
## Letterbox bars, fades between shots, subtitles (speaker, line) at the bottom, the skip prompt. A line's voice is
## its voice-over file (VoiceOver.path_for: the speaker's voice, tools/voice) if it's there; otherwise the subtitles run at reading speed. Sound (Synth, all of it
## under the music): quiet atmosphere -- space's low hum, the wind on the ground, the shuttle's hum in the cabin, a gust
## as the ramp drops -- and radio static only as accents: a soft crackle fading in over the first shot, a surge as
## Kassius cuts out (shot 6), a light crackle under Mira's broadcast (shot 7). A guitar note now and then and a soft
## drone building; assets/audio/music/title_theme.mp3 underneath if it's there (the Music bus: Settings' volume).

signal finished

const SCENE := "res://scenes/intro/intro.tscn"
const GAME_SCENE := "res://scenes/test/outpost_test.tscn"
const TITLE_SCENE := "res://scenes/title/title_screen.tscn"
const DATA := "res://data/intro.json"
const FADE := 0.7
const HOLD_SKIP := 1.0
const BAR := 128.0
## The arrival: where the player stands (the foot of the shuttle's ramp) and the Command Post they face (Mira).
const ARRIVAL := Vector3(17.2, 0.3, 17.8)
const COMMAND_POST := Vector3(-13.8, 4.5, -17.3)
## The parked shuttle's ramp (Shuttle_Ramp in the outpost): its hinge, top edge, and how far it's raised when shut.
## (The flying shuttle lands where the parked one's hull is: _land_at, from the two hulls' centres.)
const RAMP_HINGE := Vector3(17.2, 1.42, 14.82)
const RAMP_CLOSED := -126.0
## The ground shots' hour (dusk: the sun just down, the horizon amber); the game goes on from it.
const DUSK_HOUR := 19.1
## Static accents (dB): the opening crackle, the surge, the crackle under the broadcast -- all under the music's -14.
const CRACKLE_DB := -27.0
const SURGE_DB := -17.0
const RADIO_DB := -29.0
const FOUNDRY := Vector3(154.0, 7.0, -64.0)
## The drones on the ridge, and how far below and back from them the camera looks up.
const DRONES := 4
const RIDGE_CAMERA := 13.0

## Where it goes when it's over: "game" (play on, landed) or "title" (a replay from the title screen).
static var ending := "game"
## Tests: shot number -> an AudioStream used as that line's voice.
static var voice_override := {}

var shots: Array[Dictionary] = []
var total := 0.0
## Seconds into the cinematic.
var t := 0.0
## The shot on screen (0-based), -1 before the first.
var shot := -1
var game: Node
var orbit: OrbitView
var camera: Camera3D
var cabin: ShuttleCabin
var drones: Array[Node3D] = []
var done := false
var skip_hold := 0.0
## The subtitle on screen (tests): {speaker, text}.
var subtitle := {}
var overlay: ColorRect
var bars: Array[ColorRect] = []
var speaker_label: Label
var line_label: Label
var skip_label: Label
var skip_bar: ProgressBar
var _static: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _space: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _gust: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _music: AudioStreamPlayer
var _guitar: Array[AudioStreamPlayer] = []
var _flying_shuttle: Node3D
var _ramp: MeshInstance3D
var _ramp_rest: Transform3D
var _parked: Array[Node3D] = []
var _dust: Array[CPUParticles3D] = []
var _sun_state := {}
var _hud_state := {}
var _landed_at := -1.0
## Where the flying shuttle's root sits once down: its hull exactly on the parked hull.
var _land_at := Vector3.ZERO
var _ridge := Vector3.ZERO
var _ridge_dir := Vector3.FORWARD
var _optic_mats: Array[StandardMaterial3D] = []
var _tags: Array[Label3D] = []
var _finishing := false


## Settings > Replay Intro: the cinematic again, back to where it was asked from when it's over.
static func replay(tree: SceneTree) -> void:
	var cur := tree.current_scene
	ending = "title" if cur is TitleScreen or CharacterStore.active.is_empty() else "game"
	tree.change_scene_to_file(SCENE)


func _init() -> void:
	_load_shots()                                   # (the timeline is known as soon as it's made: tests read it)


func _ready() -> void:
	ResourceLoader.load_threaded_request(GAME_SCENE)
	_build_ui()
	_build_sound()
	orbit = OrbitView.new()
	orbit.name = "Orbit"
	add_child(orbit)
	camera = OrbitView.make_camera()
	add_child(camera)
	camera.current = true


# ------------------------------------------------------------------ the timeline

func _load_shots() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var wps := float(data.get("words_per_second", 3.0))
	var at := 0.0
	var n := 0
	for s: Dictionary in data.get("shots", []):
		n += 1
		var text := String(s.get("text", ""))
		var voice: AudioStream = voice_override.get(n)
		var vpath := VoiceOver.path_for(VoiceCast.for_name(String(s.get("speaker", ""))), text)   # (tools/voice)
		if voice == null and ResourceLoader.exists(vpath):
			voice = load(vpath)
		var pages := _pages(text)
		var words := text.split(" ", false).size()
		var line := voice.get_length() if voice else words / wps + 0.25 * pages.size()
		var lead := float(s.get("lead", 0.5))
		var dur := lead + line + float(s.get("tail", 0.7))
		var page_list: Array[Dictionary] = []
		var p_at := at + lead
		for p in pages:
			var pd := line * float(p.split(" ", false).size()) / maxf(words, 1)
			page_list.append({"text": p, "start": p_at, "dur": pd})
			p_at += pd
		shots.append({"id": String(s.get("id", "")), "n": n, "speaker": String(s.get("speaker", "")), "text": text, "voice": voice,
			"radio": bool(s.get("radio", false)), "surge": bool(s.get("surge", false)), "start": at, "dur": dur, "line": line,
			"lead": lead, "pages": page_list})
		at += dur
	total = at


## The line in subtitle-sized pages: sentences, joined while they fit (~18 words), long ones split.
static func _pages(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var re := RegEx.create_from_string("[^.!?…]+[.!?…]+['\"’]?\\s*|[^.!?…]+$")
	for m in re.search_all(text):
		var sentence := m.get_string().strip_edges()
		if sentence == "":
			continue
		if cur != "" and (cur + " " + sentence).split(" ", false).size() > 18:
			out.append(cur)
			cur = sentence
		else:
			cur = sentence if cur == "" else cur + " " + sentence
	if cur != "":
		out.append(cur)
	return out


func _process(delta: float) -> void:
	if done:
		return
	_skip_input(delta)
	if _finishing:
		return
	t += delta
	var want := _shot_at(t)
	while shot < want:
		shot += 1
		_enter(shot)
	if t >= total:
		_end(false)
		return
	var s := shots[shot]
	var k := clampf((t - float(s.start)) / float(s.dur), 0.0, 1.0)
	_film(shot, k, delta)
	_fade_for(s, t - float(s.start))
	_subtitle(s)


func _shot_at(time: float) -> int:
	for i in shots.size():
		if time < float(shots[i].start) + float(shots[i].dur):
			return i
	return shots.size() - 1


## The black between shots: fade in at a shot's start, out at its end (the first shot stays black).
func _fade_for(s: Dictionary, into: float) -> void:
	var a := 0.0
	if s.id == "black":
		a = 1.0
	else:
		a = maxf(1.0 - into / FADE, (into - (float(s.dur) - FADE)) / FADE)
		if s.id == "foundries":                                         # a dip from the foundries to the town
			var mid := float(s.dur) * 0.5
			a = maxf(a, 1.0 - absf(into - mid) / (FADE * 0.6))
		if s.id == "landing":
			a = 1.0 - into / FADE if into < FADE else 0.0                 # the last shot holds to the end (arrive() fades)
	overlay.color.a = clampf(a, 0.0, 1.0)


func _subtitle(s: Dictionary) -> void:
	var shown := {}
	for p: Dictionary in s.pages:
		if t >= float(p.start) and t < float(p.start) + float(p.dur) + 0.25:
			shown = {"speaker": s.speaker, "text": p.text}
	subtitle = shown
	speaker_label.text = String(shown.get("speaker", ""))
	line_label.text = String(shown.get("text", ""))


# ------------------------------------------------------------------ the shots

## Sets up shot `i` (once, in order: skipping ahead runs every set-up on the way).
func _enter(i: int) -> void:
	var s := shots[i]
	if s.voice:
		_voice.stream = s.voice
		_voice.play()
	match String(s.id):
		"black":
			_pluck(110.0, -10.0)
			_fade(_static, CRACKLE_DB, 3.0)                              # a soft crackle fading in
		"starfield":
			_pluck(164.8, -13.0)
			_fade(_static, -60.0, 2.0)
			_fade(_space, -30.0, 3.0)
			if _music:
				_music.play()
				create_tween().tween_property(_music, "volume_db", -14.0, 4.0)
		"descent":
			_drone.play()
			create_tween().tween_property(_drone, "volume_db", -26.0, 6.0)
		"foundries":
			_to_ground()
			_pluck(220.0, -14.0)
			_fade(_space, -60.0, 1.5)
			_fade(_wind, -27.0, 2.5)
		"ridge":
			_place_drones()
			_hide_tags()
		"broadcast":
			_fade(_static, RADIO_DB, 0.8)                                # a light crackle under Mira
		"cabin":
			_build_cabin()
			_fade(_static, -60.0, 1.2)
			_fade(_wind, -40.0, 1.5)                                     # (muffled by the hull)
			_fade(_hum, -24.0, 1.5)
		"window":
			_pluck(277.2, -14.0)
			create_tween().tween_property(_drone, "volume_db", -20.0, 6.0)
		"landing":
			_fade(_hum, -60.0, 1.5)
			_fade(_wind, -26.0, 2.0)
			_start_landing()
			_pluck(110.0, -12.0)
			_pluck(164.8, -15.0)


## Camera and set for shot `i` at `k` (0..1) through it.
func _film(i: int, k: float, delta: float) -> void:
	var e := k * k * (3.0 - 2.0 * k)
	if game:
		camera.fov = 50.0 if shots[i].id == "ridge" else 55.0           # (the whole line of drones in frame)
	match String(shots[i].id):
		"black":
			camera.look_at_from_position(Vector3(-2600, 600, 2400), Vector3(0, 0, 0), Vector3.UP)
		"starfield":
			var look := Vector3(-1800, 900, -400).lerp(Vector3(0, 60, 0), e)
			camera.look_at_from_position(Vector3(-1500, 380, 1400).lerp(Vector3(-1150, 300, 1150), e), look, Vector3.UP)
		"descent":
			var pos := Vector3(260, 420, 520).lerp(Vector3(-160, -900, 380), e)
			var look := Vector3(0, 40, 0).lerp(Vector3(300, -7000, -14000), e * e)
			camera.look_at_from_position(pos, look, Vector3.UP)
		"foundries":
			if k < 0.5:
				var a := 0.6 + k * 0.5
				camera.look_at_from_position(FOUNDRY + Vector3(cos(a) * 62.0, 26.0 - k * 10.0, sin(a) * 62.0), FOUNDRY + Vector3(0, 10, 0), Vector3.UP)
			else:
				var j := (k - 0.5) * 2.0
				camera.look_at_from_position(Vector3(78, 22, 34).lerp(Vector3(60, 16, 26), j), Vector3(0, 5, 0), Vector3.UP)
		"ridge":
			var from := _ridge - _ridge_dir * (RIDGE_CAMERA - 1.5 * e)
			from.y = _ground(from) + 0.5
			camera.look_at_from_position(from + _ridge_dir.cross(Vector3.UP) * (-1.5 + 3.0 * e), _ridge + Vector3(0, 2.4, 0), Vector3.UP)
		"optic":
			var d := drones[1]
			var optic := _optic_point(d)
			var side := _ridge_dir.cross(Vector3.UP)
			camera.look_at_from_position(optic - _ridge_dir * (3.2 - e * 1.0) + side * 0.6 + Vector3(0, 0.2, 0), optic, Vector3.UP)
			# the whole head swings round to the empty desert (its optic and its gun -- muzzles rigged on -- with it);
			# the gun dips as it settles on its mark
			d.rotation.y = lerp_angle(float(d.get_meta(&"yaw0", 0.0)), float(d.get_meta(&"yaw0", 0.0)) + deg_to_rad(70.0), e)
			var gun := d.get_meta(&"turret", null) as Node3D
			if gun:
				gun.rotation.x = lerpf(0.0, -0.22, clampf(k * 1.6 - 0.4, 0.0, 1.0))
			for m in _optic_mats:
				m.emission_energy_multiplier = 5.0 if randf() > 0.12 else 0.4
			if shots[i].surge and k > 0.72:                              # the static surges; his voice cuts out
				if not _static.playing:
					_static.play()
				_static.volume_db = SURGE_DB if k < 0.9 else -60.0
		"broadcast":
			camera.look_at_from_position(Vector3(-40, 70, 110).lerp(Vector3(-20, 58, 90), e), Vector3(0, 2, -4), Vector3.UP)
		"cabin":
			_fly_cabin(t - float(shots[i].start))
			var sway := Vector3(0, sin(t * 1.7) * 0.02, sin(t * 1.1) * 0.015)
			camera.global_transform = cabin.global_transform * cabin.aisle_view
			camera.global_position += sway
		"window":
			_fly_cabin(t - float(shots[i - 1].start))
			var v := cabin.window_view
			v.origin += Vector3(0, -0.02, -0.32) * e                        # a slow push towards the glass (never into the wall)
			camera.global_transform = cabin.global_transform * v
		"landing":
			_land(t - float(shots[i].start), delta)
			camera.look_at_from_position(Vector3(30, 2.6, 27).lerp(Vector3(27, 2.2, 23.5), e), Vector3(17.5, 2.4, 14.5), Vector3.UP)


# ------------------------------------------------------------------ the ground set (the game itself)

## The orbit set goes, the outpost scene comes in (loaded in the background since the first frame) at dusk: the
## player hidden and still, the HUD hidden, the parked shuttle away (it hasn't landed yet).
func _to_ground() -> void:
	if game:
		return
	var packed := ResourceLoader.load_threaded_get(GAME_SCENE) as PackedScene
	if packed == null:
		packed = load(GAME_SCENE)
	game = packed.instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	if orbit:
		orbit.queue_free()
		orbit = null
	camera.far = 4000.0
	camera.near = 0.1
	camera.fov = 55.0
	camera.current = true
	var player := _player()
	if player:
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.visible = false
	for c in game.find_children("*", "CanvasLayer", true, false):
		_hud_state[c] = (c as CanvasLayer).visible
		(c as CanvasLayer).visible = false
	_hide_tags()
	var sun := game.get_node_or_null("Sun")
	if sun and sun.has_method("set_hour"):
		_sun_state = {"hour": float(sun.get("hour")), "paused": bool(sun.get("paused"))}
		sun.set("paused", true)
		sun.call("set_hour", DUSK_HOUR)
	for n in game.find_child("Outpost", false, false).find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		if nm.begins_with("Shuttle_") or nm.begins_with("Light_Shuttle"):
			_parked.append(n as Node3D)
			(n as Node3D).visible = false
	_ramp = game.find_child("Shuttle_Ramp", true, false) as MeshInstance3D
	if _ramp:
		_ramp_rest = _ramp.global_transform


## Name tags and quest marks off the screen while filming (they come back on arrival: the NPCs redraw them).
func _hide_tags() -> void:
	for l in game.find_children("*", "Label3D", true, false):
		if (l as Label3D).visible:
			_tags.append(l)
			(l as Label3D).visible = false


func _player() -> Node3D:
	return game.find_child("TestPlayer3D", true, false) as Node3D if game else null


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -100.0, p.z))
	var hit := game.get_viewport().get_world_3d().direct_space_state.intersect_ray(q)
	return float(hit.position.y) if not hit.is_empty() else 0.0


## Three gun drones on the highest ground east of the town (the gate wastes), facing out into the dark.
func _place_drones() -> void:
	var sun := game.get_node_or_null("Sun")
	var to_sun: Vector3 = sun.get("sun_direction") if sun and sun.get("sun_direction") != null else Vector3(-1, 0.1, 0)
	_ridge_dir = Vector3(to_sun.x, 0.0, to_sun.z).normalized()           # the camera looks up the slope into the glow
	_ridge = _find_ridge(_ridge_dir)
	var best := _ridge
	var side := _ridge_dir.cross(Vector3.UP)
	for k in DRONES:
		var d := (load("res://assets/models/enemies/drone_gun.glb") as PackedScene).instantiate() as Node3D
		d.name = "IntroDrone_%d" % k
		add_child(d)
		var along := (k - (DRONES - 1) * 0.5) * 3.6
		var p := best + side * along - _ridge_dir * absf(along) * 0.12
		p.y = _ground(p) + 2.1 + 0.25 * sin(k * 2.3)
		d.global_position = p
		d.look_at(p + _ridge_dir * 10.0 + side * along * 0.2, Vector3.UP)
		d.rotate_object_local(Vector3.UP, PI)                                     # (the model's front is +Z)
		d.set_meta(&"yaw0", d.rotation.y)
		d.set_meta(&"turret", EnemyDrone.rig_turret(d, EnemyTypes.get_enemy_data("gun_drone").get("parts", {})))
		var optic := d.find_child("Gun_Optic", true, false) as MeshInstance3D
		if optic:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.3, 0.02, 0.02)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.08, 0.05)
			m.emission_energy_multiplier = 8.0
			optic.material_override = m
			_optic_mats.append(m)
		drones.append(d)


## The ridge to film the drones on: the highest open ground round the town (40-150 m out) where the ground falls away
## towards the camera's side (-`dir`) and nothing rises behind it (+`dir`): looking up at it, there's only sky.
func _find_ridge(dir: Vector3) -> Vector3:
	var best := Vector3(90, 0, 10)
	var best_h := -INF
	for x in range(-150, 151, 6):
		for z in range(-150, 151, 6):
			var r := Vector2(x, z).length()
			if r < 40.0 or r > 150.0:
				continue
			var h := _ground(Vector3(x, 0, z))
			if h <= best_h:
				continue
			var p := Vector3(x, h, z)
			if _ground(p - dir * RIDGE_CAMERA) > h - 2.5 or _ground(p + dir * 25.0) > h + 0.5 or not _smooth(p):
				continue
			best_h = h
			best = p
	return best


## Open ground at `p` (not a mast's or a roof's top): the ground round it within a couple of metres of its height.
func _smooth(p: Vector3) -> bool:
	for o in [Vector3(3, 0, 0), Vector3(-3, 0, 0), Vector3(0, 0, 3), Vector3(0, 0, -3)]:
		if absf(_ground(p + o) - p.y) > 2.0:
			return false
	return true


func _optic_point(d: Node3D) -> Vector3:
	var optic := d.find_child("Gun_Optic", true, false) as MeshInstance3D
	return (optic.global_transform * optic.get_aabb().get_center()) if optic else d.global_position


## The cabin, out over the wastes, the station off its window side.
func _build_cabin() -> void:
	if cabin:
		return
	cabin = ShuttleCabin.new()
	cabin.name = "ShuttleCabin"
	add_child(cabin)
	var rec := CharacterStore.active
	cabin.build(CharacterStore.appearance_of(rec) if not rec.is_empty() else null, String(rec.get("class", QuestLog.instance().player_class)))
	_fly_cabin(0.0)


## The cabin's path: a slow, descending arc round the town, its window (-Z) to the station.
func _fly_cabin(since: float) -> void:
	var a := 0.35 - since * 0.012
	var r := 260.0 - since * 3.0
	var pos := Vector3(cos(a) * r, 52.0 - since * 1.4, sin(a) * r)
	cabin.global_position = pos
	cabin.look_at(Vector3(0, pos.y - 22.0, 0), Vector3.UP)                     # -Z (the window) at the town
	cabin.rotate_object_local(Vector3.FORWARD, sin(since * 0.6) * 0.02)


# ------------------------------------------------------------------ the landing

func _start_landing() -> void:
	_flying_shuttle = (load("res://assets/models/ships/ashfall_shuttle.glb") as PackedScene).instantiate() as Node3D
	_flying_shuttle.name = "LandingShuttle"
	add_child(_flying_shuttle)
	_flying_shuttle.global_position = Vector3.ZERO
	_land_at = _hull_centre(game.find_child("Shuttle_Hull", true, false)) - _hull_centre(_flying_shuttle.find_child("Shuttle_Hull", true, false))
	_flying_shuttle.global_position = _land_at + Vector3(0, 40, 0)
	_set_ramp(RAMP_CLOSED)
	for k in 2:
		var p := CPUParticles3D.new()
		p.name = "Dust_%d" % k
		p.amount = 160 if k == 0 else 90
		p.lifetime = 3.5 if k == 0 else 6.0
		p.one_shot = k == 0
		p.explosiveness = 0.9 if k == 0 else 0.0
		p.emitting = false
		p.direction = Vector3(1, 0.15, 0) if k == 1 else Vector3(0, 0.2, 0)
		p.spread = 180.0 if k == 0 else 25.0
		p.initial_velocity_min = 4.0 if k == 0 else 3.0
		p.initial_velocity_max = 9.0 if k == 0 else 6.0
		p.gravity = Vector3(0, -0.4, 0)
		p.damping_min = 1.5
		p.damping_max = 2.5
		p.scale_amount_min = 1.2
		p.scale_amount_max = 3.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE if k == 0 else CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_sphere_radius = 3.0
		p.emission_box_extents = Vector3(2, 1.5, 14)
		var quad := QuadMesh.new()
		quad.size = Vector2(1.6, 1.6)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = _puff()
		m.albedo_color = Color(0.55, 0.47, 0.40, 0.28)
		m.vertex_color_use_as_albedo = true
		quad.material = m
		p.mesh = quad
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 0.9))
		g.set_color(1, Color(1, 1, 1, 0.0))
		p.color_ramp = g
		add_child(p)
		p.global_position = Vector3(17.5, 0.8, 14.0) if k == 0 else Vector3(2.0, 1.0, 16.0)
		_dust.append(p)
	_dust[1].emitting = true


## A soft round puff (the dust's sprite).
static func _puff() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


## The shuttle comes down (slowing) and touches down in a burst of ash; then its ramp lowers.
func _land(since: float, _delta: float) -> void:
	const DOWN := 5.5
	if _flying_shuttle:
		var k := clampf(since / DOWN, 0.0, 1.0)
		var h := 40.0 * pow(1.0 - k, 2.2)
		_flying_shuttle.global_position = _land_at + Vector3(0, h, 0)
		_flying_shuttle.rotation.z = sin(since * 1.3) * 0.02 * (1.0 - k)
		if k >= 1.0:
			_touch_down()
	if _landed_at >= 0.0:
		var r := clampf((since - _landed_at - 0.8) / 2.6, 0.0, 1.0)
		_set_ramp(RAMP_CLOSED * (1.0 - r * r * (3.0 - 2.0 * r)))


func _touch_down() -> void:
	_landed_at = t - float(shots[shot].start)
	_flying_shuttle.queue_free()
	_flying_shuttle = null
	for n in _parked:
		if is_instance_valid(n):
			n.visible = true
	_dust[0].emitting = true
	_gust.play()                                                       # the ramp's gust of ash


static func _hull_centre(n: Node) -> Vector3:
	var m := n as MeshInstance3D
	return (m.global_transform * m.get_aabb().get_center()) if m else Vector3.ZERO


## The ramp turned `deg` about its hinge (0: lowered, at rest).
func _set_ramp(deg: float) -> void:
	if _ramp == null:
		return
	var r := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(deg)), Vector3.ZERO)
	_ramp.global_transform = Transform3D(Basis.IDENTITY, RAMP_HINGE) * r * Transform3D(Basis.IDENTITY, -RAMP_HINGE) * _ramp_rest


# ------------------------------------------------------------------ the end

func _skip_input(delta: float) -> void:
	var held := Input.is_action_pressed("ui_cancel") or Input.is_action_pressed("ui_accept")
	skip_hold = skip_hold + delta if held and not _finishing else 0.0
	skip_bar.value = skip_hold / HOLD_SKIP
	skip_bar.visible = skip_hold > 0.0
	if skip_hold >= HOLD_SKIP:
		skip()


## Ends it now (the skip): to black, then arrive.
func skip() -> void:
	_end(true)


func _end(skipped: bool) -> void:
	if _finishing:
		return
	_finishing = true
	var tw := create_tween()
	tw.tween_property(overlay, "color:a", 1.0, 0.5 if skipped else 0.01)
	for p in [_voice, _static, _drone, _wind, _space, _hum, _music]:
		if p:
			tw.parallel().tween_property(p, "volume_db", -60.0, 0.5)
	tw.tween_callback(arrive)


## Where every way out of the intro lands. "game": the outpost (loaded now if the skip came early), its clock and HUD
## as they were, the parked shuttle with its ramp down, the player standing at the ramp's foot facing the Command
## Post (Mira's "!" waiting there), its own camera on, and the picture fading in. "title": back to the title screen.
func arrive() -> void:
	if done:
		return
	done = true
	if ending == "title":
		if game:
			get_tree().current_scene = game                       # (so the change frees it)
		get_tree().change_scene_to_file(TITLE_SCENE)
		finished.emit()
		queue_free()
		return
	_to_ground()
	for c in _hud_state:
		if is_instance_valid(c):
			(c as CanvasLayer).visible = _hud_state[c]
	var sun := game.get_node_or_null("Sun")
	if sun and sun.has_method("set_hour"):
		if not _sun_state.is_empty():
			sun.set("paused", _sun_state.paused)
		sun.call("set_hour", DUSK_HOUR)                            # the game goes on from the cinematic's dusk
	for n in _parked:
		if is_instance_valid(n):
			n.visible = true
	for l in _tags:
		if is_instance_valid(l):
			l.visible = true
	_set_ramp(0.0)
	var player := _player()
	if player:
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.visible = true
		player.global_position = ARRIVAL
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		if player.has_method("face_point"):
			player.call("face_point", COMMAND_POST)
		var cam := player.find_child("Camera3D", true, false) as Camera3D
		if cam:
			cam.current = true
	for d in drones:
		d.queue_free()
	if cabin:
		cabin.queue_free()
	camera.current = false
	Chat.instance().notify("Report to Tech-Adept Mira Sennit at the Command Post.", "system")
	# the picture comes up on the game; this node goes once it has
	var ui := overlay.get_parent().get_parent()               # (the IntroUI CanvasLayer)
	remove_child(ui)
	get_tree().root.add_child(ui)
	for b in bars:
		b.visible = false
	speaker_label.text = ""
	line_label.text = ""
	skip_label.visible = false
	skip_bar.visible = false
	var tw := ui.create_tween()
	tw.tween_property(overlay, "color:a", 0.0, 1.4).set_delay(0.2)
	tw.tween_callback(ui.queue_free)
	finished.emit()
	queue_free()


# ------------------------------------------------------------------ the frame: bars, subtitles, the skip prompt, sound

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "IntroUI"
	ui.layer = 30
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	for top in [true, false]:
		var b := ColorRect.new()
		b.name = "BarTop" if top else "BarBottom"
		b.color = Color(0, 0, 0, 1)
		b.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			b.offset_bottom = BAR
		else:
			b.offset_top = -BAR
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(b)
		bars.append(b)
	overlay = ColorRect.new()
	overlay.name = "Fade"
	overlay.color = Color(0, 0, 0, 1)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	var sub := VBoxContainer.new()
	sub.name = "Subtitle"
	sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sub.offset_top = -BAR + 10.0
	sub.offset_bottom = -8.0
	sub.offset_left = 260.0
	sub.offset_right = -260.0
	sub.add_theme_constant_override("separation", 2)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sub)
	speaker_label = UIKit.label("", 20, UIKit.AMBER, "head", HORIZONTAL_ALIGNMENT_CENTER)
	sub.add_child(speaker_label)
	line_label = UIKit.label("", 25, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	line_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.add_child(line_label)
	skip_label = UIKit.label("Hold Esc / Space to skip", 16, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	skip_label.name = "SkipPrompt"
	skip_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip_label.offset_left = -360.0
	skip_label.offset_right = -36.0
	skip_label.offset_top = 48.0
	skip_label.offset_bottom = 72.0
	root.add_child(skip_label)
	skip_bar = UIKit.bar(UIKit.AMBER)
	skip_bar.name = "SkipBar"
	skip_bar.max_value = 1.0
	skip_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip_bar.offset_left = -240.0
	skip_bar.offset_right = -36.0
	skip_bar.offset_top = 78.0
	skip_bar.offset_bottom = 84.0
	skip_bar.visible = false
	root.add_child(skip_bar)


func _build_sound() -> void:
	GameSettings.apply_music_volume()
	_static = _player_for(Synth.static_loop(3.0, 0.3, 0.3, 0.012), -60.0)       # soft, crackly: accents only
	_drone = _player_for(Synth.drone([55.0, 82.4, 110.0, 164.8], 8.0), -60.0)
	_wind = _player_for(Synth.wind_loop(), -60.0)
	_space = _player_for(Synth.drone([36.7, 55.0, 73.4], 10.0, 0.22), -60.0)  # space's low hum
	_hum = _player_for(Synth.hum(), -60.0)
	_gust = _player_for(Synth.gust(), -18.0)
	_voice = _player_for(null, 0.0)
	_voice.bus = GameSettings.VOICE_BUS
	GameSettings.apply_voice_volume()
	if ResourceLoader.exists(TitleScreen.MUSIC):
		var m := load(TitleScreen.MUSIC) as AudioStream
		if m is AudioStreamMP3:
			(m as AudioStreamMP3).loop = true
		_music = _player_for(m, -40.0)
		_music.bus = GameSettings.MUSIC_BUS


func _player_for(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


## `p` to `db` over `secs` (started if it isn't playing; stopped once it's faded out).
func _fade(p: AudioStreamPlayer, db: float, secs: float) -> void:
	if not p.playing and db > -59.0:
		p.play()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", db, secs)
	if db <= -59.0:
		tw.tween_callback(p.stop)


func _pluck(freq: float, db: float) -> void:
	var p := _player_for(Synth.pluck(freq, 6.0), db)
	p.play()
	p.finished.connect(p.queue_free)
	_guitar.append(p)
