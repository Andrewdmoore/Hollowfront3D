class_name Outpost42
extends Node3D
## Outpost-42 seen from outside (assets/models/zones/outpost42_exterior.glb: tools/blender/outpost42_build.py): the
## orbital capital hub. Add one anywhere (the title screen; later the shuttle's approach and the arrival hub's
## exterior): it spins its habitat rings (RingA / RingB about the station's axis, the inner one against the outer),
## blinks its landing and beacon lights in their groups (Blink_<group>) and, with `traffic`, keeps ships coming in to
## its docking cradles (Dock_<n>) from out in space, holding there a while, and leaving again.

const MODEL := "res://assets/models/zones/outpost42_exterior.glb"
const SHIPS := {"courier": "res://assets/models/ships/courier.glb", "hauler": "res://assets/models/ships/hauler.glb",
	"shuttle": "res://assets/models/ships/ashfall_shuttle.glb"}
## Blink groups: [period s, phase 0..1, on-fraction of the period].
const BLINK := {"Red_A": [2.0, 0.0, 0.45], "Red_B": [2.0, 0.5, 0.45], "Green": [3.0, 0.25, 0.6], "White": [1.6, 0.0, 0.08],
	"Amber": [1.2, 0.3, 0.5]}

## Degrees a second (the inner ring turns against the outer).
@export var ring_a_speed := 1.6
@export var ring_b_speed := -2.6
## Ships coming and going at the docking cradles.
@export var traffic := true
## Which ships (SHIPS keys) take turns at the docks, one per entry.
@export var traffic_ships: Array[String] = ["courier", "hauler", "shuttle"]
## How far out (m) a ship starts its approach and ends its departure.
@export var traffic_reach := 900.0

var model: Node3D
var ring_a: Node3D
var ring_b: Node3D
var docks: Array[Node3D] = []
var blink_groups := {}
## Every ship in traffic (tests: are they moving?).
var ships: Array[Node3D] = []
var _time := 0.0
var _legs: Array[Dictionary] = []


func _ready() -> void:
	model = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	ring_a = model.find_child("RingA", true, false) as Node3D
	ring_b = model.find_child("RingB", true, false) as Node3D
	for g in BLINK:
		var n := model.find_child("Blink_" + g, true, false)
		if n:
			blink_groups[g] = n
	for n in model.find_children("Dock_*", "", true, false):
		docks.append(n as Node3D)
	docks.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.name < b.name)
	for m in model.find_children("*", "MeshInstance3D", true, false):
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if String(m.name).contains("Lights") or String(m.name).begins_with("Blink_") or String(m.name).begins_with("Sign_") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if traffic and not docks.is_empty():
		for i in traffic_ships.size():
			_add_traffic(traffic_ships[i], i)


func _process(delta: float) -> void:
	_time += delta
	if ring_a:
		ring_a.rotate_object_local(Vector3.UP, deg_to_rad(ring_a_speed) * delta)
	if ring_b:
		ring_b.rotate_object_local(Vector3.UP, deg_to_rad(ring_b_speed) * delta)
	for g in blink_groups:
		var b: Array = BLINK[g]
		(blink_groups[g] as Node3D).visible = fmod(_time / float(b[0]) + float(b[1]), 1.0) < float(b[2])
	for leg in _legs:
		_fly(leg, delta)


## A ship ready to fly: its model turned so its nose (+X in Blender) faces -Z, under a pivot that look_at() aims.
static func make_ship(kind: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "Ship_" + kind.capitalize()
	var body := (load(SHIPS[kind]) as PackedScene).instantiate() as Node3D
	body.rotation.y = PI * 0.5
	pivot.add_child(body)
	for m in body.find_children("*", "MeshInstance3D", true, false):
		(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pivot


func _add_traffic(kind: String, i: int) -> void:
	var ship := make_ship(kind)
	ship.name = "Traffic_%d_%s" % [i, kind]
	add_child(ship)
	ships.append(ship)
	var leg := {"ship": ship, "kind": kind, "t": 0.0, "dock": i % docks.size(), "phase": "wait", "wait": 6.0 + i * 11.0}
	ship.visible = false
	_legs.append(leg)


## One ship's loop: wait out of sight, come in to a dock (slowing as it arrives), hold, back out, turn and leave.
func _fly(leg: Dictionary, delta: float) -> void:
	var ship: Node3D = leg.ship
	leg.t += delta
	match leg.phase:
		"wait":
			if leg.t >= leg.wait:
				leg.dock = (int(leg.dock) + 1 + randi() % maxi(docks.size() - 1, 1)) % docks.size()
				leg.from = _far_point(leg)
				leg.phase = "in"
				leg.t = 0.0
				leg.dur = 34.0 if leg.kind == "hauler" else 24.0
				ship.visible = true
		"in":
			var k := clampf(leg.t / leg.dur, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - k, 3.0)                     # eases in to the dock
			var to := _mouth(leg)
			var p: Vector3 = leg.from.lerp(to, e) + Vector3.UP * sin(k * PI) * 40.0
			_place(ship, p, to if k < 0.98 else to - _dock_out(leg))
			if k >= 1.0:
				leg.phase = "docked"
				leg.t = 0.0
		"docked":
			if leg.t >= 9.0:
				leg.phase = "out"
				leg.t = 0.0
				leg.to = _far_point(leg)
		"out":
			var k := clampf(leg.t / 26.0, 0.0, 1.0)
			var e := k * k * k                                   # eases away
			var from := _mouth(leg)
			var p: Vector3 = from.lerp(leg.to, e) + Vector3.UP * sin(k * PI) * 30.0
			_place(ship, p, leg.to)
			if k >= 1.0:
				leg.phase = "wait"
				leg.t = 0.0
				leg.wait = randf_range(8.0, 22.0)
				ship.visible = false


func _dock_out(leg: Dictionary) -> Vector3:
	return (docks[int(leg.dock)].global_basis.x * Vector3(1, 0, 1)).normalized()


func _mouth(leg: Dictionary) -> Vector3:
	return docks[int(leg.dock)].global_position + _dock_out(leg) * (14.0 if leg.kind == "hauler" else 8.0)


## Out in space beyond the dock (the shuttle comes up from below: from Ashfall).
func _far_point(leg: Dictionary) -> Vector3:
	var out := _dock_out(leg).rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var up := -0.75 if leg.kind == "shuttle" else randf_range(-0.25, 0.35)
	return _mouth(leg) + (out + Vector3.UP * up).normalized() * traffic_reach


func _place(ship: Node3D, p: Vector3, facing: Vector3) -> void:
	var last := ship.global_position
	ship.global_position = p
	var dir := facing - p
	if dir.length() > 0.5 and absf(dir.normalized().dot(Vector3.UP)) < 0.98:
		var want := ship.global_transform.looking_at(facing, Vector3.UP).basis
		ship.global_basis = ship.global_basis.slerp(want, 0.08).orthonormalized() if last.distance_to(p) < 50.0 else want
