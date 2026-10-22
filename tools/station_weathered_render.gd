extends SceneTree
## Before / after shots for the weathering pass on Ashfall Station (outpost_test.tscn, no HUD), always from the same
## cameras so a pair compares one to one:
##   <prefix>_plaza_day / _plaza_night       the plaza at eye height (the monument, the Main Hall, the market shelter)
##   <prefix>_market_day / _market_night     the market shelter in front of the Trade Deck
##   <prefix>_gate_east / _gate_east_outside the main gate from the street and from the Reaches road
##   <prefix>_gate_north / _gate_west        the north and west streets at street level, looking out at their gates
##   <prefix>_landing_pad_day / _night       the pad and the shuttle
##   <prefix>_street_night                   the east street by night, from the gate towards the plaza
##   <prefix>_aerial                         a high oblique view of the whole town
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/station_weathered_render.gd -- <before|after> [<out_dir>]
## (default out_dir assets/renders/station_v2/weathered). Cameras are in Blender metres (x east, y north, z up).

const OUT := "res://assets/renders/station_v2/weathered"
## name -> [camera, look-at (Blender), fov, hour]
const SHOTS := {
	"plaza_day": [Vector3(9.0, -8.2, 1.7), Vector3(-8.0, 6.0, 3.2), 70.0, 15.0],
	"plaza_night": [Vector3(9.0, -8.2, 1.7), Vector3(-8.0, 6.0, 3.2), 70.0, 22.0],
	"market_day": [Vector3(-6.5, -6.0, 1.7), Vector3(-18.0, -1.2, 1.5), 72.0, 15.0],
	"market_night": [Vector3(-6.5, -6.0, 1.7), Vector3(-18.0, -1.2, 1.5), 72.0, 22.0],
	"gate_east": [Vector3(13.0, -5.0, 1.7), Vector3(31.0, -7.0, 2.4), 66.0, 15.0],
	"gate_east_outside": [Vector3(48.0, -8.5, 2.2), Vector3(28.0, -6.0, 3.0), 62.0, 15.0],
	"gate_north": [Vector3(2.5, 11.0, 1.7), Vector3(2.5, 28.0, 2.6), 68.0, 15.0],
	"gate_west": [Vector3(-19.0, 7.0, 1.7), Vector3(-40.0, 8.0, 2.2), 68.0, 15.0],
	"landing_pad_day": [Vector3(5.5, -9.0, 2.2), Vector3(17.5, -17.5, 1.4), 70.0, 15.0],
	"landing_pad_night": [Vector3(5.5, -9.0, 2.2), Vector3(17.5, -17.5, 1.4), 70.0, 22.0],
	"street_night": [Vector3(25.0, -6.0, 1.7), Vector3(4.0, -3.0, 2.0), 70.0, 22.0],
	"aerial": [Vector3(34.0, -64.0, 50.0), Vector3(-6.0, 0.0, 0.0), 52.0, 15.0],
}

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "station_weathered_render"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "after", args[1] if args.size() > 1 else OUT)


static func _b2g(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


func _run(prefix: String, out_dir: String) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var player: CharacterBody3D = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	player.global_position = Vector3(0, 60, 0)
	player.set_physics_process(false)
	for shot: String in SHOTS:
		var spec: Array = SHOTS[shot]
		sun.set_hour(spec[3])
		await _shot(out_dir.path_join("%s_%s.png" % [prefix, shot]), _b2g(spec[0]), _b2g(spec[1]), spec[2])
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
	print("[weathered] ", path)
	cam.queue_free()
