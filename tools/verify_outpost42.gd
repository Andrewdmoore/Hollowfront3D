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
##   QOL        every signed door / shop front (Door_* markers, fronts.json: tools/blender/outpost42_qol.py) has exactly
##              one role -- interior (a venue: its inside reachable from the arrival through its door), storefront (its
##              shopkeeper there and selling), closed (locked: F says so) -- and no other open-looking front is left;
##              the venues and shops named over their doors and on both maps, a directory at every tram stop, the
##              "[F] ..." prompt naming what F uses, auto-run, Ctrl-sprint in the sanctuary, the maglev's map
##   life       the station's hours (StationClock: more walkers where the hour wants them); chatter groups of 2-4 at
##              the baked spots near the player (MAX_GROUPS), talking in bubbles, the first line voiced up close (once,
##              then quiet for VOICE_GAP), let go when you walk off; reactions to the player only once they've earned
##              them; every ambient event starts near the player and cleans up after; a busker takes a tip; the
##              shops' keepers call out; the arcade, the holo-card tables, the drone races, the odd-jobs boards there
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
	await _qol()
	await _life()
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
	_check(RecallBeacon.has_beacon(), "Director Voss's Recall Beacon in the bags")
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
	await _goto(Vector3(55.2, 0.0, -55.2))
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
	await _goto(Vector3(0.0, 0.0, 142.9))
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
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)
	# each district's people come with it
	for group: Array in [[Vector3(61.3, 0.0, 61.2), ["O42_Trainer_Soldier", "O42_Trainer_Corpsman", "O42_Trainer_Operator"]],
			[Vector3(55.2, 0.0, -55.2), ["O42_Vendor_Armor", "O42_Vendor_Weapons", "O42_Vendor_General"]],
			[Vector3(41.9, 0.0, 136.6), ["O42_Bartender"]],
			[Vector3(-30.1, 0.0, -11.6), ["O42_Concierge"]],
			[Vector3(-22.9, 0.0, -143.9), ["O42_ShipTerminalAttendant", "O42_CeremonySpeaker"]]]:
		await _goto(group[0])
		await _frames(150)
		var missing: Array = (group[1] as Array).filter(func(s: String) -> bool: return _city.people.npc(s) == null)
		_check(missing.is_empty(), "%s spawned with their district%s" % [", ".join(group[1]), (" (missing " + ", ".join(missing) + ")") if not missing.is_empty() else ""])
	var ab: Npc3D = _city.people.npc("O42_Vendor_Armor")
	_check(ab == null or Vendor.is_vendor("O42_Vendor_Armor"), "Aegis Outfitters sells (data/vendors.json)")
	_check(Talents.trainer_class("O42_Trainer_Soldier") == "soldier" and Talents.is_master("O42_Trainer_Soldier"), "the Soldier master trainer teaches every rank")
	_check(not Professions.taught_by("O42_ProfTrainer_Cooking").is_empty(), "the Cooking master trains cooks")


# ------------------------------------------------------------------ the tram

func _qol() -> void:
	print("[o42] QOL: doors, venues, shops, wayfinding")
	var fronts: Array = Outpost42City._json(Outpost42City.DIR + "fronts.json").get("fronts", [])
	var doors := _city.marker_names("Door_")
	var roles := {"interior": 0, "storefront": 0, "closed": 0}
	var bad: Array[String] = []
	for n in doors:
		var r := String(_city.marker_props(n).get("role", ""))
		if roles.has(r):
			roles[r] += 1
		else:
			bad.append("%s (%s)" % [n, r])
	_check(bad.is_empty() and doors.size() >= 100, "every one of the %d signed doors and shop fronts has exactly one role: %d interiors, %d storefronts, %d closed%s" % [
		doors.size(), roles.interior, roles.storefront, roles.closed, (" -- not: " + ", ".join(bad)) if not bad.is_empty() else ""])
	var unlisted: Array[String] = []
	for f: Dictionary in fronts:
		var m := String(f.get("marker", ""))
		if not _city.has_marker(m) or String(_city.marker_props(m).get("role", "")) != String(f.get("role", "")):
			unlisted.append(m)
	_check(fronts.size() == doors.size() and unlisted.is_empty(), "the inventory's %d fronts (fronts.json) are the %d Door markers, roles matching%s" % [
		fronts.size(), doors.size(), (" -- not: " + ", ".join(unlisted.slice(0, 8))) if not unlisted.is_empty() else ""])
	var named := ["EventHorizon", "GambitLounge", "RetroDiner", "Karaoke"]
	var missing := named.filter(func(v: String) -> bool:
		return not _city.has_marker("Door_" + v) or String(_city.marker_props("Door_" + v).get("role", "")) != "interior" or not _city.has_marker("Venue_" + v))
	_check(missing.is_empty(), "the named venues are walk-in interiors: The Event Horizon, The Gambit Lounge, The Retro Diner, Starlight Karaoke%s" % (
		(" (not " + ", ".join(missing) + ")") if not missing.is_empty() else ""))
	# every interior: its inside reached from the arrival, through its door
	var nm := load(Outpost42City.DIR + "nav.res") as NavigationMesh
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	NavigationServer3D.map_set_link_connection_radius(map, 4.0)
	var spawn: Vector3 = (_city.markers["Spawn_Arrival"].xform as Transform3D).origin
	for i in 400:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_closest_point(map, spawn) != Vector3.ZERO:
			break
	var links: Array[RID] = (load("res://tools/bake_o42_nav.gd") as GDScript).links_for(_city, map)
	for i in 120:
		await physics_frame
	var shut: Array[String] = []
	for n in doors:
		var pr := _city.marker_props(n)
		if String(pr.get("role", "")) != "interior":
			continue
		var v := "Venue_" + String(pr.get("venue", ""))
		if not _city.has_marker(v):
			shut.append("%s (no %s)" % [n, v])
			continue
		var inside: Vector3 = (_city.markers[v].xform as Transform3D).origin
		var door: Vector3 = (_city.markers[n].xform as Transform3D).origin
		var into := (inside - door) * Vector3(1, 0, 1)
		var got := false
		var why := "no floor inside"
		for r: float in [0.0, 1.5, 3.0, 4.0]:               # (its floor round the middle: the middle may be a table)
			for k in (1 if r == 0.0 else 8):
				var probe := inside + Vector3(cos(TAU * k / 8.0), 0.0, sin(TAU * k / 8.0)) * r
				var target := NavigationServer3D.map_get_closest_point(map, probe)
				if Vector2(target.x - probe.x, target.z - probe.z).length() > 1.0 or (target - door).dot(into.normalized()) < 1.0:
					continue
				var qp := NavigationPathQueryParameters3D.new()
				qp.map = map
				qp.start_position = spawn
				qp.target_position = target
				qp.path_search_max_polygons = 0
				var res := NavigationPathQueryResult3D.new()
				NavigationServer3D.query_path(qp, res)
				var p := res.path
				var through := INF
				for j in range(1, p.size()):
					through = minf(through, Geometry3D.get_closest_point_to_segment(door, p[j - 1], p[j]).distance_to(door))
				if p.size() >= 2 and p[p.size() - 1].distance_to(target) <= 1.5 and through <= float(pr.get("width", 3.0)) * 0.5 + 1.5:
					got = true
					break
				why = "path ends %.1f m short, %.1f m from the door" % [p[p.size() - 1].distance_to(target) if p.size() > 0 else INF, through]
			if got:
				break
		if not got:
			shut.append("%s (%s)" % [n, why])
	_check(shut.is_empty() and roles.interior >= 4, "every interior (%d) is reachable from the arrival, in through its door%s" % [roles.interior,
		(": not " + ", ".join(shut)) if not shut.is_empty() else ""])
	for l in links:
		NavigationServer3D.free_rid(l)
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)
	# storefronts: a shopkeeper at each, in the roster and selling
	var cfg := CharacterCatalog.config()
	var by_marker := {}
	for section in cfg.get_sections():
		by_marker[String(cfg.get_value(section, "marker", ""))] = section
	var no_keeper: Array[String] = []
	for n in doors:
		var pr := _city.marker_props(n)
		if String(pr.get("role", "")) != "storefront":
			continue
		var vend := String(pr.get("vendor", ""))
		var sec := String(by_marker.get(vend, ""))
		var far := INF
		if _city.has_marker(vend):
			var a: Vector3 = (_city.markers[vend].xform as Transform3D).origin
			var b: Vector3 = (_city.markers[n].xform as Transform3D).origin
			far = Vector2(a.x - b.x, a.z - b.z).length()
		var flavor := String(pr.get("shop", "")) in ["flavor", "tickets"]
		if sec == "" or (not flavor and not Vendor.is_vendor(sec)) or far > 8.0:		# (a carved shop's keeper stands deeper in)
			no_keeper.append("%s (%s %.1f m)" % [n, vend, far])
	_check(no_keeper.is_empty(), "every storefront (%d) has its shopkeeper behind the counter, selling (the flavour shops: a keeper to talk to)%s" % [roles.storefront,
		(": not " + ", ".join(no_keeper)) if not no_keeper.is_empty() else ""])
	# the city's open: few shop fronts still shut, each with a reason; every open shop's keeper reached from the arrival
	var shut_shops := 0
	for n in doors:
		var pr := _city.marker_props(n)
		if String(pr.get("role", "")) == "closed" and String(pr.get("label", "")) in ["CLOSED", "BACK SOON", "RENOVATION"]:
			shut_shops += 1
	var share := float(shut_shops) / maxf(1.0, shut_shops + roles.storefront)
	_check(roles.storefront >= 60 and share <= 0.16, "the city's open: %d shops, %d shut (%.0f%%; BACK SOON, under renovation)" % [roles.storefront, shut_shops, share * 100.0])
	var talk: Dictionary = Outpost42City._json(Outpost42City.DIR + "routes.json").get("npc_talk", {})
	var unreached: Array[String] = []
	for n in doors:
		var pr := _city.marker_props(n)
		if String(pr.get("role", "")) == "storefront" and not talk.has(String(pr.get("vendor", ""))):
			unreached.append(String(pr.get("vendor", "")))
	_check(unreached.is_empty(), "every open shop's keeper can be walked up to from the arrival (the nav bake's talk spots)%s" % (
		(": not " + ", ".join(unreached.slice(0, 8))) if not unreached.is_empty() else ""))
	var kinds := {}
	for n in doors:
		var pr := _city.marker_props(n)
		if String(pr.get("role", "")) == "storefront":
			kinds[String(_city.marker_props(String(pr.get("vendor", ""))).get("business", pr.get("shop", "")))] = true
	_check(kinds.size() >= 14, "%d kinds of business round the city (%s)" % [kinds.size(), ", ".join(kinds.keys())])
	_check(Vendor.is_vendor("O42_Cook_Diner") and Vendor.is_vendor("O42_KaraokeHost"), "the diner's cook sells food, the karaoke host drinks")
	# closed fronts: locked, and F says so
	var locked := _city.get_tree().get_nodes_in_group(&"o42_door")
	_check(locked.size() == roles.closed, "a locked door at every closed front (%d of %d)" % [locked.size(), roles.closed])
	var said := []
	var grab := func(text: String, _kind: String) -> void: said.append(text)
	_ql.notify.connect(grab)
	if not locked.is_empty():
		var d := locked[0] as Node3D
		var npcs := _city.marker_names("NPC_")
		for l: Node3D in locked:		# (one with nobody else to talk to beside it)
			var alone := true
			for n in npcs:
				if (_city.markers[n].xform as Transform3D).origin.distance_to(_city.to_local(l.global_position)) < 5.0:
					alone = false
					break
			if alone:
				d = l
				break
		await _goto(_city.to_local(d.global_position))
		_player.global_position = d.global_position
		await _frames(5)
		var near := Interaction.instance().nearest_in_range()
		var prompt := Interaction.prompt_text(near)
		_check(near == d or near is O42Doors.O42LockedDoor, "standing at a closed front, F tries its door (%s)" % prompt)
		_check(prompt.begins_with("[F]") and Interaction.instance().focus == near, "the HUD prompt names it: \"%s\"" % prompt)
		near.interact()
		_check(not said.is_empty() and String(said[-1]).contains("locked"), "\"%s\"" % (said[-1] if not said.is_empty() else "(nothing)"))
	_ql.notify.disconnect(grab)
	# the names over the doors; the maps
	var signs := _city.get_tree().get_nodes_in_group(&"o42_door_sign").size()
	_check(signs == roles.interior + roles.storefront, "every venue and shop named over its entrance (%d signs)" % signs)
	var marks := MapMarkers.city_marks(_city)
	var counts := {}
	for mk in marks:
		counts[mk.kind] = int(counts.get(mk.kind, 0)) + 1
	_check(MapMarkers.city_texture() != null and int(counts.get("venue", 0)) == roles.interior and int(counts.get("shop", 0)) + int(counts.get("shop_flavor", 0)) == roles.storefront \
		and int(counts.get("tram", 0)) == 8, "the city's map: %d venue, %d shop, %d tram and %d directory icons, each named" % [
		int(counts.get("venue", 0)), int(counts.get("shop", 0)), int(counts.get("tram", 0)), int(counts.get("kiosk", 0))])
	var kiosks := _city.get_tree().get_nodes_in_group(&"o42_kiosk")
	_check(kiosks.size() == 8, "a directory kiosk at every tram stop (%d)" % kiosks.size())
	var zm := ZoneMap.find(self)
	if zm and not kiosks.is_empty():
		(kiosks[0] as Node).interact()
		_check(zm.is_open() and zm.get("_here") != Vector3.INF, "its directory opens the city's map, you-are-here")
		zm.close()
	# movement: auto-run, sprint
	await _goto(Vector3(60.0, 0.0, -42.0))
	_player.set("auto_run", false)
	var ev := InputEventAction.new()
	ev.action = &"auto_run"
	ev.pressed = true
	_player.call("_unhandled_key_input", ev)
	var p0 := _player.global_position
	for i in 40:
		await physics_frame
	_check(bool(_player.get("auto_run")) and _player.global_position.distance_to(p0) > 2.0, "auto-run (R / Num Lock) runs on by itself (%.1f m)" % _player.global_position.distance_to(p0))
	_player.call("_unhandled_key_input", ev)
	_check(not bool(_player.get("auto_run")), "pressed again, it stops")
	Input.action_press(&"sprint")
	var spr: bool = _player.call("sprinting")
	Input.action_release(&"sprint")
	_check(spr, "Ctrl sprints in the sanctuary")
	# the maglev's map
	_city.tram.open_map("pick", 0)
	await _frames(3)
	var tm := _city.get_tree().get_first_node_in_group(&"tram_map")
	_check(tm != null and tm.find_children("Stop_*", "Button", true, false).size() == 8, "the maglev's map: a button for each of the 8 stops")
	if tm:
		tm.free()


func _life() -> void:
	print("[o42] a living city")
	var life: O42Life = _city.get_node_or_null("O42Life")
	_check(life != null and _city.get_node_or_null("CityJobs") != null and _city.get_node_or_null("DroneRace") != null, "O42Life, CityJobs, DroneRace in the city")
	if life == null:
		return
	# the station's hours
	StationClock.pin(8.0)
	var morning := StationClock.crowd_per_route("Boulevards_Arch")
	var morning_res := StationClock.crowd_per_route("ResidentialRing")
	StationClock.pin(23.0)
	_check(StationClock.phase() == "night" and StationClock.crowd_per_route("LeisureDeck") > StationClock.crowd_per_route("ResidentialRing")
		and morning > StationClock.crowd_per_route("Boulevards_Arch") and StationClock.sitters("LeisureDeck") > StationClock.sitters("CommerceRing"),
		"the hours: commuters on the boulevards at 08:00 (%d a route), the Leisure Deck busy and the homes quiet at 23:00 (%d vs %d)" % [
		morning, StationClock.crowd_per_route("LeisureDeck"), StationClock.crowd_per_route("ResidentialRing")])
	_check(morning_res >= 1, "(nobody's street is empty)")
	StationClock.pin(13.0)
	var spots := 0
	for k: String in life.spots:
		spots += (life.spots[k] as Array).size()
	_check(spots >= 30, "%d chatter spots baked beside the routes" % spots)
	# chatter: stand near a spot in the Commerce Ring, a group gathers and talks
	var spot: Vector3 = (life.spots.get("CommerceRing", []) as Array)[0] if not (life.spots.get("CommerceRing", []) as Array).is_empty() else Vector3.INF
	if spot == Vector3.INF:
		_check(false, "a chatter spot in the Commerce Ring")
		return
	await _goto(spot + Vector3(4.0, 0.0, 0.0))
	life.end_event()
	for i in 120:                            # (a group gathers)
		await process_frame
		if not life.active_groups().is_empty():
			break
	var gs := life.active_groups()
	_check(not gs.is_empty() and gs.size() <= O42Life.MAX_GROUPS and gs.all(func(g: Dictionary) -> bool: return int(g.size) >= 2 and int(g.size) <= 4),
		"chatter: %d groups of 2-4 people near the player (at most %d)" % [gs.size(), O42Life.MAX_GROUPS])
	var near_g: Dictionary = {}
	for g: Dictionary in gs:
		if near_g.is_empty() or (g.at as Vector3).distance_to(_player.global_position) < (near_g.at as Vector3).distance_to(_player.global_position):
			near_g = g
	if near_g.is_empty():
		return
	_player.global_position = (near_g.at as Vector3) + Vector3(2.5, 0.2, 0.0)     # (stand beside them, listening)
	var vo := VoiceOver.instance()
	vo.stop()
	life._voice_t = 0.0
	life.groups[near_g.key].line = 0
	life.groups[near_g.key].voiced = false
	life.groups[near_g.key].t = 0.2
	var said: Array[String] = []
	var voiced := false
	var most_bubbles := 0
	var cb: Node = root.find_child("ChatBox", true, false)
	var t_end := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < t_end:
		await process_frame
		var g: Dictionary = life.groups.get(near_g.key, {})
		if g.is_empty():
			break
		var last := String(g.get("last", ""))
		if last != "" and not said.has(last):
			said.append(last)
		voiced = voiced or (vo.is_speaking() and vo.current_voice != "")
		if cb:
			most_bubbles = maxi(most_bubbles, (cb.bubbles() as Array).size())
		if said.size() >= 3 and voiced:
			break
	_check(said.size() >= 3, "they talk: %s" % " / ".join(said.slice(0, 3)))
	_check(cb == null or most_bubbles > 0, "speech bubbles over them (%d)" % most_bubbles)
	_check(voiced, "a conversation's first line, voiced up close")
	var t0 := life._voice_t
	_check(t0 > O42Life.VOICE_GAP - 20.0, "then the voices rest (%.0f s before the next)" % t0)
	# reactions: only once earned
	var maw_ok := O42Life.needs_met("quest:into_the_underdeep")
	var convos := life.conversations().map(func(c: Dictionary) -> String: return String(c.id))
	_check(convos.has("maw") == maw_ok, "\"That's the one who killed The Maw...\" only once they have (%s)" % ("they have" if maw_ok else "not yet"))
	StationClock.pin(23.0)
	var night := life.conversations().map(func(c: Dictionary) -> String: return String(c.id))
	_check(night.has("karaoke") and not night.has("shift"), "night talk (karaoke) at night, not the morning shift's")
	StationClock.pin(13.0)
	# walking off lets them go
	var lent := (_city.people as Node).get("lent").size() as int
	await _goto(Vector3(0.0, 0.0, -150.0))
	for i in 10:
		await process_frame
	_check(life.active_groups().all(func(g: Dictionary) -> bool: return (g.at as Vector3).distance_to(_player.global_position) < O42Life.RELEASE_R + 5.0),
		"walking off, the far groups go back to the pool (%d lent before, %d now)" % [lent, (_city.people as Node).get("lent").size()])
	_check(_city.people.crowd_count() <= _city.people.MAX_CROWD, "everyone out (crowd and chatter) within the cap: %d of %d" % [_city.people.crowd_count(), _city.people.MAX_CROWD])
	# events: each starts near the player and cleans up
	await _goto(spot + Vector3(4.0, 0.0, 0.0))
	var pp := _city.to_local(_player.global_position)
	var ran: Array[String] = []
	for k in O42Life.EVENTS:
		if k == "drunk":
			continue
		life.end_event()
		for key: String in life.groups.keys():
			life._release(key)
		if life.start_event(k, pp):
			ran.append(k)
			for i in 30:
				await process_frame
			if k == "busker":
				var tip: Node = _city.get_node_or_null("Event_Busker_Tip")
				var c0 := _ql.credits
				_ql.credits = maxi(_ql.credits, 10)
				c0 = _ql.credits
				_check(tip != null and tip.tip() and _ql.credits == c0 - 5, "the street musician takes a 5-Credit tip")
			life.end_event()
	_check(ran.size() == O42Life.EVENTS.size() - 1, "ambient events near the player: %s" % ", ".join(ran))
	await _goto(_city.to_local(_city.marker_pos("Door_EventHorizon")) + Vector3(0.0, 0.0, -8.0))
	life.end_event()
	for key: String in life.groups.keys():
		life._release(key)
	_check(life.start_event("drunk", _city.to_local(_player.global_position)), "a drunk thrown out of the Event Horizon")
	var ws: Array = life.event.get("walkers", [])
	var t_out := Time.get_ticks_msec() + 6000          # (he stumbles out: a few seconds)
	while Time.get_ticks_msec() < t_out and ws.size() == 2 and (ws[1] as Node3D).global_position.distance_to(_city.marker_pos("Door_EventHorizon")) <= 2.0:
		await process_frame
	_check(ws.size() == 2 and (ws[1] as Node3D).global_position.distance_to(_city.marker_pos("Door_EventHorizon")) > 2.0, "out the door he goes")
	life.end_event()
	_check(life.event.is_empty() and _city.get_node_or_null("Event_Drone") == null, "and the event's gone after")
	# hawkers
	var hawked := false
	for section: String in _city.people.named:
		if String(_city.marker_props(String(_city.people.named[section].marker)).get("shop", "")) in ["food", "drink", "cyber"] and _city.people.named[section].node:
			var n: Node3D = _city.people.named[section].node
			await _goto(_city.to_local(n.global_position) + Vector3(2.0, 0.0, 2.0))
			life._hawk_t = 0.0
			for i in 30:
				await process_frame
			hawked = n.has_meta(&"said")
			break
	_check(hawked, "a shopkeeper calls out to the passer-by")
	# the things to do are there
	_check(_city.get_node_or_null("Panel_Arcade_Cabinet_1") != null and _city.get_node_or_null("Panel_HoloCard_Table_1") != null
		and _city.has_marker("Stage_Karaoke") and _city.get_node_or_null("DroneRace_Terminal") != null and _city.get_node_or_null("Panel_NoticeBoard_N") != null,
		"the arcade, the holo-card tables, karaoke, the drone races and the odd-jobs boards")
	StationClock.pin(-1.0)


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
	await _goto(Vector3(-0.1, 0.0, 114.2))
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
