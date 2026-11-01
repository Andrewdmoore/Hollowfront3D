extends SceneTree
## The title screen (scenes/title/title_screen.tscn, scripts/ui/title_screen.gd) and Outpost-42 (scripts/world/
## outpost42.gd, assets/models/zones/outpost42_exterior.glb), headless:
##   flow      it's the game's first scene; Play fades out to character select (title -> character select -> game)
##   station   Outpost-42 is there with its two habitat rings, its blink groups and four docks; the ships load
##             (courier, hauler, the Ashfall shuttle); in a few seconds the rings turn (against each other), every
##             light group blinks, ships come in to the docks, fly-bys cross, the camera drifts
##   scene     Ashfall below (and its atmosphere), the space sky, glow on, one light only (the sun), the station light
##             in triangles -- cheap to draw
##   menu      the logo, Play / Settings / Credits / Quit in order, the version in the corner; it fades in; Play has
##             the focus; down / up move it (a blip each time); Settings and Credits open over it and Esc closes them
##             (the focus back on their button); the settings take the keys
##   music     without assets/audio/music/title_theme.mp3: silence; with a track (a test tone): it plays on the Music
##             bus (Settings' volume), fading up from quiet
## Run: godot --headless --path . -s res://tools/verify_title.gd

const TestEnv := preload("res://tools/test_env.gd")
const SCENE := "res://scenes/title/title_screen.tscn"

var _ok := true
var _checks := 0
const CHECKS := 13


func _initialize() -> void:
	if not TestEnv.start(self, "verify_title"):
		return
	_run()


func _run() -> void:
	_check(ProjectSettings.get_setting("application/run/main_scene") == SCENE, "the title screen is the game's first scene")
	var title := await _open()
	_station(title)
	await _alive(title)
	_scene(title)
	await _menu(title)
	await _music(title)
	await _play(title)
	if _checks != CHECKS:
		_check(false, "every check ran (%d of %d)" % [_checks, CHECKS])
	print("[title] all ok: ", _ok)
	quit(0 if _ok else 1)


func _open() -> TitleScreen:
	var title := (load(SCENE) as PackedScene).instantiate() as TitleScreen
	root.add_child(title)
	current_scene = title
	await process_frame
	return title


func _station(title: TitleScreen) -> void:
	var st := title.station
	var ships_ok := Outpost42.SHIPS.keys().all(func(k: String) -> bool:
		var s := Outpost42.make_ship(k)
		var n := s.find_children("*", "MeshInstance3D", true, false).size()
		s.free()
		return n > 0)
	_check(st != null and st.ring_a != null and st.ring_b != null and st.blink_groups.size() == Outpost42.BLINK.size() and st.docks.size() == 4
		and ships_ok and st.ships.size() == st.traffic_ships.size(),
		"Outpost-42: rings %s / %s, %d blink groups, %d docks, %d ships in its traffic; the courier, hauler and shuttle models load" % [
			st.ring_a != null, st.ring_b != null, st.blink_groups.size(), st.docks.size(), st.ships.size()])


func _alive(title: TitleScreen) -> void:
	var st := title.station
	var a0 := st.ring_a.basis
	var b0 := st.ring_b.basis
	var cam0 := title.camera.global_position
	var seen := {}
	var moved := {}
	var flew := 0
	var start := {}
	for s in st.ships:
		start[s] = s.global_position
	Engine.time_scale = 6.0                                         # a minute of the scene in ~10 s
	var d0 := title.drift
	var frames := 0
	while title.drift - d0 < 60.0 and frames < 20000:             # (the title's own clock: game seconds)
		await process_frame
		frames += 1
		for g in st.blink_groups:
			seen[g] = int(seen.get(g, 0)) | (2 if (st.blink_groups[g] as Node3D).visible else 1)
		for s in st.ships:
			if s.visible and s.global_position.distance_to(start[s]) > 20.0:
				moved[s] = true
		for f in title.flybys:
			if (f.ship as Node3D).visible:
				flew |= 1 << title.flybys.find(f)
	Engine.time_scale = 1.0
	var turn_a := rad_to_deg(a0.x.signed_angle_to(st.ring_a.basis.x, Vector3.UP))
	var turn_b := rad_to_deg(b0.x.signed_angle_to(st.ring_b.basis.x, Vector3.UP))
	var blinked := seen.values().all(func(v: int) -> bool: return v == 3)
	_check(absf(turn_a) > 1.0 and absf(turn_b) > 1.0 and signf(turn_a) != signf(turn_b) and blinked,
		"the rings turn against each other (%.1f / %.1f degrees) and every light group blinks (%s)" % [turn_a, turn_b, seen])
	_check(moved.size() >= 2 and flew != 0 and title.camera.global_position.distance_to(cam0) > 5.0,
		"ships come in to the docks (%d of %d moving), fly-bys cross (mask %d), the camera drifts (%.0f m)" % [
			moved.size(), st.ships.size(), flew, title.camera.global_position.distance_to(cam0)])


func _scene(title: TitleScreen) -> void:
	var lights := title.find_children("*", "Light3D", true, false)
	var tris := 0
	for m in title.station.find_children("*", "MeshInstance3D", true, false):
		var mesh := (m as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			tris += mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX].size() / 3 if mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX] != null else 0
	var env := (title.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	var sky_ok := (env.sky.sky_material as ShaderMaterial).shader.resource_path.ends_with("space_sky.gdshader")
	_check(lights.size() == 1 and lights[0] is DirectionalLight3D and tris > 3000 and tris < 40000 and env.glow_enabled and sky_ok
		and title.planet != null and title.atmosphere != null,
		"Ashfall and its atmosphere below, the space sky, glow; one light (%d), the station %d triangles" % [lights.size(), tris])


func _menu(title: TitleScreen) -> void:
	var names := PackedStringArray()
	for b in (title.menu.find_child("Buttons", true, false) as Control).get_children():
		names.append((b as Button).text)
	var version := "v%s" % ProjectSettings.get_setting("application/config/version")
	_check(title.logo.text == "HOLLOWFRONT" and names == PackedStringArray(["PLAY", "SETTINGS", "CREDITS", "QUIT"]) and title.version_label.text == version,
		"the logo, %s, %s in the corner" % [", ".join(names), title.version_label.text])
	_check(title.overlay.color.a < 0.05 and title.menu.modulate.a > 0.95, "it has faded in (black %.2f, the menu %.2f)" % [title.overlay.color.a, title.menu.modulate.a])
	var vp := root
	var first := vp.gui_get_focus_owner()
	_key("ui_down")
	await process_frame
	var second := vp.gui_get_focus_owner()
	var blip: bool = title._hover_sfx.playing
	_key("ui_up")
	await process_frame
	_check(first == title.buttons["play"] and second == title.buttons["settings"] and vp.gui_get_focus_owner() == title.buttons["play"] and blip,
		"the keys: Play has the focus, down -> %s, up -> back (a blip: %s)" % [second.name if second else "-", blip])
	title.buttons["settings"].grab_focus()
	_key("ui_accept")
	await process_frame
	var s_open := title.settings.panel.visible
	var s_focus := vp.gui_get_focus_owner()
	var in_settings := s_focus != null and title.settings.panel.is_ancestor_of(s_focus)
	_key("ui_cancel")
	await process_frame
	_check(s_open and in_settings and not title.settings.panel.visible and vp.gui_get_focus_owner() == title.buttons["settings"],
		"Enter on Settings opens it, its controls take the keys (%s), Esc closes it, the focus back on Settings" % [s_focus.name if s_focus else "-"])
	title.buttons["credits"].grab_focus()
	_key("ui_accept")
	await process_frame
	var lines := title.credits.find_children("*", "Label", true, false).size()
	var c_open := title.credits.visible
	_key("ui_cancel")
	await process_frame
	_check(c_open and lines >= 8 and not title.credits.visible and vp.gui_get_focus_owner() == title.buttons["credits"],
		"Credits opens (%d lines from data/credits.json) and Esc closes it" % lines)


func _music(title: TitleScreen) -> void:
	var silent := title.music == null and not ResourceLoader.exists(TitleScreen.MUSIC)
	_check(silent or (title.music != null and title.music.playing), "no title_theme.mp3: silence (%s)" % ("silent" if title.music == null else "a track playing"))
	TitleScreen.music_override = TitleScreen._tone([220.0, 330.0], 2.0, 0.2)
	var t2 := (load(SCENE) as PackedScene).instantiate() as TitleScreen
	root.add_child(t2)
	await process_frame
	var v0 := t2.music.volume_db if t2.music else 0.0
	for i in 60:
		await process_frame
	var bus := AudioServer.get_bus_index(GameSettings.MUSIC_BUS)
	_check(t2.music != null and t2.music.playing and t2.music.bus == GameSettings.MUSIC_BUS and bus >= 0 and t2.music.volume_db > v0,
		"with a track: it plays on the Music bus (Settings' volume), fading up (%.0f -> %.0f dB)" % [v0, t2.music.volume_db if t2.music else 0.0])
	TitleScreen.music_override = null
	t2.queue_free()
	await process_frame


func _play(title: TitleScreen) -> void:
	title.buttons["play"].grab_focus()
	_key("ui_accept")
	await process_frame
	var fading: bool = title.leaving == "play" and title.buttons["quit"].disabled
	var limit := int((TitleScreen.FADE_OUT + 1.5) * 60)
	for i in limit:
		await process_frame
		if current_scene != title and current_scene != null and current_scene.scene_file_path == TitleScreen.CHARACTER_SELECT:
			break
	_check(fading and current_scene != null and current_scene.scene_file_path == TitleScreen.CHARACTER_SELECT,
		"Play fades out (%s) to character select (%s)" % [fading, current_scene.scene_file_path if current_scene else "-"])


func _key(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	root.push_input(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	root.push_input(up)


func _check(cond: bool, what: String) -> void:
	_checks += 1
	print("[title] %s %s" % ["  ok  " if cond else "  FAIL", what])
	if not cond:
		_ok = false
