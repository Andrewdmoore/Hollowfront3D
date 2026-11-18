extends SceneTree
## v7 slim gear: the class starter sets and the six gear families' torso / legs / feet rebuilt the Synty way -- from the
## pack's own outfit pieces as the pack shaped them (tools/v7_build_parts.gd's region cuts of the Scavenger / Soldier /
## Spacesuit / Strider characters, on the frame the pack made them for), recoloured, under the gear's own part ids.
##   godot --headless --path . -s res://tools/v7_slim_gear.gd        (after tools/v7_refit_gear.gd, which it overrides
##                                                                     for these ids)
## Why (docs/V7_SLIM_GEAR.md): the v4 gear refitted to v7 kept a whole copy of the undersuit INSIDE every region piece
## and lifted the garment clear of it (a median 3-3.6 cm, up to 6.5 cm on a torso): a double layer, chests 46-48 x 35-38
## cm against the pack characters' 38-43 x 28-35. A region piece now IS that region of the body: the pack's own cloth
## and skin, nothing under it, no lift. (CharacterBuilder already hides the base region a piece replaces.)
## What stays the family's: its colours (PALETTES: from its old pieces), its pauldrons, gloves, belt and headgear
## (separate slots, unchanged: plates may stand off where the design is a plate). The starter sets are tinted by the
## creator's outfit colours (Cloth_Primary / Cloth_Secondary) and roughed up: patched faces (Patch: cleaner with
## rarity), grime towards the hems, per-face wear.

const OUT_DIR := "res://assets/characters/v7"
const V7_JSON := "res://data/character_parts_v7.json"
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
const SLOTS := ["torso", "legs", "feet"]
## set -> [masculine source outfit, feminine source outfit] (tools/v7_build_parts.gd OUTFITS ids, on their own frame)
const SOURCES := {
	"recruit": ["trooper", "rifleman"],          # Recruit Fatigues (Soldier): the Soldier's fatigues
	"recon": ["scav_jacket", "scav_wrap"],       # Recon Rags (Operator): the Scavengers' jacket / wrap
	"scrubs": ["strider", "scav_vest"],          # Field Scrubs (Corpsman): the long coat / the vest
	"ragged": ["scav_jacket", "scav_vest"],      # Scrap
	"salvager": ["strider", "scav_wrap"],
	"guard": ["rifleman", "rifleman"],           # Frontier Guard
	"cinder": ["scav_jacket", "scav_vest"],      # Cinder Rat
	"kessler": ["vacsuit", "vacsuit"],           # Kessler Containment
	"chitin": ["trooper", "rifleman"],           # Brood-Chitin
}
## The starter sets: tinted by the creator's starter-outfit colours, ragged.
const STARTERS := ["recruit", "recon", "scrubs"]
## Source outfits whose cloth is seen from inside (the Strider's open long coat): built two-sided.
const TWO_SIDED := "strider"
## Ragged look (starters, Scrap, Cinder Rat): faces patched, grime towards the hems.
const RAGGED := ["recruit", "recon", "scrubs", "ragged", "cinder"]
const PATCH_SHARE := 0.07
## The starters' cloth before the creator tints it (their previous pieces' Cloth_Primary / Cloth_Secondary).
const STARTER_CLOTH := {"recruit": ["5c6145", "544c38"], "recon": ["574c40", "8c7f66"], "scrubs": ["bdbdad", "526661"]}
## Family colours (sRGB), from each family's previous pieces: main, second, accent, dark.
const PALETTES := {
	"ragged": ["6b5e4a", "3d382e", "57544f", "2b241c"],
	"salvager": ["7f7052", "613b1f", "4c4a45", "331f12"],
	"guard": ["545e47", "333b2b", "5b6d84", "2b2b26"],
	"cinder": ["521c12", "2b2624", "a8471a", "0f0d0c"],
	"kessler": ["2a2e34", "a8adb2", "b07a2a", "42474d"],
	"chitin": ["452640", "1f121c", "5c3833", "140b12"],
	# (the starters' fixed surfaces: straps, boots, buckles in worn neutrals; their cloth is tinted)
	"recruit": ["4c4f3d", "423324", "57544f", "2b241c"],
	"recon": ["6b543d", "423324", "57544f", "2b241c"],
	"scrubs": ["735c42", "423324", "57544f", "2b241c"],
}
## Which palette colour a source swatch takes, by its area rank on the piece (then by darkness: see _recolour).
const ORDER := {"torso": [0, 1, 2, 3], "legs": [0, 3, 2, 1], "feet": [3, 1, 2, 0]}

var _sk: Skeleton3D


func _initialize() -> void:
	var v7: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(V7_JSON))
	_sk = (load(String(v7.body_types.masculine.scene)) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	var failed := 0
	var made := 0
	for set_id: String in SOURCES:
		for bi in 2:
			var body: String = ["masculine", "feminine"][bi]
			var p: String = body.left(1)
			var src_outfit: String = SOURCES[set_id][bi]
			for slot: String in SLOTS:
				var src_id := "%s_%s_%s" % [p, src_outfit, slot]
				var to := "%s_%s_%s" % [p, set_id, slot]
				var src: Dictionary = v7.parts.get(src_id, {})
				if src.is_empty() or src.has("refit_from") or src.get("fitted", false):
					push_error("[slim] FAIL %s: source %s missing, carried from the other frame or self-fitted" % [to, src_id])
					failed += 1
					continue
				if not v7.parts.has(to):
					push_error("[slim] FAIL %s is not in the library (tools/v7_refit_gear.gd makes the entry)" % to)
					failed += 1
					continue
				var mi := _build(to, String(src.scene), set_id, slot)
				var path := "%s/%s/%s.scn" % [OUT_DIR, body, to]
				if mi == null or not _save(mi, path):
					failed += 1
					continue
				var entry: Dictionary = v7.parts[to]
				entry.scene = path
				entry.colors = "named"
				entry["slim_from"] = src_id
				entry.erase("refit_from")
				made += 1
	var f := FileAccess.open(V7_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(v7, "\t"))
	f.close()
	print("[slim] %d region pieces rebuilt from the pack's outfits, %d failed" % [made, failed])
	quit(1 if failed > 0 else 0)


## One triangle list per source surface: [{p: [3 rest positions], ...arrays per corner}, ...] -> recoloured -> a part.
func _build(pid: String, scene: String, set_id: String, slot: String) -> MeshInstance3D:
	var src := (load(scene) as PackedScene).instantiate() as MeshInstance3D
	var tris := []
	for s in src.mesh.get_surface_count():
		var mat := src.mesh.surface_get_material(s) as StandardMaterial3D
		var name := mat.resource_name if mat else "Pack"
		var arr := src.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var c = arr[Mesh.ARRAY_COLOR]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx = arr[Mesh.ARRAY_INDEX]
		var order: PackedInt32Array = idx if idx != null else PackedInt32Array(range(v.size()))
		var per := bones.size() / maxi(v.size(), 1)
		var lin := name.begins_with("Pack") or name in ["Atlas", "Glass"]
		for t in order.size() / 3:
			var tri := {"src": name, "v": [], "b": [], "w": []}
			for k in 3:
				var i := order[t * 3 + k]
				tri.v.append(v[i])
				tri.b.append(bones.slice(i * per, i * per + per))
				tri.w.append(weights.slice(i * per, i * per + per))
			var vc: Color = (c as PackedColorArray)[order[t * 3]] if c != null else Color.WHITE
			var base: Color = mat.albedo_color if mat else Color.WHITE
			# (back to the swatch, sRGB: fixed surfaces store linear ratios, tinted ones sRGB ratios -- v7_build_parts _write)
			tri.color = Color(base.srgb_to_linear().r * vc.r, base.srgb_to_linear().g * vc.g, base.srgb_to_linear().b * vc.b).linear_to_srgb() \
				if lin else Color(base.r * vc.r, base.g * vc.g, base.b * vc.b)
			var r0: Vector3 = MESH_TO_REST * (tri.v[0] as Vector3)
			var r1: Vector3 = MESH_TO_REST * (tri.v[1] as Vector3)
			var r2: Vector3 = MESH_TO_REST * (tri.v[2] as Vector3)
			tri.mid = (r0 + r1 + r2) / 3.0
			tri.area = (r1 - r0).cross(r2 - r0).length() * 0.5
			tris.append(tri)
	var skin := src.skin
	src.free()
	_recolour(tris, set_id, slot)
	if scene.get_file().contains(TWO_SIDED):
		# (an open coat shows its inside: the pack draws it two-sided, our part shader culls back faces -- reversed twins)
		for i in tris.size():
			var t: Dictionary = tris[i]
			if String(t.role).begins_with("Skin"):
				continue
			var twin := t.duplicate()
			twin.v = [t.v[0], t.v[2], t.v[1]]
			twin.b = [t.b[0], t.b[2], t.b[1]]
			twin.w = [t.w[0], t.w[2], t.w[1]]
			tris.append(twin)
	return _mesh(pid, tris, skin)


## Roles and colours. Skin stays skin; Trim stays the rarity trim (a family's on its accent colour); every other swatch
## takes a palette colour by its area rank (ORDER), the very dark ones (soles, buckles' shadows) the dark one.
## Starters: the two largest swatches become Cloth_Primary / Cloth_Secondary (the creator's tints).
func _recolour(tris: Array, set_id: String, slot: String) -> void:
	var pal := []
	for h: String in PALETTES[set_id]:
		pal.append(Color.html(h))
	var area := {}
	for t: Dictionary in tris:
		if String(t.src).begins_with("Pack"):
			var k := (t.color as Color).to_html(false)
			area[k] = float(area.get(k, 0.0)) + float(t.area)
	var swatches := area.keys()
	swatches.sort_custom(func(a: String, b: String) -> bool: return area[a] > area[b])
	var rank := {}
	for i in swatches.size():
		rank[swatches[i]] = i
	var ragged := set_id in RAGGED
	var starter := set_id in STARTERS
	var lo := INF
	for t: Dictionary in tris:
		lo = minf(lo, (t.mid as Vector3).y)
	for t: Dictionary in tris:
		var src := String(t.src)
		var wear := _wear(t.mid)
		if src.begins_with("Skin"):
			t.role = src
			continue
		if src == "Trim":
			t.role = "Trim"
			if not starter:
				t.color = (pal[2] as Color) * wear
			continue
		var c: Color = t.color
		var r: int = rank.get(c.to_html(false), 99)
		var role := "Pack_" + set_id
		var col: Color
		if c.get_luminance() < 0.06:
			col = pal[3]
		elif starter and r <= 1:
			role = "Cloth_Primary" if r == 0 else "Cloth_Secondary"
			col = Color.html(STARTER_CLOTH[set_id][r])
		elif r < 4:
			col = pal[ORDER[slot][r]]
		else:
			# (the small swatches -- buckles, stitching, pads: the palette colour nearest their lightness, a little of
			# their own lightness kept so detail still reads)
			var best := 0
			for i in 4:
				if absf((pal[i] as Color).get_luminance() - c.get_luminance()) < absf((pal[best] as Color).get_luminance() - c.get_luminance()):
					best = i
			col = (pal[best] as Color).lerp(c, 0.25)
		if ragged:
			# patches on the cloth, grime towards the hem (the lowest 12 cm of the piece, darker towards the edge)
			if (role.begins_with("Cloth") or r <= 1) and _hash01(t.mid, 7) < PATCH_SHARE:
				role = "Patch"
				col = Color(0.44, 0.41, 0.35)
			var up := (t.mid as Vector3).y - lo
			if up < 0.12:
				wear *= lerpf(0.78, 1.0, up / 0.12)
		t.role = role
		t.color = Color(col.r * wear, col.g * wear, col.b * wear)


## A small, steady per-face wear (the same face always gets the same shade).
func _wear(m: Vector3) -> float:
	return 0.92 + 0.1 * _hash01(m, 1)


func _hash01(m: Vector3, salt: int) -> float:
	var h := hash(Vector3i(roundi(m.x * 400.0), roundi(m.y * 400.0), roundi(m.z * 400.0) + salt * 7919))
	return float(absi(h) % 1000) / 1000.0


## Surfaces that keep their vertex colours as made (base colour white; COLOR stored linear).
func _fixed(mat: String) -> bool:
	return mat.begins_with("Pack")


func _mesh(pid: String, tris: Array, skin: Skin) -> MeshInstance3D:
	var groups := {}
	for t: Dictionary in tris:
		if not groups.has(t.role):
			groups[t.role] = []
		groups[t.role].append(t)
	var mesh := ArrayMesh.new()
	var names := groups.keys()
	names.sort()
	for mat: String in names:
		var list: Array = groups[mat]
		var lin := _fixed(mat)
		var base := Color.WHITE
		if not lin:
			base = Color(0, 0, 0)
			for t: Dictionary in list:
				if (t.color as Color).get_luminance() > base.get_luminance():
					base = t.color
		var n := list.size() * 3
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var cols := PackedColorArray()
		var bidx := PackedInt32Array()
		var bw := PackedFloat32Array()
		var per: int = (list[0].b[0] as PackedInt32Array).size()
		verts.resize(n)
		norms.resize(n)
		cols.resize(n)
		for ti in list.size():
			var t: Dictionary = list[ti]
			var c: Color = (t.color as Color).srgb_to_linear() if lin else t.color
			var bl := base.srgb_to_linear() if lin else base
			var vc := Color(minf(c.r / maxf(bl.r, 0.0003), 1.0), minf(c.g / maxf(bl.g, 0.0003), 1.0), minf(c.b / maxf(bl.b, 0.0003), 1.0))
			var a: Vector3 = t.v[0]
			var nrm := ((t.v[2] as Vector3) - a).cross((t.v[1] as Vector3) - a).normalized()
			for k in 3:
				verts[ti * 3 + k] = t.v[k]
				norms[ti * 3 + k] = nrm
				cols[ti * 3 + k] = vc
				bidx.append_array(t.b[k])
				bw.append_array(t.w[k])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_BONES] = bidx
		arr[Mesh.ARRAY_WEIGHTS] = bw
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array(range(n))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
		var m := StandardMaterial3D.new()
		m.resource_name = mat
		m.albedo_color = base
		m.roughness = 0.8
		m.vertex_color_use_as_albedo = true
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = pid
	mi.mesh = mesh
	mi.skin = skin
	mi.skeleton = NodePath("..")
	return mi


func _save(node: Node, path: String) -> bool:
	var ps := PackedScene.new()
	ps.pack(node)
	node.free()
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("[slim] FAIL %s: err %d" % [path, err])
		return false
	return true
