extends SceneTree
## Screenshot sequences of two fights for judging the mob AI by eye: four melee mobs pulling onto the player, and a
## ranged pack (Gun Drones + Cinder Rat Gunners). The camps are cleared (an empty arena by the starter road), the player
## stands still and can't die, an overhead camera watches. Writes FRAMES frames per fight (JPEG, every FRAME_EVERY s)
## and a contact sheet of every SHEET_PICK-th one.
## Run (windowed): godot --path . --resolution 1280x720 -s res://tools/mob_ai_clips.gd -- <dir> <label>
## -> <dir>/<label>_melee_sheet.jpg, <label>_ranged_sheet.jpg, and the frames in <dir>/frames/ (not committed). The
## committed GIF clips are made from those frames:
##   python -c "from PIL import Image; f=[Image.open('frames/L_%02d.jpg' % i).resize((640, 360)).quantize(colors=128)
##     for i in range(24)]; f[0].save('L.gif', save_all=True, append_images=f[1:], duration=250, loop=0)"
## assets/renders/mob_ai/before_* are the AI before the WoW-style rework (2026-10-21), after_* after it.

const SPOT := Vector3(-60, 0, -30)        # open dunes on the navmesh, no camp within 50 m (the before/after clips: -45, -30)
const FRAMES := 24
const FRAME_EVERY := 0.25        # game seconds between frames
const SHEET_COLS := 4
const SHEET_PICK := 3            # every 3rd frame on the sheet (8 tiles)
const MELEE := ["cinder_scavenger", "cinder_scavenger", "skitter", "skitter"]
const RANGED := ["gun_drone", "gun_drone", "cinder_gunner", "cinder_gunner"]

var _scene: Node3D
var _player
var _cam: Camera3D

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "mob_ai_clips"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "res://assets/renders/mob_ai", args[1] if args.size() > 1 else "shot")


func _run(dir: String, label: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir.path_join("frames")))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	_player = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	for camp in get_nodes_in_group(&"enemy_camp"):
		camp.queue_free()
	for e in get_nodes_in_group(&"enemies"):
		e.queue_free()
	await physics_frame
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_scene.add_child(_cam)
	await _fight(dir, label + "_melee", MELEE, 11.0, Vector3(-5.5, 7.5, 6.5))
	await _fight(dir, label + "_ranged", RANGED, 22.0, Vector3(-10.0, 14.0, 12.0))
	quit()


func _fight(dir: String, label: String, types: Array, dist: float, cam_off: Vector3) -> void:
	_teleport(SPOT)
	_player.health = _player.max_health
	var p: Vector3 = _player.global_position
	var mobs: Array = []
	for i in types.size():
		var ang := deg_to_rad(-40.0 + 80.0 * i / maxf(types.size() - 1, 1))     # a loose line in front of the player
		var at := p + Vector3(sin(ang), 0, -cos(ang)) * dist
		var e: EnemyDrone = EnemySpawnPoint.create_enemy(String(types[i]))
		e.name = "Clip_%s_%d" % [types[i], i]
		e.level = 5
		e.position = _ground(at)
		_scene.get_node("Enemies").add_child(e)
		mobs.append(e)
	for i in 10:
		await physics_frame
	for e: EnemyDrone in mobs:
		e.max_health = 50000.0
		e.health = e.max_health
		e._enter_aggro(_player, false)
	_cam.global_position = p + cam_off
	_cam.look_at(p + Vector3(0, 0.5, -dist * 0.4))
	_cam.current = true
	var shots: Array[Image] = []
	for f in FRAMES:
		await create_timer(FRAME_EVERY).timeout
		_player.health = _player.max_health          # watching, not dying
		for i in 2:
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_jpg(ProjectSettings.globalize_path(dir.path_join("frames/%s_%02d.jpg" % [label, f])), 0.85)
		shots.append(img)
	_sheet(shots, ProjectSettings.globalize_path(dir.path_join("%s_sheet.jpg" % label)))
	print("[mob_ai_clips] ", label, ": ", FRAMES, " frames")
	for e in mobs:
		if is_instance_valid(e):
			e.queue_free()
	for c in get_nodes_in_group(&"loot"):
		c.queue_free()
	await physics_frame


func _sheet(shots: Array[Image], path: String) -> void:
	var tiles: Array[Image] = []
	for i in range(0, shots.size(), SHEET_PICK):
		var t := shots[i].duplicate() as Image
		t.resize(t.get_width() / 2, t.get_height() / 2, Image.INTERPOLATE_BILINEAR)
		tiles.append(t)
	var w := tiles[0].get_width()
	var h := tiles[0].get_height()
	var rows := ceili(tiles.size() / float(SHEET_COLS))
	var sheet := Image.create(w * SHEET_COLS, h * rows, false, tiles[0].get_format())
	for i in tiles.size():
		sheet.blit_rect(tiles[i], Rect2i(0, 0, w, h), Vector2i((i % SHEET_COLS) * w, (i / SHEET_COLS) * h))
	sheet.save_jpg(path, 0.85)


func _ground(at: Vector3) -> Vector3:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1, [_player.get_rid()]))
	return hit.position if not hit.is_empty() else at


func _teleport(p: Vector3) -> void:
	_player.global_position = _ground(p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
