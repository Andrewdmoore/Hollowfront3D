extends SceneTree
## The Underdeep cave (Perimeter's Edge) in outpost_test.tscn: the player capsule fits all the way from the plain down
## the descent, through the mine tunnel and across the cavern to the sealed tunnel (floor under every sample, nothing
## in the way, at least 4 m of headroom underground), the markers are there, the sky light fades underground and the
## work lamps stutter.
## Run (windowed, for screenshots): godot --path . --resolution 1920x1080 -s res://tools/verify_cave.gd [-- <shot_dir>]

# Godot coordinates (Blender x, z, -y): plain by the claw tracks -> descent -> mouth -> tunnel -> cavern -> the seal
const ROUTE := [Vector3(258.0, 0, 6.0), Vector3(262.0, 0, 7.0), Vector3(266.0, 0, 16.0), Vector3(269.0, 0, 28.0),
	Vector3(270.2, 0, 39.0), Vector3(270.4, 0, 41.5), Vector3(268.9, 0, 47.5), Vector3(264.4, 0, 54.2),
	Vector3(258.0, 0, 59.3), Vector3(252.2, 0, 63.2), Vector3(242.0, 0, 70.0), Vector3(227.0, 0, 79.4)]

var _shot_dir := ""
var _ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_cave"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	var zone := scene.get_node("Zone")
	var player: CharacterBody3D = scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = scene.get_node("Sun")
	var atmo: Atmosphere = scene.get_node("Atmosphere")
	var env: Environment = (scene.get_node("WorldEnvironment") as WorldEnvironment).environment
	var space := scene.get_world_3d().direct_space_state
	sun.paused = true
	sun.set_hour(12.0)
	var log := QuestLog.instance()
	var msgs: Array[String] = []
	log.notify.connect(func(t: String, _k: String) -> void: msgs.append(t))
	# the Brood at rest (before the player goes anywhere near the cave)
	# (the Brood category only: the surface wildlife walk on the ground too)
	var brood: Array = scene.get_node("Enemies").get_children().filter(func(n: Node) -> bool: return n is EnemyDrone and (n as EnemyDrone).ground \
			and String(EnemyTypes.get_enemy_data((n as EnemyDrone).enemy_type).get("category", "")) == "brood")
	var rest_clips := brood.map(func(e: EnemyDrone) -> String: return e.current_clip())
	print("[cave] Brood at rest play: %s" % [rest_clips])
	_check(not brood.is_empty() and rest_clips.all(func(c: String) -> bool: return c in ["Idle", "Walk"]), "idle Brood play Idle / Walk")

	# ---- markers
	var spawns := zone.find_children("BroodSpawn_*", "Node3D", true, false)
	var cavern := zone.find_child("POI_Cavern", true, false) as Node3D
	var gate := zone.find_child("POI_UnderdeepEntrance", true, false) as Node3D
	print("[cave] markers: POI_Cavern=%s POI_UnderdeepEntrance=%s BroodSpawn x%d" % [cavern != null, gate != null, spawns.size()])
	_check(cavern != null and gate != null and spawns.size() >= 6 and spawns.size() <= 8, "cave markers")

	# ---- capsule walk along the route (Godot collision: terrain + cave trimeshes + props)
	var capsule := (player.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.exclude = [player.get_rid()]
	var floor_y := 1.5
	var samples := 0
	var no_floor := 0
	var blocked := {}
	var low := 99.0
	var worst_step := 0.0
	var worst_at := Vector3.ZERO
	var worst_who := ""
	for i in range(ROUTE.size() - 1):
		var a: Vector3 = ROUTE[i]
		var b: Vector3 = ROUTE[i + 1]
		var steps := maxi(1, int(a.distance_to(b) / 0.25))
		for s in steps + 1:
			var p := a.lerp(b, float(s) / steps)
			samples += 1
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x, floor_y + 2.0, p.z), Vector3(p.x, floor_y - 3.0, p.z))
			ray.exclude = [player.get_rid()]
			var hit := space.intersect_ray(ray)
			if hit.is_empty():
				no_floor += 1
				continue
			if absf(hit.position.y - floor_y) > worst_step:
				worst_step = absf(hit.position.y - floor_y)
				worst_at = p
				worst_who = String((hit.collider as Node).get_parent().name) if hit.collider else "?"
			floor_y = hit.position.y
			q.transform = Transform3D(Basis(), Vector3(p.x, floor_y + 0.36 + capsule.height * 0.5, p.z))
			for r in space.intersect_shape(q, 8):
				var n := String((r.collider as Node).get_parent().name) if r.collider else "?"
				blocked[n] = blocked.get(n, 0) + 1
			var up := PhysicsRayQueryParameters3D.create(Vector3(p.x, floor_y + 0.1, p.z), Vector3(p.x, floor_y + 30.0, p.z))
			up.exclude = [player.get_rid()]
			var roof := space.intersect_ray(up)
			if not roof.is_empty():
				low = minf(low, roof.position.y - floor_y)
	print("[cave] walk: samples=%d no_floor=%d max step %.2f m per 0.25 m (at %s on %s), min headroom %.2f m, blocked_by=%s"
			% [samples, no_floor, worst_step, worst_at, worst_who, low, blocked])
	_check(no_floor == 0 and blocked.is_empty() and low >= 4.0 and worst_step < 0.3, "the route from the plain to the seal is walkable")

	# ---- underground: sky light fades, no ash; the work lamps stutter
	player.global_position = cavern.global_position + Vector3(2.0, 0.1, 2.0)
	player.velocity = Vector3.ZERO
	for i in 150:
		await physics_frame
	var amb_in := env.ambient_light_energy
	var lamp := zone.find_child("Light_CaveInterior_WorkLamp_01", true, false) as Light3D
	var lo := INF
	var hi := -INF
	for i in 120:
		await process_frame
		lo = minf(lo, lamp.light_energy)
		hi = maxf(hi, lamp.light_energy)
	var ash_in := atmo.ash.amount_ratio
	player.global_position = Vector3(258.0, 2.0, 6.0)
	player.velocity = Vector3.ZERO
	for i in 150:
		await physics_frame
	var amb_out := env.ambient_light_energy
	print("[cave] ambient light out %.2f -> in the cavern %.2f | ash in the cavern %.2f | work lamp energy %.2f .. %.2f"
			% [amb_out, amb_in, ash_in, lo, hi])
	# (under 30 % of the surface's: the visual sweep (81c51343) lifted the cavern's fill so no walkable place is pitch
	# black -- dim and moody, not dark as night)
	_check(amb_in < amb_out * 0.3 and ash_in == 0.0, "dark underground (%.0f %% of the surface's light), no ash" % (100.0 * amb_in / maxf(amb_out, 0.001)))
	_check(hi - lo > 0.1, "work lamps stutter")

	# ---- the cave as an interior: wind fades, the cave ambience slot is up
	player.global_position = cavern.global_position + Vector3(3.0, 0.1, 3.0)
	for i in 90:
		await physics_frame
	var audio := atmo.get_node("Audio")
	print("[cave] interior: Interior_Cave=%s cave_count=%d indoor_blend=%.2f wind_db=%.1f CaveAmbience=%s"
			% [atmo.has_node("Interior_Cave"), atmo._cave_count, atmo.indoor_blend, atmo._wind_player.volume_db, audio.has_node("CaveAmbience")])
	_check(atmo.has_node("Interior_Cave") and atmo._cave_count > 0 and atmo.indoor_blend > 0.95 and atmo._wind_player.volume_db < -40.0
			and audio.has_node("CaveAmbience"), "the cave is an interior with its own ambience")

	# ---- triggers: entering text, map markers, the sealed way
	var cav_trig := scene.get_node("QuestWorld/Trigger_brood_cavern") as Node3D
	var seal_trig := scene.get_node("QuestWorld/Trigger_underdeep_entrance") as Node3D
	player.global_position = Vector3(258.0, 2.0, 6.0)
	for i in 30:
		await physics_frame
	player.global_position = cavern.global_position + Vector3(0.0, 0.1, 0.0)
	for i in 30:
		await physics_frame
	player.global_position = gate.global_position + Vector3(0.0, 0.1, 0.0)
	for i in 30:
		await physics_frame
	var on_map := MapMarkers.pois(self).map(func(p: Dictionary) -> String: return String(p["name"]))
	print("[cave] triggers: messages=%s | on the map: %s" % [msgs, on_map.filter(func(n: String) -> bool: return n in ["The Breach", "Sealed Tunnel"])])
	_check(cav_trig != null and seal_trig != null and "Entering: The Breach" in msgs and "Entering: Sealed Tunnel" in msgs
			and "The way is sealed." in msgs and "The Breach" in on_map and "Sealed Tunnel" in on_map, "cave triggers, entering text, map markers")

	# ---- the Brood: cavern only, clips through the AI (the rare elite, Ashjaw, is Brood too, but lairs in the NW
	# canyon, not the cavern: not counted)
	brood = brood.filter(func(e: EnemyDrone) -> bool: return not EnemyTypes.get_enemy_data(e.enemy_type).get("rare", false))
	var in_cavern := brood.filter(func(e: EnemyDrone) -> bool:
		return e.global_position.y < -9.0 and MapMarkers.flat(e.global_position).distance_to(MapMarkers.flat(cavern.global_position)) < 17.0)
	var kinds := {}
	for e: EnemyDrone in brood:
		kinds[e.enemy_type] = int(kinds.get(e.enemy_type, 0)) + 1
	print("[cave] brood: %d spawned %s, %d in the cavern" % [brood.size(), kinds, in_cavern.size()])
	_check(brood.size() == 5 and in_cavern.size() == 5 and kinds.get("skitter", 0) == 4 and kinds.get("spitter", 0) == 1,
			"4 Skitters + 1 Spitter, all in the cavern")
	player.max_health = 1.0e6
	player.health = 1.0e6
	var skitter: EnemyDrone = brood.filter(func(e: EnemyDrone) -> bool: return e.enemy_type == "skitter")[0]
	var spitter: EnemyDrone = brood.filter(func(e: EnemyDrone) -> bool: return e.enemy_type == "spitter")[0]
	# the player 9 m from it on the cavern side (mobs need line of sight to aggro: outwards is the cave's rock)
	var away := (skitter.global_position - cavern.global_position) * Vector3(1, 0, 1)
	player.global_position = skitter.global_position - away.normalized() * 9.0 + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO
	var seen := {}
	var spit_from := 0.0
	var hp0: float = player.health
	for i in 360:
		await physics_frame
		seen[skitter.current_clip()] = true
		if spitter.current_clip() == "Attack":
			spit_from = maxf(spit_from, MapMarkers.flat(spitter.global_position).distance_to(MapMarkers.flat(player.global_position)))
	print("[cave] skitter clips while fighting: %s | player took %.0f damage | Spitter attacked from %.1f m" % [seen.keys(), hp0 - player.health, spit_from])
	_check(seen.has("Run") and seen.has("Attack") and hp0 - player.health > 0.0, "Skitter runs in and attacks (Run, Attack)")
	_check(spit_from > 5.0, "the Spitter attacks from range")
	for i in 90:                       # attacks aren't interrupted: wait for this one to finish
		if skitter.current_clip() != "Attack":
			break
		await physics_frame
	skitter.take_damage(1.0, false, player)
	# read the reaction now: take_damage plays Hit at once, and the Attack clips fill 95% of the attack interval, so the
	# Skitter's next swing can start (and take over the clip, as it should) within a frame or two
	var hit_clip := skitter.current_clip()
	var corpse_parent := skitter.get_node("Model")
	skitter.take_damage(9999.0, false, player)
	await physics_frame
	var corpse_anim := corpse_parent.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	print("[cave] hit -> %s | death -> corpse plays %s (in the scene: %s)" % [hit_clip, corpse_anim.current_animation, corpse_parent.is_inside_tree()])
	_check(hit_clip == "Hit" and corpse_anim.current_animation == "Death" and corpse_parent.is_inside_tree(), "Hit and Death clips")

	if _shot_dir != "":
		# cave mouth by day, cavern at noon (it's dark down there anyway)
		for s in [["cave_mouth_game", Vector3(269.4, 0.0, 30.0), Vector3(270.4, -5.2, 41.0), 12.0],
				["cavern_game", cavern.global_position + Vector3(8.0, 0.0, -6.0), cavern.global_position + Vector3(-8.0, 2.0, 6.0), 12.0]]:
			var at: Vector3 = s[1]
			var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.DOWN * 12.0)
			ray.exclude = [player.get_rid()]
			var hit := space.intersect_ray(ray)
			if s[0] == "cavern_game":
				hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0))
			var fy: float = hit.position.y if not hit.is_empty() else at.y
			player.global_position = Vector3(at.x, fy + 0.1, at.z) - (s[2] as Vector3 - at).normalized() * 1.5 * Vector3(1, 0, 1)
			var cam := Camera3D.new()
			cam.fov = 70.0
			scene.add_child(cam)
			cam.global_position = Vector3(at.x, fy + 1.8, at.z)
			cam.look_at(s[2])
			cam.current = true
			for i in 200:
				await process_frame
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := String(_shot_dir).path_join(String(s[0]) + ".png")
			root.get_texture().get_image().save_png(path)
			print("[shot] ", path)
			cam.queue_free()
	print("[cave] all ok: ", _ok)
	quit()


func _check(cond: bool, what: String) -> void:
	_ok = _ok and cond
	if not cond:
		print("[cave] FAIL ", what)
