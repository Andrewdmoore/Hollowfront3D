extends SceneTree
## Ashen Reaches zone check (headless): godot --headless --path . -s res://tools/verify_zone.gd
## Uses its own save file (deleted afterwards). Covers: the zone model in the test scene with collision (ground under
## every point of interest, boundary walls), the whole-zone navmesh (paths from the gate to every camp / POI and
## across the zone), drone camps at every DroneSpawn_ marker (types, distance levels, spawned on their markers, no
## overlap with the starter camps), the wild mobs (off the roads and away from the campfire / worker camp, denser and
## tougher further out, camps and roamers), Kassius' signal rig standing on its canyon floor (a level floor round its
## deck pad, the pad and the hull on top of it -- not sunk -- and a walkway all round it on the navmesh, reachable from
## the gate), the four enterable buildings and the secrets (markers, easter eggs, nav paths into every building and to
## every secret, headroom, dim lights, the cracked wall), POI triggers + quest wiring (Mira's chain, Static, The Empty Bunk), minimap,
## zone map (M), and the zone-wide atmosphere (dust pool, smoke, beacon pulses).

const SAVE := "user://test_runs/verify_zone/save.json"
const GATE := Vector3(33.5, 0.05, 8.0)
const CAMP_AREAS := {"SupplyCamp": 4, "MiningRig": 3, "Foundry": 4, "SensorArray": 4}
## POI_ empties: 8 surface points of interest, the Underdeep's two, the four enterable buildings, the two field hubs
## (Breaker's Yard, Waystation Four)
const POI_COUNT := 16

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_zone"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	for i in 30:
		await physics_frame
	_ql.reset()
	_ql.notify.connect(func(t: String, _k: String) -> void: _messages.append(t))
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	var zone := _scene.get_node("Zone") as Node3D
	var space := _scene.get_world_3d().direct_space_state

	print("[zone] ---- model + collision")
	_check(zone != null and zone.position == Vector3.ZERO, "Zone instanced at the station origin")
	var pois := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("POI_"))
	# 8 surface points of interest, the Underdeep cave's two (POI_Cavern, POI_UnderdeepEntrance) and the four buildings
	_check(pois.size() == POI_COUNT, "%d POI_ empties (%d)" % [POI_COUNT, pois.size()])
	var grounded := 0
	for poi: Node3D in pois:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(poi.position + Vector3.UP * 2.0, poi.position + Vector3.DOWN * 10.0, 1))
		if not hit.is_empty() and absf(hit.position.y - poi.position.y) < 3.0:
			grounded += 1
		else:
			print("   nothing under ", poi.name, " ", hit)
	_check(grounded == pois.size(), "ground collision under every POI (%d/%d)" % [grounded, pois.size()])
	var walls := 0
	# (the walls stand just inside the cliffs' crests: +-414..418 m east-west, +-294..298 m north-south)
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var reach := 400.0 if d.x != 0.0 else 280.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(d * reach + Vector3.UP * 30.0, d * (reach + 50.0) + Vector3.UP * 30.0, 1))
		walls += int(not hit.is_empty())
	_check(walls == 4, "boundary walls block all four sides (%d/4)" % walls)

	print("[zone] ---- navigation")
	var map := _scene.get_world_3d().navigation_map
	var nm := (_scene.get_node("Navigation") as NavigationRegion3D).navigation_mesh
	_check(nm.get_polygon_count() > 20000, "whole-zone navmesh (%d polygons)" % nm.get_polygon_count())
	# the region syncs to the map on a thread: wait until it answers
	var t0 := Time.get_ticks_msec()
	while NavigationServer3D.map_get_closest_point(map, Vector3(150, 0, 4)).distance_to(Vector3(150, 0, 4)) > 5.0 			and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	print("   nav map ready after %d ms" % (Time.get_ticks_msec() - t0))
	var gate := NavigationServer3D.map_get_closest_point(map, GATE)
	var reached := 0
	var targets := 0
	var longest := 0.0
	for n in zone.get_children():
		var s := String(n.name)
		if not (s.begins_with("POI_") or s.begins_with("DroneSpawn_")):
			continue
		targets += 1
		var goal := NavigationServer3D.map_get_closest_point(map, (n as Node3D).position)
		var path := _path(map, gate, goal)
		# arrive within 6 m of the marker (a POI marker can sit inside a hut, so not necessarily on its closest point)
		var ok := path.size() > 1 and MapMarkers.flat(path[path.size() - 1]).distance_to(MapMarkers.flat((n as Node3D).position)) < 6.0
		if ok:
			reached += 1
			longest = maxf(longest, _length(path))
		else:
			print("   no path to ", s, " ends ", path[path.size() - 1] if path.size() else Vector3.INF)
	_check(reached == targets, "nav paths from the gate to every POI and drone marker (%d/%d, longest %.0f m)" % [reached, targets, longest])
	var a := NavigationServer3D.map_get_closest_point(map, zone.get_node("POI_MiningRig").position)
	var b := NavigationServer3D.map_get_closest_point(map, zone.get_node("POI_SensorArray").position)
	var across := _path(map, a, b)
	_check(across.size() > 1 and MapMarkers.flat(across[across.size() - 1]).distance_to(MapMarkers.flat(b)) < 6.0, "path across the zone, Mining Rig -> Sensor Array (%.0f m)" % _length(across))

	await _kassius_rig(zone, space, map, gate)
	await _buildings_and_secrets(zone, space, map, gate)

	print("[zone] ---- drone camps")
	var enemies := _scene.get_node("Enemies")
	var zone_camps := enemies.get_children().filter(func(n: Node) -> bool: return n is EnemySpawnPoint and String(n.name).begins_with("Camp_") \
			and CAMP_AREAS.keys().any(func(k: String) -> bool: return String(n.name).begins_with("Camp_%s_" % k)))
	_check(zone_camps.size() == 15, "a camp at every DroneSpawn_ marker (%d/15)" % zone_camps.size())
	var types := {}
	for sp: EnemySpawnPoint in zone_camps:
		var area := String(sp.name).split("_")[1]
		if not types.has(area):
			types[area] = {}
		types[area][sp.enemy_type] = true
	_check(types.get("SupplyCamp", {}).keys().size() == 2 and types["SupplyCamp"].has("gun_drone") and types["SupplyCamp"].has("sentry_drone")
			and types.get("MiningRig", {}).has("gun_drone") and types["MiningRig"].has("sentry_drone"),
			"Supply Camp + Mining Rig: Sentry / Gun mix (%s | %s)" % [str(types.get("SupplyCamp", {}).keys()), str(types.get("MiningRig", {}).keys())])
	_check(types.get("Foundry", {}).has("heavy_drone") and types["Foundry"].size() >= 2, "Foundry: tougher mix with a Heavy (%s)" % str(types.get("Foundry", {}).keys()))
	_check(types.get("SensorArray", {}).keys() == ["gun_drone"], "Sensor Array: Gun Drones (%s)" % str(types.get("SensorArray", {}).keys()))
	var supply_guns := 0
	for sp: EnemySpawnPoint in zone_camps:
		if String(sp.name).begins_with("Camp_SupplyCamp_") and sp.enemy_type == "gun_drone":
			supply_guns += sp.count
	_check(supply_guns >= 4, "Supply Camp has the 4 Gun Drones 'Hold the Line' asks for (%d)" % supply_guns)
	var levels := {}
	var level_ok := true
	for sp: EnemySpawnPoint in enemies.get_children().filter(func(n: Node) -> bool: return n is EnemySpawnPoint and not _faction_camp(n)):
		if sp.has_meta(&"bounty"):
			continue
		var expect := Leveling.level_for(sp.enemy_type, sp.position, String(sp.name).begins_with("Wild_"))
		levels[String(sp.name)] = "%d (%s)" % [sp.level_override, Leveling.band_area(sp.position)]
		if sp.level_override != expect:
			level_ok = false
	_check(level_ok, "every camp has its area's level (data/leveling.json: the Gate Wastes 1-3 ... The Breach 12-13)")
	print("   ", levels)
	var on_marker := 0
	var spawned := 0
	for sp: EnemySpawnPoint in zone_camps:
		for d in sp.drones:
			if d == null or not is_instance_valid(d):
				continue
			spawned += 1
			if MapMarkers.flat(d.global_position).distance_to(MapMarkers.flat(sp.global_position)) <= sp.radius + 1.0 \
					and d.level == sp.level_override:
				on_marker += 1
	_check(spawned > 0 and on_marker == spawned, "zone drones spawned on their markers at the camp level (%d/%d)" % [on_marker, spawned])
	# (the cavern's Brood camps are checked by verify_cave.gd)
	var new_camps := {}         # (the quests' camps and the bounty lairs: data/zone_content.json, verify_zone_quests.gd)
	for c: Array in (JSON.parse_string(FileAccess.get_file_as_string("res://data/zone_content.json")) as Dictionary).camps:
		new_camps[String(c[0])] = true
	var starters := enemies.get_children().filter(func(n: Node) -> bool: return n is EnemySpawnPoint and not zone_camps.has(n) \
			and not String(n.name).begins_with("Brood_") and not String(n.name).begins_with("Wild_") and not _faction_camp(n) \
			and not new_camps.has(String(n.name)) and not n.has_meta(&"bounty"))
	var clash := false
	for s: EnemySpawnPoint in starters:
		clash = clash or s.enemy_type != "sentry_drone"
		for z: EnemySpawnPoint in zone_camps:
			clash = clash or MapMarkers.flat(s.position).distance_to(MapMarkers.flat(z.position)) < 40.0
	_check(starters.size() == 3 and not clash, "old wreck camps: 3 Sentry camps kept, Gun / Heavy camps moved out, none near a zone camp")

	print("[zone] ---- wild mobs (tools/place_mobs.gd -> data/mob_spawns.json)")
	var pm: GDScript = load("res://tools/place_mobs.gd")
	var wild := enemies.get_children().filter(func(n: Node) -> bool: return n is EnemySpawnPoint and String(n.name).begins_with("Wild_"))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mob_spawns.json"))
	var wild_mobs := 0
	var wild_alive := 0
	for sp: EnemySpawnPoint in wild:
		wild_mobs += sp.count
		wild_alive += sp.alive_count()
	_check(wild.size() == data["wild"].size() and wild.size() >= 40 and wild_alive == wild_mobs,
		"%d wild spawn points from mob_spawns.json, all %d mobs up" % [wild.size(), wild_mobs])
	var bad := PackedStringArray()
	var quest_camps := zone_camps + enemies.get_children().filter(func(n: Node) -> bool: return n is EnemySpawnPoint and String(n.name).begins_with("Brood_"))
	for sp: EnemySpawnPoint in wild + starters:
		var c := MapMarkers.flat(sp.position)
		var aggro := float(EnemyTypes.get_enemy_data(sp.enemy_type).get("aggro_radius", 12.0))
		var gap := sp.radius + (sp.wander_radius if sp.wander_radius > 0.0 else 5.0) + aggro
		for line: Array in pm.ROADS:
			for i in line.size() - 1:
				if Geometry2D.get_closest_point_to_segment(c, line[i], line[i + 1]).distance_to(c) < gap:
					bad.append("%s %.0f m from a road" % [sp.name, Geometry2D.get_closest_point_to_segment(c, line[i], line[i + 1]).distance_to(c)])
		for s: Array in pm.SAFE_SPOTS:
			if c.distance_to(s[0]) < float(s[1]):
				bad.append("%s near the campfire / worker camp" % sp.name)
		if wild.has(sp):
			if c.length() < pm.WILD_MIN:
				bad.append("%s %.0f m from the station" % [sp.name, c.length()])
			for q: EnemySpawnPoint in quest_camps:
				if c.distance_to(MapMarkers.flat(q.position)) < pm.CAMP_CLEARANCE:
					bad.append("%s crowds %s" % [sp.name, q.name])
	_check(bad.is_empty(), "no hostiles near the roads, the gate campfire or the worker camp; wild mobs clear of the station and the quest camps %s" % [bad])
	# density (mobs per hectare) and difficulty rise with distance from the station
	var n_near := 0
	var n_far := 0
	var lv_near := []
	var lv_far := []
	for sp: EnemySpawnPoint in wild:
		var d := MapMarkers.flat(sp.position).length()
		if d < 180.0:
			n_near += sp.count
			lv_near.append(sp.level_override)
		elif d < 280.0:
			n_far += sp.count
			lv_far.append(sp.level_override)
	var dens_near := n_near / (PI * (180.0 * 180.0 - 105.0 * 105.0) / 10000.0)
	var dens_far := n_far / (PI * (280.0 * 280.0 - 180.0 * 180.0) / 10000.0)
	var avg := func(a: Array) -> float: return a.reduce(func(s: float, v: int) -> float: return s + v, 0.0) / maxf(a.size(), 1)
	_check(dens_far > dens_near * 1.3 and avg.call(lv_far) > avg.call(lv_near),
		"denser and tougher further out: %.2f -> %.2f mobs/ha, level %.1f -> %.1f (105-180 m -> 180-280 m)"
			% [dens_near, dens_far, avg.call(lv_near), avg.call(lv_far)])
	var kinds := {}
	var roamers := 0
	for sp: EnemySpawnPoint in wild:
		kinds[sp.enemy_type] = true
		roamers += int(sp.count == 1 and sp.wander_radius >= 12.0)
	_check(kinds.has("rust_widow") and kinds.has("ashback") and kinds.has("gun_drone") and roamers >= 10,
		"camps and roaming solo mobs (%d roamers): %s" % [roamers, kinds.keys()])

	print("[zone] ---- POI triggers + quests")
	var triggers := get_nodes_in_group(&"quest_location").filter(func(t: Node) -> bool: return not String(t.get("display_name")).is_empty())
	_check(triggers.size() == POI_COUNT, "a named trigger at every POI, the cave's two and the buildings included (%d)" % triggers.size())
	var by_marker := 0
	for t: QuestTrigger3D in triggers:
		for poi: Node3D in pois:
			if MapMarkers.flat(t.global_position).distance_to(MapMarkers.flat(poi.position)) < 0.5:
				by_marker += 1
	_check(by_marker == POI_COUNT, "triggers sit on their POI_ empties (%d/%d)" % [by_marker, POI_COUNT])
	_check(not _scene.has_node("QuestWorld/Trigger_frontier_far_edge"), "old x=130 frontier_far_edge trigger removed")
	var minimap: Minimap = _scene.get_node("Minimap")
	# Mira's chain
	_ql.accept_quest("hold_the_line")
	var objs := MapMarkers.objectives(self)
	var supply := _trigger("supply_camp")
	_check(objs.size() == 1 and (objs[0]["pos"] as Vector3).distance_to(supply.global_position) < 0.1,
		"Hold the Line: map objective on the Supply Camp")
	_messages.clear()
	await _walk_into(supply)
	_check(_messages.has("Entering: Supply Camp") and _messages.any(func(m: String) -> bool: return m.begins_with("Hold the Line --")),
		"entering the Supply Camp announces it and the quest there (%s)" % str(_messages))
	_check(minimap.location_name(_player.global_position) == "Supply Camp", "minimap location reads 'Supply Camp'")
	for i in 4:
		_ql.record_kill("gun_drone")
	var turn_in := MapMarkers.objectives(self)
	var giver := _npc(String(QuestData.get_quest_data("hold_the_line").giver))
	_check(turn_in.size() == 1 and turn_in[0]["turn_in"] and giver != null and (turn_in[0]["pos"] as Vector3).distance_to(giver.global_position) < 0.1,
		"ready to turn in: the marker moves to its giver at Breaker's Yard (%s)" % QuestData.get_quest_data("hold_the_line").giver)
	_ql.turn_in("hold_the_line")
	_ql.accept_quest("ghosts_in_the_machine")
	objs = MapMarkers.objectives(self)
	_check(objs.size() == 1 and (objs[0]["pos"] as Vector3).distance_to(_trigger("foundry").global_position) < 0.1,
		"Ghosts in the Machine: map objective on the Foundry Ruins (the deep camp with the Heavy)")
	_ql.record_kill("heavy_drone")
	_ql.loot_quest_item("Drone Memory Core")      # (its memory core: looted off the wreck)
	_ql.turn_in("ghosts_in_the_machine")
	await _location_quest("what_the_drones_saw", "perimeter_edge")
	# 2D side quests at the zone's POIs
	await _location_quest("static", "sensor_array")
	await _location_quest("the_empty_bunk", "worker_camp")
	_check(minimap.location_name(GATE) == MapMarkers.ZONE_NAME and minimap.location_name(Vector3.ZERO) == "Ashfall Station",
		"minimap location: gate road = '%s', centre = 'Ashfall Station'" % MapMarkers.ZONE_NAME)

	print("[zone] ---- minimap + zone map")
	_check(MapMarkers.map_texture() != null and MapMarkers.map_texture().get_height() == 1600 and MapMarkers.map_texture().get_width() == 2240,
		"map image loaded (2240 x 1600 px: the zone's 840 x 600 m)")
	var mm_panel := minimap.find_child("Panel", true, false) as Control
	var vp := root.get_visible_rect().size
	_check(mm_panel != null and mm_panel.get_global_rect().end.x > vp.x - 40.0 and mm_panel.get_global_rect().position.y < 40.0,
		"minimap sits top right (%s in %s)" % [mm_panel.get_global_rect() if mm_panel else "none", vp])
	var zmap: ZoneMap = _scene.get_node("ZoneMap")
	_check(not zmap.is_open(), "zone map starts closed")
	await _press(KEY_M)
	await process_frame
	_check(zmap.is_open(), "M opens the zone map")
	var inside := 0
	for poi in MapMarkers.pois(self):
		inside += int(zmap.map_rect().has_point(zmap.world_to_screen(poi["pos"])))
	_check(inside == POI_COUNT and zmap.map_rect().has_point(zmap.world_to_screen(_player.global_position)),
		"all %d POIs and the player fall on the map (%d)" % [POI_COUNT, inside])
	_check(MapMarkers.camps(self).size() >= 7, "drone camps listed for the map (%d)" % MapMarkers.camps(self).size())
	await _press(KEY_ESCAPE)
	await process_frame
	_check(not zmap.is_open(), "Esc closes the zone map")
	await _press(KEY_M)
	await process_frame
	await _press(KEY_M)
	await process_frame
	_check(not zmap.is_open(), "M toggles it closed again")

	print("[zone] ---- atmosphere across the zone")
	var atmo := _scene.get_node("Atmosphere")
	_check(atmo.dust_anchor_count() > 150, "dust anchors over the zone (%d)" % atmo.dust_anchor_count())
	for spot in [GATE, _trigger("perimeter_edge").global_position, _trigger("sensor_array").global_position, _trigger("hauler_wreck").global_position]:
		_player.global_position = spot + Vector3.UP * 2.0
		for i in 45:
			await physics_frame
		var near := 0
		for c in atmo.get_children():
			if c is GPUParticles3D and String(c.name).begins_with("DustWisps_") and c.emitting \
					and MapMarkers.flat(c.global_position).distance_to(MapMarkers.flat(spot)) < Atmosphere.DUST_RADIUS + 1.0:
				near += 1
		_check(near == Atmosphere.DUST_POOL, "dust wisps follow the player: %d/%d around %s" % [near, Atmosphere.DUST_POOL, spot.snappedf(1)])
		_check(atmo.ash.amount_ratio > 0.5, "ash falling at %s (ratio %.2f)" % [spot.snappedf(1), atmo.ash.amount_ratio])
	_check(atmo.has_node("Smoke_Foundry_Furnace_1") and atmo.has_node("Smoke_Foundry_Furnace_2") and atmo.has_node("Smoke_WorkerCamp_FirePit_Ash"),
		"smoke from the Foundry Ruins furnaces and the Worker Camp fire pit")
	var pulsing := 0
	for i in range(1, 40):
		var lamp := zone.get_node_or_null("Zone_RoadBeacon_%02d_Lamp" % i) as MeshInstance3D
		pulsing += int(lamp != null and lamp.material_override != null)
	var lights := zone.find_children("Light_ZoneBeacon_*", "Light3D", true, false)
	_check(pulsing == 39 and lights.all(func(l: Node) -> bool: return l.has_meta("flicker")),
		"zone beacons pulse (%d/39 lamps, %d lights)" % [pulsing, lights.size()])
	var g0: float = atmo.gust
	await _wait_s(3.0)
	_check(absf(atmo.gust - g0) > 0.0005 and atmo.gust > 0.6 and atmo.gust < 1.5, "wind gusts vary (%.2f -> %.2f)" % [g0, atmo.gust])

	_ql.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[zone] all ok: ", _ok)
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ helpers

func _location_quest(quest_id: String, location: String) -> void:
	_ql.accept_quest(quest_id)
	var t := _trigger(location)
	var objs := MapMarkers.objectives(self).filter(func(o: Dictionary) -> bool: return o["quest_id"] == quest_id)
	_check(objs.size() == 1 and (objs[0]["pos"] as Vector3).distance_to(t.global_position) < 0.1,
		"%s: map objective on %s" % [QuestData.get_quest_data(quest_id)["title"], t.display_name])
	await _walk_into(t)
	_check(_ql.get_state(quest_id) == QuestLog.STATE_COMPLETE, "%s completes at %s" % [QuestData.get_quest_data(quest_id)["title"], t.display_name])
	_ql.turn_in(quest_id)
	_player.global_position = GATE
	for i in 5:
		await physics_frame


func _walk_into(t: QuestTrigger3D) -> void:
	_player.global_position = GATE
	for i in 5:
		await physics_frame
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			t.global_position + Vector3.UP * 30.0, t.global_position + Vector3.DOWN * 60.0, 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else t.global_position) + Vector3.UP * 0.5
	for i in 20:
		await physics_frame


func _trigger(id: String) -> QuestTrigger3D:
	for t in get_nodes_in_group(&"quest_location"):
		if t.location_id == id:
			return t
	return null


func _npc(display_name: String) -> Node3D:
	for n in get_nodes_in_group(&"interactable"):
		if String(n.get("display_name")) == display_name:
			return n
	return null


func _press(key: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame


func _wait_s(seconds: float) -> void:
	await create_timer(seconds).timeout


## Full-length path query: map_get_path() stops searching after 4096 polygons (Godot's default), which a 0.25 m-cell
## navmesh hits on routes over ~250 m; drones never path that far (leash), so lift the cap to test connectivity.
## Kassius' rig on the SW canyon's flat floor (zone_terrain.py FLOORS, zone_pois.py): it used to stand at the lowest point
## of a lumpy road-end ramp, sunk ~4 m into the rest.
func _kassius_rig(zone: Node3D, space: PhysicsDirectSpaceState3D, map: RID, gate: Vector3) -> void:
	print("[zone] ---- Kassius' rig")
	var pad := zone.get_node_or_null("KassiusRig_Pad") as MeshInstance3D
	var hull := zone.get_node_or_null("KassiusRig_Hull") as MeshInstance3D
	_check(pad != null and hull != null, "Kassius' rig has its deck pad and hull")
	if pad == null or hull == null:
		return
	var box := pad.global_transform * pad.get_aabb()          # (world AABB of the pad: its top and footprint)
	var ab := pad.get_aabb()
	var x := pad.global_basis.x.normalized()                  # pad axes on the ground
	var z := pad.global_basis.z.normalized()
	var c := pad.global_transform * ab.get_center()
	var hx := ab.size.x * 0.5
	var hz := ab.size.z * 0.5
	var floor_y: Array[float] = []
	var walk: Array[Vector3] = []
	for side in [[x, hx], [-x, hx], [z, hz], [-z, hz]]:
		var along: Vector3 = side[0]
		var other := z if absf(along.dot(x)) > 0.5 else x
		for t in [-0.6, 0.0, 0.6]:
			var o: Vector3 = c + along * (float(side[1]) + 1.2) + other * t * (hz if other == z else hx)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(o.x, box.end.y + 20.0, o.z), Vector3(o.x, box.position.y - 20.0, o.z), 1))
			floor_y.append(hit.position.y if hit else -INF)
		walk.append(c + along * (float(side[1]) + 1.4))
	var lo: float = floor_y.min()
	var hi: float = floor_y.max()
	var top := box.end.y
	var hull_base := (hull.global_transform * hull.get_aabb()).position.y
	_check(hi - lo < 0.25, "the canyon floor round the rig's pad is level (%.2f..%.2f m)" % [lo, hi])
	_check(top - hi > 0.05 and top - lo < 0.45 and hull_base > top - 0.05,
		"the pad sits on the floor (top %.2f m over it) and the hull stands on the pad (base %.2f, pad top %.2f): not sunk" % [top - lo, hull_base, top])
	var around := 0
	for w in walk:
		var on := NavigationServer3D.map_get_closest_point(map, w)
		var path := _path(map, gate, on)
		if MapMarkers.flat(on).distance_to(MapMarkers.flat(w)) < 0.8 and path.size() > 1 and MapMarkers.flat(path[path.size() - 1]).distance_to(MapMarkers.flat(w)) < 1.5:
			around += 1
		else:
			print("   no walkway at ", w, " (navmesh ", on, ")")
	_check(around == 4, "a walkway round the rig on all four sides, reachable from the gate (%d/4)" % around)


## The enterable buildings and the secrets (tools/blender/zone_buildings.py): every marker the design names, the easter
## eggs, nav paths from the gate into every building (Vex's office upstairs, the Pump Station's hidden room, the
## secret canyon cave) and to every secret within reach (an echo log, cache or verse you can walk up to: 2.4 m),
## 1.8 m of headroom along those paths, dim interior lights, and the cracked wall that gives way.
func _buildings_and_secrets(zone: Node3D, space: PhysicsDirectSpaceState3D, map: RID, gate: Vector3) -> void:
	print("[zone] ---- buildings + secrets")
	var want := ["POI_WorkersBlock", "POI_PumpStation", "POI_RelayStation", "POI_QuarantineClinic", "BossSpawn_Vex", "Secret_PumpRoom",
		"Secret_CanyonCave", "RareSpawn_1", "Easter_LoneDrone"]
	for i in range(1, 13):
		want.append("EchoLog_%d" % i)
	for i in range(1, 7):
		want.append("Cache_%d" % i)
	for i in range(1, 6):
		want.append("KassiusVerse_%d" % i)
	var looters := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LooterSpawn_"))
	var missing := want.filter(func(n: String) -> bool: return not zone.has_node(n))
	_check(missing.is_empty() and looters.filter(func(n: Node) -> bool: return String(n.name).begins_with("LooterSpawn_WB_")).size() >= 4
		and looters.filter(func(n: Node) -> bool: return String(n.name).begins_with("LooterSpawn_PS_")).size() >= 3,
		"the buildings' markers, 12 echo logs, 6 caches, 5 Kassius verses, the secret cave, Ashjaw's lair (missing %s; %d looter spawns)" % [missing, looters.size()])
	var named := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("POI_")).map(func(n: Node) -> String: return String(n.name).trim_prefix("POI_"))
	var no_disc := named.filter(func(k: String) -> bool: return not zone.has_node("Discovery_" + k))
	_check(no_disc.is_empty() and zone.has_node("Discovery_CanyonCave"), "a Discovery_ trigger empty at every named location (%d; missing %s)" % [
		zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Discovery_")).size(), no_disc])
	var eggs := ["PumpStation_Graffiti_NoCol", "Easter_SkeletonFisher", "Easter_SkeletonFisher_FishingRod", "DryReservoir_Walls",
		"Easter_LoneDrone_Body", "WorkersBlock_CrackedWall_Breakable", "Terrain_SecretCave_Dome", "SecretCave_CollapsedRock"]
	_check(eggs.all(func(n: String) -> bool: return zone.has_node(n)), "easter eggs: TANK WRAITH graffiti, the skeleton fisher at the dry reservoir, the lone drone %s" % [
		eggs.filter(func(n: String) -> bool: return not zone.has_node(n))])
	# walkable: nav paths from the gate, arriving where the marker is (secrets: within reach)
	var bad := PackedStringArray()
	var low := PackedStringArray()
	var targets := ["BossSpawn_Vex", "Secret_PumpRoom", "Secret_CanyonCave", "RareSpawn_1"] + looters.map(func(n: Node) -> String: return String(n.name))
	var secrets := want.filter(func(n: String) -> bool: return n.begins_with(("EchoLog_")) or n.begins_with("Cache_") or n.begins_with("KassiusVerse_"))
	for n: String in targets + secrets:
		if n == "Cache_1":
			continue                        # (behind the cracked wall: below)
		var p := (zone.get_node(n) as Node3D).position
		var reach := 2.4 if n in secrets else 1.5
		var path := _reach_path(map, gate, p, reach)
		if path.is_empty():
			bad.append("%s at %s" % [n, p])
			continue
		# headroom: the last 30 m of the path (the building / cave part) under 1.85 m of free space
		var walked := 0.0
		for i in range(path.size() - 1, 0, -1):
			var seg := path[i - 1].distance_to(path[i])
			for k in int(seg / 0.5) + 1:
				var q := path[i].lerp(path[i - 1], minf(1.0, k * 0.5 / maxf(seg, 0.001)))
				# (navmesh points ride ~0.35 m over the floor: free to q + 1.5 is 1.85 m over the floor)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.1, q + Vector3.UP * 1.5, 1)).is_empty():
					low.append("%s at %s" % [n, q])
					break
			walked += seg
			if walked > 30.0 or low.size() > 0 and low[-1].begins_with(n):
				break
	_check(bad.is_empty(), "nav paths from the gate into every building (Vex's office upstairs, the hidden pump room, the secret cave) and to every secret (%d targets; %s)" % [
		targets.size() + secrets.size() - 1, bad])
	_check(low.is_empty(), "1.8 m of headroom along every one of those paths (%s)" % [low.slice(0, 4)])
	# dim interior light: a few low lamps in every building
	var dim := {}
	for n in zone.get_children():
		var s := String(n.name)
		for b in ["WorkersBlock", "PumpStation", "RelayStation", "QuarantineClinic"]:
			if n is OmniLight3D and s.begins_with("Light_" + b):
				dim[b] = (dim.get(b, []) as Array) + [(n as OmniLight3D).light_energy]
	_check(dim.size() == 4 and dim.values().all(func(e: Array) -> bool: return e.size() >= 2 and e.max() < 1.5),
		"every building is lit, dimly (lamp energies %s)" % [dim])
	# the cracked wall: it blocks the closet, F kicks it in, then the way to Cache_1 is open
	var bw := _scene.find_child("Breakable_WorkersBlock_CrackedWall", true, false) as BreakableWall
	var wall := zone.get_node_or_null("WorkersBlock_CrackedWall_Breakable") as MeshInstance3D
	var cache_p := (zone.get_node("Cache_1") as Node3D).position + Vector3.UP * 0.9      # (over the lockbox: the ray ends in the closet)
	var outside := Vector3.ZERO
	if wall:
		var c := (wall.global_transform * wall.get_aabb()).get_center()
		outside = Vector3(c.x, cache_p.y, c.z) + (Vector3(c.x, 0, c.z) - Vector3(cache_p.x, 0, cache_p.z)).normalized() * 1.5
	var blocked_before := wall != null and not space.intersect_ray(PhysicsRayQueryParameters3D.create(outside, cache_p, 1)).is_empty()
	if bw:
		bw.interact()
	for i in 3:
		await physics_frame
	var open_after := wall != null and space.intersect_ray(PhysicsRayQueryParameters3D.create(outside, cache_p, 1)).is_empty()
	_check(bw != null and blocked_before and open_after and not wall.visible,
		"the cracked wall hides Cache_1 (blocked %s) and gives way when kicked (open %s)" % [blocked_before, open_after])

## A nav path from `from` to somewhere you can stand within `reach` (flat) of `p`, at its own height (not the floor
## above or below): the navmesh round p sampled in rings, so a marker beside a rack or behind a vent still counts.
## Empty if there is none.
func _reach_path(map: RID, from: Vector3, p: Vector3, reach: float) -> PackedVector3Array:
	for r in [0.0, 0.7, 1.2, 1.8, reach]:
		for k in (1 if r == 0.0 else 12):
			var q: Vector3 = p + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * float(r) + Vector3.UP * 0.3
			var c := NavigationServer3D.map_get_closest_point(map, q)
			if absf(c.y - p.y) > 0.8 or MapMarkers.flat(c).distance_to(MapMarkers.flat(p)) > reach:
				continue
			var path := _path(map, from, c)
			if path.size() > 1 and path[path.size() - 1].distance_to(c) < 0.5:
				return path
	return PackedVector3Array()


func _path(map: RID, from: Vector3, to: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = from
	q.target_position = to
	q.path_search_max_polygons = 0
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path


func _length(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	return total


## The Cinder Rats' camps and patrols and the named / rare spawns (fixed levels by area, in and around the buildings:
## tools/verify_faction.gd checks them), not drone camps.
func _faction_camp(n: Node) -> bool:
	var s := String(n.name)
	return s.begins_with("Rats_") or s.begins_with("Roam_") or s.begins_with("Special_")


func _check(cond: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
