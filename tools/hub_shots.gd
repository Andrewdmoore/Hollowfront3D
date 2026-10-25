extends SceneTree
## The three quest hubs as the game shows them (outpost_test.tscn, afternoon, no HUD), to assets/renders/quests/hubs/:
##   hub_ashfall_station.png          the station from above the east gate (levels 1-4)
##   hub_breakers_yard_aerial.png     Breaker's Yard from the air, its people named (levels 4-8)
##   hub_breakers_yard_gantry.png     inside the yard: the boss by the fire, Ansel, the gantry and the scrap heap
##   hub_breakers_yard_fire.png       the fire, Rosa, Nell's stall, the Wanted Board, the repair shack
##   hub_waystation_aerial.png        Waystation Four from the air, its people named (levels 8-13)
##   hub_waystation_inside.png        the cabin porch, Cole, the scout, the fire, the scrapper's awning
##   hub_waystation_gate.png          the west gate from the Foundry road: the sign, the guards, the T-wall
## (docs/LEVELING.md; the map with the regions is build_leveling_doc.gd's hubs_map.png.)
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/hub_shots.gd

const OUT := "res://assets/renders/quests/hubs"
## [file, camera, look-at (Godot), fov, label the people within this many metres of the look-at (0: none)]
const SHOTS := [
	["hub_ashfall_station", Vector3(78, 62, 58), Vector3(-6, 0, 0), 55.0, 0.0],
	["hub_breakers_yard_aerial", Vector3(-196, 52, 28), Vector3(-235, 9, -9), 55.0, 30.0],
	["hub_breakers_yard_gantry", Vector3(-226.5, 11.7, -13.5), Vector3(-246.0, 12.0, -14.0), 70.0, 0.0],
	["hub_breakers_yard_fire", Vector3(-246.5, 13.2, 1.0), Vector3(-224.0, 10.5, -11.0), 70.0, 0.0],
	["hub_waystation_aerial", Vector3(356, 50, -24), Vector3(315, 9, -70), 55.0, 30.0],
	["hub_waystation_inside", Vector3(327.5, 12.6, -73.0), Vector3(309.0, 11.0, -74.0), 70.0, 0.0],
	["hub_waystation_gate", Vector3(276.0, 12.5, -66.0), Vector3(300.0, 11.5, -71.0), 62.0, 0.0],
]

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "hub_shots"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	Guard3D.stand_down = true
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.5)
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var player: Node3D = _scene.get_node("TestPlayer3D")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var env := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	for s: Array in SHOTS:
		var labels: Array[Node] = []
		if float(s[4]) > 0.0:
			for n in _scene.get_node("Npcs").get_children():
				if n is Node3D and String(n.get("display_name")) != "" and (n as Node3D).global_position.distance_to(s[2]) < float(s[4]):
					var l := Label3D.new()
					l.text = String(n.get("display_name"))
					l.font_size = 160
					l.outline_size = 36
					l.pixel_size = 0.01
					l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					l.no_depth_test = true
					l.modulate = Color(0.75, 0.9, 1.0) if n is Guard3D else Color(1, 0.88, 0.35)
					_scene.add_child(l)
					l.global_position = (n as Node3D).global_position + Vector3.UP * 3.0
					labels.append(l)
		# the player just behind the camera, out of shot: the PerfManager wakes the people there and picks its
		# shadow-casting lamps round them, as in play
		var back := (s[1] as Vector3) + ((s[1] as Vector3) - (s[2] as Vector3)).normalized() * 3.0
		player.global_position = back
		await create_timer(1.2).timeout
		var aerial := float(s[4]) > 0.0 or String(s[0]) == "hub_ashfall_station"
		var fog: bool = env.fog_enabled
		env.fog_enabled = fog and not aerial
		await _shot(OUT.path_join(String(s[0]) + ".png"), s[1], s[2], s[3])
		env.fog_enabled = fog
		for l in labels:
			l.queue_free()
	Guard3D.stand_down = false
	quit()


func _shot(path: String, from: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.far = 2000.0
	_scene.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	for i in 90:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[hub_shots] ", path)
	cam.queue_free()
