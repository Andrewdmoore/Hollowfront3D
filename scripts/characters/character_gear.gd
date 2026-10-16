class_name CharacterGear
extends RefCounted
## Equipped gear on a creator-built character (CharacterBuilder), by the gear catalog's attach rules:
##   "bone"    the item's model on a bone (helmets: Socket_Head on Head; back items) as "Gear_<slot>"
##   "region"  a character part replacing a body region (a chest piece replaces the torso, ...): parts per body type
##             (no part for the body type = the region shows nothing)
## and hides what the item covers ("hair", "facial_hair", "face", "headwear": the cosmetic hat chosen in the creator). apply() always starts from the creator's look, so unequipping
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
	for slot in slots:
		var it: Item = slots[slot]
		if it == null or slot in SKIP_SLOTS or not GearCatalog.has(it.gear_id):
			continue
		var att := GearCatalog.attach_settings(it.gear_id)
		hides.append_array(att.get("hides", []))
		match String(att.get("type", "")):
			"region":
				overrides[String(att.get("region", ""))] = String(att.get("parts", {}).get(app.body_type, ""))
			"bone":
				var m := GearCatalog.instantiate(it.gear_id, GearCatalog.tier_for_rarity(it.rarity))
				if m:
					GearCatalog.attach_model(model, m, att, "Gear_" + slot)
	CharacterBuilder.set_layers(model, overrides, hides)
