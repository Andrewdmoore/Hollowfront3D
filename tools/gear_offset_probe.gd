extends SceneTree
## How far v7 gear stands off the body, and whether it is layered (headless):
##   godot --headless --path . -s res://tools/gear_offset_probe.gd [-- <part id filter>]
## Per region part (torso / legs / feet / shoulders / hands / waist) of the v7 library, at rest, in skeleton space:
##   off      the garment's own surfaces (not Base_* / Skin*) from the frame's undersuit (its base torso / legs / feet):
##            median / 90th percentile / max, mm, over the garment's vertices
##   base     triangles of undersuit (Base_*) carried INSIDE the piece (a second layer under the garment)
##   chest / waist / thigh / calf   the silhouette at those heights: width (x span) x depth (z span), cm -- against the
##            undersuit's own (the "base" row) and the pack's outfits' (class npc_only, pack_outfit)

const BANDS := {"chest": [1.20, 1.30], "waist": [0.95, 1.02], "thigh": [0.70, 0.80], "calf": [0.30, 0.40]}

var _sk: Skeleton3D


func _initialize() -> void:
	CharacterParts.use_version("v7")
	var only := String(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else ""
	_sk = (load("res://assets/characters/v7/skeleton.scn") as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	var parts: Dictionary = CharacterParts.data().parts
	# the pack's own characters as shipped (the retargeted import, at rest): the slim target
	var pack := (load("res://assets/packs/synty/v7_work/Characters.fbx") as PackedScene).instantiate()
	var psk := pack.get_node("%GeneralSkeleton") as Skeleton3D
	for mi: MeshInstance3D in pack.find_children("*", "MeshInstance3D", true, false):
		print("[off] %-28s %-24s %s" % [String(mi.name).trim_prefix("SM_Chr_ScifiWorlds_"), "pack AS SHIPPED", _sil_text(_silhouette(_mesh_points(mi, psk)))])
	pack.free()
	for body in ["masculine", "feminine"]:
		var base_pts := PackedVector3Array()
		for slot in ["torso", "legs", "feet"]:
			base_pts.append_array(_points(CharacterParts.base_part(body, slot), func(_n: String) -> bool: return true))
		var grid := _grid(base_pts)
		print("[off] ==== %s: undersuit %d points" % [body, base_pts.size()])
		var base_sil := _silhouette(base_pts)
		print("[off] %-28s %-9s %s" % ["(undersuit)", "", _sil_text(base_sil)])
		var ids := parts.keys()
		ids.sort()
		for id: String in ids:
			var p: Dictionary = parts[id]
			if String(p.get("body", "")) != body or not String(p.get("slot", "")) in ["torso", "legs", "feet", "shoulders", "hands", "waist"]:
				continue
			var cls := String(p.get("class", ""))
			if not (cls in ["gear", "npc_gear"] or (cls == "npc_only" and p.get("pack_outfit", false))):
				continue
			if only != "" and not id.contains(only):
				continue
			var own := _points(id, func(n: String) -> bool: return not n.begins_with("Base_") and not n.begins_with("Skin"))
			var under := _tris(id, "Base_")
			if own.is_empty():
				continue
			var d := PackedFloat32Array()
			for v in own:
				d.append(_nearest(grid, v))
			d.sort()
			var med := d[d.size() / 2] * 1000.0
			var p90 := d[int(d.size() * 0.9)] * 1000.0
			var mx := d[d.size() - 1] * 1000.0
			var tag := "%s %s" % ["pack" if cls == "npc_only" else ("starter" if String(p.get("set", "")) in ["recruit_fatigues", "recon_rags", "field_scrubs"] else cls), String(p.get("set", p.get("family", "")))]
			var all := _points(id, func(_n: String) -> bool: return true)
			print("[off] %-28s %-24s off med %3.0f p90 %3.0f max %3.0f mm  base-under %5d tris  %s" % [id, tag.left(24), med, p90, mx, under,
				_sil_text(_silhouette(all)) if String(p.slot) in ["torso", "legs", "feet"] else ""])
	quit()


func _sil_text(s: Dictionary) -> String:
	var out := []
	for b: String in BANDS:
		if s.has(b):
			out.append("%s %.0fx%.0f" % [b, s[b].x * 100.0, s[b].y * 100.0])
	return "  ".join(out)


func _silhouette(pts: PackedVector3Array) -> Dictionary:
	var out := {}
	for b: String in BANDS:
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for v in pts:
			# (rest is a T-pose: the chest band keeps to the trunk, |x| < 0.24; a leg band to the left leg)
			var keep := v.x > 0.0 if (b == "thigh" or b == "calf") else absf(v.x) < 0.24
			if v.y >= BANDS[b][0] and v.y <= BANDS[b][1] and keep:
				lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.z))
				hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.z))
		if hi.x > lo.x:
			out[b] = hi - lo
	return out


## A part's vertices at rest in skeleton space (surfaces whose material name passes `keep`).
func _points(id: String, keep: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p := CharacterParts.part(id)
	if p.is_empty():
		return out
	var mi := (load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D
	var skin := mi.skin
	var bind := []
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = _sk.find_bone(skin.get_bind_name(i))
		bind.append(_sk.get_bone_global_rest(b) * skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		if not keep.call(mat.resource_name if mat else ""):
			continue
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var q := Vector3.ZERO
			for k in per:
				var w := weights[v * per + k]
				if w > 0.0:
					q += ((bind[bones[v * per + k]] as Transform3D) * verts[v]) * w
			out.append(q)
	mi.free()
	return out


func _mesh_points(mi: MeshInstance3D, sk: Skeleton3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var skin := mi.skin
	var bind := []
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		bind.append(sk.get_bone_global_rest(b) * skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var q := Vector3.ZERO
			for k in per:
				var w := weights[v * per + k]
				if w > 0.0:
					q += ((bind[bones[v * per + k]] as Transform3D) * verts[v]) * w
			out.append(q)
	# (the import's skeleton may be in other units: scale to our 1.80 m skeleton by the hips' height)
	var s := _sk.get_bone_global_rest(_sk.find_bone("Hips")).origin.y / sk.get_bone_global_rest(sk.find_bone("Hips")).origin.y
	for i in out.size():
		out[i] *= s
	return out


func _tris(id: String, prefix: String) -> int:
	var p := CharacterParts.part(id)
	var mi := (load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D
	var n := 0
	for s in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		if mat and mat.resource_name.begins_with(prefix):
			var arr := mi.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			n += (idx as PackedInt32Array).size() / 3 if idx != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	mi.free()
	return n


const CELL := 0.03


func _grid(pts: PackedVector3Array) -> Dictionary:
	var g := {}
	for v in pts:
		var k := Vector3i(floori(v.x / CELL), floori(v.y / CELL), floori(v.z / CELL))
		var cell: PackedVector3Array = g.get(k, PackedVector3Array())
		cell.append(v)
		g[k] = cell                     # (a packed array is a value: store it back)
	return g


func _nearest(g: Dictionary, v: Vector3) -> float:
	var k := Vector3i(floori(v.x / CELL), floori(v.y / CELL), floori(v.z / CELL))
	var best := INF
	for r in 4:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				for dz in range(-r, r + 1):
					if maxi(absi(dx), maxi(absi(dy), absi(dz))) != r:
						continue
					var c := k + Vector3i(dx, dy, dz)
					if g.has(c):
						for q: Vector3 in g[c]:
							best = minf(best, q.distance_squared_to(v))
		if best < INF and sqrt(best) < r * CELL:
			return sqrt(best)
	return sqrt(best) if best < INF else 0.2
