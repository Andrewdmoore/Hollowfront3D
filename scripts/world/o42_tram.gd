extends Node
## Outpost-42's maglev (Outpost42City): TRAINS trains of the .blend's three cars (tram.glb, Tram_Car_*) run round the
## Ring Promenade's track, counter-clockwise from station to station (Tram_Station_1..8: track_angle, station name),
## dwelling DWELL s at each with the doors open and easing up to CRUISE m/s between them. Each station has a terminal
## on its platform (TramTerminal): F shows where the next car is; with a car in, Board and pick a stop
## (ChoiceMenu) -- the player sits in the middle car (a carried Sittable: TestPlayer3D.seat_locked keeps them on it)
## and rides it round, through every stop between, and is set down on the destination's platform. Waiting for a car
## with a stop picked boards the next one in.

const DWELL := 8.0
const CRUISE := 20.0
## Seconds to speed up / slow down at each end of a leg.
const EASE := 4.0
const TRAINS := 3

var city: Outpost42City
var stations: Array[Dictionary] = []   # in track order: {marker, name, angle (rad), pos, platform (world)}
var trains: Array[Dictionary] = []     # {cars: [Node3D], phi, at (station index), state ("dwell"/"move"), t, leg, seat}
var radius := 311.0
var height := 10.8
var _cars0: Array = []                  # [xform (city space)]
var _phi0 := 0.0
var _car_scene: PackedScene
## The ride in progress: {train, to (station index)}, or {} -- and a stop picked while waiting for a car.
var ride := {}
var waiting := {}


func _ready() -> void:
	name = "O42Tram"
	city = get_parent() as Outpost42City
	for n in city.marker_names("Tram_Station_"):
		var tail := String(n).trim_prefix("Tram_Station_")
		if not tail.is_valid_int():
			continue
		var xf: Transform3D = city.markers[n].xform
		var p := city.marker_props(n)
		stations.append({"marker": n, "name": String(p.get("station", n)).capitalize(), "label": String(p.get("station", n)),
			"angle": deg_to_rad(float(p.get("track_angle", rad_to_deg(atan2(-xf.origin.z, xf.origin.x))))), "pos": xf.origin, "index": int(tail)})
		radius = Vector2(xf.origin.x, xf.origin.z).length()
		height = xf.origin.y
	stations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return fposmod(a.angle, TAU) < fposmod(b.angle, TAU))
	for c: Dictionary in city.manifest.get("tram_cars", []):
		_cars0.append(Outpost42City._xf(c.xform))
	if _cars0.is_empty() or stations.is_empty():
		return
	var sx := 0.0
	var sy := 0.0
	for x: Transform3D in _cars0:
		sx += cos(atan2(-x.origin.z, x.origin.x))
		sy += sin(atan2(-x.origin.z, x.origin.x))
	_phi0 = atan2(sy, sx)
	_car_scene = load(String(city.manifest.get("tram", Outpost42City.DIR + "tram.glb"))) as PackedScene
	for i in TRAINS:
		var at := int(round(float(i) * stations.size() / TRAINS)) % stations.size()
		var tr := {"cars": [], "phi": fposmod(stations[at].angle, TAU), "at": at, "state": "dwell", "t": DWELL * float(i) / TRAINS,
			"leg": 0.0, "from": 0.0, "id": i}
		var cars := _car_scene.instantiate() as Node3D
		cars.name = "Train_%d" % i
		city.add_child(cars)
		O42Materials.apply(cars)
		for car in cars.get_children():
			if car is Node3D:
				(tr.cars as Array).append(car)
		var seat := Sittable.new()
		seat.name = "RideSeat"
		seat.kind = "bench"
		seat.seat_id = "tram_%d" % i
		seat.set_meta(&"carried", true)
		cars.add_child(seat)
		seat.remove_from_group(&"interactable")
		tr["seat"] = seat
		tr["root"] = cars
		trains.append(tr)
		_place(tr)
	for s in stations:
		var term := TramTerminal.new()
		term.tram = self
		term.station = stations.find(s)
		term.name = "TramTerminal_%d" % int(s.index)
		city.add_child(term)
		term.position = (s.pos as Vector3) - Vector3((s.pos as Vector3).x, 0, (s.pos as Vector3).z).normalized() * 4.0 + Vector3.UP * 0.1


## A station's platform (world): the deck beside the track, found once its chunk's collision is in (the ring's shell is
## always loaded), else the station's lift at street level.
func platform(i: int) -> Vector3:
	var s: Dictionary = stations[i]
	if s.has("platform"):
		return s.platform
	var p: Vector3 = s.pos
	var radial := Vector3(p.x, 0.0, p.z).normalized()
	var space := city.get_world_3d().direct_space_state
	for off in [-4.0, -5.0, -6.0, 4.0, 5.0, 6.0, -3.5, 3.5, -7.0, 7.0]:
		var q := city.to_global(p + radial * off)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 3.0, q + Vector3.DOWN * 3.0, 1))
		if not hit.is_empty() and absf((hit.position as Vector3).y - city.to_global(p).y) < 1.6:
			s["platform"] = hit.position
			return hit.position
	var lift := "Elevator_Tram_%d" % int(s.index)
	return city.marker_pos(lift) if city.has_marker(lift) else city.to_global(p)


func _place(tr: Dictionary) -> void:
	var rot := Basis(Vector3.UP, float(tr.phi) - _phi0)
	var cars: Array = tr.cars
	for i in cars.size():
		var x0: Transform3D = _cars0[i] if i < _cars0.size() else _cars0[0]
		(cars[i] as Node3D).transform = Transform3D(rot, Vector3.ZERO) * x0
	var mid := cars[cars.size() / 2] as Node3D
	var seat: Sittable = tr.seat
	seat.transform = Transform3D(mid.transform.basis.orthonormalized().rotated(Vector3.UP, PI * 0.5), mid.transform.origin + Vector3.UP * 0.2)


func _process(delta: float) -> void:
	if trains.is_empty():
		return
	for tr in trains:
		tr.t = float(tr.t) + delta
		if tr.state == "dwell":
			if float(tr.t) >= DWELL:
				var nxt := (int(tr.at) + 1) % stations.size()
				tr.from = float(tr.phi)
				tr.leg = fposmod(float(stations[nxt].angle) - float(tr.phi), TAU)
				tr.state = "move"
				tr.t = 0.0
		else:
			var dist := float(tr.leg) * radius
			var dur := dist / CRUISE + EASE
			var k := clampf(float(tr.t) / dur, 0.0, 1.0)
			var e := k * k * (3.0 - 2.0 * k) if dist < CRUISE * EASE * 2.0 else _trapezoid(float(tr.t), dur)
			tr.phi = fposmod(float(tr.from) + float(tr.leg) * e, TAU)
			if k >= 1.0:
				tr.at = (int(tr.at) + 1) % stations.size()
				tr.phi = fposmod(float(stations[int(tr.at)].angle), TAU)
				tr.state = "dwell"
				tr.t = 0.0
				_arrived(tr)
		_place(tr)


## 0..1 along a leg of `dur` s: accelerating for EASE/2, cruising, slowing for EASE/2.
func _trapezoid(t: float, dur: float) -> float:
	var a := EASE * 0.5
	var v := 1.0 / (dur - a)                     # (peak speed in legs per second: the area under the trapezoid is 1)
	if t < a:
		return 0.5 * v * t * t / a
	if t > dur - a:
		var r := dur - t
		return 1.0 - 0.5 * v * r * r / a
	return 0.5 * v * a + v * (t - a)


## The train dwelling at station `i`, or {}.
func docked_at(i: int) -> Dictionary:
	for tr in trains:
		if tr.state == "dwell" and int(tr.at) == i:
			return tr
	return {}


## Seconds until the next train reaches station `i` (0 with one in).
func eta(i: int) -> float:
	var best := INF
	for tr in trains:
		if tr.state == "dwell" and int(tr.at) == i:
			return 0.0
		var stops := (i - int(tr.at) + stations.size()) % stations.size()
		var t := 0.0
		var cur := int(tr.at)
		for k in stops:
			var nxt := (cur + 1) % stations.size()
			var leg := fposmod(float(stations[nxt].angle) - float(stations[cur].angle), TAU) * radius
			t += leg / CRUISE + EASE + (DWELL if k > 0 else 0.0)
			cur = nxt
		if tr.state == "dwell":
			t += DWELL - float(tr.t)
		else:
			t -= float(tr.t)
		best = minf(best, maxf(t, 0.0))
	return best


## Board the train in at station `from` (or wait for the next) and ride it to station `to`.
func request(from: int, to: int) -> void:
	if to == from or to < 0:
		return
	var tr := docked_at(from)
	if tr.is_empty():
		waiting = {"from": from, "to": to}
		QuestLog.instance().notify.emit("Next car to %s in %d s." % [stations[to].name, int(ceil(eta(from)))], "system")
		return
	_board(tr, to)


func _board(tr: Dictionary, to: int) -> void:
	var player := Interaction.instance().get_player()
	if player == null or not player.has_method("sit_on"):
		return
	waiting = {}
	if player.get("seat"):
		player.stop_emote()
	var seat: Sittable = tr.seat
	seat.global_position = seat.global_position         # (in the tree: the player snaps to it)
	if not player._sit_now(seat):
		return
	player.seat_locked = true
	ride = {"train": tr, "to": to}
	QuestLog.instance().notify.emit("The doors hiss shut. Next stop... %s." % stations[(int(tr.at) + 1) % stations.size()].name, "system")


func _arrived(tr: Dictionary) -> void:
	var player := Interaction.instance().get_player()
	if not ride.is_empty() and ride.train == tr:
		var here := int(tr.at)
		if here == int(ride.to):
			ride = {}
			if player:
				player.seat_locked = false
				player.stop_emote()
				Outpost42City._put(player, Transform3D(Basis(Vector3.UP, atan2(-(stations[here].pos as Vector3).x, -(stations[here].pos as Vector3).z)), platform(here)))
			QuestLog.instance().notify.emit("%s." % stations[here].name, "system")
		else:
			QuestLog.instance().notify.emit("%s. Next stop: %s." % [stations[here].name, stations[(here + 1) % stations.size()].name], "system")
	elif not waiting.is_empty() and int(waiting.from) == int(tr.at) and player \
			and player.global_position.distance_to(platform(int(tr.at))) < 14.0:
		_board(tr, int(waiting.to))


## Is the player riding now?
func riding() -> bool:
	return not ride.is_empty()


## The station index whose platform is nearest world point `p`.
func nearest_station(p: Vector3) -> int:
	var best := 0
	for i in stations.size():
		if city.to_global(stations[i].pos).distance_to(p) < city.to_global(stations[best].pos).distance_to(p):
			best = i
	return best


## A station's terminal on its platform: F -> the stops (ChoiceMenu).
class TramTerminal extends Node3D:
	var tram: Node
	var station := 0
	var npc_id := "tram_terminal"
	var display_name := "Maglev"
	var interact_range := 3.0
	var conversation_range := 6.0
	var _hint: Label3D

	func _ready() -> void:
		npc_id = "tram_terminal_%d" % station
		add_to_group(&"interactable")
		add_to_group(&"tram_terminal")
		_hint = Label3D.new()
		_hint.text = "[F] Maglev: %s" % String(tram.stations[station].name)
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 26
		_hint.outline_size = 10
		_hint.pixel_size = 0.004
		_hint.position.y = 1.6
		_hint.modulate = Color(0.55, 0.9, 1.0)
		_hint.visible = false
		add_child(_hint)

	func _process(_d: float) -> void:
		if not tram.stations[station].has("platform") and tram.city.inside and tram.city.is_loaded("RingPromenade_Arch"):
			global_position = tram.platform(station)      # (on the platform once the ring's shell is in to find it)
		var p := Interaction.instance().get_player()
		_hint.visible = p != null and Interaction.flat_distance(self, p) <= interact_range and absf(p.global_position.y - global_position.y) < 2.0
		interact_range = 3.0 if p and absf(p.global_position.y - global_position.y) < 2.0 else 0.0

	func interact() -> void:
		var opts: Array[String] = []
		var dis: Array[int] = []
		for i in tram.stations.size():
			opts.append(String(tram.stations[i].name))
			if i == station:
				dis.append(i)
		var e: float = tram.eta(station)
		var line := "A car is in: board and pick your stop." if e <= 0.0 else "Next car in %d s. Pick your stop: you board when it's in." % int(ceil(e))
		ChoiceMenu.open(get_tree(), "Maglev  ·  " + String(tram.stations[station].name), line, opts,
			func(i: int) -> void: tram.request(station, i), self, dis)
