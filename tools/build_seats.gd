extends SceneTree
## Finds every seat in the outpost and the Ashen Reaches models and writes data/seats.json, which
## tools/build_outpost_test.gd turns into Sittable markers (scripts/world/sittable.gd). Seats come from the furniture
## meshes themselves, exactly as the game has them (merged meshes -- the bar's six stools in one -- split into their
## islands):
##   stool   round stool / chair seats (no back): the island's top centre, facing the nearest counter / table / console
##   booth   the cantina booths' curved benches: three places round each table (the back and 55 degrees either side),
##           facing the table
##   bench   benches, couches, chairs and the market's old ship seats with a back: the seat top, facing away from the
##           back; a long bench gets a place every ~0.65 m
##   ledge   seats without a back (the pool bench): facing the nearest focus (water, fire, table)
##   crate   low crates (top 0.35..0.7 m) near a focus -- the campfire's crate seats, the pool's crates, the market's
##           crates, cut-down drums and cable spools round its tables -- facing it
## Each seat: {id, kind, pos (the seat surface, Godot), yaw (the way a sitter faces: a node's -Z), stand (the floor spot
## a sitter walks up to and gets up onto: in front of the seat; a booth's is on its open side, clear of the table),
## source mesh}.
## Run: godot --headless --path . -s res://tools/build_seats.gd

const OUT := "res://data/seats.json"
const MODELS := ["res://assets/models/hollowfront_outpost.glb", "res://assets/models/ashen_reaches_terrain.glb",
	"res://assets/models/zones/ashen_reaches.glb"]
const STOOLS := ["Galley_Stool_*_Seat", "LastLight_Bar_StoolSeats", "CommandPost_CommsChair_Seat", "LastLight_Stool_*_Seat",
	"Concourse_Stool_*_Seat"]
const BOOTH_BENCH := "LastLight_Booth_*_Bench"
const BENCHES := ["Concourse_Bench_??", "Plaza_Bench_??", "WorkersBlock_CommonRoom_Couch", "RelayStation_Chair", "Market_ShipSeat_??"]
const LEDGES := ["Pool_Bench_Seat"]
const CRATES := ["Wastes_Campfire_CrateSeat_*", "Pool_Crate_*", "WorkerCamp_Crates", "Market_Seat_*"]
## what a seat without a back turns towards (mesh name patterns; the nearest centre within FOCUS_RANGE)
const FOCUS := ["LastLight_Bar_CoreUnit", "*Counter*", "*Bar_Top*", "*BarTop*", "*Table*", "*Console*", "*Desk*", "*Terminal*", "Pool_Water*", "Wastes_Campfire_Stones"]
const FOCUS_RANGE := 3.0
const CRATE_FOCUS_RANGE := 4.5
const PLACE_SPACING := 0.65
## the booth benches' cushions (no collision) sit this far over the bench top
const BOOTH_CUSHION := 0.08
## a seat's stand point: this far in front of it (a seat with a back: its seat point sits back towards the backrest)
const STAND_OFF := 0.55
const BENCH_STAND_OFF := 0.8

var _meshes: Array = []          # [name, MeshInstance3D, world Transform3D]
var _seats: Array = []


func _initialize() -> void:
	for path in MODELS:
		var scene := (load(path) as PackedScene).instantiate()
		_collect(scene, Transform3D.IDENTITY)
	var focus := _focus_points()
	for m: Array in _meshes:
		var nm := String(m[0])
		if _matches(nm, STOOLS):
			for isl in _islands(m[1], m[2]):
				var top := _top_centre(isl)
				var dir := _face_to(top, focus, FOCUS_RANGE, nm)
				_add("stool", top, dir, nm, top - dir * STAND_OFF)        # (a stool is got onto from behind: the counter is in front)
		elif nm.match(BOOTH_BENCH):
			_booth(m, nm)
		elif _matches(nm, BENCHES):
			_bench(_verts(m[1], m[2]), nm)          # (the whole piece: a bench's seat and back can be separate boxes)
		elif _matches(nm, LEDGES):
			for isl in _islands(m[1], m[2]):
				var top := _top_centre(isl)
				_add_row("ledge", isl, top, _face_to(top, focus, 8.0, nm), nm)
		elif _matches(nm, CRATES):
			for isl in _islands(m[1], m[2]):
				var top := _top_centre(isl)
				var h := top.y - _min_y(isl)
				var dir := _face_to(top, focus, CRATE_FOCUS_RANGE, nm)
				if h >= 0.35 and h <= 0.7 and dir != Vector3.ZERO:
					_add("crate", top, dir, nm)
	var counts := {}
	for s: Dictionary in _seats:
		counts[s.kind] = int(counts.get(s.kind, 0)) + 1
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify({"_about": "Seats (tools/build_seats.gd from the furniture meshes; scripts/world/sittable.gd): kind, pos = the seat surface (Godot), yaw = the way a sitter faces (a node's -Z), source mesh.",
		"seats": _seats}, "\t") + "\n")
	print("[seats] %d seats %s -> %s" % [_seats.size(), counts, OUT])
	quit()


func _collect(n: Node, parent: Transform3D) -> void:
	var xf := parent
	if n is Node3D:
		xf = parent * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		_meshes.append([String(n.name), n, xf])
	for c in n.get_children():
		_collect(c, xf)


func _matches(nm: String, patterns: Array) -> bool:
	for p: String in patterns:
		if nm.match(p):
			return true
	return false


## Centres of everything a seat may face.
func _focus_points() -> Array:
	var out := []
	for m: Array in _meshes:
		if _matches(String(m[0]), FOCUS):
			for isl in _islands(m[1], m[2]):
				var lo := Vector3.INF
				var hi := -Vector3.INF
				for v: Vector3 in isl:
					lo = lo.min(v)
					hi = hi.max(v)
				out.append((lo + hi) * 0.5)
	return out


## The horizontal direction from `p` to the nearest focus within `reach` (ZERO if none).
func _face_to(p: Vector3, focus: Array, reach: float, _source: String) -> Vector3:
	var best := Vector3.ZERO
	var best_d := reach
	for c: Vector3 in focus:
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < best_d and d > 0.15:
			best_d = d
			best = Vector3(c.x - p.x, 0, c.z - p.z).normalized()
	return best


## The cantina booths: the bench wraps the back of its table.
func _booth(m: Array, nm: String) -> void:
	var table_name := nm.trim_suffix("_Bench") + "_Table"
	var table: Array = []
	for t: Array in _meshes:
		if t[0] == table_name:
			table = t
	if table.is_empty():
		return
	var tc := Vector3.ZERO
	var tv := _verts(table[1], table[2])
	for v: Vector3 in tv:
		tc += v
	tc /= maxf(tv.size(), 1)
	var bv := _verts(m[1], m[2])
	var floor_y := _min_y(bv)
	var seat_y := -INF
	var back := Vector3.ZERO
	for v: Vector3 in bv:
		if v.y < floor_y + 0.6:
			seat_y = maxf(seat_y, v.y)
		back += Vector3(v.x - tc.x, 0, v.z - tc.z)
	var n := back.normalized()
	for ang in [0.0, 55.0, -55.0]:
		var d := n.rotated(Vector3.UP, deg_to_rad(ang))
		var p := Vector3(tc.x, seat_y + BOOTH_CUSHION, tc.z) + d * 0.78
		_add("booth", p, -d, nm, Vector3(tc.x, floor_y, tc.z) - n * 0.95)


## A seat with a back: the back is the part above 75% of the height, the seat top the highest point below it.
func _bench(isl: Array, nm: String) -> void:
	var lo := _min_y(isl)
	var hi := -INF
	for v: Vector3 in isl:
		hi = maxf(hi, v.y)
	var cut := lo + (hi - lo) * 0.75
	var seat_y := -INF
	for v: Vector3 in isl:
		if v.y < cut - 0.05:
			seat_y = maxf(seat_y, v.y)
	var seat := Vector3.ZERO
	var ns := 0
	var back := Vector3.ZERO
	var nb := 0
	for v: Vector3 in isl:
		if absf(v.y - seat_y) < 0.03:
			seat += v
			ns += 1
		elif v.y > cut:
			back += v
			nb += 1
	if ns == 0 or nb == 0:
		return
	seat /= ns
	back /= nb
	var facing := Vector3(seat.x - back.x, 0, seat.z - back.z).normalized()
	_add_row("bench", isl, Vector3(seat.x, seat_y, seat.z) + facing * 0.04, facing, nm, BENCH_STAND_OFF)


## One or more places along a seat's long side (across `facing`), every PLACE_SPACING.
func _add_row(kind: String, isl: Array, centre: Vector3, facing: Vector3, nm: String, stand_off := STAND_OFF) -> void:
	if facing == Vector3.ZERO:
		return
	var along := Vector3.UP.cross(facing).normalized()
	var lo := INF
	var hi := -INF
	for v: Vector3 in isl:
		var t := (v - centre).dot(along)
		lo = minf(lo, t)
		hi = maxf(hi, t)
	var n := maxi(1, int((hi - lo) / PLACE_SPACING))
	for i in n:
		var t := lo + (hi - lo) * (i + 0.5) / n
		_add(kind, centre + along * t, facing, nm, centre + along * t + facing * stand_off)


func _add(kind: String, pos: Vector3, facing: Vector3, source: String, stand := Vector3.INF) -> void:
	if facing == Vector3.ZERO:
		return
	if stand == Vector3.INF:
		stand = pos + facing * STAND_OFF
	_seats.append({"id": "Seat_%03d" % (_seats.size() + 1), "kind": kind, "source": source,
		"pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)],
		"yaw": snappedf(atan2(-facing.x, -facing.z), 0.0001),
		"stand": [snappedf(stand.x, 0.001), snappedf(stand.y, 0.001), snappedf(stand.z, 0.001)]})


func _verts(mi: MeshInstance3D, xf: Transform3D) -> Array:
	var out := []
	for s in mi.mesh.get_surface_count():
		for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			out.append(xf * v)
	return out


## A mesh's connected pieces (vertices welded at 1 mm, joined by triangles), each a list of world points.
func _islands(mi: MeshInstance3D, xf: Transform3D) -> Array:
	var pts: Array[Vector3] = []
	var key_of := {}
	var parent: Array[int] = []
	var tris: Array = []
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
		var local := []
		for v in vs:
			var w := xf * v
			var k := Vector3i(roundi(w.x * 1000), roundi(w.y * 1000), roundi(w.z * 1000))
			if not key_of.has(k):
				key_of[k] = pts.size()
				pts.append(w)
				parent.append(pts.size() - 1)
			local.append(key_of[k])
		for i in range(0, idx.size(), 3):
			tris.append([local[idx[i]], local[idx[i + 1]], local[idx[i + 2]]])
	var find := func(a: int) -> int:
		while parent[a] != a:
			parent[a] = parent[parent[a]]
			a = parent[a]
		return a
	for t: Array in tris:
		var r0: int = find.call(t[0])
		for j in [1, 2]:
			var r: int = find.call(t[j])
			if r != r0:
				parent[r] = r0
	var groups := {}
	for i in pts.size():
		var r: int = find.call(i)
		if not groups.has(r):
			groups[r] = []
		groups[r].append(pts[i])
	return groups.values()


func _top_centre(isl: Array) -> Vector3:
	var top := -INF
	for v: Vector3 in isl:
		top = maxf(top, v.y)
	var c := Vector3.ZERO
	var n := 0
	for v: Vector3 in isl:
		if v.y > top - 0.02:
			c += v
			n += 1
	return c / maxf(n, 1)


func _min_y(isl: Array) -> float:
	var lo := INF
	for v: Vector3 in isl:
		lo = minf(lo, v.y)
	return lo
