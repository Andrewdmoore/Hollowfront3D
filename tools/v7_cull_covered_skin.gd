extends SceneTree
## Skin under clothes can't show through: for every v7 region part (torso / legs / feet -- the base layer, gear, the
## pack outfits, NPC garments), the part's own skin (its "Skin" surfaces: arms, neck, hands) that the part's cloth
## covers is taken out or tucked in, in the part library's own .scn files (assets/characters/v7/<body>/<id>.scn).
## Run: godot --headless --path . -s res://tools/v7_cull_covered_skin.gd   (after tools/v7_build_parts.gd and
## tools/v7_refit_gear.gd, which write the parts afresh; a part already done is skipped: mesh meta "skin_culled")
##
## Why: a garment's skinned cloth and the skin under it follow the same bones, but a long sleeve is a looser shell
## than the arm: where the elbow bends, the arm's inner skin folds outward faster than the sleeve and pokes through it
## (Frame A's undersuit: a pale diamond at the inner elbow in Idle, Walk, seated). Skin nobody can see needn't be
## there.
## How (rest pose, the part's mesh space; the parts are flat-shaded, so corners are welded by position first, their
## normals averaged): a skin point is COVERED when a ray out along its normal and four tilted RAY_TILT degrees about it
## all meet the part's cloth within REACH. Near an opening (a cuff, the neckline) a tilted ray escapes, so a band of
## skin is kept and nobody sees into an empty sleeve.
##   - (with DELETE, off) a skin triangle whose three corners and middle are covered is deleted;
##   - nothing within WRIST_KEEP of the hand joint (the cuff's edge) or ARMPIT_KEEP of the upper arm's is touched;
##   - a covered corner is tucked TUCK inward (or less: never through cloth behind it) (against its normal), so the part of the
##     triangle under the cloth sits deeper and doesn't reach through it when the joint bends.
## First, rips (_close_rips): a patch of skin the garment surrounds on every side is a tear showing the body -- on
## Frame A's undersuit, the Civilian shirt's torn right flank: the pale diamond in Idle -- and becomes cloth.
## "Skin_Plug" surfaces (Frame B's wrist tube, there to close a gap) are left alone.

const DIR := "res://assets/characters/v7"
const LIBRARY := "res://data/character_parts_v7.json"
const SLOTS := ["torso", "legs", "feet"]
## Mesh space = rest space / 100 (v7_build_parts.gd MESH_TO_REST): points are scaled up by TO_M into metres for the
## tests (at mesh scale the triangles are ~1e-4 across, under Geometry3D's epsilons) and back down when written.
const TO_M := 100.0
const REACH := 0.07
const RAY_TILT := 35.0
const TUCK := 0.015
const WELD := 0.0005
## A rip is small: a bigger patch of skin the cloth surrounds is a design (a bare forearm between an armband and a
## glove, a sleeveless top's arms) and stays skin.
const RIP_MAX := 16
## The wrist: skin within WRIST_KEEP of the hand joint (along the arm, rest pose) is left as it is -- not deleted, not
## tucked. A cuff ends there, and skin pulled in under its edge opens a slit between cuff and hand.
const WRIST_KEEP := 0.06
## Delete wholly covered skin (rather than only tucking it in)? Off: on the pack outfits the skin is the piece's own
## surface, and a deleted triangle is a hole you see the garment's inside through from some angle (verify_gear_fit's
## inverted faces: the scav jacket). Tucked 1.5 cm in, covered skin stays under the cloth when the joint bends.
const DELETE := false
var _cloth_n := PackedVector3Array()                  # (the part's cloth triangles' outward normals, one each)
var _wrist_x := INF                                    # (the part's body's |hand joint x|, metres, Blender axes)
## The armpit: skin within ARMPIT_KEEP of the upper arm's joint is left alone too. In the rest pose the jacket folds
## there, and a tucked corner lets its inside show (verify_gear_fit: the scav jacket).
const ARMPIT_KEEP := 0.12
var _arm := Vector3.INF                                # (the body's LeftUpperArm joint, Blender axes; mirrored for the right)


func _initialize() -> void:
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LIBRARY))
	var parts: Dictionary = lib.parts
	var total := {"parts": 0, "deleted": 0, "tucked": 0, "skin": 0, "closed": 0}
	for id: String in parts:
		var p: Dictionary = parts[id]
		if not String(p.get("slot", "")) in SLOTS or String(p.get("scene", "")) == "":
			continue
		_wrist_x = _hand_x(String(p.get("body", "")))
		_arm = _hand_cache.get(String(p.get("body", "")) + ":arm", Vector3.INF)
		_cloth_n.clear()
		var r := _cull(String(p.scene))
		if r.is_empty():
			continue
		total.parts += 1
		for k in ["deleted", "tucked", "skin", "closed"]:
			total[k] += int(r[k])
		if int(r.deleted) + int(r.tucked) + int(r.closed) > 0:
			print("[cull] %-30s skin %4d tris: %4d deleted, %4d corners tucked, %3d rip triangles made cloth" % [id, r.skin, r.deleted, r.tucked, r.closed])
	print("[cull] %d parts: %d of %d skin triangles deleted, %d corners tucked, %d rip triangles made cloth" % [total.parts, total.deleted, total.skin, total.tucked, total.closed])
	quit()


func _cull(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var node := (load(path) as PackedScene).instantiate()
	var mi := node as MeshInstance3D
	if mi == null or not mi.mesh is ArrayMesh or mi.mesh.has_meta(&"skin_culled"):
		node.free()
		return {}
	var mesh := mi.mesh as ArrayMesh
	var arrs := []
	var roles := []
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		if arr[Mesh.ARRAY_INDEX] == null:
			arr[Mesh.ARRAY_INDEX] = PackedInt32Array(range((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		arrs.append(arr)
		roles.append(_role(mesh, s))
	var out := {"deleted": 0, "tucked": 0, "skin": 0, "closed": 0}
	out.closed = _close_rips(arrs, roles)
	var skin_s := []
	var cloth := PackedVector3Array()                  # cloth triangles, 3 corners each
	for s in arrs.size():
		var v: PackedVector3Array = arrs[s][Mesh.ARRAY_VERTEX]
		if roles[s] == "Skin":
			skin_s.append(s)
		elif not String(roles[s]).begins_with("Skin"):
			var vn: PackedVector3Array = arrs[s][Mesh.ARRAY_NORMAL]
			var ii: PackedInt32Array = arrs[s][Mesh.ARRAY_INDEX]
			for k in ii.size():
				cloth.append(v[ii[k]] * TO_M)
				if k % 3 == 2:
					_cloth_n.append((vn[ii[k - 2]] + vn[ii[k - 1]] + vn[ii[k]]).normalized())
	if skin_s.is_empty() or cloth.is_empty():
		node.free()
		return {}
	var grid := _grid(cloth)
	if _cloth_n.size() != cloth.size() / 3:
		push_error("cloth normals out of step")
	var new_mesh := ArrayMesh.new()
	for s in arrs.size():
		var arr: Array = arrs[s]
		if s in skin_s:
			arr = _cull_surface(arr, cloth, grid, out)
		if (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue                               # (a surface with nothing left)
		var flags := mesh.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, mesh.surface_get_material(s))
		new_mesh.surface_set_name(new_mesh.get_surface_count() - 1, mesh.surface_get_name(s))
	new_mesh.resource_name = mesh.resource_name
	for k in mesh.get_meta_list():
		new_mesh.set_meta(k, mesh.get_meta(k))
	new_mesh.set_meta(&"skin_culled", true)
	mi.mesh = new_mesh
	var ps := PackedScene.new()
	ps.pack(node)
	ResourceSaver.save(ps, path)
	node.free()
	return out


## Rips: a patch of skin (triangles joined by shared edges) whose every open edge is a cloth triangle's edge is a hole
## in the garment showing the body (the pack's Civilian shirt is torn at the right flank); it becomes cloth: its
## triangles move to the cloth surface that borders it most, in that surface's commonest colour, keeping their skin
## weights. Returns how many triangles were moved.
func _close_rips(arrs: Array, roles: Array) -> int:
	var edge_key := func(p: Vector3, q: Vector3) -> String:
		var a := (p * TO_M / WELD).round()
		var b := (q * TO_M / WELD).round()
		var ka := "%d,%d,%d" % [a.x, a.y, a.z]
		var kb := "%d,%d,%d" % [b.x, b.y, b.z]
		return ka + "|" + kb if ka < kb else kb + "|" + ka
	var cloth_edges := {}                          # edge -> surface
	for s in arrs.size():
		if String(roles[s]).begins_with("Skin"):
			continue
		var v: PackedVector3Array = arrs[s][Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrs[s][Mesh.ARRAY_INDEX]
		for t in idx.size() / 3:
			for k in 3:
				cloth_edges[edge_key.call(v[idx[t * 3 + k]], v[idx[t * 3 + (k + 1) % 3]])] = s
	var moved := 0
	for s in arrs.size():
		if roles[s] != "Skin":
			continue
		var v: PackedVector3Array = arrs[s][Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrs[s][Mesh.ARRAY_INDEX]
		var tris := idx.size() / 3
		# skin edges -> triangles; components by shared edges
		var by_edge := {}
		for t in tris:
			for k in 3:
				var e: String = edge_key.call(v[idx[t * 3 + k]], v[idx[t * 3 + (k + 1) % 3]])
				if not by_edge.has(e):
					by_edge[e] = []
				(by_edge[e] as Array).append(t)
		var comp := PackedInt32Array()
		comp.resize(tris)
		comp.fill(-1)
		var comps := []
		for t0 in tris:
			if comp[t0] >= 0:
				continue
			var members := [t0]
			comp[t0] = comps.size()
			var i := 0
			while i < members.size():
				var t: int = members[i]
				i += 1
				for k in 3:
					for u: int in by_edge[edge_key.call(v[idx[t * 3 + k]], v[idx[t * 3 + (k + 1) % 3]])]:
						if comp[u] < 0:
							comp[u] = comps.size()
							members.append(u)
			comps.append(members)
		var move := {}                             # triangle -> cloth surface
		for members: Array in comps:
			var enclosed := true
			var votes := {}
			for t: int in members:
				for k in 3:
					var e: String = edge_key.call(v[idx[t * 3 + k]], v[idx[t * 3 + (k + 1) % 3]])
					if (by_edge[e] as Array).size() == 1:          # an open edge of the patch
						if not cloth_edges.has(e):
							enclosed = false
							break
						votes[cloth_edges[e]] = int(votes.get(cloth_edges[e], 0)) + 1
				if not enclosed:
					break
			if enclosed and not votes.is_empty() and members.size() <= RIP_MAX:
				var best: int = votes.keys()[0]
				for c: int in votes:
					if votes[c] > votes[best]:
						best = c
				for t: int in members:
					move[t] = best
		if move.is_empty():
			continue
		var keep := PackedInt32Array()
		for t in tris:
			if move.has(t):
				_append_tri(arrs[s], idx, t, arrs[move[t]])
				moved += 1
			else:
				for k in 3:
					keep.append(idx[t * 3 + k])
		arrs[s][Mesh.ARRAY_INDEX] = keep
	return moved


## Copies triangle t of surface `src` (index array `idx`) onto surface `dst` (every array the two share; colour: dst's
## commonest).
func _append_tri(src: Array, idx: PackedInt32Array, t: int, dst: Array) -> void:
	var col := Color(1, 1, 1, 1)
	if dst[Mesh.ARRAY_COLOR] != null and not (dst[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty():
		var counts := {}
		for c: Color in dst[Mesh.ARRAY_COLOR]:
			counts[c] = int(counts.get(c, 0)) + 1
		var best := 0
		for c: Color in counts:
			if counts[c] > best:
				best = counts[c]
				col = c
	var bones_per := 0
	if dst[Mesh.ARRAY_BONES] != null and src[Mesh.ARRAY_BONES] != null:
		bones_per = (src[Mesh.ARRAY_BONES] as PackedInt32Array).size() / (src[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var di: PackedInt32Array = dst[Mesh.ARRAY_INDEX]
	for k in 3:
		var i := idx[t * 3 + k]
		var n := (dst[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var dv: PackedVector3Array = dst[Mesh.ARRAY_VERTEX]
		dv.append((src[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
		dst[Mesh.ARRAY_VERTEX] = dv
		if dst[Mesh.ARRAY_NORMAL] != null:
			var a: PackedVector3Array = dst[Mesh.ARRAY_NORMAL]
			a.append((src[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i])
			dst[Mesh.ARRAY_NORMAL] = a
		if dst[Mesh.ARRAY_TANGENT] != null:
			var a: PackedFloat32Array = dst[Mesh.ARRAY_TANGENT]
			for j in 4:
				a.append((src[Mesh.ARRAY_TANGENT] as PackedFloat32Array)[i * 4 + j])
			dst[Mesh.ARRAY_TANGENT] = a
		if dst[Mesh.ARRAY_COLOR] != null:
			var a: PackedColorArray = dst[Mesh.ARRAY_COLOR]
			a.append(col)
			dst[Mesh.ARRAY_COLOR] = a
		if dst[Mesh.ARRAY_TEX_UV] != null:
			var a: PackedVector2Array = dst[Mesh.ARRAY_TEX_UV]
			a.append((src[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[i] if src[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO)
			dst[Mesh.ARRAY_TEX_UV] = a
		if bones_per > 0:
			var b: PackedInt32Array = dst[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = dst[Mesh.ARRAY_WEIGHTS]
			for j in bones_per:
				b.append((src[Mesh.ARRAY_BONES] as PackedInt32Array)[i * bones_per + j])
				w.append((src[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array)[i * bones_per + j])
			dst[Mesh.ARRAY_BONES] = b
			dst[Mesh.ARRAY_WEIGHTS] = w
		di.append(n)
	dst[Mesh.ARRAY_INDEX] = di


func _role(mesh: ArrayMesh, s: int) -> String:
	var m := mesh.surface_get_material(s)
	var n := mesh.surface_get_name(s)
	return n if n != "" else (m.resource_name if m else "")


func _cull_surface(arr: Array, cloth: PackedVector3Array, grid: Dictionary, out: Dictionary) -> Array:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var vn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	# weld by position: one normal (the faces' average) and one verdict per point
	var key_of := PackedInt32Array()
	key_of.resize(v.size())
	var keys := {}
	var pos := []
	var nrm := []
	for t in idx.size() / 3:
		var a := v[idx[t * 3]] * TO_M
		var b := v[idx[t * 3 + 1]] * TO_M
		var c := v[idx[t * 3 + 2]] * TO_M
		var area := (b - a).cross(c - a).length()
		for k in 3:
			var vi := idx[t * 3 + k]
			var q := (v[vi] * TO_M / WELD).round()
			var key := "%d,%d,%d" % [q.x, q.y, q.z]
			if not keys.has(key):
				keys[key] = pos.size()
				pos.append(v[vi] * TO_M)
				nrm.append(Vector3.ZERO)
			key_of[vi] = keys[key]
			nrm[keys[key]] += vn[vi] * area           # (the stored normals point out; area-weighted)
	var covered := []
	for i in pos.size():
		var q: Vector3 = pos[i]
		var armpit := Vector3(absf(q.x), q.y, q.z).distance_to(_arm) < ARMPIT_KEEP
		covered.append(absf(q.x) < _wrist_x - WRIST_KEEP and not armpit and _covered(pos[i], (nrm[i] as Vector3).normalized(), cloth, grid))
	var keep := PackedInt32Array()
	out.skin += idx.size() / 3
	for t in idx.size() / 3:
		var ks := [key_of[idx[t * 3]], key_of[idx[t * 3 + 1]], key_of[idx[t * 3 + 2]]]
		var mid := (v[idx[t * 3]] + v[idx[t * 3 + 1]] + v[idx[t * 3 + 2]]) * TO_M / 3.0
		var fn := (vn[idx[t * 3]] + vn[idx[t * 3 + 1]] + vn[idx[t * 3 + 2]]).normalized()
		if DELETE and covered[ks[0]] and covered[ks[1]] and covered[ks[2]] and _covered(mid, fn, cloth, grid):
			out.deleted += 1
			continue
		for k in 3:
			keep.append(idx[t * 3 + k])
	# tuck the covered corners that stay
	var tucked := {}
	var depth := {}
	for i in keep:
		var k := key_of[i]
		if covered[k]:
			if not depth.has(k):
				depth[k] = _tuck_depth(pos[k], (nrm[k] as Vector3).normalized(), cloth, grid)
			if depth[k] > 0.0:
				v[i] = (pos[k] - (nrm[k] as Vector3).normalized() * float(depth[k])) / TO_M
				tucked[k] = true
	out.tucked += tucked.size()
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = keep
	return arr


var _hand_cache := {}


## |x| of the body's hand joints at rest (Blender axes, metres: the parts' mesh space x 100).
func _hand_x(body: String) -> float:
	if body == "":
		return INF
	if not _hand_cache.has(body):
		var b := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
		var sk := b.get_node("%GeneralSkeleton") as Skeleton3D
		_hand_cache[body] = absf(sk.get_bone_global_rest(sk.find_bone("LeftHand")).origin.x)
		var o := sk.get_bone_global_rest(sk.find_bone("LeftUpperArm")).origin
		_hand_cache[body + ":arm"] = Vector3(absf(o.x), -o.z, o.y)
		b.free()
	return _hand_cache[body]


## True when rays from `p` out along `n` and four tilted about it all meet the outside of the cloth (a face turned
## the way the ray goes) within REACH.
func _covered(p: Vector3, n: Vector3, cloth: PackedVector3Array, grid: Dictionary) -> bool:
	if n.length() < 0.5:
		return false
	var t1 := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var t2 := n.cross(t1).normalized()
	var tilt := deg_to_rad(RAY_TILT)
	var cand := _near(p, grid)
	if cand.is_empty():
		return false
	for d: Vector3 in [n, n.rotated(t1, tilt), n.rotated(t1, -tilt), n.rotated(t2, tilt), n.rotated(t2, -tilt)]:
		var from := p + d * 0.002
		var to := p + d * REACH
		# (the nearest cloth must be the garment's outside, a face turned the way the ray goes: a lining facing in --
		# an open jacket's inner face -- would show its back once the skin in front of it moves)
		var hit := false
		var best := INF
		for t: int in cand:
			var h: Variant = Geometry3D.segment_intersects_triangle(from, to, cloth[t * 3], cloth[t * 3 + 1], cloth[t * 3 + 2])
			if h != null and (h as Vector3).distance_to(from) < best:
				best = (h as Vector3).distance_to(from)
				hit = _cloth_n[t].dot(d) > 0.0
		if not hit:
			return false
	return true


## How far in a covered point may go: TUCK, or short of any cloth behind it (an armpit's fold, a lining) -- skin pushed
## through a layer leaves that layer's back showing where the skin was.
func _tuck_depth(p: Vector3, n: Vector3, cloth: PackedVector3Array, grid: Dictionary) -> float:
	var best := TUCK
	for t: int in _near(p, grid):
		var h: Variant = Geometry3D.segment_intersects_triangle(p, p - n * (TUCK + 0.003), cloth[t * 3], cloth[t * 3 + 1], cloth[t * 3 + 2])
		if h != null:
			best = minf(best, (h as Vector3).distance_to(p) - 0.003)
	return maxf(best, 0.0)


## Cloth triangles by grid cell (cell = REACH): each triangle in every cell its bounds touch.
func _grid(cloth: PackedVector3Array) -> Dictionary:
	var g := {}
	for t in cloth.size() / 3:
		var lo := cloth[t * 3].min(cloth[t * 3 + 1]).min(cloth[t * 3 + 2])
		var hi := cloth[t * 3].max(cloth[t * 3 + 1]).max(cloth[t * 3 + 2])
		var a := (lo / REACH).floor()
		var b := (hi / REACH).floor()
		for x in range(int(a.x), int(b.x) + 1):
			for y in range(int(a.y), int(b.y) + 1):
				for z in range(int(a.z), int(b.z) + 1):
					var k := Vector3i(x, y, z)
					if not g.has(k):
						g[k] = []                  # (an Array: a PackedInt32Array is a value, appending to g[k] would append to a copy)
					(g[k] as Array).append(t)
	return g


func _near(p: Vector3, grid: Dictionary) -> PackedInt32Array:
	var c := Vector3i((p / REACH).floor())
	var seen := {}
	var out := PackedInt32Array()
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var k := c + Vector3i(x, y, z)
				if grid.has(k):
					for t: int in grid[k]:
						if not seen.has(t):
							seen[t] = true
							out.append(t)
	return out
