extends SceneTree
## Gear fit check (headless): godot --headless --path . -s res://tools/verify_gear_fit.gd [-- <debug_image_dir> [<only>]]
## (<only>: just the pieces whose part id contains it -- debugging one piece)
## Every body gear piece (the starter sets, the ragged line and the gear families: torso, legs, feet, gloves, pauldrons,
## helmet, belt -- class "gear", and every part a gear item wears: v7's pack families) on both
## frames, worn by the default character (the rest of the bare base body, face, hair), in the rest pose and in Idle
## (skinned on the CPU: what the game shows). Each piece is "rendered" from 8 angles round the body: an orthographic grid of rays (1 cm apart) over the piece, against physics trimeshes of the
## garment and the body, back faces culled as the part shader culls them. Per piece it counts:
##  - holes: pixels (in blobs or cracks) showing body skin behind where the garment's surface is (HOLE_DEPTH ..
##    HOLE_MAX_DEPTH behind it), with garment on both sides of it (left and right, or above and below, within
##    HOLE_REACH) -- an open hole, a gap over the chest, a missing or flipped face the body shows through. The
##    garment on each side has to be on the same part of the body as the skin: a forearm or hand hanging beside a
##    jacket's hem is skin next to garment, not skin showing through it (LIMB: faces skinned to the forearm, the
##    hand or the fingers; a hole in a sleeve or a glove is still skin with limb garment round it)
##  - inverted faces: the garment's back faces seen from outside with the body, nothing or the far side of the garment
##    behind them -- see-through (clusters, not the odd grazing ray at a cuff)
##  - spikes: garment standing more than SPIKE proud of three quarters of the garment round it, all round it garment
##    (shards, spikes; not a sleeve's cuff seen end on round the arm)
##  - floating: garment with no body surface within FLOAT of it (pieces hanging off the body); a rigid accessory of the
##    v7 pack (part "pack_gear": hats, helmets, pauldrons, pouches -- a brim or a flap stands off by design) floats when
##    one of its separate pieces comes nowhere within TOUCH of the body
## and fails a piece over the limits. Overlays (pauldrons, helmets) skip the hole test, and gloves do in Idle (the
## thigh shows between the fingers of a hand at rest); gloves skip the spike test (a thumb or finger pointing at a view
## is a long protrusion by nature). With a debug dir, each view of a failing piece is written as an image (garment
## grey by depth, body tan, holes red, inverted faces magenta, spikes / floating yellow).

## Sandboxed (never the player's saves), a fixed clock and a seeded RNG (tools/test_env.gd)
const TestEnv := preload("res://tools/test_env.gd")

const VIEWS := 8
const STEP := 0.01
const HOLE_REACH := 5            # px
const HOLE_DEPTH := 0.005        # m: the skin must be this far behind the garment round it
## ...and no further than this (m): skin further behind is a limb seen past the garment's edge (a hand hanging by
## the hip behind a hem), not skin showing through a hole in it
const HOLE_MAX_DEPTH := 0.05
const SPIKE := 0.03
## a spike's surroundings: garment within this depth behind it (further back is another surface: a far sleeve)
const BEHIND := 0.10
## a back face met at a shallower angle than this (|cos|) is a grazing ray along a hem or cuff, not a flipped face
const GRAZING := 0.35
## a back face only shows as a hole when what's behind it is body, nothing, or garment this far back (m)
const SEE_THROUGH := 0.02
const FLOAT := 0.07
## Limits per piece (summed over the views): px = cm^2
const MAX_HOLES := 6
## A face is on the limb when most of it is skinned to a bone whose name has one of these in it
const LIMB_BONES := ["LowerArm", "Hand", "Thumb", "Index", "Middle", "Ring", "Little"]
const LIMB := "|limb"
const MAX_INVERTED := 6
const MAX_SPIKES := 4
const MAX_FLOATING := 4
const GARMENT := 1
const BODY := 2
## the base part the piece replaces: never drawn, but the body the garment sits on
const REF := 4
const SLOTS := ["torso", "legs", "feet", "hands", "shoulders", "headwear", "waist", "back"]
## Pieces laid over the body that don't claim to cover it (a pauldron's plate over a bare shoulder, a helmet over the
## hair): no hole test
const OVERLAYS := ["shoulders", "headwear", "waist", "back"]
## Designed spikes and horns (the gear families' Rat_Spike / Chitin_Spine surfaces: solid cones by construction) are
## left out of the audit -- the spike test is for shards, not for a Cinder Rat's pauldron spikes.
const DESIGNED_SPIKES := ["Rat_Spike", "Chitin_Spine"]

var _ok := true
var _debug := ""
var _only := ""


func _initialize() -> void:
	if not TestEnv.start(self, "verify_gear_fit", ""):
		return
	var a := OS.get_cmdline_user_args()
	_debug = a[0] if a.size() > 0 else ""
	_only = a[1] if a.size() > 1 else ""
	if _debug != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_debug))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[gear_fit]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	var failed := []
	var total := 0
	var worn := {}
	for gid: String in GearCatalog.data().get("items", {}):
		var att: Dictionary = GearCatalog.item(gid).get("attach", {})
		if String(att.get("type", "")) == "region":
			for b: String in att.get("parts", {}):
				worn[CharacterParts.migrated(String(att.parts[b]))] = true
	for body in CharacterParts.body_types():
		for idle in [false, true]:
			var pose := "Idle" if idle else "rest pose"
			print("[gear_fit] ---- %s, %s" % [CharacterParts.data().body_types[body].display_name, pose])
			var base: Dictionary = await _posed(CharacterAppearance.default_for(body), idle)
			for id: String in CharacterParts.data().parts:
				var p := CharacterParts.part(id)
				var slot := String(p.slot)
				# (class "gear", and any part a gear item wears: v7's pack pieces are npc_only parts the pack families use)
				# (and the named NPCs' own garments, made region pieces the slim way: tools/v7_slim_npc_gear.gd)
				var npc_region: bool = p.get("class") == "npc_gear" and p.get("slim", false) and slot in CharacterParts.BASE_SLOTS
				if p.body != body or not (p.get("class") == "gear" or worn.has(id) or npc_region) or not slot in SLOTS or (_only != "" and not id.contains(_only)):
					continue
				var look := CharacterAppearance.default_for(body)
				look.set(slot, id)
				var parts: Dictionary = await _posed(look, idle)
				var others := {}
				for other: String in parts:
					if other != id:
						others[other] = parts[other]
				var under: Dictionary = base.get(CharacterParts.base_part(body, slot), {}) if slot in CharacterParts.BASE_SLOTS else {}
				var garment: Dictionary = (parts.get(id, {}) as Dictionary).duplicate()
				for m in garment.keys():
					if String(m).get_slice(":", 0) in DESIGNED_SPIKES:
						garment.erase(m)
				# A region piece shaped the Synty way (the pack's own outfit cut, on its own frame: tools/v7_slim_gear.gd's
				# starters and families, the pack families' pieces) IS that region of the body: its own skin (an open
				# collar's neck, bare forearms) is the piece, not body showing through it, and what stands off the
				# undersuit (a chest plate, a coat's tails) is the pack's design, not a fit error -- no float test.
				# Nor is there an undersuit under it to measure against (it is drawn nowhere: rays between the knees met the
				# reference's fatter knees), and what shows at its edges -- the head's neck in a suit's collar ring, the
				# trousers' waistband under a hem -- is the neighbouring region, not a hole: no hole test. A real hole in the
				# piece's own closed surface shows its back faces, which the inverted-face test still counts, as it does
				# spikes; the joins between regions are verify_creator's seam check.
				var synty: bool = slot in CharacterParts.BASE_SLOTS and (p.has("slim_from") or npc_region or (p.get("pack_outfit", false) and not p.has("refit_from")))
				if synty:
					for m in garment.keys():
						if _is_body(String(m)):
							garment["Piece_" + String(m)] = garment[m]
							garment.erase(m)
				var r: Dictionary = await _audit("%s_%s" % [id, "idle" if idle else "rest"], garment, others, {} if synty else under,
					not synty and not slot in OVERLAYS and not (idle and slot == "hands"), slot != "hands",
					(TOUCH_HEAD if slot == "headwear" else TOUCH) if p.get("pack_gear", false) else 0.0, not synty)
				total += 1
				var ok: bool = r.pixels > 0 and r.holes <= MAX_HOLES and r.inverted <= MAX_INVERTED and r.spikes <= MAX_SPIKES and r.floating <= MAX_FLOATING
				print("[gear_fit]     %s %-22s holes %4d  inverted %4d  spikes %4d  floating %4d" % ["ok  " if ok else "BAD ", id, r.holes, r.inverted, r.spikes, r.floating])
				if not ok:
					failed.append("%s (%s)" % [id, pose])
					var where: Array = r.where.keys()
					where.sort_custom(func(a: String, b: String) -> bool: return r.where[a] > r.where[b])
					print("[gear_fit]          ", ", ".join(where.slice(0, 8).map(func(k: String) -> String: return "%s: %d" % [k, r.where[k]])))
	_check(failed.is_empty(), "%d gear piece checks (every piece on both frames, rest pose and Idle, 8 views each): no holes the body shows through, no inverted faces, no spikes or floating pieces%s" % [
		total, (": %s" % [failed]) if not failed.is_empty() else ""])
	print("[gear_fit] all ok: %s" % _ok)
	quit(0 if _ok else 1)


## Every part of the look `app`, posed (Idle at 0.6 s, else the rest pose) and skinned on the CPU (the bone weights,
## the skin's bind poses and the skeleton's posed bones: the headless renderer doesn't skin), in metres with z up and
## the model facing -y: {part id: {material: faces}}.
func _posed(app: CharacterAppearance, idle: bool) -> Dictionary:
	var model := CharacterBuilder.build(app)
	root.add_child(model)
	if idle:
		var ap := AnimationPlayer.new()
		model.add_child(ap)
		ap.root_node = ap.get_path_to(model)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(&"Idle")
		ap.seek(0.6, true)
		ap.pause()
	await process_frame
	await process_frame
	var out := {}
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	for n in sk.get_children():
		var mi := n as MeshInstance3D
		if mi == null or not mi.visible or not mi.has_meta(&"part_id"):
			continue
		# each skin bind: mesh space -> world, posed
		var binds: Array[Transform3D] = []
		var skin := mi.skin
		var bind_count := skin.get_bind_count() if skin else sk.get_bone_count()
		for bi in bind_count:
			var bone := bi
			var bind := Transform3D.IDENTITY
			if skin:
				bone = skin.get_bind_bone(bi)
				if bone < 0:
					bone = sk.find_bone(skin.get_bind_name(bi))
				bind = skin.get_bind_pose(bi)
			else:
				bind = sk.get_bone_global_rest(bi).affine_inverse()
			binds.append(sk.global_transform * sk.get_bone_global_pose(bone) * bind if bone >= 0 else mi.global_transform)
		var limb_bind := PackedByteArray()
		limb_bind.resize(bind_count)
		for bi in bind_count:
			var bone := bi
			if skin:
				bone = skin.get_bind_bone(bi)
				if bone < 0:
					bone = sk.find_bone(skin.get_bind_name(bi))
			var bone_name := sk.get_bone_name(bone) if bone >= 0 else ""
			for part: String in LIMB_BONES:
				if bone_name.contains(part):
					limb_bind[bi] = 1
		var mats := {}
		var m := mi.mesh as ArrayMesh
		for si in m.get_surface_count():
			var a := m.surface_get_arrays(si)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var per := bones.size() / maxi(v.size(), 1)
			var posed := PackedVector3Array()
			posed.resize(v.size())
			var on_limb := PackedByteArray()
			on_limb.resize(v.size())
			for k in v.size():
				if per == 0:
					posed[k] = mi.global_transform * v[k]
					continue
				var p := Vector3.ZERO
				var limb_weight := 0.0
				for j in per:
					var wt := weights[k * per + j]
					if wt > 0.0:
						p += (binds[bones[k * per + j]] * v[k]) * wt
						limb_weight += wt * limb_bind[bones[k * per + j]]
				posed[k] = p
				on_limb[k] = 1 if limb_weight > 0.5 else 0
			var src := m.surface_get_material(si)
			var mat := String(src.resource_name) if src else "?"
			# (the faces on the forearm and hand apart from the rest: `mat` and `mat + LIMB`)
			var split := [mats.get(mat, PackedVector3Array()), mats.get(mat + LIMB, PackedVector3Array())]
			for f in idx.size() / 3:
				var limb := 1 if on_limb[idx[f * 3]] + on_limb[idx[f * 3 + 1]] + on_limb[idx[f * 3 + 2]] >= 2 else 0
				for c in 3:
					var p := posed[idx[f * 3 + c]]
					split[limb].append(Vector3(-p.x, p.z, p.y))           # (y up, facing -z) -> (z up, facing -y)
			for limb in 2:
				if not (split[limb] as PackedVector3Array).is_empty():
					mats[mat + (LIMB if limb == 1 else "")] = split[limb]
		out[String(mi.get_meta(&"part_id"))] = mats
	model.free()
	return out


static func _is_body(mat: String) -> bool:
	return mat.begins_with("Skin") or mat.begins_with("Cloth_Secondary_Underwear") or mat in ["Eye", "Brow", "Scar", "Glow"] \
		or mat.begins_with("Hair") or mat.begins_with("FacialHair") or mat.begins_with("Eyebrows")


func _shape(faces: PackedVector3Array, layer: int, what: String) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	sb.set_meta(&"what", what)
	var cs := CollisionShape3D.new()
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(faces)
	sh.backface_collision = true
	cs.shape = sh
	sb.add_child(cs)
	return sb


## The counts for the piece `tag` ({material: faces}, posed) worn over the parts `others` (shown: {part: {material:
## faces}}) and `under` (the base part it replaces: never drawn, the body the garment should cover), and the materials
## behind them.
func _audit(tag: String, own: Dictionary, others: Dictionary, under: Dictionary, holes_count := true, spikes_count := true,
		rigid := 0.0, float_count := true) -> Dictionary:
	var stage := Node3D.new()
	root.add_child(stage)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for mat: String in own:
		if _is_body(mat):
			stage.add_child(_shape(own[mat], BODY, "own " + mat))
		else:
			stage.add_child(_shape(own[mat], GARMENT, mat))
			for v in own[mat]:
				lo = lo.min(v)
				hi = hi.max(v)
	for o: String in others:
		for mat: String in others[o]:
			stage.add_child(_shape(others[o][mat], BODY, o + (LIMB if mat.ends_with(LIMB) else "")))
	for mat: String in under:
		stage.add_child(_shape(under[mat], REF, "under"))
	await physics_frame
	await physics_frame
	var ss := stage.get_world_3d().direct_space_state
	var centre := (lo + hi) * 0.5
	var radius := Vector2(hi.x - lo.x, hi.y - lo.y).length() * 0.5 + 0.05
	var out := {"holes": 0, "inverted": 0, "spikes": 0, "floating": 0, "pixels": 0, "where": {}}
	if lo.x == INF:
		stage.queue_free()
		return out
	for view in VIEWS:
		var ang := TAU * view / VIEWS
		var outward := Vector3(-sin(ang), -cos(ang), 0)       # view 0: from the front (-y)
		var right := Vector3(cos(ang), -sin(ang), 0)
		var w := int(ceil(radius * 2.0 / STEP)) + 6
		var h := int(ceil((hi.z - lo.z) / STEP)) + 6
		var origin := centre + outward * (radius + 0.5) - right * (w * 0.5 * STEP) + Vector3(0, 0, lo.z - 3 * STEP - centre.z)
		# per pixel: what's seen (0 nothing, GARMENT, BODY; back faces culled) and its depth, the nearest garment face of
		# either facing, the body under it (shown or not), and what the seen / nearest garment face is
		var vis := PackedByteArray()
		var vis_d := PackedFloat32Array()
		var any_g := PackedFloat32Array()
		var body_d := PackedFloat32Array()
		var names := []
		var limb := PackedByteArray()           # what's seen is on the forearm / hand
		limb.resize(w * h)
		var facing := PackedFloat32Array()      # how squarely the nearest garment face meets the ray (1 = head on)
		vis.resize(w * h)
		vis_d.resize(w * h)
		any_g.resize(w * h)
		facing.resize(w * h)
		body_d.resize(w * h)
		names.resize(w * h)
		var far := (radius + 0.5) * 2.0 + 0.5
		for y in h:
			for x in w:
				var from := origin + right * (x * STEP) + Vector3(0, 0, y * STEP)
				var to := from - outward * far
				var i := y * w + x
				var r := _ray(ss, from, to, GARMENT | BODY, false)
				vis[i] = 0 if r.is_empty() else (r.collider as CollisionObject3D).collision_layer
				vis_d[i] = INF if r.is_empty() else from.distance_to(r.position)
				names[i] = "" if r.is_empty() else String(r.collider.get_meta(&"what"))
				limb[i] = 1 if String(names[i]).ends_with(LIMB) else 0
				var g := _ray(ss, from, to, GARMENT, true)
				any_g[i] = INF if g.is_empty() else from.distance_to(g.position)
				facing[i] = 0.0 if g.is_empty() else absf((g.normal as Vector3).dot(outward))
				if not g.is_empty() and any_g[i] < vis_d[i] - 0.001:
					names[i] = String(g.collider.get_meta(&"what"))
				var b := _ray(ss, from, to, BODY | REF, false)
				body_d[i] = INF if b.is_empty() else from.distance_to(b.position)
		var flags := PackedByteArray()          # 1 hole, 2 inverted, 3 spike / floating
		flags.resize(w * h)
		var inv := PackedByteArray()
		inv.resize(w * h)
		for i in w * h:
			# (a back face in front of the garment's own front face hides nothing: the garment still shows)
			inv[i] = 1 if any_g[i] < vis_d[i] - 0.001 and facing[i] > GRAZING and (vis[i] != GARMENT or vis_d[i] - any_g[i] > SEE_THROUGH) else 0
			out.pixels += 1 if vis[i] == GARMENT else 0
		for y in h:
			for x in w:
				var i := y * w + x
				if vis[i] != GARMENT:
					# skin, or nothing where the body should be, in an opening of the garment
					if holes_count and (vis[i] == BODY or body_d[i] < INF) and _hole(vis, vis_d, limb, w, h, x, y, minf(vis_d[i], body_d[i])):
						flags[i] = 1
					elif inv[i] == 1 and _neighbours(inv, w, h, x, y) >= 3:
						flags[i] = 2
					continue
				if inv[i] == 1 and _neighbours(inv, w, h, x, y) >= 3:
					flags[i] = 2
					continue
				if body_d[i] == INF or _neighbours_class(vis, w, h, x, y, GARMENT) < 8:
					continue
				var off := body_d[i] - vis_d[i]
				if float_count and off > FLOAT and not _near_body(ss, origin + right * (x * STEP) + Vector3(0, 0, y * STEP) - outward * vis_d[i]):
					flags[i] = 3
					out.floating += 1
					_tally(out, "floating", names[i])
					if _debug != "" and out.floating <= 4:     # (debugging: where, and what's behind it)
						print("[gear_fit]          floating at %s (view %d): garment %.3f m along the ray, body behind at %.3f" % [
							origin + right * (x * STEP) + Vector3(0, 0, y * STEP) - outward * vis_d[i], view, vis_d[i], body_d[i]])
					continue
				# a spike / shard: this point of the garment stands well proud of most of the garment round it
				var around := []
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						var xx := x + dx
						var yy := y + dy
						if (dx != 0 or dy != 0) and xx >= 0 and yy >= 0 and xx < w and yy < h:
							var j := yy * w + xx
							# (garment more than BEHIND further back is another surface -- the far arm's sleeve seen past a
							# hem's edge -- not the one a shard stands out of; a shard that long is also FLOAT off the body)
							if vis[j] == GARMENT and vis_d[j] - vis_d[i] < BEHIND:
								around.append(vis_d[j])
				# (the documented exception: a sleeve's cuff seen end on round the arm -- in the rest pose the arms stand out
				# sideways, and the views along them (from the side) look down the sleeves past the shoulder)
				var along_arm := tag.ends_with("_rest") and absf(outward.x) > 0.9 					and absf((origin + right * (x * STEP) - outward * vis_d[i]).x) > 0.22
				if spikes_count and around.size() >= 22 and not along_arm:
					around.sort()
					if float(around[around.size() / 4]) - vis_d[i] > SPIKE:
						flags[i] = 3
						out.spikes += 1
						_tally(out, "spike", names[i])
						if _debug != "" and out.spikes <= 4:
							print("[gear_fit]          spike at %s (view %d)" % [origin + right * (x * STEP) + Vector3(0, 0, y * STEP) - outward * vis_d[i], view])
		# (holes in blobs or cracks: a lone pixel at a silhouette is a grazing ray)
		var holes := PackedByteArray()
		holes.resize(w * h)
		for i in w * h:
			holes[i] = 1 if flags[i] == 1 else 0
		for y in h:
			for x in w:
				var i := y * w + x
				if flags[i] == 1:
					if _neighbours(holes, w, h, x, y) >= 2:
						out.holes += 1
						_tally(out, "hole", "view %d z %.1f" % [view, snappedf(origin.z + y * STEP, 0.1)])
					else:
						flags[i] = 0
				elif flags[i] == 2:
					out.inverted += 1
					_tally(out, "inverted", names[i])
		if _debug != "":
			_image(vis, vis_d, flags, w, h).save_png(_debug.path_join("%s_view%d.png" % [tag, view]))
	if rigid > 0.0:
		# a rigid accessory (the pack's hats, helmets, pauldrons, pouches): a hat's brim or a pouch's flap stands well off
		# the body by design, so it floats when one of its separate pieces -- a pouch, a pauldron, the hat -- comes
		# nowhere within TOUCH of the body
		out.floating = 0
		for k in out.where.keys():
			if String(k).begins_with("floating"):
				out.where.erase(k)
		var loose := _loose_islands(ss, own, rigid)
		out.floating = loose * (MAX_FLOATING + 1)
		if loose > 0:
			_tally(out, "floating", "%d separate piece(s) not touching the body" % loose)
	stage.queue_free()
	await physics_frame
	return out


## Rigid accessories: how many of the garment's separate pieces (islands of faces sharing corners) have no body surface
## within TOUCH of any corner, nor lie on a piece that does (their bounds 2 cm apart or less).
const TOUCH := 0.03
## (headwear: a helmet's shell or a space helmet's bubble stands further off the head)
const TOUCH_HEAD := 0.06
func _loose_islands(ss: PhysicsDirectSpaceState3D, own: Dictionary, reach := TOUCH) -> int:
	var pts := PackedVector3Array()
	for mat: String in own:
		if not _is_body(mat):
			pts.append_array(own[mat])
	var key_of := {}
	var parent := PackedInt32Array()
	var vid := PackedInt32Array()
	for p in pts:
		var k := Vector3i(roundi(p.x * 2000.0), roundi(p.y * 2000.0), roundi(p.z * 2000.0))
		if not key_of.has(k):
			key_of[k] = parent.size()
			parent.append(parent.size())
		vid.append(int(key_of[k]))
	var find := func(i: int) -> int:
		while parent[i] != i:
			i = parent[i]
		return i
	for t in pts.size() / 3:
		for j in [1, 2]:
			var a: int = find.call(vid[t * 3])
			var b: int = find.call(vid[t * 3 + j])
			if a != b:
				parent[a] = b
	var touching := {}
	var roots := {}
	_sphere.radius = reach
	for i in pts.size():
		var r: int = find.call(vid[i])
		roots[r] = true
		if touching.has(r):
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = _sphere
		q.transform = Transform3D(Basis.IDENTITY, pts[i])
		q.collision_mask = BODY | REF
		if not ss.intersect_shape(q, 1).is_empty():
			touching[r] = true
	if _debug != "":
		for r: int in roots:
			if touching.has(r):
				continue
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			var n := 0
			for i in pts.size():
				if find.call(vid[i]) == r:
					lo = lo.min(pts[i])
					hi = hi.max(pts[i])
					n += 1
			var near := INF
			for rad: float in [0.05, 0.1, 0.2, 0.4]:
				_sphere.radius = rad
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = _sphere
				q.transform = Transform3D(Basis.IDENTITY, (lo + hi) * 0.5)
				q.collision_mask = BODY | REF
				if not ss.intersect_shape(q, 1).is_empty():
					near = rad
					break
			print("[gear_fit]          loose piece: %d corners, %s .. %s, body within %.2f m of its centre" % [n, lo, hi, near])
		_sphere.radius = reach
	# a piece on another that touches (a pack's side pocket, a pouch's flap) touches through it: their bounds, 2 cm
	# wider, overlap (corner to corner can be far apart across a big flat face)
	var box := {}
	for i in pts.size():
		var r: int = find.call(vid[i])
		if not box.has(r):
			box[r] = AABB(pts[i], Vector3.ZERO)
		box[r] = (box[r] as AABB).expand(pts[i])
	var grew := true
	while grew:
		grew = false
		for r: int in box:
			if touching.has(r):
				continue
			for o: int in touching.keys():
				if (box[r] as AABB).grow(0.02).intersects((box[o] as AABB).grow(0.02)):
					touching[r] = true
					grew = true
					break
	return roots.size() - touching.size()


func _tally(out: Dictionary, kind: String, what: String) -> void:
	var k := "%s %s" % [kind, what]
	out.where[k] = int(out.where.get(k, 0)) + 1


## Some body surface within FLOAT of `p` (a sphere overlap against the body trimesh).
var _sphere := SphereShape3D.new()
func _near_body(ss: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	_sphere.radius = FLOAT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _sphere
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.collision_mask = BODY | REF
	return not ss.intersect_shape(q, 1).is_empty()


func _ray(ss: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, back: bool) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.hit_back_faces = back
	return ss.intersect_ray(q)


## A pixel at depth `me` with garment in front of it on both sides (left and right, or above and below), the garment
## on the same part of the body as the pixel (limb or not).
func _hole(vis: PackedByteArray, d: PackedFloat32Array, limb: PackedByteArray, w: int, h: int, x: int, y: int, me: float) -> bool:
	var mine := limb[y * w + x]
	var side := func(dx: int, dy: int) -> bool:
		for k in range(1, HOLE_REACH + 1):
			var xx := x + dx * k
			var yy := y + dy * k
			if xx < 0 or yy < 0 or xx >= w or yy >= h:
				return false
			var j := yy * w + xx
			if vis[j] == GARMENT:
				return limb[j] == mine and d[j] < me - HOLE_DEPTH and d[j] > me - HOLE_MAX_DEPTH
		return false
	return (side.call(-1, 0) and side.call(1, 0)) or (side.call(0, -1) and side.call(0, 1))


func _neighbours(m: PackedByteArray, w: int, h: int, x: int, y: int) -> int:
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var xx := x + dx
			var yy := y + dy
			if (dx != 0 or dy != 0) and xx >= 0 and yy >= 0 and xx < w and yy < h and m[yy * w + xx] == 1:
				n += 1
	return n


func _neighbours_class(m: PackedByteArray, w: int, h: int, x: int, y: int, c: int) -> int:
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var xx := x + dx
			var yy := y + dy
			if (dx != 0 or dy != 0) and xx >= 0 and yy >= 0 and xx < w and yy < h and m[yy * w + xx] == c:
				n += 1
	return n


func _image(vis: PackedByteArray, d: PackedFloat32Array, flags: PackedByteArray, w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var i := y * w + x
			var c := Color(0.1, 0.1, 0.12)
			if vis[i] == GARMENT:
				c = Color(0.55, 0.57, 0.6).darkened(clampf((d[i] - 0.4) * 1.2, 0.0, 0.7))
			elif vis[i] == BODY:
				c = Color(0.85, 0.7, 0.55).darkened(clampf((d[i] - 0.4) * 1.2, 0.0, 0.7))
			match flags[i]:
				1: c = Color(1, 0.1, 0.1)
				2: c = Color(1, 0, 1)
				3: c = Color(1, 0.9, 0)
			img.set_pixel(x, h - 1 - y, c)
	img.resize(w * 4, h * 4, Image.INTERPOLATE_NEAREST)
	return img
