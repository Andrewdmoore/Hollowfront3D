extends SceneTree
## Ashfall Station v2 as the game shows it (outpost_test.tscn, no HUD), for review:
##   station_aerial.png / station_aerial_night.png   a high oblique view of the walled town, the places labelled
##   station_plaza.png / station_plaza_night.png     the plaza at eye height: the drill monument, the Main Hall's
##                                                   balcony, the Wanted Board, the lamps
##   station_<place>.png                             inside each building (the Concourse, the Command Post, the Trade
##                                                   Deck, the Drill Hall, the Med Bay, The Last Light by night with
##                                                   Kassius on the band corner), the balcony's view over the plaza, the
##                                                   training yard, Pip's pool, the mine shaft, the east gate
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/station_v2_render.gd [-- <out_dir>]
## (default assets/renders/station_v2). Cameras are in Blender metres (x east, y north, z up), as tools/blender/station_v2.py.

const OUT := "res://assets/renders/station_v2"
## name -> [camera, look-at (Blender), fov, hour]
const SHOTS := {
	"plaza": [Vector3(9.0, -8.2, 1.7), Vector3(-8.0, 6.0, 3.2), 70.0, 15.0],
	"plaza_night": [Vector3(9.0, -8.2, 1.7), Vector3(-8.0, 6.0, 3.2), 70.0, 22.0],
	"concourse": [Vector3(-4.2, 13.2, 1.75), Vector3(-19.0, 22.5, 1.2), 74.0, 15.0],
	"command_post": [Vector3(-4.2, 13.2, 6.25), Vector3(-16.0, 22.8, 5.4), 74.0, 15.0],
	"balcony_view": [Vector3(-21.5, 10.6, 6.3), Vector3(2.0, -6.0, 1.0), 70.0, 15.0],
	"trade_deck": [Vector3(-17.4, -7.4, 1.8), Vector3(-29.5, 1.5, 1.0), 72.0, 15.0],
	"drill_hall": [Vector3(-9.8, -16.8, 1.75), Vector3(-19.5, -25.5, 0.9), 74.0, 15.0],
	"training_yard": [Vector3(7.2, -13.6, 2.4), Vector3(-4.0, -26.0, 0.6), 70.0, 15.0],
	"med_bay": [Vector3(-30.8, 13.6, 1.75), Vector3(-36.4, 19.2, 0.8), 74.0, 15.0],
	"pips_pool": [Vector3(-25.2, 15.2, 2.1), Vector3(-28.8, 23.4, 0.6), 66.0, 15.0],
	"pips_pool_night": [Vector3(-25.2, 15.2, 2.1), Vector3(-28.8, 23.4, 0.6), 66.0, 22.0],
	"mine_shaft": [Vector3(17.5, 15.5, 2.3), Vector3(25.0, 22.5, 1.4), 66.0, 15.0],
	"east_gate": [Vector3(48.0, -8.5, 2.2), Vector3(28.0, -6.0, 3.0), 62.0, 15.0],
}
const LABELS := {"MainHall_Roof": "Main Hall", "TradeDeck_Roof": "Trade Deck", "DrillHall_Roof": "Drill Hall", "MedBay_Roof": "Med Bay",
	"LastLight_Floor": "The Last Light", "Pool_Water": "Pip's Pool", "MineShaft_Collar": "Mine Shaft", "LandingPad_Slab": "Landing Pad",
	"Plaza_Paving": "Plaza", "Gate_East_Lintel": "East Gate", "Gate_North_Lintel": "North Gate", "Gate_West_Lintel": "West Gate"}

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "station_v2_render"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else OUT)


static func _b2g(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


func _run(out_dir: String) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var outpost := _scene.get_node("Outpost") as Node3D
	var player: CharacterBody3D = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	player.global_position = Vector3(0, 60, 0)
	player.set_physics_process(false)
	# the aerials, labelled, without the dust haze (the layout, not the weather)
	var labels: Array[Node] = []
	for key: String in LABELS:
		var n := outpost.find_child(key, true, false) as Node3D
		if n == null:
			continue
		var box := (n.global_transform * (n as MeshInstance3D).get_aabb()) if n is MeshInstance3D else AABB(n.global_position, Vector3.ZERO)
		var l := Label3D.new()
		l.text = LABELS[key]
		l.font_size = 256
		l.outline_size = 48
		l.pixel_size = 0.012
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.modulate = Color(1, 0.9, 0.3)
		l.position = box.get_center() + Vector3.UP * (box.size.y * 0.5 + 6.0)
		_scene.add_child(l)
		labels.append(l)
	var env := (_scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var fog := [env.fog_enabled, env.volumetric_fog_enabled]
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	for hour: float in [15.0, 22.0]:
		sun.set_hour(hour)
		await _shot(out_dir.path_join("station_aerial%s.png" % ("" if hour < 20.0 else "_night")), _b2g(Vector3(34.0, -64.0, 50.0)), _b2g(Vector3(-6.0, 0.0, 0.0)), 52.0)
	env.fog_enabled = fog[0]
	env.volumetric_fog_enabled = fog[1]
	for l in labels:
		l.queue_free()
	for shot: String in SHOTS:
		var spec: Array = SHOTS[shot]
		sun.set_hour(spec[3])
		await _shot(out_dir.path_join("station_%s.png" % shot), _b2g(spec[0]), _b2g(spec[1]), spec[2])
	# The Last Light by night: Kassius on the band corner, seen across the hall from the far side of the round bar
	sun.set_hour(22.0)
	var stage := outpost.find_child("LastLight_Stage_PerformerSpot", true, false) as Node3D
	var floor_mi := outpost.find_child("LastLight_Floor", true, false) as MeshInstance3D
	var centre := floor_mi.global_position
	var across := (centre - stage.global_position) * Vector3(1, 0, 1)
	var cam_at := centre + across.normalized() * 3.6 + Vector3.UP * 1.65
	await _shot(out_dir.path_join("station_last_light.png"), cam_at, stage.global_position + Vector3.UP * 1.0, 70.0)
	quit()


func _shot(path: String, from: Vector3, at: Vector3, fov: float) -> void:
	var cam := Camera3D.new()
	cam.fov = fov
	cam.far = 2000.0
	cam.near = 0.05
	_scene.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.current = true
	for i in 60:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[station_v2] ", path)
	cam.queue_free()
