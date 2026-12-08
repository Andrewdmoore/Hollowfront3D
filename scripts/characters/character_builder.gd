class_name CharacterBuilder
extends RefCounted
## Builds a character model from a CharacterAppearance: the body type's skeleton scene (assets/characters/bodies/,
## %GeneralSkeleton with humanoid bones: plays the shared animation library) plus one skinned part per slot
## ("Part_<slot>" under the skeleton: the face, hair, facial hair, brows, scar, eyewear, face paint, piercing, headwear
## and the outfit; CharacterParts), one "Acc_<id>" per accessory (an NPC look's rigid pieces, each skinned to one
## humanoid bone), RelaxedHands (free hands' fingers gently curled) and Posture (PostureModifier: standing up straight);
## the skeleton gets the v3 proportions (_proportions: shoulders drawn in, a slightly larger head); every body is its
## frame's neutral one (no body sliders, no shape keys). Every part surface
## gets a tintable shader material (assets/shaders/character_part.gdshader) made from its original flat colour; its
## role comes from the colour's name:
##   skin (Skin*), scar (Scar: the skin tone, reddened), eye (Eye: the eye colour), glow (Glow: lit in the eye colour),
##   hair (Hair*), facial_hair (FacialHair*, Moustache: its colour, else the hair colour), brows (Brow, Eyebrows: their
##   colour, else the hair colour); an outfit part's other colours are primary / secondary / accent (in order);
##   anything else on a head piece keeps its colour (fixed: paint, metal, leather, hats).
## Clothing parts ("colors": "named": the base layer and gear clothing) say their roles by material name instead:
## Cloth_Primary* / Cloth_Secondary* take the outfit primary / secondary (the creator's starter outfit colours), Trim the
## worn item's rarity colour, Patch gets cleaner with its rarity (set_layers' tiers), Skin* the skin tone, the rest keep
## their colour.
## The model is scaled to the roster height and faces -Z, like CharacterCatalog models.
##
## Hiding (headwear and gear): a headwear piece's "hides" and set_layers()' hides take out "hair" (its "hair_under" --
## a buzz cut -- shows instead under a hat, if there was hair), "facial_hair", "face" (the face and everything on it;
## "head" means the same) and "headwear" (equipped headgear covers the cosmetic headwear).
## Gear layering (CharacterGear drives it): set_layers(model, overrides, hides) puts gear over the creator's choices --
## overrides: slot -> part id shown instead (a chest piece replacing the torso), or "" to hide that slot; tiers: slot ->
## the rarity tier of the item worn there (its Trim / Patch look) -- and set_layers(model, {}, []) restores the
## appearance exactly.

const SHADER := preload("res://assets/shaders/character_part.gdshader")
## Slots "face" hides (the face and what sits on it).
const FACE_GROUP: Array[String] = ["head", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing"]

## Proportions on the skeleton (every part, worn piece and held item follows through its skin / bone): metres each
## side's Shoulder (clavicle) and UpperArm joints are drawn in towards the spine (v3 narrowed the shoulders; v4's
## rounder deltoids and broader chest, tools/blender/gear/base_body_lib.py, take back a third of it for a square
## silhouette), and the Head bone's scale (v4: ~9% bigger, stylized; hair, faces and headgear all scale with it).
const SHOULDER_IN := {"masculine": [0.008, 0.008], "feminine": [0.0055, 0.0055]}
const HEAD_SCALE := 1.09

## body type -> rest height of its template outfit (the scale every look of that body type gets)
static var _body_height := {}


## A new model for `app`, scaled to `height` (default: the roster's [defaults] height), facing -Z. Null if the
## appearance's body type is unknown.
static func build(app: CharacterAppearance, height := -1.0) -> Node3D:
	var path := CharacterParts.body_scene(app.body_type)
	if path == "" or not ResourceLoader.exists(path):
		push_error("CharacterBuilder: unknown body type '%s'" % app.body_type)
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.set_meta(&"appearance", app)
	model.set_meta(&"layers", {"overrides": {}, "hides": []})
	_proportions(model.get_node("%GeneralSkeleton") as Skeleton3D, app.body_type)
	# (before any HandGrip: a held item's fist still wins. On the Synty hands it finds no Little finger and does nothing:
	# their relaxed pose is baked into the Synty clip library instead, SyntyHands)
	var relax := RelaxedHands.new()
	relax.name = "RelaxedHands"
	model.get_node("%GeneralSkeleton").add_child(relax)
	relax.owner = model
	var posture := PostureModifier.new()           # (before the sitting / emote poses and stances added later)
	posture.name = "Posture"
	model.get_node("%GeneralSkeleton").add_child(posture)
	posture.owner = model
	_sync_parts(model)
	apply_colors(model)
	if height <= 0.0:
		height = float(CharacterCatalog.get_value("defaults", "height", 1.8))
	model.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * height / body_height(app.body_type))
	return model


## Moves the rest pose to the v3 proportions (SHOULDER_IN, HEAD_SCALE) and the pose with it. The shared clips only
## key rotations (and the hips' position), so the new joint positions and the head's scale hold while they play.
static func _proportions(sk: Skeleton3D, body: String) -> void:
	if sk == null or sk.has_meta(&"v3_proportions"):
		return
	sk.set_meta(&"v3_proportions", true)
	var inward: Array = SHOULDER_IN.get(body, [0.0, 0.0])
	for s in [["Left", 1.0], ["Right", -1.0]]:
		for k in 2:
			var i := sk.find_bone(String(s[0]) + ["Shoulder", "UpperArm"][k])
			if i < 0:
				continue
			var parent := sk.get_bone_parent(i)
			var to_local := sk.get_bone_global_rest(parent).basis.orthonormalized().inverse() if parent >= 0 else Basis()
			var rest := sk.get_bone_rest(i)
			rest.origin += to_local * Vector3(-float(s[1]) * float(inward[k]), 0.0, 0.0)
			sk.set_bone_rest(i, rest)
			sk.set_bone_pose_position(i, rest.origin)
	var head := sk.find_bone("Head")
	if head >= 0:
		var rest := sk.get_bone_rest(head)
		rest.basis = rest.basis.orthonormalized() * Basis.from_scale(Vector3.ONE * HEAD_SCALE)
		sk.set_bone_rest(head, rest)
		sk.set_bone_pose_scale(head, Vector3.ONE * HEAD_SCALE)


## Shows `app` on an existing model of the same body type (parts swapped where they differ, colours applied). A different body type needs a new model (build()).
static func set_appearance(model: Node3D, app: CharacterAppearance) -> void:
	model.set_meta(&"appearance", app)
	_sync_parts(model)
	apply_colors(model)


static func appearance_of(model: Node3D) -> CharacterAppearance:
	return model.get_meta(&"appearance") if model and model.has_meta(&"appearance") else null


## Gear over the creator's choices (see the class doc); the same call with {} / [] restores the appearance.
static func set_layers(model: Node3D, overrides: Dictionary, hides: Array, tiers: Dictionary = {}) -> void:
	model.set_meta(&"layers", {"overrides": overrides.duplicate(), "hides": hides.duplicate(), "tiers": tiers.duplicate()})
	_sync_parts(model)
	apply_colors(model)


## The part id showing in `slot` now ("" if none / hidden).
static func shown_part(model: Node3D, slot: String) -> String:
	var p := _part_node(model, slot)
	return String(p.get_meta(&"part_id", "")) if p and p.visible else ""


## Is the character's own hair showing (not hidden, not swapped for the hair worn under a hat)?
static func hair_visible(model: Node3D) -> bool:
	var app := appearance_of(model)
	return app != null and app.hair != "" and shown_part(model, "hair") == app.hair


static func facial_hair_visible(model: Node3D) -> bool:
	var app := appearance_of(model)
	return app != null and app.facial_hair != "" and shown_part(model, "facial_hair") == app.facial_hair


## Tints of the model's appearance on every part surface.
static func apply_colors(model: Node3D) -> void:
	var app := appearance_of(model)
	var hair := app.hair_color
	var colors := {
		"skin": app.skin_tone, "hair": hair, "eye": app.eye_color,
		"facial_hair": app.facial_hair_color if app.facial_hair_color.a > 0.0 else hair,
		"brows": app.brow_color if app.brow_color.a > 0.0 else hair,
		"scar": Color(app.skin_tone.r * 0.8 + 0.08, app.skin_tone.g * 0.6, app.skin_tone.b * 0.58, app.skin_tone.a),
		"primary": app.outfit_primary, "secondary": app.outfit_secondary, "accent": app.outfit_accent,
	}
	var tiers: Dictionary = model.get_meta(&"layers", {}).get("tiers", {})
	var nodes := {}
	for slot in CharacterParts.SLOTS:
		nodes[slot] = _part_node(model, slot)
	for p in accessory_nodes(model):
		nodes[p.name] = p
	for slot: String in nodes:
		var p: MeshInstance3D = nodes[slot]
		if p == null:
			continue
		var tier := String(tiers.get(slot, "standard_issue"))
		for i in p.get_surface_override_material_count():
			var m := p.get_surface_override_material(i) as ShaderMaterial
			if m == null:
				continue
			var role := String(m.get_meta(&"role", ""))
			match role:
				"trim":
					m.set_shader_parameter("tint", trim_tint(tier))
				"patch":
					m.set_shader_parameter("tint", patch_tint(tier))
				_:
					m.set_shader_parameter("tint", colors.get(role, Color(1, 1, 1, 0)))
			if role == "glow":
				var e: Color = app.eye_color if app.eye_color.a > 0.0 else m.get_meta(&"emission", Color(0.25, 0.9, 1.0))
				m.set_shader_parameter("emission", e)


## A clothing Trim surface in `tier`: the rarity's trim colour, muted (worn gear, not fancy); Standard-Issue as made.
static func trim_tint(tier: String) -> Color:
	if tier == "standard_issue" or tier == "":
		return Color(1, 1, 1, 0)
	var c: Array = GearCatalog.tier(tier).get("trim", {}).get("color", [0.5, 0.5, 0.5])
	var col := Color(c[0], c[1], c[2]).lerp(Color(0.3, 0.29, 0.27), 0.35)
	col.a = 0.85
	return col


## A clothing Patch surface in `tier`: cleaner, lighter canvas the rarer the item.
static func patch_tint(tier: String) -> Color:
	var i := maxi(0, Item.RARITY_IDS.values().find(tier))
	return Color(0.62, 0.58, 0.5, 0.12 * i)


## The rest height of `body`'s template outfit (cached).
static func body_height(body: String) -> float:
	if not _body_height.has(body):
		var tpl := CharacterAppearance.default_for(body)
		var m := (load(CharacterParts.body_scene(body)) as PackedScene).instantiate() as Node3D
		var sk := m.get_node("%GeneralSkeleton")
		for id in tpl.part_ids():                     # the raw parts are enough to measure (no tint materials)
			var mi := (load(String(CharacterParts.part(id).scene)) as PackedScene).instantiate() as MeshInstance3D
			mi.skeleton = NodePath("..")
			sk.add_child(mi)
		_body_height[body] = CharacterCatalog.rest_height_of(m)
		m.free()
	return _body_height[body]


# ------------------------------------------------------------------ parts

## Makes every slot show what the appearance + layers say: the override part if any, else the appearance's part, minus
## what headwear / gear hides. A body region (torso, legs, feet) with nothing in it shows the bare base body's piece.
static func _sync_parts(model: Node3D) -> void:
	var app := appearance_of(model)
	var layers: Dictionary = model.get_meta(&"layers", {"overrides": {}, "hides": []})
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var hides: Array = layers.hides.duplicate()
	var hw := CharacterParts.part(app.headwear) if app.headwear != "" and not hides.has("headwear") \
		and not layers.overrides.has("headwear") else {}
	hides.append_array(hw.get("hides", []))
	var face_hidden := hides.has("face") or hides.has("head")
	for slot in CharacterParts.SLOTS:
		var want := String(app.get(slot))
		var visible := true
		if layers.overrides.has(slot):
			want = String(layers.overrides[slot])
			if want == "":
				visible = false
				want = String(app.get(slot))
		if slot in CharacterParts.BASE_SLOTS and want == "":       # nothing worn there: the bare base body (NPCs too)
			want = CharacterParts.base_part(app.body_type, slot)
			visible = true
		match slot:
			"hair":
				if hides.has("hair"):
					var under := String(hw.get("hair_under", ""))
					if want != "" and under != "" and not layers.hides.has("hair") and not face_hidden:
						want = under                # (hair under a hat: the buzz cut)
					else:
						visible = false
			"facial_hair":
				visible = visible and not hides.has("facial_hair")
			"headwear":
				visible = visible and (not hw.is_empty() or (layers.overrides.has("headwear") and want != ""))
		if face_hidden and slot in FACE_GROUP:
			visible = false
		var cur := _part_node(model, slot)
		if cur and String(cur.get_meta(&"part_id", "")) != want:
			sk.remove_child(cur)
			_free_part(cur)
			cur = null
		if cur == null and want != "":
			cur = _make_part(want)
			if cur:
				cur.name = "Part_" + slot
				sk.add_child(cur)
				cur.owner = model
		if cur:
			cur.visible = visible
	# the accessories: one part each, kept in step with the look
	for old in accessory_nodes(model):
		if not String(old.get_meta(&"part_id", "")) in app.accessories:
			sk.remove_child(old)
			_free_part(old)
	for id in app.accessories:
		if sk.get_node_or_null("Acc_" + id) == null:
			var acc := _make_part(id)
			if acc:
				acc.name = "Acc_" + id
				sk.add_child(acc)
				acc.owner = model


## Frees a part, its override materials and mesh let go first. (Freed as is, its own ShaderMaterials die before its
## render instance does, and the next update of that instance reads the dead materials: "Parameter "material" is null"
## in material_storage. Seen on parts swapped before the model ever entered the tree, e.g. a Cinder Rat's outfit under gear.)
static func _free_part(part: MeshInstance3D) -> void:
	for i in part.get_surface_override_material_count():
		part.set_surface_override_material(i, null)
	part.material_override = null
	part.mesh = null
	part.free()


## The accessory parts on a model (Acc_<id>), in the look's order.
static func accessory_nodes(model: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var sk := model.get_node_or_null("%GeneralSkeleton")
	if sk:
		for c in sk.get_children():
			if c is MeshInstance3D and String(c.name).begins_with("Acc_"):
				out.append(c)
	return out


static func _part_node(model: Node3D, slot: String) -> MeshInstance3D:
	var sk := model.get_node_or_null("%GeneralSkeleton")
	return sk.get_node_or_null("Part_" + slot) as MeshInstance3D if sk else null


## A part's mesh instance with its tintable materials (null if the id is unknown).
static func _make_part(id: String) -> MeshInstance3D:
	var p := CharacterParts.part(id)
	if p.is_empty() or not ResourceLoader.exists(String(p.scene)):
		push_error("CharacterBuilder: unknown part '%s'" % id)
		return null
	var mi := (load(String(p.scene)) as PackedScene).instantiate() as MeshInstance3D
	mi.skeleton = NodePath("..")               # skinned to the %GeneralSkeleton it's added under (binds by bone name)
	mi.set_meta(&"part_id", id)
	var outfit := String(p.slot) in CharacterParts.OUTFIT_SLOTS
	var named := String(p.get("colors", "")) == "named"
	var outfit_index := 0
	for i in mi.mesh.get_surface_count():
		var base := mi.mesh.surface_get_material(i) as BaseMaterial3D
		var mat_name := base.resource_name if base else ""
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("base_color", base.albedo_color if base else Color(0.8, 0.8, 0.8))
		m.set_shader_parameter("roughness", base.roughness if base else 0.8)
		m.set_shader_parameter("metallic", base.metallic if base else 0.0)
		var role := "fixed"
		var shade := 1.0
		if mat_name.begins_with("Skin"):
			role = "skin"
			shade = 0.85 if mat_name.contains("Dark") else 1.0
		elif mat_name == "Scar":
			role = "scar"
		elif mat_name == "Eye":
			role = "eye"
		elif mat_name == "Glow":
			role = "glow"
		elif mat_name.begins_with("FacialHair") or mat_name == "Moustache":
			role = "facial_hair"
			shade = 0.8 if mat_name.contains("Stubble") else 1.0
		elif mat_name == "Brow" or mat_name == "Eyebrows":
			role = "brows"
			shade = 0.8
		elif mat_name.begins_with("Hair"):
			role = "hair"
			shade = 0.75 if mat_name.contains("Dark") else (0.82 if mat_name.contains("Shaved") else 1.0)
		elif named:
			role = "primary" if mat_name.begins_with("Cloth_Primary") else "secondary" if mat_name.begins_with("Cloth_Secondary") 				else {"Trim": "trim", "Patch": "patch"}.get(mat_name, "fixed")
		elif outfit:
			role = ["primary", "secondary"][outfit_index] if outfit_index < 2 else "accent"
			outfit_index += 1
		if base and base.emission_enabled:
			m.set_meta(&"emission", base.emission)
			m.set_shader_parameter("emission", base.emission)
			m.set_shader_parameter("emission_energy", maxf(base.emission_energy_multiplier, 1.0) * 1.5)
		m.set_shader_parameter("shade", shade)
		m.set_meta(&"role", role)
		m.resource_name = "%s:%s" % [mat_name, role]
		mi.set_surface_override_material(i, m)
	return mi
