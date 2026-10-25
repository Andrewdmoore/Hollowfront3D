extends SceneTree
## Places the Ashen Reaches' wild mobs and writes data/mob_spawns.json, which tools/build_outpost_test.gd turns into
## EnemySpawnPoints. Run after terrain / POI / navmesh changes, then rebuild the scene:
##   godot --headless --path . -s res://tools/place_mobs.gd
##   godot --headless --path . -s res://tools/build_outpost_test.gd
## Rules (all distances flat, metres, Godot XZ = Blender (x, -y)):
##  - nothing hostile near the roads: every spawn keeps scatter + wander + its type's aggro radius + ROAD_MARGIN
##    clear of every road centreline (tools/blender/zone_pois.py ROADS, plus the main road east of the gate);
##  - nothing near the gate campfire, the two field hubs or the buildings (SAFE_SPOTS), or within WILD_MIN of the station centre;
##  - wild spawns keep CAMP_CLEARANCE from the quest camps (Supply Camp, Foundry, Mining Rig, Sensor Array, the
##    starter Sentry camps and the cavern Brood), which stay where their quests need them;
##  - ground: a raycast hit with a gentle slope, on the navigation mesh and reachable on foot from the gate (_reachable);
##  - density rises with distance from the station (acceptance chance up, spacing down), with extra weight along the
##    rock ridges and in a ring around the points of interest; harder types and bigger groups in the further hubs'
##    regions (data/leveling.json hubs: the station's near desert, Breaker's Yard's west, Waystation Four's east).
## The three starter Sentry camps (Mira's "Welcome to Ashfall", near the gate) are moved to the nearest spot that
## keeps them off the road and away from the campfire; they're written under "starter".

const OUT := "res://data/mob_spawns.json"
const SEED := 2026
const GATE := Vector3(33.5, 0.0, 8.0)
const AREA := Vector2(405.0, 285.0)     # candidates within +-AREA (x, z: the zone boundary walls are just inside the cliffs)
const GRID := 14.0                  # candidate grid step (jittered)
const WILD_MIN := 105.0             # no wild spawns closer to the station centre
const ROAD_MARGIN := 4.0
## gate campfire, the worker camp's tents, Breaker's Yard, Waystation Four; the four enterable buildings and the secret
## canyon cave (tools/blender/zone_buildings.py: their looters, Vex and the rare elite have their own markers)
const SAFE_SPOTS := [[Vector2(47, 19), 45.0], [Vector2(78, 72), 30.0], [Vector2(-235, -10), 52.0], [Vector2(315, -70), 52.0],
	[Vector2(352, -168), 26.0], [Vector2(-334, 108), 30.0], [Vector2(-140, -70), 22.0], [Vector2(358, 52), 26.0], [Vector2(-231, 143), 16.0]]
const CAMP_CLEARANCE := 38.0
## Starter camps stay between these distances from the station centre: clear of the station wall (corners ~55 m
## out), and close enough to keep level 1 (no distance bonus, build_outpost_test.gd _camp_level()).
const STARTER_MIN := 62.0
const STARTER_MAX := 88.0
const MAX_SLOPE_DEG := 26.0
## Road centrelines (Godot XZ: tools/blender/zone_layout.py ROADS with z = -y, and zone_buildings.py's paths).
const ROADS := [
	[Vector2(26, 7), Vector2(262, 7)],                                                        # main road, gate -> Perimeter's Edge
	[Vector2(2, -28.6), Vector2(0, -60), Vector2(-14, -100), Vector2(-48, -126), Vector2(-108, -140), Vector2(-176, -146),
		Vector2(-240, -142)],                                                                    # the mining road, round to the Mining Rig
	[Vector2(-41.2, -8), Vector2(-80, -10), Vector2(-140, -14), Vector2(-200, -13), Vector2(-216, -11)],  # west road, to Breaker's Yard
	[Vector2(-254, -12), Vector2(-282, -18), Vector2(-310, -26), Vector2(-340, -30)],            # on west, up to the Sensor Array
	[Vector2(-120, -13), Vector2(-150, 40), Vector2(-180, 95), Vector2(-200, 116), Vector2(-210, 128)],  # south-west, Kassius
	[Vector2(-238, 6), Vector2(-252, 38), Vector2(-276, 62), Vector2(-296, 76), Vector2(-317.5, 93.4)],  # track (+ path), reservoir / pump
	[Vector2(-276, -138), Vector2(-306, -130), Vector2(-334, -122)],                            # track, Mining Rig -> hauler
	[Vector2(72, 10), Vector2(76, 40), Vector2(78, 64)],                                          # spur, worker camp
	[Vector2(118, 10), Vector2(134, -22), Vector2(149, -52)],                                     # spur, Foundry
	[Vector2(149, -52), Vector2(184, -68), Vector2(228, -78), Vector2(272, -78), Vector2(298, -71)],  # on east, to Waystation Four
	[Vector2(316, -86), Vector2(322, -112), Vector2(336, -140), Vector2(343.9, -156.5)],         # track (+ path), Workers' Block
	[Vector2(316, -54), Vector2(322, -26), Vector2(334, 18), Vector2(350.6, 41.3)],             # track (+ path), Quarantine Clinic
	[Vector2(-106, -11.5), Vector2(-117, -26), Vector2(-125, -40), Vector2(-134, -58)],         # path, Old Relay Station
]
## Rock ridges (zone_pois.py, Godot XZ).
const RIDGES := [
	[Vector2(-55, -55), Vector2(-85, -80), Vector2(-105, -100)], [Vector2(55, -110), Vector2(85, -125), Vector2(110, -140)],
	[Vector2(-65, 55), Vector2(-90, 78), Vector2(-112, 98)], [Vector2(95, 105), Vector2(120, 118), Vector2(150, 128)],
	[Vector2(-150, -115), Vector2(-165, -135), Vector2(-180, -160)], [Vector2(-60, 150), Vector2(-90, 165), Vector2(-115, 185)],
	[Vector2(175, -150), Vector2(190, -170)], [Vector2(60, -40), Vector2(68, -60)], [Vector2(-45, -125), Vector2(-60, -140)],
	[Vector2(-286, -64), Vector2(-300, -82), Vector2(-318, -96)], [Vector2(-392, 40), Vector2(-384, 70), Vector2(-372, 96)],
	[Vector2(286, -150), Vector2(300, -168), Vector2(310, -190)], [Vector2(376, -64), Vector2(384, -92), Vector2(382, -120)],
]
## Points of interest to ring with mobs (their own camps, if any, stay as they are).
const POIS := ["POI_SupplyCamp", "POI_Foundry", "POI_MiningRig", "POI_Hauler", "POI_SensorArray", "POI_PerimeterEdge", "POI_KassiusRig"]
## Group kinds by hub region (0 = the station's near desert, 1 = Breaker's Yard's west, 2 = Waystation Four's east):
## [enemy_type, count, scatter radius, wander radius, weight].
const KINDS := [
	[["sentry_drone", 1, 0.0, 16.0, 4], ["sentry_drone", 2, 3.0, 0.0, 3], ["gun_drone", 1, 0.0, 12.0, 2], ["rust_widow", 1, 0.0, 14.0, 1]],
	[["sentry_drone", 3, 4.0, 0.0, 2], ["gun_drone", 2, 3.0, 0.0, 3], ["gun_drone", 1, 0.0, 16.0, 2], ["rust_widow", 1, 0.0, 16.0, 3],
		["sentry_drone", 1, 0.0, 18.0, 2], ["heavy_drone", 1, 0.0, 0.0, 1], ["ashback", 1, 0.0, 14.0, 1]],
	[["gun_drone", 3, 4.0, 0.0, 2], ["heavy_drone", 1, 0.0, 8.0, 2], ["ashback", 1, 0.0, 18.0, 3], ["rust_widow", 2, 3.0, 6.0, 2],
		["rust_widow", 1, 0.0, 18.0, 2], ["sentry_drone", 3, 4.0, 0.0, 1]],
]
## Original starter camp centres (build_outpost_test.gd DRONE_CAMPS) -> [enemy_type, count, radius].
const STARTERS := {
	"Camp_NorthWreck_Sentries": [Vector2(60, 20.5), 3, 4.0],
	"Camp_RoadWreck_Sentries": [Vector2(71, -6.5), 3, 4.0],
	"Camp_EastWreck_Sentries": [Vector2(84, 15.5), 2, 3.0],
}

var _scene: Node3D
var _map: RID
var _space: PhysicsDirectSpaceState3D
var _rng := RandomNumberGenerator.new()
var _camps: Array[Vector2] = []


## Sandboxed like the verify tools (tools/test_env.gd): it runs the test scene, which has the game's save logic in
## it, and a build step must never read or write the player's own saves.
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "place_mobs", ""):
		return
	_run()


func _run() -> void:
	_rng.seed = SEED
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await physics_frame
	_map = _scene.get_world_3d().navigation_map
	var t0 := Time.get_ticks_msec()             # the region syncs to the map on a thread: wait until it answers
	while NavigationServer3D.map_get_closest_point(_map, Vector3(150, 0, 4)).distance_to(Vector3(150, 0, 4)) > 5.0 \
			and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	_space = _scene.get_world_3d().direct_space_state
	var zone := _scene.get_node("Zone")
	for sp in _scene.get_node("Enemies").get_children():
		if sp is Node3D and not String(sp.name).begins_with("Wild_") and not STARTERS.has(String(sp.name)):
			_camps.append(_flat((sp as Node3D).global_position))

	# --- starter camps: nearest valid spot to where they were
	var starter := {}
	for camp_name in STARTERS:
		var st: Array = STARTERS[camp_name]
		var best := Vector3.INF
		var best_d := INF
		var gap := float(st[2]) + 5.0 + _aggro("sentry_drone") + ROAD_MARGIN
		for r in range(0, 100, 3):
			for k in 24:
				var a := TAU * k / 24.0
				var c: Vector2 = st[0] + Vector2(cos(a), sin(a)) * r
				if not Leveling.band_area(Vector3(c.x, 0.0, c.y)) in ["gate_wastes", "ashfall_station"]:
					continue                                  # (Mira's first quest: the Gate Wastes' level-1 Sentries)
				if c.length() > STARTER_MAX or c.length() < STARTER_MIN or starter.values().any(func(o: Array) -> bool: return Vector2(o[0], o[2]).distance_to(c) < 22.0):
					continue
				var p := _ground_ok(c, gap, false)
				if p != Vector3.INF and c.distance_to(st[0]) < best_d and _reachable(p):
					best = p
					best_d = c.distance_to(st[0])
			if best != Vector3.INF:
				break
		if best == Vector3.INF:
			push_error("no spot for " + camp_name)
			quit(1)
			return
		starter[camp_name] = [snappedf(best.x, 0.1), snappedf(best.y, 0.1), snappedf(best.z, 0.1)]
		_camps.append(_flat(best))
		print("[mobs] %s -> %s (moved %.0f m)" % [camp_name, starter[camp_name], best_d])

	# --- wild spawns
	var cands: Array[Vector2] = []
	var x := -AREA.x
	while x <= AREA.x:
		var z := -AREA.y
		while z <= AREA.y:
			cands.append(Vector2(x, z) + Vector2(_rng.randf_range(-0.45, 0.45), _rng.randf_range(-0.45, 0.45)) * GRID)
			z += GRID
		x += GRID
	# a ring of extra candidates around every POI
	var poi_pos: Array[Vector2] = []
	for n in POIS:
		var pp := _flat((zone.get_node(n) as Node3D).global_position)
		poi_pos.append(pp)
		for k in 14:
			var a := TAU * (k + _rng.randf()) / 14.0
			cands.append(pp + Vector2(cos(a), sin(a)) * _rng.randf_range(40.0, 70.0))
	_shuffle(cands)

	var wild: Array = []
	var placed: Array[Vector2] = []
	var tested := 0
	for c in cands:
		var dist := c.length()
		if dist < WILD_MIN:
			continue
		var t := clampf((dist - WILD_MIN) / 170.0, 0.0, 1.0)
		var bonus := 0.0
		if _near_polyline(c, RIDGES, 22.0):
			bonus += 0.3
		if poi_pos.any(func(pp: Vector2) -> bool: return c.distance_to(pp) > 35.0 and c.distance_to(pp) < 80.0):
			bonus += 0.25
		if _rng.randf() > 0.1 + 0.3 * t + bonus * 0.6:
			continue
		var spacing := lerpf(48.0, 34.0, t)          # (the 840 m zone: ~100 spawn points, the frame budget's share)
		if placed.any(func(o: Vector2) -> bool: return o.distance_to(c) < spacing):
			continue
		if _camps.any(func(o: Vector2) -> bool: return o.distance_to(c) < CAMP_CLEARANCE):
			continue
		var band: int = {"ashfall_station": 0, "breakers_yard": 1, "waystation": 2}.get(Leveling.hub_at(Vector3(c.x, 0.0, c.y)), 0)
		var kind := _pick(KINDS[band], _near_polyline(c, RIDGES, 22.0))
		var gap: float = kind[2] + kind[3] + (5.0 if kind[3] == 0.0 else 0.0) + _aggro(kind[0]) + ROAD_MARGIN
		tested += 1
		var p := _ground_ok(c, gap, true)
		if p == Vector3.INF or not _reachable(p):
			continue
		placed.append(c)
		wild.append({"name": "Wild_%02d_%s" % [wild.size() + 1, String(kind[0]).trim_suffix("_drone").to_pascal_case()],
			"enemy_type": kind[0], "count": kind[1], "radius": kind[2], "wander_radius": kind[3],
			"position": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]})

	var counts := {}
	var mobs := 0
	for w: Dictionary in wild:
		counts[w.enemy_type] = int(counts.get(w.enemy_type, 0)) + int(w.count)
		mobs += int(w.count)
	var rings := [0, 0, 0, 0]
	for w: Dictionary in wild:
		var d := Vector2(w.position[0], w.position[2]).length()
		rings[clampi(int((d - WILD_MIN) / 50.0), 0, 3)] += int(w.count)
	print("[mobs] %d wild spawn points (%d mobs) from %d tested candidates: %s" % [wild.size(), mobs, tested, counts])
	print("[mobs] mobs by distance (105-155 / 155-205 / 205-255 / 255+ m): %s" % [rings])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"_about": "Written by tools/place_mobs.gd (seed %d); read by tools/build_outpost_test.gd. starter: the Welcome to Ashfall Sentry camps' centres; wild: [name, enemy_type, count, scatter radius, wander radius, position] spawn points." % SEED,
		"starter": starter, "wild": wild}, "\t"))
	f.close()
	print("[mobs] wrote ", OUT)
	quit()


## The ground under `c` if it's a valid spawn spot that keeps `road_gap` from the roads, else Vector3.INF.
func _ground_ok(c: Vector2, road_gap: float, wild: bool) -> Vector3:
	if absf(c.x) > AREA.x or absf(c.y) > AREA.y:
		return Vector3.INF
	if _near_polyline(c, ROADS, road_gap):
		return Vector3.INF
	for s: Array in SAFE_SPOTS:
		if c.distance_to(s[0]) < float(s[1]):
			return Vector3.INF
	if wild and c.length() < WILD_MIN:
		return Vector3.INF
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, 90, c.y), Vector3(c.x, -40, c.y), 1))
	if hit.is_empty() or (hit.normal as Vector3).angle_to(Vector3.UP) > deg_to_rad(MAX_SLOPE_DEG):
		return Vector3.INF
	var p: Vector3 = hit.position
	if p.y < -3.0:                         # the cave / crevasse floors: not the surface
		return Vector3.INF
	var on_mesh := NavigationServer3D.map_get_closest_point(_map, p)
	if _flat(on_mesh).distance_to(c) > 1.0 or absf(on_mesh.y - p.y) > 1.2:
		return Vector3.INF
	return p


## A path on foot from the gate ends at `p` (not on a roof or a navmesh island). The costly check: run it last.
func _reachable(p: Vector3) -> bool:
	var on_mesh := NavigationServer3D.map_get_closest_point(_map, p)
	var path := full_path(_map, NavigationServer3D.map_get_closest_point(_map, GATE), on_mesh)
	return path.size() >= 2 and path[path.size() - 1].distance_to(on_mesh) <= 2.0


## A full-length path (map_get_path() gives up after 4096 polygons -- Godot's default -- and the 0.25 m-cell navmesh
## across the 840 m zone needs far more for the far hubs' regions).
static func full_path(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	q.path_search_max_polygons = 0
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path


func _near_polyline(c: Vector2, lines: Array, gap: float) -> bool:
	for line: Array in lines:
		for i in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(c, line[i], line[i + 1]).distance_to(c) < gap:
				return true
	return false


func _aggro(enemy_type: String) -> float:
	return float(EnemyTypes.get_enemy_data(enemy_type).get("aggro_radius", 12.0))


## Weighted pick; near a rock ridge the wildlife weighs double.
func _pick(kinds: Array, ridge: bool) -> Array:
	var total := 0.0
	for k: Array in kinds:
		total += k[4] * (2.0 if ridge and String(EnemyTypes.get_enemy_data(k[0]).get("category", "")) == "wildlife" else 1.0)
	var roll := _rng.randf() * total
	for k: Array in kinds:
		roll -= k[4] * (2.0 if ridge and String(EnemyTypes.get_enemy_data(k[0]).get("category", "")) == "wildlife" else 1.0)
		if roll <= 0.0:
			return k
	return kinds[0]


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
