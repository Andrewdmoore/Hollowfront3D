extends SceneTree
## Every staircase walked, up and down, in the real game scene (docs/OUTPOST42.md "Colour and stairs"):
##   Ashfall Station   MainHall_Stair, the walkway stairs, the shuttle ramp
##   the Ashen Reaches the Workers' Block stair, the Pump Station's basement ramp
##   Outpost-42        every flight in assets/models/zones/outpost42/city/stairs.json (tools/blender/outpost42_stairs.py)
## For each flight:
##   walk    a body shaped like the player's walks from the foot to past the top and back down (CharacterBody3D,
##           move_and_slide, the player's floor angle; no step-up help -- the ramps under the steps carry it), and must
##           arrive at the far landing's height
##   room    2.5 m of headroom over the flight and its top landing (rays up from the walking line: no ceiling, balcony
##           or roof underside in the way)
##   clear   no prop, sign or clutter in the space you walk through (pack props' placements and small meshes whose
##           bounds cut the walking column)
## Run: godot --headless --path . -s res://tools/verify_stairs.gd     (exit 1 on a FAIL)

const TestEnv := preload("res://tools/test_env.gd")

const HEADROOM := 2.5
const SPEED := 4.0
## The player's step-up (scenes/test/test_player_3d.tscn step_height): the walker may take a kerb this high getting on
## and off a flight, never on it.
const STEP_UP := 0.35
## How far past the top a flight's landing must let you walk straight on (and have headroom).
const LANDING := 0.8
const STATION := ["MainHall_Stair", "Walkway_Stair_East", "Walkway_Stair_North", "Walkway_Stair_West",
	"WorkersBlock_StairRamp", "PumpStation_BasementRamp"]
## Meshes that belong on a stair (its own parts, rails, the floors round it), never "in the way".
const OWN := ["Stair", "Rail", "Ramp", "Landing", "Tread", "Floor", "Deck", "Platform", "Pillar", "Balustrade", "Grate",
	"Shell", "Buildings", "Roofs", "Gallery", "Strip", "Lit_", "Light", "Glass", "Holo", "Neon", "Puddle", "Decal", "Cable"]

var _ok := true
var _fails := 0
var _scene: Node3D
var _player: Node3D
var _walker: CharacterBody3D
var _city: Outpost42City
var _trace := false


func _initialize() -> void:
	if not TestEnv.start(self, "verify_stairs"):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[stairs]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
	if not cond:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(30)
	_player = _scene.get_node("TestPlayer3D")
	_make_walker()
	_park_player()
	print("[stairs] Ashfall Station and the Ashen Reaches")
	for nm in STATION:
		if OS.get_environment("STAIRS_TRACE") != "" and nm not in OS.get_environment("STAIRS_TRACE").split(","):
			continue
		_trace = nm in OS.get_environment("STAIRS_TRACE").split(",")
		var n := _scene.find_child(nm, true, false) as Node3D
		if n == null:
			_check(false, "%s is in the scene" % nm)
			continue
		var f := _flight_of(n)
		if f.is_empty():
			_check(false, "%s: its two ends found" % nm)
			continue
		await _audit(nm, f.foot, f.top, float(f.width), [n])
	if OS.get_environment("STAIRS_ONLY") == "station":
		quit(0)
		return
	print("[stairs] Outpost-42")
	_city = Outpost42City.instance(self)
	await _city.prepare((_city.markers["Spawn_Arrival"].xform as Transform3D).origin)
	_city.enter(_player, "Spawn_Arrival")
	await _frames(10)
	_park_player()
	var reg := Outpost42City._json(Outpost42City.DIR + "stairs.json")
	var list: Array = reg.get("stairs", [])
	_check(list.size() >= 26, "%d flights in stairs.json" % list.size())
	for s: Dictionary in list:
		if OS.get_environment("STAIRS_TRACE") != "" and String(s.name) not in OS.get_environment("STAIRS_TRACE").split(","):
			continue
		var foot := _v(s.foot)
		var top := _v(s.top)
		await _goto((foot + top) / 2.0)
		_trace = String(s.name) in OS.get_environment("STAIRS_TRACE").split(",")
		await _audit("O42 " + String(s.name), _city.to_global(foot), _city.to_global(top), float(s.width), [])
	_player.global_position = _city.to_global(_v(list[0].foot)) + Vector3.UP
	print("[stairs] %s (%d failed)" % ["ALL OK" if _ok else "FAILED", _fails])
	quit(0 if _ok else 1)


## The player out of the walker's way: no collision, not processing (it's only moved round to stream the city in).
func _park_player() -> void:
	var co := _player as CollisionObject3D
	if co:
		co.collision_layer = 0
		co.collision_mask = 0
	_player.process_mode = Node.PROCESS_MODE_DISABLED


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## Streams round `local` and then makes sure every chunk within 40 m of it is in (whatever the streaming rules would
## hold back -- a district behind the Concourse's drum, say): a flight is judged with all its neighbours there.
func _goto(local: Vector3) -> void:
	_player.global_position = _city.to_global(local) + Vector3.UP * 0.2
	for i in 600:
		await process_frame
		_city.stream(local)
		for k: String in _city.chunks:
			if _city._cell_distance(_city.chunks[k].spec, local) < 40.0:
				_city._request(k)
				_city._poll(k)
		var loading := _city.chunks.keys().filter(func(k: String) -> bool: return _city.chunks[k].state == "loading")
		if i > 20 and loading.is_empty():
			break
	await _frames(10)


## A body the player's shape (its own collision shape copied), the player's floor rules, nothing else.
func _make_walker() -> void:
	_walker = CharacterBody3D.new()
	_walker.name = "StairWalker"
	var cs := CollisionShape3D.new()
	var src := _player.find_children("*", "CollisionShape3D", true, false)
	if not src.is_empty() and (src[0] as CollisionShape3D).shape:
		cs.shape = (src[0] as CollisionShape3D).shape.duplicate()
		cs.position = (src[0] as CollisionShape3D).position
	else:
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.8
		cs.shape = cap
		cs.position = Vector3(0, 0.9, 0)
	_walker.add_child(cs)
	_walker.collision_mask = 1
	_walker.collision_layer = 0
	_walker.floor_max_angle = deg_to_rad(46.0)
	_walker.floor_snap_length = 0.5
	_walker.floor_constant_speed = true
	root.add_child(_walker)


## A station / Reaches stair or ramp (a wedge: tools/blender/station_v2.py ramp_stair, zone_buildings.py): its sloped
## top face's low edge is the foot, its high edge the top, the low edge's length the width.
func _flight_of(n: Node3D) -> Dictionary:
	var mi := n as MeshInstance3D
	if mi == null or mi.mesh == null:
		return {}
	var tris := mi.mesh.get_faces()
	var xf := mi.global_transform
	var pts: Array[Vector3] = []
	for i in range(0, tris.size(), 3):
		var a := xf * tris[i]
		var b := xf * tris[i + 1]
		var c := xf * tris[i + 2]
		var nrm := (b - a).cross(c - a).normalized()
		if absf(nrm.y) > 0.2 and absf(nrm.y) < 0.98:
			pts.append_array([a, b, c])
	if pts.is_empty():
		return {}
	var lo := INF
	var hi := -INF
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for p in pts:
		if p.y < lo + 0.05 and not low.any(func(q: Vector3) -> bool: return q.distance_to(p) < 0.01):
			low.append(p)
		elif p.y > hi - 0.05 and not high.any(func(q: Vector3) -> bool: return q.distance_to(p) < 0.01):
			high.append(p)
	var foot := Vector3.ZERO
	for p in low:
		foot += p / low.size()
	var top := Vector3.ZERO
	for p in high:
		top += p / high.size()
	var w := 0.0
	for p in low:
		for q in low:
			w = maxf(w, p.distance_to(q))
	return {"foot": foot, "top": top, "width": w}


func _floor_at(p: Vector3, from_y: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, from_y, p.z), Vector3(p.x, from_y - 40.0, p.z), 1)
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else Vector3.INF


func _audit(name: String, foot: Vector3, top: Vector3, width: float, own: Array) -> void:
	var dir := (top - foot) * Vector3(1, 0, 1)
	var run := dir.length()
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	# the landing: straight on past the top, or (stairs that arrive beside a walkway: Ashfall's wall walk) to one side
	var landings: Array[Vector3] = [top + dir * LANDING, top - dir * 0.3 + side * (width / 2.0 + 0.7), top - dir * 0.3 - side * (width / 2.0 + 0.7)]
	var land := Vector3.INF
	for c in landings:
		var f := _floor_at(c, top.y + 0.6)
		if f != Vector3.INF and absf(f.y - top.y) < 0.3:
			land = f
			break
	_check(land != Vector3.INF, "%s: its top opens onto a floor at its own height (straight on or beside it)" % name)
	if land == Vector3.INF:
		land = top + dir * LANDING
	# the foot: from straight in front, or (a flight starting beside a wall) from the open side
	var approaches: Array[Vector3] = [foot - dir * 1.0, foot - dir * 0.2 + side * (width / 2.0 + 0.9), foot - dir * 0.2 - side * (width / 2.0 + 0.9)]
	var up := {}
	var down := {}
	var tried: Array[String] = []
	for ai in approaches.size():
		var f := _floor_at(approaches[ai], foot.y + 0.6)
		if f == Vector3.INF or absf(f.y - foot.y) > 0.3:
			tried.append("%s: no floor" % ["front", "left", "right"][ai])
			continue
		up = await _walk_path([f, foot + dir * 0.4, top - dir * 0.3, land], top.y)
		if not up.ok:
			tried.append("%s up: %s" % [["front", "left", "right"][ai], up.why])
			continue
		down = await _walk_path([land, top - dir * 0.3, foot + dir * 0.4, f], foot.y)
		if down.ok:
			break
		tried.append("%s down: %s" % [["front", "left", "right"][ai], down.why])
	var walked := not up.is_empty() and bool(up.ok) and bool(down.get("ok", false))
	_check(walked, "%s: walked up and down, %.1f m rise over %.1f m%s" % [name, top.y - foot.y, run, "" if walked else " -- " + "; ".join(tried)])
	# headroom over the flight and its top landing
	var space := _scene.get_world_3d().direct_space_state
	var low := INF
	var what := ""
	var steps := int(ceil((run + LANDING) / 0.5))
	for i in steps + 1:
		var t := float(i) * 0.5
		var y := foot.y + (top.y - foot.y) * clampf(t / maxf(run, 0.01), 0.0, 1.0)
		for k in [-0.45, -0.2, 0.0, 0.2, 0.45]:
			var p: Vector3 = (foot + dir * t if t <= run else top + (land - top).normalized() * (t - run)) + side * (width * float(k))
			p.y = y
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.UP * HEADROOM, 1, [_walker.get_rid()])
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and String(_name_of(hit.collider)).contains("Rail") and String(_name_of(hit.collider)).contains(name.trim_prefix("O42 ")):
				hit = {}                                       # (its own handrail, along its edge)
			if not hit.is_empty():
				var h := (hit.position as Vector3).y - y
				if h < low:
					low = h
					what = _name_of(hit.collider) + _shape_of(hit)
	_check(low == INF, "%s: %.1f m headroom all the way up and onto the landing%s" % [name, HEADROOM if low == INF else low, "" if low == INF else " -- hits " + what])
	# props in the way (visual: signs, clutter, the pack's props -- with or without collision)
	var segs: Array = []
	for i in steps + 1:
		var t := float(i) * 0.5
		var y := foot.y + (top.y - foot.y) * clampf(t / maxf(run, 0.01), 0.0, 1.0)
		for k in [-0.3, 0.0, 0.3]:
			var p: Vector3 = foot + dir * t + side * ((width - 0.6) * float(k))
			p.y = y
			segs.append([p + Vector3.UP * 0.3, p + Vector3.UP * 2.2])
	var blockers := _props_in(segs, own)
	_check(blockers.is_empty(), "%s: nothing standing on it or hanging over it%s" % [name, "" if blockers.is_empty() else " -- " + ", ".join(blockers.slice(0, 4))])


## Which of a body's shapes a ray hit (the MultiMesh placements' shared InstanceCollision body: which prop).
func _shape_of(hit: Dictionary) -> String:
	var body := hit.collider as CollisionObject3D
	if body == null:
		return ""
	var owner_id := body.shape_find_owner(int(hit.shape))
	var o := body.shape_owner_get_owner(owner_id) as Node
	return " (%s at %s)" % [o.get_meta(&"lib", o.name), (o as Node3D).global_position.snapped(Vector3.ONE * 0.1)] if o is Node3D else ""


func _name_of(o: Object) -> String:
	if o is Node:
		var n := o as Node
		var p := n.get_parent()
		return "%s/%s" % [p.name if p else "", n.name]
	return str(o)


## Small meshes and MultiMesh placements whose bounds cut a walking column (segment list), by name.
func _props_in(segs: Array, own: Array) -> Array:
	var out: Array = []
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for s: Array in segs:
		lo = lo.min(s[0]).min(s[1])
		hi = hi.max(s[0]).max(s[1])
	var area := AABB(lo, hi - lo).grow(0.5)
	for g in _scene.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree() or own.any(func(o: Node) -> bool: return o == gi or o.is_ancestor_of(gi)):
			continue
		var nm := String(gi.name)
		if OWN.any(func(k: String) -> bool: return nm.contains(k)):
			continue
		if _is_actor(gi):
			continue
		if gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null or not (gi.global_transform * mm.get_aabb()).intersects(area):
				continue
			var mab := mm.mesh.get_aabb()
			for i in mm.instance_count:
				var b := (gi.global_transform * mm.get_instance_transform(i)) * mab
				if b.intersects(area) and _cuts(_shrunk(b), segs):
					out.append("%s #%d" % [nm, i])
		elif gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
			var b := gi.global_transform * (gi as MeshInstance3D).get_aabb()
			if maxf(b.size.x, maxf(b.size.y, b.size.z)) > 6.0 or not b.intersects(area):
				continue
			if _cuts(_shrunk(b), segs):
				out.append(nm)
	return out


## `b` 5 cm smaller all round, but never below zero on an axis (a thin sign or panel stays a flat box, still checked).
func _shrunk(b: AABB) -> AABB:
	var by := Vector3(minf(0.05, b.size.x * 0.5), minf(0.05, b.size.y * 0.5), minf(0.05, b.size.z * 0.5))
	return AABB(b.position + by, b.size - by * 2.0)


func _cuts(b: AABB, segs: Array) -> bool:
	for s: Array in segs:
		if b.intersects_segment(s[0], s[1]):
			return true
	return false


func _is_actor(n: Node) -> bool:
	var p := n
	while p:
		if p is CharacterBody3D or p.is_in_group(&"o42_crowd") or p.is_in_group(&"npc") or p.is_in_group(&"guards") \
				or p.is_in_group(&"allies") or p.is_in_group(&"interactable"):
			return true
		p = p.get_parent()
	return false


## The walker along `pts` (the first its start; each next one reached within 0.45 m horizontally), gravity on; ok if
## it reaches the last one at height `y` (+- 0.6).
func _walk_path(pts: Array, y: float, flight_leg := 2) -> Dictionary:
	_walker.global_position = (pts[0] as Vector3) + Vector3.UP * 0.05
	_walker.velocity = Vector3.ZERO
	var leg := 1
	var length := 0.0
	for i in range(1, pts.size()):
		length += ((pts[i] - pts[i - 1]) as Vector3).length()
	var limit := int((length / SPEED + 4.0) * 60.0)
	var steps_on_flight := 0
	var best := INF
	var b: Vector3 = pts[1]
	for i in limit:
		await physics_frame
		var to := (b - _walker.global_position) * Vector3(1, 0, 1)
		var d := to.length()
		best = minf(best, d)
		if d < (0.6 if leg == pts.size() - 1 else 0.45):
			if leg < pts.size() - 1:
				leg += 1
				b = pts[leg]
				best = INF
				continue
			var dy := absf(_walker.global_position.y - y)
			if dy >= 0.6:
				return {"ok": false, "why": "arrived %.1f m off the landing" % dy}
			if steps_on_flight > 0:
				return {"ok": false, "why": "had to step up %d time(s) on the flight (a lip in its ramp)" % steps_on_flight}
			return {"ok": true, "why": "arrived"}
		var v := to.normalized() * SPEED
		_walker.velocity = Vector3(v.x, _walker.velocity.y - 9.8 / 60.0, v.z)
		_walker.move_and_slide()
		if _walker.is_on_wall():
			# the player's step-up (TestPlayer3D.step_height): onto a kerb or a deck's lip -- counted: none allowed
			# on the flight itself (that's the choppy climb the ramps are there to end)
			var fwd := Vector3(v.x, 0.0, v.z).normalized() * 0.3
			var lift := Vector3.UP * STEP_UP
			if not _walker.test_move(_walker.global_transform, lift) and not _walker.test_move(_walker.global_transform.translated(lift), fwd):
				if _trace:
					var cl := _walker.get_last_slide_collision()
					print("[trace] STEP at %s leg %d against %s n%s at %s" % [_walker.global_position.snapped(Vector3.ONE * 0.01), leg, _name_of(cl.get_collider()) if cl else "?", cl.get_normal().snapped(Vector3.ONE * 0.01) if cl else Vector3.ZERO, cl.get_position().snapped(Vector3.ONE * 0.01) if cl else Vector3.ZERO])
				var before := _walker.global_position
				_walker.global_position += lift + fwd
				_walker.apply_floor_snap()
				if leg == flight_leg:
					# (mid-flight only: its first and last 0.8 m meet the floors -- a kerb there is a step)
					var a0: Vector3 = pts[flight_leg - 1]
					var a1: Vector3 = pts[flight_leg]
					var seg := (a1 - a0) * Vector3(1, 0, 1)
					var t := ((before - a0) * Vector3(1, 0, 1)).dot(seg.normalized())
					if _trace:
						print("[trace] step t %.2f of %.2f (a0 %s)" % [t, seg.length(), a0.snapped(Vector3.ONE * 0.01)])
					if t > 0.4 and t < seg.length() - 0.5:
						steps_on_flight += 1
		if _trace and i % 20 == 0:
			var cs: Array[String] = []
			for ci in _walker.get_slide_collision_count():
				var sc := _walker.get_slide_collision(ci)
				cs.append("%s n%s at %s" % [_name_of(sc.get_collider()), sc.get_normal().snapped(Vector3.ONE * 0.01), sc.get_position().snapped(Vector3.ONE * 0.01)])
			print("[trace] %d leg %d pos %s vel %s floor %s wall %s %s" % [i, leg, _walker.global_position.snapped(Vector3.ONE * 0.01), _walker.velocity.snapped(Vector3.ONE * 0.01), _walker.is_on_floor(), _walker.is_on_wall(), cs])
		if _walker.is_on_floor():
			_walker.velocity.y = 0.0
	var col := _walker.get_last_slide_collision()
	var against := ""
	if col:
		against = " against %s (normal %s)" % [_name_of(col.get_collider()), col.get_normal().snapped(Vector3.ONE * 0.01)]
	return {"ok": false, "why": "stuck %.1f m short at %s%s" % [best, _walker.global_position.snapped(Vector3.ONE * 0.1), against]}
