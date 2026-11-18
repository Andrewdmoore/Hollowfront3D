extends SceneTree
## Gear families (headless): godot --headless --path . -s res://tools/verify_gear_families.gd
## Runs in the test sandbox (tools/test_env.gd). Covers: every family (data/gear_catalog.json families) has a piece
## for Headgear, Shoulders, Chest, Gloves, Legs, Boots and Belt and a Rifle, Pulse Pistol, Blade and Injector; every
## worn piece is a character part on both frames (and a belt the new waist overlay), every weapon (and The Maw's Last
## Tooth) a model; every piece has its icon in all five rarities; worn, each shows on the character (CharacterGear: the
## family's part in its region, both frames) and a weapon in the hand; the loot: random Ashen Reaches drops come from
## their level band's family (Scrap 1-4, Salvager 5-8, Frontier Guard 9+), Cinder Rat kills (Vex too) drop Cinder Rat
## gear, Warden K-7 drops Kessler Containment and the Matron and The Maw Brood-Chitin (a boss's "Battle Axe" its
## family's cleaver, rolled as an axe), The Maw's Last Tooth carries its model; family weapons roll damage for their
## level and kind (an injector: Synapse); a drop asked for by base name keeps its old model; and each family is
## coloured from its own palette (its chest piece's colours, none shared with another family's).
## The pack families (POLYGON Sci-Fi Worlds pieces on the v7 bodies: Scavenger 5-8, Trooper 9-13, Spacer 12-14;
## tools/v7_pack_families.py) are armour only: every slot they list, worn on both frames; their weapon drops are their
## band partner's (weapons_from); random drops in a shared band come from either family.

const TestEnv := preload("res://tools/test_env.gd")
const ARMOR := ["headgear", "shoulders", "chestplate", "gloves", "legs", "boots", "belt"]
const REGION := {"headgear": "headwear", "shoulders": "shoulders", "chestplate": "torso", "gloves": "hands", "legs": "legs",
	"boots": "feet", "belt": "waist"}
const KINDS := ["Rifle", "Pulse Pistol", "Blade", "Injector"]

var _ok := true


func _initialize() -> void:
	if not TestEnv.start(self, "verify_gear_families"):
		return
	_run.call_deferred()


func _run() -> void:
	var fams := LootGenerator.families()
	print("[families] ---- the families")
	var ours := ["scrap", "salvager", "frontier_guard", "cinder_rat", "kessler_containment", "brood_chitin"]
	var pack := ["scavenger", "trooper", "spacer"]
	_check(fams.size() == 9 and (ours + pack).all(func(f: String) -> bool: return fams.has(f)),
		"six families of ours and three pack families (%s)" % [fams.keys()])
	var pack_ok := true
	for f: String in pack:
		pack_ok = pack_ok and fams.has(f) and fams[f].get("band", false) and (fams[f].armor as Dictionary).size() >= 6 \
			and fams.has(String(fams[f].get("weapons_from", "")))
	_check(pack_ok, "each pack family is a band family with six or more armour pieces and a weapons_from")
	var missing: Array[String] = []
	var no_part: Array[String] = []
	var no_icon: Array[String] = []
	for fid: String in fams:
		var f: Dictionary = fams[fid]
		for slot in (ARMOR if not f.get("pack", false) else f.armor.keys()):
			var id := String(f.armor.get(slot, ""))
			if id == "" or not GearCatalog.has(id):
				missing.append("%s %s" % [fid, slot])
				continue
			var att := GearCatalog.attach_settings(id)
			for body in CharacterParts.body_types():
				var pid := String(att.get("parts", {}).get(body, ""))
				if att.get("region") != REGION[slot] or not CharacterParts.has_part(pid):
					no_part.append("%s (%s)" % [id, body])
		for kind in (KINDS if not f.get("pack", false) else []):
			var id := String(f.weapons.get(kind, ""))
			if id == "" or not GearCatalog.has_model(id):
				missing.append("%s %s" % [fid, kind])
		for id in (f.armor.values() + f.weapons.values()):
			for tier in Item.RARITY_IDS.values():
				if not ResourceLoader.exists("res://assets/icons/gear/%s_%s.png" % [id, tier]):
					no_icon.append("%s_%s" % [id, tier])
	_check(missing.is_empty(), "each covers Headgear, Shoulders, Chest, Gloves, Legs, Boots, Belt and a Rifle, Pistol, Blade, Injector (missing %s)" % [missing])
	_check(no_part.is_empty(), "every worn piece is a character part on both frames, in its region (belts: the waist) (missing %s)" % [no_part])
	_check(no_icon.is_empty(), "every piece has its icon in all five rarities (%d missing: %s)" % [no_icon.size(), no_icon.slice(0, 5)])
	_check(GearCatalog.has_model("maws_last_tooth") and ResourceLoader.exists("res://assets/icons/gear/maws_last_tooth_prototype.png"),
		"The Maw's Last Tooth has its model and icon")

	print("[families] ---- worn")
	var bad_look: Array[String] = []
	for fid: String in fams:
		for body in CharacterParts.body_types():
			var model := CharacterBuilder.build(CharacterAppearance.default_for(body))
			root.add_child(model)
			var gear := {}
			var slots: Array = (fams[fid].armor as Dictionary).keys()
			for slot: String in slots:
				var id := String(fams[fid].armor[slot])
				gear[slot] = Item.from_dict({"item_name": id, "gear_id": id, "slot_type": slot, "rarity": "reclaimed"})
			CharacterGear.apply(model, gear)
			for slot: String in slots:
				var want := String(GearCatalog.attach_settings(String(fams[fid].armor[slot])).parts[body])
				if CharacterBuilder.shown_part(model, REGION[slot]) != want:
					bad_look.append("%s %s %s: %s" % [fid, body, slot, CharacterBuilder.shown_part(model, REGION[slot])])
			for kind in (KINDS if not fams[fid].get("pack", false) else []):
				var held := GearCatalog.attach(model, String(fams[fid].weapons[kind]), "reclaimed")
				if held == null:
					bad_look.append("%s %s: %s not held" % [fid, body, kind])
				else:
					held.queue_free()
			model.queue_free()
	await process_frame
	_check(bad_look.is_empty(), "worn whole, every family shows on both frames (every region it covers) and holds its weapons (%s)" % [bad_look.slice(0, 6)])

	print("[families] ---- loot")
	seed(7)
	var by_band := {}
	for level in [2, 4, 6, 8, 10, 13]:
		var got := {}
		for i in 60:
			var it := LootGenerator.generate_item(level, -1, ["chestplate", "headgear", "boots", "belt", "primary_weapon"][i % 5])
			got[_family_of(it.gear_id)] = true
		var keys := got.keys()
		keys.sort()
		by_band[level] = keys
	_check(by_band[2] == ["scrap"] and by_band[4] == ["scrap"] and by_band[6] == ["salvager", "scavenger"] and by_band[8] == ["salvager", "scavenger"]
		and by_band[10] == ["frontier_guard", "trooper"] and by_band[13] == ["frontier_guard", "spacer", "trooper"],
		"Ashen Reaches drops by level band: 1-4 Scrap, 5-8 Salvager / Scavenger, 9-13 Frontier Guard / Trooper (Spacer from 12) (%s)" % [by_band])
	var rat := {}
	for t in ["cinder_scavenger", "cinder_gunner", "cinder_bruiser", "cinder_vex"]:
		for i in 40:
			for it: Item in LootGenerator.roll(t, 9).items:
				if it.is_gear() and it.gear_id != "":
					rat[_family_of(it.gear_id)] = true
	_check(rat.keys() == ["cinder_rat"], "Cinder Rats and Vex drop Cinder Rat gear (%s)" % [rat.keys()])
	var boss := {}
	for b in ["ud_warden_k7", "ud_brood_matron", "ud_the_maw"]:
		boss[b] = {}
		for i in 30:
			for it: Item in DungeonLoot.boss_roll(b, 14).items:
				if it.is_gear() and it.slot_type in ARMOR + ["primary_weapon"]:
					boss[b][_family_of(it.gear_id)] = true
	_check(boss.ud_warden_k7.keys() == ["kessler_containment"] and boss.ud_brood_matron.keys() == ["brood_chitin"]
		and boss.ud_the_maw.keys() == ["brood_chitin"], "K-7 drops Kessler Containment, the Matron and The Maw Brood-Chitin (%s)" % [boss])
	var axe := DungeonLoot.make({"name": "Maw-Fang Battle Axe", "slot": "primary_weapon", "base": "Battle Axe"}, 14, Item.Rarity.RECLAIMED, "brood_chitin")
	_check(axe.gear_id == "chitin_cleaver" and axe.dps() > 0.0 and axe.weapon_type() == "melee", "a boss's Battle Axe: the Chitin Cleaver's model, axe stats (%.1f DPS)" % axe.dps())
	var tooth: Item = null
	for it: Item in DungeonLoot.boss_roll("ud_the_maw", 14).items:
		if it.item_name == "The Maw's Last Tooth":
			tooth = it
	_check(tooth != null and tooth.gear_id == "maws_last_tooth" and GearCatalog.icon(tooth) != null, "The Maw's Last Tooth drops with its model and icon")
	var inj := LootGenerator.generate_item(10, Item.Rarity.RECLAIMED, "primary_weapon", "", Item.Rarity.RELIC, "", "frontier_guard")
	var tries := 0
	while inj.gear_id != "guard_med_injector" and tries < 60:
		inj = LootGenerator.generate_item(10, Item.Rarity.RECLAIMED, "primary_weapon", "", Item.Rarity.RELIC, "", "frontier_guard")
		tries += 1
	var lo := LootGenerator.generate_item(5, Item.Rarity.RECLAIMED, "primary_weapon", "Injector", Item.Rarity.RELIC, "", "salvager")
	_check(inj.dps() > lo.dps() and inj.synapse > 0.0 and inj.item_name.ends_with("Med-Injector"),
		"family weapons roll for their level and kind (a level 10 injector %.1f DPS > level 5's %.1f; Synapse)" % [inj.dps(), lo.dps()])
	var blade := LootGenerator.generate_item(6, Item.Rarity.RECLAIMED, "primary_weapon", "Blade")
	var hat := LootGenerator.generate_item(20, Item.Rarity.STANDARD_ISSUE, "headgear", "hard_hat")
	_check(blade.gear_id == "loot_blade" and hat.gear_id == "hard_hat", "a drop asked for by base name keeps its model (%s, %s)" % [blade.gear_id, hat.gear_id])

	print("[families] ---- a look of their own")
	# each family's chest piece is coloured from its own palette (material names: the colours they were built in;
	# shared roles -- Trim, skin, straps, soles, bolts -- aside)
	var shared := ["Trim", "Strap", "Sole", "Bolt", "Patch", "Tape"]
	var palettes := {}
	for fid: String in fams:
		var id := String(fams[fid].armor.chestplate)
		var part := CharacterParts.part(String(GearCatalog.attach_settings(id).parts.masculine))
		var mi := (load(String(part.scene)) as PackedScene).instantiate()
		var m := mi as MeshInstance3D if mi is MeshInstance3D else mi.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var names := {}
		for sidx in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(sidx)
			var n := String(mat.resource_name) if mat else ""
			# (v7: Base_* is the undersuit kept under every garment, not the family's colour)
			if n != "" and not n.begins_with("Skin") and not n.begins_with("Base_") and not n in shared:
				names[n] = true
		palettes[fid] = names.keys()
		mi.free()
	var overlap: Array[String] = []
	var ids := palettes.keys()
	for a in ids.size():
		for b in range(a + 1, ids.size()):
			for n in palettes[ids[a]]:
				if n in palettes[ids[b]]:
					overlap.append("%s/%s: %s" % [ids[a], ids[b], n])
	_check(overlap.is_empty() and not palettes.values().any(func(p: Array) -> bool: return p.is_empty()),
		"each family is coloured from its own palette, no two sharing a colour (%s)" % [overlap if not overlap.is_empty() else palettes])
	print("[families] %s" % ("ALL PASS" if _ok else "SOME CHECKS FAILED"))
	quit(0 if _ok else 1)


func _family_of(gear_id: String) -> String:
	for fid: String in LootGenerator.families():
		var f: Dictionary = LootGenerator.families()[fid]
		if gear_id in f.armor.values() or gear_id in f.weapons.values():
			return fid
	return "none:" + gear_id


func _check(ok: bool, what: String) -> void:
	print("[families] %s %s" % ["PASS" if ok else "FAIL", what])
	_ok = _ok and ok
