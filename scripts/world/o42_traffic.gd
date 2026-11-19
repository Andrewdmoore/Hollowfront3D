extends Node
## Outpost-42's traffic (Outpost42City): ships flying the ShipPath_<n> lanes past the windows -- each path is its empty
## then its ShipPath_<n>_<kk> points in order (markers.json; "loop" for the orbit) -- couriers, haulers and shuttles
## (Outpost42.make_ship), eased along a smooth curve through the points, a pause out of sight between runs; and the
## Ashfall shuttle parked on its pad at the Docks (Docks_AshfallShuttle), the way home (O42Places' return terminal).

## Ships per path and their kinds.
const FLEET := {1: ["courier"], 2: ["courier", "hauler"], 3: ["hauler", "courier", "courier"], 4: ["courier"], 5: ["hauler"],
	6: ["courier"], 7: ["courier", "hauler"], 8: ["shuttle"]}
## Cruise speed (m/s) by kind.
const SPEED := {"courier": 85.0, "hauler": 45.0, "shuttle": 60.0}
const SCALE := {"courier": 1.6, "hauler": 2.0, "shuttle": 1.4}

var city: Outpost42City
var ships: Array[Dictionary] = []
var paths := {}               # n -> {points: PackedVector3Array (city space), loop}
var docked_shuttle: Node3D


func _ready() -> void:
	name = "O42Traffic"
	city = get_parent() as Outpost42City
	for pn in city.marker_names("ShipPath_"):
		var n := String(pn).trim_prefix("ShipPath_")
		if not n.is_valid_int():
			continue
		var pts := PackedVector3Array([(city.markers[pn].xform as Transform3D).origin])
		for child in city.marker_names(pn + "_"):
			pts.append((city.markers[child].xform as Transform3D).origin)
		if pts.size() >= 2:
			paths[int(n)] = {"points": pts, "loop": bool(city.marker_props(pn).get("loop", false))}
	for n: int in paths:
		var kinds: Array = FLEET.get(n, ["courier"])
		for i in kinds.size():
			var ship := Outpost42.make_ship(String(kinds[i]))
			ship.name = "Traffic_%d_%d" % [n, i]
			ship.scale = Vector3.ONE * float(SCALE[kinds[i]])
			city.add_child(ship)
			var length := _length(paths[n].points, paths[n].loop)
			ships.append({"ship": ship, "path": n, "kind": kinds[i], "length": length,
				"s": length * float(i) / kinds.size(), "wait": 0.0 if paths[n].loop else 4.0 + i * 9.0})
	if city.has_marker("Docks_AshfallShuttle_NoCol") or city.has_marker("Docks_AshfallShuttle"):
		var mk := "Docks_AshfallShuttle_NoCol" if city.has_marker("Docks_AshfallShuttle_NoCol") else "Docks_AshfallShuttle"
		docked_shuttle = (load(Outpost42.SHIPS["shuttle"]) as PackedScene).instantiate() as Node3D
		docked_shuttle.name = "AshfallShuttle_Docked"
		city.add_child(docked_shuttle)
		docked_shuttle.transform = city.markers[mk].xform


func _length(pts: PackedVector3Array, loop: bool) -> float:
	var l := 0.0
	for i in pts.size() - 1:
		l += pts[i].distance_to(pts[i + 1])
	if loop:
		l += pts[pts.size() - 1].distance_to(pts[0])
	return l


## A point `s` metres along path `pts` (Catmull-Rom through the points, by segment length).
func _at(pts: PackedVector3Array, loop: bool, s: float) -> Vector3:
	var n := pts.size()
	var segs := n if loop else n - 1
	for i in segs:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var d := a.distance_to(b)
		if s <= d or i == segs - 1:
			var t := clampf(s / maxf(d, 0.01), 0.0, 1.0)
			var p0 := pts[(i - 1 + n) % n] if (loop or i > 0) else a
			var p3 := pts[(i + 2) % n] if (loop or i + 2 < n) else b
			return 0.5 * ((2.0 * a) + (-p0 + b) * t + (2.0 * p0 - 5.0 * a + 4.0 * b - p3) * t * t + (-p0 + 3.0 * a - 3.0 * b + p3) * t * t * t)
		s -= d
	return pts[n - 1]


func _process(delta: float) -> void:
	if city == null or not city.inside:
		return
	for sh in ships:
		var ship: Node3D = sh.ship
		var p: Dictionary = paths[sh.path]
		if float(sh.wait) > 0.0:
			sh.wait = float(sh.wait) - delta
			ship.visible = false
			continue
		ship.visible = true
		sh.s = float(sh.s) + float(SPEED[sh.kind]) * delta
		if float(sh.s) >= float(sh.length):
			if p.loop:
				sh.s = fmod(float(sh.s), float(sh.length))
			else:
				sh.s = 0.0
				sh.wait = randf_range(6.0, 20.0)
				continue
		var pos := _at(p.points, p.loop, sh.s)
		var ahead := _at(p.points, p.loop, minf(float(sh.s) + 30.0, float(sh.length) - 0.1) if not p.loop else fmod(float(sh.s) + 30.0, float(sh.length)))
		ship.position = pos
		if ahead.distance_to(pos) > 0.5:
			var want := Transform3D(Basis(), pos).looking_at(ahead, Vector3.UP).basis.scaled(Vector3.ONE * float(SCALE[sh.kind]))
			ship.basis = want


## How many ships are flying now (tests).
func flying() -> int:
	return ships.filter(func(s: Dictionary) -> bool: return (s.ship as Node3D).visible).size()
