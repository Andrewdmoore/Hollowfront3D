class_name Telegraph
extends Node3D
## A telegraphed area on the ground (the dungeon's boss and elite abilities): the area drawn faintly, and a brighter
## fill that grows over the wind-up -- the fill timer -- so you can see where it lands and when. When the fill is
## complete it fires (`fired`), flashes and goes; the ability checks who is still inside (contains()).
##   circle  grows out from the middle (a slam, an eruption, falling rocks: the shadow grows)
##   cone    grows out from its tip along -Z (a bite, an acid spray)
##   line    grows from its start to its end (a charge, a sweep's warning)
##   square  grows from the middle (a floor grate's vent)
## time <= 0: a standing zone (an acid pool, a cage, a safe tile's marker) that never fires and lasts until freed or
## `life` runs out. Advances on physics ticks (tests run them at a fixed rate).

signal fired(t: Telegraph)

const DANGER := Color(1.0, 0.16, 0.08)
const SAFE := Color(0.3, 1.0, 0.45)
const ACID := Color(0.55, 0.95, 0.15)
const ENERGY := Color(0.3, 0.75, 1.0)
## A falling rock's shadow: dark and strong (alpha over 1 scales the decal up), with a dusty rim.
const SHADOW := Color(0.02, 0.015, 0.01, 2.0)
const LIFT := 0.06
## The height window above and below the decal that counts as inside (the floor is flat in the arenas).
const HEIGHT := 3.0

enum Shape { CIRCLE, CONE, LINE, SQUARE }

var shape := Shape.CIRCLE
var radius := 1.0          # circle; cone length; square half size
var half_angle := 0.5      # cone
var length := 1.0          # line
var width := 1.0           # line
var time := 1.0
var elapsed := 0.0
## The colour; its alpha scales the decal's (1: the usual faint area and brighter fill).
var color := DANGER
## The rim (circles, squares); default: the colour, lightened.
var rim := Color(0, 0, 0, 0)
## Standing zones: seconds left (-1 = until freed).
var life := -1.0
## Set when it fired.
var done := false
var _fill: MeshInstance3D
var _base: MeshInstance3D
var _flash := 0.0


static func circle(parent: Node, center: Vector3, r: float, wind_up: float, c := DANGER) -> Telegraph:
	var t := Telegraph.new()
	t.shape = Shape.CIRCLE
	t.radius = r
	return t._place(parent, center, Vector3.FORWARD, wind_up, c)


static func cone(parent: Node, tip: Vector3, dir: Vector3, angle_half: float, reach: float, wind_up: float, c := DANGER) -> Telegraph:
	var t := Telegraph.new()
	t.shape = Shape.CONE
	t.radius = reach
	t.half_angle = angle_half
	return t._place(parent, tip, dir, wind_up, c)


static func line(parent: Node, from: Vector3, to: Vector3, w: float, wind_up: float, c := DANGER) -> Telegraph:
	var t := Telegraph.new()
	t.shape = Shape.LINE
	t.width = w
	t.length = Vector2(to.x - from.x, to.z - from.z).length()
	return t._place(parent, from, to - from, wind_up, c)


static func square(parent: Node, center: Vector3, half: float, wind_up: float, c := DANGER) -> Telegraph:
	var t := Telegraph.new()
	t.shape = Shape.SQUARE
	t.radius = half
	return t._place(parent, center, Vector3.FORWARD, wind_up, c)


func _place(parent: Node, at: Vector3, dir: Vector3, wind_up: float, c: Color) -> Telegraph:
	time = wind_up
	color = c
	name = "Telegraph_%s" % Shape.keys()[shape].capitalize()
	add_to_group(&"telegraph")
	parent.add_child(self)
	global_position = at + Vector3.UP * LIFT
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() > 0.001:
		global_rotation = Vector3(0.0, atan2(-flat.x, -flat.z), 0.0)
	var unit := _unit_mesh()
	var strength := c.a
	_base = _mesh(unit, Color(c, minf(0.2 * strength, 1.0)), 1)
	if time > 0.0:
		_fill = _mesh(unit, Color(c, minf(0.42 * strength, 1.0)), 2)
		_set_fill(0.0)
	var edge := _edge_mesh()
	if edge:
		if rim.a <= 0.0:
			rim = Color(0.85, 0.72, 0.55) if c == SHADOW else c.lightened(0.25)
		_mesh(edge, Color(rim, minf(0.75 * maxf(strength, 1.0), 1.0)), 3)
	_base.scale = _extent()
	for k in get_children():
		if k != _fill:
			(k as Node3D).scale = _extent()
	return self


## The fill so far (0..1).
func fraction() -> float:
	return clampf(elapsed / time, 0.0, 1.0) if time > 0.0 else 1.0


## Is `p` inside (flat, within HEIGHT of the decal)?
func contains(p: Vector3) -> bool:
	if absf(p.y - global_position.y) > HEIGHT:
		return false
	var local := global_transform.affine_inverse() * p
	match shape:
		Shape.CIRCLE:
			return Vector2(local.x, local.z).length() <= radius
		Shape.SQUARE:
			return absf(local.x) <= radius and absf(local.z) <= radius
		Shape.CONE:
			var d := Vector2(local.x, -local.z)
			return d.length() <= radius and absf(atan2(d.x, d.y)) <= half_angle
		Shape.LINE:
			return absf(local.x) <= width * 0.5 and -local.z >= -0.5 and -local.z <= length + 0.5
	return false


func _physics_process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			queue_free()
		return
	if time <= 0.0:
		if life >= 0.0:
			life -= delta
			if life <= 0.0:
				queue_free()
		return
	elapsed += delta
	_set_fill(fraction())
	if elapsed >= time and not done:
		done = true
		fired.emit(self)
		_flash = 0.22
		(_base.material_override as StandardMaterial3D).albedo_color = Color(color.lightened(0.4), minf(0.7 * color.a, 0.9))


func _set_fill(f: float) -> void:
	if _fill == null:
		return
	var e := _extent()
	match shape:
		Shape.CIRCLE, Shape.SQUARE:
			_fill.scale = Vector3(e.x * maxf(f, 0.001), 1.0, e.z * maxf(f, 0.001))
		Shape.CONE:
			_fill.scale = Vector3(e.x * maxf(f, 0.001), 1.0, e.z * maxf(f, 0.001))
		Shape.LINE:
			_fill.scale = Vector3(e.x, 1.0, e.z * maxf(f, 0.001))


func _extent() -> Vector3:
	match shape:
		Shape.LINE:
			return Vector3(width, 1.0, length)
		_:
			return Vector3(radius, 1.0, radius)


func _mesh(m: Mesh, c: Color, prio: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.render_priority = prio
	mat.albedo_color = c
	mi.material_override = mat
	mi.position.y = 0.004 * prio
	add_child(mi)
	return mi


## The shape at unit size (radius / length 1), forward -Z.
func _unit_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	match shape:
		Shape.CIRCLE:
			for k in 48:
				var a0 := TAU * k / 48.0
				var a1 := TAU * (k + 1) / 48.0
				v.append_array([Vector3.ZERO, Vector3(cos(a1), 0, sin(a1)), Vector3(cos(a0), 0, sin(a0))])
		Shape.CONE:
			for k in 24:
				var a0 := lerpf(-half_angle, half_angle, k / 24.0)
				var a1 := lerpf(-half_angle, half_angle, (k + 1) / 24.0)
				v.append_array([Vector3.ZERO, Vector3(sin(a0), 0, -cos(a0)), Vector3(sin(a1), 0, -cos(a1))])
		Shape.LINE:
			v.append_array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0, -1), Vector3(-0.5, 0, 0), Vector3(0.5, 0, -1), Vector3(-0.5, 0, -1)])
		Shape.SQUARE:
			v.append_array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## A thin bright rim (circles and squares), so the edge reads against busy floors.
func _edge_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var w := 0.06
	match shape:
		Shape.CIRCLE:
			for k in 48:
				var a0 := TAU * k / 48.0
				var a1 := TAU * (k + 1) / 48.0
				var o0 := Vector3(cos(a0), 0, sin(a0))
				var o1 := Vector3(cos(a1), 0, sin(a1))
				v.append_array([o0 * (1.0 - w), o1, o0, o0 * (1.0 - w), o1 * (1.0 - w), o1])
		Shape.SQUARE:
			for side in 4:
				var b := Basis(Vector3.UP, side * PI * 0.5)
				var q := [b * Vector3(-1, 0, -1), b * Vector3(1, 0, -1), b * Vector3(1 - w, 0, -1 + w), b * Vector3(-1 + w, 0, -1 + w)]
				v.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
		_:
			return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
