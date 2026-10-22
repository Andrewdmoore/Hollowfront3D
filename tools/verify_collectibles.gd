extends SceneTree
## Ash Echoes, caches, Kassius' verses, easter eggs and Kessler's traces (headless):
##   godot --headless --path . -s res://tools/verify_collectibles.gd
## Runs in the test sandbox (tools/test_env.gd). Covers: the story data against the canon
## (docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md: the 12 Ash Echoes -- title, who wrote it, text -- and Kassius Vol's 5
## verses, word for word; Echo 7 lies in the Quarantine Clinic; each log short enough to read in ~20 s; the easter eggs
## stay lighthearted, no Kessler in them; Vex's ledger); an Inspectable at every EchoLog_ / Cache_ / KassiusVerse_ /
## Lore_ marker, the three easter eggs and Vex's ledger, each reachable on the navmesh from the gate at its own height;
## pressing F at a datapad opens the reader with its log and counts it, once; the collections journal (J) lists found
## logs (re-readable) and hides the rest; all twelve give the reward (the Ash-Echo Receiver, cosmetic, and XP) once; a
## cache gives Credits and two field-tested..reclaimed items once and then can't be opened again; a roof cache can't be
## opened from the floor below; verses and eggs open their text; Kessler Deepworks' traces (grey-and-amber chevron
## logos on the old machinery, posters in the Workers' Block and the Clinic, the drone-core stash in the pump's hidden
## room, the Relay Station's live screen looping the acquisitions handshake); the story tie-ins (Mira's tampered-core
## line in Ghosts in the Machine, Iri's clinic line once the Clinic is discovered, Mira's line once all twelve echoes
## are found, each said once).

const GATE := Vector3(33.5, 0.05, 8.0)
const STORY := "res://docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md"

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

	print("[collect] ---- the story (against %s)" % STORY)
	var canon := _canon()
	var echoes: Array = Secrets.data().get("echoes", [])
	var mismatched: Array[String] = []
	for i in 12:
		var c: Array = canon.echoes.get(i + 1, ["", "", ""])
		var e: Dictionary = echoes[i] if i < echoes.size() else {}
		if e.get("title", "") != c[0] or e.get("by", "") != c[1] or e.get("text", "") != c[2]:
			mismatched.append("%d (%s / %s)" % [i + 1, e.get("title", "-"), c[0]])
	_check(canon.echoes.size() == 12 and echoes.size() == 12 and mismatched.is_empty(),
		"the 12 Ash Echoes match the story doc: title, who, text (%d in the doc; mismatched %s)" % [canon.echoes.size(), mismatched])
	var long := echoes.filter(func(e: Dictionary) -> bool: return String(e.text).split(" ").size() > 70)
	_check(long.is_empty(), "every log reads in about 20 seconds (none over 70 words)")
	var verses: Array = Secrets.data().get("verses", [])
	var vbad: Array[int] = []
	for i in 5:
		if i >= verses.size() or String(verses[i].get("text", "")) != String(canon.verses.get(i + 1, "")):
			vbad.append(i + 1)
	_check(canon.verses.size() == 5 and verses.size() == 5 and vbad.is_empty(), "Kassius Vol's 5 verses match the story doc (mismatched %s)" % [vbad])
	var eggs_text := " ".join(Secrets.data().get("eggs", {}).values().map(func(e: Array) -> String: return "%s %s" % [e[0], e[1]]))
	_check(not eggs_text.to_lower().contains("kessler") and eggs_text.contains("TANK WRAITH") and eggs_text.contains("BIP"),
		"the easter eggs stay lighthearted: the Tank Wraith, the skeleton fisherman, BIP, no Kessler lore")
	var ledger: Array = Secrets.data().get("ledger", ["", ""])
	_check(String(ledger[1]).contains("K.") and String(ledger[1]).contains("memory cores") and String(ledger[1]).contains("Relay Station"),
		"Vex's ledger: payments from \"K.\" for drone memory cores, a dead-drop at the Old Relay Station")

	print("[collect] ---- inspectables")
	var by_kind := {}
	for n in get_nodes_in_group(&"inspectable"):
		by_kind[n.kind] = (by_kind.get(n.kind, []) as Array) + [n]
	var counts := {}
	for k in by_kind:
		counts[k] = by_kind[k].size()
	_check(counts == {"echo": 12, "cache": 6, "verse": 5, "egg": 3, "ledger": 1, "lore": 2}, "an inspectable per marker, egg, the ledger and Kessler's traces (%s)" % [counts])
	var placed := 0
	for n: Node3D in by_kind.get("echo", []) + by_kind.get("cache", []) + by_kind.get("verse", []):
		var m := zone.get_node_or_null(String(n.name)) as Node3D
		var num := int(String(n.name).get_slice("_", 1))
		var want: int = Secrets.echo_for_marker(num) if n.kind == "echo" else Secrets.verse_for_marker(num) if n.kind == "verse" else num
		placed += int(m != null and m.position.distance_to(n.global_position) < 0.05 and n.index == want)
	_check(placed == 23, "datapads, caches and verses on their markers, each holding the log / verse the data puts there (%d/23)" % placed)
	var clinic_pad := _find("EchoLog_5")
	_check(clinic_pad.index == 7 and String(Secrets.echo(7).where).contains("Quarantine Clinic") and String(Secrets.echo(7).title) == "The Chamber",
		"Okonkwo's \"The Chamber\" (Echo 7) lies in the Quarantine Clinic")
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
	var first: Dictionary = Secrets.echo(pad.index)
	await _stand_at(pad)
	var near := Interaction.instance().nearest_in_range()
	_check(near == pad, "standing at the datapad, F reaches it (%s)" % [near.name if near else "nothing"])
	if near:
		near.interact()
	await process_frame
	_check(reader.is_open() and reader.title() == String(first.title) and reader.text() == String(first.text),
		"F opens the reader with the log lying there (%s, Echo %d)" % [reader.title(), pad.index])
	_check(Secrets.has_echo(pad.index) and Secrets.echoes_found() == 1 and _messages.any(func(m: String) -> bool: return m.contains("(1 / 12)")),
		"the echo is counted (1 / 12)")
	reader.close()
	pad.interact()
	reader.close()
	_check(Secrets.echoes_found() == 1, "reading it again doesn't count twice")
	var coll := _scene.get_node("Collections") as CollectionsPanel
	coll.toggle()
	await process_frame
	var other := 1 if pad.index != 1 else 2
	var b1 := coll.panel.find_child("Echo_%d" % pad.index, true, false) as Button
	var b2 := coll.panel.find_child("Echo_%d" % other, true, false) as Button
	_check(b1 != null and not b1.disabled and b1.text.contains(String(first.title)) and b2 != null and b2.disabled and b2.text.ends_with("???"),
		"the journal lists the found log and hides the rest (%s | %s)" % [b1.text if b1 else "-", b2.text if b2 else "-"])
	if b1:
		b1.pressed.emit()
	_check(coll.reading_text() == String(first.text) and coll.reading_title() == String(first.title),
		"a found log opens again in the journal's reading pane")
	coll.close()
	var xp0 := _ql.xp
	for n in range(1, 13):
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
	var verse := _find("KassiusVerse_4")
	await _stand_at(verse)
	verse.interact()
	_check(reader.is_open() and reader.text().contains(String(canon.verses[2])) and Secrets.has_verse(2),
		"the plate at the Relay Station carries verse 2 (%s)" % reader.text().left(40))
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

	print("[collect] ---- Kessler Deepworks")
	var logos := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Kessler_") and String(n.name).ends_with("_Chevron_NoCol"))
	var names: Array = logos.map(func(n: Node) -> String: return String(n.name).trim_prefix("Kessler_").trim_suffix("_Chevron_NoCol"))
	var machinery := names.filter(func(n: String) -> bool: return n.begins_with("MiningRig") or n.begins_with("Foundry") or n.begins_with("Hauler") \
		or n.begins_with("SupplyCamp") or n.begins_with("PumpStation"))
	var wb := names.filter(func(n: String) -> bool: return n.contains("WB"))
	var clinic := names.filter(func(n: String) -> bool: return n.contains("Clinic"))
	_check(machinery.size() >= 6 and wb.size() >= 3 and clinic.size() >= 3,
		"grey-and-amber chevrons on the old machinery (%s), in the Workers' Block (%s) and the Clinic (%s)" % [machinery, wb, clinic])
	var posters := zone.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Kessler_Poster_") and String(n.name).ends_with("_Text_NoCol"))
	_check(posters.size() >= 3, "company posters (%d)" % posters.size())
	var stash := _find("Lore_KesslerStash")
	var room := (zone.get_node("Secret_PumpRoom") as Node3D).position
	_check(zone.get_node_or_null("PumpStation_KesslerStash_Crates") != null and stash.global_position.distance_to(room) < 4.0,
		"the Kessler drone-core stash in the pump's hidden room")
	await _stand_at(stash)
	stash.interact()
	_check(reader.is_open() and reader.text().contains("HOLD FOR K.") and reader.text().contains("memory cores"), "it reads as Vex's undelivered cores (%s)" % reader.title())
	reader.close()
	var screen := get_first_node_in_group(&"screen_loop") as ScreenLoop
	var glass := zone.get_node("RelayStation_Screen_Faint") as MeshInstance3D
	var on_glass := screen != null and screen.global_position.distance_to((glass.global_transform * glass.get_aabb()).get_center()) < 0.5
	var seen := {}
	var wrapped := false
	var typed_kessler := false
	var last := 0
	for i in 60 * 24:
		await process_frame
		if screen:
			seen[screen.current_line()] = true
			wrapped = wrapped or screen.current_line() < last
			last = screen.current_line()
			typed_kessler = typed_kessler or screen.text.contains("KESSLER DEEPWORKS")
	_check(on_glass and typed_kessler and seen.size() >= 5 and wrapped,
		"the Relay Station's live screen types the Kessler acquisitions handshake and loops (on the screen %s, %d lines, looped %s)" % [on_glass, seen.size(), wrapped])
	var hs := _find("Lore_KesslerHandshake")
	await _stand_at(hs)
	hs.interact()
	_check(reader.is_open() and reader.text().contains("KESSLER DEEPWORKS // ACQUISITIONS") and reader.text().contains("AWAITING COURIER"),
		"reading the screen: the Kessler acquisitions handshake")
	reader.close()

	print("[collect] ---- story tie-ins")
	var ghosts: Array = QuestData.get_quest_data("ghosts_in_the_machine").get("dialogue", {}).get("ready", [])
	_check(" ".join(ghosts).contains("pulling data"), "Ghosts in the Machine: Mira notices the core's storage was tampered with")
	var box := _scene.get_node("DialogueBox")
	var iri := _scene.get_node("Npcs").find_child("NPC_Iri", true, false)
	var mira := _scene.get_node("Npcs").find_child("NPC_Mira", true, false)
	var iri_line := "This was never a clinic. It was a holding facility."
	var mira_line := "Where did you get these? ...Oh no. Oh no, no, no."
	_ql.set_flag("discovered:QuarantineClinic", false)
	var before_clinic := _talk(box, iri)
	Secrets.discover("QuarantineClinic")
	var after_clinic := _talk(box, iri)
	var again := _talk(box, iri)
	_check(not before_clinic.has(iri_line) and after_clinic.has(iri_line) and not again.has(iri_line),
		"Iri: \"%s\" once, after you've found the Clinic" % iri_line)
	var m1 := _talk(box, mira)
	var m2 := _talk(box, mira)
	_check(m1.has(mira_line) and not m2.has(mira_line), "Mira after all twelve echoes: \"%s\", once" % mira_line)

	print("[collect] all ok: ", _ok)
	quit(0 if _ok else 1)


## The story doc's Ash Echoes ({n: [title, who, text]}) and verses ({n: text}).
func _canon() -> Dictionary:
	var echoes := {}
	var verses := {}
	var re_echo := RegEx.create_from_string('^(\\d+)\\. \\*\\*"(.+?)"\\*\\* — (.+?): "(.*)"$')
	var re_verse := RegEx.create_from_string('^(\\d+)\\. \\*"(.+)"\\*$')
	var section := ""
	for line in FileAccess.get_file_as_string(STORY).split("\n"):
		line = line.strip_edges()
		if line.begins_with("## "):
			section = line
		var m := re_echo.search(line)
		if m and section.contains("ASH ECHOES"):
			echoes[int(m.get_string(1))] = [m.get_string(2), m.get_string(3), m.get_string(4)]
		m = re_verse.search(line)
		if m and section.contains("KASSIUS"):
			verses[int(m.get_string(1))] = m.get_string(2)
	return {"echoes": echoes, "verses": verses}


## What the NPC says when you walk up and talk (the dialogue box's lines), then closes it.
func _talk(box: Node, npc: Node) -> Array:
	box._on_npc_interacted(npc)
	var lines: Array = box._lines.duplicate()
	box._close()
	return lines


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
