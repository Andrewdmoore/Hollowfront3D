"""docs/SCIFI_WORLDS_ASSETS.md: the POLYGON Sci-Fi Worlds pack's non-character models, sorted by where they fit.

    python tools/scifi_worlds_catalog.py

Reads the model names from the extracted pack (assets/packs/synty/scifi-worlds, git-ignored) and what the dressing pass
placed (docs/scifi_worlds_used_station.json / _zone.json, written by tools/blender/scifi_worlds_dress.py)."""
import json
import os
import re
from collections import OrderedDict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "packs", "synty", "scifi-worlds", "extracted", "Assets", "PolygonSciFiWorlds", "Models")
OUT = os.path.join(ROOT, "docs", "SCIFI_WORLDS_ASSETS.md")

# (zone, group, pattern) -- first match wins
RULES = [
    # ---------------------------------------------------------------- not world dressing
    ("skip", "Characters, weapons, technical", r"^(Chr_|Wep_|Characters|BR_|Temp|temp_|Cube|Cylinder|Tail|FX_|Generic_(Cloud|Ground|SkyDome)|Gerneric_Grass|Env_CloudRing|PropBillboard|Building_Rock|door_Big|pipe_)"),
    # ---------------------------------------------------------------- Ashfall / the Ashen Reaches: frontier, industrial, mining, salvage
    ("ashfall", "Salvage yards and scrap", r"^(Prop_Scav_|Bld_Scav_(Scrap|Wreckage|Attachment)|Env_Ground_Junk|Prop_Junk_|Prop_Cardboard_Box|Prop_Junky_)"),
    ("ashfall", "Refinery, pumps and pipework (mining / industrial)", r"^Bld_Scav_Refinery|^Bld_Bridge_Mining_Laser"),
    ("ashfall", "Scav buildings and frontier structures", r"^(Bld_Scav_(Garage|Dish)|Bld_Crate_Building|Bld_WindMill|Bld_Watertank|Bld_Door_Garage|Bld_Vendor|Bld_Railing)"),
    ("ashfall", "Crates, containers, barrels, power cells", r"^(Prop_Crate|Prop_Container|Prop_Fuel_Cell|Prop_BatteryPack|Prop_PowerCell|Prop_TrashBin|Prop_Locker)"),
    ("ashfall", "Machinery, drills, generators", r"^(Prop_Drill|Prop_PowerGenerator|Prop_Turbine|Prop_Wall_Unit)"),
    ("ashfall", "Consoles, terminals, monitors", r"^(Prop_Monitor|Prop_Scanner|Prop_Keyboard)"),
    ("ashfall", "Cables, power lines, tethers, antennas, dishes, solar", r"^(Prop_Cable|Prop_Powerline|Prop_Tether|Prop_Antenna|Prop_Satellite|Prop_SolarPanel|Prop_BackbackSatellite|Prop_Buoy)"),
    ("ashfall", "Lights", r"^Bld_Light"),
    ("ashfall", "Signage and posters", r"^(Prop_Sign|Prop_Poster|Decal_Graffiti|Prop_Banner)"),
    ("ashfall", "Market and street life", r"^(Prop_Vendor_(Cooker|Pans|Knives|Block|TV|Pan|Plate|Fork|Spatch|Knife|Tool|Product|Ham|Rib|Arm)|Prop_Canopy|Prop_Table|Prop_Chair|Prop_Bench|Prop_Bike_Hitch|Prop_Hydroponic|Prop_Suit_Hanging)"),
    ("ashfall", "Vehicles (working, parked, wrecked)", r"^(Veh_(Buggy|Scav_Lifter|Hover_Bike|Vendor_Tug|Vendor|Barge|Apc)|Prop_Drone)"),
    ("ashfall", "Rocks, dead trees, ground detail", r"^(Env_Rock|Env_Cliff|Env_Ground_(Greeble|Slope|Blob)|Env_Ground(_\d+)?$|Generic_(Small_Rocks|TreeDead|TreeStump)|Env_Road|Env_Cracked_Edge|Env_Crater_Edge|Env_Detail_(Crater|Round|Platform|Bridge)|Env_LakeEdge)"),
    ("ashfall", "Bones of old things (the wastes)", r"^Prop_Skeleton|^Env_Skeleton"),
    # ---------------------------------------------------------------- Outpost-42: clean, sleek, high-tech -- reserved
    ("outpost42", "Corporate compound (walls, towers, comms, landing pad)", r"^Bld_Corp_"),
    ("outpost42", "Pods, habs, corridors, airlocks", r"^(Bld_Pod_|Prop_Pod_Pipe)"),
    ("outpost42", "Platforms, barriers, stairs, elevators, portals", r"^(Bld_Platform|Bld_Elevator|Bld_Portal|Bld_LaunchPad|Bld_Bridge|Bld_Column|Bld_Pillar|Bld_Overhang|Bld_Window|Bld_Door|Bld_Greeble|Bld_Core|Bld_Tower_Monitors|Bld_Planetary_Cannon|Bld_Billboard|Building_)"),
    ("outpost42", "City life (holo signs, vending, furniture, gadgets)", r"^(Prop_Holosign|Prop_Vending|Prop_Projection|Prop_HoverPad|Prop_Billboard|Prop_Bed|Prop_Sofa|Prop_CardReader|Prop_SwipeCard|Prop_PDA|Prop_Cash_Register|Prop_Syncola|Prop_Symbol|Prop_GrenadeLauncher|Antenna_)"),
    ("outpost42", "Military hardware, ships", r"^(Prop_Turret|Veh_(Turret|HoverTank|HoverCraft|DropShip|Rocket)|Ship_)"),
    # ---------------------------------------------------------------- other zones: alien worlds, other factions
    ("future", "Alien flora", r"^(Env_Plant_|Env_Grass|Generic_Tree$|Generic_Tree_)"),
    ("future", "Alien terrain, artifacts and ruins", r"^(Env_Artifact|Env_Floating|Env_Detail_(Spikey|Spire)|Env_Asteroid|Env_Blob|Env_Core|Env_Snow_Pile|Prop_Alien_Letter)"),
    ("future", "Alien street food (other factions)", r"^Prop_Vendor_(Bug|Tentacle)"),
]
ZONES = OrderedDict([
    ("ashfall", ("Ashfall Station and the Ashen Reaches", "frontier, industrial, mining, salvage: converted to Ashfall's palette when used (tools/blender/scifi_worlds_lib.py)")),
    ("outpost42", ("Outpost-42 (reserved: not used yet)", "the clean, sleek, high-tech city: left as the pack made it for when Outpost-42 is built")),
    ("future", ("Other future zones", "alien flora and terrain, other factions")),
    ("skip", ("Not world dressing", "characters and weapons (v7 creator / gear), placeholders, skies and effects")),
])


def base(name):
    return re.sub(r"_\d+[A-Z]?$", "", re.sub(r"_\d+_", "_", name))


def main():
    names = sorted(f[3:-4] for f in os.listdir(MODELS) if f.endswith(".fbx") and f.startswith("SM_"))
    used = {}
    for part in ("station", "zone"):
        p = os.path.join(ROOT, "docs", "scifi_worlds_used_%s.json" % part)
        if os.path.exists(p):
            for model, where in json.load(open(p)).items():
                used.setdefault(model[3:], []).extend(where)
    table = OrderedDict((z, OrderedDict()) for z in ZONES)
    other = []
    for n in names:
        for zone, group, pat in RULES:
            if re.search(pat, n):
                table[zone].setdefault(group, []).append(n)
                break
        else:
            other.append(n)
    out = ["# POLYGON Sci-Fi Worlds: environment assets", "",
           "Every non-character model of the pack (%d models), sorted by where it fits. **Placed** marks the pieces in the" % len(names),
           "world now, with the sites they stand at. Sheet of before / after shots: `assets/renders/world/scifi_worlds/`.", "",
           "The pack stays outside the repo (`assets/packs/synty/scifi-worlds`, git-ignored). What the game uses is the",
           "converted mesh saved in `hollowfront_outpost.blend` / `zones/ashen_reaches.blend` and exported with it.", "",
           "## How a piece is fitted to Ashfall", "",
           "`tools/blender/scifi_worlds_lib.py` converts a model once per .blend (one mesh shared by every placement):",
           "- **Recoloured onto our own atlas** (`M_Outpost_Atlas`), so it shares the station's material.",
           "  - The pack's swatch under each face becomes the nearest Ashfall tone: muted ash-grey, rust, dark",
           "    gunmetal, faded Kessler grey-and-amber, sand and olive.",
           "  - Its sci-fi whites become gunmetal, its blues and purples gunmetal and Kessler grey, and its bright paint is faded.",
           "  - The chunky shapes are kept.",
           "- **Weathered** by the atlas variant per face:",
           "  - grime towards the ground on walls;",
           "  - worn edges on metal and on top faces;",
           "  - rust streaks down some sides.",
           "- **In Godot, the weathering shader on top** (grime, dust, sand-blast, rust, peel; `outpost_import.gd` gives",
           "  `SFW_*` surfaces the weathering material in the zone too).",
           "- **Emissive swatches** (the pack's Emissive_Mask) glow amber (warm ones) or cyan (cool ones), our grimy",
           "  amber / cyan scheme, on the station's emission tiers.", "",
           "## How it is placed", "",
           "`tools/blender/scifi_worlds_dress.py` is a one-time pass over each hand-edited .blend (the .blend stays the",
           "source of truth). Each piece is asked for at an anchor and goes to the nearest free spot within its search",
           "radius:",
           "- on walkable ground (not on a roof or a prop; under an awning is fine);",
           "- level enough (a big wreck may sit into the sand);",
           "- near its anchor's height;",
           "- clear of every walk route, road and marker (NPCs, guards, quest and spawn markers, gathering nodes, doors,",
           "  seats, terminals) and of every existing mesh.",
           "If no spot qualifies, it's left out and reported.",
           "- **Collision:** the meshes never collide (`_NoCol`); the bigger ones stand in an `_InvisibleCol` box.",
           "- **Lamps:** `Light_SFW_*`, amber, on the station's exterior lamp settings, joining the dusk / dawn switch.",
           "- **Station placeholders:** the old six-faced crates were swapped for the pack's crate at the same place and size.",
           "- **Performance:**",
           "  - one mesh per model, shared;",
           "  - one material (our atlas);",
           "  - the zone's small props get distance ranges (`outpost_import.gd` SMALL / MEDIUM_PROP);",
           "  - the station's meshes get size-based ranges (PerfManager).", ""]
    for zone, (title, note) in ZONES.items():
        out += ["## %s" % title, "", "_%s_" % note, ""]
        for group, items in table[zone].items():
            out += ["### %s (%d)" % (group, len(items)), "", "| model | placed |", "|---|---|"]
            for n in items:
                where = used.get(n)
                out.append("| `%s` | %s |" % (n, "**%d**: %s" % (len(where), ", ".join(sorted(set(where)))) if where else ""))
            out.append("")
    if other:
        out += ["## Unsorted", ""] + ["- `%s`" % n for n in other] + [""]
    placed = sum(len(v) for v in used.values())
    out += ["## Rebuild", "",
            "```",
            "blender -b assets/models/hollowfront_outpost.blend --python tools/blender/scifi_worlds_dress.py --python-expr \"import bpy; bpy.ops.wm.save_mainfile()\"",
            "blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/scifi_worlds_dress.py --python-expr \"import bpy; bpy.ops.wm.save_mainfile()\"",
            "blender -b assets/models/hollowfront_outpost.blend --python tools/blender/outpost_export.py",
            "blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_export.py",
            "godot --headless --path . --import      (force: delete .godot/imported/<glb>-*.md5 and touch the .glb)",
            "godot --headless --path . -s res://tools/build_seats.gd",
            "godot --headless --path . -s res://tools/bake_navmesh.gd",
            "godot --headless --path . -s res://tools/build_outpost_test.gd",
            "godot --headless --path . -s res://tools/place_mobs.gd",
            "godot --headless --path . -s res://tools/build_outpost_test.gd",
            "godot --path . -s res://tools/render_zone_map.gd",
            "godot --path . --resolution 1920x1080 -s res://tools/scifi_world_shots.gd -- res://assets/renders/world/scifi_worlds after",
            "python tools/scifi_worlds_catalog.py",
            "```", "",
            "The dressing pass refuses to run twice on a dressed .blend. To change a placement, edit the .blend by hand, or",
            "`git checkout` the .blend and re-run the pass with its lists changed.", "",
            "%d placements in all." % placed, ""]
    with open(OUT, "w", encoding="utf-8", newline="") as f:
        f.write("\n".join(out))
    print("%s: %d models, %d placements" % (OUT, len(names), placed), "unsorted:", other)


main()
