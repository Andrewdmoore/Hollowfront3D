extends SceneTree
## Outpost-42 open and alive (docs/OUTPOST42.md "Open city", "A living city"), HUD on, to
## assets/renders/outpost42/living_city/:
##   busy_street.png   a street at midday: the crowd, chatter groups, the open shops' signs
##   open_shop.png     one of the newly opened shops: its front, counter, shelves, keeper
##   chatter.png       a chatter group, close: talking, their speech bubbles
##   event.png         an ambient event (the street musician, a bubble, the tip prompt)
##   event_glitch.png  a holo-ad glitching over the street
##   arcade_miner.png / arcade_runner.png / arcade_defense.png   the three cabinet games, mid-play
##   holo_cards.png    a hand of holo-cards against the dealer
##   drone_race.png    the drones racing over the Concourse, the betting terminal
##   odd_jobs.png      the odd-jobs board
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/o42_life_shots.gd [-- <shot> ...]

const OUT := "res://assets/renders/outpost42/living_city/"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _city: Outpost42City
var _player: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "o42_life_shots", "operator", true, 900.0):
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
	StationClock.pin(13.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var want := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	var shots := ["busy_street", "open_shop", "chatter", "event", "event_glitch", "arcade_miner", "arcade_runner", "arcade_defense",
		"holo_cards", "drone_race", "odd_jobs"]
	for n: String in shots:
		if not want.is_empty() and not n in want:
			continue
		await _shot(n)
	quit()


func _life() -> O42Life:
	return _city.get_node("O42Life")


func _spot(k: String, i := 0) -> Vector3:
	var l: Array = _life().spots.get(k, [])
	return l[mini(i, l.size() - 1)] if not l.is_empty() else Vector3.ZERO


func _shot(n: String) -> void:
	_close_ui()
	ArcadeWindow.instance().close()
	HoloCardsWindow.instance().close()
	JobsWindow.instance().close()
	match n:
		"busy_street":
			var at := _spot("CommerceRing", 1)
			await _game([at + Vector3(9.0, 0.0, 3.0), at], 6.0)
			for i in 240:
				await process_frame
		"open_shop":
			var d := ""
			for m in _city.marker_names("Door_"):
				var pr := _city.marker_props(m)		# (a boulevard stall: room behind the player for the camera)
				if String(pr.get("vendor", "")).begins_with("NPC_Shopkeeper_O") and String(pr.get("front", "")) == "spoke":
					d = m
					break
			await _game(_front(d, 5.5, 0.5), 3.5)
		"chatter":
			var at := _spot("LeisureDeck", 0)
			await _game([at + Vector3(3.5, 0.0, 1.5), at], 3.0)
			_life()._voice_t = 999.0
			for i in 300:
				await process_frame
				if _life().active_groups().any(func(g: Dictionary) -> bool: return String(g.last) != ""):
					break
			for i in 20:
				await process_frame
		"event", "event_glitch":
			var at := _spot("CommerceRing", 2 if n == "event" else 1)
			await _game([at + Vector3(6.0, 0.0, 2.0), at], 4.0)
			_life().end_event()
			for key: String in _life().groups.keys():		# (the spots free for it)
				_life()._release(key)
			_life().start_event("busker" if n == "event" else "glitch", _city.to_local(_player.global_position))
			# stand ~7 m off it, facing it (a quick step: the event's only seconds long)
			var ev_at := _city.to_global(_life().event.get("at", at))
			var dv := (ev_at - _player.global_position) * Vector3(1, 0, 1)
			if dv.length() > 8.0:
				var stand := ev_at - dv.normalized() * 7.0
				var hit := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
					stand + Vector3.UP * 1.5, stand + Vector3.DOWN * 3.0, 1, [(_player as CollisionObject3D).get_rid()]))
				_player.global_position = (hit.position as Vector3) + Vector3.UP * 0.05 if not hit.is_empty() else stand
			var yaw := atan2(-dv.x, -dv.z)
			_player.rotation.y = yaw
			var pivot := _player.get("_pivot") as Node3D
			if pivot:
				pivot.global_rotation.y = yaw
				pivot.rotation.x = 0.22 if n == "event_glitch" else -0.12		# (the ad's up over the street)
			for i2 in (420 if n == "event" else 120):	# (the busker's first song line comes a few seconds in)
				await process_frame
			print("[o42_life_shots] %s: %s, %.1f m off" % [n, _life().event.get("kind", "(none)"), ev_at.distance_to(_player.global_position)])
		"arcade_miner", "arcade_runner", "arcade_defense":
			await _game(_front("Door_GambitLounge", 6.0), 3.0)
			var g := {"arcade_miner": "ASTEROID MINER", "arcade_runner": "VOID RUNNER", "arcade_defense": "DRONE DEFENSE"}[n] as String
			var w := ArcadeWindow.instance()
			w.open(g)
			w.keys_override = {"right": true, "action": true}
			for i in 150:
				await process_frame
				w.keys_override = {"left": (i / 20) % 2 == 0, "right": (i / 20) % 2 == 1, "action": i % 25 == 0}
			w.keys_override = {}
		"holo_cards":
			await _game(_front("Door_GambitLounge", 6.0), 3.0)
			QuestLog.instance().credits = maxi(QuestLog.instance().credits, 200)
			var w := HoloCardsWindow.instance()
			w.open("HoloCard_Table_2")
			w.deal(10, 23)
		"drone_race":
			var race: DroneRace = _city.get_node("DroneRace")
			var t := _city.to_local(race.terminal.global_position)
			await _game([t + (t - race.center).normalized() * 5.0, race.center + Vector3.UP * 6.0], 5.0)
			race.start_race(5)
			for i in 150:
				await process_frame
		"odd_jobs":
			var xf: Transform3D = _city.markers["NoticeBoard_N"].xform
			await _game([xf.origin - xf.basis.z * 2.5, xf.origin + Vector3.UP * 1.2], 2.0)
			JobsWindow.instance().open()
	await _save(n)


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
	# the camera pushed into the player's head by something behind them: try the target's other sides
	if arm and pull > 0.0 and arm.get_hit_length() < pull * 0.6 and s.size() == 2 and int(s.size()) < 3:
		var target: Vector3 = s[1]
		var off: Vector3 = (s[0] as Vector3) - target
		for k in [2, 1, 3]:
			var o2 := off.rotated(Vector3.UP, PI * 0.5 * k)
			await _game([target + o2, target, "retry"], pull, hide_hud)
			if arm.get_hit_length() >= pull * 0.6:
				break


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
	print("[o42_life_shots] ", path)
	var cam := _scene.get_node_or_null("ShotCam")
	if cam:
		cam.free()


func _close_ui() -> void:
	var zm := ZoneMap.find(self)
	if zm and zm.is_open():
		zm.close()
	for m in get_nodes_in_group(&"tram_map"):
		m.free()
