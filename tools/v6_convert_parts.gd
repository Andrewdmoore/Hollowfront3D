extends SceneTree
## "v6" player bodies, stage 1 (PREVIEW ONLY: the game still reads data/character_parts.json and builds v4).
## Turns the pieces tools/blender/build_v6_bodies.py wrote (assets/packs/synty/v6_work/pieces/<body>/<id>.json) into
## skinned character parts on the Synty skeleton, in the same shape as v4's so CharacterBuilder builds them unchanged:
##   assets/characters/v6/skeleton.scn          the retargeted Synty skeleton alone (%GeneralSkeleton, humanoid bone
##                                              names: plays the shared library). Both frames use it. Marked
##                                              "v3_proportions", so CharacterBuilder leaves its shoulders and head
##                                              as the pack made them (no SHOULDER_IN / HEAD_SCALE: those are v4's).
##   assets/characters/v6/<body>/<id>.scn       a MeshInstance3D per piece, flat-shaded, role-named materials; the
##                                              body parts keep the pack's weights, head pieces are all on the Head
##   data/character_parts_v6.json               the v6 part library: the same ids, slots and classes as v4's where a
##                                              piece exists in both (one face type per frame: <p>_head_standard)
## Mesh space is the piece's Blender space / 100, like v4's parts (MESH_SCALE, MESH_TO_REST).
## Run (the raw pack on disk, imported by tools/v6_synty_import.gd; then tools/blender/build_v6_bodies.py):
##   godot --headless --path . -s res://tools/v6_convert_parts.gd
## Preview tools switch CharacterParts to this library with tools/v6_env.gd.

const PIECES := "res://assets/packs/synty/v6_work/pieces"
const SOURCE := "res://assets/packs/synty/v6_work/Characters.fbx"
const BONE_MAP := "res://assets/characters/bone_maps/synty_polygon.tres"
const OUT_DIR := "res://assets/characters/v6"
const SKELETON := OUT_DIR + "/skeleton.scn"
const PARTS_JSON := "res://data/character_parts_v6.json"
const BODIES := {"masculine": "Frame A", "feminine": "Frame B"}
## v4's parts are in the packs' own space (+Z up, the face down -Y, centimetres x 0.01) with the skin's binds turning
## and scaling them into the skeleton's; v6's keep that convention (tools and checks that read part meshes rely on
## it): a part's mesh space is the piece's Blender position / 100, and MESH_TO_REST takes it to the rest pose.
const MESH_SCALE := 0.01
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
## The default look's hair and brows per frame (Frame A's own brow is one heavy bar across the face, kept as the
## "Natural" style but not as the default: beside short hair it reads as a visor).
const DEFAULT_HAIR := {"masculine": "m_hair_short_crop", "feminine": "f_hair_bob"}
const DEFAULT_BROWS := {"masculine": "m_brows_thick_standard", "feminine": "f_brows_original_standard"}


func _initialize() -> void:
	var packed := load(SOURCE) as PackedScene
	if packed == null:
		push_error("%s is not imported: run tools/v6_synty_import.gd first" % SOURCE)
		quit(1)
		return
	var src := packed.instantiate()
	var sk := src.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	if sk == null:
		push_error("no %GeneralSkeleton in " + SOURCE)
		quit(1)
		return
	# ---- the skeleton alone
	var bones := {}                                    # pack bone name -> skeleton bone name
	var bm := load(BONE_MAP) as BoneMap
	for i in bm.profile.bone_size:
		var pb := bm.profile.get_bone_name(i)
		var sb := bm.get_skeleton_bone_name(pb)
		if sb != &"":
			bones[String(sb)] = String(pb)
	var skin := Skin.new()
	for b in sk.get_bone_count():
		skin.add_named_bind(sk.get_bone_name(b), sk.get_bone_global_rest(b).affine_inverse() * MESH_TO_REST)
	var body := Node3D.new()
	body.name = "V6Body"
	var out_sk := sk.duplicate() as Skeleton3D
	for c in out_sk.get_children():
		out_sk.remove_child(c)
		c.free()
	out_sk.name = "GeneralSkeleton"
	out_sk.set_meta(&"v3_proportions", true)
	body.add_child(out_sk)
	out_sk.owner = body
	out_sk.unique_name_in_owner = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var failed := 0
	if not _save(body, SKELETON):
		failed += 1
	# ---- the pieces
	var data := {
		"_about": "The v6 (Synty POLYGON Starter) part library, written by tools/v6_convert_parts.gd from tools/blender/build_v6_bodies.py's pieces. PREVIEW ONLY: the game reads data/character_parts.json (v4); tools switch to this file with tools/v6_env.gd. Same shape as character_parts.json.",
		"body_types": {}, "extras": {}, "legacy_heads": {}, "outfits": [], "parts": {},
	}
	var counts := {}
	var tris := {}
	for b: String in BODIES:
		var p := b.left(1)
		data.body_types[b] = {"display_name": BODIES[b], "scene": SKELETON, "template": "V6"}
		data.legacy_heads["%s_v6_head" % p] = {"head": "%s_head_standard" % p, "hair": DEFAULT_HAIR[b],
			"brows": DEFAULT_BROWS[b], "facial_hair": "", "headwear": ""}
		var dir := PIECES.path_join(b)
		var files := Array(DirAccess.get_files_at(dir)).filter(func(f: String) -> bool: return f.ends_with(".json"))
		files.sort()
		for f: String in files:
			var piece: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
			var mi := _convert(piece, sk, skin, bones)
			if mi == null:
				failed += 1
				continue
			var id := String(piece.id)
			var n := 0
			for s in mi.mesh.get_surface_count():
				n += mi.mesh.surface_get_array_len(s) / 3
			var path := "%s/%s/%s.scn" % [OUT_DIR, b, id]
			if not _save(mi, path):
				failed += 1
				continue
			var entry := {"body": b, "slot": piece.slot, "name": piece.name, "class": piece.class, "scene": path}
			for k in ["style", "face", "colors", "set", "hides"]:
				if piece.has(k):
					entry[k] = piece[k]
			data.parts[id] = entry
			var key := "%s/%s" % [b, piece.slot]
			counts[key] = int(counts.get(key, 0)) + 1
			tris[key] = int(tris.get(key, 0)) + n
	src.free()
	var f := FileAccess.open(PARTS_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	var keys := counts.keys()
	keys.sort()
	for k: String in keys:
		print("[v6] %-24s %3d pieces, %6d tris" % [k, counts[k], tris[k]])
	print("[v6] %d parts -> %s, %d failed" % [data.parts.size(), PARTS_JSON, failed])
	quit(1 if failed > 0 else 0)


func _convert(piece: Dictionary, sk: Skeleton3D, skin: Skin, bones: Dictionary) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var head := sk.find_bone("Head")
	for s: Dictionary in piece.surfaces:
		var raw: Array = s.verts
		var n := raw.size() / 3
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var bidx := PackedInt32Array()
		var bw := PackedFloat32Array()
		verts.resize(n)
		norms.resize(n)
		bidx.resize(n * 4)
		bw.resize(n * 4)
		var names: Array = s.get("bones", [])
		var ids := PackedInt32Array()
		for nm: String in names:
			var b := sk.find_bone(String(bones.get(nm, nm)))
			if b < 0:
				push_error("%s: no bone %s" % [piece.id, nm])
				return null
			ids.append(b)
		for t in n / 3:
			# (Blender winds its fronts counter-clockwise, Godot clockwise: the second and third corners swap)
			for k in 3:
				var src: int = t * 3 + int([0, 2, 1][k])
				var dst: int = t * 3 + k
				verts[dst] = Vector3(raw[src * 3], raw[src * 3 + 1], raw[src * 3 + 2]) * MESH_SCALE
				if s.has("weights"):
					var total := 0.0
					for w: Array in s.weights[src]:
						total += float(w[1])
					var j := 0
					for w: Array in s.weights[src]:
						bidx[dst * 4 + j] = ids[int(w[0])]
						bw[dst * 4 + j] = float(w[1]) / total
						j += 1
				else:
					bidx[dst * 4] = head
					bw[dst * 4] = 1.0
			var a := verts[t * 3]
			var nrm := (verts[t * 3 + 2] - a).cross(verts[t * 3 + 1] - a).normalized()
			for k in 3:
				norms[t * 3 + k] = nrm
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_BONES] = bidx
		arr[Mesh.ARRAY_WEIGHTS] = bw
		var colors := PackedColorArray()                  # (white: the part shader multiplies the vertex colour in)
		colors.resize(n)
		colors.fill(Color.WHITE)
		arr[Mesh.ARRAY_COLOR] = colors
		var index := PackedInt32Array()
		index.resize(n)
		for i in n:
			index[i] = i
		arr[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := StandardMaterial3D.new()
		mat.resource_name = String(s.material)
		var c: Array = s.color
		mat.albedo_color = Color(c[0], c[1], c[2])
		mat.roughness = float(s.roughness)
		mat.metallic = float(s.metallic)
		if float(s.emission) > 0.0:
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = float(s.emission)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	if mesh.get_surface_count() == 0:
		push_error("%s: no surfaces" % piece.id)
		return null
	var mi := MeshInstance3D.new()
	mi.name = String(piece.id)
	mi.mesh = mesh
	mi.skin = skin
	mi.skeleton = NodePath("..")
	return mi


func _save(node: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var ps := PackedScene.new()
	ps.pack(node)
	node.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/"))
	if err != OK or not outside.is_empty():
		push_error("%s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true
