class_name CharacterBuilder
extends RefCounted
## Builds a character model from a CharacterAppearance: the body type's skeleton scene (assets/characters/bodies/,
## %GeneralSkeleton with humanoid bones: plays the shared animation library) plus one skinned part per slot
## ("Part_<slot>" under the skeleton, from assets/characters/parts/). Every part surface gets a tintable shader material
## (assets/shaders/character_part.gdshader) made from its original flat colour; its role comes from the colour's name:
## skin (Skin*), hair (Hair*, Eyebrows, Moustache), fixed (Eye, Visor, and a head part's other colours: eyes, lips,
## hats) or outfit (the rest of a torso / legs / feet / back part, in order: primary, secondary, accent). The model is scaled to the roster height and faces -Z, like CharacterCatalog models.
##
## Gear layering (CharacterGear drives it): set_layers(model, overrides, hides) puts gear over the creator's choices --
## overrides: slot -> part id shown instead (a chest piece replacing the torso), or "" to hide that slot; hides:
## "hair" (helmets) / "head" -- and set_layers(model, {}, []) restores the appearance exactly.

const SHADER := preload("res://assets/shaders/character_part.gdshader")
const FIXED := ["Eye", "Visor"]
const HAIR := ["Eyebrows", "Moustache"]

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
	_sync_parts(model)
	apply_colors(model)
	if height <= 0.0:
		height = float(CharacterCatalog.get_value("defaults", "height", 1.8))
	model.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * height / body_height(app.body_type))
	return model


## Shows `app` on an existing model of the same body type (parts swapped where they differ, colours applied). A different
## body type needs a new model (build()).
static func set_appearance(model: Node3D, app: CharacterAppearance) -> void:
	model.set_meta(&"appearance", app)
	_sync_parts(model)
	apply_colors(model)


static func appearance_of(model: Node3D) -> CharacterAppearance:
	return model.get_meta(&"appearance") if model and model.has_meta(&"appearance") else null


## Gear over the creator's choices (see the class doc); the same call with {} / [] restores the appearance.
static func set_layers(model: Node3D, overrides: Dictionary, hides: Array) -> void:
	model.set_meta(&"layers", {"overrides": overrides.duplicate(), "hides": hides.duplicate()})
	_sync_parts(model)
	apply_colors(model)


## The part id showing in `slot` now ("" if none / hidden).
static func shown_part(model: Node3D, slot: String) -> String:
	var p := _part_node(model, slot)
	return String(p.get_meta(&"part_id", "")) if p and p.visible else ""


## Is hair showing on the head part?
static func hair_visible(model: Node3D) -> bool:
	var head := _part_node(model, "head")
	if head == null or not head.visible:
		return false
	for i in head.get_surface_override_material_count():
		var m := head.get_surface_override_material(i) as ShaderMaterial
		if m and m.get_meta(&"role", "") == "hair" and float(m.get_shader_parameter("hidden")) < 0.5:
			return true
	return false


## Skin / hair / outfit tints of the model's appearance on every part surface (and gear hides).
static func apply_colors(model: Node3D) -> void:
	var app := appearance_of(model)
	var hides: Array = model.get_meta(&"layers", {}).get("hides", [])
	for slot in CharacterParts.SLOTS:
		var p := _part_node(model, slot)
		if p == null:
			continue
		for i in p.get_surface_override_material_count():
			var m := p.get_surface_override_material(i) as ShaderMaterial
			if m == null:
				continue
			var tint := Color(1, 1, 1, 0)
			match String(m.get_meta(&"role", "")):
				"skin":
					tint = app.skin_tone
				"hair":
					tint = app.hair_color
				"primary":
					tint = app.outfit_primary
				"secondary":
					tint = app.outfit_secondary
				"accent":
					tint = app.outfit_accent
			m.set_shader_parameter("tint", tint)
			m.set_shader_parameter("hidden", 1.0 if m.get_meta(&"role", "") == "hair" and hides.has("hair") else 0.0)
		if slot == "head":
			p.visible = not hides.has("head") and p.visible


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

## Makes every slot show what the appearance + layers say: the override part if any, else the appearance's part.
static func _sync_parts(model: Node3D) -> void:
	var app := appearance_of(model)
	var layers: Dictionary = model.get_meta(&"layers", {"overrides": {}, "hides": []})
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	for slot in CharacterParts.SLOTS:
		var want := String(app.get(slot))
		var visible := true
		if layers.overrides.has(slot):
			want = String(layers.overrides[slot])
			if want == "":
				visible = false
				want = String(app.get(slot))
		var cur := _part_node(model, slot)
		if cur and String(cur.get_meta(&"part_id", "")) != want:
			sk.remove_child(cur)
			cur.free()
			cur = null
		if cur == null and want != "":
			cur = _make_part(want)
			if cur:
				cur.name = "Part_" + slot
				sk.add_child(cur)
				cur.owner = model
		if cur:
			cur.visible = visible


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
		elif mat_name.begins_with("Hair") or HAIR.has(mat_name):
			role = "hair"
			shade = 0.75 if mat_name == "Eyebrows" else 1.0
		elif not FIXED.has(mat_name) and String(p.slot) != "head":    # (a head's other colours: eyes, lips, hats stay)
			role = ["primary", "secondary"][outfit_index] if outfit_index < 2 else "accent"
			outfit_index += 1
		m.set_shader_parameter("shade", shade)
		m.set_meta(&"role", role)
		m.resource_name = "%s:%s" % [mat_name, role]
		mi.set_surface_override_material(i, m)
	return mi
