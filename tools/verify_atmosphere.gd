extends SceneTree
## Atmosphere checks + screenshots for outpost_test.tscn.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/verify_atmosphere.gd [-- <shot_dir>]

var _shot_dir := ""
var _ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_atmosphere"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var atmo: Atmosphere = scene.get_node("Atmosphere")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	sun.paused = true

	# ---- what got built
	var count := func(prefix: String) -> int:
		return atmo.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with(prefix)).size()
	var flick := scene.find_children("Light_*", "Light3D", true, false).filter(func(l: Node) -> bool: return l.has_meta("flicker"))
	print("[atmo] interiors=%d ash_blockers=%d ash=%d particles dust_emitters=%d smoke_columns=%d campfire=%s flicker_lights=%d pulsing_meshes=%d" % [
		count.call("Interior_"), count.call("AshBlock_"), atmo.ash.amount, count.call("DustWisps_"), count.call("Smoke_"),
		atmo.has_node("CampfireFlames") and atmo.has_node("CampfireEmbers"), flick.size(), atmo._pulsing.size()])
	var audio := atmo.get_node("Audio")
	print("[atmo] audio players: %s" % ", ".join(audio.get_children().map(func(c: Node) -> String:
		return "%s(%s)" % [c.name, "stream" if c.stream else "no file"])))
	# station: 4 foundry stacks, 10 flickering lights; Ashen Reaches zone: 3 more smoke sources, 15 beacon lights + the
	# hacked Supply Camp beacon, Worker Camp lantern and Kassius' rig lamp; dust is a pool that follows the player
	# + corridor D, The Last Light and the Underdeep cave: 3 more interiors, 2 haze volumes and the hub fan; the Ashen
	# Reaches buildings (Workers' Block, Pump Station + its hidden room, Relay Station, Quarantine Clinic) and the secret
	# canyon cave: 6 more (ZONE_INTERIORS); the weathered station: 5 more flickering lamps (Atmosphere.STATION_FLICKER);
	# the field hubs (Breaker's Yard, Waystation Four): 2 more smoke columns, their fires and lanterns flicker, and the
	# roads out to them carry 4 more beacon lights
	_check(count.call("Interior_") == 16 and count.call("Smoke_") == 9 and count.call("DustWisps_") == Atmosphere.DUST_POOL
			and flick.size() == 41 and count.call("CantinaHaze_") == 2 and atmo._cantina_fan != null, "all effects built")

	# ---- light leaks: walls stop light (outpost_import.gd): every light inside an interior area is built to cast
	# shadows (and its spots reach no further than INTERIOR_SPOT_RANGE), and so is every outside light whose range
	# reaches into one (the PerfManager's shadow budget keeps those shadows near the player: checked at night below)
	var rooms := []
	for area: Node in atmo.get_children():
		if area is Area3D and String(area.name).begins_with("Interior_") and area.get_child(0) is CollisionShape3D \
				and (area.get_child(0) as CollisionShape3D).shape is BoxShape3D:
			var cs := area.get_child(0) as CollisionShape3D
			rooms.append([cs.global_transform, (cs.shape as BoxShape3D).size * 0.5])
	var leaks := PackedStringArray()
	var lights := 0
	for l: Light3D in scene.find_children("*", "Light3D", true, false):
		if l is DirectionalLight3D or l == atmo._player_light:
			continue
		lights += 1
		var reach: float = l.omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range
		var inside := false
		var near := false
		for r: Array in rooms:
			var lp: Vector3 = (r[0] as Transform3D).affine_inverse() * l.global_position
			var half: Vector3 = r[1]
			var out := Vector3(maxf(absf(lp.x) - half.x, 0), maxf(absf(lp.y) - half.y, 0), maxf(absf(lp.z) - half.z, 0)).length()
			inside = inside or out == 0.0
			near = near or out < reach
		if (inside or near) and not bool(l.get_meta(&"casts", l.shadow_enabled)):
			leaks.append("%s (%s, range %.1f m)" % [l.name, "inside" if inside else "reaches in", reach])
		elif inside and l is SpotLight3D and reach > 8.01:
			leaks.append("%s (inside, spot range %.1f m)" % [l.name, reach])
	print("[atmo] lights: %d, leaking through walls: %s" % [lights, leaks])
	_check(leaks.is_empty(), "no light through walls: the lights in and reaching into the interiors cast shadows (%d of %d)" % [leaks.size(), lights])

	# ---- ash: outside the walls vs inside the walls vs indoors
	sun.set_hour(12.0)
	var samples := {}
	# (Godot XZ; the station's rooms: tools/blender/station_v2.py, Blender (x, y) = Godot (x, -z))
	for spot in [["outside gate", Vector3(40, 0.6, 8)], ["inside walls", Vector3(18, 0.3, 14)], ["concourse", Vector3(-13, 0.3, -18)],
			["trade deck", Vector3(-26, 0.3, 3)], ["drill hall", Vector3(-15, 0.3, 21)], ["back outside", Vector3(18, 0.3, 14)]]:
		player.global_position = spot[1]
		player.velocity = Vector3.ZERO
		for i in 90:
			await physics_frame
		samples[spot[0]] = atmo.ash.amount_ratio
		print("[ash] %-14s amount_ratio=%.2f indoor_blend=%.2f wind_db=%.1f hum_db=%.1f" % [spot[0], atmo.ash.amount_ratio,
			atmo.indoor_blend, atmo._wind_player.volume_db, atmo._hum_player.volume_db])
	_check(samples["outside gate"] > samples["inside walls"] and samples["inside walls"] > 0.0, "ash denser outside the walls")
	_check(samples["concourse"] == 0.0 and samples["trade deck"] == 0.0 and samples["drill hall"] == 0.0, "no ash emitted indoors")
	_check(samples["back outside"] > 0.0, "ash resumes outdoors")

	# ---- flicker / pulse at night
	sun.set_hour(22.0)
	for i in 120:
		await process_frame
	for light_name in ["Light_Campfire", "Light_RoadBeacon_03", "Light_MineShaft_Warning_01"]:
		var l := scene.find_child(light_name, true, false) as Light3D
		var lo := INF
		var hi := -INF
		for i in 90:
			await process_frame
			lo = minf(lo, l.light_energy)
			hi = maxf(hi, l.light_energy)
		print("[flicker] %-28s energy %.2f .. %.2f (on_energy %.2f)" % [light_name, lo, hi, float(l.get_meta("on_energy"))])
		_check(hi - lo > 0.05 * float(l.get_meta("on_energy")) and lo > 0.0, light_name + " flickers")

	# ---- the shadow budget never opens a leak: at night, in the rooms and outdoors by the walls, every lit light
	# stopped by walls that would leak into the player's sight casts its shadow -- another space's light reaching
	# well into the player's room (PerfManager.LEAK_REACH), or, outdoors, an interior's light within PerfManager.WALL_SHADOW (a room's own lamps
	# needn't while the player's in it: they'd leak onto the far side of its walls, out of sight)
	var open := PackedStringArray()
	for spot in [["concourse", Vector3(-13, 0.3, -18)], ["trade deck", Vector3(-26, 0.3, 3)], ["drill hall", Vector3(-15, 0.3, 21)],
			["inside walls", Vector3(18, 0.3, 14)], ["outside gate", Vector3(40, 0.6, 8)]]:
		player.global_position = spot[1]
		player.velocity = Vector3.ZERO
		for i in 30:
			await physics_frame
		var walled := 0
		var here: int = scene.get_node("PerfManager")._room_at(player.global_position)
		for l: Light3D in scene.find_children("*", "Light3D", true, false):
			if l is DirectionalLight3D or not bool(l.get_meta(&"walled", false)) or not l.is_visible_in_tree() or l.light_energy <= 0.0:
				continue
			if l.global_position.distance_to(player.global_position) < l.distance_fade_begin and PerfManager.leaks_to(l, player.global_position, here):
				walled += 1
				if not l.shadow_enabled:
					open.append("%s at the %s" % [l.name, spot[0]])
		print("[atmo] %s at night: %d walled lights that would leak, %d casting shadows" % [spot[0], walled, scene.get_node("PerfManager").shadowed.size()])
	_check(open.is_empty(), "the shadow budget keeps the walled lights' shadows near the player %s" % [open])

	# ---- dusk haze
	sun.set_hour(13.0)
	for i in 400:
		await process_frame
	var day_fog := env.fog_density
	player.global_position = Vector3(40, 0.6, 8)
	for i in 60:
		await physics_frame
	var day_ash := atmo.ash.amount_ratio
	sun.set_hour(19.0)
	for i in 400:
		await process_frame
	print("[dusk] fog density day %.4f -> dusk %.4f | ash ratio day %.2f -> dusk %.2f" % [day_fog, env.fog_density, day_ash, atmo.ash.amount_ratio])
	_check(env.fog_density > day_fog * 1.5 and atmo.ash.amount_ratio > day_ash, "dusk is hazier with more ash")

	# ---- screenshots
	if _shot_dir != "":
		var shots := [
			["atmo_dusk_gate", 18.9, Vector3(31, 0.3, 9), Vector3(36, 2.4, 13), Vector3(60, 3.0, -10)],
			["atmo_dust_day", 15.0, Vector3(38, 0.6, 2), Vector3(42, 1.4, 0), Vector3(62, 0.8, 9)],
			["atmo_foundry_smoke", 16.5, Vector3(36, 0.6, -2), Vector3(38, 2.0, -4), Vector3(165, 26, -96)],
			["atmo_campfire_night", 22.5, Vector3(44, 0.6, 21), Vector3(44.2, 1.6, 22.6), Vector3(47, 0.7, 19)],
			["atmo_beacons_night", 23.0, Vector3(36, 0.6, 14), Vector3(37, 2.2, 15), Vector3(70, 1.2, 12.4)],
			["atmo_hub_inside", 12.0, Vector3(0.6, 0.2, 0.0), Vector3(2.8, 1.7, 0.4), Vector3(-3, 1.4, -0.5)],
		]
		for s in shots:
			sun.set_hour(s[1])
			player.global_position = s[2]
			var cam := Camera3D.new()
			cam.fov = 65.0
			cam.far = 1500.0
			scene.add_child(cam)
			cam.global_position = s[3]
			cam.look_at(s[4])
			cam.current = true
			for i in 240:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := _shot_dir.path_join(String(s[0]) + ".png")
			root.get_texture().get_image().save_png(path)
			print("[shot] ", path)
			cam.queue_free()
	print("[atmo] all ok: ", _ok)
	quit()


func _check(cond: bool, what: String) -> void:
	_ok = _ok and cond
	if not cond:
		print("[atmo] FAIL ", what)
