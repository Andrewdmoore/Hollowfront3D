extends SceneTree
## "v7": the part library built from the POLYGON Sci-Fi Worlds characters (docs/V7_CREATOR.md). Reads the copies
## tools/v7_import.gd made (assets/packs/synty/v7_work, ignored) and tools/v7_prefabs.py's prefabs.json; writes
##   assets/characters/v7/skeleton.scn            the Synty skeleton alone (bone for bone v6's: plays the v6 clips)
##   assets/characters/v7/<body>/<id>.scn         one skinned MeshInstance3D per part, in v6's part convention
##                                                (mesh space = rest space / 100, +Z up; MESH_TO_REST)
##   data/character_parts_v7.json                 the library (CharacterParts reads it when body_version = "v7")
## Run: godot --headless --path . -s res://tools/v7_build_parts.gd      then tools/v7_refit_gear.gd (our gear, the
## face details, the pack outfits on the other frame) -- it completes the library and its migrate map.
##
## What it builds:
##  - the BASE LAYER (class "base", ids <p>_base_torso / legs / feet: v4's and v6's ids, so every look and gear refit
##    finds it): the Civilian (Male_01 / Female_01) re-coloured as a plain worn undersuit -- a dull grey-brown top,
##    olive-brown trousers (the jeans' rips closed), dark brown boots; no pattern, no tint (fixed colours, a few
##    percent of per-face wear). Cut by LEVEL as v6's bodies are (JOIN: waist, ankle, with OVERLAP strips the
##    regions share), so the gear refitted from v4 meets it where it met v6.
##  - the FACES: the pack's human head per frame (the players' only face, "Human") and the suited aliens' head
##    (class "npc_only": kept for NPCs from other worlds); brows split out as their own part.
##  - HAIR and BEARDS: the pack's attachments, rigid on the Head bone (every hairstyle on both frames, beards on A).
##  - the PACK OUTFITS (class "npc_only" region parts, outfit records): Scavenger, Soldier, Spacesuit, Strider, the
##    alien Envoy -- torso / legs / feet cut the same way, plus their hands as a glove overlay (slot "hands", lifted
##    off the skin). NPC looks wear them; the gear catalog's pack families (Scavenger, Trooper, Spacer) use them as
##    gear. Each exists on the frame the pack made it for; tools/v7_refit_gear.gd carries it to the other frame.
##  - the PACK'S WORN ATTACHMENTS as gear parts (rigid on their bone, as the prefabs hang them): hats, helmets,
##    masks, goggles, visors (slot "headwear"), the light pauldrons ("shoulders"), pouch sets ("waist").
## Colours: every triangle takes its atlas swatch (the texel under its UV middle) as vertex colour. Roles from the
## pack's own masks: skin (the swatches the pack's skin-tone alternates change), hair (Hair_Mask), brows (the
## Eyebrows bone), eye (the dark triangles of the Eyes bone). Pack pieces (outfits, attachments) are muted for the
## Ashfall palette (DESAT) and one accent swatch becomes "Trim" (the rarity colour when worn as gear: a swatch
## covering 2-25% of the piece, the most saturated); the rest keeps its swatch as made ("Pack_<outfit / piece>": fixed,
## named for the piece, so each gear family keeps a palette of its own). Vertex colours
## are stored linear (relative to the surface's sRGB base colour), as the part shader reads them.

const V7 := preload("res://tools/v7_lib.gd")
const OUT_DIR := "res://assets/characters/v7"
const SKELETON := OUT_DIR + "/skeleton.scn"
const PARTS_JSON := "res://data/character_parts_v7.json"
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
const HEAD_BONES := ["Head", "Jaw", "Eyes", "Eyebrows"]
const PREFIX := {"masculine": "m", "feminine": "f"}
const BODY_NAMES := {"masculine": "Frame A", "feminine": "Frame B"}
## The level cuts between the regions (v6's: tools/blender/build_v6_bodies.py V6 -- the skeletons are the same, so
## gear refitted from v4 ends where it ended on v6), skeleton space, and the strip two neighbours share.
const JOIN := {"masculine": {"waist": 0.955, "ankle": 0.095}, "feminine": {"waist": 0.965, "ankle": 0.095}}
const OVERLAP := 0.008
## The base layer's colours (fixed: the starter outfit colours tint the class starter sets, not this).
const BASE_COLORS := {"Base_Top": Color(0.34, 0.325, 0.29), "Base_Trousers": Color(0.29, 0.27, 0.205),
	"Base_Boots": Color(0.23, 0.18, 0.135), "Base_Sole": Color(0.12, 0.11, 0.10)}
## Pack pieces: how far each swatch is pulled toward its own grey, and darkened (Ashfall: dust, rust, worn kit).
const DESAT := 0.4
const DARKEN := 0.9
## Glove overlays stand at least this far off the base layer's hand.
const GLOVE_LIFT := 0.004
## The faces: prefab -> [face style, class]
const FACES := {"SM_Chr_ScifiWorlds_Male_01": ["human", "player"], "SM_Chr_ScifiWorlds_Female_01": ["human", "player"],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Male_01": ["alien", "npc_only"], "SM_Chr_ScifiWorlds_SpaceSuit_Alien_Female_01": ["alien", "npc_only"]}
## The base layer's source per frame.
const BASE_SOURCE := {"SM_Chr_ScifiWorlds_Male_01": "masculine", "SM_Chr_ScifiWorlds_Female_01": "feminine"}
## The pack outfits: prefab -> [outfit id, display name, gloves?]
const OUTFITS := {
	"SM_Chr_ScifiWorlds_Scavenger_01": ["scav_jacket", "Scav Jacket", true],
	"SM_Chr_ScifiWorlds_Scavenger_02": ["scav_wrap", "Scav Wrap", false],
	"SM_Chr_ScifiWorlds_Scavenger_03": ["scav_vest", "Scav Vest", false],
	"SM_Chr_ScifiWorlds_Soldier_Male_01": ["trooper", "Trooper", true],
	"SM_Chr_ScifiWorlds_Soldier_Male_02": ["rifleman", "Rifleman", true],
	"SM_Chr_ScifiWorlds_Soldier_Female_01": ["rifleman", "Rifleman", true],
	"SM_Chr_ScifiWorlds_SpaceSuit_Male_01": ["vacsuit", "Vac-Suit", true],
	"SM_Chr_ScifiWorlds_SpaceSuit_Female_01": ["vacsuit", "Vac-Suit", true],
	"SM_Chr_ScifiWorlds_SpaceSuit_Male_02": ["vacsuit2", "Vac-Suit Mk II", true],
	"SM_Chr_ScifiWorlds_SpaceSuit_Female_02": ["vacsuit2", "Vac-Suit Mk II", true],
	"SM_Chr_ScifiWorlds_Strider_Male_01": ["strider", "Strider", false],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Male_01": ["envoy", "Envoy", true],
	"SM_Chr_ScifiWorlds_SpaceSuit_Alien_Female_01": ["envoy", "Envoy", true],
}
## Head attachments the creator offers: pack mesh -> [slot, name, frames ("" both)]
const HEAD_ATTACH := {
	"Hair_Male_01": ["hair", "Short Swept", ""], "Hair_Male_02": ["hair", "Crew Cut", ""], "Hair_Male_03": ["hair", "Quiff", ""],
	"Hair_Male_04": ["hair", "Side Part", ""], "Hair_Female_01": ["hair", "Long Ponytail", ""], "Hair_Female_02": ["hair", "Bob", ""],
	"Hair_Female_03": ["hair", "Bun", ""], "Hair_Female_04": ["hair", "Long Loose", ""],
	"Beard_01": ["facial_hair", "Full Beard", "masculine"], "Beard_02": ["facial_hair", "Short Beard", "masculine"],
	"Beard_03": ["facial_hair", "Goatee", "masculine"], "Beard_04": ["facial_hair", "Chin Strap", "masculine"],
}
## Worn attachments as gear parts: our id -> [slot, display name, [pack meshes], prefab whose placement they take ("": on
## the Head, no offset)]. Ids are <p>_<id>.
const GEAR_ATTACH := {
	"wide_brim_hat": ["headwear", "Wide-Brim Hat", ["Hat_01"], ""],
	"trooper_beret": ["headwear", "Trooper Beret", ["Hat_02"], "SM_Chr_ScifiWorlds_Soldier_Male_01"],
	"peaked_cap": ["headwear", "Peaked Cap", ["Hat_03"], ""],
	"flight_cap": ["headwear", "Goggled Flight Cap", ["Hat_04"], "SM_Chr_ScifiWorlds_Scavenger_01"],
	"combat_helmet": ["headwear", "Combat Helmet", ["Helmet_01"], "SM_Chr_ScifiWorlds_Soldier_Male_02"],
	"pilot_helmet": ["headwear", "Pilot Helmet", ["Helmet_02"], ""],
	"headset_helmet": ["headwear", "Headset Helmet", ["Helmet_03"], "SM_Chr_ScifiWorlds_Scavenger_03"],
	"visor_helmet": ["headwear", "Visor Helmet", ["Helmet_04"], ""],
	"heavy_helmet": ["headwear", "Heavy Helmet", ["Helmet_05"], ""],
	"vac_helm": ["headwear", "Vac-Helm", ["Helmet_Space_01"], "SM_Chr_ScifiWorlds_SpaceSuit_Male_01"],
	"balaclava": ["headwear", "Balaclava", ["Head_Mask_01"], "SM_Chr_ScifiWorlds_Soldier_Male_01"],
	"filter_mask": ["headwear", "Filter Face Mask", ["Head_Mask_02"], "SM_Chr_ScifiWorlds_SpaceSuit_Male_02"],
	"gas_mask": ["headwear", "Thin Gas Mask", ["GasMask_Thin_01"], "SM_Chr_ScifiWorlds_Strider_Male_01"],
	"strap_goggles": ["headwear", "Strap Goggles", ["Goggles_Strap_01"], "SM_Chr_ScifiWorlds_Soldier_Male_01"],
	"visor_1": ["headwear", "Tactical Visor VR-01", ["VR_01"], ""],
	"visor_2": ["headwear", "Tactical Visor VR-02", ["VR_02"], ""],
	"visor_3": ["headwear", "Tactical Visor VR-03", ["VR_03"], ""],
	"visor_4": ["headwear", "Tactical Visor VR-04", ["VR_04"], ""],
	"visor_5": ["headwear", "Tactical Visor VR-05", ["VR_05"], ""],
	"galley_toque": ["headwear", "Galley Toque", ["Chef_Hat_01"], ""],      # (its prefab is a big-rig alien's: on our Head bone, no offset)
	"light_pauldrons": ["shoulders", "Light Pauldrons", ["Shoulder_Small_L_01", "Shoulder_Small_R_01"], "SM_Chr_ScifiWorlds_Soldier_Male_02"],
	"rifleman_pouches": ["waist", "Rifleman Pouches", ["Pouch_03", "Pouch_04"], "SM_Chr_ScifiWorlds_Soldier_Male_02"],
	"trooper_kit": ["waist", "Trooper Kit Belt", ["Pouch_02", "Pouch_01", "Grenade_Smoke_01"], "SM_Chr_ScifiWorlds_Soldier_Male_01"],
	"repair_pouch": ["waist", "Repair Pouch", ["Pouch_Repair_01"], "SM_Chr_ScifiWorlds_Scavenger_01"],
	"hip_pouch": ["waist", "Hip Pouch", ["Pouch_06"], "SM_Chr_ScifiWorlds_Soldier_Female_01"],
}

## What a pack headwear piece hides when an NPC look wears it (CharacterBuilder: "hair" shows the crew cut under it
## when HAIR_UNDER; gear items say their own hides in the catalog).
const HEAD_HIDES := {"wide_brim_hat": ["hair"], "trooper_beret": [], "peaked_cap": ["hair"], "flight_cap": ["hair"],
	"combat_helmet": ["hair"], "pilot_helmet": ["hair"], "headset_helmet": ["hair"], "visor_helmet": ["hair", "face"],
	"heavy_helmet": ["hair", "face"], "vac_helm": ["hair", "face"],
	"balaclava": ["hair", "facial_hair"], "filter_mask": ["facial_hair"], "gas_mask": ["facial_hair"], "galley_toque": ["hair"]}
const HAIR_UNDER := ["wide_brim_hat", "peaked_cap", "flight_cap", "combat_helmet", "pilot_helmet", "headset_helmet", "galley_toque"]

var _sk: Skeleton3D
var _skin := Skin.new()
var _base_hands := {}           # body -> TriangleMesh of the base layer's hands (gloves are fitted over them)
var _base_neck := {}            # body -> the Civilian's neck skin triangles (a pack torso without its own gets them)
var _base_pts := {}             # body -> [[rest position, weights], ...] of the base layer's torso and legs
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
	_data = {"_about": "The v7 (POLYGON Sci-Fi Worlds) part library: tools/v7_build_parts.gd (base layer, faces, hair, the pack's outfits and worn attachments), then tools/v7_refit_gear.gd (our gear, starter sets, NPC garments and face details carried over from v4; pack outfits on the other frame; migrate). The game reads it when hollowfront/characters/body_version = \"v7\" (docs/V7_CREATOR.md).",
		"body_types": {}, "extras": {}, "legacy_heads": {}, "outfits": [], "parts": {}, "migrate": {}}
	for body: String in PREFIX:
		_data.body_types[body] = {"display_name": BODY_NAMES[body], "scene": SKELETON, "template": "base"}
	var prefabs: Dictionary = V7.prefabs()
	for id: String in V7.CHARACTERS:
		_character(src, id, prefabs.characters[id])
	for name: String in HEAD_ATTACH:
		_head_attachment(name, prefabs)
	for gid: String in GEAR_ATTACH:
		_gear_attachment(gid, prefabs)
	_field_pack(prefabs)
	for body: String in PREFIX:
		var p: String = PREFIX[body]
		_data.legacy_heads["%s_base_head" % p] = {"head": "%s_head_human" % p, "hair": "%s_hair_%s" % [p, "short_swept" if p == "m" else "bob"],
			"brows": "%s_brows_natural_human" % p, "facial_hair": "", "headwear": ""}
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
	print("[v7] %d parts -> %s, %d outfits, %d failed" % [_data.parts.size(), PARTS_JSON, _data.outfits.size(), _failed])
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

## One triangle soup: rest-space corners, bone names + weights per corner, uv middle, the bone it follows most.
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
			for k in 3:
				var i := idx[t * 3 + k]
				tri.p.append(vs[i])
				var w := {}
				for j in per:
					var wt := ws[i * per + j]
					if wt > 0.0005:
						var nm := mi.skin.get_bind_name(bones[i * per + j])
						w[nm] = float(w.get(nm, 0.0)) + wt
				tri.w.append(w)
				tri.uv += uv[i] / 3.0
			_finish_tri(tri)
			out.append(tri)
	return out


## The triangle's bone (the one its corners follow most), area and centre.
func _finish_tri(tri: Dictionary) -> void:
	var tot := {}
	for w: Dictionary in tri.w:
		for nm: String in w:
			tot[nm] = float(tot.get(nm, 0.0)) + float(w[nm])
	var best := ""
	for nm: String in tot:
		if best == "" or tot[nm] > tot[best]:
			best = nm
	tri.bone = best
	tri.area = ((tri.p[1] as Vector3) - tri.p[0]).cross((tri.p[2] as Vector3) - tri.p[0]).length() * 0.5
	tri.mid = ((tri.p[0] as Vector3) + tri.p[1] + tri.p[2]) / 3.0


## `tris` with every triangle that crosses the level y = `level` split there (the pieces keep the triangle's swatch).
func _split(tris: Array, level: float) -> Array:
	var out := []
	for t: Dictionary in tris:
		var ps: Array = t.p
		var above := 0
		for p: Vector3 in ps:
			if p.y > level:
				above += 1
		if above == 0 or above == 3 or t.bone in HEAD_BONES:
			out.append(t)
			continue
		var up := []                                 # polygon corners: [position, weights]
		var down := []
		for k in 3:
			var a: Vector3 = ps[k]
			var b: Vector3 = ps[(k + 1) % 3]
			var wa: Dictionary = t.w[k]
			var wb: Dictionary = t.w[(k + 1) % 3]
			(up if a.y > level else down).append([a, wa])
			if (a.y > level) != (b.y > level):
				var f := (level - a.y) / (b.y - a.y)
				var c := [a.lerp(b, f), _lerp_w(wa, wb, f)]
				up.append(c)
				down.append(c)
		for poly: Array in [up, down]:
			for k in range(1, poly.size() - 1):
				var n := {"p": [poly[0][0], poly[k][0], poly[k + 1][0]], "w": [poly[0][1], poly[k][1], poly[k + 1][1]], "uv": t.uv}
				for key in ["color", "role", "skin"]:
					if t.has(key):
						n[key] = t[key]
				_finish_tri(n)
				if n.area > 1e-9:
					out.append(n)
	return out


func _lerp_w(a: Dictionary, b: Dictionary, f: float) -> Dictionary:
	var out := {}
	for k: String in a:
		out[k] = float(a[k]) * (1.0 - f)
	for k: String in b:
		out[k] = float(out.get(k, 0.0)) + float(b[k]) * f
	return out


## The regions a triangle belongs to (by level, as v6's bodies: the head by bone; the strips just over the waist and
## the ankle belong to both neighbours).
func _regions(t: Dictionary, body: String) -> Array:
	if t.bone in HEAD_BONES:
		return ["brows"] if t.bone == "Eyebrows" else ["head"]
	var y: float = (t.mid as Vector3).y
	var j: Dictionary = JOIN[body]
	if y < float(j.ankle):
		return ["feet"]
	if y < float(j.ankle) + OVERLAP:
		return ["legs", "feet"]
	if y < float(j.waist):
		return ["legs"]
	if y < float(j.waist) + OVERLAP:
		return ["torso", "legs"]
	return ["torso"]


func _is_hand(bone: String) -> bool:
	for k in ["Hand", "Thumb", "Index", "Middle", "Ring", "Little"]:
		if bone.contains(k):
			return true
	return false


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
	for t: Dictionary in tris:
		var c := V7.sample(img, t.uv)
		t.color = c
		t.skin = _diff(c, V7.sample(alt, t.uv)) > 0.03
		var role := ""
		if t.bone == "Eyes":
			role = "Eye" if c.get_luminance() < 0.35 else ""
		elif t.bone == "Eyebrows":
			role = "Brow"
		elif t.skin:
			role = "Skin"
		elif V7.sample(_hair_mask, t.uv).r > 0.5:
			role = "Hair"
		t.role = role
	var j: Dictionary = JOIN[body]
	for level: float in [float(j.ankle), float(j.ankle) + OVERLAP, float(j.waist), float(j.waist) + OVERLAP]:
		tris = _split(tris, level)
	var by_region := {"head": [], "brows": [], "torso": [], "legs": [], "feet": []}
	for t: Dictionary in tris:
		for r: String in _regions(t, body):
			by_region[r].append(t)
	if FACES.has(id):
		var face: String = FACES[id][0]
		var cls: String = FACES[id][1]
		var head_id := "%s_head_%s" % [p, face]
		_write(head_id, body, by_region.head, {"slot": "head", "class": cls, "style": face, "name": face.capitalize(), "source": id})
		_write("%s_brows_natural_%s" % [p, face], body, by_region.brows,
			{"slot": "brows", "class": cls, "style": "natural", "name": "Natural", "face": head_id, "source": id})
	if BASE_SOURCE.has(id):
		_base_layer(body, by_region)
		var hf := PackedVector3Array()
		for t: Dictionary in by_region.torso:
			if _is_hand(String(t.bone)) or String(t.bone).ends_with("LowerArm"):
				for q: Vector3 in t.p:
					hf.append(q)
		_base_hands[body] = TriangleMesh.new()
		(_base_hands[body] as TriangleMesh).create_from_faces(hf)
		_base_neck[body] = by_region.torso.filter(func(t: Dictionary) -> bool: return t.get("skin", false) and String(t.bone) in ["Neck", "UpperChest"])
	if OUTFITS.has(id):
		_outfit(id, body, by_region)


func _diff(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


## A small, steady per-face wear (the same face always gets the same shade).
func _wear(t: Dictionary) -> float:
	var m: Vector3 = t.mid
	var h := hash(Vector3i(roundi(m.x * 400.0), roundi(m.y * 400.0), roundi(m.z * 400.0)))
	return 0.93 + 0.1 * float(h % 1000) / 1000.0


## The base layer: the Civilian's torso / legs / feet in the undersuit's fixed colours (skin stays skin, except the
## jeans' rips: closed).
func _base_layer(body: String, by_region: Dictionary) -> void:
	var p: String = PREFIX[body]
	var pts := []
	for slot: String in ["torso", "legs"]:
		for t: Dictionary in by_region[slot]:
			for k in 3:
				pts.append([t.p[k], t.w[k]])
	_base_pts[body] = pts
	for slot: String in ["torso", "legs", "feet"]:
		var out := []
		for t0: Dictionary in by_region[slot]:
			var t := t0.duplicate()
			var origin: String = _regions(t, body)[0]          # (a shared strip keeps the colour of the region it is from)
			if t.skin and slot == "torso" and origin == "torso":
				t.role = "Skin"
				out.append(t)
				continue
			var name := "Base_Top" if origin == "torso" else "Base_Trousers" if origin == "legs" else \
				("Base_Sole" if (t.color as Color).get_luminance() < 0.2 or (t.mid as Vector3).y < 0.02 else "Base_Boots")
			t.role = name
			t.color = (BASE_COLORS[name] as Color) * _wear(t)
			t.color.a = 1.0
			out.append(t)
		if slot == "torso" and body == "feminine":      # (only Frame B's sleeves leave the slit; Frame A's close)
			out.append_array(_wrist_plugs(by_region.torso))
		_write("%s_base_%s" % [p, slot], body, out, {"slot": slot, "class": "base", "outfit": "base", "set": "base",
			"name": "Undersuit" if slot != "feet" else "Worn Boots", "colors": "named", "source": "SM_Chr_ScifiWorlds_" + ("Male_01" if p == "m" else "Female_01")})


## Skin tubes closing Frame B's wrists: the Civilian's sleeves end short of its hands on some sides (a ray across the wrist met
## nothing: a slit to see through). A tube round the forearm axis, from 5 cm before the wrist joint to 1.2 cm past it,
## at 70% of the narrowest surface there (it shows only through the slit), riding LowerArm -> Hand.
func _wrist_plugs(torso: Array) -> Array:
	var faces := PackedVector3Array()
	var skin_col := Color(1, 0.86, 0.74)
	for t: Dictionary in torso:
		for q: Vector3 in t.p:
			faces.append(q)
		if t.get("skin", false) and _is_hand(String(t.bone)):
			skin_col = t.color
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	var out := []
	const SEG := 12
	var rings := [-0.05, -0.03, -0.012, 0.0, 0.012]
	for side in ["Left", "Right"]:
		var la := _sk.get_bone_global_rest(_sk.find_bone(side + "LowerArm")).origin
		var h := _sk.get_bone_global_rest(_sk.find_bone(side + "Hand")).origin
		var u := (h - la).normalized()
		var e1 := (Vector3.UP - u * Vector3.UP.dot(u)).normalized()
		var e2 := u.cross(e1)
		var r := INF
		for st: float in rings:
			for k in SEG:
				var d := e1 * cos(TAU * k / SEG) + e2 * sin(TAU * k / SEG)
				var hit := tm.intersect_ray(h + u * st, d)
				if not hit.is_empty() and (hit.position as Vector3).distance_to(h + u * st) < 0.08:
					r = minf(r, (hit.position as Vector3).distance_to(h + u * st))
		r = 0.025 if r == INF else r * 0.7            # (well inside: a glove's cuff clears it easily)
		var pts := []
		for st: float in rings:
			var ring := []
			for k in SEG:
				ring.append(h + u * st + (e1 * cos(TAU * k / SEG) + e2 * sin(TAU * k / SEG)) * r)
			pts.append(ring)
		for i in rings.size() - 1:
			var w0 := _wrist_w(side, rings[i])
			var w1 := _wrist_w(side, rings[i + 1])
			for k in SEG:
				var a: Vector3 = pts[i][k]
				var b: Vector3 = pts[i][(k + 1) % SEG]
				var c: Vector3 = pts[i + 1][(k + 1) % SEG]
				var d: Vector3 = pts[i + 1][k]
				for tri: Array in [[a, b, c, w0, w0, w1], [a, c, d, w0, w1, w1]]:
					var ps := [tri[0], tri[1], tri[2]]
					var ws := [tri[3], tri[4], tri[5]]
					var mid: Vector3 = (ps[0] + ps[1] + ps[2]) / 3.0
					var axis_pt := Geometry3D.get_closest_point_to_segment_uncapped(mid, la, h)
					if ((ps[2] as Vector3) - ps[0]).cross((ps[1] as Vector3) - ps[0]).dot(mid - axis_pt) < 0.0:
						ps = [ps[0], ps[2], ps[1]]
						ws = [ws[0], ws[2], ws[1]]
					# ("Skin_Plug": skin to the builder; the gear refit doesn't measure cloth against it)
					var t := {"p": ps, "w": ws, "uv": Vector2.ZERO, "color": skin_col, "role": "Skin_Plug", "skin": true}
					_finish_tri(t)
					out.append(t)
	return out


func _wrist_w(side: String, st: float) -> Dictionary:
	var f := clampf((st + 0.03) / 0.04, 0.0, 1.0)
	return {side + "LowerArm": 1.0 - f, side + "Hand": f} if f > 0.0 and f < 1.0 else ({side + "Hand": 1.0} if f >= 1.0 else {side + "LowerArm": 1.0})


## A swatch muted for the Ashfall palette.
func _mute(c: Color) -> Color:
	var g := c.get_luminance()
	var m := Color(lerpf(c.r, g, DESAT), lerpf(c.g, g, DESAT), lerpf(c.b, g, DESAT)) * DARKEN
	m.a = 1.0
	return m


## Pack-piece roles: skin stays Skin; one accent swatch (2-25% of the piece's cloth, the most saturated) becomes Trim;
## the rest is "Pack" (fixed). Every non-skin swatch is muted.
func _pack_roles(tris: Array, tag: String) -> void:
	var area := {}
	var total := 0.0
	var col := {}
	for t: Dictionary in tris:
		if t.get("role", "") == "Skin":
			continue
		var k := (t.color as Color).to_html(false)
		area[k] = float(area.get(k, 0.0)) + float(t.area)
		total += float(t.area)
		col[k] = t.color
	var trim := ""
	var best := -1.0
	for k: String in area:
		var share := float(area[k]) / maxf(total, 1e-9)
		var c: Color = col[k]
		if share >= 0.02 and share <= 0.25 and c.s > best and c.get_luminance() > 0.12:
			best = c.s
			trim = k
	for t: Dictionary in tris:
		if t.get("role", "") == "Skin":
			continue
		var k := (t.color as Color).to_html(false)
		t.role = "Trim" if k == trim else "Pack_" + tag
		t.color = _mute(t.color)


## A pack outfit: its torso / legs / feet (class "npc_only", an outfit record) and its hands as a glove overlay.
func _outfit(id: String, body: String, by_region: Dictionary) -> void:
	var spec: Array = OUTFITS[id]
	var oid: String = spec[0]
	var p: String = PREFIX[body]
	var ids := []
	for slot: String in ["torso", "legs", "feet"]:
		var list := []
		for t0: Dictionary in by_region[slot]:
			var t := t0.duplicate()
			if t.role != "Skin":
				t.role = ""
			list.append(t)
		_pack_roles(list, oid)
		if slot == "torso" and _base_neck.has(body):
			# the shared human head meets the Civilian's neck: where the pack's collar left it out (the soldiers', the
			# spacesuits': a gap at the nape) the Civilian's neck skin goes in, under the collar (same mesh: a face the
			# pack kept is not doubled)
			var have := {}
			for t: Dictionary in list:
				have[_key(t.mid)] = true
			for t0: Dictionary in _base_neck[body]:
				if not have.has(_key(t0.mid)):
					var t := t0.duplicate()
					t.role = "Skin"
					list.append(t)
		var pid := "%s_%s_%s" % [p, oid, slot]
		_write(pid, body, list, {"slot": slot, "class": "npc_only", "outfit": oid, "name": "%s %s" % [spec[1], slot.capitalize()],
			"colors": "named", "source": id, "pack_outfit": true})
		if _data.parts.has(pid):
			ids.append(pid)
	if spec[2]:
		var hands := []
		for t0: Dictionary in by_region.torso:
			if _is_hand(String(t0.bone)) and t0.role != "Skin":
				hands.append(t0.duplicate())
		if not hands.is_empty():
			_pack_roles(hands, oid)
			_lift(hands, 0.002)                     # (the same mesh as the base hand: off it first, then clear of it)
			_fit_glove(hands, body)
			var hid := "%s_%s_hands" % [p, oid]
			# (the alien Envoy's gloves are NPC-only: no gear item wears them)
			_write(hid, body, hands, {"slot": "hands", "class": "npc_only" if oid == "envoy" else "gear", "outfit": oid, "name": "%s Gloves" % spec[1],
				"colors": "named", "source": id, "pack_outfit": true})
	_data.outfits.append({"body": body, "class": "npc_only", "outfit": oid, "parts": ids, "source": id,
		"reason": "POLYGON Sci-Fi Worlds outfit: NPC looks, and the pack gear families' pieces"})


## A glove over the base layer's hand: every corner at least GLOVE_LIFT outside the base hand's skin, seen from the
## bone it follows (the pack characters' hands are no bigger than the Civilian's, some smaller: a plain lift left the
## undersuit's knuckles through the glove). Corners already clear stay.
func _fit_glove(tris: Array, body: String) -> void:
	var tm: TriangleMesh = _base_hands[body]
	var fitted := {}
	for t: Dictionary in tris:
		var moved := []
		for k in 3:
			var p: Vector3 = t.p[k]
			var key := _key(p)
			if not fitted.has(key):
				fitted[key] = _clear_hand(tm, p, t.w[k])
			moved.append(fitted[key])
		t.p = moved
		_finish_tri(t)


func _clear_hand(tm: TriangleMesh, p: Vector3, w: Dictionary) -> Vector3:
	var bone := ""
	for nm: String in w:
		if bone == "" or float(w[nm]) > float(w[bone]):
			bone = nm
	var b := _sk.find_bone(bone)
	if b < 0:
		return p
	var a := _sk.get_bone_global_rest(b).origin
	var kids := Array(_sk.get_bone_children(b))
	# (the hand's axis runs to the middle finger -- the mitten -- not to its first child, the thumb)
	kids.sort_custom(func(x: int, y: int) -> bool: return _sk.get_bone_name(x).contains("Middle") and not _sk.get_bone_name(y).contains("Middle"))
	var pa := _sk.get_bone_global_rest(_sk.get_bone_parent(b)).origin
	var e := _sk.get_bone_global_rest(kids[0]).origin if not kids.is_empty() else a + (a - pa) * 0.8
	# (from the nearer of the bone's segment and its parent's: a cuff up the forearm is measured square to it)
	var c := Geometry3D.get_closest_point_to_segment(p, a, e)
	var c2 := Geometry3D.get_closest_point_to_segment(p, pa, a)
	if p.distance_to(c2) < p.distance_to(c):
		c = c2
	var r := p.distance_to(c)
	if r < 1e-4:
		return p
	var d := (p - c) / r
	var hit := tm.intersect_ray(c, d)
	if hit.is_empty():
		return p
	var skin := c.distance_to(hit.position)
	for i in 4:                                          # (the outermost skin that way)
		var more := tm.intersect_ray((hit.position as Vector3) + d * 0.0005, d)
		if more.is_empty() or c.distance_to(more.position) > skin + 0.03:   # (past Frame B's wrist plug to its arm)
			break
		hit = more
		skin = c.distance_to(hit.position)
	return c + d * maxf(r, skin + GLOVE_LIFT) if skin < 0.08 else p


## Moves every corner `d` out along the mean normal of the faces round its position (a shell over what it was cut
## from). Outward is away from the bones the faces follow (the pack's winding is not relied on).
func _lift(tris: Array, d: float) -> void:
	var normals := {}
	var sign := 0.0
	for t: Dictionary in tris:
		var n: Vector3 = ((t.p[2] as Vector3) - t.p[0]).cross((t.p[1] as Vector3) - t.p[0])
		var b := _sk.find_bone(String(t.bone))
		if b >= 0:
			sign += n.dot((t.mid as Vector3) - _sk.get_bone_global_rest(b).origin)
		for p: Vector3 in t.p:
			var k := _key(p)
			normals[k] = (normals.get(k, Vector3.ZERO) as Vector3) + n
	var s := 1.0 if sign >= 0.0 else -1.0
	for t: Dictionary in tris:
		var moved := []
		for p: Vector3 in t.p:
			moved.append(p + (normals[_key(p)] as Vector3).normalized() * d * s)
		t.p = moved
		_finish_tri(t)


func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))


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
			_finish_tri(tri)
			tri.bone = bone
			out.append(tri)
	return out


## The prefab node that hangs `mesh` (a pack attachment's fbx name) in `prefab`, or {} (on the Head, no offset).
func _prefab_node(prefabs: Dictionary, prefab: String, mesh: String) -> Dictionary:
	for n: Dictionary in prefabs.characters.get(prefab, []):
		if String(n.mesh) == mesh and not n.skinned and V7.BONES.has(String(n.get("bone", ""))):
			return n
	return {}


func _atlas_for(prefabs: Dictionary, mesh: String) -> String:
	for c: String in prefabs.characters:
		for n: Dictionary in prefabs.characters[c]:
			if String(n.mesh) == mesh and not n.skinned and not (n.materials as Array).has("Glass_01.mat"):
				return V7.atlas_of(n.materials)
	return "01_A"


const ON_HEAD := {"bone": "Head", "pos": {"x": 0, "y": 0, "z": 0}, "rot": {"x": 0, "y": 0, "z": 0, "w": 1}, "scale": {"x": 1, "y": 1, "z": 1}}


func _head_attachment(name: String, prefabs: Dictionary) -> void:
	var spec: Array = HEAD_ATTACH[name]
	var m := V7.attachment_mesh("SM_Chr_Attach_%s.fbx" % name)
	if m.is_empty():
		push_error("[v7] FAIL no attachment %s" % name)
		_failed += 1
		return
	var at := V7.placement(ON_HEAD)
	var atlas := _atlas_for(prefabs, "SM_Chr_Attach_%s.fbx" % name)
	var slot: String = spec[0]
	var role := "FacialHair" if slot == "facial_hair" else "Hair"
	var tris := _attach_tris(m[0], (at[1] as Transform3D) * (m[1] as Transform3D), at[0], atlas, role)
	for body: String in PREFIX:
		if spec[2] != "" and spec[2] != body:
			continue
		var style := String(spec[1]).to_lower().replace(",", "").replace(" ", "_")
		var meta := {"slot": slot, "class": "player", "style": style, "name": spec[1], "source": "SM_Chr_Attach_" + name}
		if style == "crew_cut":
			meta["under_style"] = "buzz"           # (the hair a hat with hair_under "buzz" shows: CharacterGear)
		_write("%s_%s_%s" % [PREFIX[body], slot, style], body, tris, meta)


## A worn attachment set as a gear part on both frames (class "npc_only": NPC looks may wear them; gear items name
## them). Space helmets' glass (a second mesh in the fbx) comes along as "Glass".
func _gear_attachment(gid: String, prefabs: Dictionary) -> void:
	var spec: Array = GEAR_ATTACH[gid]
	var tris := []
	for name: String in spec[2]:
		var fbx := "SM_Chr_Attach_%s.fbx" % name
		var meshes := V7.attachment_meshes(fbx)
		if meshes.is_empty():
			push_error("[v7] FAIL no attachment %s" % name)
			_failed += 1
			return
		var node := _prefab_node(prefabs, String(spec[3]), fbx) if String(spec[3]) != "" else {}
		var at := V7.placement(node if not node.is_empty() else ON_HEAD)
		var atlas := _atlas_for(prefabs, fbx)
		var piece := []
		var glass := []
		for mm: Array in meshes:
			var list := _attach_tris(mm[0], (at[1] as Transform3D) * (mm[1] as Transform3D), at[0], atlas, "-")
			if String(mm[2]).to_lower().contains("glass"):
				glass.append_array(list)
			else:
				piece.append_array(list)
		for t: Dictionary in piece:
			t.role = ""
		for t: Dictionary in glass:
			t.role = "Glass"
			t.color = Color(0.16, 0.22, 0.25)
		tris.append_array(piece)
		tris.append_array(glass)
	var cloth := tris.filter(func(t: Dictionary) -> bool: return t.role != "Glass")
	_pack_roles(cloth, gid)
	for body: String in PREFIX:
		var meta := {"slot": spec[0], "class": "npc_only", "style": gid, "name": spec[1], "colors": "named",
			"source": ", ".join(spec[2]), "pack_gear": true}
		if HEAD_HIDES.has(gid) and not (HEAD_HIDES[gid] as Array).is_empty():
			meta["hides"] = HEAD_HIDES[gid]
		if gid in HAIR_UNDER:
			meta["hair_under"] = "%s_hair_crew_cut" % PREFIX[body]
		_write("%s_%s" % [PREFIX[body], gid], body, _skinned_like_body(tris, body) if spec[0] != "headwear" else tris, meta)


## The Field Pack item's back part on v7 (v4's was the Adventurer outfit's pack; the migrate map sends it here): the
## pack's Backpack_Cloth_01, which no prefab places -- set against the base layer's back at chest height (its front
## 1 cm behind the cloth, its top 12 cm over the UpperChest joint), rigid on UpperChest. Frame A only, as v4's.
func _field_pack(prefabs: Dictionary) -> void:
	var meshes := V7.attachment_meshes("SM_Chr_Attach_Backpack_Cloth_01.fbx")
	if meshes.is_empty():
		push_error("[v7] FAIL no Backpack_Cloth_01")
		_failed += 1
		return
	var body := "masculine"
	var torso := (load("%s/%s/m_base_torso.scn" % [OUT_DIR, body]) as PackedScene).instantiate() as MeshInstance3D
	var chest := _sk.get_bone_global_rest(_sk.find_bone("UpperChest")).origin
	var tf := PackedVector3Array()
	for si in torso.mesh.get_surface_count():
		var arr := torso.mesh.surface_get_arrays(si)
		var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ii: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for k in ii:
			tf.append(MESH_TO_REST * vv[k])
	torso.free()
	var torso_tm := TriangleMesh.new()
	torso_tm.create_from_faces(tf)
	var pf := PackedVector3Array()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for mm: Array in meshes:
		for v: Vector3 in (mm[0] as Mesh).get_faces():
			var r: Vector3 = (mm[1] as Transform3D) * v
			pf.append(r)
			lo = lo.min(r)
			hi = hi.max(r)
	var pack_tm := TriangleMesh.new()
	pack_tm.create_from_faces(pf)
	# by contact: the pack centred on the spine, its top 12 cm over the UpperChest joint; then, over a grid across its
	# face, its front surface (a ray from in front) against the back behind it (a ray from behind) -- moved so that
	# the closest cell of its lower half sits 1 cm off the back (its front isn't flat: straps, pockets; above, the
	# hoodie's hood stands 8 cm off the back)
	var shift := Vector3(-(lo.x + hi.x) * 0.5, chest.y + 0.12 - hi.y, 0.0)
	var gap := INF
	for gx in 9:
		for gy in 9:
			var x := lerpf(lo.x, hi.x, 0.1 + 0.8 * gx / 8.0)
			var y := lerpf(lo.y, hi.y, 0.05 + 0.5 * gy / 8.0)       # (its lower half: the Male_01 hoodie's hood lies over the upper back)
			var pfront := pack_tm.intersect_ray(Vector3(x, y, hi.z + 1.0), Vector3(0, 0, -1))
			var bx := x + shift.x
			var by := y + shift.y
			var tback := torso_tm.intersect_ray(Vector3(bx, by, -2.0), Vector3(0, 0, 1))
			if pfront.is_empty() or tback.is_empty():
				continue
			gap = minf(gap, (tback.position as Vector3).z - (pfront.position as Vector3).z)
	shift.z = gap - 0.01 if gap != INF else 0.0
	# then by nearest points (the rays met the hood and the shirt's folds, not where the pack rests): forward until some
	# corner of the pack is within 8 mm of the back
	for it in 6:
		var near := INF
		for q: Vector3 in pf:
			var qq := q + shift
			for k in range(0, tf.size(), 3):
				near = minf(near, qq.distance_squared_to(tf[k]))
		near = sqrt(near)
		if near <= 0.012:
			break
		shift.z += near - 0.008
	var tris := []
	for mm: Array in meshes:
		tris.append_array(_attach_tris(mm[0], Transform3D(Basis.IDENTITY, shift) * (mm[1] as Transform3D), "UpperChest", _atlas_for(prefabs, "SM_Chr_Attach_Backpack_Cloth_01.fbx"), "-"))
	for t: Dictionary in tris:
		t.role = ""
	_pack_roles(tris, "field_pack")
	print("[v7] field pack: %.2f x %.2f x %.2f m, moved %.3f m in z (its closest point 1 cm off the back)" % [
		hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, shift.z])
	_write("m_field_pack", body, _skinned_like_body(tris, body), {"slot": "back", "class": "npc_only", "style": "field_pack", "name": "Field Pack", "colors": "named",
		"source": "Backpack_Cloth_01", "pack_gear": true})


## A rigid piece worn on the trunk (pouches, pauldrons, a pack) skinned like the body under it: each corner takes the
## weights of the base layer's nearest point. Rigid on one bone, a long piece swung off the body as the spine bent (the
## Field Pack's bottom stood 20 cm off the lower back in Idle; a pouch on Spine left the belly).
func _skinned_like_body(tris: Array, body: String) -> Array:
	var pts: Array = _base_pts.get(body, [])
	if pts.is_empty():
		return tris
	var out := []
	var cache := {}
	for t0: Dictionary in tris:
		var t := t0.duplicate()
		var ws := []
		for k in 3:
			var p: Vector3 = t.p[k]
			var key := _key(p)
			if not cache.has(key):
				var best: Variant = null
				var bd := INF
				for q: Array in pts:
					var d := p.distance_squared_to(q[0])
					if d < bd:
						bd = d
						best = q[1]
				cache[key] = best
			ws.append(cache[key])
		t.w = ws
		out.append(t)
	return out


# ------------------------------------------------------------------ writing a part

## Surfaces that keep their vertex colours as made (base colour white).
const FIXED := ["Atlas", "Pack", "Glass", "Base_Top", "Base_Trousers", "Base_Boots", "Base_Sole"]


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
		if not mat in FIXED and not mat.begins_with("Pack_"):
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
			# (the part shader multiplies COLOR in as linear; the swatches are sRGB like the material's albedo. Fixed
			# surfaces convert; tinted ones -- skin, hair, brows, trim -- keep the sRGB ratio, the softer shading the
			# stage 1 faces were approved with: in linear the pack's stubble swatch stood out as a pale mask)
			var lin := mat in FIXED or mat.begins_with("Pack_")
			var c: Color = (t.color as Color).srgb_to_linear() if lin else t.color
			var bl := base.srgb_to_linear() if lin else base
			var vc := Color(minf(c.r / maxf(bl.r, 0.0003), 1.0), minf(c.g / maxf(bl.g, 0.0003), 1.0), minf(c.b / maxf(bl.b, 0.0003), 1.0))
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
		m.roughness = 0.35 if mat == "Glass" else 0.8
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


## (The refit adds its parts afterwards; stale files are cleaned there, against the finished library.)
func _clean_stale() -> void:
	pass
