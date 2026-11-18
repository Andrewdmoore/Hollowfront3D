extends SceneTree
## v7 gear refit: our worn parts carried onto the v7 (POLYGON Sci-Fi Worlds) bodies, both frames, under the same part
## ids -> assets/characters/v7/<body>/<id>.scn, and the v7 library (data/character_parts_v7.json) completed.
## tools/v7_build_parts.gd wrote its base layer, faces, hair and the pack's own pieces; this adds
##  - every worn part of the v4 library (data/character_parts.json): the gear families, the class starter sets, the
##    ragged line, belts, headgear, the NPCs' own garments and accessories (class "gear" / "npc_gear");
##  - the creator's face details (scars, eyepatch, ocular implant, face paint, piercings) fitted to the v7 human head:
##    v4's pieces made for its Standard face, renamed <..>_human with "face" <p>_head_human;
##  - each pack outfit (torso / legs / feet / gloves) on the frame the pack did not make it for (Frame B's Trooper, Frame
##    A's Scav Wrap...), carried from the frame it was made on the same way;
##  - the "migrate" map (every v4 / v6 id the v7 library lacks -> its nearest v7 piece; old saves and the roster pass
##    through it) and v4's legacy heads.
##   godot --headless --path . -s res://tools/v7_refit_gear.gd [-- <part id> ...]      (after tools/v7_build_parts.gd)
##
## The method is tools/v6_refit_gear.gd's (v7's skeleton is v6's bone for bone, and its head is the same Synty head:
## HEADS carries over). The "skin" a part is measured against is the v7 base layer (the undersuit and boots) -- the
## worn surface gear lies over -- and where a region part leaves the region bare the undersuit shows.
##
## How a part is carried over (both bodies in their rest poses, skeleton space):
##  - cloth: every vertex is rebuilt for each bone that moves it and the results blended by its weights. For a body
##    bone that is a cylinder about the bone (joint to next joint): the vertex keeps its place along the bone, its
##    angle round it and its HEIGHT ABOVE THE SKIN in that direction (a vertex under v4's skin keeps its share of the
##    radius instead), read off each body with a ray from the bone's axis. So a sleeve stays a sleeve on a longer,
##    thicker arm, and plates, pouches and straps keep their thickness. For the Head it is a sphere about the head's
##    centre, on the Synty head squeezed to v4's face heights (the "generator space" of tools/blender/build_v6_bodies.py),
##    so a helmet's rim still ends at the jaw of the longer face.
##  - skin: a v4 part carries v4's skin where it shows (arms out of a vest, the neck). Those faces are dropped; the
##    v6 body's own faces of that region are added instead, except the ones the cloth covers (they could only poke
##    through it).
##  - weights: cloth lying on the body (within FIT_NEAR of the skin) takes the v6 skin's weights under it, so it bends
##    exactly as the body does; cloth standing off it (FIT_FAR and more: coat tails, packs, spikes) keeps v4's
##    weights by bone name; solids that rode one bone rigidly still do. v4's ring and little fingers have no bones
##    here (the Synty hand is a thumb, an index finger and a mitten): their glove fingers ride the mitten's bones and
##    wrap it with the middle finger's (dropped, the gear fit audit found twice the holes at the knuckles).

const V4_JSON := "res://data/character_parts.json"
const V6_JSON := "res://data/character_parts_v6.json"
const V7_JSON := "res://data/character_parts_v7.json"
const OUT_DIR := "res://assets/characters/v7"
const SLOTS := ["torso", "legs", "feet", "back", "shoulders", "hands", "waist", "headwear", "accessory"]
## Face details: v4's pieces for this face carry over (renamed with FACE_TO).
const FACE_SLOTS := ["scar", "eyewear", "face_paint", "piercing"]
const FACE_FROM := "standard"
const FACE_TO := "human"
const FACE_LIFT := 0.0025
## Slots whose part replaces a body region: the v7 base layer of that region is added where the cloth leaves it bare.
const REGIONS := ["torso", "legs", "feet"]
## A part's mesh space is the rest pose / 100, as v4's (tools/v6_convert_parts.gd MESH_SCALE).
const MESH_SCALE := 0.01
const MESH_TO_REST := Transform3D(Basis(Vector3(100, 0, 0), Vector3(0, 0, -100), Vector3(0, 100, 0)), Vector3.ZERO)
const FIT_NEAR := 0.04
const MIN_RADIUS := 0.004
## Cloth on the body lies at least this far off the v6 skin, and clears the highest skin within FAN of its direction.
const MIN_LIFT := 0.008
const FAN := 0.14
const FIT_FAR := 0.09
## A v6 skin face is covered when cloth lies within this far outside every one of its sample points.
const COVER_REACH := 0.08
## v4 ids the v6 library does not have -> the nearest style (old looks: CharacterAppearance.from_dict).
const MIGRATE_STYLES := {"hair_pack_punk": "hair_mohawk", "hair_pack_casual2": "hair_pack_casual", "facial_hair_pack_adventurer": "facial_hair_full",
	"facial_hair_pack_punk": "facial_hair_goatee"}
## Per frame: the head's centre on v4 and in generator space, and Synty heights -> generator heights (the anchors
## tools/blender/build_v6_bodies.py prints: chin, mouth, 3 cm under the eyes), all in skeleton space (+Y up, +Z front).
const HEADS := {
	"masculine": {"c4": Vector3(0, 1.700, 0.052), "c6": Vector3(0, 1.700, 0.02), "warp": [[1.489, 1.597], [1.580, 1.622], [1.641, 1.667]]},
	"feminine": {"c4": Vector3(0, 1.692, 0.058), "c6": Vector3(0, 1.692, 0.02), "warp": [[1.512, 1.590], [1.586, 1.616], [1.629, 1.661]]},
}
## The level cuts between the regions (tools/blender/build_v6_bodies.py V6: waist, ankle), skeleton space.
const JOIN := {"masculine": {"legs": 0.955, "feet": 0.095}, "feminine": {"legs": 0.965, "feet": 0.095}}
const NEXT := {"Spine": "Chest", "Chest": "UpperChest", "UpperChest": "Neck", "Neck": "Head", "Shoulder": "UpperArm",
	"UpperArm": "LowerArm", "LowerArm": "Hand", "Hand": "MiddleProximal", "UpperLeg": "LowerLeg", "LowerLeg": "Foot",
	"ThumbMetacarpal": "ThumbProximal", "ThumbProximal": "ThumbDistal", "IndexProximal": "IndexIntermediate",
	"IndexIntermediate": "IndexDistal", "MiddleProximal": "MiddleIntermediate", "MiddleIntermediate": "MiddleDistal"}


## One body in its rest pose: joints, a ray-castable mesh per region and, for v6, the weights of every face.
class Rig:
	const JOIN_REACH := 0.3
	## how far apart the body's own layers can lie along a ray: the trunk's (v4's chest has surfaces well inside it),
	## a limb's (more than this and the ray has left the limb and met another part of it: the heel, then the toes)
	const LAYERS := 0.08
	const LIMB_LAYERS := 0.015
	var sk: Skeleton3D
	var body := ""
	var meshes := {}            # group -> TriangleMesh
	var faces := {}             # group -> PackedVector3Array (3 per triangle)
	var weights := {}           # group -> Array of Dictionary (one per corner)
	var frames := {}            # bone -> [A, u, L, e1, e2] (null: none)
	var foot_front := {"Left": 0.0, "Right": 0.0}
	var _trunk: Array[Vector3] = []
	var all_faces := PackedVector3Array()

	func joint(bone: String) -> Vector3:
		return sk.get_bone_global_rest(sk.find_bone(bone)).origin

	func has(bone: String) -> bool:
		return sk.find_bone(bone) >= 0

	## How far apart the body's own layers can lie along a ray from `bone` (see LAYERS; a finger has none: the next
	## skin along is the finger beside it or the palm).
	static func layers_of(bone: String) -> float:
		if group_of(bone) == "torso":
			return LAYERS
		for k in ["Intermediate", "Distal"]:            # (the finger joints past the knuckle; the palm's are layered)
			if bone.contains(k):
				return 0.0
		return LIMB_LAYERS

	static func group_of(bone: String) -> String:
		if bone in ["Head", "Jaw", "Eyes", "Eyebrows", "Head_end"]:
			return "head"
		var side := "L" if bone.begins_with("Left") or bone.ends_with("_L") or bone.contains(".L") else \
			"R" if bone.begins_with("Right") or bone.ends_with("_R") or bone.contains(".R") else ""
		if side == "":
			return "torso"
		for k in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			if bone.contains(k):
				return "leg" + side
		return "torso" if bone.contains("Shoulder") else "arm" + side

	func add(corners: PackedVector3Array, w: Array) -> void:
		for t in corners.size() / 3:
			var tot := {}
			for k in 3:
				for b: String in w[t * 3 + k]:
					tot[b] = float(tot.get(b, 0.0)) + float(w[t * 3 + k][b])
			var best := ""
			for b: String in tot:
				if best == "" or tot[b] > tot[best]:
					best = b
			var g := group_of(best)
			if not faces.has(g):
				faces[g] = PackedVector3Array()
				weights[g] = []
			for k in 3:
				faces[g].append(corners[t * 3 + k])
				weights[g].append(w[t * 3 + k])

	func finish() -> void:
		var all := PackedVector3Array()
		var all_w := []
		for g: String in faces:
			all.append_array(faces[g])
			all_w.append_array(weights[g])
		weights["all"] = all_w
		all_faces = all
		meshes["all"] = TriangleMesh.new()
		(meshes["all"] as TriangleMesh).create_from_faces(all)
		for g: String in faces:
			var tm := TriangleMesh.new()
			tm.create_from_faces(faces[g])
			meshes[g] = tm
		for side: String in ["Left", "Right"]:
			var g := "leg" + side.left(1)
			var a := joint(side + "Foot")
			var front := a.z
			for p: Vector3 in faces.get(g, PackedVector3Array()):
				if p.y < a.y:
					front = maxf(front, p.z)
			foot_front[side] = front

	## The trunk's column, bottom to top: between the hip joints (a little under them), then the spine's joints up to the head's.
	func trunk() -> Array[Vector3]:
		if _trunk.is_empty():
			_trunk.append((joint("LeftUpperLeg") + joint("RightUpperLeg")) * 0.5 - Vector3(0, 0.04, 0))
			for b in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
				_trunk.append(joint(b))
		return _trunk

	## The bone as a cylinder: [A (start), u (unit axis), L (length), e1, e2 (the angle's zero and quarter turn)].
	func frame(bone: String) -> Variant:
		if frames.has(bone):
			return frames[bone]
		var out: Variant = null
		if has(bone) and bone != "Root":
			var a := joint(bone)
			var b := a
			var side := "Left" if bone.begins_with("Left") else "Right" if bone.begins_with("Right") else ""
			var core := bone.trim_prefix(side)
			if bone == "Hips":
				a = (joint("LeftUpperLeg") + joint("RightUpperLeg")) * 0.5 - Vector3(0, 0.04, 0)
				b = joint("Spine")
			elif core == "Foot":
				b = Vector3(a.x, 0.0, a.z + 0.6 * (float(foot_front[side]) - a.z))
			elif NEXT.has(core) and has(side + String(NEXT[core])):
				b = joint(side + String(NEXT[core]))
			else:                                       # a last finger joint, toes...: on along its parent
				var parent := sk.get_bone_parent(sk.find_bone(bone))
				var pa := sk.get_bone_global_rest(parent).origin
				b = a + (a - pa) * 0.8
			if a.distance_to(b) > 1e-4:
				var u := (b - a).normalized()
				var ref := Vector3.UP if absf(u.dot(Vector3.UP)) < 0.7 else Vector3.BACK
				var e1 := (ref - u * ref.dot(u)).normalized()
				out = [a, u, a.distance_to(b), e1, u.cross(e1)]
		frames[bone] = out
		return out

	## The skin's distance from a bone's axis at `t` along it, in direction `d`: [distance, face index] or [].
	func radius(bone: String, origin: Vector3, d: Vector3) -> Array:
		var tm: TriangleMesh = meshes.get(group_of(bone))
		if tm == null:
			return []
		var hit := tm.intersect_ray(origin, d)
		if not hit.is_empty():
			# (the OUTERMOST skin that way: v4's body has surfaces inside it -- the neck column, the underwear's inner
			# faces, pieces tucked into one another -- and cloth measured from the first of them stood centimetres
			# too far off v6)
			for i in 6:
				var more := tm.intersect_ray((hit.position as Vector3) + d * 0.0005, d)
				if more.is_empty() or origin.distance_to(more.position) > origin.distance_to(hit.position) + layers_of(bone):
					break
				hit = more
			return [origin.distance_to(hit.position), int(hit.face_index), hit.position]
		# out through where another region joins this one (the hips' side, where the thigh begins): the whole body's
		# skin there, unless that is a limb's far end (a ray down the inside of an arm)
		hit = (meshes["all"] as TriangleMesh).intersect_ray(origin, d)
		if hit.is_empty() or origin.distance_to(hit.position) > JOIN_REACH:
			return []
		return [origin.distance_to(hit.position), -1, hit.position]


var _v4: Dictionary
var _rig4 := {}                 # body -> v4's Rig
var _rig6 := {}                 # body -> v7's Rig (named as in tools/v6_refit_gear.gd: the Synty target)
var _skin6: Skin
var _base6 := {}                # body -> slot -> surfaces of the v7 base part
var _src: Rig                   # the part being refitted: the rig it was made on, the rig it goes to, that rig's base
var _dst: Rig
var _dst_base := {}
var _head4 := {}
var _head6 := {}                # body -> TriangleMesh of the Synty head in generator space
var _slot := ""                 # the slot of the part being refitted
var _island_w := {}             # shoulders: the weights the rigid piece being moved takes as a whole
var _stats := {"moved": 0, "rays": 0, "miss": 0}


func _initialize() -> void:
	_v4 = JSON.parse_string(FileAccess.get_file_as_string(V4_JSON))
	var v7: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(V7_JSON))
	var only := OS.get_cmdline_user_args()
	var sk6 := (load(String(v7.body_types.masculine.scene)) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
	_skin6 = Skin.new()
	for b in sk6.get_bone_count():
		_skin6.add_named_bind(sk6.get_bone_name(b), sk6.get_bone_global_rest(b).affine_inverse() * MESH_TO_REST)
	for body: String in HEADS:
		var p := body.left(1)
		var sk4 := (load(String(_v4.body_types[body].scene)) as PackedScene).instantiate().get_node("%GeneralSkeleton") as Skeleton3D
		var r4 := Rig.new()
		r4.sk = sk4
		r4.body = body
		var r6 := Rig.new()
		r6.sk = sk6
		r6.body = body
		_base6[body] = {}
		var head4 := PackedVector3Array()
		var head6 := PackedVector3Array()
		for slot in ["torso", "legs", "feet", "head"]:
			var id4 := "%s_head_standard" % p if slot == "head" else "%s_base_%s" % [p, slot]
			var id7 := "%s_head_human" % p if slot == "head" else "%s_base_%s" % [p, slot]
			for s in _read(String(_v4.parts[id4].scene), sk4):
				r4.add(s.verts, s.w)
				if slot == "head":
					head4.append_array(s.verts)
			var surfaces := _read(String(v7.parts[id7].scene), sk6)
			_base6[body][slot] = surfaces
			for s: Dictionary in surfaces:
				if String(s.name) == "Skin_Plug":           # (Frame B's wrist plug: inside the arm, not a surface to fit to)
					continue
				r6.add(s.verts, s.w)
				if slot == "head":
					for v: Vector3 in s.verts:
						head6.append(Vector3(v.x, _warp(body, v.y, 0, 1), v.z))
		r4.finish()
		r6.finish()
		_rig4[body] = r4
		_rig6[body] = r6
		_head4[body] = TriangleMesh.new()
		_head4[body].create_from_faces(head4)
		_head6[body] = TriangleMesh.new()
		_head6[body].create_from_faces(head6)
	# ---- our parts from v4
	var failed := 0
	var done := 0
	var ids: Array = _v4.parts.keys()
	ids.sort()
	for id: String in ids:
		var part: Dictionary = _v4.parts[id]
		var slot := String(part.slot)
		var to := id
		if slot in FACE_SLOTS:
			if String(part.get("face", "")).get_slice("_", 2) != FACE_FROM:
				continue
			to = id.trim_suffix("_" + FACE_FROM) + "_" + FACE_TO
		elif not slot in SLOTS or not String(part.get("class", "")) in ["gear", "npc_gear"]:
			continue
		if not only.is_empty() and not only.has(id) and not only.has(to):
			continue
		var body := String(part.body)
		var mi := _refit(to, part, _rig4[body], _rig6[body])
		var path := "%s/%s/%s.scn" % [OUT_DIR, body, to]
		if mi == null or not _save(mi, path):
			push_error("[v7] FAIL %s" % id)
			failed += 1
			continue
		var entry := part.duplicate(true)
		entry.scene = path
		entry.erase("source")
		if slot in FACE_SLOTS:
			entry.face = "%s_head_%s" % [body.left(1), FACE_TO]
		v7.parts[to] = entry
		done += 1
	# ---- the pack's own gloves as shells of the undersuit's hand (they come straight from tools/v7_build_parts.gd)
	var reshelled := _reshell_pack_gloves(v7) if only.is_empty() else 0
	print("[v7] %d pack gloves reshelled" % reshelled)
	# ---- the pack's own outfits fitted over their frame's undersuit (cut from other characters, the Soldier's trousers
	# are slimmer than the Civilian's jeans: the gear fit audit saw the undersuit through them); cloth under it goes onto
	# it, lifted, the rest keeps its shape; their bare skin becomes the undersuit's
	var selffit := 0
	if only.is_empty():
		for id: String in v7.parts.keys():
			var part: Dictionary = v7.parts[id]
			if not part.get("pack_outfit", false) or part.has("refit_from") or not String(part.slot) in REGIONS or part.get("fitted", false):
				continue                                  # ("fitted": done on this build of tools/v7_build_parts.gd's; again
				                                          # would lift it once more)
			var mi := _refit(id, part, _rig6[String(part.body)], _rig6[String(part.body)])
			if mi == null or not _save(mi, String(part.scene)):
				push_error("[v7] FAIL self-fit %s" % id)
				failed += 1
				continue
			part["fitted"] = true
			selffit += 1
	print("[v7] %d pack outfit pieces fitted over their own frame's undersuit" % selffit)
	# ---- the pack outfits on the other frame
	var made := {}
	for id: String in v7.parts.keys():
		made[id] = true
	var crossed := 0
	for id: String in v7.parts.keys():
		var part: Dictionary = v7.parts[id]
		if not part.get("pack_outfit", false) or part.has("refit_from"):
			continue
		var body := String(part.body)
		var other := "feminine" if body == "masculine" else "masculine"
		var to := other.left(1) + id.substr(1)
		if made.has(to) and not (v7.parts[to] as Dictionary).has("refit_from"):
			continue                                    # (the pack made it on that frame too)
		if not only.is_empty() and not only.has(id) and not only.has(to):
			continue
		var mi := _refit(to, part, _rig6[body], _rig6[other])
		var path := "%s/%s/%s.scn" % [OUT_DIR, other, to]
		if mi == null or not _save(mi, path):
			push_error("[v7] FAIL %s" % to)
			failed += 1
			continue
		var entry := part.duplicate(true)
		entry.scene = path
		entry.body = other
		entry.refit_from = id
		if String(part.slot) == "hands":               # (a glove carried to the other frame fits it too loosely for gear:
			entry["class"] = "npc_only"                # NPC looks only; a gear item names that frame's own pack glove)
		v7.parts[to] = entry
		made[to] = true
		crossed += 1
	# ---- the pack torsos' gloved hands lifted off the undersuit's (last: carried to the other frame lifted, they folded)
	if only.is_empty():
		for id: String in v7.parts.keys():
			var part: Dictionary = v7.parts[id]
			if not part.get("pack_outfit", false) or String(part.slot) != "torso" or part.get("hands_lifted", false) 					or part.has("refit_from"):            # (a carried torso's hands came out clear as they were)
				continue
			var body := String(part.body)
			_dst = _rig6[body]
			if _save(_mesh(id, _shell_torso_hands(_read(String(part.scene), _dst.sk), body), _dst), String(part.scene)):
				part["hands_lifted"] = true
	var by_outfit := {}
	for o: Dictionary in v7.outfits:
		by_outfit["%s/%s" % [o.body, o.outfit]] = o
	for id: String in v7.parts:
		var part: Dictionary = v7.parts[id]
		if part.get("pack_outfit", false) and String(part.slot) in REGIONS:
			var k := "%s/%s" % [part.body, part.outfit]
			if not by_outfit.has(k):
				by_outfit[k] = {"body": part.body, "class": "npc_only", "outfit": part.outfit, "parts": [], "source": part.source,
					"reason": "POLYGON Sci-Fi Worlds outfit, carried to this frame by tools/v7_refit_gear.gd"}
				v7.outfits.append(by_outfit[k])
			if not (by_outfit[k].parts as Array).has(id):
				by_outfit[k].parts.append(id)
	# ---- what old looks move to; v4's legacy heads
	v7["migrate"] = _migrate_map(v7)
	for hid: String in _v4.legacy_heads:
		var m: Dictionary = (_v4.legacy_heads[hid] as Dictionary).duplicate()
		for k: String in m:
			m[k] = String(v7.migrate.get(String(m[k]), m[k]))
			if String(m[k]) != "" and not v7.parts.has(String(m[k])):
				m[k] = ""
		v7.legacy_heads[hid] = m
	if only.is_empty():
		for body: String in HEADS:                      # (parts of earlier builds the library no longer has)
			for file in DirAccess.get_files_at("%s/%s" % [OUT_DIR, body]):
				if file.ends_with(".scn") and not v7.parts.has(file.get_basename()):
					DirAccess.remove_absolute(ProjectSettings.globalize_path("%s/%s/%s" % [OUT_DIR, body, file]))
					print("[v7] removed %s (not in the library)" % file)
	var f := FileAccess.open(V7_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(v7, "\t"))
	f.close()
	print("[v7] %d parts refitted from v4, %d pack pieces carried to the other frame, %d failed; %d vertices moved, %d rays (%d missed), %d folded faces turned, %d backed; %d parts, migrate %d" % [
		done, crossed, failed, _stats.moved, _stats.rays, _stats.miss, int(_stats.get("flipped", 0)), int(_stats.get("backed", 0)), v7.parts.size(), v7.migrate.size()])
	quit(1 if failed > 0 else 0)


## Every v4 / v6 part id the v7 library lacks -> the closest v7 piece of its slot ("" where it has none like it).
func _migrate_map(v7: Dictionary) -> Dictionary:
	var out := {}
	var hair := {"buzz": "crew_cut", "short_crop": "short_swept", "slicked_back": "side_part", "mohawk": "crew_cut",
		"top_knot": "bun", "ponytail": "long_ponytail", "long_tied": "long_ponytail", "braids": "long_loose",
		"dreadlocks": "long_loose", "bob": "bob", "messy": "quiff", "pack_adventurer": "quiff", "pack_beach": "short_swept",
		"pack_casual": "short_swept", "pack_casual2": "short_swept", "pack_punk": "crew_cut", "pack_suit": "side_part",
		"pack_formal": "bun", "pack_scifi": "bob", "pack_soldier": "crew_cut", "pack_worker": "long_ponytail"}
	var beard := {"stubble": "short_beard", "full": "full_beard", "boxed": "short_beard", "goatee": "goatee",
		"mustache": "chin_strap", "mutton_chops": "chin_strap", "braided": "full_beard", "pack_adventurer": "full_beard",
		"pack_punk": "goatee"}
	# the packs' old outfits (NPC looks) -> the nearest Sci-Fi Worlds outfit ("" -> the base layer)
	var outfit := {"soldier": "rifleman", "swat": "trooper", "spacesuit": "vacsuit", "scifi": "vacsuit2", "worker": "scav_jacket",
		"adventurer": "scav_jacket", "punk": "scav_vest", "farmer": "scav_wrap"}
	var hats := {"swat": "combat_helmet", "soldier": "combat_helmet", "spacesuit": "vac_helm", "farmer": "wide_brim_hat",
		"worker": "peaked_cap", "adventurer": "wide_brim_hat", "scifi": "headset_helmet", "beach": "peaked_cap"}
	for f: String in [V4_JSON, V6_JSON]:
		if not FileAccess.file_exists(f):
			continue
		var parts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(f)).parts
		for id: String in parts:
			if v7.parts.has(id) or out.has(id):
				continue
			var p: Dictionary = parts[id]
			var pre := String(p.body).left(1)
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
				"scar", "eyewear", "face_paint", "piercing":
					var face := String(p.get("face", ""))
					to = id.trim_suffix(face.substr(face.rfind("_"))) + "_" + FACE_TO if face != "" else ""
				"torso", "legs", "feet":
					var o := String(p.get("outfit", ""))
					to = "%s_%s_%s" % [pre, outfit[o], p.slot] if outfit.has(o) else "%s_base_%s" % [pre, p.slot]
				"headwear":                                   # (v4: <p>_headwear_<outfit>_<what>)
					var o := id.substr(2).trim_prefix("headwear_").get_slice("_", 0)
					to = "%s_%s" % [pre, hats[o]] if hats.has(o) else ""
				"back":
					to = "%s_field_pack" % pre                # (v4's Adventurer pack: the Field Pack item's back part)
				_:
					to = ""
			if to != "" and not v7.parts.has(to):
				to = ""
			out[id] = to
	return out


# ------------------------------------------------------------------ reading parts

## A part's surfaces in its skeleton's rest space: [{name, material, verts (3 per triangle), w (a {bone: weight} per
## corner), colors (or null)}].
func _read(path: String, sk: Skeleton3D) -> Array:
	var mi := (load(path) as PackedScene).instantiate() as MeshInstance3D
	var skin := mi.skin
	var names := PackedStringArray()
	var to_rest := Transform3D.IDENTITY
	for i in skin.get_bind_count():
		var nm := String(skin.get_bind_name(i))
		if nm == "":
			nm = sk.get_bone_name(skin.get_bind_bone(i))
		names.append(nm)
		if i == 0:
			to_rest = sk.get_bone_global_rest(sk.find_bone(nm)) * skin.get_bind_pose(0)
	var out := []
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var col: Variant = arr[Mesh.ARRAY_COLOR]
		var idx: Variant = arr[Mesh.ARRAY_INDEX]
		var per := b.size() / v.size()
		var pos := PackedVector3Array()
		var wd := []
		for i in v.size():
			pos.append(to_rest * v[i])
			var d := {}
			for j in per:
				if w[i * per + j] > 0.0005:
					var nm := names[b[i * per + j]]
					d[nm] = float(d.get(nm, 0.0)) + w[i * per + j]
			wd.append(d)
		var order := PackedInt32Array()
		if idx != null:
			order = idx
		else:
			for i in v.size():
				order.append(i)
		var verts := PackedVector3Array()
		var ws := []
		var cs := PackedColorArray()
		for t in order.size() / 3:
			for k in 3:
				var i := order[t * 3 + k]
				verts.append(pos[i])
				ws.append(wd[i])
				if col != null:
					cs.append((col as PackedColorArray)[i])
		var m := mi.mesh.surface_get_material(s)
		out.append({"name": m.resource_name if m else "", "material": m, "verts": verts, "w": ws, "colors": cs if col != null else null})
	mi.free()
	return out


# ------------------------------------------------------------------ moving a vertex

func _warp(body: String, y: float, i: int, j: int) -> float:
	var a: Array = HEADS[body].warp
	if y <= a[0][i]:
		return a[0][j] + (y - a[0][i])
	for k in a.size() - 1:
		if y <= a[k + 1][i]:
			return a[k][j] + (a[k + 1][j] - a[k][j]) * (y - a[k][i]) / (a[k + 1][i] - a[k][i])
	return a[-1][j] + (y - a[-1][i])


## The outermost surface of a head from its centre along d (the largest within 7.5 degrees: the Synty skull's hard
## edges), or -1.
func _head_radius(tm: TriangleMesh, c: Vector3, d: Vector3, spread: bool) -> float:
	var best := -1.0
	var dirs := [d]
	if spread:
		var t := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var b := d.cross(t)
		for k in 6:
			dirs.append((d + (t * cos(PI * k / 3.0) + b * sin(PI * k / 3.0)) * tan(deg_to_rad(7.5))).normalized())
	for dd: Vector3 in dirs:
		var hit := tm.intersect_segment(c + dd * 0.5, c)
		_stats.rays += 1
		if not hit.is_empty():
			best = maxf(best, c.distance_to(hit.position))
	return best


func _move_head(body: String, p: Vector3) -> Vector3:
	var h: Dictionary = HEADS[body]
	var v: Vector3 = p - h.c4
	var L := v.length()
	if L < 1e-5:
		return Vector3(h.c6.x, _warp(body, h.c6.y, 1, 0), h.c6.z)
	var d := v / L
	var r4 := _head_radius(_head4[body], h.c4, d, false)
	# (a face detail -- a scar, paint, a piercing -- lies on the skin right under it: no spread, which would lift it to
	# the highest skin nearby; and it keeps at least FACE_LIFT over the v7 face)
	var face := _slot in FACE_SLOTS
	var r6 := _head_radius(_head6[body], h.c6, d, not face)
	var g: Vector3
	if r4 < 0.0 or r6 < 0.0:
		_stats.miss += 1
		g = h.c6 + v
	else:
		var off := L - r4
		if face and off > -0.006:
			off = maxf(off, FACE_LIFT)
		g = h.c6 + d * (r6 + off if off > -0.006 else L * r6 / r4)
	return Vector3(g.x, _warp(body, g.y, 1, 0), g.z)


## `p` as bone `bone` of v4 carries it, on v6: [position, height above v4's skin (INF: unknown), v6 skin weights
## under it ({}: unknown)].
func _move_bone(body: String, bone: String, to: String, p: Vector3) -> Array:
	var r4: Rig = _src
	var r6: Rig = _dst
	if Rig.group_of(bone) == "head":
		if _src.sk == _dst.sk:                      # (v7 to v7, the other frame: the heads are the same Synty head)
			return [p, INF, {}]
		return [_move_head(body, p), INF, {}]
	if Rig.group_of(bone) == "torso" and bone != "Root":
		return _move_trunk(body, p)
	if bone.ends_with("Foot") and _slot == "feet":
		# A boot's upper is the shin's: the two rigs' foot bones lie quite differently (v4's joint is 2 cm off the
		# ground and forward, the Synty one 6 cm up at the heel), and a shaft turned round them folded at the back.
		# Only what is down by the sole goes round the foot bone. (Boots only: a trouser cuff the foot carries a
		# little folded when the shin took it over.)
		var side := bone.trim_suffix("Foot")
		var up: float = (p.y - (_src as Rig).joint(bone).y - 0.02) / 0.03
		if up >= 1.0:
			return _move_limb(body, side + "LowerLeg", side + "LowerLeg", p)
		if up > 0.0:
			var a := _move_limb(body, bone, to, p)
			var b := _move_limb(body, side + "LowerLeg", side + "LowerLeg", p)
			return [(a[0] as Vector3).lerp(b[0], up), b[1], b[2]]
	return _move_limb(body, bone, to, p)


func _move_limb(body: String, bone: String, to: String, p: Vector3) -> Array:
	var r4: Rig = _src
	var r6: Rig = _dst
	var f4: Variant = r4.frame(bone)
	var f6: Variant = r6.frame(to)
	if f4 == null or f6 == null:
		return [p, INF, {}]
	var rel: Vector3 = p - f4[0]
	var t: float = rel.dot(f4[1]) / f4[2]
	var q: Vector3 = rel - f4[1] * (t * f4[2])
	var rho := q.length()
	var on6: Vector3 = f6[0] + f6[1] * (t * f6[2])
	if rho < 1e-5:
		return [on6, INF, {}]
	var ang := atan2(q.dot(f4[4]), q.dot(f4[3]))
	var d6: Vector3 = f6[3] * cos(ang) + f6[4] * sin(ang)
	var h4 := r4.radius(bone, f4[0] + f4[1] * (t * f4[2]), q / rho)
	var h6 := r6.radius(to, on6, d6)
	_stats.rays += 2
	if not h6.is_empty():
		# (the Synty limbs are boxes with hard edges: cloth pinned to the skin at its own vertices cut under every edge
		# between them, so the skin a vertex clears is the highest within FAN of its direction)
		for da: float in [-FAN, FAN]:
			var side := r6.radius(to, on6, f6[3] * cos(ang + da) + f6[4] * sin(ang + da))
			_stats.rays += 1
			if not side.is_empty() and side[0] > h6[0] and side[0] < h6[0] + 0.03:
				h6 = [side[0], h6[1], h6[2]]
	# (a hit a finger's width from the axis is the axis leaving the body there, not the skin round the bone: a vertex
	# measured against it flew off as a spike)
	if h4.is_empty() or h6.is_empty() or h4[0] < MIN_RADIUS or h6[0] < MIN_RADIUS:
		_stats.miss += 1
		# Past a hand or finger bone's end (a glove's fingertip cap) there is no skin round the axis: the vertex keeps
		# the girth of the finger just inside the end -- left at v4's own it shrank against the Synty mitten beside
		# it and folded inwards. (Arms and legs keep the plain rule: their cuffs folded with this one.)
		if t > 0.95 and Rig.group_of(bone).begins_with("arm") and not bone.ends_with("Arm"):   # (tips only: a glove's
			# cuff at the wrist end of the Hand bone took the slimmer hand's girth and sank under the forearm's skin)
			var tc := 0.92
			var e4 := r4.radius(bone, f4[0] + f4[1] * (tc * f4[2]), q / rho)
			var e6 := r6.radius(to, f6[0] + f6[1] * (tc * f6[2]), d6)
			_stats.rays += 2
			if not e4.is_empty() and not e6.is_empty() and e4[0] >= MIN_RADIUS and e6[0] >= MIN_RADIUS:
				var eo: float = rho - e4[0]
				return [on6 + d6 * (e6[0] + eo if eo >= 0.0 else rho * clampf(e6[0] / e4[0], 0.5, 2.0)), INF, {}]
		return [on6 + d6 * rho, INF, {}]
	var off: float = rho - h4[0]
	var rho6: float = h6[0] + maxf(off, MIN_LIFT) if off >= -0.002 or _src.sk == _dst.sk else rho * clampf(h6[0] / h4[0], 0.5, 2.0)
	# (v7 to v7, a pack outfit to the other frame: its source "skin" is that frame's undersuit, not a body -- cloth under
	# it is the pack's own tighter sleeve, which goes onto the other frame's surface, lifted, never under it)
	# the v6 skin's weights at the point under the vertex
	var g := Rig.group_of(to)
	var fi: int = h6[1]
	if fi < 0:
		return [on6 + d6 * rho6, off, {}]
	var tri: PackedVector3Array = r6.faces[g]
	var a := tri[fi * 3]
	var b := tri[fi * 3 + 1]
	var c := tri[fi * 3 + 2]
	var bc := Geometry3D.get_triangle_barycentric_coords(h6[2], a, b, c)
	var sw := {}
	for k in 3:
		var wk: Dictionary = r6.weights[g][fi * 3 + k]
		for nm: String in wk:
			sw[nm] = float(sw.get(nm, 0.0)) + float(wk[nm]) * clampf(bc[k], 0.0, 1.0)
	return [on6 + d6 * rho6, off, sw]


## `p` as the trunk carries it (the hips, the spine's bones, the neck and the collar bones all move it the same way:
## each bone's own short cylinder disagreed with its neighbours' and the shoulders came out lumpy). The trunk is one
## bent column through its joints; the vertex keeps its share of the way between the two joints it lies between, its
## compass direction from the column and its height above the skin that way.
func _move_trunk(body: String, p: Vector3) -> Array:
	var r4: Rig = _src
	var r6: Rig = _dst
	var j4 := r4.trunk()
	var j6 := r6.trunk()
	var i := 0
	while i < j4.size() - 2 and p.y > j4[i + 1].y:
		i += 1
	var f := (p.y - j4[i].y) / (j4[i + 1].y - j4[i].y)
	var a4: Vector3 = j4[i].lerp(j4[i + 1], clampf(f, 0.0, 1.0))
	var a6: Vector3 = j6[i].lerp(j6[i + 1], clampf(f, 0.0, 1.0))
	a4.y = p.y
	a6.y = j6[i].y + f * (j6[i + 1].y - j6[i].y) if f >= 0.0 and f <= 1.0 else 		(j6[i].y + (p.y - j4[i].y) if f < 0.0 else j6[i + 1].y + (p.y - j4[i + 1].y))
	var q := Vector3(p.x - a4.x, 0.0, p.z - a4.z)
	var rho := q.length()
	if rho < 1e-5:
		return [a6, INF, {}]
	var d := q / rho
	var h4 := r4.radius("Hips", a4, d)
	var h6 := r6.radius("Hips", a6, d)
	_stats.rays += 2
	if i >= 2 and absf(d.x) > 0.05:
		# From the chest up the trunk ends at the shoulder joints: a level ray that way runs on inside the arm (both
		# bodies stand with their arms straight out), and the "skin" it finds is wherever the arm's top happens to
		# end -- shoulder cloth measured against that stood out as wings.
		var c4 := (absf(r4.joint("LeftUpperArm").x) * signf(d.x) - a4.x) / d.x
		var c6 := (absf(r6.joint("LeftUpperArm").x) * signf(d.x) - a6.x) / d.x
		if h4.is_empty() or h4[0] > c4:
			h4 = [c4, -1, a4 + d * c4]
		if h6.is_empty() or h6[0] > c6:
			h6 = [c6, -1, a6 + d * c6]
	if h4.is_empty() or h6.is_empty() or h4[0] < MIN_RADIUS or h6[0] < MIN_RADIUS:
		_stats.miss += 1
		# (out through an arm's root: no trunk skin that way. Up at the shoulders the vertex sits on the arm's root,
		# so the upper arm carries it: v6's shoulder joints are far wider apart than v4's)
		if i >= 3 and absf(p.x) > 0.5 * absf(r4.joint("LeftUpperArm").x):
			var arm := ("Left" if p.x > 0.0 else "Right") + "UpperArm"
			return _move_limb(body, arm, arm, p)
		return [a6 + d * rho, INF, {}]
	if h6[1] >= 0:
		for da: float in [-FAN, FAN]:
			var side := r6.radius("Hips", a6, d.rotated(Vector3.UP, da))
			_stats.rays += 1
			if not side.is_empty() and side[0] > h6[0] and side[0] < h6[0] + 0.03:
				h6 = [side[0], h6[1], h6[2]]
	var off: float = rho - h4[0]
	var rho6: float = h6[0] + maxf(off, MIN_LIFT) if off >= -0.002 or _src.sk == _dst.sk else rho * clampf(h6[0] / h4[0], 0.5, 2.0)
	var fi: int = h6[1]
	if fi < 0:
		return [a6 + d * rho6, off, {}]
	var tri: PackedVector3Array = r6.faces["torso"]
	var bc := Geometry3D.get_triangle_barycentric_coords(h6[2], tri[fi * 3], tri[fi * 3 + 1], tri[fi * 3 + 2])
	var sw := {}
	for k in 3:
		var wk: Dictionary = r6.weights["torso"][fi * 3 + k]
		for nm: String in wk:
			sw[nm] = float(sw.get(nm, 0.0)) + float(wk[nm]) * clampf(bc[k], 0.0, 1.0)
	return [a6 + d * rho6, off, sw]


const NEAR_REACH := 0.06
var _grid := {}                 # body -> {Vector3i cell: [[position, weights], ...]} of the base layer (5 cm cells)


func _nearest_base_w(body: String, pos: Vector3, reach := NEAR_REACH) -> Dictionary:
	if not _grid.has(body):
		var g := {}
		for slot: String in ["torso", "legs", "feet"]:
			for sf: Dictionary in _base6[body][slot]:
				if String(sf.name) == "Skin_Plug":
					continue
				for i in sf.verts.size():
					var v: Vector3 = sf.verts[i]
					var c := Vector3i(floori(v.x / 0.05), floori(v.y / 0.05), floori(v.z / 0.05))
					if not g.has(c):
						g[c] = []
					g[c].append([v, sf.w[i], _side_of(sf.w[i])])
		_grid[body] = g
	var grid: Dictionary = _grid[body]
	var c := Vector3i(floori(pos.x / 0.05), floori(pos.y / 0.05), floori(pos.z / 0.05))
	var best := {}
	var bd := reach * reach
	var n := ceili(reach / 0.05)
	for dx in range(-n, n + 1):
		for dy in range(-n, n + 1):
			for dz in range(-n, n + 1):
				for e: Array in grid.get(c + Vector3i(dx, dy, dz), []):
					var d := pos.distance_squared_to(e[0])
					if d < bd:
						bd = d
						best = e[1]
	return best


## The undersuit's nearest point to `pos` within `reach` (Vector3.INF: none).
func _nearest_base_point(body: String, pos: Vector3, reach: float) -> Vector3:
	_nearest_base_w(body, Vector3.ZERO)               # (builds the grid)
	var grid: Dictionary = _grid[body]
	var c := Vector3i(floori(pos.x / 0.05), floori(pos.y / 0.05), floori(pos.z / 0.05))
	var best := Vector3.INF
	var bd := reach * reach
	var n := ceili(reach / 0.05)
	for dx in range(-n, n + 1):
		for dy in range(-n, n + 1):
			for dz in range(-n, n + 1):
				for e: Array in grid.get(c + Vector3i(dx, dy, dz), []):
					var d := pos.distance_squared_to(e[0])
					if d < bd:
						bd = d
						best = e[0]
	return best


## v4 bone -> the v6 bone that stands in for it.
func _bone6(body: String, bone: String) -> String:
	var r6: Rig = _dst
	var b := bone.replace("Ring", "Middle").replace("Little", "Middle")
	if r6.has(b):
		return b
	var sk: Skeleton3D = (_src as Rig).sk
	var i := sk.find_bone(bone)
	while i >= 0:
		if r6.has(sk.get_bone_name(i)):
			return sk.get_bone_name(i)
		i = sk.get_bone_parent(i)
	return "Hips"


# ------------------------------------------------------------------ a part

func _refit(id: String, part: Dictionary, from: Rig, to: Rig) -> MeshInstance3D:
	var body := String(part.body)
	var slot := String(part.slot)
	_src = from
	_dst = to
	_dst_base = _base6[to.body]
	var r4: Rig = _src
	_slot = slot
	var src := _read(String(part.scene), r4.sk)
	# ---- the cloth's triangles (v4's skin dropped)
	var cloth := []
	for s: Dictionary in src:
		if String(s.name).begins_with("Skin") and slot in REGIONS:
			continue
		var keep := PackedInt32Array()
		for t in s.verts.size() / 3:
			var tot := {}
			for k in 3:
				for b: String in s.w[t * 3 + k]:
					tot[b] = float(tot.get(b, 0.0)) + float(s.w[t * 3 + k][b])
			var best := ""
			for b: String in tot:
				if best == "" or tot[b] > tot[best]:
					best = b
			keep.append(t)
		cloth.append({"src": s, "tris": keep})
	# ---- solids: a connected piece whose every vertex rides the same single bone stays rigid on it
	var key_of := {}
	var parent := PackedInt32Array()
	var vbone := []                                # per unique vertex: its single bone, or ""
	for c: Dictionary in cloth:
		var s: Dictionary = c.src
		for t: int in c.tris:
			var ids := []
			for k in 3:
				var p: Vector3 = s.verts[t * 3 + k]
				var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
				if not key_of.has(key):
					key_of[key] = parent.size()
					parent.append(parent.size())
					var w: Dictionary = s.w[t * 3 + k]
					vbone.append(String(w.keys()[0]) if w.size() == 1 else "")
				ids.append(int(key_of[key]))
			for k in [1, 2]:
				var a := _find(parent, ids[0])
				var b := _find(parent, ids[k])
				if a != b:
					parent[a] = b
	var island_bone := {}
	for i in parent.size():
		var root := _find(parent, i)
		if not island_bone.has(root):
			island_bone[root] = vbone[i]
		elif island_bone[root] != vbone[i]:
			island_bone[root] = ""
	# ---- pauldrons: each rigid plate's weighting from where its centre lies (see _move)
	var island_w := {}
	if slot == "shoulders":
		var sums := {}
		for c: Dictionary in cloth:
			var s: Dictionary = c.src
			for t: int in c.tris:
				for k in 3:
					var p: Vector3 = s.verts[t * 3 + k]
					var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
					var root := _find(parent, int(key_of[key]))
					if String(island_bone[root]) != "":
						var e: Array = sums.get(root, [Vector3.ZERO, 0])
						sums[root] = [(e[0] as Vector3) + p, int(e[1]) + 1]
		for root: int in sums:
			var m: Vector3 = sums[root][0] / float(sums[root][1])
			# (the plate's centre carried over as the body carries it, then the undersuit's weights there)
			var on7: Vector3 = _move(body, m, {String(island_bone[root]): 1.0}, "")[0]
			var nb := _nearest_base_w(_dst.body, on7, 0.15)
			var side := "Left" if m.x > 0.0 else "Right"
			var f := clampf((absf(m.x) - (absf(_src.joint("LeftUpperArm").x) - 0.03)) / 0.05, 0.0, 1.0)
			var rule := {side + "UpperArm": 0.4 + 0.4 * f, side + "Shoulder": 0.6 - 0.4 * f}
			# (half the undersuit's weights at its centre, half the shoulder / upper-arm share by how far out it lies)
			var wsum := {}
			for b: String in nb:
				wsum[b] = float(nb[b]) * 0.5
			for b: String in rule:
				wsum[b] = float(wsum.get(b, 0.0)) + float(rule[b]) * (0.5 if not nb.is_empty() else 1.0)
			island_w[root] = wsum
	# ---- move every vertex once
	var moved := {}                                # key -> [position, weights]
	var out_surfaces := []
	var cloth_faces := PackedVector3Array()
	for c: Dictionary in cloth:
		var s: Dictionary = c.src
		var verts := PackedVector3Array()
		var ws := []
		var cols := PackedColorArray()
		for t: int in c.tris:
			for k in 3:
				var p: Vector3 = s.verts[t * 3 + k]
				var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
				if not moved.has(key):
					var root := _find(parent, int(key_of[key]))
					_island_w = island_w.get(root, {})
					moved[key] = _move(body, p, s.w[t * 3 + k], String(island_bone[root]))
					_island_w = {}
					_stats.moved += 1
				verts.append(moved[key][0])
				ws.append(moved[key][1])
				if s.colors != null:
					cols.append(s.colors[t * 3 + k])
		if verts.is_empty():
			continue
		cloth_faces.append_array(verts)
		out_surfaces.append({"name": s.name, "material": s.material, "verts": verts, "w": ws, "colors": cols if s.colors != null else null})
	# ---- the v6 skin of the region, where the cloth leaves it bare
	if slot in REGIONS:
		var cover := TriangleMesh.new()
		var has_cloth := not cloth_faces.is_empty()
		if has_cloth:
			cover.create_from_faces(cloth_faces)
		for s: Dictionary in _dst_base[slot]:
			var verts := PackedVector3Array()
			var ws := []
			var cols := PackedColorArray()
			for t in s.verts.size() / 3:
				var a: Vector3 = s.verts[t * 3]
				var b: Vector3 = s.verts[t * 3 + 1]
				var c: Vector3 = s.verts[t * 3 + 2]
				var n := (c - a).cross(b - a).normalized()
				var mid := (a + b + c) / 3.0
				# (v7: the base layer is an undersuit -- its cloth stays under the garment, lifted clear of it by the refit,
				# so a hole in the garment shows undersuit, not the void; only its skin is taken out where covered)
				var covered := has_cloth and String(s.name).begins_with("Skin")
				# (the strip a region shares with the one above it -- the legs' top over the waist, the feet's over
				# the ankle -- always stays: it is what closes the join with any piece worn there)
				if slot != "torso" and minf(a.y, minf(b.y, c.y)) >= float(JOIN[_dst.body][slot]) - 0.0005:
					covered = false
				if covered:
					for q: Vector3 in [mid, a.lerp(mid, 0.25), b.lerp(mid, 0.25), c.lerp(mid, 0.25)]:
						if cover.intersect_segment(q - n * 0.004, q + n * COVER_REACH).is_empty():
							covered = false
							break
				if not covered:
					for k in 3:
						verts.append(s.verts[t * 3 + k])
						ws.append(s.w[t * 3 + k])
						if s.colors != null:
							cols.append(s.colors[t * 3 + k])
			if not verts.is_empty():
				out_surfaces.append({"name": s.name, "material": s.material, "verts": verts, "w": ws, "colors": cols if s.colors != null else null})
	if slot == "hands":
		out_surfaces = _glove_shell(out_surfaces, _dst.body, part.get("pack_outfit", false))
	if slot == "feet":
		_trim_soles(out_surfaces, _dst.body)
		_drop_bridges(out_surfaces)
	if slot == "torso" or slot == "shoulders":
		_stats["backed"] = int(_stats.get("backed", 0)) + _back_faces(out_surfaces, slot == "shoulders", not part.get("pack_outfit", false))
	if slot in REGIONS:
		_stats["flipped"] = int(_stats.get("flipped", 0)) + _fix_inverted(out_surfaces, _dst)
	if slot == "waist":
		_cap_belt(out_surfaces)
	if slot == "shoulders":
		_cap_near(out_surfaces, PAULDRON_OFF)
	if slot == "legs" or slot == "feet":           # (boots too: the mag-boots' toe caps stood far past Frame B's toes)
		_cap_near(out_surfaces, TROUSER_OFF)
	if slot == "torso":
		# (the vac-suits closer: their hip packs stood out as spikes once Idle turned the hips; the scav jacket's open
		# front needs the usual reach, or the undersuit shows through where it was pulled in)
		_cap_near(out_surfaces, VACSUIT_TORSO_OFF if String(part.get("outfit", "")).begins_with("vacsuit") else TORSO_OFF)
	if out_surfaces.is_empty():
		push_error("[v7] %s: nothing left" % id)
		return null
	return _mesh(id, out_surfaces, _dst)


## Gloves on v7 are SHELLS OF THE UNDERSUIT'S OWN HAND: the base layer's hand (and the forearm faces the glove's cuff
## covers) lifted GLOVE_LIFT along its normals, each face taking the material and colour of the glove face nearest it.
## The glove carried over the v6 way turned its thumb inside out on the Synty hand (inverted faces in the gear fit
## audit, v6's too), and lifting its corners radially folded fingers; a shell of the hand it covers can't do either.
## The glove's own extent decides the shell's: a base face is in only where the glove lies within GLOVE_REACH of it
## (a fingerless glove stays fingerless, a long cuff covers the forearm); a glove over 60% or more of the hand covers
## all of it.
const GLOVE_LIFT := 0.005
const GLOVE_REACH := 0.02
const HAND_KEYS := ["Hand", "LowerArm", "Thumb", "Index", "Middle", "Ring", "Little"]


func _glove_shell(glove: Array, body: String, full := false, hands_only := false) -> Array:
	# the glove's faces, each with its surface and colour
	var gf := PackedVector3Array()
	var g_surf := PackedInt32Array()
	var g_col := PackedColorArray()
	for si in glove.size():
		var sf: Dictionary = glove[si]
		for t in sf.verts.size() / 3:
			for k in 3:
				gf.append(sf.verts[t * 3 + k])
			g_surf.append(si)
			var c := Color.WHITE
			if sf.colors != null and (sf.colors as PackedColorArray).size() > t * 3:
				c = sf.colors[t * 3]
			g_col.append(c)
	if gf.is_empty():
		return glove
	var tm := TriangleMesh.new()
	tm.create_from_faces(gf)
	# the base hand's faces the glove covers
	var cand := []                                     # [p0, p1, p2, w0, w1, w2, surface index, colour, in reach, on the hand, normal]
	var picked := []
	var normals := {}
	for sf: Dictionary in _base6[body]["torso"]:
		if String(sf.name) == "Skin_Plug":
			continue
		for t in sf.verts.size() / 3:
			var best := ""
			var tot := {}
			for k in 3:
				for bn: String in sf.w[t * 3 + k]:
					tot[bn] = float(tot.get(bn, 0.0)) + float(sf.w[t * 3 + k][bn])
			for bn: String in tot:
				if best == "" or tot[bn] > tot[best]:
					best = bn
			if not HAND_KEYS.any(func(k: String) -> bool: return best.contains(k)) or (hands_only and best.contains("LowerArm")):
				continue
			var a: Vector3 = sf.verts[t * 3]
			var b: Vector3 = sf.verts[t * 3 + 1]
			var c: Vector3 = sf.verts[t * 3 + 2]
			var n := (c - a).cross(b - a)
			if n.length() < 1e-12:
				continue
			n = n.normalized()
			var mid := (a + b + c) / 3.0
			var face := -1
			var dist := INF
			for dir: Vector3 in [n, -n]:
				var hit := tm.intersect_ray(mid - dir * 0.002, dir)
				if not hit.is_empty() and mid.distance_to(hit.position) < dist:
					dist = mid.distance_to(hit.position)
					face = int(hit.face_index)
			var on_hand := not best.contains("LowerArm")
			if face < 0:                                    # (nearest glove face any way at all: its look)
				var near := tm.intersect_ray(mid + n * 0.1, -n)
				face = int(near.face_index) if not near.is_empty() else 0
				dist = INF
			cand.append([a, b, c, sf.w[t * 3], sf.w[t * 3 + 1], sf.w[t * 3 + 2], g_surf[face], g_col[face], dist <= GLOVE_REACH, on_hand, n])
	# a glove over most of the hand covers all of it (a lumpier source hand left a few faces out of reach: holes)
	var hand_n := 0
	var hand_in := 0
	for f: Array in cand:
		if f[9]:
			hand_n += 1
			hand_in += int(f[8])
	var whole := full or (hand_n > 0 and float(hand_in) / hand_n >= 0.6)
	for f: Array in cand:
		if not (f[8] or (whole and f[9])):
			continue
		picked.append(f)
		for p: Vector3 in [f[0], f[1], f[2]]:
			var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
			normals[key] = (normals.get(key, Vector3.ZERO) as Vector3) + (f[10] as Vector3)
	if picked.is_empty():
		push_error("[v7] glove shell: the glove covers none of the hand")
		return glove
	var out := []
	for si in glove.size():
		out.append({"name": glove[si].name, "material": glove[si].material, "verts": PackedVector3Array(), "w": [],
			"colors": PackedColorArray()})
	for f: Array in picked:
		var o: Dictionary = out[f[6]]
		for k in 3:
			var p: Vector3 = f[k]
			var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
			o.verts.append(p + (normals[key] as Vector3).normalized() * GLOVE_LIFT)
			o.w.append(f[3 + k])
			o.colors.append(f[7])
	return out.filter(func(o: Dictionary) -> bool: return not (o.verts as PackedVector3Array).is_empty())


## A pack torso's hands (the pack's characters wear their gloves as part of the body mesh) lifted HAND_LIFT off: cut
## from soldiers' and spacers' hands, the undersuit's hand showed between their fingers. Bare hands (skin) stay.
const HAND_LIFT := 0.004
func _shell_torso_hands(surfaces: Array, body: String) -> Array:
	var keep := []
	var hands := []
	for sf: Dictionary in surfaces:
		if String(sf.name).begins_with("Skin") or String(sf.name).begins_with("Base_"):
			keep.append(sf)
			continue
		var k := {"name": sf.name, "material": sf.material, "verts": PackedVector3Array(), "w": [], "colors": PackedColorArray() if sf.colors != null else null}
		var h := {"name": sf.name, "material": sf.material, "verts": PackedVector3Array(), "w": [], "colors": PackedColorArray() if sf.colors != null else null}
		for t in sf.verts.size() / 3:
			var tot := {}
			for j in 3:
				for b: String in sf.w[t * 3 + j]:
					tot[b] = float(tot.get(b, 0.0)) + float(sf.w[t * 3 + j][b])
			var best := ""
			for b: String in tot:
				if best == "" or tot[b] > tot[best]:
					best = b
			var to: Dictionary = h if (not best.contains("LowerArm") and HAND_KEYS.any(func(x: String) -> bool: return best.contains(x))) else k
			for j in 3:
				to.verts.append(sf.verts[t * 3 + j])
				to.w.append(sf.w[t * 3 + j])
				if sf.colors != null:
					to.colors.append(sf.colors[t * 3 + j])
		if not k.verts.is_empty():
			keep.append(k)
		if not h.verts.is_empty():
			hands.append(h)
	if hands.is_empty():
		return surfaces
	# the glove's own faces, lifted along their normals (a shell of the undersuit's hand instead folded against the
	# sleeve's cuff: inverted faces)
	var normals := {}
	for h: Dictionary in hands:
		for t in h.verts.size() / 3:
			var a: Vector3 = h.verts[t * 3]
			var n: Vector3 = ((h.verts[t * 3 + 2] as Vector3) - a).cross((h.verts[t * 3 + 1] as Vector3) - a)
			for j in 3:
				var p: Vector3 = h.verts[t * 3 + j]
				var key := Vector3i(roundi(p.x * 20000.0), roundi(p.y * 20000.0), roundi(p.z * 20000.0))
				normals[key] = (normals.get(key, Vector3.ZERO) as Vector3) + n
	for h: Dictionary in hands:
		var vs: PackedVector3Array = h.verts
		for i in vs.size():
			var key := Vector3i(roundi(vs[i].x * 20000.0), roundi(vs[i].y * 20000.0), roundi(vs[i].z * 20000.0))
			# (fading out over the wrist: a corner the forearm carries too stays where the sleeve's cuff meets it, or
			# the lift opened a gap there)
			var hw := 0.0
			var tw := 0.0
			for b: String in h.w[i]:
				tw += float(h.w[i][b])
				if not b.contains("LowerArm") and HAND_KEYS.any(func(x: String) -> bool: return b.contains(x)):
					hw += float(h.w[i][b])
			var f := clampf((hw / maxf(tw, 1e-6) - 0.6) / 0.35, 0.0, 1.0)
			vs[i] = vs[i] + (normals[key] as Vector3).normalized() * HAND_LIFT * f
		h.verts = vs
	return keep + hands


## The pack's own gloves (tools/v7_build_parts.gd: cut from the characters' hands) as shells of the undersuit's hand too.
func _reshell_pack_gloves(v7: Dictionary) -> int:
	var n := 0
	for id: String in v7.parts:
		var part: Dictionary = v7.parts[id]
		if String(part.slot) != "hands" or not part.get("pack_outfit", false) or part.has("refit_from") or part.get("fitted", false):
			continue
		var body := String(part.body)
		_dst = _rig6[body]
		var surfaces := _glove_shell(_read(String(part.scene), _dst.sk), body, true)     # (the pack's gloves are full gloves)
		if not _save(_mesh(id, surfaces, _dst), String(part.scene)):
			push_error("[v7] FAIL reshell %s" % id)
			continue
		part["fitted"] = true
		n += 1
	return n


## Boot soles kept to the base layer's boots: v4's soles are wider and longer than the Synty foot, and their edges lie
## where the foot-bone mapping finds no surface (they kept v4's reach and stood out as fins either side -- "floating"
## and "spike" in the gear fit audit). Below SOLE_TOP (sole surfaces; anything else below UPPER_TOP) each vertex stays within the undersuit boot's own width at that
## point along the foot (1 cm slices, per side) and its toe / heel, plus SOLE_MARGIN.
const SOLE_TOP := 0.12
const UPPER_TOP := 0.05
const SOLE_MARGIN := 0.012


func _trim_soles(surfaces: Array, body: String) -> void:
	var ext := {}                                    # side -> slice -> [min x, max x]; side -> "z" -> [min z, max z]
	for sf: Dictionary in _base6[body]["feet"]:
		for vi in sf.verts.size():
			var v: Vector3 = sf.verts[vi]
			if v.y > SOLE_TOP:
				continue
			var side := _side_of(sf.w[vi])
			if side == "":
				continue
			if not ext.has(side):
				ext[side] = {"z": [INF, -INF]}
			var sl := int(floor(v.z / 0.01))
			var e: Array = ext[side].get(sl, [INF, -INF])
			ext[side][sl] = [minf(e[0], v.x), maxf(e[1], v.x)]
			ext[side].z = [minf(ext[side].z[0], v.z), maxf(ext[side].z[1], v.z)]
	for sf: Dictionary in surfaces:
		var vs: PackedVector3Array = sf.verts
		# (a sole surface up to SOLE_TOP; the rest -- uppers -- only right down by the ground: trimming a low boot's top
		# pinched it inside the trouser leg)
		var top := SOLE_TOP if String(sf.name).to_lower().contains("sole") or String(sf.name).begins_with("Pack_") else UPPER_TOP
		for i in vs.size():
			var v := vs[i]
			if v.y > top:
				continue
			# (by where it is when clear of the midline -- the pack skins a left toe cap to the right toes -- and by its
			# bones near it: an inner sole edge by the sign of x was clamped onto the other foot)
			var side := ("L" if v.x > 0.0 else "R") if absf(v.x) > 0.03 else _side_of(sf.w[i])
			if not ext.has(side):
				continue
			var zr: Array = ext[side].z
			v.z = clampf(v.z, float(zr[0]) - SOLE_MARGIN, float(zr[1]) + SOLE_MARGIN)
			var sl := int(floor(v.z / 0.01))
			var e: Variant = null
			for k in [0, -1, 1, -2, 2]:                  # (the nearest slice the boot has)
				if ext[side].has(sl + k):
					e = ext[side][sl + k]
					break
			if e != null:
				v.x = clampf(v.x, float(e[0]) - SOLE_MARGIN, float(e[1]) + SOLE_MARGIN)
			vs[i] = v
		sf.verts = vs


## Faces the mapping folded over (an instep where the shin's and the foot's frames meet): a face that points in towards
## the bone carrying it while nothing of the garment lies further out over it is seen from outside back first --
## "inverted" in the gear fit audit. Its winding is turned. (A thick shell's inner faces have the outer layer over them
## and stay.) Returns how many were turned.
func _fix_inverted(surfaces: Array, rig: Rig) -> int:
	var all := PackedVector3Array()
	for sf: Dictionary in surfaces:
		all.append_array(sf.verts)
	var tm := TriangleMesh.new()
	tm.create_from_faces(all)
	var n := 0
	for sf: Dictionary in surfaces:
		# (only the garment's own faces: the undersuit's kept under it -- Base_*, skin -- are the body's, as made; turned,
		# the crotch's downward faces read as floating)
		if String(sf.name).begins_with("Base_") or String(sf.name).begins_with("Skin"):
			continue
		var vs: PackedVector3Array = sf.verts
		for t in vs.size() / 3:
			var a := vs[t * 3]
			var b := vs[t * 3 + 1]
			var c := vs[t * 3 + 2]
			var nrm := (c - a).cross(b - a)
			if nrm.length() < 1e-10:
				continue
			nrm = nrm.normalized()
			var mid := (a + b + c) / 3.0
			var bone := ""
			var tot := {}
			for k in 3:
				for bn: String in sf.w[t * 3 + k]:
					tot[bn] = float(tot.get(bn, 0.0)) + float(sf.w[t * 3 + k][bn])
			for bn: String in tot:
				if bone == "" or tot[bn] > tot[bone]:
					bone = bn
			if not bone.contains("LowerArm") and HAND_KEYS.any(func(x: String) -> bool: return bone.contains(x)):
				continue                                # (hands: glove shells, outward by construction)
			var f: Variant = rig.frame(bone) if Rig.group_of(bone) != "torso" else null
			var axis: Vector3
			if f != null:
				axis = (f[0] as Vector3) + (f[1] as Vector3) * clampf((mid - f[0]).dot(f[1]), 0.0, f[2])
			else:
				var j := rig.trunk()
				var i := 0
				while i < j.size() - 2 and mid.y > j[i + 1].y:
					i += 1
				axis = j[i].lerp(j[i + 1], clampf((mid.y - j[i].y) / maxf(j[i + 1].y - j[i].y, 1e-4), 0.0, 1.0))
				axis.y = mid.y
			# outward from the bone's axis, and from the undersuit's nearest point where there is one close (round the arm's
			# root -- an armpit's underside -- the axis runs past it sideways): either way facing in, nothing of the
			# garment over it that way
			var outs := []
			if (mid - axis).length() > 1e-4:
				outs.append((mid - axis).normalized())
			var nb := _nearest_base_point(rig.body, mid, 0.08) if _slot == "torso" else Vector3.INF
			if nb != Vector3.INF and mid.distance_to(nb) > 0.003:
				outs.append((mid - nb).normalized())
			var turn := false
			for out: Vector3 in outs:
				if nrm.dot(out) <= -0.5 and tm.intersect_ray(mid + out * 0.001, out).is_empty():
					turn = true
					break
			if not turn:
				continue
			vs[t * 3 + 1] = c
			vs[t * 3 + 2] = b
			var w1 = sf.w[t * 3 + 1]
			sf.w[t * 3 + 1] = sf.w[t * 3 + 2]
			sf.w[t * 3 + 2] = w1
			if sf.colors != null and (sf.colors as PackedColorArray).size() > t * 3 + 2:
				var cs: PackedColorArray = sf.colors
				var c1 := cs[t * 3 + 1]
				cs[t * 3 + 1] = cs[t * 3 + 2]
				cs[t * 3 + 2] = c1
				sf.colors = cs
			n += 1
		sf.verts = vs
	return n


## A belt hugs the waist: no part of it more than BELT_OFF off the undersuit, seen from the trunk's column (v4's ring
## rows kept their height above v4's fuller hips and bridged Frame B's narrower waist 8 cm out -- "floating").
const BELT_OFF := 0.05


func _cap_belt(surfaces: Array) -> void:
	var j := _dst.trunk()
	for sf: Dictionary in surfaces:
		var vs: PackedVector3Array = sf.verts
		for i in vs.size():
			var p := vs[i]
			var k := 0
			while k < j.size() - 2 and p.y > j[k + 1].y:
				k += 1
			var a: Vector3 = j[k].lerp(j[k + 1], clampf((p.y - j[k].y) / maxf(j[k + 1].y - j[k].y, 1e-4), 0.0, 1.0))
			a.y = p.y
			var q := Vector3(p.x - a.x, 0.0, p.z - a.z)
			var rho := q.length()
			if rho < 1e-4:
				continue
			var h := _dst.radius("Hips", a, q / rho)
			if h.is_empty() or float(h[0]) < MIN_RADIUS:
				continue
			if rho > float(h[0]) + BELT_OFF:
				vs[i] = a + q / rho * (float(h[0]) + BELT_OFF)
		sf.verts = vs


## No part of a piece more than `off` from the undersuit's nearest point: a pauldron's rim (PAULDRON_OFF: the Frontier
## Guard plates' flared tops stood off the shoulder once Idle brought the arm down), a trouser's crotch (TROUSER_OFF:
## made for a lower crotch, a gusset hung between Frame B's thighs).
const PAULDRON_OFF := 0.055
const TROUSER_OFF := 0.045
## (a jacket's trim, a vac-suit's chest packs: kept within this of the undersuit)
const TORSO_OFF := 0.065
const VACSUIT_TORSO_OFF := 0.055


func _cap_near(surfaces: Array, off: float) -> void:
	_nearest_base_w(_dst.body, Vector3.ZERO)          # (builds the grid)
	var grid: Dictionary = _grid[_dst.body]
	for sf: Dictionary in surfaces:
		var vs: PackedVector3Array = sf.verts
		for i in vs.size():
			var p := vs[i]
			var side := _side_of(sf.w[i])
			var c := Vector3i(floori(p.x / 0.05), floori(p.y / 0.05), floori(p.z / 0.05))
			var best := Vector3.INF
			var bd := INF
			for dx in range(-2, 3):
				for dy in range(-2, 3):
					for dz in range(-2, 3):
						for e: Array in grid.get(c + Vector3i(dx, dy, dz), []):
							# (its own side's undersuit only: a boot's inner edge pulled towards the other foot's
							# nearest point ended between the feet)
							if side != "" and e[2] != "" and e[2] != side:
								continue
							var d := p.distance_squared_to(e[0])
							if d < bd:
								bd = d
								best = e[0]
			if best != Vector3.INF and sqrt(bd) > off:
				vs[i] = best + (p - best).normalized() * off
		sf.verts = vs


## Cloth round the arm's root folds as Idle lowers the arm (and at rest under it, the armpit), a jacket's hem round
## the hips' sides where its layers meet: there -- and on a
## pauldron, all of it -- each garment face gets a reversed twin 1 mm behind it, so a fold still shows a front face,
## never the see-through back of one. Returns the twins made.
func _back_faces(surfaces: Array, all_of_it: bool, hem := true) -> int:
	var arm := _dst.joint("LeftUpperArm")
	var n := 0
	for sf: Dictionary in surfaces:
		if String(sf.name).begins_with("Base_") or String(sf.name).begins_with("Skin"):
			continue
		var vs: PackedVector3Array = sf.verts
		var add_v := PackedVector3Array()
		var add_w := []
		var add_c := PackedColorArray()
		var colored: bool = sf.colors != null and (sf.colors as PackedColorArray).size() == vs.size()
		for t in vs.size() / 3:
			var a := vs[t * 3]
			var b := vs[t * 3 + 1]
			var c := vs[t * 3 + 2]
			var mid := (a + b + c) / 3.0
			var at_arm := absf(mid.x) > 0.5 * absf(arm.x) and absf(mid.x) < 1.4 * absf(arm.x) and absf(mid.y - arm.y) < 0.17
			# (and a jacket's hem band round the hips' sides: it folds where its layers meet as Idle turns the hips)
			var at_hem := hem and mid.y < float(JOIN[_dst.body].legs) + 0.2 and absf(mid.x) > 0.08   # (ours: the pack's
			# open jacket fronts showed the twins through as holes)
			if not all_of_it and not at_arm and not at_hem:
				continue
			var nrm := (c - a).cross(b - a)
			if nrm.length() < 1e-10:
				continue
			var off := -nrm.normalized() * 0.001
			add_v.append_array(PackedVector3Array([a + off, c + off, b + off]))
			add_w.append_array([sf.w[t * 3], sf.w[t * 3 + 2], sf.w[t * 3 + 1]])
			if colored:
				add_c.append_array(PackedColorArray([sf.colors[t * 3], sf.colors[t * 3 + 2], sf.colors[t * 3 + 1]]))
			n += 1
		vs.append_array(add_v)
		sf.verts = vs
		(sf.w as Array).append_array(add_w)
		if colored:
			var cs: PackedColorArray = sf.colors
			cs.append_array(add_c)
			sf.colors = cs
	return n


## Boots never cross the body's midline: a triangle with corners well out on both sides is a sheet stretched between
## the feet (Frame B's vac-suit boots had twenty, from the pack's own cut) and goes.
func _drop_bridges(surfaces: Array) -> void:
	for sf: Dictionary in surfaces:
		var vs: PackedVector3Array = sf.verts
		var nv := PackedVector3Array()
		var nw := []
		var nc := PackedColorArray()
		for t in vs.size() / 3:
			var xs := [vs[t * 3].x, vs[t * 3 + 1].x, vs[t * 3 + 2].x]
			if xs.min() < -0.03 and xs.max() > 0.03:
				continue
			for k in 3:
				nv.append(vs[t * 3 + k])
				nw.append(sf.w[t * 3 + k])
				if sf.colors != null and (sf.colors as PackedColorArray).size() > t * 3 + k:
					nc.append(sf.colors[t * 3 + k])
		sf.verts = nv
		sf.w = nw
		if sf.colors != null:
			sf.colors = nc


## "L" / "R": the side of the body a vertex's weights carry it on ("" for neither).
static func _side_of(w: Dictionary) -> String:
	var l := 0.0
	var r := 0.0
	for b: String in w:
		if b.begins_with("Left"):
			l += float(w[b])
		elif b.begins_with("Right"):
			r += float(w[b])
	return "L" if l > r and l > 0.0 else "R" if r > 0.0 else ""


func _find(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## A vertex on v6: [position, {v6 bone: weight}].
func _move(body: String, p: Vector3, w: Dictionary, rigid: String) -> Array:
	if w.is_empty():                                # (a vertex no bone moves: the pelvis)
		w = {"Hips": 1.0}
	# (a vertex well to one side carried by the other side's bones -- the pack's own skinning has a left toe cap on
	# RightToes -- went across with them and stretched a sheet between the feet: those weights dropped)
	if absf(p.x) > 0.005:                           # (Frame B's toe tips stand 2 cm off the midline)
		var mine := "Left" if p.x > 0.0 else "Right"
		var other := "Right" if mine == "Left" else "Left"
		var kept := {}
		for b: String in w:
			if not b.begins_with(other):
				kept[b] = w[b]
		if not kept.is_empty() and kept.size() < w.size():
			w = kept
		elif kept.is_empty():                         # (all the other side's: its mirror on this side)
			for b: String in w:
				kept[mine + b.trim_prefix(other)] = w[b]
			w = kept
	var pos := Vector3.ZERO
	var named := {}
	var total := 0.0
	var top := ""
	var top_w := -1.0
	var top_res := []
	for bone: String in w:
		var to := _bone6(body, bone)
		var res := _move_bone(body, bone, to, p)
		var wt := float(w[bone])
		pos += (res[0] as Vector3) * wt
		total += wt
		named[to] = float(named.get(to, 0.0)) + wt
		if wt > top_w:
			top_w = wt
			top = bone
			top_res = res
	pos /= total
	# cloth that lay on v4's skin lies clear of v6's (blending several bones' answers can leave it under an edge)
	# (its height over v4's skin seen the same way -- from the nearest point of the bone that carries it most -- is
	# kept as the least height over v6's)
	# (seen from every bone that carries a good share of it: one bone's view of a vertex by another bone's joint -- a
	# boot's front seen from the foot -- can be blind to the skin right under it)
	var outside := true                             # (outside v4's skin from every one of those bones' views...)
	var seen := false
	var near := INF                                 # (...and how close it comes to it)
	for bone: String in w:
		if float(w[bone]) >= 0.1 * total:
			var up4 := _probe(_src, bone, p)
			if not up4.is_empty():
				outside = outside and up4[0] - up4[1] >= -0.002
				seen = true
				near = minf(near, absf(up4[0] - up4[1]))
	if seen and outside and near < FIT_FAR:
		for pass_i in 2:
			for bone: String in w:
				if float(w[bone]) >= 0.1 * total:
					pos = _clear(body, _bone6(body, bone), pos, MIN_LIFT)
	# (round the arm's root -- the armpit, the shoulder's tip -- the ray from the trunk meets the torso's side, which
	# the trunk carries, and v4's measure there often fails, while the cloth lies on the arm's root, which the upper
	# arm carries: there the nearest undersuit point's weights outright, or the cloth stands off as a wing once Idle
	# lowers the arm; a rigid strap there too)
	if _slot == "torso":
		var arm := _dst.joint("LeftUpperArm")
		if absf(pos.x) > 0.5 * absf(arm.x) and absf(pos.y - arm.y) < 0.16:
			var nb := _nearest_base_w(_dst.body, pos, 0.1)
			if not nb.is_empty():
				return [pos, nb]
	# (a pauldron's outer half, past the shoulder joint, rides the upper arm as the deltoid under it does: on the collar
	# bone it stayed out in the air when Idle lowered the arm; a rigid plate takes one weighting, its centre's, or it
	# folds)
	if _slot == "shoulders" and not _island_w.is_empty():
		return [pos, _island_w]
	if _slot == "shoulders":
		var arm := _dst.joint("LeftUpperArm")
		var side := "Left" if pos.x > 0.0 else "Right"
		var f := clampf((absf(pos.x) - (absf(arm.x) - 0.03)) / 0.05, 0.0, 1.0)
		if f > 0.0:
			return [pos, {side + "UpperArm": 0.4 + 0.4 * f, side + "Shoulder": 0.6 - 0.4 * f}]
	if rigid != "":
		return [pos, {_bone6(body, rigid): 1.0}]
	if _slot == "accessory":                        # (an NPC accessory keeps the weights it was built with: a skirt
		return [pos, named]                          # rides the Hips at its waist by design, build_npc_gear.py)
	# weights: the v6 skin's under it where it lies on the body, v4's own (by bone name) where it stands off it
	if near >= FIT_FAR:
		return [pos, named]
	var sw := _skin_under(body, w, pos)
	if sw.is_empty() and _slot == "torso":           # (boots: the Civilian's are carried by its toes -- soles took that)
		# (no skin found the ray way -- a T-pose shoulder's tip past the arm's root: it kept the trunk's v4 weights and
		# stood off as a wing once Idle lowered the arm) the nearest undersuit point's, within NEAR_REACH
		sw = _nearest_base_w(_dst.body, pos)
	if sw.is_empty():
		return [pos, named]
	var k := smoothstep(FIT_NEAR, FIT_FAR, near)
	var out := {}
	var s_tot := 0.0
	for nm: String in sw:
		s_tot += float(sw[nm])
	for nm: String in sw:
		out[nm] = float(sw[nm]) / s_tot * (1.0 - k)
	for nm: String in named:
		out[nm] = float(out.get(nm, 0.0)) + float(named[nm]) / total * k
	return [pos, out]


## [distance of `pos` from the nearest point of `bone`'s segment (the trunk: its column), the skin's distance that
## way, that point, the direction], or [] where there is no skin that way.
func _probe(rig: Rig, bone: String, pos: Vector3, spread := false) -> Array:
	var origin: Vector3
	if Rig.group_of(bone) == "head" or bone == "Root":
		return []
	if Rig.group_of(bone) == "torso":
		var j := rig.trunk()
		var i := 0
		while i < j.size() - 2 and pos.y > j[i + 1].y:
			i += 1
		origin = j[i].lerp(j[i + 1], clampf((pos.y - j[i].y) / (j[i + 1].y - j[i].y), 0.0, 1.0))
		origin.y = pos.y
	else:
		var f: Variant = rig.frame(bone)
		if f == null:
			return []
		origin = f[0] + f[1] * clampf((pos - f[0]).dot(f[1]), 0.0, f[2])
	var v := pos - origin
	var dist := v.length()
	if dist < 1e-4:
		return []
	var all: TriangleMesh = rig.meshes["all"]
	var hit := all.intersect_ray(origin, v / dist)
	_stats.rays += 1
	if hit.is_empty():
		return []
	var layers := Rig.layers_of(bone)
	for i in 6:                                     # (the outermost of the body's own layers, as Rig.radius)
		var more := all.intersect_ray((hit.position as Vector3) + v / dist * 0.0005, v / dist)
		if more.is_empty() or origin.distance_to(more.position) > origin.distance_to(hit.position) + layers:
			break
		hit = more
	var skin := origin.distance_to(hit.position)
	if skin > Rig.JOIN_REACH or skin < MIN_RADIUS:
		return []
	if spread:                                      # (the highest skin close round that direction: the hard edges)
		var d := v / dist
		var t := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var b := d.cross(t)
		for k in 4:
			var dd := (d + (t * cos(PI * k / 2.0) + b * sin(PI * k / 2.0)) * FAN).normalized()
			var side := (rig.meshes["all"] as TriangleMesh).intersect_ray(origin, dd)
			_stats.rays += 1
			if not side.is_empty():
				var r := origin.distance_to(side.position)
				if r > skin and r < skin + 0.02:
					skin = r
	return [dist, skin, origin, v / dist, int(hit.face_index), hit.position]


## The v6 skin's weights under `pos` ({}: no skin found): seen from the bones that carry it, strongest first, then
## (cloth over an arm's root that only the trunk carries) from that side's upper arm.
func _skin_under(body: String, w: Dictionary, pos: Vector3) -> Dictionary:
	var r6: Rig = _dst
	var bones := w.keys()
	bones.sort_custom(func(x: String, y: String) -> bool: return float(w[x]) > float(w[y]))
	var tried := {}
	for bone: String in bones + [("Left" if pos.x > 0.0 else "Right") + "UpperArm"]:
		var to := _bone6(body, bone)
		if tried.has(to):
			continue
		tried[to] = true
		var up := _probe(r6, to, pos)
		if up.is_empty() or absf(up[0] - up[1]) > FIT_FAR:
			continue
		var fi: int = up[4]
		var bc := Geometry3D.get_triangle_barycentric_coords(up[5], r6.all_faces[fi * 3], r6.all_faces[fi * 3 + 1], r6.all_faces[fi * 3 + 2])
		var sw := {}
		for k in 3:
			var wk: Dictionary = r6.weights["all"][fi * 3 + k]
			for nm: String in wk:
				sw[nm] = float(sw.get(nm, 0.0)) + float(wk[nm]) * clampf(bc[k], 0.0, 1.0)
		return sw
	return {}


## `pos` at least `lift` outside the v6 skin, seen from the nearest point of the bone that carries it.
func _clear(body: String, bone: String, pos: Vector3, lift: float) -> Vector3:
	var up := _probe(_dst, bone, pos, true)
	if up.is_empty() or up[0] >= up[1] + lift:
		return pos
	return (up[2] as Vector3) + (up[3] as Vector3) * (float(up[1]) + lift)


func _mesh(id: String, surfaces: Array, r6: Rig) -> MeshInstance3D:
	var by_name := {}
	var order := []
	for s: Dictionary in surfaces:
		if not by_name.has(s.name):
			by_name[s.name] = {"material": s.material, "verts": PackedVector3Array(), "w": [], "colors": PackedColorArray(), "colored": false}
			order.append(s.name)
		var g: Dictionary = by_name[s.name]
		for i in s.verts.size():
			g.verts.append(s.verts[i])
			g.w.append(s.w[i])
			g.colors.append(s.colors[i] if s.colors != null else Color.WHITE)
		g.colored = g.colored or s.colors != null
	var mesh := ArrayMesh.new()
	for nm: String in order:
		var g: Dictionary = by_name[nm]
		var n: int = g.verts.size()
		if n < 3:                                   # (a surface emptied -- boot bridges dropped -- adds nothing)
			continue
		var norms := PackedVector3Array()
		var bidx := PackedInt32Array()
		var bw := PackedFloat32Array()
		norms.resize(n)
		bidx.resize(n * 4)
		bw.resize(n * 4)
		for t in n / 3:
			var a: Vector3 = g.verts[t * 3]
			var nrm: Vector3 = (g.verts[t * 3 + 2] - a).cross(g.verts[t * 3 + 1] - a).normalized()
			for k in 3:
				norms[t * 3 + k] = nrm
		for i in n:
			var w: Dictionary = g.w[i]
			var pairs := []
			for b: String in w:
				pairs.append([float(w[b]), r6.sk.find_bone(b)])
			pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			var tot := 0.0
			for j in mini(4, pairs.size()):
				tot += float(pairs[j][0])
			for j in mini(4, pairs.size()):
				bidx[i * 4 + j] = int(pairs[j][1])
				bw[i * 4 + j] = float(pairs[j][0]) / tot
		var scaled := PackedVector3Array()
		scaled.resize(n)
		var index := PackedInt32Array()
		index.resize(n)
		for i in n:
			var v: Vector3 = g.verts[i]
			scaled[i] = Vector3(v.x, -v.z, v.y) * MESH_SCALE          # (rest pose -> mesh space: +Z up)
			norms[i] = Vector3(norms[i].x, -norms[i].z, norms[i].y)
			index[i] = i
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = scaled
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_BONES] = bidx
		arr[Mesh.ARRAY_WEIGHTS] = bw
		arr[Mesh.ARRAY_COLOR] = g.colors
		arr[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := ((g.material as Material).duplicate() if g.material else StandardMaterial3D.new()) as Material
		mat.resource_name = nm
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var mi := MeshInstance3D.new()
	mi.name = id
	mi.mesh = mesh
	mi.skin = _skin6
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
