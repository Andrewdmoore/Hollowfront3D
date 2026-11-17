extends SceneTree
## "v7" stage 1: the character creator's part library built from the POLYGON Sci-Fi Worlds characters
## (docs/V7_CREATOR.md). Reads the copies tools/v7_import.gd made (assets/packs/synty/v7_work, ignored) and
## tools/v7_prefabs.py's prefabs.json; writes
##   assets/characters/v7/skeleton.scn            the Synty skeleton alone (bone for bone v6's: plays the v6 clips)
##   assets/characters/v7/<body>/<id>.scn         one skinned MeshInstance3D per part, in v6's part convention
##                                                (mesh space = rest space / 100, +Z up; MESH_TO_REST)
##   data/character_parts_v7.json                 the library (CharacterParts reads it when body_version = "v7")
## Run: godot --headless --path . -s res://tools/v7_build_parts.gd
##
## A BASIC creator library (the creator offers body type, face, hair, facial hair, brows and colours only): the pack's
## extra pieces -- hats, helmets, masks, packs, pauldrons, pouches, the other characters' outfits -- are gear
## candidates (docs/V7_GEAR_FROM_PACK.md), not creator options.
## The pack's characters are WHOLE meshes (one per character, one atlas). The Civilians are cut into the creator's
## regions by the bone each triangle follows most: head (Head / Jaw / Eyes: the face), brows (the Eyebrows bone: their
## own part, so the Brows row and colour work), torso (spine, neck, arms, hands), legs (hips, thighs, shins), feet;
## their torso / legs / feet are the base layer (class "base"). The pack's humans share one head per frame (only
## swatches differ, skin is the creator's), so the face types are that head ("Human") and the suited aliens'
## ("Alien": only their head is used).
## Colours: every triangle takes its atlas swatch (the texel under its UV middle) as vertex colour; its role comes
## from the pack's own masks:
##   skin   the swatches the pack's skin-tone alternates change (Textures/Alts/Skin_Alt: same atlas, other skin)
##   hair   the pack's Hair_Mask;  brows: the Eyebrows bone;  eye: the dark triangles of the Eyes bone (the iris)
##   primary / secondary   the outfit's two most-used other swatches (by area): the starter-outfit colour choice
## and the rest keeps its swatch ("Atlas": fixed). A role surface's base colour is its brightest swatch and the vertex
## colours its swatches relative to it, so untinted it looks exactly as the pack made it.
## Hair and beards: the pack's attachment meshes, rigid on the Head bone as the prefabs hang them (tools/v7_lib.gd
## placement()); every hairstyle on both frames (the head bones sit alike), beards on Frame A.

const V7 := preload("res://tools/v7_lib.gd")
const OUT_DIR := "res://assets/characters/v7"
const SKELETON := OUT_DIR + "/skeleton.scn"
const PARTS_JSON := "res://data/character_parts_v7.json"
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
const HEAD_BONES := ["Head", "Jaw", "Eyes", "Eyebrows"]
const FEET_BONES := ["LeftFoot", "RightFoot", "LeftToes", "RightToes", "Toes_L", "Toes_R"]
const LEG_BONES := ["Hips", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"]
const PREFIX := {"masculine": "m", "feminine": "f"}
const BODY_NAMES := {"masculine": "Frame A", "feminine": "Frame B"}
## The characters the creator uses: prefab -> [outfit (its torso / legs / feet as the base layer), face type]
const BASIC := {"SM_Chr_ScifiWorlds_Male_01": [true, "human"], "SM_Chr_ScifiWorlds_Female_01": [true, "human"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Male_01": [false, "alien"], "SM_Chr_ScifiWorlds_SpaceSuit_Alien_Female_01": [false, "alien"]}
## Head attachments the creator offers: pack mesh -> [slot, name, frames ("" both)]
const HEAD_ATTACH := {
	"Hair_Male_01": ["hair", "Short Swept", ""], "Hair_Male_02": ["hair", "Crew Cut", ""], "Hair_Male_03": ["hair", "Quiff", ""],
	"Hair_Male_04": ["hair", "Side Part", ""], "Hair_Female_01": ["hair", "Long Ponytail", ""], "Hair_Female_02": ["hair", "Bob", ""],
	"Hair_Female_03": ["hair", "Bun", ""], "Hair_Female_04": ["hair", "Long Loose", ""],
	"Beard_01": ["facial_hair", "Full Beard", "masculine"], "Beard_02": ["facial_hair", "Short Beard", "masculine"],
	"Beard_03": ["facial_hair", "Goatee", "masculine"], "Beard_04": ["facial_hair", "Chin Strap", "masculine"],
}

var _sk: Skeleton3D
var _skin := Skin.new()
var _data := {}
var _hair_mask: Image
var _failed := 0


func _initialize() -> void:
	if not ResourceLoader.exists(V7.WORK + "/Characters.fbx") or not FileAccess.file_exists(V7.PREFABS):
		push_error("run tools/v7_prefabs.py and tools/v7_import.gd first")
		quit(1)
		return
	var src := (load(V7.WORK + "/Characters.fbx") as PackedScene).instantiate()
	_sk = src.get_node("%GeneralSkeleton") as Skeleton3D
	for b in _sk.get_bone_count():
		_skin.add_named_bind(_sk.get_bone_name(b), _sk.get_bone_global_rest(b).affine_inverse() * MESH_TO_REST)
	_save_skeleton()
	_hair_mask = V7.image(V7.RAW + "/Textures/Misc/Hair_Mask.png")
	_data = {"_about": "The v7 (POLYGON Sci-Fi Worlds) part library, written by tools/v7_build_parts.gd. Stage 1: the game reads it when hollowfront/characters/body_version = \"v7\" (or HOLLOWFRONT_BODY_VERSION). Gear is not refitted yet (docs/V7_CREATOR.md).",
		"body_types": {}, "extras": {}, "legacy_heads": {}, "outfits": [], "parts": {}, "migrate": {}}
	for body: String in PREFIX:
		_data.body_types[body] = {"display_name": BODY_NAMES[body], "scene": SKELETON, "template": "civilian"}
	var prefabs: Dictionary = V7.prefabs()
	for id: String in BASIC:
		_character(src, id, prefabs.characters[id])
	for name: String in HEAD_ATTACH:
		_head_attachment(name, prefabs)
	for body: String in PREFIX:
		var p: String = PREFIX[body]
		_data.legacy_heads["%s_civilian_head" % p] = {"head": "%s_head_human" % p, "hair": "%s_hair_%s" % [p, "short_swept" if p == "m" else "bob"],
			"brows": "%s_brows_natural_human" % p, "facial_hair": "", "headwear": ""}
	_data.migrate = _migrate_map()
	src.free()
	var f := FileAccess.open(PARTS_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(_data, "\t"))
	f.close()
	_clean_stale()
	var counts := {}
	for id: String in _data.parts:
		var key := "%s/%s/%s" % [_data.parts[id].body, _data.parts[id].slot, _data.parts[id]["class"]]
		counts[key] = int(counts.get(key, 0)) + 1
	var keys := counts.keys()
	keys.sort()
	for k: String in keys:
		print("[v7] %-34s %d" % [k, counts[k]])
	print("[v7] %d parts -> %s, migrate %d, %d failed" % [_data.parts.size(), PARTS_JSON, _data.migrate.size(), _failed])
	quit(1 if _failed > 0 else 0)


func _save_skeleton() -> void:
	var body := Node3D.new()
	body.name = "V7Body"
	var out := _sk.duplicate() as Skeleton3D
	for c in out.get_children():
		out.remove_child(c)
		c.free()
	out.name = "GeneralSkeleton"
	out.set_meta(&"v3_proportions", true)      # (CharacterBuilder leaves the pack's shoulders and head as made)
	body.add_child(out)
	out.owner = body
	out.unique_name_in_owner = true
	_save(body, SKELETON)


# ------------------------------------------------------------------ the characters

## One triangle soup: rest-space corners, bone names + weights per corner, uv middle.
func _triangles(mi: MeshInstance3D) -> Array:
	var out := []
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vs.size()
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
		for t in idx.size() / 3:
			var tri := {"p": [], "w": [], "uv": Vector2.ZERO}
			var tot := {}
			for k in 3:
				var i := idx[t * 3 + k]
				tri.p.append(vs[i])
				var w := {}
				for j in per:
					var wt := ws[i * per + j]
					if wt > 0.0005:
						var nm := mi.skin.get_bind_name(bones[i * per + j])
						w[nm] = float(w.get(nm, 0.0)) + wt
						tot[nm] = float(tot.get(nm, 0.0)) + wt
				tri.w.append(w)
				tri.uv += uv[i] / 3.0
			var best := ""
			for nm: String in tot:
				if best == "" or tot[nm] > tot[best]:
					best = nm
			tri.bone = best
			tri.area = (tri.p[1] - tri.p[0]).cross(tri.p[2] - tri.p[0]).length() * 0.5
			out.append(tri)
	return out


func _region(bone: String) -> String:
	if bone in HEAD_BONES:
		return "head"
	if bone in FEET_BONES:
		return "feet"
	if bone in LEG_BONES:
		return "legs"
	return "torso"


func _character(src: Node, id: String, nodes: Array) -> void:
	var info: Array = V7.CHARACTERS[id]
	var body: String = info[1]
	var p: String = PREFIX[body]
	var mi: MeshInstance3D = null
	for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
		if String(m.name) == String(info[0]):
			mi = m
	if mi == null:
		push_error("[v7] FAIL no mesh %s" % info[0])
		_failed += 1
		return
	var atlas := "01_A"
	for n: Dictionary in nodes:
		if n.skinned:
			atlas = V7.atlas_of(n.materials)
	var img := V7.atlas_image(atlas)
	var alt := V7.atlas_image(atlas, true)
	var tris := _triangles(mi)
	var cloth_area := {}
	for t: Dictionary in tris:
		var c := V7.sample(img, t.uv)
		t.color = c
		var region := _region(t.bone)
		t.region = region
		var role := ""
		if t.bone == "Eyes":
			role = "Eye" if c.get_luminance() < 0.35 else ""
		elif t.bone == "Eyebrows":
			role = "Brow"
			t.region = "brows"
		elif _diff(c, V7.sample(alt, t.uv)) > 0.03:
			role = "Skin"
		elif V7.sample(_hair_mask, t.uv).r > 0.5:
			role = "Hair"
		t.role = role
		if role == "" and region != "head":
			var k := c.to_html(false)
			cloth_area[k] = float(cloth_area.get(k, 0.0)) + float(t.area)
	var ranked := cloth_area.keys()
	ranked.sort_custom(func(x: String, y: String) -> bool: return cloth_area[x] > cloth_area[y])
	for t: Dictionary in tris:
		if t.role == "" and t.region != "head":
			var k: String = (t.color as Color).to_html(false)
			t.role = "Cloth_Primary" if ranked.size() > 0 and k == ranked[0] else "Cloth_Secondary" if ranked.size() > 1 and k == ranked[1] else ""
	var outfit: bool = BASIC[id][0]
	var face: String = BASIC[id][1]
	if outfit:                          # the base layer: the Civilian's own clothes
		for slot in ["torso", "legs", "feet"]:
			_write("%s_civilian_%s" % [p, slot], body, tris.filter(func(t: Dictionary) -> bool: return t.region == slot),
				{"slot": slot, "class": "base", "outfit": "civilian", "set": "base", "name": "Civilian", "colors": "named", "source": id})
	var head_id := "%s_head_%s" % [p, face]
	_write(head_id, body, tris.filter(func(t: Dictionary) -> bool: return t.region == "head"),
		{"slot": "head", "class": "player", "style": face, "name": face.capitalize(), "source": id})
	_write("%s_brows_natural_%s" % [p, face], body, tris.filter(func(t: Dictionary) -> bool: return t.region == "brows"),
		{"slot": "brows", "class": "player", "style": "natural", "name": "Natural", "face": head_id, "source": id})


func _diff(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


# ------------------------------------------------------------------ attachments

## The triangles of an attachment mesh placed in rest space (`xf`), rigid on `bone`, coloured from `atlas`.
func _attach_tris(mesh: Mesh, xf: Transform3D, bone: String, atlas: String, role_all := "") -> Array:
	var img := V7.atlas_image(atlas)
	var out := []
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: Variant = a[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
		for t in idx.size() / 3:
			var tri := {"p": [], "w": [], "uv": Vector2.ZERO, "bone": bone, "area": 0.0}
			for k in 3:
				var i := idx[t * 3 + k]
				tri.p.append(xf * vs[i])
				tri.w.append({bone: 1.0})
				if uv != null:
					tri.uv += (uv as PackedVector2Array)[i] / 3.0
			var c := V7.sample(img, tri.uv)
			tri.color = c
			tri.role = role_all if role_all != "" else ("Hair" if V7.sample(_hair_mask, tri.uv).r > 0.5 else "")
			out.append(tri)
	return out


func _head_attachment(name: String, prefabs: Dictionary) -> void:
	var spec: Array = HEAD_ATTACH[name]
	var m := V7.attachment_mesh("SM_Chr_Attach_%s.fbx" % name)
	if m.is_empty():
		push_error("[v7] FAIL no attachment %s" % name)
		_failed += 1
		return
	# on the Head bone as the prefabs hang them (no offset); its atlas: the prefabs' choice, else 01_A
	var at := V7.placement({"bone": "Head", "pos": {"x": 0, "y": 0, "z": 0}, "rot": {"x": 0, "y": 0, "z": 0, "w": 1}, "scale": {"x": 1, "y": 1, "z": 1}})
	var atlas := "01_A"
	for c: String in prefabs.characters:
		for n: Dictionary in prefabs.characters[c]:
			if String(n.mesh) == "SM_Chr_Attach_%s.fbx" % name and not n.skinned:
				atlas = V7.atlas_of(n.materials)
	var slot: String = spec[0]
	var role := "FacialHair" if slot == "facial_hair" else "Hair"
	var tris := _attach_tris(m[0], (at[1] as Transform3D) * (m[1] as Transform3D), at[0], atlas, role)
	for body: String in PREFIX:
		if spec[2] != "" and spec[2] != body:
			continue
		var style := String(spec[1]).to_lower().replace(",", "").replace(" ", "_")
		var meta := {"slot": slot, "class": "player", "style": style, "name": spec[1], "source": "SM_Chr_Attach_" + name}
		_write("%s_%s_%s" % [PREFIX[body], slot, style], body, tris, meta)


# ------------------------------------------------------------------ writing a part

func _write(pid: String, body: String, tris: Array, meta: Dictionary) -> void:
	if tris.is_empty():
		print("[v7] %s: no triangles (skipped)" % pid)
		return
	var groups := {}                    # material -> [tris]
	for t: Dictionary in tris:
		var mat: String = t.role if t.role != "" else "Atlas"
		if not groups.has(mat):
			groups[mat] = []
		groups[mat].append(t)
	var mesh := ArrayMesh.new()
	var rest_to_mesh := MESH_TO_REST.affine_inverse()
	for mat: String in groups:
		var list: Array = groups[mat]
		var base := Color.WHITE
		if mat != "Atlas":
			base = Color(0, 0, 0)
			for t: Dictionary in list:
				var c: Color = t.color
				if c.get_luminance() > base.get_luminance():
					base = c
		var n := list.size() * 3
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		var bidx := PackedInt32Array()
		var bw := PackedFloat32Array()
		var index := PackedInt32Array()
		verts.resize(n)
		norms.resize(n)
		cols.resize(n)
		bidx.resize(n * 4)
		bw.resize(n * 4)
		index.resize(n)
		for ti in list.size():
			var t: Dictionary = list[ti]
			var c: Color = t.color
			var vc := Color(minf(c.r / maxf(base.r, 0.004), 1.0), minf(c.g / maxf(base.g, 0.004), 1.0), minf(c.b / maxf(base.b, 0.004), 1.0))
			for k in 3:
				var i := ti * 3 + k
				verts[i] = rest_to_mesh * (t.p[k] as Vector3)
				cols[i] = vc
				index[i] = i
				var w: Dictionary = t.w[k]
				var names := w.keys()
				names.sort_custom(func(x: String, y: String) -> bool: return w[x] > w[y])
				var total := 0.0
				for j in mini(4, names.size()):
					total += float(w[names[j]])
				for j in mini(4, names.size()):
					var b := _sk.find_bone(String(names[j]))
					if b < 0:
						push_error("[v7] %s: no bone %s" % [pid, names[j]])
						b = _sk.find_bone("Hips")
					bidx[i * 4 + j] = b
					bw[i * 4 + j] = float(w[names[j]]) / total
			var a := verts[ti * 3]
			var nrm := (verts[ti * 3 + 2] - a).cross(verts[ti * 3 + 1] - a).normalized()
			for k in 3:
				norms[ti * 3 + k] = nrm
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_BONES] = bidx
		arr[Mesh.ARRAY_WEIGHTS] = bw
		arr[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m := StandardMaterial3D.new()
		m.resource_name = mat
		m.albedo_color = base
		m.roughness = 0.8
		m.vertex_color_use_as_albedo = true
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = pid
	mi.mesh = mesh
	mi.skin = _skin
	mi.skeleton = NodePath("..")
	var path := "%s/%s/%s.scn" % [OUT_DIR, body, pid]
	if not _save(mi, path):
		_failed += 1
		return
	var entry := {"body": body, "scene": path}
	entry.merge(meta)
	_data.parts[pid] = entry


func _save(node: Node, path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var ps := PackedScene.new()
	ps.pack(node)
	node.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	var outside := Array(ResourceLoader.get_dependencies(path)).filter(func(d: String) -> bool:
		return d.to_lower().contains("assets/packs") or d.contains(".godot/"))
	if err != OK or not outside.is_empty():
		push_error("[v7] FAIL %s: err %d, outside deps %s" % [path, err, outside])
		return false
	return true


func _clean_stale() -> void:
	for body: String in PREFIX:
		var dir := "%s/%s" % [OUT_DIR, body]
		for file in DirAccess.get_files_at(dir):
			if file.ends_with(".scn") and not _data.parts.has(file.get_basename()):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s" % [dir, file]))
				print("[v7] removed %s (not in the library)" % file)


# ------------------------------------------------------------------ old looks

## Every v4 / v6 part id -> the closest v7 option of its slot ("" where v7 has nothing like it: scars, eyewear, paint,
## piercings, headwear; every brow style -> the pack's Natural brows; every outfit -> the Civilian base layer). Saved characters and the NPC roster keep
## working: CharacterAppearance.from_dict runs every id through CharacterParts.migrated().
func _migrate_map() -> Dictionary:
	var out := {}
	var hair := {"buzz": "crew_cut", "short_crop": "short_swept", "slicked_back": "side_part", "mohawk": "crew_cut",
		"top_knot": "bun", "ponytail": "long_ponytail", "long_tied": "long_ponytail", "braids": "long_loose",
		"dreadlocks": "long_loose", "bob": "bob", "messy": "quiff", "pack_adventurer": "quiff", "pack_beach": "short_swept",
		"pack_casual": "short_swept", "pack_casual2": "short_swept", "pack_punk": "crew_cut", "pack_suit": "side_part",
		"pack_formal": "bun", "pack_scifi": "bob", "pack_soldier": "crew_cut", "pack_worker": "long_ponytail"}
	var beard := {"stubble": "short_beard", "full": "full_beard", "boxed": "short_beard", "goatee": "goatee",
		"mustache": "chin_strap", "mutton_chops": "chin_strap", "braided": "full_beard", "pack_adventurer": "full_beard",
		"pack_punk": "goatee"}
	for f: String in ["res://data/character_parts.json", "res://data/character_parts_v6.json"]:
		if not FileAccess.file_exists(f):
			continue
		var parts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f)).parts
		for id: String in parts:
			if _data.parts.has(id) or out.has(id):
				continue
			var p: Dictionary = parts[id]
			var pre: String = PREFIX.get(String(p.body), "m")
			var style := String(p.get("style", ""))
			var to := ""
			match String(p.slot):
				"head":
					to = "%s_head_human" % pre
				"hair":
					to = "%s_hair_%s" % [pre, hair.get(style, "short_swept" if pre == "m" else "bob")]
				"facial_hair":
					to = "%s_facial_hair_%s" % [pre, beard.get(style, "short_beard")]
				"brows":
					to = "%s_brows_natural_human" % pre
				"torso", "legs", "feet":
					to = "%s_civilian_%s" % [pre, p.slot]
				_:
					to = ""
			if to != "" and not _data.parts.has(to):
				to = ""
			out[id] = to
	return out
