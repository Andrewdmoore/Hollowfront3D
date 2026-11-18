"""The POLYGON Sci-Fi Worlds pieces as loot: three gear families in data/gear_catalog.json (docs/V7_GEAR_FROM_PACK.md).
   python tools/v7_pack_families.py        (idempotent: rewrites its own items and families, leaves the rest)
Each family is armour only (the pack's weapons need grip calibration: not yet) and shares its Ashen Reaches level band
with one of ours, so a drop in that band comes from either (LootGenerator.family_for). Pieces are v7 parts
(tools/v7_build_parts.gd / v7_refit_gear.gd: both frames); on the v4 / v6 bodies they show the body's own part.
Rarity: each part's "Trim" surface takes the tier's colour (CharacterBuilder.trim_tint)."""
import json, os, collections

CAT = os.path.join(os.path.dirname(__file__), "..", "data", "gear_catalog.json")
RARITIES = ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"]
REGION = {"headgear": "headwear", "shoulders": "shoulders", "chestplate": "torso", "gloves": "hands", "legs": "legs",
          "boots": "feet", "belt": "waist"}
CATEGORY = {"headgear": "headgear", "shoulders": "shoulders", "chestplate": "chest", "gloves": "gloves", "legs": "legs",
            "boots": "boots", "belt": "belt"}
# a pack family's weapon drops are its band partner's (the pack's own guns need grip calibration first)
WEAPONS_FROM = {"scavenger": "salvager", "trooper": "frontier_guard", "spacer": "frontier_guard"}
HEAD_LOOT = {"primary": ["precision", "vitality"], "secondaries": ["crit", "armor"], "armor_scale": 1.0}

# family -> (name, levels, look, source, {slot: (item id, display name, v7 part suffix, extra attach)})
FAMILIES = {
    "scavenger": ("Scavenger", [5, 8], "Patched canvas jacket and trousers, wrapped hands, a wide-brimmed hat, a repair pouch: the drifters of the dust.",
                  "Ashen Reaches drops, levels 5-8 (with Salvager)", {
        "headgear": ("scav_wide_hat", "Scavenger's Wide-Brim Hat", "wide_brim_hat", {"hides": ["hair", "headwear"], "hair_under": "buzz"}),
        "chestplate": ("scav_patched_jacket", "Scavenger's Patched Jacket", {"masculine": "m_scav_jacket_torso", "feminine": "f_scav_wrap_torso"}, {}),   # (Frame B: the pack's own: the Scav Wrap)
        "gloves": ("scav_work_gloves", "Scavenger's Work Gloves", "rifleman_hands", {}),   # (the Scavenger_01 hands are bare)
        "legs": ("scav_canvas_trousers", "Scavenger's Canvas Trousers", {"masculine": "m_scav_jacket_legs", "feminine": "f_scav_wrap_legs"}, {}),
        "boots": ("scav_dust_boots", "Scavenger's Dust Boots", {"masculine": "m_scav_jacket_feet", "feminine": "f_scav_wrap_feet"}, {}),
        "belt": ("scav_repair_pouch", "Scavenger's Repair Pouch", "repair_pouch", {}),
    }),
    "trooper": ("Trooper", [9, 13], "Olive combat fatigues under grey plate, small pauldrons, a combat helmet, a kit belt with smoke grenades.",
                "Ashen Reaches drops, levels 9-13 (with Frontier Guard)", {
        "headgear": ("trooper_combat_helmet", "Trooper Combat Helmet", "combat_helmet", {"hides": ["hair", "headwear"], "hair_under": "buzz"}),
        "shoulders": ("trooper_light_pauldrons", "Trooper Light Pauldrons", "light_pauldrons", {}),
        "chestplate": ("trooper_plate_armour", "Trooper Plate Armour", {"masculine": "m_trooper_torso", "feminine": "f_rifleman_torso"}, {}),   # (Frame B: the pack's own female soldier)
        "gloves": ("trooper_gloves", "Trooper Gloves", {"masculine": "m_trooper_hands", "feminine": "f_rifleman_hands"}, {}),   # (Frame B: the pack's own female soldier gloves)
        "legs": ("trooper_fatigue_trousers", "Trooper Fatigue Trousers", {"masculine": "m_trooper_legs", "feminine": "f_rifleman_legs"}, {}),
        "boots": ("trooper_combat_boots", "Trooper Combat Boots", {"masculine": "m_trooper_feet", "feminine": "f_rifleman_feet"}, {}),
        "belt": ("trooper_kit_belt", "Trooper Kit Belt", "trooper_kit", {}),
    }),
    "spacer": ("Spacer", [12, 14], "A worn vac-suit in faded white and ochre, sealed gloves, mag-boots, a glass-fronted vac-helm.",
               "Ashen Reaches drops, levels 12-14 (with Frontier Guard at 12-13); later, orbital zones",  {
        "headgear": ("spacer_vac_helm", "Spacer's Vac-Helm", "vac_helm", {"hides": ["hair", "face", "headwear"]}),
        "chestplate": ("spacer_vac_suit", "Spacer's Vac-Suit", "vacsuit_torso", {}),
        "gloves": ("spacer_vac_gloves", "Spacer's Vac-Gloves", "vacsuit_hands", {}),
        "legs": ("spacer_vac_leggings", "Spacer's Vac-Suit Leggings", "vacsuit_legs", {}),
        "boots": ("spacer_mag_boots", "Spacer's Mag-Boots", "vacsuit_feet", {}),
        "belt": ("spacer_hip_pouch", "Spacer's Hip Pouch", "hip_pouch", {}),
    }),
}



def dumps(v):
    return json.dumps(v, ensure_ascii=False)


def main():
    """A text edit, as tools/blender/gear/write_family_catalog.py: one line per family / item (the file's own format)."""
    with open(CAT, encoding="utf-8") as f:
        lines = f.read().split("\n")
    json.loads("\n".join(lines))                                  # (valid before)
    lines = [l for l in lines if '"pack_family": true' not in l and '"pack": true' not in l]
    fam_lines, item_lines = [], []
    for fid, (name, levels, look, source, slots) in FAMILIES.items():
        armor = collections.OrderedDict()
        for slot, (iid, disp, suffix, extra) in slots.items():
            parts = suffix if isinstance(suffix, dict) else {"masculine": "m_" + suffix, "feminine": "f_" + suffix}
            att = collections.OrderedDict([("rule", ""), ("type", "region"), ("region", REGION[slot]), ("parts", parts)])
            att.update(extra)
            it = collections.OrderedDict([("display_name", disp), ("slot", slot), ("category", CATEGORY[slot]), ("model", ""),
                                          ("family", fid), ("pack_family", True), ("attach", att), ("rarities", RARITIES)])
            if slot == "headgear":
                it["loot"] = HEAD_LOOT
            item_lines.append('\t\t"%s": %s,' % (iid, dumps(it)))
            armor[slot] = iid
        fam = collections.OrderedDict([("name", name), ("levels", levels), ("source", source), ("look", look), ("band", True),
                                       ("pack", True), ("armor", armor), ("weapons", {}),
                                       ("weapons_from", WEAPONS_FROM[fid])])
        fam_lines.append('\t\t"%s": %s,' % (fid, dumps(fam)))
    # families: before the closing brace of "families"
    fi = next(i for i, l in enumerate(lines) if l.startswith('\t"families": {'))
    end = next(i for i in range(fi, len(lines)) if lines[i].startswith("\t}"))
    if not lines[end - 1].rstrip().endswith(","):
        lines[end - 1] = lines[end - 1] + ","
    fam_lines[-1] = fam_lines[-1].rstrip(",")
    lines[end:end] = fam_lines
    ii = next(i for i, l in enumerate(lines) if l.startswith('\t"items": {'))
    lines[ii + 1:ii + 1] = item_lines
    text = "\n".join(lines)
    json.loads(text)                                              # (valid after)
    with open(CAT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("pack families:", ", ".join(FAMILIES), "-", len(item_lines), "items")


if __name__ == "__main__":
    main()
