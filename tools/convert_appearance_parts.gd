extends SceneTree
## Character appearance parts: turns the appearance library (assets/gear/appearance/<body>/<id>.glb + manifest.json,
## built by tools/blender/gear/build_appearance.py) into committed, skinned character parts:
##   assets/characters/appearance/<body>/<id>.scn    a MeshInstance3D skinned to the body's %GeneralSkeleton (bound by
##                                                   bone name, like assets/characters/parts/): faces take the pack
##                                                   head's own weights (nearest original vertex; the cranium is all
##                                                   Head), every other piece (hair, beards, brows, scars, eyewear,
##                                                   paint, piercings, headwear) is fully on the Head bone
##   data/character_parts.json                       the pieces as parts (slot, style, name, class, the face they fit,
##                                                   hides), and legacy_heads: how the packs' old outfit heads map
##                                                   onto pieces (old saves / roster entries)
## The pieces are modelled in the packs' Blender space (metres, +Z up); a converted part's mesh space is that x 0.01
## (the FBX's centimetres), so: mesh = (x, -z, y) of the glTF (+Y up) position x 0.01.
## Run after tools/convert_character_parts.gd, with the packs on disk (the pack heads give the skin and the weights)
## and the GLBs imported (godot --headless --path . --import):
##   godot --headless --path . -s res://tools/convert_appearance_parts.gd

const MANIFEST := "res://assets/gear/appearance/manifest.json"
const OUT_DIR := "res://assets/characters/appearance"
const PARTS_JSON := "res://data/character_parts.json"
const OLD_HEADS_DIR := "res://assets/characters/parts"
const MEN := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Humanoid Rig/Individual Characters/FBX/"
const WOMEN := "res://assets/packs/Characters/Ultimate Modular Women - April 2022/Humanoid Rigs/Individual Characters/FBX/"
## The pack head whose skin and weights each body's pieces take (the face source of the Blender build).
const REFERENCE := {"masculine": MEN + "Adventurer.fbx", "feminine": WOMEN + "Casual.fbx"}
## Mesh-space height (x 0.01 m) above which a face vertex is all Head (the cranium, eyes, nose: no neck weights).
const HEAD_ONLY_Z := 0.0166


func _initialize() -> void:
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARTS_JSON))
	var slots := {}
	for id in man.pieces:
		slots[String(man.pieces[id].slot)] = true
	for id in data.parts.keys():                      # earlier conversions and the old whole outfit heads
		if slots.has(String(data.parts[id].slot)):
			data.parts.erase(id)
	var refs := {}
	for body in REFERENCE:
		refs[body] = _reference(String(REFERENCE[body]))
		if refs[body].is_empty():
			quit(1)
			return
	var failed := 0
	var ids: Array = man.pieces.keys()
	ids.sort()
	for id in ids:
		var piece: Dictionary = man.pieces[id]
		var body := String(piece.body)
		var mi := _convert(String(id), piece, refs[body])
		if mi == null:
			failed += 1
			continue
		var path := "%s/%s/%s.scn" % [OUT_DIR, body, id]
		if not _save(mi, path):
			failed += 1
			continue
		var entry := {"body": body, "slot": piece.slot, "style": piece.style, "name": piece.name, "class": piece.class,
			"scene": path, "source": piece.glb}
		for k in ["face", "hides", "hair_under"]:
			if piece.has(k):
				entry[k] = piece[k]
		data.parts[id] = entry
	data.legacy_heads = man.legacy_heads
	data._about = String(data._about).split(" Appearance:")[0] + " Appearance: faces, hair, facial hair, brows, scars, eyewear, face paint, piercings and headwear come from the appearance library (tools/blender/gear/build_appearance.py -> tools/convert_appearance_parts.gd); the packs' outfit heads are split into those pieces (legacy_heads maps the old head ids)."
	for body in ["masculine", "feminine"]:            # the old whole outfit heads are gone (split into pieces)
		var dir := "%s/%s" % [OLD_HEADS_DIR, body]
		for f in DirAccess.get_files_at(dir):
			if f.ends_with("_head.scn"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.path_join(f)))
	var f := FileAccess.open(PARTS_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var counts := {}
	for id in data.parts:
		var p: Dictionary = data.parts[id]
		if slots.has(String(p.slot)):
			var key := "%s/%s" % [p.body, p.slot]
			counts[key] = int(counts.get(key, 0)) + 1
	print("[appearance] %d pieces converted %s, %d failed -> %s" % [ids.size() - failed, counts, failed, PARTS_JSON])
	quit(1 if failed > 0 else 0)


## The pack head: its skin, Head bind and every vertex with its bones / weights (mesh space).
func _reference(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		push_error("no pack head %s: the packs must be in assets/packs/ (and imported)" % path)
		return {}
	var scene := (load(path) as PackedScene).instantiate()
	var head: MeshInstance3D
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).ends_with("_Head"):
			head = mi
	var out := {"skin": head.skin, "pts": PackedVector3Array(), "bones": PackedInt32Array(), "weights": PackedFloat32Array(), "head": -1}
	for i in head.skin.get_bind_count():
		if head.skin.get_bind_name(i) == &"Head":
			out.head = i
	for s in head.mesh.get_surface_count():
		var arr := head.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := b.size() / v.size()            # 4 or 8 weights a vertex: keep the 4 strongest, renormalized
		for i in v.size():
			var pairs := []
			for j in per:
				pairs.append([w[i * per + j], b[i * per + j]])
			pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var total := 0.0
			for j in 4:
				total += float(pairs[j][0])
			for j in 4:
				out.bones.append(int(pairs[j][1]))
				out.weights.append(float(pairs[j][0]) / total if total > 0.0 else (1.0 if j == 0 else 0.0))
			out.pts.append(v[i])
	scene.free()
	if int(out.head) < 0:
		push_error("%s: no Head bind" % path)
		return {}
	return out


func _convert(id: String, piece: Dictionary, ref: Dictionary) -> MeshInstance3D:
	var scene := (load(String(piece.glb)) as PackedScene).instantiate()
	var src: Array = scene.find_children("*", "MeshInstance3D", true, false)
	if src.size() != 1:
		push_error("%s: %d meshes in %s" % [id, src.size(), piece.glb])
		scene.free()
		return null
	var smesh: Mesh = (src[0] as MeshInstance3D).mesh
	var face := String(piece.slot) == "head"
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
			if face and p.z < HEAD_ONLY_Z:
				var k := _nearest(ref.pts, p)
				for j in 4:
					bones[i * 4 + j] = ref.bones[k * 4 + j]
					weights[i * 4 + j] = ref.weights[k * 4 + j]
			else:
				bones[i * 4] = ref.head
				weights[i * 4] = 1.0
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
		mat.resource_name = m.resource_name if m else "Skin"
		mesh.surface_set_material(s, mat)
	scene.free()
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	mi.skin = ref.skin
	mi.skeleton = NodePath("..")
	return mi


func _nearest(pts: PackedVector3Array, p: Vector3) -> int:
	var best := 0
	var bd := INF
	for i in pts.size():
		var d := pts[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best


func _save(root: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/") or d.contains("assets/gear/appearance"))
	if err != OK or not outside.is_empty():
		push_error("%s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true
