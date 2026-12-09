class_name GearCatalog
extends RefCounted
## The gear library in game (data/gear_catalog.json, built by tools/blender/gear/): which model an item shows and how
## each rarity looks. An Item points at an entry with its gear_id; its rarity is the tier (Item.Rarity and the catalog's
## tiers share ids: standard_issue, field_tested, reclaimed, prototype, relic). Also the loot rules: weapon_rules,
## stat_budget and relic_effects (LootGenerator).
## One model per item: instantiate() loads it and swaps the materials on its three named slots for the tier's
## (GEAR_Body: atlas tint + roughness / metallic scale; GEAR_Trim: colour, roughness, metallic, emission; GEAR_Glow:
## colour + emission energy). attach() puts it on a character's bone ("Held_<id>"): the model's Socket_Grip is aligned
## to the bone at the catalog's attach rule offset (one calibrated offset shared by every weapon, overridable per item),
## so each weapon only has to place its grip socket; muzzle() finds its Socket_Muzzle for shots and muzzle effects.

const PATH := "res://data/gear_catalog.json"
## GEAR_Body's textures: the shared palette atlas (the GLBs carry no images, so it isn't duplicated per item).
const ATLAS := "res://assets/textures/T_Outpost_Atlas.png"
const ATLAS_MR := "res://assets/textures/T_Outpost_Atlas_MR.png"
## The material slots a rarity restyles (the GLB's names, tools/blender/gear/gear_lib.py).
const RARITY_SLOTS := ["GEAR_Body", "GEAR_Trim", "GEAR_Glow"]
## The standard weapon sockets (empties in every weapon's GLB, tools/blender/gear/gear_lib.py add_weapon_sockets):
## the grip (palm centre on the handle; -Z = barrel / blade, +Y = up in Godot) and the barrel tip.
const SOCKET_GRIP := "Socket_Grip"
const SOCKET_MUZZLE := "Socket_Muzzle"

## Item icons (tools/build_gear_icons.gd)
const ICON_DIR := "res://assets/icons/gear"

static var _data: Dictionary = {}
## icon path -> Texture2D (or null: none rendered)
static var _icons: Dictionary = {}
## "<material instance id>|<tier>" -> the tier's copy of that material (shared by every model showing it)
static var _variants: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func has(gear_id: String) -> bool:
	return gear_id != "" and data().get("items", {}).has(gear_id)


## Has a 3D model to show in the hand (a weapon can be catalogued for its stats before its model exists).
static func has_model(gear_id: String) -> bool:
	return has(gear_id) and String(item(gear_id).get("model", "")) != ""


static func item(gear_id: String) -> Dictionary:
	return data().get("items", {}).get(gear_id, {})


static func tier(tier_id: String) -> Dictionary:
	return data().get("rarities", {}).get(tier_id, {})


## The tier an Item.Rarity shows as (the same id).
static func tier_for_rarity(rarity: int) -> String:
	return String(Item.RARITY_IDS.get(rarity, "standard_issue"))


## The item's weapon stats for an Item.Rarity (data/gear_catalog.json items.<id>.weapon_stats, keyed by tier id:
## damage_min, damage_max, weapon_speed, synapse, healing_power), or {} if it has none.
static func weapon_stats(gear_id: String, rarity: int) -> Dictionary:
	var rows: Dictionary = item(gear_id).get("weapon_stats", {}) if has(gear_id) else {}
	return rows.get(tier_for_rarity(rarity), {})


## The weapon_rules type for a weapon's base name ("Hardened Rifle" -> "Rifle": the longest type its name ends with),
## "default" if none matches.
static func weapon_kind_for(item_name: String) -> String:
	var best := "default"
	for kind: String in data().get("weapon_rules", {}).get("types", {}):
		if kind != "default" and item_name.ends_with(kind) and kind.length() > (best.length() if best != "default" else 0):
			best = kind
	return best


## The weapon_rules entry for `kind` (default when unknown).
static func weapon_rule(kind: String) -> Dictionary:
	var types: Dictionary = data().get("weapon_rules", {}).get("types", {})
	return types.get(kind, types.get("default", {}))


## Gives `it` a weapon of type `kind` at `level`: damage range (scaled by level and rarity), attack speed, weapon_kind,
## and the type's stat bonus (level x rarity_stat, at least 1; kept if the item already has more).
static func apply_weapon_rule(it: Item, kind: String, level: int) -> void:
	var rules: Dictionary = data().get("weapon_rules", {})
	var rule := weapon_rule(kind)
	var rname := tier_for_rarity(it.rarity)
	var dmul := float(rules.get("rarity_damage", {}).get(rname, 1.0))
	var grow := float(rule.get("damage_per_level", 0.5)) * maxi(level - 1, 0)
	it.weapon_kind = kind if types_has(kind) else "default"
	if it.gear_id == "":
		it.gear_id = String(rule.get("gear_id", ""))          # the type's model (Blade, Battle Axe), if it has one
	it.weapon_damage_min = maxf(1.0, roundf((float(rule.get("damage_min", 5)) + grow) * dmul))
	it.weapon_damage_max = maxf(it.weapon_damage_min + 1.0, roundf((float(rule.get("damage_max", 7)) + grow) * dmul))
	it.weapon_damage = (it.weapon_damage_min + it.weapon_damage_max) * 0.5
	it.weapon_speed = float(rule.get("weapon_speed", 2.6))
	var stat := String(rule.get("stat", "precision"))
	var bonus := maxf(1.0, roundf(level * float(rules.get("rarity_stat", {}).get(rname, 1.0))))
	it.set(stat, maxf(float(it.get(stat)), bonus))


static func types_has(kind: String) -> bool:
	return data().get("weapon_rules", {}).get("types", {}).has(kind)


## data/gear_catalog.json stat_budget (LootGenerator).
static func stat_budget() -> Dictionary:
	return data().get("stat_budget", {})


## A relic effect's entry (name, suffix, text and its numbers), {} if unknown.
static func relic_effect(id: String) -> Dictionary:
	return data().get("relic_effects", {}).get(id, {}) if id != "" else {}


## Every relic effect id.
## (Not the Angling effects -- Pip's Lucky Lure's: only that lure has them, they never roll on loot.)
static func relic_effect_ids() -> Array:
	var fx: Dictionary = data().get("relic_effects", {})
	return fx.keys().filter(func(k: String) -> bool: return not k.begins_with("_") and not fx[k].get("angling", false))


## A Relic with no effect yet (data written before effects, old saves) gets one, the same every time for its name.
static func relic_effect_for(item_name: String) -> String:
	var ids := relic_effect_ids()
	return String(ids[absi(item_name.hash()) % ids.size()]) if not ids.is_empty() else ""


## "Field-Tested" etc.
static func tier_name(tier_id: String) -> String:
	return String(tier(tier_id).get("display_name", tier_id.capitalize()))


## An item's inventory icon: assets/icons/gear/<gear_id>_<tier>.png (tools/build_gear_icons.gd renders one per model
## and rarity: the model -- or, for clothing, the garment as worn -- on a dark rounded square tinted by the rarity), or
## null for an item without one.
static func icon(it: Item) -> Texture2D:
	if it and it.effect_type == "bag":
		return UIIcons.ui(it.item_name)             # (the bags: tools/build_icons.gd)
	if it and not has(it.gear_id) and it.slot_type in ["fish", "material", "junk", "consumable"]:
		return UIIcons.ui(it.item_name)             # (Angling's catches and Tamsin's dishes: tools/build_icons.gd)
	if it == null or not has(it.gear_id):
		return null
	var path := "%s/%s_%s.png" % [ICON_DIR, it.gear_id, tier_for_rarity(it.rarity)]
	if not _icons.has(path):
		_icons[path] = load(path) if ResourceLoader.exists(path) else null
	return _icons[path]


## The item's model with `tier_id`'s materials (null if the id or its model is missing).
static func instantiate(gear_id: String, tier_id: String) -> Node3D:
	var path := String(item(gear_id).get("model", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_error("GearCatalog: no model for '%s' (%s)" % [gear_id, path])
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = gear_id.to_pascal_case()
	apply_tier(model, tier_id, bool(item(gear_id).get("ragged", false)))
	model.set_meta(&"gear_id", gear_id)
	model.set_meta(&"tier", tier_id)
	return model


## Swaps the rarity slots (GEAR_Body / GEAR_Trim / GEAR_Glow) under `model` for `tier_id`'s versions; the optional
## fixed slots (GEAR_Fluid, GEAR_Glass) keep the item's own look. `ragged` (the levels 1-10 line): rarity stays scrappy
## -- the trim takes the colour but never glows, the body gets half the tier's tint and shine, no glow.
static func apply_tier(model: Node3D, tier_id: String, ragged := false) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base and base.resource_name in RARITY_SLOTS:
				mi.set_surface_override_material(s, _variant(base, tier_id, ragged))


## The item's resolved attach settings: the catalog's attach rule (item attach.rule, default "weapon") with the
## item's own keys (bone, socket, position, rotation_degrees, ...) on top.
static func attach_settings(gear_id: String) -> Dictionary:
	var own: Dictionary = item(gear_id).get("attach", {})
	var out := attach_rule(String(own.get("rule", "weapon")))
	out.merge(own, true)
	return out


## A shared attach rule's settings for the bodies in use: on the Synty rig (v6, v7) its "synty" keys (the hand offset
## carried over to the Synty hand bone and fist, tools/synty_grip_solve.gd) replace the v4 ones, and body_position
## goes (both Synty frames share one hand).
static func attach_rule(rule: String) -> Dictionary:
	var out: Dictionary = (data().get("attach", {}).get(rule, {}) as Dictionary).duplicate()
	var synty: Variant = out.get("synty", null)
	out.erase("synty")
	if synty is Dictionary and CharacterParts.synty_rig():
		out.erase("body_position")
		out.merge(synty, true)
	return out


## The hand offset as a transform: where the item's grip socket sits in the bone's space. `body`: the character's body
## type, for a rule with body_position (body type -> position: the fists of the two frames differ in size).
static func attach_offset(settings: Dictionary, body := "") -> Transform3D:
	var p: Array = settings.get("body_position", {}).get(body, settings.get("position", [0, 0, 0]))
	var r: Array = settings.get("rotation_degrees", [0, 0, 0])
	var b := Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])))
	return Transform3D(b, Vector3(p[0], p[1], p[2]))


## A BoneAttachment3D "Held_<gear_id>" on the attach bone of `character` (a humanoid model with %GeneralSkeleton),
## holding the item's model in `tier_id` with its grip socket at the attach offset, and a HandGrip ("HandGrip_<id>",
## freed with the attachment) closing the fingers round it when the rule has a grip_pose. Null if it can't be attached.
## `offset_override` (tools/gear_grip_calibration.gd) replaces the catalog offset.
static func attach(character: Node3D, gear_id: String, tier_id: String, offset_override = null) -> BoneAttachment3D:
	var att_data := attach_settings(gear_id)
	if String(att_data.get("type", "bone")) != "bone":
		push_error("GearCatalog: '%s' attach type %s isn't supported yet" % [gear_id, att_data.get("type")])
		return null
	var model := instantiate(gear_id, tier_id)
	if model == null:
		return null
	var att := attach_model(character, model, att_data, "Held_" + gear_id, offset_override)
	if att == null:
		return null
	var gp: Dictionary = att_data.get("grip_pose", {})
	if not gp.is_empty():
		var sk := att.get_parent() as Skeleton3D
		var grip := HandGrip.create(sk, att.bone_name, String(gp.get("animation", "")), float(gp.get("time", 0.0)))
		if grip:
			grip.name = "HandGrip_" + gear_id
			sk.add_child(grip)
			att.tree_exiting.connect(grip.queue_free)
	return att


## A BoneAttachment3D `node_name` on settings.bone of `character`'s %GeneralSkeleton holding `model`, placed so its
## settings.socket node (default Socket_Grip) sits at the settings' position / rotation_degrees in the bone's space
## (`offset_override` replaces that offset). Weapons (attach()) and class props (the Corpsman's nanite bracer,
## attach_prop()) both go through here. Frees `model` and returns null if the bone is missing.
static func attach_model(character: Node3D, model: Node3D, settings: Dictionary, node_name: String, offset_override = null) -> BoneAttachment3D:
	var sk := character.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	var bone := String(settings.get("bone", "RightHand"))
	if sk == null or sk.find_bone(bone) < 0:
		push_error("GearCatalog: %s has no bone %s for %s" % [character.name, bone, node_name])
		model.free()
		return null
	var att := BoneAttachment3D.new()
	att.name = node_name
	att.bone_name = bone
	sk.add_child(att)
	var app := CharacterBuilder.appearance_of(character)
	var offset: Transform3D = offset_override if offset_override is Transform3D else attach_offset(settings, app.body_type if app else "")
	model.transform = offset * socket_transform(model, String(settings.get("socket", SOCKET_GRIP))).affine_inverse()
	att.add_child(model)
	return att


## A class prop that isn't an item (data/classes.json cast_emitter: model, bone, socket, offset), built with the gear
## library's materials (Standard-Issue look, the shared atlas on GEAR_Body), as BoneAttachment3D `node_name`.
static func attach_prop(character: Node3D, settings: Dictionary, node_name: String, offset_override = null) -> BoneAttachment3D:
	var path := String(settings.get("model", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_error("GearCatalog: no prop model %s" % path)
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = path.get_file().get_basename().to_pascal_case()
	apply_tier(model, "standard_issue")
	return attach_model(character, model, settings, node_name, offset_override)


## `socket`'s transform in `model`'s own space (identity, i.e. the model origin, if the model has no such node).
static func socket_transform(model: Node3D, socket: String) -> Transform3D:
	var n := model.find_child(socket, true, false) as Node3D
	if n == null:
		push_warning("GearCatalog: %s has no %s, using its origin" % [model.name, socket])
		return Transform3D.IDENTITY
	var t := Transform3D.IDENTITY
	while n != model:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## True for a weapon held in both hands (catalog two_handed: the rifles): it plays the Rifle_* clips and RifleGrip
## puts the left hand on its foregrip.
static func is_two_handed(gear_id: String) -> bool:
	return has(gear_id) and bool(item(gear_id).get("two_handed", false))


## A two-handed weapon's foregrip: where the left hand holds it, in the model's own space (Vector3.INF if none).
static func foregrip(gear_id: String) -> Vector3:
	var f: Variant = item(gear_id).get("foregrip", null) if has(gear_id) else null
	return Vector3(f[0], f[1], f[2]) if f is Array and (f as Array).size() == 3 else Vector3.INF


## The muzzle socket of an attached item (attach()'s result or anything holding the model), or null.
static func muzzle(holder: Node) -> Node3D:
	return holder.find_child(SOCKET_MUZZLE, true, false) as Node3D if holder else null


static func _variant(base: StandardMaterial3D, tier_id: String, ragged := false) -> StandardMaterial3D:
	var key := "%d|%s|%s" % [base.get_instance_id(), tier_id, ragged]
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
			var k := 0.5 if ragged else 1.0
			m.albedo_color = base.albedo_color * Color(1, 1, 1).lerp(Color(tint[0], tint[1], tint[2]), k)
			m.roughness = clampf(base.roughness * lerpf(1.0, float(b.get("roughness_scale", 1.0)), k), 0.0, 1.0)
			m.metallic = clampf(base.metallic * lerpf(1.0, float(b.get("metallic_scale", 1.0)), k), 0.0, 1.0)
		"GEAR_Trim":
			var tr: Dictionary = t.get("trim", {})
			m.albedo_color = _col(tr.get("color", [0.3, 0.3, 0.3]))
			m.roughness = float(tr.get("roughness", 0.8))
			m.metallic = float(tr.get("metallic", 0.4))
			m.emission_enabled = tr.has("emission") and not ragged
			if m.emission_enabled:
				m.emission = _col(tr.emission)
				m.emission_energy_multiplier = float(tr.get("emission_energy", 0.5))
		"GEAR_Glow":
			var g: Dictionary = t.get("glow", {})
			m.albedo_color = _col(g.get("color", [0.1, 0.1, 0.1]))
			m.emission_enabled = float(g.get("energy", 0.0)) > 0.0 and not ragged
			m.emission = _col(g.get("color", [0, 0, 0]))
			m.emission_energy_multiplier = float(g.get("energy", 0.0))
	_variants[key] = m
	return m


static func _col(a: Array) -> Color:
	return Color(a[0], a[1], a[2])
