extends SceneTree
## Discovery and zone-interior check (headless): godot --headless --path . -s res://tools/verify_discovery.gd
## Runs in the test sandbox (tools/test_env.gd). Covers: a DiscoveryTrigger3D on every Discovery_ empty, one per
## data/secrets.json discovery; a fresh character has discovered nothing and the zone map names nothing but the
## station; walking into the Workers' Block's trigger shows "Discovered: Ashwright Workers' Block", grants the
## exploration XP once, saves the flag and reveals the place on the zone map; every other trigger can be walked into
## and discovered; the collections journal counts them; MapMarkers.pois still lists every point of interest (the
## minimap); the building interiors count as indoors (ash off, ruin ambience) and the Workers' Block roof doesn't.

const DISCOVERY_COUNT := 18

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_discovery"):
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
	_scene.get_node("Enemies").process_mode = Node.PROCESS_MODE_DISABLED      # (exploring, not fighting: the Rats hold still)
	var zone := _scene.get_node("Zone") as Node3D

	print("[discovery] ---- triggers")
	var triggers := get_nodes_in_group(&"discovery")
	var keys := Secrets.discovery_keys()
	var markers := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Discovery_"))
	_check(triggers.size() == DISCOVERY_COUNT and markers.size() == DISCOVERY_COUNT and keys.size() == DISCOVERY_COUNT,
		"%d discovery triggers, Discovery_ empties and secrets.json names (%d / %d / %d)" % [DISCOVERY_COUNT, triggers.size(), markers.size(), keys.size()])
	var unnamed := triggers.filter(func(t: Node) -> bool: return not keys.has(String(t.get("key"))))
	_check(unnamed.is_empty(), "every trigger has a name in secrets.json (%s)" % [unnamed.map(func(t: Node) -> String: return t.get("key"))])
	var zmap := _scene.get_node("ZoneMap") as ZoneMap
	_check(Secrets.discovered_count() == 0 and zmap.revealed().is_empty(), "a fresh character has discovered nothing; the zone map names nothing yet")
	_check(MapMarkers.pois(self).size() == 16, "MapMarkers.pois still lists the 16 points of interest (%d)" % MapMarkers.pois(self).size())

	print("[discovery] ---- walking in")
	var wb := _trigger("WorkersBlock")
	var xp0 := _ql.xp
	var expected := Secrets.discovery_xp()
	await _walk_into(wb)
	var msg := _messages.filter(func(m: String) -> bool: return m.begins_with("Discovered: Ashwright Workers' Block"))
	_check(not msg.is_empty(), "entering the trigger shows \"Discovered: Ashwright Workers' Block\" (%s)" % [msg])
	_check(expected > 0.0 and is_equal_approx(_ql.xp - xp0, expected), "exploration XP granted (+%.0f, expected %.0f)" % [_ql.xp - xp0, expected])
	_check(bool(_ql.flags.get("discovered:WorkersBlock", false)), "the discovery is saved with the character (flag discovered:WorkersBlock)")
	var names: Array = zmap.revealed().map(func(d: Dictionary) -> String: return d["name"])
	_check(names == ["Ashwright Workers' Block"], "the zone map now names it, and only it (%s)" % [names])
	_player.global_position = Vector3(33.5, 2.0, 8.0)
	for i in 10:
		await physics_frame
	var xp1 := _ql.xp
	await _walk_into(wb)
	_check(is_equal_approx(_ql.xp, xp1), "a second visit gives nothing (XP %.0f -> %.0f)" % [xp1, _ql.xp])

	var missed: Array[String] = []
	for t: Node3D in triggers:
		if t.call("is_discovered"):
			continue
		await _walk_into(t)
		if not t.call("is_discovered"):
			missed.append(String(t.get("key")))
	_check(missed.is_empty(), "every location discovered by walking into it (%d/%d; missed %s)" % [Secrets.discovered_count(), DISCOVERY_COUNT, missed])
	_check(zmap.revealed().size() == DISCOVERY_COUNT, "the zone map names every discovered location (%d)" % zmap.revealed().size())
	var coll := _scene.get_node("Collections") as CollectionsPanel
	coll.toggle()
	await process_frame
	var text := _panel_text(coll.panel)
	_check(text.contains("LOCATIONS DISCOVERED  %d / %d" % [DISCOVERY_COUNT, DISCOVERY_COUNT]) and text.contains("The Hollow Under the Rock"),
		"the collections journal counts and names them")
	coll.close()

	print("[discovery] ---- interiors")
	var atmo := _scene.get_node("Atmosphere") as Atmosphere
	var areas := atmo.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Interior_Zone_"))
	_check(areas.size() == 6, "an interior area per zone building, the hidden pump room and the canyon cave (%s)" % [areas.map(func(n: Node) -> String: return n.name)])
	var inside := {}
	for poi in ["POI_WorkersBlock", "POI_PumpStation", "POI_RelayStation", "POI_QuarantineClinic", "Secret_PumpRoom", "Secret_CanyonCave"]:
		_player.global_position = (zone.get_node(poi) as Node3D).position + Vector3.UP * 0.6
		for i in 100:
			await physics_frame
		inside[poi] = atmo.is_indoors() and atmo.indoor_blend > 0.95 and atmo.ash.amount_ratio < 0.02 and atmo.ruin_blend > 0.95
	_check(inside.values().all(func(v: bool) -> bool: return v), "inside every building / the cave: indoors, no ash, the ruin ambience (%s)" % [inside])
	_player.global_position = (zone.get_node("Cache_2") as Node3D).position + Vector3(0.8, 0.6, 0)
	for i in 100:
		await physics_frame
	_check(not atmo.is_indoors() and atmo.ash.amount_ratio > 0.05, "on the Workers' Block roof it's outdoors again (ash %.2f)" % atmo.ash.amount_ratio)

	print("[discovery] all ok: ", _ok)
	quit(0 if _ok else 1)


func _trigger(key: String) -> Node3D:
	for t in get_nodes_in_group(&"discovery"):
		if String(t.get("key")) == key:
			return t
	return null


## Puts the player in the trigger (standing on whatever is under its centre) and waits for the overlap.
func _walk_into(t: Node3D) -> void:
	var space := _scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(t.global_position + Vector3.UP * 1.0, t.global_position + Vector3.DOWN * 6.0, 1))
	_player.global_position = (hit.position if not hit.is_empty() else t.global_position) + Vector3.UP * 0.3
	for i in 8:
		await physics_frame


func _panel_text(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "", true, false):
		if c is Label or c is Button:
			out += String(c.text) + "\n"
	return out


func _check(cond: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
