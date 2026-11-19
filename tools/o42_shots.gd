extends SceneTree
## Outpost-42 in the game (the real game scene, the city streamed in round each shot as in play), to
## assets/renders/outpost42/ingame/:
##   arrival.png        the shuttle on the Docks pad, the hangar's window wall and the shield behind it
##   ceremony.png       the honour ceremony on the Docks stage (the speaker, the dignitaries, the crowd)
##   concourse.png      the Grand Concourse under the dome: the Orrery, the galleries, people about
##   commerce.png       a Commerce Ring street: the Market Arc's shopfronts, stalls and neon
##   bar.png            The Event Horizon: the magenta counter, the bottle wall, the stage
##   tram.png           the maglev on the Ring Promenade, a car at the Docks station
##   lounge.png         the Observation Lounge: Ashfall through the glass
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/o42_shots.gd [-- <shot> ...]
## (no names: all of them; a name the list doesn't know is a city-space spot "x,y,z>x,y,z" for a look round.)

const OUT := "res://assets/renders/outpost42/ingame"
## name: [camera (city space), look at, fov]
const SHOTS := {
	"arrival": [Vector3(-14.0, 6.5, -404.0), Vector3(2.0, 7.0, -484.0), 62.0],
	"ceremony": [Vector3(73.0, 4.4, -416.0), Vector3(84.0, 2.4, -396.0), 60.0],
	"concourse": [Vector3(14.0, 3.2, 50.0), Vector3(0.0, 9.0, 0.0), 70.0],
	"commerce": [Vector3(148.0, 2.6, -82.0), Vector3(186.0, 1.6, -126.0), 64.0],
	"bar": [Vector3(100.0, 2.4, 368.0), Vector3(118.0, 1.4, 392.0), 70.0],
	"tram": [Vector3(-38.0, 15.5, -318.0), Vector3(6.0, 12.4, -305.0), 58.0],
	"lounge": [Vector3(7.0, 1.7, 590.0), Vector3(14.0, -80.0, 650.0), 74.0],
}

const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _city: Outpost42City


func _initialize() -> void:
	if not TestEnv.start(self, "o42_shots"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var player: Node3D = _scene.get_node("TestPlayer3D")
	_city = Outpost42City.instance(self)
	await _city.prepare(_city.markers["Spawn_Arrival"].xform.origin)
	_city.enter(player)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var names: Array = []
	var args := OS.get_cmdline_user_args()
	names = args if not args.is_empty() else SHOTS.keys()
	for n: String in names:
		if n == "flight":                       # (the shuttle's flight up, two frames: assets/renders/outpost42/ingame/flight_*.png)
			await _flight()
			continue
		var s: Array
		if SHOTS.has(n):
			s = SHOTS[n]
		else:
			var parts := n.split(">")
			s = [_v(parts[0]), _v(parts[1]), 66.0]
			n = "look_" + n.replace(",", "_").replace(">", "__").replace(".", "p")
		var from := _city.to_global(s[0])
		var at := _city.to_global(s[1])
		player.global_position = from + (from - at).normalized() * 2.5 - Vector3.UP * (from.y - _city.global_position.y - 0.2)
		_city.stream(_city.to_local(player.global_position))
		for i in 600:                                    # (its chunks in)
			await process_frame
			_city.stream(_city.to_local(player.global_position))
			if i > 30 and _city.loaded_chunks().size() == _city.chunks.keys().filter(func(k: String) -> bool:
					return _city.chunks[k].state != "out").size():
				break
		if _city.ceremony and n == "ceremony" and _city.ceremony.has_method("stage_for_shot"):
			_city.ceremony.stage_for_shot()
		if n == "tram" and _city.tram:                  # (a train in at the Docks station)
			for i in _city.tram.stations.size():
				if String(_city.tram.stations[i].label).contains("DOCKS"):
					var tr: Dictionary = _city.tram.trains[0]
					tr.at = i
					tr.phi = fposmod(float(_city.tram.stations[i].angle), TAU)
					tr.state = "dwell"
					tr.t = -600.0
					_city.tram._place(tr)
		await create_timer(1.5).timeout
		await _shot(OUT.path_join(n + ".png"), from, at, float(s[2]))
		if n == "ceremony" and _city.ceremony and _city.ceremony.running:
			_city.ceremony.skip()
	print("[o42_shots] chunks loaded at the end: %s" % [_city.loaded_chunks()])
	quit()


static func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _shot(path: String, from: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.1
	cam.far = Outpost42City.CAMERA_FAR
	_scene.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	for i in 60:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[o42_shots] ", path)
	cam.queue_free()


func _flight() -> void:
	var f := ShuttleFlight.new()
	f.up = true
	_scene.add_child(f)
	f.play(null)
	await create_timer(5.0).timeout
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT.path_join("flight_climb.png"))
	await create_timer(5.5).timeout
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT.path_join("flight_approach.png"))
	print("[o42_shots] flight frames")
	f.queue_free()

