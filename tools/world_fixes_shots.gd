extends SceneTree
## World-fix screenshots (windowed), before / after: godot --path . --resolution 1920x1080 -s res://tools/world_fixes_shots.gd -- <dir> <tag>
##   <tag>_kassius_seam[_wide].png   the canyon floor by Kassius' rig against the local terrain's edge (the hole)
##   <tag>_relay_drift[_low].png     the Old Relay Station's sand drift (and low, at its edge: the tent)
##   <tag>_pump_pad.png              the Pump Station's sand pad
##   <tag>_leak_<building>.png       the buildings from outside at night (lamps lighting the street through walls)
##   <tag>_ashjaw[_wide].png         where the rare elite Ashjaw spawns (RareSpawn_1)
##   <tag>_secret_cave.png           the secret canyon cave (its cache and echo log)
##   <tag>_lair_ramp.png             the way down into the NW canyon, to Ashjaw's lair
##   <tag>_shuttle_<view>.png        the shuttle on the landing pad (front quarter, side, top, behind)
## Sandboxed (tools/test_env.gd); the enemies and the UI are hidden.

const TestEnv := preload("res://tools/test_env.gd")

## the buildings shot from outside at night: [interior area, which side (its box's local axis, sign)]
const LEAKS := [["Interior_Building_A", Vector3(1, 0, 0)], ["Interior_Building_B", Vector3(1, 0, 0)], ["Interior_LastLight", Vector3(0, 0, 1)],
	["Interior_Hub", Vector3(1, 0, 0)], ["Interior_Zone_RelayStation", Vector3(1, 0, 0)], ["Interior_Zone_WorkersBlock", Vector3(1, 0, 0)],
	["Interior_Zone_QuarantineClinic", Vector3(1, 0, 0)], ["Interior_Zone_PumpStation", Vector3(1, 0, 0)]]

var _scene: Node3D
var _cam: Camera3D
var _space: PhysicsDirectSpaceState3D
var _player: CharacterBody3D


func _initialize() -> void:
	if not TestEnv.start(self, "world_fixes_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/world_fixes", a[1] if a.size() > 1 else "shot")


func _ground(x: float, z: float, top := 150.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, top, z), Vector3(x, -80.0, z), 1)
	q.exclude = [_player.get_rid()]
	var hit := _space.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3(x, 0.0, z)


func _shot(dir: String, name: String, from: Vector3, at: Vector3) -> void:
	_player.global_position = from + Vector3(0, 40, 0)        # (out of the way, over the camera)
	_player.velocity = Vector3.ZERO
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	_cam.current = true
	for i in 8:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := dir.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[world_fixes] ", path.get_file())


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	_player = _scene.get_node("TestPlayer3D")
	_player.set_physics_process(false)
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	for ui in _scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in _scene.get_node("Enemies").get_children():
		n.queue_free()
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_scene.add_child(_cam)
	_space = _scene.get_world_3d().direct_space_state
	sun.set_hour(13.0)
	sun.refresh()
	for i in 30:
		await physics_frame
	var t := tag + "_"
	# Kassius' rig: the canyon floor against the local terrain's edge (x = -200)
	await _shot(dir, t + "kassius_seam", Vector3(-208.0, -2.6, 124.0), Vector3(-199.0, -1.5, 130.0))
	await _shot(dir, t + "kassius_seam_wide", Vector3(-186.0, 14.0, 150.0), Vector3(-206.0, -3.0, 126.0))
	# the Old Relay Station's drift
	var drift := _scene.find_child("Terrain_Drift_RelayStation", true, false) as MeshInstance3D
	if drift:
		var c := drift.global_transform * drift.get_aabb().get_center()
		await _shot(dir, t + "relay_drift", c + Vector3(16.0, 7.0, 12.0), c)
		var low := _ground(-165.0, -95.5)
		await _shot(dir, t + "relay_drift_low", low + Vector3(0.0, 0.5, -3.0), low + Vector3(0.0, 0.4, 3.0))
	var pad := _scene.find_child("Terrain_Pad_PumpStation", true, false) as MeshInstance3D
	if pad:
		var c := pad.global_transform * pad.get_aabb().get_center()
		await _shot(dir, t + "pump_pad", c + Vector3(14.0, 4.0, 10.0), c)
	# Ashjaw's spawn
	var rare := _scene.find_child("RareSpawn_1", true, false) as Node3D
	if rare:
		var p := rare.global_position
		await _shot(dir, t + "ashjaw", p + Vector3(3.0, 1.8, 3.0), p + Vector3(0, 0.6, 0))
		await _shot(dir, t + "ashjaw_wide", p + Vector3(22.0, 16.0, 22.0), p)
	# the secret canyon cave (its cache, echo log and verse stay: Ashjaw moved out) and the way down into the NW canyon
	var cave := _scene.find_child("Secret_CanyonCave", true, false) as Node3D
	if cave:
		var p := cave.global_position
		var k := _scene.find_child("Cache_5", true, false) as Node3D
		var look := k.global_position if k else p
		await _shot(dir, t + "secret_cave", p + (p - look).normalized() * 2.5 + Vector3.UP * 1.4, look + Vector3.UP * 0.2)
	await _shot(dir, t + "lair_ramp", Vector3(-116.0, 5.0, -199.0), Vector3(-121.0, -4.0, -216.0))
	# the shuttle
	var hull := _scene.find_child("Shuttle_Hull", true, false) as MeshInstance3D
	if hull:
		var ab := hull.global_transform * hull.get_aabb()
		var c := ab.get_center()
		var fwd := hull.global_transform.basis.x.normalized()                   # (the nose: Blender +X)
		var side := fwd.cross(Vector3.UP).normalized()
		await _shot(dir, t + "shuttle_front", c + fwd * 9.0 + side * 6.0 + Vector3.UP * 2.0, c)
		await _shot(dir, t + "shuttle_side", c + side * 11.0 + Vector3.UP * 1.0, c)
		await _shot(dir, t + "shuttle_top", c + Vector3.UP * 12.0 + side * 0.5 - fwd * 0.5, c)
		await _shot(dir, t + "shuttle_rear", c - fwd * 10.0 - side * 5.0 + Vector3.UP * 3.0, c)
	# the buildings from outside at night
	sun.set_hour(23.0)
	sun.refresh()
	for i in 30:
		await physics_frame
	var atmo := _scene.get_node("Atmosphere")
	for l: Array in LEAKS:
		var area := atmo.get_node_or_null(String(l[0])) as Area3D
		if area == null:
			continue
		var cs := area.get_child(0) as CollisionShape3D
		var size: Vector3 = (cs.shape as BoxShape3D).size
		var tr := cs.global_transform
		var axis: Vector3 = l[1]
		var out := (tr.basis * axis).normalized()
		var reach := absf(axis.x) * size.x * 0.5 + absf(axis.z) * size.z * 0.5
		var c := tr.origin
		var g := _ground(c.x + out.x * (reach + 9.0), c.z + out.z * (reach + 9.0), c.y + size.y)
		await _shot(dir, t + "leak_" + String(l[0]).trim_prefix("Interior_").to_lower(), g + Vector3.UP * 2.2, Vector3(c.x, g.y + 1.2, c.z))
	quit()
