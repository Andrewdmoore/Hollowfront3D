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
## (no names: all of them; a name the list doesn't know is a city-space spot "x,y,z>x,y,z" for a look round, or
## "name=x,y,z>x,y,z" to save it as name.png.)

const OUT_DIR := "res://assets/renders/outpost42/"
## -- --game: the player's own camera (third person, behind them), the player standing at the shot's camera spot
## looking at its target; -- --out <folder>: under assets/renders/outpost42/ (default ingame)
var OUT := OUT_DIR + "ingame"
var _game_cam := false
## name: [camera (city space), look at, fov]
const SHOTS := {
	"arrival": [Vector3(-6.6, 6.5, -179.4), Vector3(0.9, 7.0, -206.6), 62.0],
	"ceremony": [Vector3(34.4, 4.4, -183.5), Vector3(39.6, 2.4, -176.7), 60.0],
	"concourse": [Vector3(11.2, 3.2, 40.0), Vector3(0.0, 9.0, -0.0), 70.0],
	"commerce": [Vector3(74.7, 2.4, -62.7), Vector3(86.1, 1.6, -46.2), 64.0],
	"bar": [Vector3(47.1, 2.4, 167.2), Vector3(55.6, 1.4, 175.3), 70.0],
	"tram": [Vector3(-17.9, 15.5, -149.9), Vector3(2.8, 12.4, -143.4), 58.0],
	"facade": [Vector3(25.7, 2.0, -90.9), Vector3(27.6, 11.0, -97.6), 72.0],
	"stairs": [Vector3(1.5, 3.2, -133.0), Vector3(-8.0, 4.5, -123.5), 66.0],
	"docks": [Vector3(24.0, 1.7, -186.0), Vector3(-12.0, 7.0, -201.0), 70.0],
	"spire": [Vector3(128.0, 1.7, 2.0), Vector3(170.0, 22.0, 0.0), 70.0],
	"booth_stairs": [Vector3(2.0, 1.7, -165.0), Vector3(20.0, 7.0, -171.7), 66.0],
	"overview": [Vector3(0.0, 520.0, 1.0), Vector3(0.0, 0.0, 0.0), 60.0],
	"lounge": [Vector3(3.3, 1.7, 242.7), Vector3(6.6, -80.0, 296.1), 74.0],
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
	var args := Array(OS.get_cmdline_user_args())
	_game_cam = "--game" in args
	if "--out" in args:
		OUT = OUT_DIR + String(args[args.find("--out") + 1])
		args.remove_at(args.find("--out") + 1)
	args = args.filter(func(a: String) -> bool: return not a.begins_with("--"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	names = args if not args.is_empty() else SHOTS.keys().filter(func(k: String) -> bool: return k != "overview")
	for n: String in names:
		if n == "flight":                       # (the shuttle's flight up, two frames: assets/renders/outpost42/ingame/flight_*.png)
			await _flight()
			continue
		var s: Array
		if SHOTS.has(n):
			s = SHOTS[n]
		else:
			var label := ""
			if n.contains("="):                         # (name=x,y,z>x,y,z: a named spot, e.g. the audit's)
				label = n.get_slice("=", 0)
				n = n.get_slice("=", 1)
			var parts := n.split(">")
			s = [_v(parts[0]), _v(parts[1]), 66.0]
			n = label if label != "" else "look_" + n.replace(",", "_").replace(">", "__").replace(".", "p")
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
		if _game_cam and n != "overview":
			await _game_shot(OUT.path_join(n + ".png"), player, from, at)
		else:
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


## The game's own camera: the player on the floor under `from`, facing `at`, the camera behind them as in play.
func _game_shot(path: String, player: Node3D, from: Vector3, at: Vector3) -> void:
	var street := Vector3(from.x, _city.global_position.y + 1.2, from.z)     # (from just above the street: not a stall's roof)
	var q := PhysicsRayQueryParameters3D.create(street, street + Vector3.DOWN * 20.0, 1, [(player as CollisionObject3D).get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	player.global_position = (hit.position as Vector3) + Vector3.UP * 0.05 if not hit.is_empty() else from
	var d := (at - player.global_position) * Vector3(1, 0, 1)
	var yaw := atan2(-d.x, -d.z)
	player.rotation.y = yaw
	var pivot := player.get("_pivot") as Node3D
	if pivot:
		pivot.global_rotation.y = yaw
	if player.has_method("reset_camera"):
		player.reset_camera()
	if pivot:
		pivot.global_rotation.y = yaw
	var cam := player.get_viewport().get_camera_3d()
	for c in _scene.find_children("*", "Camera3D", true, false):
		if player.is_ancestor_of(c):
			(c as Camera3D).current = true
			cam = c
	for i in 90:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[o42_shots] ", path)

