extends SceneTree
## Ashfall Station's people where they live (outpost_test.tscn, the game's light), for review:
##   guard_salute.png        Sergeant Rourke at the east gate saluting as you walk up
##   guard_patrol_wall.png   a patrol on the east wall's walkway, carbine at low ready
##   guard_gate_defence.png  the east gate's guards shooting a drone that came too close (tracers)
##   guard_booth.png         the north gate's post: the gate guard and the booth's
##   pip_pool.png / pip_pool_night.png   Pip at his glowing pool, rod out, the lure in the water
##   kassius_rig_day.png     Kassius at his signal rig in the SW canyon, the instrument on his back
##   kassius_stage_night.png Kassius playing the Last Light's band corner, the amp beside him
##   sol_shop.png            Trader Sol's shop window open (Buy tab), the bags beside it
##   sol_shop_sell.png       the Sell tab
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/people_shots.gd [-- <out_dir>]
## (default assets/renders/station_v2/people). The guards' and the others' turnarounds: tools/npc_renders.gd.

const OUT := "res://assets/renders/station_v2/people"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _player: CharacterBody3D
var _sun: DayNightCycle
var _spawner: NpcSpawner
var _out := OUT


func _initialize() -> void:
	if not TestEnv.start(self, "people_shots"):
		return
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else OUT
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_player = _scene.get_node("TestPlayer3D")
	_sun = _scene.get_node("Sun")
	_spawner = _scene.get_node("Npcs")
	_sun.paused = true
	_sun.set_hour(15.0)
	_hud(false)

	# the salute: you walk up to the sergeant at the east gate
	var sgt := _npc("Guard_East_Gate") as Guard3D
	var fr := -sgt.global_basis.z
	_put(sgt.global_position + fr * 6.0)
	await _frames(20)
	_put(sgt.global_position + fr * 3.0)
	for i in 30:
		await physics_frame
	await _shot("guard_salute", sgt.global_position + fr * 3.6 + fr.cross(Vector3.UP) * 1.6 + Vector3.UP * 1.9, sgt.global_position + Vector3.UP * 1.3, 50.0, 0)

	# the wall patrol
	var pat := _npc("Guard_Patrol_East") as Guard3D
	_put(Vector3(-3, 0.1, -3))
	await _frames(90)
	await _shot("guard_patrol_wall", pat.global_position + Vector3(-5.5, 1.2, 3.5), pat.global_position + Vector3.UP * 1.1, 50.0, 0)

	# the north gate's post: the gate guard and the one in the booth
	var ng := _npc("Guard_North_Gate")
	var nb := _npc("Guard_North_Booth")
	var mid := (ng.global_position + nb.global_position) * 0.5
	await _shot("guard_booth", mid + Vector3(-1.5, 2.0, 6.5), mid + Vector3.UP * 1.0, 55.0, 0)

	# the gate defence: a drone just outside the east gate
	var e := EnemySpawnPoint.create_enemy("sentry_drone")
	e.level = 1
	e.position = _ground(Vector3(40, 0, 6.5))
	_scene.get_node("Enemies").add_child(e)
	e.max_health = 1e5
	e.health = e.max_health
	var shots := 0
	for i in 400:
		await physics_frame
		var now := sgt.shots_fired + pat.shots_fired
		if now > shots and now >= 2:
			break
		shots = now
	await _shot("guard_gate_defence", sgt.global_position + Vector3(-3.5, 1.4, -2.2), Vector3(38.0, 1.0, 6.5), 58.0, 0, 1)
	e.queue_free()
	await _frames(120)

	# Pip at his pool, by day and by night
	var pip := _npc("NPC_Pip")
	var to_pool := -pip.global_basis.z
	var side := to_pool.cross(Vector3.UP)
	for hour in [15.0, 22.0]:
		_sun.set_hour(hour)
		_put(Vector3(-3, 0.1, -3))
		await _frames(10)
		await _shot("pip_pool" + ("" if hour < 20.0 else "_night"), pip.global_position + to_pool * 1.6 + side * 3.4 + Vector3.UP * 1.8,
			pip.global_position + to_pool * 1.0 + Vector3.UP * 0.9, 58.0, 0)

	# Kassius by day at his rig, by night on the stage
	_sun.set_hour(12.0)
	await _frames(5)
	var kd := _npc("NPC_Kassius_Day")
	var kf := -kd.global_basis.z
	_put(kd.global_position + kf * 2.5 + Vector3.UP * 0.3)
	await _frames(30)
	await _shot("kassius_rig_day", kd.global_position + kf * 3.4 + kf.cross(Vector3.UP) * 1.4 + Vector3.UP * 1.7, kd.global_position + Vector3.UP * 1.2, 50.0, 0)
	_sun.set_hour(22.0)
	await _frames(5)
	var kn := _npc("NPC_Kassius_Night")
	var nf := -kn.global_basis.z
	_put(kn.global_position + nf * 4.0)
	await _frames(20)
	await _shot("kassius_stage_night", kn.global_position + nf * 3.2 + nf.cross(Vector3.UP) * -1.0 + Vector3.UP * 1.6, kn.global_position + Vector3.UP * 1.1, 52.0, 0)

	# Trader Sol's shop
	_sun.set_hour(15.0)
	var sol := _npc("NPC_Vendor")
	var sf := -sol.global_basis.z
	_put(sol.global_position + sf * 1.8)
	(_player.get_node("CameraPivot") as Node3D).global_rotation.y = atan2(sf.x, sf.z)
	await _frames(10)
	_hud(true)
	QuestLog.instance().grant(0.0, 420)
	var shop: ShopWindow = _scene.get_node("ShopWindow")
	var box = _scene.get_node("DialogueBox")
	sol.interact()
	await _frames(4)
	if not shop.is_open() and box.is_open():
		box._open_shop()
	await _frames(4)
	var v := shop.vendor
	if v:
		for n in ["Field Medkit", "Ration Pack", "Glow Lure"]:
			for i in v.stock.size():
				if (v.stock[i].item as Item).item_name == n:
					v.buy(i)
					break
		shop.show_tab("buy")
	await _shot("sol_shop", Vector3.INF, Vector3.ZERO, 0.0, 0)
	shop.show_tab("sell")
	await _shot("sol_shop_sell", Vector3.INF, Vector3.ZERO, 0.0, 0)
	print("[people] -> ", _out)
	QuestLog.instance().reset()
	quit()


func _npc(id: String) -> Npc3D:
	return _spawner.spawned.get(id) as Npc3D


func _put(p: Vector3) -> void:
	_player.global_position = _ground(p) + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO


func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 30.0, 1)
	q.exclude = [_player.get_rid()]
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else at


func _hud(on: bool) -> void:
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = on


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Renders from `from` looking at `at` (Vector3.INF: the player's own camera, HUD and all); `hide_player`: 0 keeps him.
func _shot(name: String, from: Vector3, at: Vector3, fov: float, _hide_player := 0, settle := 40) -> void:
	var cam: Camera3D = null
	if from != Vector3.INF:
		cam = Camera3D.new()
		cam.fov = fov
		cam.near = 0.05
		cam.far = 2000.0
		_scene.add_child(cam)
		cam.global_position = from
		cam.look_at(at)
		cam.current = true
	for i in settle:
		await process_frame
	for i in 2:
		await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[people] ", path)
	if cam:
		cam.queue_free()
		(_player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D).current = true
