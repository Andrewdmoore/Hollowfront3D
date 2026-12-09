extends SceneTree
## Outpost-42's QOL pass in the game (tools/blender/outpost42_qol.py, O42Doors, the maps), HUD on, to
## assets/renders/outpost42/qol/:
##   diner_front.png / diner.png             The Retro Diner: its name over the door; inside, the counter, stools, booths
##   karaoke_front.png / karaoke.png         Starlight Karaoke: the front; inside, the stage, the screen, the booths
##   eventhorizon_front.png / gambit_front.png  the two older venues' entrances, signed
##   storefront.png                          a walk-in shop: counter, shelves, its shopkeeper, the "[F] Talk to" prompt
##   closed.png                              a shuttered front: CLOSED sign, "[F] Try the door" prompt
##   kiosk.png                               a tram stop's directory kiosk
##   map.png                                 the M map from a kiosk: the city, venue / shop / tram icons, the directory
##   minimap.png                             the minimap in the city (the HUD, top right)
##   tram_map.png                            the maglev's map at a terminal
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/o42_qol_shots.gd [-- <shot> ...]

const OUT := "res://assets/renders/outpost42/qol/"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _city: Outpost42City
var _player: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "o42_qol_shots", "operator", true, 900.0):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	_player = _scene.get_node("TestPlayer3D")
	_city = Outpost42City.instance(self)
	await _city.prepare(_city.markers["Spawn_Arrival"].xform.origin)
	_city.enter(_player)
	if _city.ceremony and _city.ceremony.get("running"):
		_city.ceremony.skip()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var want := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	var shots := ["diner_front", "diner", "karaoke_front", "karaoke", "eventhorizon_front", "gambit_front", "storefront", "closed",
		"kiosk", "map", "minimap", "tram_map"]
	for n: String in shots:
		if not want.is_empty() and not n in want:
			continue
		await _shot(n)
	quit()


## A door marker's street spot: `back` m out in front of it, facing it.
func _front(door: String, back: float, side := 0.0) -> Array:
	var xf: Transform3D = _city.markers[door].xform
	var out := -xf.basis.z
	out.y = 0.0
	out = out.normalized()
	var along := Vector3(-out.z, 0.0, out.x)
	return [xf.origin + out * back + along * side, xf.origin + Vector3.UP * 2.0]


func _inside(venue: String, door: String) -> Array:
	var v: Vector3 = (_city.markers[venue].xform as Transform3D).origin
	var d: Vector3 = (_city.markers[door].xform as Transform3D).origin
	var into := (v - d) * Vector3(1, 0, 1)
	return [d + into.normalized() * 0.9 + Vector3.UP * 1.65, v + into.normalized() * 2.0 + Vector3.UP * 1.0]


func _shot(n: String) -> void:
	_close_ui()
	match n:
		"diner_front":
			await _game(_front("Door_RetroDiner", 7.0, 1.0))
		"diner":
			await _free(_inside("Venue_RetroDiner", "Door_RetroDiner"), 74.0)
		"karaoke_front":
			await _game(_front("Door_Karaoke", 7.0, 1.0))
		"karaoke":
			await _free(_inside("Venue_Karaoke", "Door_Karaoke"), 74.0)
		"eventhorizon_front":
			await _game(_front("Door_EventHorizon", 9.0, 2.0))
		"gambit_front":
			await _game(_front("Door_GambitLounge", 9.0, 2.0))
		"storefront":
			var d := _first("storefront", "NPC_Shopkeeper_")
			await _game(_front(d, 2.6), 2.2)
		"closed":
			var d := _first("closed", "", "shop")
			await _game(_front(d, 2.0), 2.0)
		"kiosk":
			var xf: Transform3D = _city.markers["Kiosk_1"].xform
			var f := -xf.basis.z
			await _game([xf.origin + f * 2.2 + Vector3(f.z, 0, -f.x) * 0.6, xf.origin + Vector3.UP * 1.2], 2.0)
		"map":
			var xf: Transform3D = _city.markers["Kiosk_2"].xform
			await _game([xf.origin - xf.basis.z * 1.8, xf.origin + Vector3.UP * 1.2], 0.0, false)
			ZoneMap.find(self).open_directory(_city.to_global(xf.origin))
			await _save(n)
		"minimap":
			await _game(_front("Door_EventHorizon", 14.0, -3.0))
		"tram_map":
			if _city.tram == null:
				return
			var sp: Vector3 = _city.tram.stations[0].pos
			await _settle_at(Vector3(sp.x, 0.0, sp.z))
			_city.tram.open_map("pick", 0)
			await _save(n)
	if n in ["map", "tram_map"]:
		return
	await _save(n)


## The first door marker of `role` (with a vendor named `vendor_prefix`, or a front of kind `front`).
func _first(role: String, vendor_prefix := "", front := "") -> String:
	var names := _city.marker_names("Door_")
	names.sort()
	for d in names:
		var p := _city.marker_props(d)
		if String(p.get("role", "")) != role:
			continue
		if vendor_prefix != "" and not String(p.get("vendor", "")).begins_with(vendor_prefix) and not d.begins_with("Door_ResidentialRing") \
				and not String(p.get("vendor", "")).begins_with("NPC_Vendor_"):
			continue
		if front != "" and String(p.get("front", "")) != front:
			continue
		if role == "storefront" and not d.begins_with("Door_CommerceRing"):
			continue
		return d
	return names[0]


func _settle_at(at: Vector3) -> void:
	_player.global_position = _city.to_global(at) + Vector3.UP * 0.1
	_city.stream(at)
	for i in 600:
		await process_frame
		_city.stream(_city.to_local(_player.global_position))
		if i > 30 and _city.loaded_chunks().size() == _city.chunks.keys().filter(func(k: String) -> bool:
				return _city.chunks[k].state != "out").size():
			break
	await create_timer(1.0).timeout


## The player standing at s[0] (city space, on the floor) facing s[1]; the game's own camera behind them.
func _game(s: Array, pull := 0.0, hide_hud := false) -> void:
	var at: Vector3 = s[0]
	at.y = 0.0
	await _settle_at(at)
	var space := _player.get_world_3d().direct_space_state
	var g := _city.to_global(at)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3.UP * 1.5, g + Vector3.DOWN * 3.0, 1, [(_player as CollisionObject3D).get_rid()]))
	_player.global_position = (hit.position as Vector3) + Vector3.UP * 0.05 if not hit.is_empty() else g
	var d := (_city.to_global(s[1]) - _player.global_position) * Vector3(1, 0, 1)
	var yaw := atan2(-d.x, -d.z)
	_player.rotation.y = yaw
	var pivot := _player.get("_pivot") as Node3D
	if _player.has_method("reset_camera"):
		_player.reset_camera()
	if pivot:
		pivot.global_rotation.y = yaw
		pivot.rotation.x = -0.12
	var arm := _player.get("_arm") as SpringArm3D
	if arm and pull > 0.0:
		arm.spring_length = pull
	for c in _scene.find_children("*", "Camera3D", true, false):
		if _player.is_ancestor_of(c):
			(c as Camera3D).current = true
	for i in 45:
		await process_frame


## A free camera at s[0] looking at s[1] (city space), the player out of the way behind it.
func _free(s: Array, fov: float) -> void:
	await _settle_at(s[0] - Vector3.UP * 1.65)
	_player.global_position = _city.to_global(s[0] - Vector3.UP * 1.65) - (_city.to_global(s[1]) - _city.to_global(s[0])).normalized() * 1.2 * Vector3(1, 0, 1)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.05
	cam.far = Outpost42City.CAMERA_FAR
	cam.name = "ShotCam"
	_scene.add_child(cam)
	cam.global_position = _city.to_global(s[0])
	cam.look_at(_city.to_global(s[1]))
	cam.current = true
	for i in 45:
		await process_frame


func _save(n: String) -> void:
	for i in 30:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := OUT + n + ".png"
	root.get_texture().get_image().save_png(path)
	print("[o42_qol_shots] ", path)
	var cam := _scene.get_node_or_null("ShotCam")
	if cam:
		cam.free()


func _close_ui() -> void:
	var zm := ZoneMap.find(self)
	if zm and zm.is_open():
		zm.close()
	for m in get_nodes_in_group(&"tram_map"):
		m.free()
