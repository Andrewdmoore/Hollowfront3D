extends SceneTree
## Ash Echoes, caches, Kassius' verses and easter eggs (headless): godot --headless --path . -s res://tools/verify_collectibles.gd
## Runs in the test sandbox (tools/test_env.gd). Covers: the story data (12 Ash Echoes with a title, a place and a
## real log each, telling the Foundry Collapse in order: the deep shafts, the sound below, the cover-up, the
## collapse; 5 verses about the song beneath the ash; the egg texts); an Inspectable at every EchoLog_ / Cache_ /
## KassiusVerse_ marker, the three easter eggs and Vex's ledger, each one reachable on the navmesh from the gate at its
## own height; pressing F at a datapad opens the reader with its log and counts it, once; the collections journal (J)
## lists found logs (re-readable) and hides the rest; all twelve give the reward (the Ash-Echo Receiver, cosmetic, and
## XP) once; a cache gives Credits and two field-tested..reclaimed items once and then can't be opened again; a cache
## can't be opened from the floor below; verses and eggs open their text; the journal counts verses and caches.

const GATE := Vector3(33.5, 0.05, 8.0)

var _ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _ql: QuestLog
var _messages: Array[String] = []

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_collectibles"):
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
	_scene.get_node("Enemies").process_mode = Node.PROCESS_MODE_DISABLED
	var zone := _scene.get_node("Zone") as Node3D

	print("[collect] ---- the story")
	var echoes: Array = Secrets.data().get("echoes", [])
	var full := echoes.filter(func(e: Dictionary) -> bool:
		return String(e.get("title", "")) != "" and String(e.get("where", "")) != "" and String(e.get("text", "")).length() >= 250)
	_check(echoes.size() == 12 and full.size() == 12, "12 Ash Echoes, each with a title, a place and a full log (%d/%d)" % [full.size(), echoes.size()])
	var all_text := "\n".join(echoes.map(func(e: Dictionary) -> String: return String(e.text)))
	var beats := {"the deep shafts (Shaft Nine)": echoes[0].text.contains("Shaft Nine"), "workers hear something below": String(echoes[1].text).contains("hum"),
		"a cover-up (classified, do not forward)": String(echoes[3].text).contains("classified"),
		"the collapse (charges)": String(echoes[10].text).contains("charges") and String(echoes[11].text).contains("charges went early")}
	_check(beats.values().all(func(b: bool) -> bool: return b) and all_text.count("Hale") >= 3, "the logs tell the Foundry Collapse in order (%s)" % [beats])
	var verses: Array = Secrets.data().get("verses", [])
	_check(verses.size() == 5 and String(verses[4]).contains("song beneath the ash"), "5 Kassius verse fragments, ending on \"the song beneath the ash\"")

	print("[collect] ---- inspectables")
	var by_kind := {}
	for n in get_nodes_in_group(&"inspectable"):
		by_kind[n.kind] = (by_kind.get(n.kind, []) as Array) + [n]
	var counts := {}
	for k in by_kind:
		counts[k] = by_kind[k].size()
	_check(counts == {"echo": 12, "cache": 6, "verse": 5, "egg": 3, "ledger": 1}, "an inspectable per marker, egg and the ledger (%s)" % [counts])
	var at_marker := 0
	for k in [["echo", "EchoLog_"], ["cache", "Cache_"], ["verse", "KassiusVerse_"]]:
		for n: Node3D in by_kind.get(k[0], []):
			var m := zone.get_node_or_null("%s%d" % [k[1], n.index]) as Node3D
			at_marker += int(m != null and m.position.distance_to(n.global_position) < 0.05)
	_check(at_marker == 23, "datapads, caches and verses sit on their markers (%d/23)" % at_marker)
	var map := _scene.get_world_3d().navigation_map
	var t0 := Time.get_ticks_msec()
	while NavigationServer3D.map_get_closest_point(map, Vector3(150, 0, 4)).distance_to(Vector3(150, 0, 4)) > 5.0 \
			and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	var gate := NavigationServer3D.map_get_closest_point(map, GATE)
	var unreachable: Array[String] = []
	for n: Node3D in get_nodes_in_group(&"inspectable"):
		if n.name == "Cache_1":
			continue                     # (behind the cracked wall: verify_zone kicks it in and checks the way)
		if _reach_path(map, gate, n.global_position, 2.0).is_empty():
			unreachable.append(String(n.name))
	_check(unreachable.is_empty(), "every inspectable has a navmesh spot within reach at its own height, on a path from the gate (missing %s)" % [unreachable])

	print("[collect] ---- Ash Echoes")
	var reader := ReaderPanel.instance()
	var pad := _find("EchoLog_1")
	await _stand_at(pad)
	var near := Interaction.instance().nearest_in_range()
	_check(near == pad, "standing at the datapad, F reaches it (%s)" % [near.name if near else "nothing"])
	if near:
		near.interact()
	await process_frame
	_check(reader.is_open() and reader.title() == String(echoes[0].title) and reader.text() == String(echoes[0].text),
		"F opens the reader with the log (%s)" % reader.title())
	_check(Secrets.has_echo(1) and Secrets.echoes_found() == 1 and _messages.any(func(m: String) -> bool: return m.contains("(1 / 12)")),
		"the echo is counted (1 / 12)")
	reader.close()
	pad.interact()
	reader.close()
	_check(Secrets.echoes_found() == 1, "reading it again doesn't count twice")
	var coll := _scene.get_node("Collections") as CollectionsPanel
	coll.toggle()
	await process_frame
	var b1 := coll.panel.find_child("Echo_1", true, false) as Button
	var b2 := coll.panel.find_child("Echo_2", true, false) as Button
	_check(b1 != null and not b1.disabled and b1.text.contains(String(echoes[0].title)) and b2 != null and b2.disabled and b2.text.ends_with("???"),
		"the journal lists the found log and hides the rest (%s | %s)" % [b1.text if b1 else "-", b2.text if b2 else "-"])
	if b1:
		b1.pressed.emit()
	_check(reader.is_open() and reader.text() == String(echoes[0].text), "a found log opens again from the journal")
	reader.close()
	coll.close()
	var xp0 := _ql.xp
	for n in range(2, 13):
		Secrets.find_echo(n)
	var receiver := _ql.bags.count_of("Ash-Echo Receiver")
	_check(Secrets.echoes_found() == 12 and bool(_ql.flags.get("echoes_complete", false)) and receiver == 1 and _ql.xp - xp0 > 0.0,
		"all twelve: the Ash-Echo Receiver (%d) and XP (+%.0f)" % [receiver, _ql.xp - xp0])
	var item: Item = null
	for i in 64:
		var it := _ql.bags.get_item(i)
		if it and it.item_name == "Ash-Echo Receiver":
			item = it
	_check(item != null and item.gear_id == "comms_headset" and item.slot_type == "headgear" and item.rarity == Item.Rarity.PROTOTYPE
		and item.power + item.precision + item.vitality + item.synapse + item.armor == 0.0,
		"the reward is the unique headset, cosmetic (no stats)")
	Secrets.find_echo(12)
	_check(_ql.bags.count_of("Ash-Echo Receiver") == 1, "the reward is given once")

	print("[collect] ---- caches")
	var cache := _find("Cache_3")
	var credits0 := _ql.credits
	var used0 := _ql.bags.used_slots()
	var before: Array[Item] = []
	for i in 64:
		if _ql.bags.get_item(i):
			before.append(_ql.bags.get_item(i))
	await _stand_at(cache)
	cache.interact()
	var got := _ql.credits - credits0
	var lo := Item.rarity_from("field_tested")
	var hi := Item.rarity_from("reclaimed")
	var new_items: Array[Item] = []
	for i in 64:
		var it := _ql.bags.get_item(i)
		if it and not before.has(it):
			new_items.append(it)
	_check(got >= 40 and got <= 90 and _ql.bags.used_slots() - used0 == 2 and new_items.all(func(it: Item) -> bool: return it.rarity >= lo and it.rarity <= hi),
		"the cache gives 40-90 Credits (%d) and two field-tested..reclaimed items (%s)" % [got, new_items.map(func(it: Item) -> String: return "%s %s" % [it.item_name, Item.RARITY_NAMES[it.rarity]])])
	reader.close()
	for i in 3:
		await process_frame
	_check(Secrets.cache_opened(3) and cache.interact_range == 0.0 and Interaction.instance().nearest_in_range() != cache, "an opened cache can't be opened again")
	var roof := _find("Cache_2")
	_player.global_position = roof.global_position + Vector3(0.0, -7.25 + 0.3, 0.0)      # the floor under the roof
	for i in 4:
		await physics_frame
	_check(roof.interact_range == 0.0, "a roof cache can't be opened from the floor below (%.1f m down)" % (roof.global_position.y - _player.global_position.y))

	print("[collect] ---- verses, eggs")
	var verse := _find("KassiusVerse_3")
	await _stand_at(verse)
	verse.interact()
	_check(reader.is_open() and reader.text().contains(String(verses[2])) and Secrets.has_verse(3), "a verse plate opens its lines and counts")
	reader.close()
	var eggs_ok := true
	for egg in get_nodes_in_group(&"inspectable").filter(func(n: Node) -> bool: return n.kind == "egg"):
		await _stand_at(egg)
		var e := Secrets.egg(egg.key)
		if Interaction.instance().nearest_in_range() != egg:
			eggs_ok = false
			print("   can't reach ", egg.name, " at ", egg.global_position)
		egg.interact()
		eggs_ok = eggs_ok and reader.title() == String(e[0]) and String(e[1]).length() > 80
		reader.close()
	_check(eggs_ok, "every easter egg can be inspected and has its funny text")
	coll.toggle()
	await process_frame
	var text := ""
	for c in coll.panel.find_children("*", "Label", true, false):
		text += String(c.text) + "\n"
	_check(text.contains("THE SONG BENEATH THE ASH  1 / 5") and text.contains("HIDDEN CACHES  1 / 6") and text.contains("Reward claimed"),
		"the journal counts verses and caches and shows the reward claimed")
	coll.close()

	print("[collect] all ok: ", _ok)
	quit(0 if _ok else 1)


## An inspectable by name (the zone model has a marker of the same name).
func _find(node_name: String) -> Node3D:
	return _scene.get_node("QuestWorld/Secrets").get_node(node_name) as Node3D


## Puts the player on the navmesh next to `n` (as close as the floor allows, at its height).
func _stand_at(n: Node3D) -> void:
	var map := _scene.get_world_3d().navigation_map
	var spot := n.global_position
	var path := _reach_path(map, NavigationServer3D.map_get_closest_point(map, GATE), n.global_position, 2.0)
	if not path.is_empty():
		spot = path[path.size() - 1]
	_player.global_position = spot + Vector3.UP * 0.2
	for i in 6:
		await physics_frame


## A nav path from `from` to a spot you can stand on within `reach` (flat) of `p` and within the inspectable's height
## window; empty if none (as verify_zone's).
func _reach_path(map: RID, from: Vector3, p: Vector3, reach: float) -> PackedVector3Array:
	for r in [0.0, 0.7, 1.2, 1.8]:
		for k in (1 if r == 0.0 else 12):
			var q: Vector3 = p + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * float(r) + Vector3.UP * 0.3
			var c := NavigationServer3D.map_get_closest_point(map, q)
			if absf(c.y - p.y) > Inspectable.MAX_HEIGHT - 0.2 or MapMarkers.flat(c).distance_to(MapMarkers.flat(p)) > reach:
				continue
			var qp := NavigationPathQueryParameters3D.new()
			qp.map = map
			qp.start_position = from
			qp.target_position = c
			qp.path_search_max_polygons = 0
			var res := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(qp, res)
			if res.path.size() > 1 and res.path[res.path.size() - 1].distance_to(c) < 0.5:
				return res.path
	return PackedVector3Array()


func _check(cond: bool, what: String) -> void:
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
	if not cond:
		_ok = false
