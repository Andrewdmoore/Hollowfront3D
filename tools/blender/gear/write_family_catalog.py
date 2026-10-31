## Writes the gear families (tools/blender/gear/families.py) into data/gear_catalog.json: the top-level "families"
## table (LootGenerator: which family a drop comes from, and the family's piece for its slot / weapon kind) and a
## catalog item for every piece that isn't in the catalog yet (worn pieces: region attach to the family's character
## parts; weapons: their GLB, attach rule and weapon kind; the Maw's Last Tooth). Edits the file as text (it doesn't
## round-trip through json.dumps: inline arrays); re-running replaces the families table and adds only missing items.
## Run: python tools/blender/gear/write_family_catalog.py
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from families import FAMILIES, ARMOR, CATEGORY, WEAPONS, TRINKET

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PATH = os.path.join(REPO, "data", "gear_catalog.json")
TIERS = ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"]
## headgear loot profiles by family (LootGenerator: a helmet's primary / secondaries / armour scale)
HEAD_LOOT = {"salvager": {"primary": ["precision", "vitality"], "secondaries": ["crit", "armor"], "armor_scale": 1.0},
             "frontier_guard": {"primary": ["vitality", "power"], "secondaries": ["armor", "recovery"], "armor_scale": 1.3},
             "cinder_rat": {"primary": ["power", "precision"], "secondaries": ["crit", "haste"], "armor_scale": 0.9},
             "kessler_containment": {"primary": ["precision", "synapse", "vitality"], "secondaries": ["haste", "crit", "armor"], "armor_scale": 1.2},
             "brood_chitin": {"primary": ["power", "synapse", "vitality"], "secondaries": ["armor", "recovery", "crit"], "armor_scale": 1.15}}


def dumps(v):
    return json.dumps(v, ensure_ascii=False)


def main():
    s = open(PATH, encoding="utf-8").read()
    cat = json.loads(s)
    items = cat["items"]
    fam_table = {"_about": "Gear families (tools/blender/gear/families.py: build_families.py builds the worn pieces on both frames, "
                 "build_family_weapons.py the weapons; contact sheets assets/renders/gear/families/, docs/GEAR.md). A drop's "
                 "family (LootGenerator.family_for): a boss's dungeon table names it (Underdeep sets), a Cinder Rat's kill is "
                 "cinder_rat, otherwise the Ashen Reaches band its item level falls in (levels). A family drop takes the family's "
                 "piece for its slot (armor: slot -> item id) or for its weapon kind (weapons: Rifle / Pulse Pistol / Blade / "
                 "Injector -> item id) as its model and name; slots a family doesn't cover (neural links, implants, augments, "
                 "offhands) drop as before."}
    new = []
    for fid, f in FAMILIES.items():
        fam_table[fid] = {"name": f["name"], "levels": f["levels"], "source": f["source"], "look": f["look"],
                          "band": fid in ("scrap", "salvager", "frontier_guard"),
                          "armor": {slot: f["armor"][slot][0] for slot, _, _ in ARMOR},
                          "weapons": {kind: f["weapons"][key][0] for key, kind, _ in WEAPONS}}
        for slot, _, region in ARMOR:
            iid, name, pid = f["armor"][slot]
            if iid in items:
                continue
            att = {"rule": "", "type": "region", "region": region, "parts": {"masculine": "m_" + pid, "feminine": "f_" + pid}}
            if slot == "headgear":
                att["hides"] = ["hair", "headwear"]
                att["hair_under"] = "buzz"
            entry = {"display_name": name, "slot": slot, "category": CATEGORY[slot], "model": "", "family": fid, "attach": att,
                     "rarities": TIERS}
            if slot == "headgear":
                entry["loot"] = HEAD_LOOT.get(fid, HEAD_LOOT["salvager"])
            new.append((iid, entry))
        for key, kind, rule in WEAPONS:
            iid, name = f["weapons"][key]
            if iid in items:
                continue
            new.append((iid, {"display_name": name, "slot": "primary_weapon", "category": "weapons",
                              "model": "res://assets/gear/weapons/%s.glb" % iid, "family": fid, "attach": {"rule": rule},
                              "weapon_type": "melee" if rule == "melee" else "ranged", "weapon_kind": kind, "rarities": TIERS}))
    if TRINKET[0] not in items:
        new.append((TRINKET[0], {"display_name": TRINKET[1], "slot": "augment", "category": "trinkets",
                                 "model": "res://assets/gear/trinkets/%s.glb" % TRINKET[0], "attach": {"rule": ""},
                                 "unique": True, "rarities": ["prototype"]}))
    # the families table: replace or insert before weapon_rules
    block = '\t"families": {\n' + ",\n".join('\t\t%s: %s' % (dumps(k), dumps(v)) for k, v in fam_table.items()) + '\n\t},\n'
    s = re.sub(r'\t"families": \{\n.*?\n\t\},\n', "", s, flags=re.S)
    assert '\t"weapon_rules": {' in s
    s = s.replace('\t"weapon_rules": {', block + '\t"weapon_rules": {', 1)
    if new:
        text = "".join("\t\t%s: %s,\n" % (dumps(i), dumps(e)) for i, e in new)
        s = s.replace('\t"items": {\n', '\t"items": {\n' + text, 1)
    json.loads(s)
    with open(PATH, "w", encoding="utf-8", newline="\n") as f:
        f.write(s)
    print("[catalog] families: %d, new items: %d" % (len(FAMILIES), len(new)))


main()
