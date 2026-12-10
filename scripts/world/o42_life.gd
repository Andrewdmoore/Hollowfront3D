class_name O42Life
extends Node
## Outpost-42's street life (Outpost42City; docs/OUTPOST42.md "A living city"; the lines: data/city_life.json):
##   chatter   groups of 2-4 citizens standing and talking at the baked chatter spots (routes.json "chatter": open floor
##             beside the crowd's routes) -- speech bubbles you overhear walking past (BUBBLE_R), a talking gesture per
##             line, now and then the conversation's first line voiced (VOICE_R, VOICE_GAP: never spammy). Only the
##             MAX_GROUPS spots nearest the player within ACTIVE_R have people; the people are O42People's pool,
##             handed back when the player walks away. Topics: life, prices, ships, Kessler politics, rumours that hint
##             at secrets, and reactions to the player (their deeds: "needs").
##   hawkers   the open shops' keepers call out their goods when you pass (HAWK_R, a cooldown each)
##   schedule  StationClock's hours: which conversations, how many walkers per route (O42People), the bars at night
##   events    every EVENT_GAP s, something happens near the player: a street musician (tip them), security stopping a
##             suspect, a drunk thrown out of the Event Horizon, a delivery drone dropping a parcel, a holo-ad
##             glitching, an argument at a stall, a Kessler announcement on the screens (voiced). One at a time.
## Everything here sleeps outside the city (city.inside) and costs nothing far away.

const ACTIVE_R := 30.0
const RELEASE_R := 40.0
const MAX_GROUPS := 4
const BUBBLE_R := 14.0
const LINE_GAP := 3.4
const CONVO_REST := [6.0, 14.0]
const VOICE_R := 9.0
const VOICE_GAP := 40.0
const HAWK_R := 9.0
const HAWK_COOLDOWN := 30.0
const HAWK_GAP := 7.0
const EVENT_GAP := [70.0, 140.0]
const EVENT_R := 26.0
const TICK := 0.5
const DATA := "res://data/city_life.json"

var city: Outpost42City
var data := {}
var spots := {}                 # chunk -> [Vector3 (city space)]
var groups := {}                # spot key -> {chunk, at, walkers, convo, line, t, rest}
var event := {}                 # the event running: {kind, t, nodes, walkers, ...}
var events_seen: Array[String] = []
var _tick := 0.0
var _voice_t := 0.0
var _hawk_t := 0.0
var _hawk_last := {}            # section -> time
var _event_t := 45.0
var _now := 0.0
var _rng := RandomNumberGenerator.new()
var _chat_box: Node


func _ready() -> void:
	name = "O42Life"
	city = get_parent() as Outpost42City
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	data = v if v is Dictionary else {}
	var r := Outpost42City._json(Outpost42City.DIR + "routes.json")
	var ch: Dictionary = r.get("chatter", {})
	for k: String in ch:
		var list: Array[Vector3] = []
		for q: Array in ch[k]:
			list.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
		spots[k] = list
	_rng.randomize()
	city.chunk_unloaded.connect(_on_unloaded)


static func instance(tree: SceneTree) -> O42Life:
	var c := Outpost42City.current(tree)
	return c.get_node_or_null("O42Life") as O42Life if c else null


func _process(delta: float) -> void:
	if not city.inside:
		return
	_now += delta
	_voice_t -= delta
	_hawk_t -= delta
	_tick -= delta
	var player := Interaction.instance().get_player()
	if player == null:
		return
	var pp := city.to_local(player.global_position)
	if _tick <= 0.0:
		_tick = TICK
		_place_groups(pp)
		_hawk(pp)
	for key: String in groups:
		_talk(groups[key], delta, pp)
	if event.is_empty():
		_event_t -= delta
		if _event_t <= 0.0:
			_event_t = _rng.randf_range(EVENT_GAP[0], EVENT_GAP[1])
			start_event("", pp)
	else:
		_run_event(delta, pp)


# ------------------------------------------------------------------ chatter

## The conversations that may happen now (StationClock) and that the player's deeds allow.
func conversations() -> Array:
	return (data.get("chatter", []) as Array).filter(func(c: Dictionary) -> bool:
		return StationClock.is_now(String(c.get("when", "any"))) and needs_met(String(c.get("needs", ""))))


## "quest:<id>" (turned in), "flag:<key>" or "" (always).
static func needs_met(needs: String) -> bool:
	if needs == "":
		return true
	var ql := QuestLog.instance()
	if needs.begins_with("quest:"):
		return ql.get_state(needs.trim_prefix("quest:")) == QuestLog.STATE_TURNED_IN
	if needs.begins_with("flag:"):
		return bool(ql.flags.get(needs.trim_prefix("flag:"), false))
	return false


func _place_groups(pp: Vector3) -> void:
	# let go of the far ones
	for key: String in groups.keys():
		var g: Dictionary = groups[key]
		if (g.at as Vector3).distance_to(pp) > RELEASE_R or not city.is_loaded(String(g.chunk)):
			_release(key)
	if groups.size() >= MAX_GROUPS:
		return
	var near: Array = []
	for k: String in spots:
		if not city.is_loaded(k):
			continue
		for i in (spots[k] as Array).size():
			var at: Vector3 = spots[k][i]
			var d := at.distance_to(pp)
			var key := "%s_%d" % [k, i]
			if d < ACTIVE_R and not groups.has(key) and not _event_near(at):
				near.append([d, key, k, at])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for n: Array in near:
		if groups.size() >= MAX_GROUPS:
			break
		start_group(String(n[1]), String(n[2]), n[3])


## People at chatter spot `key` (chunk k, city-space `at`) and a conversation for them; false if the pool's dry.
func start_group(key: String, k: String, at: Vector3, convo: Dictionary = {}) -> bool:
	var people: Node = city.people
	if people == null:
		return false
	var convos := conversations()
	if convo.is_empty():
		if convos.is_empty():
			return false
		convo = convos[_rng.randi() % convos.size()]
	var voices: Array = convo.get("voices", [])
	var n := clampi(voices.size(), 2, 4)
	var ws: Array = []
	for i in n:
		var w: O42Walker = people.borrow(VoiceCast.gender_of(String(voices[i])) if i < voices.size() else "")
		if w == null:
			break
		ws.append(w)
	if ws.size() < 2:
		for w: O42Walker in ws:
			people.give_back(w)
		return false
	var face0 := _rng.randf() * TAU
	for i in ws.size():
		var ang := face0 + TAU * i / ws.size()
		var off := Vector3(sin(ang), 0.0, cos(ang)) * (0.75 if ws.size() == 2 else 0.95)
		(ws[i] as O42Walker).stand_at(at + off, atan2(off.x, off.z))          # (facing the middle)
	groups[key] = {"chunk": k, "at": at, "walkers": ws, "convo": convo, "line": 0, "t": _rng.randf_range(0.5, 2.0), "rest": 0.0,
		"voiced": false}
	return true


func _release(key: String) -> void:
	var g: Dictionary = groups[key]
	for w in g.walkers:
		if is_instance_valid(w):
			city.people.give_back(w)
	groups.erase(key)


func _on_unloaded(k: String) -> void:
	for key: String in groups.keys():
		if String(groups[key].chunk) == k:
			_release(key)


func _talk(g: Dictionary, delta: float, pp: Vector3) -> void:
	g.t -= delta
	if g.t > 0.0:
		return
	var lines: Array = g.convo.lines
	if int(g.line) >= lines.size():          # the end: a rest, then another conversation for the same people
		var convos := conversations()
		if not convos.is_empty():
			g.convo = convos[_rng.randi() % convos.size()]
		g.line = 0
		g.voiced = false
		g.t = _rng.randf_range(CONVO_REST[0], CONVO_REST[1])
		return
	var l: Array = lines[g.line]
	var who: O42Walker = g.walkers[mini(int(l[0]), g.walkers.size() - 1)]
	var text := String(l[1])
	g.line = int(g.line) + 1
	g.t = LINE_GAP + text.length() * 0.035
	g.last = text
	if not is_instance_valid(who):
		return
	if (g.at as Vector3).distance_to(pp) > BUBBLE_R:
		return
	who.gesture("Interact" if _rng.randf() < 0.75 else "Wave")
	_bubble(who, text)
	# the first line, voiced: near, now and then
	if int(g.line) == 1 and not g.voiced and _voice_t <= 0.0 and (g.at as Vector3).distance_to(pp) < VOICE_R:
		var voices: Array = g.convo.get("voices", [])
		var v := String(voices[mini(int(l[0]), voices.size() - 1)]) if not voices.is_empty() else ""
		if v != "" and VoiceOver.instance().say_at(v, text, who.global_position + Vector3.UP * 1.6, "Citizen"):
			_voice_t = VOICE_GAP
			g.voiced = true


func _bubble(who: Node3D, text: String) -> void:
	if _chat_box == null or not is_instance_valid(_chat_box):
		_chat_box = get_tree().root.find_child("ChatBox", true, false)
	if _chat_box:
		_chat_box.bubble(who, text)
	who.set_meta(&"said", text)


## The groups talking now (tests): [{key, at (world), size, line}].
func active_groups() -> Array:
	var out := []
	for key: String in groups:
		var g: Dictionary = groups[key]
		out.append({"key": key, "at": city.to_global(g.at), "size": (g.walkers as Array).size(), "convo": String(g.convo.id),
			"last": String(g.get("last", ""))})
	return out


# ------------------------------------------------------------------ hawkers

func _hawk(pp: Vector3) -> void:
	if _hawk_t > 0.0 or city.people == null:
		return
	var hawks: Dictionary = data.get("hawks", {})
	var best: Npc3D = null
	var best_d := HAWK_R
	var best_kind := ""
	for section: String in city.people.named:
		var e: Dictionary = city.people.named[section]
		var n: Npc3D = e.node as Npc3D if is_instance_valid(e.get("node")) else null
		if n == null or not n.visible:
			continue
		var kind := String(city.marker_props(String(e.marker)).get("shop", ""))
		if kind == "" or not hawks.has(kind) or _now - float(_hawk_last.get(section, -999.0)) < HAWK_COOLDOWN:
			continue
		var d := city.to_local(n.global_position).distance_to(pp)
		if d < best_d:
			best = n
			best_d = d
			best_kind = kind
	if best == null:
		return
	var lines: Array = hawks[best_kind]
	_bubble(best, String(lines[_rng.randi() % lines.size()]))
	_hawk_last[String(best.npc_id)] = _now
	for section: String in city.people.named:
		if city.people.named[section].node == best:
			_hawk_last[section] = _now
	_hawk_t = HAWK_GAP


# ------------------------------------------------------------------ events

const EVENTS := ["busker", "stop", "drunk", "drone", "glitch", "argument", "announce"]


func _event_near(at: Vector3) -> bool:
	return not event.is_empty() and (event.get("at", Vector3.INF) as Vector3).distance_to(at) < 6.0


## Starts ambient event `kind` ("" = one that fits here) near city-space `pp`. False if none can (no spot, no people).
func start_event(kind: String, pp: Vector3) -> bool:
	if not event.is_empty():
		return false
	var kinds: Array = [kind] if kind != "" else EVENTS.duplicate()
	if kind == "":
		kinds.shuffle()
	for k: String in kinds:
		if _start(k, pp):
			if not events_seen.has(k):
				events_seen.append(k)
			return true
	return false


func _spot_near(pp: Vector3, min_d := 5.0) -> Vector3:
	var best := Vector3.INF
	var best_d := EVENT_R
	for k: String in spots:
		if not city.is_loaded(k):
			continue
		for at: Vector3 in spots[k]:
			var d := at.distance_to(pp)
			if d >= min_d and d < best_d and not _group_at(at):
				best = at
				best_d = d
	return best


func _group_at(at: Vector3) -> bool:
	for key: String in groups:
		if (groups[key].at as Vector3).distance_to(at) < 3.0:
			return true
	return false


func _lines(k: String) -> Array:
	return (data.get("events", {}) as Dictionary).get(k, {}).get("lines", [])


func _start(k: String, pp: Vector3) -> bool:
	var people: Node = city.people
	match k:
		"busker":
			var at := _spot_near(pp)
			var w: O42Walker = people.borrow("") if people and at != Vector3.INF else null
			if w == null:
				return false
			w.stand_at(at, _rng.randf() * TAU)
			var tip := O42Tip.new()
			tip.life = self
			tip.who = w
			tip.name = "Event_Busker_Tip"
			city.add_child(tip)
			tip.position = at
			event = {"kind": k, "at": at, "walkers": [w], "nodes": [tip], "t": 50.0, "script": _lines(k), "line": 0, "gap": 5.0,
				"speakers": [0, 0, 0]}
		"stop", "argument":
			var at := _spot_near(pp)
			if at == Vector3.INF or people == null:
				return false
			var a: O42Walker = people.borrow("", k == "stop")
			var b: O42Walker = people.borrow("")
			if a == null or b == null:
				for w in [a, b]:
					if w:
						people.give_back(w)
				return false
			b.stand_at(at, 0.0)
			a.stand_at(at + Vector3(0.0, 0.0, 6.0), PI)
			if k == "stop":
				a.go_to(at + Vector3(0.0, 0.0, 1.1), 2.0, PI)
			else:
				a.go_to(at + Vector3(0.0, 0.0, 1.0), 1.4, PI)
			event = {"kind": k, "at": at, "walkers": [a, b], "nodes": [], "t": 26.0, "script": _lines(k), "line": 0, "gap": 3.0,
				"speakers": [0, 1, 0, 0] if k == "stop" else [1, 0, 1, 0]}
		"drunk":
			if not city.has_marker("Door_EventHorizon"):
				return false
			var dxf := city.marker_xform("Door_EventHorizon")
			var door := city.to_local(dxf.origin)
			if door.distance_to(pp) > EVENT_R + 10.0 or people == null:
				return false
			var out := -(city.markers["Door_EventHorizon"].xform as Transform3D).basis.z
			out.y = 0.0
			out = out.normalized()
			var drunk: O42Walker = people.borrow("m")
			var bouncer: O42Walker = people.borrow("", true)
			if drunk == null or bouncer == null:
				for w in [drunk, bouncer]:
					if w:
						people.give_back(w)
				return false
			drunk.stand_at(door - out * 1.0, atan2(out.x, out.z))
			bouncer.stand_at(door - out * 2.0, atan2(out.x, out.z))
			drunk.go_to(door + out * 4.5, 2.6, atan2(-out.x, -out.z))
			bouncer.go_to(door + out * 0.6, 1.4, atan2(-out.x, -out.z))
			event = {"kind": k, "at": door, "walkers": [bouncer, drunk], "nodes": [], "t": 22.0, "script": _lines(k), "line": 0, "gap": 3.0,
				"speakers": [0, 1, 0]}
		"drone":
			var at := _spot_near(pp, 3.0)
			if at == Vector3.INF:
				return false
			var d := _drone_node()
			city.add_child(d)
			d.position = at + Vector3.UP * 14.0
			event = {"kind": k, "at": at, "walkers": [], "nodes": [d], "t": 24.0, "script": _lines(k), "line": 0, "gap": 6.0,
				"speakers": [0, 0], "drone": d}
		"glitch":
			var at := _spot_near(pp, 4.0)
			if at == Vector3.INF:
				return false
			var l := Label3D.new()
			l.name = "Event_GlitchAd"
			l.text = "KESSLER DEEPWORKS"
			l.font = UIKit.font("head_bold")
			l.font_size = 140
			l.pixel_size = 0.01
			l.outline_size = 18
			l.modulate = Color(1.0, 0.75, 0.3)
			l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			l.shaded = false
			city.add_child(l)
			l.position = at + Vector3.UP * 5.5
			event = {"kind": k, "at": at, "walkers": [], "nodes": [l], "t": 16.0, "script": _lines(k), "line": 0, "gap": 0.0, "speakers": [], "label": l}
		"announce":
			var lines := _lines(k)
			if lines.is_empty():
				return false
			var text := String(lines[0])
			QuestLog.instance().notify.emit("KESSLER BROADCAST: " + text, "story")
			var v := String((data.get("events", {}) as Dictionary).get(k, {}).get("voice", "corporate_f"))
			var player := Interaction.instance().get_player()
			if player:
				VoiceOver.instance().say_at(v, text, player.global_position + Vector3.UP * 6.0, "Kessler Deepworks")
			event = {"kind": k, "at": pp, "walkers": [], "nodes": [], "t": 12.0, "script": [], "line": 0, "gap": 0.0, "speakers": []}
		_:
			return false
	return true


func _run_event(delta: float, pp: Vector3) -> void:
	event.t = float(event.t) - delta
	event.gap = float(event.gap) - delta
	var script: Array = event.script
	if event.gap <= 0.0 and int(event.line) < script.size() and event.kind != "glitch":
		var i := int(event.line)
		var sp: Array = event.speakers
		var who: Node3D = null
		var ws: Array = event.walkers
		if not ws.is_empty():
			who = ws[mini(int(sp[i]) if i < sp.size() else 0, ws.size() - 1)]
		elif event.has("drone"):
			who = event.drone
		if who and is_instance_valid(who) and (event.at as Vector3).distance_to(pp) < BUBBLE_R + 6.0:
			if who is O42Walker:
				(who as O42Walker).gesture("Interact" if event.kind != "busker" else "Idle_Neutral")
			_bubble(who, String(script[i]))
		event.line = i + 1
		event.gap = 3.6 if event.kind != "busker" else 9.0
	match String(event.kind):
		"drone":                                   # down, a parcel left on the floor, back up
			var d: Node3D = event.drone
			var t := float(event.t)
			var y := 14.0 - minf(24.0 - t, 6.0) / 6.0 * 12.8 if t > 12.0 else 1.2 + (12.0 - minf(t, 12.0)) / 12.0 * 18.0
			d.position.y = (event.at as Vector3).y + y
			if t <= 12.0 and not event.has("parcel"):
				var parcel := MeshInstance3D.new()
				parcel.name = "Event_Parcel"
				var bm := BoxMesh.new()
				bm.size = Vector3(0.5, 0.35, 0.4)
				parcel.mesh = bm
				parcel.material_override = O42Materials.get_material("HullMid")
				city.add_child(parcel)
				parcel.position = (event.at as Vector3) + Vector3.UP * 0.18
				event.parcel = parcel
				(event.nodes as Array).append(parcel)
		"glitch":
			var l: Label3D = event.label
			var lines: Array = event.script
			var f := int(float(event.t) * 7.0)
			l.text = String(lines[f % lines.size()]) if f % 3 != 0 else "KESSLER DEEPWORKS"
			l.modulate = Color(1.0, 0.75, 0.3) if f % 4 else Color(0.3, 1.0, 1.0, 0.7)
			l.position.x = (event.at as Vector3).x + (0.15 if f % 5 == 0 else 0.0)
	if float(event.t) <= 0.0:
		end_event()


## Ends the running event: its people back to the pool, its props gone.
func end_event() -> void:
	if event.is_empty():
		return
	for w in event.get("walkers", []):
		if is_instance_valid(w):
			city.people.give_back(w)
	for n in event.get("nodes", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	event = {}


func _drone_node() -> Node3D:
	var root := Node3D.new()
	root.name = "Event_Drone"
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.18, 0.7)
	body.mesh = bm
	root.add_child(body)
	for i in 4:
		var rotor := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.18
		cm.height = 0.02
		rotor.mesh = cm
		rotor.position = Vector3(0.42 if i % 2 else -0.42, 0.1, 0.42 if i < 2 else -0.42)
		root.add_child(rotor)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.6, 0.2)
	lamp.light_energy = 1.5
	lamp.omni_range = 4.0
	lamp.position.y = -0.2
	root.add_child(lamp)
	return root


## The busker's tip jar: F -> tip them (data events.busker.tip Credits).
class O42Tip extends Node3D:
	var life: O42Life
	var who: Node3D
	var npc_id := "o42_busker_tip"
	var display_name := "Street Musician"
	var interact_range := 2.6
	var conversation_range := 6.0
	var low_priority := true
	var tipped := false

	func _ready() -> void:
		add_to_group(&"interactable")

	func interact() -> void:
		tip()

	func tip() -> bool:
		var ql := QuestLog.instance()
		var cost := int(life.data.get("events", {}).get("busker", {}).get("tip", 5))
		if tipped or ql.credits < cost:
			ql.notify.emit("You don't have %d Credits to spare." % cost if not tipped else "You've already tipped them.", "system")
			return false
		ql.credits -= cost
		ql.stats_changed.emit()
		tipped = true
		ql.set_flag("o42_busker_tipped")
		CityJobs.add_rep(2)
		if is_instance_valid(who):
			life._bubble(who, "Thank you kindly! This next one's for you.")
		ql.notify.emit("You drop %d Credits in the musician's case." % cost, "system")
		return true
