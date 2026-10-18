extends SceneTree
## The Ashen Reaches' enterable buildings as the game shows them (outpost_test.tscn, afternoon, no HUD):
##   zone_buildings_aerial.png      a high oblique view of the zone with the four buildings (and the secret canyon cave)
##                                  labelled, the paths to them
##   zone_<building>_interior.png   a shot inside each: the Workers' Block common room and stairwell, the Pump Station's
##                                  catwalks over the flooded pit, the Relay Station's consoles, the Clinic's triage ward
##   zone_<building>_exterior.png   each from its path
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/zone_buildings_render.gd [-- <out_dir>]
## (default assets/renders/zone_buildings). Cameras are placed in each building's own frame (its walls' node), in
## Blender-local metres (x right, y back, z up) as tools/blender/zone_buildings.py builds them.

const OUT := "res://assets/renders/zone_buildings"
## building -> [frame node, interior [camera, look-at], exterior [camera, look-at], light hour]
const SHOTS := {
	"workers_block": ["WorkersBlock_Walls", [Vector3(-7.6, -5.2, 1.75), Vector3(-1.0, 2.5, 1.4)], [Vector3(-14.0, -22.0, 3.0), Vector3(0.0, 0.0, 4.0)]],
	"pump_station": ["PumpStation_Walls", [Vector3(-4.6, -7.3, 2.2), Vector3(-1.5, 5.0, -2.6)], [Vector3(-4.0, -30.0, 4.0), Vector3(0.0, 0.0, 5.0)]],
	"relay_station": ["RelayStation_Walls", [Vector3(-1.2, -3.2, 1.7), Vector3(1.5, 3.4, 1.0)], [Vector3(-16.0, -18.0, 3.0), Vector3(-3.0, 2.0, 5.0)]],
	"canyon_cave": ["Terrain_SecretCave_Dome", [Vector3(-1.5, -3.0, 2.0), Vector3(1.5, 3.0, 0.6)], [Vector3(-14.0, 3.5, 2.2), Vector3(0.0, 3.0, 1.2)]],
	"quarantine_clinic": ["QuarantineClinic_Walls", [Vector3(-0.2, 1.2, 1.75), Vector3(-7.5, 2.5, 0.8)], [Vector3(-10.0, -21.0, 2.6), Vector3(0.0, 0.0, 2.5)]],
}
const LABELS := {"POI_WorkersBlock": "Ashwright Workers' Block", "POI_PumpStation": "Pump Station 3", "POI_RelayStation": "Old Relay Station",
	"POI_QuarantineClinic": "Quarantine Clinic", "Secret_CanyonCave": "(secret canyon cave)", "POI_KassiusRig": "Kassius' Rig",
	"POI_MiningRig": "Mining Rig", "POI_Hauler": "Wrecked Hauler", "POI_SensorArray": "Sensor Array"}

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "zone_buildings_render"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else OUT)


func _run(out_dir: String) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var zone := _scene.get_node("Zone") as Node3D
	var player: CharacterBody3D = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	player.global_position = Vector3(0, 40, 0)
	# the aerial, labelled
	var labels: Array[Node] = []
	for key: String in LABELS:
		var n := zone.get_node_or_null(key) as Node3D
		if n == null:
			continue
		var l := Label3D.new()
		l.text = LABELS[key]
		l.font_size = 512
		l.outline_size = 96
		l.pixel_size = 0.02
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.modulate = Color(1, 0.9, 0.3) if key.begins_with("POI_W") or key.begins_with("POI_P") or key.begins_with("POI_R") \
			or key.begins_with("POI_Q") or key.begins_with("Secret") else Color(0.85, 0.9, 1.0)
		l.position = n.position + Vector3.UP * 26.0
		_scene.add_child(l)
		labels.append(l)
	# (the zone's dust haze off for the aerial: the layout, not the weather)
	var env := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var fog := [env.fog_enabled, env.volumetric_fog_enabled]
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	await _shot(out_dir.path_join("zone_buildings_aerial.png"), Vector3(-10, 250, 250), Vector3(-15, 0, -20), 55.0)
	env.fog_enabled = fog[0]
	env.volumetric_fog_enabled = fog[1]
	for l in labels:
		l.queue_free()
	# each building: inside and from its path
	for b: String in SHOTS:
		var spec: Array = SHOTS[b]
		var f := zone.get_node(spec[0]) as Node3D
		var to_world := func(p: Vector3) -> Vector3: return f.transform * Vector3(p.x, p.z, -p.y)
		await _shot(out_dir.path_join("zone_%s_interior.png" % b), to_world.call(spec[1][0]), to_world.call(spec[1][1]), 72.0)
		await _shot(out_dir.path_join("zone_%s_exterior.png" % b), to_world.call(spec[2][0]), to_world.call(spec[2][1]), 60.0)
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
	print("[zone_buildings] ", path)
	cam.queue_free()
