class_name CharacterGear
extends RefCounted
## Equipped gear on a creator-built character (CharacterBuilder), by the gear catalog's attach rules:
##   "bone"    the item's model on a bone (helmets: Socket_Head on Head; back items) as "Gear_<slot>"
##   "region"  a character part replacing a body region (a chest piece replaces the torso, legs, boots the feet,
##             headgear the headwear) or filling an overlay (shoulders: pauldrons, hands: gloves): parts per body type
##             (no part for the body type = the region shows nothing); the item's rarity tints the part's Trim and
##             cleans its Patch surfaces (CharacterBuilder tiers)
## and hides what the item covers ("hair", "facial_hair", "face", "headwear": a roster NPC's own hat). Headgear also
## has fit (a scale per body type about the Head bone, for a piece modelled on the other frame) and hair_under (a hat
## shows that hair style, the buzz cut, instead of hiding the hair). apply() always starts from the creator's look, so unequipping
## restores it. Weapons (primary_weapon / offhand / tool) are the player's held items, not handled here.

const SKIP_SLOTS := ["primary_weapon", "offhand", "tool"]


## Shows `equipment` (an Equipment, or {slot: Item}) over `model`'s appearance.
static func apply(model: Node3D, equipment: Variant) -> void:
	var app := CharacterBuilder.appearance_of(model)
	if app == null:
		return
	for old in model.find_children("Gear_*", "BoneAttachment3D", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	var slots: Dictionary = equipment.slots if equipment is Equipment else equipment
	var overrides := {}
	var hides: Array = []
	var tiers := {}
	for slot in slots:
		var it: Item = slots[slot]
		if it == null or slot in SKIP_SLOTS or not GearCatalog.has(it.gear_id):
			continue
		var att := GearCatalog.attach_settings(it.gear_id)
		hides.append_array(att.get("hides", []))
		match String(att.get("type", "")):
			"region":
				var region := String(att.get("region", ""))
				var pid := String(att.get("parts", {}).get(app.body_type, ""))
				if pid != "" and not CharacterParts.has_part(pid):
					pid = CharacterParts.migrated(pid)   # (a library that replaced that piece: its nearest one, v7)
				if pid != "" and not CharacterParts.has_part(pid):
					continue                         # (a library without this gear refitted (v7 stage 1): the body's own part stays)
				overrides[region] = pid
				tiers[region] = GearCatalog.tier_for_rarity(it.rarity)
			"bone":
				var m := GearCatalog.instantiate(it.gear_id, GearCatalog.tier_for_rarity(it.rarity))
				if m:
					var a := GearCatalog.attach_model(model, m, att, "Gear_" + slot)
					var s := float(att.get("fit", {}).get(app.body_type, 1.0))
					if a and not is_equal_approx(s, 1.0):
						m.transform = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO) * m.transform
		var under := String(att.get("hair_under", ""))
		if under != "" and app.hair != "" and att.get("hides", []).has("hair"):
			var buzz := CharacterParts.parts_for(app.body_type, "hair", ["player", "npc_only"]).filter(func(id: String) -> bool:
				var hp := CharacterParts.part(id)       # (a library names its buzz cut its own way: "under_style")
				return String(hp.get("style", "")) == under or String(hp.get("under_style", "")) == under)
			if not buzz.is_empty():
				overrides["hair"] = buzz[0]          # (shown, not hidden: the hat covers the rest)
				hides.erase("hair")
	CharacterBuilder.set_layers(model, overrides, hides, tiers)
