extends SceneTree
## Clothing parts: turns the clothing library (assets/gear/clothing/<body>/<id>.glb + manifest.json, built by
## tools/blender/gear/build_clothing.py) into committed, skinned character parts:
##   assets/characters/clothing/<body>/<id>.scn   a MeshInstance3D skinned to the body's %GeneralSkeleton (bound by bone
##                                                name, like assets/characters/parts/): every vertex takes the weights of
##                                                its pack part's vertex there, or the nearest one (the added patches,
##                                                plates, tape; the manifest's weights_from); headwear is all Head
##   data/character_parts.json                    the pieces as parts: slot, name, set, class ("base": the undersuit shown
##                                                where no gear is worn; "gear": worn by gear items), colors "named"
##                                                (CharacterBuilder reads roles from the material names)
## The pieces are modelled in the packs' Blender space (metres, +Z up); a part's mesh space is that x 0.01 with +Z up,
## so mesh = (x, -z, y) of the glTF (+Y up) position x 0.01. Run after the GLBs are imported:
##   godot --headless --path . --import   then   godot --headless --path . -s res://tools/convert_clothing_parts.gd

const MANIFEST := "res://assets/gear/clothing/manifest.json"
const OUT_DIR := "res://assets/characters/clothing"
const PARTS_JSON := "res://data/character_parts.json"
const PARTS_DIR := "res://assets/characters/parts"


func _initialize() -> void:
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARTS_JSON))
	for id in data.parts.keys():                        # earlier conversions
		if String(data.parts[id].get("class", "")) in ["base", "gear"]:
			data.parts.erase(id)
	var refs := {}
	var failed := 0
	var ids: Array = man.pieces.keys()
	ids.sort()
	for id: String in ids:
		var piece: Dictionary = man.pieces[id]
		var body := String(piece.body)
		var slot := String(piece.slot)
		var key := "%s/%s" % [body, piece.weights_from]
		if not refs.has(key):
			refs[key] = _reference(data, body, String(piece.weights_from))
		var mi := _convert(id, piece, refs[key])
		var path := "%s/%s/%s.scn" % [OUT_DIR, body, id]
		if mi == null or not _save(mi, path):
			failed += 1
			continue
		data.parts[id] = {"body": body, "slot": slot, "name": piece.name, "set": piece.set,
			"class": "base" if piece.set == "base" else "gear", "colors": "named", "scene": path, "source": piece.glb}
	data._about = String(data._about).split(" Clothing:")[0] + " Clothing: the base undersuit (class base) and the worn gear (class gear: starter sets, the ragged line) come from the clothing library (tools/blender/gear/build_clothing.py -> tools/convert_clothing_parts.gd); their materials name their colour roles (colors: named)."
	var f := FileAccess.open(PARTS_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	print("[clothing] %d pieces converted, %d failed -> %s" % [ids.size() - failed, failed, PARTS_JSON])
	quit(1 if failed > 0 else 0)


## The pack part `part_id`'s vertices (mesh space) with their 4 strongest bones (by name) and weights, an exact
## position index (the recoloured pack geometry of a piece sits right on them), and the skin new parts bind with (the
## body's torso skin: every bone). part_id "" = headwear (all on the Head bone).
func _reference(data: Dictionary, body: String, part_id: String) -> Dictionary:
	var out := {"pts": PackedVector3Array(), "names": [], "weights": PackedFloat32Array(), "exact": {}, "skin": null}
	for id in data.parts:
		var p: Dictionary = data.parts[id]
		if String(p.body) == body and String(p.slot) == "torso" and String(p.get("scene", "")).begins_with(PARTS_DIR):
			out.skin = ((load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D).skin
			break
	if part_id == "":
		return out
	var mi := (load(String(data.parts[part_id].scene)) as PackedScene).instantiate() as MeshInstance3D
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := b.size() / v.size()
		for i in v.size():
			var pairs := []
			for j in per:
				pairs.append([w[i * per + j], String(mi.skin.get_bind_name(b[i * per + j]))])
			pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var total := 0.0
			for j in 4:
				total += float(pairs[j][0])
			var idx: int = (out.pts as PackedVector3Array).size()
			out.pts.append(v[i])
			out.exact[_key(v[i])] = idx
			for j in 4:
				out.names.append(pairs[j][1])
				out.weights.append(float(pairs[j][0]) / total if total > 0.0 else (1.0 if j == 0 else 0.0))
	mi.free()
	return out


func _convert(id: String, piece: Dictionary, ref: Dictionary) -> MeshInstance3D:
	if not ResourceLoader.exists(String(piece.glb)):
		push_error("%s: %s not imported" % [id, piece.glb])
		return null
	var scene := (load(String(piece.glb)) as PackedScene).instantiate()
	var src: Array = scene.find_children("*", "MeshInstance3D", true, false)
	if src.size() != 1 or ref.skin == null:
		push_error("%s: %d meshes in %s / no skin" % [id, src.size(), piece.glb])
		scene.free()
		return null
	var skin: Skin = ref.skin
	var bind := {}
	for i in skin.get_bind_count():
		bind[String(skin.get_bind_name(i))] = i
	var smesh: Mesh = (src[0] as MeshInstance3D).mesh
	var mesh := ArrayMesh.new()
	for s in smesh.get_surface_count():
		var arr := smesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		verts.resize(v.size())
		norms.resize(v.size())
		bones.resize(v.size() * 4)
		weights.resize(v.size() * 4)
		for i in v.size():
			var p := Vector3(v[i].x, -v[i].z, v[i].y) * 0.01
			verts[i] = p
			norms[i] = Vector3(n[i].x, -n[i].z, n[i].y)
			if (ref.pts as PackedVector3Array).is_empty():
				bones[i * 4] = int(bind.get("Head", 0))
				weights[i * 4] = 1.0
				continue
			var k := _nearest(ref, p)
			for j in 4:
				bones[i * 4 + j] = int(bind.get(String(ref.names[k * 4 + j]), 0))
				weights[i * 4 + j] = ref.weights[k * 4 + j]
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = verts
		out[Mesh.ARRAY_NORMAL] = norms
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
		out[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		var m := smesh.surface_get_material(s)
		var mat := (m.duplicate() if m else StandardMaterial3D.new()) as Material
		mat.resource_name = m.resource_name if m else "Undersuit"
		mesh.surface_set_material(s, mat)
	scene.free()
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	mi.skin = skin
	mi.skeleton = NodePath("..")
	return mi


func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 1e6), roundi(p.y * 1e6), roundi(p.z * 1e6))


## The reference vertex at p (the pack geometry), else the nearest one (the added details).
func _nearest(ref: Dictionary, p: Vector3) -> int:
	var hit: Variant = ref.exact.get(_key(p))
	if hit != null:
		return int(hit)
	var pts: PackedVector3Array = ref.pts
	var best := 0
	var bd := INF
	for k in pts.size():
		var d := pts[k].distance_squared_to(p)
		if d < bd:
			bd = d
			best = k
	return best


func _save(root: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/") or d.contains("assets/gear/clothing"))
	if err != OK or not outside.is_empty():
		push_error("%s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true
