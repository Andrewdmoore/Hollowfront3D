class_name GearCatalog
extends RefCounted
## The gear library in game (data/gear_catalog.json, built by tools/blender/gear/): which model an item shows and how
## each rarity looks. An Item points at an entry with its gear_id; its rarity picks the tier (Poor / Common ->
## Standard-Issue, Uncommon -> Field-Tested, Rare -> Reclaimed, Epic -> Prototype, Legendary -> Relic).
## One model per item: instantiate() loads it and swaps the materials on its three named slots for the tier's
## (GEAR_Body: atlas tint + roughness / metallic scale; GEAR_Trim: colour, roughness, metallic, emission; GEAR_Glow:
## colour + emission energy). attach() puts it on a character's bone ("Held_<id>") at the catalog's offset.

const PATH := "res://data/gear_catalog.json"
## GEAR_Body's textures: the shared palette atlas (the GLBs carry no images, so it isn't duplicated per item).
const ATLAS := "res://assets/textures/T_Outpost_Atlas.png"
const ATLAS_MR := "res://assets/textures/T_Outpost_Atlas_MR.png"

static var _data: Dictionary = {}
## "<material instance id>|<tier>" -> the tier's copy of that material (shared by every model showing it)
static var _variants: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func has(gear_id: String) -> bool:
	return gear_id != "" and data().get("items", {}).has(gear_id)


static func item(gear_id: String) -> Dictionary:
	return data().get("items", {}).get(gear_id, {})


static func tier(tier_id: String) -> Dictionary:
	return data().get("rarities", {}).get(tier_id, {})


## The tier an Item.Rarity shows as.
static func tier_for_rarity(rarity: int) -> String:
	var rname := String(Item.RARITY_NAMES.get(rarity, "Common")).to_lower()
	var tiers: Dictionary = data().get("rarities", {})
	for t in tiers:
		if (tiers[t].get("item_rarities", []) as Array).has(rname):
			return t
	return "standard_issue"


## "Field-Tested" etc.
static func tier_name(tier_id: String) -> String:
	return String(tier(tier_id).get("display_name", tier_id.capitalize()))


## The item's model with `tier_id`'s materials (null if the id or its model is missing).
static func instantiate(gear_id: String, tier_id: String) -> Node3D:
	var path := String(item(gear_id).get("model", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_error("GearCatalog: no model for '%s' (%s)" % [gear_id, path])
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = gear_id.to_pascal_case()
	apply_tier(model, tier_id)
	model.set_meta(&"gear_id", gear_id)
	model.set_meta(&"tier", tier_id)
	return model


## Swaps every GEAR_* surface material under `model` for `tier_id`'s version.
static func apply_tier(model: Node3D, tier_id: String) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base and base.resource_name.begins_with("GEAR_"):
				mi.set_surface_override_material(s, _variant(base, tier_id))


## A BoneAttachment3D "Held_<gear_id>" on the catalog's bone of `character` (a humanoid model with %GeneralSkeleton),
## holding the item's model in `tier_id` at the catalog offset. Null if it can't be attached.
static func attach(character: Node3D, gear_id: String, tier_id: String) -> BoneAttachment3D:
	var att_data: Dictionary = item(gear_id).get("attach", {})
	if String(att_data.get("type", "bone")) != "bone":
		push_error("GearCatalog: '%s' attach type %s isn't supported yet" % [gear_id, att_data.get("type")])
		return null
	var sk := character.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	var bone := String(att_data.get("bone", "RightHand"))
	if sk == null or sk.find_bone(bone) < 0:
		push_error("GearCatalog: %s has no bone %s for '%s'" % [character.name, bone, gear_id])
		return null
	var model := instantiate(gear_id, tier_id)
	if model == null:
		return null
	var att := BoneAttachment3D.new()
	att.name = "Held_" + gear_id
	att.bone_name = bone
	sk.add_child(att)
	var p: Array = att_data.get("position", [0, 0, 0])
	var r: Array = att_data.get("rotation_degrees", [0, 0, 0])
	model.position = Vector3(p[0], p[1], p[2])
	model.rotation_degrees = Vector3(r[0], r[1], r[2])
	att.add_child(model)
	return att


static func _variant(base: StandardMaterial3D, tier_id: String) -> StandardMaterial3D:
	var key := "%d|%s" % [base.get_instance_id(), tier_id]
	if _variants.has(key):
		return _variants[key]
	var t := tier(tier_id)
	var m := base.duplicate() as StandardMaterial3D
	m.resource_name = "%s.%s" % [base.resource_name, tier_id]
	match base.resource_name:
		"GEAR_Body":
			m.albedo_texture = load(ATLAS)
			m.roughness_texture = load(ATLAS_MR)
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
			m.metallic_texture = load(ATLAS_MR)
			m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			m.albedo_color = Color.WHITE
			m.roughness = 1.0
			m.metallic = 1.0
			var b: Dictionary = t.get("body", {})
			var tint: Array = b.get("tint", [1, 1, 1])
			m.albedo_color = base.albedo_color * Color(tint[0], tint[1], tint[2])
			m.roughness = clampf(base.roughness * float(b.get("roughness_scale", 1.0)), 0.0, 1.0)
			m.metallic = clampf(base.metallic * float(b.get("metallic_scale", 1.0)), 0.0, 1.0)
		"GEAR_Trim":
			var tr: Dictionary = t.get("trim", {})
			m.albedo_color = _col(tr.get("color", [0.3, 0.3, 0.3]))
			m.roughness = float(tr.get("roughness", 0.8))
			m.metallic = float(tr.get("metallic", 0.4))
			m.emission_enabled = tr.has("emission")
			if m.emission_enabled:
				m.emission = _col(tr.emission)
				m.emission_energy_multiplier = float(tr.get("emission_energy", 0.5))
		"GEAR_Glow":
			var g: Dictionary = t.get("glow", {})
			m.albedo_color = _col(g.get("color", [0.1, 0.1, 0.1]))
			m.emission_enabled = float(g.get("energy", 0.0)) > 0.0
			m.emission = _col(g.get("color", [0, 0, 0]))
			m.emission_energy_multiplier = float(g.get("energy", 0.0))
	_variants[key] = m
	return m


static func _col(a: Array) -> Color:
	return Color(a[0], a[1], a[2])
