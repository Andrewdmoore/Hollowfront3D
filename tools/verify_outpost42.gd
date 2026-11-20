extends SceneTree
## Outpost-42 in the game (docs/OUTPOST42.md), end to end, headless, in the real game scene:
##   export     the chunks, the library, the markers, the navmesh and the routes are there
##   travel up  handing Up the Well in to Milo flies the shuttle up: the city loaded, the player at Spawn_Arrival, the
##              Reaches hidden, the city's sky on, A Hero's Welcome taken
##   ceremony   walking onto the honoree's spot starts it; it ends with the quest handed in and a Recall Beacon
##   sanctuary  no hostile ability, no auto-attack
##   streaming  far districts out, near ones in (round the Docks, the Commerce Ring, the Leisure Deck); MultiMesh
##              placements and their collision with each chunk; the shadow budget kept
##   NPCs       every [O42_*] roster NPC on the navmesh, reachable from the arrival; each district's people spawn with
##              it (trainers, vendors, the bartender, the innkeeper, the ship terminal attendant)
##   tram       the trains run; boarding at the Docks station and riding to the Leisure Deck sets you down there
##   places     lifts, the pond (its own catches), a discovery, a secret passage, a cache, the sealed Spire
##   beacon     keyed to the Concourse it brings you up; keyed to Ashfall, home
##   travel down the Docks' shuttle: the player on Ashfall's pad, the city gone, the Reaches and its sky back
## Run: godot --headless --path . -s res://tools/verify_outpost42.gd     (exit 1 on a FAIL)

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _scene: Node3D
var _player: Node3D
var _city: Outpost42City
var _ql: QuestLog


func _initialize() -> void:
	if not TestEnv.start(self, "verify_outpost42"):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[o42]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	print("[o42] export")
	var manifest := Outpost42City._json(Outpost42City.DIR + "city.json")
	_check((manifest.get("chunks", []) as Array).size() >= 18, "%d chunks in city.json" % (manifest.get("chunks", []) as Array).size())
	_check(ResourceLoader.exists(Outpost42City.DIR + "lib.glb") and ResourceLoader.exists(Outpost42City.DIR + "tram.glb"), "lib.glb and tram.glb")
	_check(ResourceLoader.exists(Outpost42City.DIR + "nav.res") and FileAccess.file_exists(Outpost42City.DIR + "routes.json"), "the baked navmesh and the crowds' routes")
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(20)
	_player = _scene.get_node("TestPlayer3D")
	_ql = QuestLog.instance()
	ShuttleFlight.skip_cutscene = true
	await _travel_up()
	if _city == null:
		_finish()
		return
	await _ceremony()
	_sanctuary()
	await _streaming()
	await _npcs()
	await _tram()
	await _places()
	await _beacon()
	await _travel_down()
	_finish()


func _finish() -> void:
	ShuttleFlight.skip_cutscene = false
	RecallBeacon.instant = false
	Engine.time_scale = 1.0
	print("[o42] %s" % ("ALL OK" if _ok else "FAILED"))
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ travel up and the ceremony

func _travel_up() -> void:
	print("[o42] travel up")
	_ql.xp = PlayerStats.xp_for_level(14)
	_ql.stats_changed.emit()
	for q in ["the_sealed_tunnel", "into_the_underdeep"]:
		if QuestData.get_quest_data(q).is_empty():
			continue
		_ql._set_state(q, QuestLog.STATE_TURNED_IN, 1)
	_ql._set_state("up_the_well", QuestLog.STATE_COMPLETE, 1)
	var term := _scene.get_node_or_null("ShuttleTerminal_Ashfall")
	_check(term != null, "the shuttle's terminal stands at Ashfall's landing pad")
	_ql.turn_in("up_the_well")
	_check(_ql.get_state("a_heros_welcome") == QuestLog.STATE_ACTIVE, "Up the Well handed in: A Hero's Welcome taken")
	for i in 1200:                                  # (the hand-in launches the shuttle: the city loads behind it)
		await process_frame
		_city = Outpost42City.current(self)
		if _city and _city.inside and not ShuttleFlight.busy():
			break
	_check(_city != null and _city.inside, "the shuttle flew: the player is in Outpost-42")
	if _city == null:
		return
	var spawn := _city.marker_pos("Spawn_Arrival")
	_check(_player.global_position.distance_to(spawn) < 2.0, "at Spawn_Arrival on the Docks (%.1f m off)" % _player.global_position.distance_to(spawn))
	_check(not (_scene.get_node("Terrain") as Node3D).visible and not (_scene.get_node("Zone") as Node3D).visible, "the Ashen Reaches hidden")
	_check((_scene.get_node("WorldEnvironment") as WorldEnvironment).environment == _city.environment, "the city's sky and light")
	_check(_city.is_loaded("ArrivalDocks") and _city.is_loaded("GrandConcourse"), "the Docks and the always-loaded hub are in")
	await _frames(30)
	var floor_hit := _ray_down(spawn + Vector3.UP * 2.0)
	_check(not floor_hit.is_empty() and absf((floor_hit.position as Vector3).y - spawn.y) < 0.8, "solid floor under the arrival")


func _ray_down(from: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1)
	q.exclude = [(_player as CollisionObject3D).get_rid()]
	return _player.get_world_3d().direct_space_state.intersect_ray(q)


func _ceremony() -> void:
	print("[o42] ceremony")
	var cer: Node = _city.ceremony
	_check(cer != null and cer.pending(), "the ceremony is waiting")
	await _frames(10)
	var guests := _city.find_children("Audience_*", "", false, false).size()
	_check(guests >= 10, "an audience on the ceremony benches (%d)" % guests)
	var spot := _city.marker_pos("Ceremony_HonoreeSpot")
	_player.global_position = spot + Vector3.UP * 0.1
	await _frames(5)
	_check(cer.running, "stepping onto the honoree's spot starts the ceremony")
	_check(not _player.is_physics_processing(), "the player stands for it")
	await _frames(30)
	cer.skip()
	await _frames(5)
	_check(cer.done and _ql.flags.get("o42_ceremony_done", false), "the ceremony ends")
	_check(_ql.get_state("a_heros_welcome") == QuestLog.STATE_TURNED_IN, "A Hero's Welcome handed in")
	_check(RecallBeacon.has_beacon(), "Director Crane's Recall Beacon in the bags")
	_check(_player.is_physics_processing(), "free to explore")


func _sanctuary() -> void:
	print("[o42] sanctuary")
	var ab: AbilitySystem = _player.abilities
	var hostile: Ability = null
	for a in ab.known:
		if a.target_type == "enemy" and a.type != "auto_attack":
			hostile = a
			break
	_check(Outpost42City.in_sanctuary(self), "Outpost-42 is a sanctuary")
	if hostile:
		_check(not ab.use(hostile), "%s refused" % hostile.ability_name)
	ab.start_auto_attack()
	_check(not ab.auto_attack_enabled, "auto-attack refused")


# ------------------------------------------------------------------ streaming and people

func _goto(local: Vector3) -> void:
	_player.global_position = _city.to_global(local) + Vector3.UP * 0.2
	for i in 600:
		await process_frame
		_city.stream(local)
		var loading := _city.chunks.keys().filter(func(k: String) -> bool: return _city.chunks[k].state == "loading")
		if i > 20 and loading.is_empty():
			break
	await _frames(20)


func _streaming() -> void:
	print("[o42] streaming")
	await _goto(Vector3(69.3, 0.0, -69.3))
	_check(_city.is_loaded("CommerceRing"), "the Commerce Ring streams in round its streets")
	var mm_label := ""
	for m in _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is Minimap):
		await create_timer(0.6).timeout
		mm_label = String(m.get("_location").text)
	_check(_city.district_at(_player.global_position) == "The Commerce Ring" and (mm_label == "" or mm_label == "Outpost-42  ·  The Commerce Ring"),
		"the minimap reads \"%s\" (Outpost-42 and the district, not the Reaches)" % mm_label)
	# the longest district name fits the plate whole (shrunk, never clipped)
	for m in _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is Minimap):
		var longest := ""
		for d: String in ["The Arrival Docks", "The Residential Ring", "The Observation Lounge", "The Kessler Spire", "The Underdecks", "The Grand Concourse"]:
			if d.length() > longest.length():
				longest = d
		(m as Minimap).set_location("%s  ·  %s" % [Outpost42City.DISPLAY_NAME, longest])
		_check((m as Minimap).location_fits(), "the minimap's plate shows \"Outpost-42  ·  %s\" whole (font %d)" % [longest, (m as Minimap).location_font_size()])
	_check(not _city.is_loaded("LeisureDeck") and not _city.is_loaded("Underdecks"), "the Leisure Deck and the Underdecks stay out from there")
	var mm := (_city.chunks["CommerceRing"].node as Node3D).find_children("*", "MultiMeshInstance3D", true, false)
	var inst := 0
	for m in mm:
		inst += (m as MultiMeshInstance3D).multimesh.instance_count
	_check(mm.size() > 0 and inst > 20, "Commerce Ring's repeated pieces as MultiMesh (%d meshes, %d placements)" % [mm.size(), inst])
	var body := (_city.chunks["CommerceRing"].node as Node3D).find_child("InstanceCollision", true, false)
	_check(body != null and body.get_child_count() > 0, "the placements' collision (%d shapes)" % (body.get_child_count() if body else 0))
	await _goto(Vector3(0.0, 0.0, 184.9))
	_check(_city.is_loaded("LeisureDeck"), "the Leisure Deck streams in")
	_check(not _city.is_loaded("CommerceRing"), "the Commerce Ring streams out behind")
	_check(_city.shadowed_lights() <= Outpost42City.SHADOW_BUDGET, "at most %d lights cast shadows (%d)" % [Outpost42City.SHADOW_BUDGET, _city.shadowed_lights()])
	_check(_city.traffic != null and _city.traffic.flying() > 0, "ships fly past (%d)" % (_city.traffic.flying() if _city.traffic else 0))
	await _frames(120)
	_check(_city.people.crowd_count() > 5, "the Leisure Deck's crowd walks and sits (%d)" % _city.people.crowd_count())
	var fv := _city.find_children("FogVolume_*", "FogVolume", false, false).size()
	_check(fv >= 8 and _city.environment.volumetric_fog_enabled, "real volumetric fog in the districts (%d volumes)" % fv)


func _npcs() -> void:
	print("[o42] NPCs")
	var nm := load(Outpost42City.DIR + "nav.res") as NavigationMesh
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var spawn: Vector3 = (_city.markers["Spawn_Arrival"].xform as Transform3D).origin
	NavigationServer3D.map_set_link_connection_radius(map, 4.0)
	for i in 400:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_closest_point(map, spawn) != Vector3.ZERO:
			break
	var links: Array[RID] = (load("res://tools/bake_o42_nav.gd") as GDScript).links_for(_city, map)     # (the lifts, the passages)
	for i in 120:
		await physics_frame
	var spots: Dictionary = Outpost42City._json(Outpost42City.DIR + "routes.json").get("npc_spots", {})
	var talk: Dictionary = Outpost42City._json(Outpost42City.DIR + "routes.json").get("npc_talk", {})
	var cfg := CharacterCatalog.config()
	var total := 0
	var bad: Array[String] = []
	for section in cfg.get_sections():
		if not section.begins_with("O42_"):
			continue
		total += 1
		var m := String(cfg.get_value(section, "marker", ""))
		var at: Vector3 = (_city.markers[m].xform as Transform3D).origin
		if spots.has(m):
			var sp: Array = spots[m]
			at = Vector3(sp[0], sp[1], sp[2])
		if not talk.has(m):
			bad.append("%s (no spot to talk from)" % section)
			continue
		var t: Array = talk[m]
		var stand := Vector3(t[0], t[1], t[2])
		var qp := NavigationPathQueryParameters3D.new()
		qp.map = map
		qp.start_position = spawn
		qp.target_position = stand
		qp.path_search_max_polygons = 0
		var res := NavigationPathQueryResult3D.new()
		NavigationServer3D.query_path(qp, res)
		var p := res.path
		var flat := Vector2(stand.x - at.x, stand.z - at.z).length()
		if p.size() < 2 or p[p.size() - 1].distance_to(stand) > 1.5 or flat > 3.0 or absf(stand.y - at.y) > 1.6:
			bad.append("%s (%.1f m)" % [section, flat])
	_check(bad.is_empty(), "all %d of Outpost-42's people can be walked up to and talked to from the arrival%s (%d stand off unreachable markers: %s)" % [total,
		(": not " + ", ".join(bad)) if not bad.is_empty() else "", spots.size(), ", ".join(spots.keys())])
	for l in links:
		NavigationServer3D.free_rid(l)
	for l in links:
		NavigationServer3D.free_rid(l)
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)
	# each district's people come with it
	for group: Array in [[Vector3(76.4, 0.0, 76.4), ["O42_Trainer_Soldier", "O42_Trainer_Corpsman", "O42_Trainer_Operator"]],
			[Vector3(69.3, 0.0, -69.3), ["O42_Vendor_Armor", "O42_Vendor_Weapons", "O42_Vendor_General"]],
			[Vector3(51.9, 0.0, 174.7), ["O42_Bartender"]],
			[Vector3(-40.0, 0.0, -16.0), ["O42_Concierge"]],
			[Vector3(-28.3, 0.0, -184.9), ["O42_ShipTerminalAttendant", "O42_CeremonySpeaker"]]]:
		await _goto(group[0])
		await _frames(150)
		var missing: Array = (group[1] as Array).filter(func(s: String) -> bool: return _city.people.npc(s) == null)
		_check(missing.is_empty(), "%s spawned with their district%s" % [", ".join(group[1]), (" (missing " + ", ".join(missing) + ")") if not missing.is_empty() else ""])
	var ab: Npc3D = _city.people.npc("O42_Vendor_Armor")
	_check(ab == null or Vendor.is_vendor("O42_Vendor_Armor"), "Aegis Outfitters sells (data/vendors.json)")
	_check(Talents.trainer_class("O42_Trainer_Soldier") == "soldier" and Talents.is_master("O42_Trainer_Soldier"), "the Soldier master trainer teaches every rank")
	_check(not Professions.taught_by("O42_ProfTrainer_Cooking").is_empty(), "the Cooking master trains cooks")


# ------------------------------------------------------------------ the tram

func _tram() -> void:
	print("[o42] tram")
	var tram: Node = _city.tram
	_check(tram != null and tram.trains.size() >= 2 and tram.stations.size() == 8, "the maglev: %d trains, %d stations" % [tram.trains.size() if tram else 0, tram.stations.size() if tram else 0])
	var phi0: float = tram.trains[0].phi
	await create_timer(3.0).timeout
	var moved := false
	for tr: Dictionary in tram.trains:
		if tr.state == "move":
			moved = true
	_check(moved or not is_equal_approx(phi0, float(tram.trains[0].phi)), "the trains run")
	var from := -1
	var to := -1
	for i in tram.stations.size():
		if String(tram.stations[i].label).contains("DOCKS"):
			from = i
		if String(tram.stations[i].label).contains("LEISURE"):
			to = i
	await _goto(_city.to_local(tram.platform(from)))
	var plat: Vector3 = tram.platform(from)
	_check(absf(plat.y - _city.to_global(tram.stations[from].pos).y) < 1.6, "the Docks station's platform found (y %.1f)" % _city.to_local(plat).y)
	_player.global_position = plat + Vector3.UP * 0.1
	Engine.time_scale = 6.0
	tram.request(from, to)
	var boarded := false
	for i in 2400:
		await process_frame
		if tram.riding():
			boarded = true
		if boarded and not tram.riding():
			break
	Engine.time_scale = 1.0
	_check(boarded, "boarded the maglev at %s" % tram.stations[from].name)
	var dest: Vector3 = tram.platform(to)
	_check(not tram.riding() and _player.global_position.distance_to(dest) < 3.0, "rode it to %s and got off on its platform (%.1f m)" % [tram.stations[to].name, _player.global_position.distance_to(dest)])
	_check(_player.get("seat") == null and not bool(_player.get("seat_locked")), "standing on the platform, free to go")


# ------------------------------------------------------------------ places

func _places() -> void:
	print("[o42] places")
	var lifts := _city.find_children("Lift_*", "", false, false).size()
	_check(lifts >= 20, "lifts on every level (%d panels)" % lifts)
	var pond: FishingSpot = _city.places.pond
	_check(pond != null and pond.pool == "arboretum_pond", "the Arboretum pond is fishable")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var c := Angling.roll(rng, 20, "arboretum_pond")
	_check(String(c.get("pool", "")) == "arboretum_pond", "with its own catches (%s)" % String(c.get("name", "?")))
	_check(String(Angling.roll(rng, 20).get("pool", "pips_pool")) == "pips_pool", "Pip's pool keeps its own")
	await _goto((_city.markers["Discovery_GrandConcourse"].xform as Transform3D).origin)
	await _frames(10)
	_check(Secrets.is_discovered("O42_GrandConcourse"), "Discovered: %s" % Secrets.discovery_name("O42_GrandConcourse"))
	var hatch := _city.get_node_or_null("Secret_1")
	_check(hatch != null, "the Event Horizon's hatch")
	if hatch:
		await _goto((_city.markers["Secret_1"].xform as Transform3D).origin)
		await _city.places.use_passage(hatch)
		var exit := _city.marker_pos("Secret_1_Exit")
		await _frames(30)
		_check(_player.global_position.distance_to(exit) < 10.0 and absf(_city.to_local(_player.global_position).y - _city.to_local(exit).y) < 1.0, "down the hatch to the Pipeway's south end (%.1f m off, at y %.1f, exit y %.1f)" % [
			_player.global_position.distance_to(exit), _city.to_local(_player.global_position).y, _city.to_local(exit).y])
	var cache := _city.get_node_or_null("Inspect_Cache_1") as Inspectable
	if cache:
		var before := _ql.credits
		cache.interact()
		_check(Secrets.cache_opened(1, "o42cache") and _ql.credits > before, "a smugglers' stash opened (+%d Credits)" % (_ql.credits - before))
		if ReaderPanel.instance().has_method("close"):
			ReaderPanel.instance().close()
	var gate := _city.get_node_or_null("Barrier_SpireGate") as StaticBody3D
	_check(gate != null, "the Kessler Spire's gate is sealed")
	if gate:
		var xf: Transform3D = gate.global_transform
		var hit := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			xf.origin + xf.basis.z * 4.0, xf.origin - xf.basis.z * 4.0, 1))
		_check(not hit.is_empty(), "nobody walks through it")


# ------------------------------------------------------------------ the beacon and home

func _beacon() -> void:
	print("[o42] recall beacon")
	RecallBeacon.instant = true
	await _goto(Vector3(0.0, 0.0, 140.9))
	RecallBeacon.set_bind("outpost42")
	_ql.set_flag("recall_ready_at", 0.0)
	RecallBeacon.activate(_player)
	await _frames(30)
	var c := ShuttleFlight.concierge_point(_city)
	_check(_player.global_position.distance_to(c.origin) < 2.5, "keyed to the Concourse, the beacon brings you to the Concierge")
	_check(RecallBeacon.cooldown_left() > 0.0, "then it recharges")


func _travel_down() -> void:
	print("[o42] travel down")
	var t := _city.get_node_or_null("ShuttleTerminal_Docks")
	_check(t != null, "the shuttle home waits on the Docks")
	await ShuttleFlight.fly_down(self, _player)
	await _frames(10)
	_check(Outpost42City.current(self) == null, "the city is gone")
	_check(_player.global_position.distance_to(ShuttleFlight.landing_pad().origin) < 2.0, "the player on Ashfall's landing pad")
	_check((_scene.get_node("Terrain") as Node3D).visible and (_scene.get_node("Zone") as Node3D).visible, "the Ashen Reaches back")
	_check((_scene.get_node("WorldEnvironment") as WorldEnvironment).environment != null and not Outpost42City.in_sanctuary(self), "the Reaches' sky; no sanctuary")
	RecallBeacon.set_bind("ashfall")
	await _frames(5)
	_check(ShuttleTerminal.can_fly_up(), "the shuttle can fly up again any time")
