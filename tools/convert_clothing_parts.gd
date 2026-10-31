extends SceneTree
## Clothing parts: turns the clothing library (assets/gear/clothing/<body>/<id>.glb + manifest.json + the frame's
## body_ref.json, built by tools/blender/gear/build_clothing.py) into committed, skinned character parts:
##   assets/characters/clothing/<body>/<id>.scn   a MeshInstance3D skinned to the body's %GeneralSkeleton (bound by bone
##                                                name, like assets/characters/parts/); no shape keys (one neutral body
##                                                per frame):
##                                                - the bare base pieces ("base": true) take the v2 body's own weights
##                                                  and painted shading (vertex colours) exactly, vertex by
##                                                  vertex; the skin at the top of the neck takes the face's weights there
##                                                  (it tucks inside the faces' neck, so it must move with it)
##                                                - gear (weights_from "body") does the same where it carries the body's
##                                                  own skin (bare arms, hands, the neck) and where it was made from the
##                                                  body's own surface (the piece's pins: garment vertex -> the body
##                                                  vertex it came from), and elsewhere blends the weights of the nearest
##                                                  body vertices facing the same way, so cloth moves with the body
##                                                - headwear (weights_from "") rides the Head bone; pauldrons
##                                                  (weights_from "upper_arms") ride each side's UpperArm bone;
##                                                  NPC accessories (weights_from "bone:<Bone>") ride that humanoid bone
##                                                  rigidly; skirts -- coat tails, aprons -- (weights_from
##                                                  "skirt:<Bone>") ride it at the waistband and take more and more of
##                                                  the nearest body vertices' weights towards the hem (SKIRT_FOLLOW),
##                                                  so a thigh swung forward carries the cloth instead of poking through
##   data/character_parts.json                    the pieces as parts: slot, name, set, class ("base": the bare body shown
##                                                where no gear is worn; "gear": worn by gear items; "npc_gear": the named
##                                                NPCs' own garments and accessories, from assets/gear/npc/manifest.json
##                                                (tools/blender/gear/build_npc_gear.py): never player loot), colors "named"
##                                                (CharacterBuilder reads roles from the material names)
## The pieces are modelled in the packs' Blender space (metres, +Z up); a part's mesh space is that x 0.01 with +Z up,
## so mesh = (x, -z, y) of the glTF (+Y up) position x 0.01. Run after the GLBs are imported:
##   godot --headless --path . --import   then   godot --headless --path . -s res://tools/convert_clothing_parts.gd

const MANIFEST := "res://assets/gear/clothing/manifest.json"
const NPC_MANIFEST := "res://assets/gear/npc/manifest.json"
## The gear families' pieces (tools/blender/gear/build_families.py): class gear, like the clothing library's.
const FAMILY_MANIFEST := "res://assets/gear/clothing/families_manifest.json"
const REF := "res://assets/gear/clothing/%s/body_ref.json"
const OUT_DIR := "res://assets/characters/clothing"
const NPC_OUT_DIR := "res://assets/characters/npc"
const PARTS_JSON := "res://data/character_parts.json"
const PARTS_DIR := "res://assets/characters/parts"
## the spatial grid's cell (mesh units: 3 cm) for the nearest-vertex searches
const CELL := 0.0003
## how many body vertices a gear vertex blends
const NEAREST := 6
## how much of the legs' weights a skirt's hem takes (0 at its waistband)
const SKIRT_FOLLOW := 0.85
## a skirt's weights are sampled on a grid this fine (mesh units: 5 cm), the same for its outer and inner skins and for
## the whole of a small detail on it (a pocket, a stain), so the cloth bends as one
const SKIRT_GRID := 0.0005


func _initialize() -> void:
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var npc_ids := []
	if FileAccess.file_exists(NPC_MANIFEST):
		var npc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NPC_MANIFEST))
		npc_ids = npc.pieces.keys()
		man.pieces.merge(npc.pieces)
	if FileAccess.file_exists(FAMILY_MANIFEST):
		man.pieces.merge((JSON.parse_string(FileAccess.get_file_as_string(FAMILY_MANIFEST)) as Dictionary).pieces)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PARTS_JSON))
	for id in data.parts.keys():                        # earlier conversions
		if String(data.parts[id].get("class", "")) in ["base", "gear", "npc_gear"]:
			data.parts.erase(id)
	var refs := {}
	var failed := 0
	var ids: Array = man.pieces.keys()
	ids.sort()
	for id: String in ids:
		var piece: Dictionary = man.pieces[id]
		var body := String(piece.body)
		var slot := String(piece.slot)
		if not refs.has(body):
			refs[body] = _body_ref(data, body)
		var mi := _convert(id, piece, refs[body])
		var path := "%s/%s/%s.scn" % [OUT_DIR if not id in npc_ids else NPC_OUT_DIR, body, id]
		if mi == null or not _save(mi, path):
			failed += 1
			continue
		data.parts[id] = {"body": body, "slot": slot, "name": piece.name, "set": piece.set,
			"class": "base" if piece.set == "base" else "npc_gear" if id in npc_ids else "gear", "colors": "named", "scene": path, "source": piece.glb}
	data._about = String(data._about).split(" Clothing:")[0] + " Clothing: the bare base bodies (class base: the v2 sculpt, tools/blender/gear/base_body_lib.py) and the worn gear refitted to them (class gear: starter sets, the ragged line; class npc_gear: the named NPCs' own garments and accessories, slot accessory: CharacterAppearance.accessories) come from the clothing library (tools/blender/gear/build_clothing.py -> tools/convert_clothing_parts.gd); their materials name their colour roles (colors: named); one neutral body per frame (no shape keys)."
	var f := FileAccess.open(PARTS_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	print("[clothing] %d pieces converted, %d failed -> %s" % [ids.size() - failed, failed, PARTS_JSON])
	quit(1 if failed > 0 else 0)


## The frame's v2 body (body_ref.json) in mesh space: per vertex its position, normal, painted shade, 4 bones (bind
## indices of the skin) and weights; an exact position index and a grid for nearest searches;
## the skin new parts bind with (the body's pack torso part's: every bone of the skeleton).
func _body_ref(data: Dictionary, body: String) -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REF % body))
	var out := {"pts": PackedVector3Array(), "nrm": PackedVector3Array(), "part": PackedStringArray(), "shade": PackedFloat32Array(), "bones": PackedInt32Array(),
		"weights": PackedFloat32Array(), "exact": {}, "grid": {}, "skin": null}
	for id in data.parts:
		var p: Dictionary = data.parts[id]
		if String(p.body) == body and String(p.slot) == "torso" and String(p.get("scene", "")).begins_with(PARTS_DIR):
			out.skin = ((load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D).skin
			break
	var skin: Skin = out.skin
	var bind := {}
	for i in skin.get_bind_count():
		bind[String(skin.get_bind_name(i))] = i
	# the pack bones -> the skeleton's (the same joints: Blender (x, y, z) is the skeleton's (x, z, -y))
	var b := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate()
	var sk := b.get_node("%GeneralSkeleton") as Skeleton3D
	var pack_bind := {}
	for pack: String in raw.bones:
		var h: Array = raw.bones[pack]
		var at := Vector3(h[0], h[2], -h[1])
		var best := ""
		var bd := 0.003
		for i in sk.get_bone_count():
			var d := sk.get_bone_global_rest(i).origin.distance_to(at)
			if d < bd and bind.has(sk.get_bone_name(i)):
				bd = d
				best = sk.get_bone_name(i)
		if best != "":
			pack_bind[pack] = int(bind[best])
	b.free()
	var missing := {}
	for v: Dictionary in raw.verts:
		var i: int = (out.pts as PackedVector3Array).size()
		var p := Vector3(v.p[0], v.p[1], v.p[2]) * 0.01
		out.pts.append(p)
		out.nrm.append(Vector3(v.n[0], v.n[1], v.n[2]))
		out.part.append(String(v.get("part", "")))
		out.shade.append(float(v.s))
		for j in 4:
			if j < v.w.size() and pack_bind.has(String(v.w[j][0])):
				out.bones.append(int(pack_bind[String(v.w[j][0])]))
				out.weights.append(float(v.w[j][1]))
			else:
				if j < v.w.size():
					missing[String(v.w[j][0])] = true
				out.bones.append(0)
				out.weights.append(0.0)
		out.exact[_key(p)] = i
		var c := _cell(p)
		if not out.grid.has(c):
			out.grid[c] = PackedInt32Array()
		out.grid[c].append(i)
		if bool(v.neck):
			out.get_or_add("neck", PackedInt32Array()).append(i)
	if not missing.is_empty():
		push_error("%s: pack bones with no skeleton bone: %s" % [body, missing.keys()])
	_neck_weights(out, body, bind)
	return out


## The skin at the top of the neck tucks inside the faces' neck: it takes the default face's weights there (the
## nearest face vertex's), so the two move together.
func _neck_weights(ref: Dictionary, body: String, bind: Dictionary) -> void:
	var face := CharacterAppearance.default_for(body).head
	var mi := (load(String(CharacterParts.part(face).scene)) as PackedScene).instantiate() as MeshInstance3D
	var fp := PackedVector3Array()
	var fw: Array = []
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var per := bo.size() / v.size()
		for i in v.size():
			var pairs := []
			for j in per:
				if w[i * per + j] > 0.0:
					pairs.append([String(mi.skin.get_bind_name(bo[i * per + j])), w[i * per + j]])
			fp.append(v[i])
			fw.append(pairs)
	mi.free()
	for i: int in ref.get("neck", PackedInt32Array()):
		var p: Vector3 = ref.pts[i]
		var best := 0
		var bd := INF
		for k in fp.size():
			var d := fp[k].distance_squared_to(p)
			if d < bd:
				bd = d
				best = k
		var pairs: Array = fw[best]
		pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
		var total := 0.0
		for j in mini(4, pairs.size()):
			total += float(pairs[j][1])
		for j in 4:
			var ok := j < pairs.size() and bind.has(pairs[j][0])
			ref.bones[i * 4 + j] = int(bind[pairs[j][0]]) if ok else 0
			ref.weights[i * 4 + j] = float(pairs[j][1]) / total if ok and total > 0.0 else 0.0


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
	var head := 0
	for i in skin.get_bind_count():
		if String(skin.get_bind_name(i)) == "Head":
			head = i
	var on_head := String(piece.get("weights_from", "body")) == ""
	var on_arms := String(piece.get("weights_from", "body")) == "upper_arms"
	var rigid := -1                                  # (an accessory's bone: "bone:<Bone>" / "skirt:<Bone>")
	var skirt := String(piece.get("weights_from", "")).begins_with("skirt:")
	if String(piece.get("weights_from", "")).begins_with("bone:") or skirt:
		var want := String(piece.weights_from).get_slice(":", 1)
		for i in skin.get_bind_count():
			if String(skin.get_bind_name(i)) == want:
				rigid = i
		if rigid < 0:
			push_error("%s: no bone %s in the skin" % [id, want])
			scene.free()
			return null
	var arm := {}                                    # (+x: the left side)
	for i in skin.get_bind_count():
		if String(skin.get_bind_name(i)) in ["LeftUpperArm", "RightUpperArm"]:
			arm[String(skin.get_bind_name(i))] = i
	var base := bool(piece.get("base", false))
	var smesh: Mesh = (src[0] as MeshInstance3D).mesh
	var z_top := -INF                                # (a skirt's waistband and hem heights, mesh space: +Z up)
	var z_bot := INF
	for si in smesh.get_surface_count():
		for q: Vector3 in smesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
			z_top = maxf(z_top, q.y * 0.01)
			z_bot = minf(z_bot, q.y * 0.01)
	var mesh := ArrayMesh.new()
	var off := 0                                     # (vertices of the body this piece doesn't sit on: none expected)
	# the flat-shaded GLB splits a corner per face: its smooth normal (all faces there) and one answer per position, so
	# every copy of a corner moves alike (no cracks)
	var smooth_n := {}
	for si in smesh.get_surface_count():
		var arr := smesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in v.size():
			var k := _key(Vector3(v[i].x, -v[i].z, v[i].y) * 0.01)
			smooth_n[k] = (smooth_n.get(k, Vector3.ZERO) as Vector3) + Vector3(n[i].x, -n[i].z, n[i].y)
	# pinned vertices (made from the body's own surface): mesh position -> the body vertex (mesh position) it came from
	var pins := {}
	if String(piece.get("pins", "")) != "":
		for e: Array in JSON.parse_string(FileAccess.get_file_as_string(String(piece.pins))):
			pins[_key(Vector3(e[0], e[1], e[2]) * 0.01)] = _key(Vector3(e[3], e[4], e[5]) * 0.01)
	var cache := {}
	for si in smesh.get_surface_count():
		var arr := smesh.surface_get_arrays(si)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var colors := PackedColorArray()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		verts.resize(v.size())
		norms.resize(v.size())
		colors.resize(v.size())
		bones.resize(v.size() * 4)
		weights.resize(v.size() * 4)
		for i in v.size():
			var p := Vector3(v[i].x, -v[i].z, v[i].y) * 0.01
			var nn := Vector3(n[i].x, -n[i].z, n[i].y)
			verts[i] = p
			norms[i] = nn
			colors[i] = Color.WHITE
			if on_head or (rigid >= 0 and not skirt):
				bones[i * 4] = head if on_head else rigid
				weights[i * 4] = 1.0
				continue
			var pk := _key(p)
			var sn: Vector3 = (smooth_n[pk] as Vector3).normalized()
			var sp := p                         # (where a skirt vertex samples its weights: its grid point)
			if skirt:
				sp = (p / SKIRT_GRID).round() * SKIRT_GRID
				pk = _key(sp)
				sn = Vector3.ZERO
			var pin: Variant = _pin(pins, pk)
			var pinned: Variant = ref.exact.get(pin) if pin != null else null
			if not cache.has(pk):
				var hit: Variant = ref.exact.get(pk)
				cache[pk] = [[int(hit), 1.0]] if hit != null else [[int(pinned), 1.0]] if pinned != null else _nearest(ref, sp, sn, base)
			var mix: Array = cache[pk]
			if mix.is_empty() and skirt:                # (out of reach of the body: rigid on the skirt's bone)
				bones[i * 4] = rigid
				weights[i * 4] = 1.0
				continue
			if mix.is_empty():
				off += 1
				bones[i * 4] = head
				weights[i * 4] = 1.0
				continue
			if mix.size() == 1 and pinned == null:         # (the body's own skin: its painted shading; not on cloth)
				var k: int = mix[0][0]
				colors[i] = Color(ref.shade[k], ref.shade[k], ref.shade[k])
			var acc := {}
			var follow := 1.0
			if skirt:                       # (the waistband on its bone, the hem with the legs)
				follow = SKIRT_FOLLOW * clampf((z_top - p.z) / maxf(z_top - z_bot, 1e-4), 0.0, 1.0)
				acc[rigid] = 1.0 - follow
			for kw: Array in mix:
				var k: int = kw[0]
				var w: float = kw[1] * follow
				for j in 4:
					var bw: float = ref.weights[k * 4 + j]
					if bw > 0.0:
						acc[ref.bones[k * 4 + j]] = float(acc.get(ref.bones[k * 4 + j], 0.0)) + w * bw
			var pairs: Array = []
			for bi in acc:
				pairs.append([bi, acc[bi]])
			pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[1] > y[1])
			var sum := 0.0
			for j in mini(4, pairs.size()):
				sum += float(pairs[j][1])
			for j in 4:
				if j < pairs.size():
					bones[i * 4 + j] = int(pairs[j][0])
					weights[i * 4 + j] = float(pairs[j][1]) / sum
			if on_arms:                     # (rigid on its side's upper arm)
				for j in 4:
					bones[i * 4 + j] = int(arm["LeftUpperArm" if p.x > 0.0 else "RightUpperArm"]) if j == 0 else 0
					weights[i * 4 + j] = 1.0 if j == 0 else 0.0
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = verts
		out[Mesh.ARRAY_NORMAL] = norms
		out[Mesh.ARRAY_COLOR] = colors
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
		out[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		var m := smesh.surface_get_material(si)
		var mat := (m.duplicate() if m else StandardMaterial3D.new()) as Material
		mat.resource_name = m.resource_name if m else "Undersuit"
		mesh.surface_set_material(si, mat)
	scene.free()
	if off > 0:
		push_warning("%s: %d vertices found no body vertex near them (on the Head bone)" % [id, off])
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	mi.skin = skin
	mi.skeleton = NodePath("..")
	return mi


func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 1e6), roundi(p.y * 1e6), roundi(p.z * 1e6))


## The body vertex (key) a garment vertex at `pk` is pinned to, or null: its key or one a micrometre off on any axis
## (the GLB's float positions and the pins' rounded ones can land either side of a rounding step -- missed, a pinned
## vertex fell back to the nearest body vertices facing its way, and an inner layer's face the other thigh's)
func _pin(pins: Dictionary, pk: Vector3i) -> Variant:
	if pins.has(pk):
		return pins[pk]
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				var k := pk + Vector3i(dx, dy, dz)
				if pins.has(k):
					return pins[k]
	return null


func _cell(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


## [[ref vertex, weight], ...]: a base piece's own vertex (the nearest: its position only differs by rounding), else
## the NEAREST body vertices facing the same way as the gear's surface there, on the body part the nearest of them is
## on (inverse distance weights); [] if no body vertex is within reach.
func _nearest(ref: Dictionary, p: Vector3, n: Vector3, base: bool) -> Array:
	var c := _cell(p)
	var pts: PackedVector3Array = ref.pts
	var nrm: PackedVector3Array = ref.nrm
	for reach in [1, 2, 4]:
		var found: Array = []
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					var cell: Variant = ref.grid.get(c + Vector3i(x, y, z))
					if cell == null:
						continue
					for k: int in cell:
						found.append([k, pts[k].distance_to(p)])
		if found.is_empty():
			continue
		found.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		if base or float(found[0][1]) < 2e-6:
			return [[found[0][0], 1.0]]
		var facing := found.filter(func(e: Array) -> bool: return nrm[e[0]].dot(n) > 0.0)
		if facing.size() >= 2:              # (the body part the nearest of them is on: a sleeve follows the arm, not the torso)
			var part: String = ref.part[facing[0][0]]
			var same := facing.filter(func(e: Array) -> bool: return ref.part[e[0]] == part)
			if same.size() >= 2:
				facing = same
		var use: Array = (facing if facing.size() >= 2 else found).slice(0, NEAREST)
		var out: Array = []
		for e: Array in use:
			out.append([e[0], 1.0 / maxf(float(e[1]), 1e-6)])
		return out
	return []


func _save(root: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/") or d.contains("assets/gear/clothing") or d.contains("assets/gear/npc"))
	if err != OK or not outside.is_empty():
		push_error("%s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true
