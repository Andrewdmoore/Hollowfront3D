class_name Telegraph
extends Node3D
## A telegraphed area on the ground (boss and elite abilities, Torchman grenades, elite slams): the area drawn faintly,
## and a brighter fill that grows over the wind-up -- the fill timer -- so you can see where it lands and when. When
## the fill is complete it fires (`fired`), flashes and goes; the ability checks who is still inside (contains()).
## It lies on the floor: placed where a ray straight down from the spot meets the world (floor_point: through anyone
## standing there), drawn as Decals projected down onto whatever is under it -- slopes, stairs, ramps, grates -- with a
## box as tall as the floor rises and falls under the shape (_fit_to_floor); characters' meshes are on CHARACTER_LAYER
## (keep_off), which the decals skip, and steep faces fade out (normal_fade).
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
## How far above / below the decal's floor (and its slope's rise and fall) still counts as inside.
const HEIGHT := 3.0
## floor_point's ray: from this far above the spot to this far below it, on the world layer.
const PROBE_UP := 2.5
const PROBE_DOWN := 12.0
const WORLD_LAYER := 1
## The most a shape's floor may rise or fall from its centre and still be painted (one storey).
const MAX_SPAN := 4.0
## The decals' textures' size, and how steep a surface still takes paint (Decal.normal_fade: floors, slopes, stair
## treads -- not walls, nor the legs of anyone standing in it).
const TEX := 128
const NORMAL_FADE := 0.3
## The render layer characters' meshes are on (keep_off): the decals skip it, so they never paint anyone standing in them.
const CHARACTER_LAYER := 1 << 10
## How much the decals glow (x their layer's alpha): enough to read in the dark caves, not to light them up.
const EMISSION := 0.15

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
## Marks a timer, not a blow (an egg sac's hatch ring): nothing to step out of (AI companions don't dodge it).
var harmless := false
var _fill: Decal
var _base: Decal
var _flash := 0.0
var _span_lo := -0.6        # the floor's fall / rise under the shape, from its centre (_fit_to_floor)
var _span_hi := 0.6
static var _textures := {}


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
	var flat := Vector3(dir.x, 0.0, dir.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length() > 0.001 else 0.0
	var ground := floor_point(self, at)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), ground + Vector3.UP * LIFT)
	_fit_to_floor()
	var strength := c.a
	_base = _decal(_texture(false), Color(c, minf(0.2 * strength, 1.0)), 1)
	if time > 0.0:
		_fill = _decal(_texture(false), Color(c, minf(0.42 * strength, 1.0)), 2)
		_set_fill(0.0)
	var edge := _texture(true)
	if edge:
		if rim.a <= 0.0:
			rim = Color(0.85, 0.72, 0.55) if c == SHADOW else c.lightened(0.25)
		_decal(edge, Color(rim, minf(0.75 * maxf(strength, 1.0), 1.0)), 3)
	_size_decal(_base, 1.0)
	for k in get_children():
		if k != _fill and k is Decal:
			_size_decal(k as Decal, 1.0)
	return self


## Puts `root`'s meshes -- and any added under it later (gear, a rebuilt body) -- on CHARACTER_LAYER only, out of the
## telegraphs' reach (players, mobs, NPCs).
static func keep_off(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).layers = CHARACTER_LAYER
	if not root.child_entered_tree.is_connected(keep_off):
		root.child_entered_tree.connect(keep_off)
	for c in root.get_children():
		keep_off(c)


## The floor under `p`: a ray down from a little above it onto the world (layer 1), passing through bodies -- the
## player's capsule is on layer 1 too, so a plain ray from over someone's head lands on their head -- and never
## catching the inside of a ceiling (no back faces). `p` itself when there's no floor below.
static func floor_point(from: Node3D, p: Vector3, above := PROBE_UP) -> Vector3:
	if from == null or not from.is_inside_tree():
		return p
	var space := from.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * above, p + Vector3.DOWN * PROBE_DOWN, WORLD_LAYER)
	q.hit_back_faces = false
	q.hit_from_inside = false
	var skip: Array[RID] = []
	for i in 6:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return p
		if hit.collider is CharacterBody3D or hit.collider is RigidBody3D:
			skip.append(hit.rid)
			continue
		return hit.position
	return p


## How far the floor under the shape rises and falls from where it's centred (slopes, stairs, ramps): the decals'
## box is that tall, so they paint all of it -- and only floors (normal_fade: not walls, not anyone standing in it).
func _fit_to_floor() -> void:
	var probes: Array[Vector3] = []
	match shape:
		Shape.CIRCLE, Shape.SQUARE:
			for k in 8:
				var a := TAU * k / 8.0
				probes.append(Vector3(cos(a), 0.0, sin(a)) * radius * 0.75)
				probes.append(Vector3(cos(a), 0.0, sin(a)) * radius * 0.4)
		Shape.CONE:
			for k in 5:
				var a := lerpf(-half_angle, half_angle, k / 4.0)
				for d in [0.4, 0.8]:
					probes.append(Vector3(sin(a), 0.0, -cos(a)) * radius * d)
		Shape.LINE:
			for k in 9:
				probes.append(Vector3(0.0, 0.0, -length * k / 8.0))
	var lo := 0.0
	var hi := 0.0
	var origin := global_position
	for lp in probes:
		var w := global_transform * lp
		var reach := minf(Vector2(lp.x, lp.z).length() + 0.5, MAX_SPAN)     # a floor no steeper than 45 degrees
		var f := floor_point(self, Vector3(w.x, origin.y, w.z), PROBE_UP + reach)
		if f.is_equal_approx(Vector3(w.x, origin.y, w.z)):
			continue
		var dy := f.y - origin.y
		if absf(dy) > reach:
			continue                   # a wall, a ledge, the rock's outside -- not this floor
		lo = minf(lo, dy)
		hi = maxf(hi, dy)
	_span_lo = lo - 0.6
	_span_hi = hi + 0.6


## The fill so far (0..1).
func fraction() -> float:
	return clampf(elapsed / time, 0.0, 1.0) if time > 0.0 else 1.0


## Is `p` inside (flat, and on the floor it's painted on: within HEIGHT of it, its slope included)?
func contains(p: Vector3) -> bool:
	var dy := p.y - global_position.y
	if dy < _span_lo - HEIGHT * 0.5 or dy > _span_hi + HEIGHT:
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
		_base.modulate = Color(color.lightened(0.4), minf(0.7 * color.a, 0.9))


func _set_fill(f: float) -> void:
	if _fill:
		_size_decal(_fill, maxf(f, 0.001))


## The shape's box on the floor (local, -Z forward): its centre and size across (x, z), the tip / start at the origin.
func _footprint() -> Array:
	match shape:
		Shape.LINE:
			return [Vector3(0.0, 0.0, -length * 0.5), Vector3(width, 0.0, length)]
		Shape.CONE:
			var xh := radius if half_angle >= PI * 0.5 else radius * sin(half_angle)
			var back := maxf(0.0, -radius * cos(half_angle))
			return [Vector3(0.0, 0.0, (back - radius) * 0.5), Vector3(xh * 2.0, 0.0, radius + back)]
		_:
			return [Vector3.ZERO, Vector3(radius * 2.0, 0.0, radius * 2.0)]


## Sizes a decal to the shape grown to `f` (the fill: out from the middle, the tip, or the start).
func _size_decal(d: Decal, f: float) -> void:
	var fp := _footprint()
	var c: Vector3 = fp[0]
	var sz: Vector3 = fp[1]
	var k := Vector3(1.0, 1.0, f) if shape == Shape.LINE else Vector3(f, 1.0, f)
	d.position = Vector3(c.x * k.x, (_span_lo + _span_hi) * 0.5, c.z * k.z)
	d.size = Vector3(maxf(sz.x * k.x, 0.01), _span_hi - _span_lo, maxf(sz.z * k.z, 0.01))


## A decal projected down onto whatever floor is under it (hugging slopes, stairs and ramps).
func _decal(tex: Texture2D, c: Color, prio: int) -> Decal:
	var d := Decal.new()
	d.texture_albedo = tex
	if color != SHADOW:
		d.texture_emission = tex                     # (premultiplied: dark outside the shape -- decal emission ignores alpha)
		d.emission_energy = minf(c.a, 1.0) * EMISSION
	d.modulate = c
	d.albedo_mix = 1.0
	d.normal_fade = NORMAL_FADE
	d.cull_mask = 0xFFFFF & ~CHARACTER_LAYER
	d.upper_fade = 0.15
	d.lower_fade = 0.15
	d.sorting_offset = prio
	add_child(d)
	return d


## The shape's texture (`edge`: its thin bright rim -- circles and squares only, null otherwise), across the
## footprint's box; made once per shape (and cone angle).
func _texture(edge: bool) -> Texture2D:
	if edge and not (shape == Shape.CIRCLE or shape == Shape.SQUARE):
		return null
	var key := "%s_%s_%d" % [Shape.keys()[shape], edge, roundi(rad_to_deg(half_angle)) if shape == Shape.CONE else 0]
	if _textures.has(key):
		return _textures[key]
	var img := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
	var fp := _footprint()
	var c: Vector3 = fp[0]
	var sz: Vector3 = fp[1]
	var aa := 1.5 / TEX
	for y in TEX:
		for x in TEX:
			var u := (x + 0.5) / TEX
			var v := (y + 0.5) / TEX
			var a := 0.0
			match shape:
				Shape.CIRCLE:
					var r := Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0).length()
					a = clampf((1.0 - r) / (aa * 2.0), 0.0, 1.0)
					if edge:
						a *= clampf((r - 0.93) / (aa * 2.0), 0.0, 1.0)
				Shape.SQUARE:
					a = 1.0
					if edge:
						var m := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
						a = 1.0 - clampf((m - 0.03) / aa, 0.0, 1.0)
				Shape.CONE:
					# the box: x across, v down the decal's +Z (v = 0 at its -Z end: the far edge; v = 1: the tip)
					var lx := c.x + (u - 0.5) * sz.x
					var lz := c.z + (v - 0.5) * sz.z
					var d2 := Vector2(lx, -lz) / maxf(radius, 0.001)
					var ang := absf(atan2(d2.x, d2.y))
					a = clampf((1.0 - d2.length()) / (aa * 2.0), 0.0, 1.0) * clampf((half_angle - ang) * TEX * 0.25, 0.0, 1.0)
				Shape.LINE:
					a = 1.0
			img.set_pixel(x, y, Color(a, a, a, a))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex
