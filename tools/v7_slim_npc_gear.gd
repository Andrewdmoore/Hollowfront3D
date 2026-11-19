extends SceneTree
## v7 slim NPC gear: the named NPCs' own garments (class "npc_gear": Kael's coat, Hollis's vest, Mira's jacket, Iri's
## and Sol's coats, Tamsin's blouse, Pip's coveralls, Cyrus's shirt, Kassius's coat, the Ashfall Security uniform, and
## each one's trousers) made region pieces the slim way, like the gear families (docs/V7_SLIM_GEAR.md):
##  - no undersuit inside: the refit kept a whole copy of the frame's undersuit under every garment (591-918 triangles);
##    the faces the garment covers are dropped, the ones it leaves bare (a vest's arms, the neck) stay -- the piece
##    replaces that region of the body;
##  - minimal offset: the refit lifted the cloth clear of that undersuit by v4's own standoff (a median 28-37 mm, up to
##    65 mm). That lift goes: the garment's own base layer (its lowest cloth nearby) comes down to SLIM_MIN + SLIM_KEEP
##    x its old height off the body's surface (along the way from its nearest point on it), and what stands above that
##    layer -- a band over the coat, a scarf, the shell over its lining, pockets, plates -- keeps RELIEF of its height,
##    so the layers keep their order and don't close up and fight;
##  - the NPC's accessories that sit on a garment (aprons, coat tails, harnesses, belts, pouches, a slung rifle) move in
##    with it: each piece touching a garment takes the garment's displacement there (small solids as one, by the mean),
##    pieces nowhere near one (helmets, goggles, a ladle in the hand) stay as they are.
## Colours, cut, materials and weights stay each NPC's own, so they are still recognisably themselves.
##   godot --headless --path . -s res://tools/v7_slim_npc_gear.gd     (after tools/v7_refit_gear.gd and
##                                                                      tools/v7_slim_gear.gd; runs once per refit:
##                                                                      the parts it slims are flagged "slim")

const V7_JSON := "res://data/character_parts_v7.json"
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
const REGIONS := ["torso", "legs", "feet"]
const SLIM_MIN := 0.004
const SLIM_KEEP := 0.2
## A detail's height over the garment's own base layer (the lowest cloth within BASE_REACH, smoothed): up to
## RELIEF_FREE it stays, of the rest RELIEF stays.
const RELIEF_FREE := 0.008
const RELIEF := 0.75
const BASE_REACH := 0.05
## Each vertex's move is the mean of the moves within this (garments and the accessories on them).
const SMOOTH := 0.03
## A body face the garment covers: cloth within this far outside each of its sample points (as tools/v7_refit_gear.gd).
const COVER_REACH := 0.08
## An accessory vertex within this of a garment vertex sits on the garment and moves with it.
const CONTACT := 0.06
## Accessory pieces smaller than this (bounding-box diagonal) move as one.
const RIGID_SIZE := 0.25
## A big accessory piece follows the garment fully within 2 cm of it, not at all this much further out.
const FALLOFF := 0.10
## Accessory pieces riding these bones are held or worn on the head, not on a garment: they stay.
var HELD := RegEx.create_from_string("Head|Neck|Jaw|Eye|Hand|Thumb|Index|Middle|Ring|Little")
const CELL := 0.03

var _rest_to_mesh := MESH_TO_REST.affine_inverse()
var _sk: Skeleton3D


func _initialize() -> void:
	var v7: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(V7_JSON))
	_sk = (load(String(v7.body_types.masculine.scene)) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	var groups := {}                                   # "<p>_npc_<who>" -> {garments: [ids], accessories: [ids]}
	for id: String in v7.parts:
		var p: Dictionary = v7.parts[id]
		if String(p.get("class", "")) != "npc_gear":
			continue
		var g := "_".join(id.split("_").slice(0, 3))
		if not groups.has(g):
			groups[g] = {"garments": [], "accessories": []}
		groups[g]["garments" if String(p.slot) in REGIONS else "accessories"].append(id)
	var bodies := {}
	var failed := 0
	var slimmed := 0
	var keys := groups.keys()
	keys.sort()
	for g: String in keys:
		var garments: Array = groups[g].garments
		if garments.is_empty():
			continue
		if garments.any(func(id: String) -> bool: return v7.parts[id].get("slim", false)):
			print("[slim_npc] %s: already slim (re-run tools/v7_refit_gear.gd first to rebuild it)" % g)
			continue
		var body := String(v7.parts[garments[0]].body)
		if not bodies.has(body):
			bodies[body] = _body_ref(v7, body)
		var ref: Dictionary = bodies[body]
		var disp := {}                                 # old garment vertex (rest, key) -> [old position, displacement]
		for id: String in garments:
			var path := String(v7.parts[id].scene)
			var part := _read(path)
			var r := _slim_garment(part, ref, disp)
			if not _write(part, path):
				failed += 1
				continue
			v7.parts[id]["slim"] = true
			slimmed += 1
			print("[slim_npc] %-26s cloth moved in: median %4.1f -> %4.1f mm (max %4.1f -> %4.1f); undersuit %d of %d faces dropped" % [
				id, r.old_med * 1000.0, r.new_med * 1000.0, r.old_max * 1000.0, r.new_max * 1000.0, r.dropped, r.base])
		var dgrid := {}
		for k: Vector3i in disp:
			var c := _cell(disp[k][0])
			if not dgrid.has(c):
				dgrid[c] = []
			dgrid[c].append(disp[k])
		for id: String in groups[g].accessories:
			var path := String(v7.parts[id].scene)
			var part := _read(path)
			var moved := _move_accessory(part, dgrid)
			if moved == 0:
				print("[slim_npc] %-26s not on a garment: unchanged" % id)
				continue
			if not _write(part, path):
				failed += 1
				continue
			v7.parts[id]["slim"] = true
			print("[slim_npc] %-26s %d vertices moved in with the garment" % [id, moved])
	var f := FileAccess.open(V7_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(v7, "\t"))
	f.close()
	print("[slim_npc] %d NPC garments slimmed, %d failed" % [slimmed, failed])
	quit(1 if failed > 0 else 0)


## The frame's body surface (its base torso / legs / feet: undersuit, boots, skin) at rest: triangles + a vertex grid.
func _body_ref(v7: Dictionary, body: String) -> Dictionary:
	var tris := PackedVector3Array()
	for slot: String in REGIONS:
		var part := _read(String(v7.parts["%s_base_%s" % [body.left(1), slot]].scene))
		for s: Dictionary in part.surfaces:
			for v: Vector3 in s.verts:
				tris.append(MESH_TO_REST * v)
	var vgrid := {}                                    # cell -> [[position, [triangle indices]]]
	var at := {}                                       # vertex key -> entry
	for t in tris.size() / 3:
		for k in 3:
			var p: Vector3 = tris[t * 3 + k]
			var key := _key(p)
			if not at.has(key):
				at[key] = [p, []]                       # (an Array: a packed one would be appended to as a copy)
				var c := _cell(p)
				if not vgrid.has(c):
					vgrid[c] = []
				vgrid[c].append(at[key])
			(at[key][1] as Array).append(t)
	return {"tris": tris, "grid": vgrid}


## The nearest point of the body to `p` (rest space): [point, face normal] or [] when none within ~10 cm.
func _nearest(ref: Dictionary, p: Vector3) -> Array:
	var c := _cell(p)
	var near := []                                     # the closest few body vertices
	for r in [1, 2, 3]:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for z in range(-r, r + 1):
					if maxi(absi(x), maxi(absi(y), absi(z))) != r and r > 1:
						continue
					for e: Array in ref.grid.get(c + Vector3i(x, y, z), []):
						near.append(e)
		if near.size() >= 3:
			break
	if near.is_empty():
		return []
	near.sort_custom(func(a: Array, b: Array) -> bool: return p.distance_squared_to(a[0]) < p.distance_squared_to(b[0]))
	var tris: PackedVector3Array = ref.tris
	var best := INF
	var out := []
	var seen := {}
	for e: Array in near.slice(0, 6):
		for t: int in e[1]:
			if seen.has(t):
				continue
			seen[t] = true
			var a := tris[t * 3]
			var b := tris[t * 3 + 1]
			var cc := tris[t * 3 + 2]
			var q := _closest_on_tri(p, a, b, cc)
			var d := p.distance_squared_to(q)
			if d < best:
				best = d
				out = [q, (cc - a).cross(b - a).normalized()]
	return out


## Pulls the garment's cloth in to the body and drops the undersuit faces it covers. Records each old cloth vertex's
## displacement in `disp`.
func _slim_garment(part: Dictionary, ref: Dictionary, disp: Dictionary) -> Dictionary:
	# each cloth vertex: its nearest body point and height over it
	var at := {}                                       # key -> [old position, body point, direction, height]
	var grid := {}
	for s: Dictionary in part.surfaces:
		if _is_body(s.name):
			continue
		for v: Vector3 in s.verts:
			var p: Vector3 = MESH_TO_REST * v
			var key := _key(p)
			if at.has(key):
				continue
			var hit := _nearest(ref, p)
			if hit.is_empty():
				at[key] = [p, null, Vector3.ZERO, 0.0]
				continue
			var q: Vector3 = hit[0]
			var d := p.distance_to(q)
			var dir: Vector3 = (p - q) / d if d > 1e-5 else hit[1]
			if (p - q).dot(hit[1]) < 0.0:
				dir = hit[1]                           # (under the body's surface: out to the minimum along its normal)
				d = 0.0
			at[key] = [p, q, dir, d]
			var c := _cell(p)
			if not grid.has(c):
				grid[c] = []
			grid[c].append(at[key])
	# the garment's own base layer there: the lowest cloth within BASE_REACH. That lift (v4's standoff over the
	# undersuit) is what goes; what stands above it -- a band over the coat, the scarf, the shell over its lining, a
	# pocket -- keeps RELIEF of its height, or the layers close up and fight.
	var near := {}
	for key: Vector3i in at:
		var e: Array = at[key]
		if e[1] != null:
			near[key] = _around(grid, e[0])
			var lo := float(e[3])
			for o: Array in near[key]:
				lo = minf(lo, float(o[3]))
			e.append(lo)
	# (then smoothed, so the layers stacked at one spot -- a band on the coat -- all shift the same and keep their gap)
	for key: Vector3i in near:
		var sum := 0.0
		for o: Array in near[key]:
			sum += float(o[4])
		at[key].append(sum / maxf(float((near[key] as Array).size()), 1.0))
	var moved := {}                                    # key -> new rest position
	var olds := []
	var news := []
	for key: Vector3i in at:
		var e: Array = at[key]
		var p: Vector3 = e[0]
		if e[1] == null:
			continue
		var base: float = e[5]
		var rel := float(e[3]) - base
		# (small heights over the base layer -- a shell's lining, a band, a seam -- stay as they are; taller relief
		# -- collars, plates, pockets -- keeps RELIEF of what's over RELIEF_FREE)
		if rel > RELIEF_FREE:
			rel = RELIEF_FREE + RELIEF * (rel - RELIEF_FREE)
		var h := maxf(SLIM_MIN + SLIM_KEEP * base + rel, 0.002)
		var np: Vector3 = (e[1] as Vector3) + (e[2] as Vector3) * h
		e.append(np - p)                               # [6]: the move, before smoothing
	# the moves smoothed over SMOOTH: neighbouring layers whose nearest body points differ (a crease, the waist) move
	# together instead of crossing
	for key: Vector3i in at:
		var e: Array = at[key]
		var p: Vector3 = e[0]
		if e[1] == null:
			moved[key] = p
			disp[key] = [p, Vector3.ZERO]
			continue
		var sum := Vector3.ZERO
		var n := 0
		for o: Array in near[key]:
			if p.distance_to(o[0]) < SMOOTH:
				sum += o[6] as Vector3
				n += 1
		var d: Vector3 = sum / float(n) if n > 0 else e[6]
		var np: Vector3 = p + d
		olds.append(float(e[3]))
		news.append((np - (e[1] as Vector3)).length())
		moved[key] = np
		disp[key] = [p, d]
	for s: Dictionary in part.surfaces:
		if _is_body(s.name):
			continue
		for i in s.verts.size():
			s.verts[i] = _rest_to_mesh * (moved[_key(MESH_TO_REST * (s.verts[i] as Vector3))] as Vector3)
	# the body faces the cloth now covers: dropped (the cloth replaces them)
	var cloth := PackedVector3Array()
	for s: Dictionary in part.surfaces:
		if not _is_body(s.name):
			for v: Vector3 in s.verts:
				cloth.append(MESH_TO_REST * v)
	var cover := TriangleMesh.new()
	cover.create_from_faces(cloth)
	var base := 0
	var dropped := 0
	for s: Dictionary in part.surfaces:
		if not _is_body(s.name):
			continue
		var keep := PackedInt32Array()
		for t in s.verts.size() / 3:
			base += 1
			var a: Vector3 = MESH_TO_REST * (s.verts[t * 3] as Vector3)
			var b: Vector3 = MESH_TO_REST * (s.verts[t * 3 + 1] as Vector3)
			var c: Vector3 = MESH_TO_REST * (s.verts[t * 3 + 2] as Vector3)
			var n := (c - a).cross(b - a).normalized()
			var mid := (a + b + c) / 3.0
			var covered := true
			for q: Vector3 in [mid, a.lerp(mid, 0.25), b.lerp(mid, 0.25), c.lerp(mid, 0.25)]:
				if cover.intersect_segment(q - n * 0.004, q + n * COVER_REACH).is_empty():
					covered = false
					break
			if covered:
				dropped += 1
			else:
				keep.append(t)
		_keep_tris(s, keep)
	part.surfaces = part.surfaces.filter(func(s: Dictionary) -> bool: return s.verts.size() >= 3)
	olds.sort()
	news.sort()
	return {"old_med": olds[olds.size() / 2] if olds.size() > 0 else 0.0, "new_med": news[news.size() / 2] if news.size() > 0 else 0.0,
		"old_max": olds.back() if olds.size() > 0 else 0.0, "new_max": news.back() if news.size() > 0 else 0.0, "base": base, "dropped": dropped}


## An accessory moved in with the garments under it. Returns how many vertices moved.
func _move_accessory(part: Dictionary, dgrid: Dictionary) -> int:
	# connected pieces (by shared positions)
	var key_of := {}
	var pos := []
	var vw := []                                       # per vertex: {bone name: weight}
	var parent := PackedInt32Array()
	for s: Dictionary in part.surfaces:
		var per: int = s.per
		for t in s.verts.size() / 3:
			var ids := []
			for k in 3:
				var p: Vector3 = MESH_TO_REST * (s.verts[t * 3 + k] as Vector3)
				var key := _key(p)
				if not key_of.has(key):
					key_of[key] = parent.size()
					parent.append(parent.size())
					pos.append(p)
					var w := {}
					var i: int = t * 3 + k
					for j in per:
						var wt: float = s.weights[i * per + j]
						if wt > 0.0005:
							var nm: String = part.binds[s.bones[i * per + j]]
							w[nm] = float(w.get(nm, 0.0)) + wt
					vw.append(w)
				ids.append(int(key_of[key]))
			for k in [1, 2]:
				var a := _find(parent, ids[0])
				var b := _find(parent, ids[k])
				if a != b:
					parent[a] = b
	# each vertex: the displacement of the nearest garment vertex and how close it is
	var own := []
	var near_d := PackedFloat32Array()
	for i in pos.size():
		var p: Vector3 = pos[i]
		var best := INF
		var bd := Vector3.ZERO
		var sum := Vector3.ZERO
		var n := 0
		var c := _cell(p)
		for x in range(-2, 3):
			for y in range(-2, 3):
				for z in range(-2, 3):
					for e: Array in dgrid.get(c + Vector3i(x, y, z), []):
						var d := p.distance_to(e[0])
						if d < best:
							best = d
							bd = e[1]
						if d < SMOOTH:
							sum += e[1] as Vector3
							n += 1
		# (the garment's moves round it, averaged as the garment's own were: one nearest vertex's move put the coat
		# tails' top through Sol's waist band)
		own.append(sum / float(n) if n > 0 else bd)
		near_d.append(best)
	var islands := {}                                  # root -> {lo, hi, sum, n, bones: {bone: weight}}
	for i in pos.size():
		var r := _find(parent, i)
		if not islands.has(r):
			islands[r] = {"lo": pos[i], "hi": pos[i], "sum": Vector3.ZERO, "n": 0, "bones": {}}
		var isl: Dictionary = islands[r]
		isl.lo = (isl.lo as Vector3).min(pos[i])
		isl.hi = (isl.hi as Vector3).max(pos[i])
		for b: String in vw[i]:
			isl.bones[b] = float(isl.bones.get(b, 0.0)) + float(vw[i][b])
		if near_d[i] <= CONTACT:
			isl.sum += own[i] as Vector3
			isl.n += 1
	for r: int in islands:
		var isl: Dictionary = islands[r]
		var top := ""
		for b: String in isl.bones:
			if top == "" or isl.bones[b] > isl.bones[top]:
				top = b
		# (what rides the head or a hand -- a helmet over the collar, a ladle held by the hip -- is not on the garment)
		if HELD.search(top) != null:
			isl.n = 0
	var new_pos := {}
	var count := 0
	for i in pos.size():
		var isl: Dictionary = islands[_find(parent, i)]
		if isl.n == 0:
			continue
		var d: Vector3 = isl.sum / float(isl.n)
		if ((isl.hi as Vector3) - (isl.lo as Vector3)).length() >= RIGID_SIZE:
			# (a big piece -- an apron, coat tails, a mane -- follows the garment where it lies on it, less and less away
			# from it: the tails' ends hang free)
			d = (own[i] as Vector3) * clampf(1.0 - (near_d[i] - 0.02) / FALLOFF, 0.0, 1.0)
		new_pos[i] = (pos[i] as Vector3) + d
		count += 1
	if count == 0:
		return 0
	for s: Dictionary in part.surfaces:
		for i in s.verts.size():
			var vi: int = key_of[_key(MESH_TO_REST * (s.verts[i] as Vector3))]
			if new_pos.has(vi):
				s.verts[i] = _rest_to_mesh * (new_pos[vi] as Vector3)
	return count


# ------------------------------------------------------------------ reading / writing a part (arrays kept as made)

func _read(path: String) -> Dictionary:
	var mi := (load(path) as PackedScene).instantiate() as MeshInstance3D
	var out := {"name": String(mi.name), "skin": mi.skin, "skeleton": mi.skeleton, "surfaces": [], "binds": PackedStringArray()}
	if mi.skin:
		for i in mi.skin.get_bind_count():
			var nm := String(mi.skin.get_bind_name(i))
			out.binds.append(nm if nm != "" else _sk.get_bone_name(mi.skin.get_bind_bone(i)))
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array(idx) if idx != null else PackedInt32Array(range(v.size()))
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := b.size() / maxi(v.size(), 1)
		var col: Variant = arr[Mesh.ARRAY_COLOR]
		var n: Variant = arr[Mesh.ARRAY_NORMAL]
		var s := {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray() if col != null else null,
			"bones": PackedInt32Array(), "weights": PackedFloat32Array(), "per": per, "material": mi.mesh.surface_get_material(si)}
		s.name = s.material.resource_name if s.material else ""
		for i: int in order:
			s.verts.append(v[i])
			s.normals.append((n as PackedVector3Array)[i] if n != null else Vector3.UP)
			if col != null:
				s.colors.append((col as PackedColorArray)[i])
			s.bones.append_array(b.slice(i * per, i * per + per))
			s.weights.append_array(w.slice(i * per, i * per + per))
		out.surfaces.append(s)
	mi.free()
	return out


func _keep_tris(s: Dictionary, keep: PackedInt32Array) -> void:
	var o := {"verts": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray() if s.colors != null else null,
		"bones": PackedInt32Array(), "weights": PackedFloat32Array()}
	var per: int = s.per
	for t: int in keep:
		for k in 3:
			var i := t * 3 + k
			o.verts.append(s.verts[i])
			o.normals.append(s.normals[i])
			if s.colors != null:
				o.colors.append(s.colors[i])
			o.bones.append_array((s.bones as PackedInt32Array).slice(i * per, i * per + per))
			o.weights.append_array((s.weights as PackedFloat32Array).slice(i * per, i * per + per))
	for k: String in o:
		s[k] = o[k]


func _write(part: Dictionary, path: String) -> bool:
	var mesh := ArrayMesh.new()
	for s: Dictionary in part.surfaces:
		var n: int = s.verts.size()
		var norms := PackedVector3Array()
		norms.resize(n)
		for t in n / 3:
			var a: Vector3 = s.verts[t * 3]
			var nrm: Vector3 = ((s.verts[t * 3 + 2] as Vector3) - a).cross((s.verts[t * 3 + 1] as Vector3) - a).normalized()
			if nrm.dot((s.normals[t * 3] as Vector3) + (s.normals[t * 3 + 1] as Vector3) + (s.normals[t * 3 + 2] as Vector3)) < 0.0:
				nrm = -nrm                             # (the winding as made: keep the face's own side out)
			for k in 3:
				norms[t * 3 + k] = nrm
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s.verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_BONES] = s.bones
		arr[Mesh.ARRAY_WEIGHTS] = s.weights
		if s.colors != null:
			arr[Mesh.ARRAY_COLOR] = s.colors
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array(range(n))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if s.per == 8 else 0)
		mesh.surface_set_material(mesh.get_surface_count() - 1, s.material)
	var mi := MeshInstance3D.new()
	mi.name = part.name
	mi.mesh = mesh
	mi.skin = part.skin
	mi.skeleton = part.skeleton
	var ps := PackedScene.new()
	ps.pack(mi)
	mi.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("[slim_npc] FAIL %s: err %d" % [path, err])
		return false
	return true


# ------------------------------------------------------------------ helpers

## Body surfaces carried in a garment: the undersuit (Base_*) and skin.
func _is_body(nm: String) -> bool:
	return nm.begins_with("Base") or nm.begins_with("Skin")


## The cloth vertices within BASE_REACH of `p` (itself included).
func _around(grid: Dictionary, p: Vector3) -> Array:
	var out := []
	var c := _cell(p)
	for x in range(-2, 3):
		for y in range(-2, 3):
			for z in range(-2, 3):
				for o: Array in grid.get(c + Vector3i(x, y, z), []):
					if p.distance_to(o[0]) < BASE_REACH:
						out.append(o)
	return out


func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))


func _cell(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## The closest point of triangle abc to p (Ericson, Real-Time Collision Detection 5.1.5).
static func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)
