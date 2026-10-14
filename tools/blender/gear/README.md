# Hollowfront gear library

How wearable / holdable gear is built in Blender, catalogued, and shown in game. Foundation only: one item
(the Scrap Pistol) goes through every step; the rest follows the same path.

```
tools/blender/gear/
  gear_lib.py               shared helpers (materials, palette atlas, primitives, assets, export)
  build_<id>.py             one build script per item
assets/gear/
  blender_assets.cats.txt   Asset Browser catalogs (Gear/Weapons, Gear/Headgear, ...)
  weapons/ headgear/ shoulders/ back/ chest/ legs/ boots/
    <id>.blend              the source: the item + one asset per rarity
    <id>.glb                what Godot loads (the item alone, base materials)
data/gear_catalog.json      item id -> model, slot, attach rule, rarities; the rarity look table
scripts/items/gear_catalog.gd   GearCatalog: loads a model, applies a rarity, attaches it to a bone
tools/gear_contact_sheet.gd     renders an item in every rarity, alone and in hand
assets/renders/gear/        contact sheets (<category>_<short name>_rarities.png)
```

## Naming rules

- **Item id**: `snake_case`, describes the item, not its rarity: `scrap_pistol`, `salvager_helmet`.
  The id is the file stem (`<id>.blend`, `<id>.glb`, `build_<id>.py`), the catalog key, the root object
  name in the .blend, and an Item's `gear_id`.
- **Category** = the `assets/gear/` subfolder = the catalog's `category` = the Asset Browser catalog:
  `weapons`, `headgear`, `shoulders`, `back`, `chest`, `legs`, `boots`.
- **Rarity tier ids** (catalog keys, Blender object / material suffixes): `standard_issue`, `field_tested`,
  `reclaimed`, `prototype`, `relic`. Display names: Standard-Issue, Field-Tested, Reclaimed, Prototype, Relic.
- **Rarity assets** in the .blend: the base object `<id>` is Standard-Issue; the others are linked duplicates
  named `<id>.<tier>` (shared mesh, object-level material slots).
- **Materials**: exactly three slots, in this order, named exactly `GEAR_Body`, `GEAR_Trim`, `GEAR_Glow`.
  Rarity copies are `GEAR_<Slot>.<tier>`. Godot finds the slots by these names, so don't rename them.
- **Asset tags**: `hollowfront-gear`, the category, item tags (e.g. `pistol`, `operator`), and the tier id.
- **Contact sheets**: `assets/renders/gear/<category>_<short name>_rarities.png`.

## Modelling rules

- **Origin = the attach point.** A held item's origin is the grip, where the fist closes. Model it in Blender with
  **+Y forward** (the barrel or blade) and **+Z up**. The glTF export turns that into Godot's -Z forward, +Y up.
- Metres, real proportions, the flat-shaded scrap style of the station props: boxes, prisms and low-segment
  cylinders built through `GearBuilder` (`box`, `cyl`).
- **GEAR_Body** is worn metal on the shared palette atlas (`assets/textures/T_Outpost_Atlas.png` + `_MR`). Pick a
  palette tone per part (`dark_metal`, `floor_metal`, `ash_grey_dark`, `rust`, `olive`, ...); its UVs land in
  that tone's tile. The GLB carries no images (`export_image_format="NONE"`); GearCatalog puts the
  one shared atlas on GEAR_Body in game, so the atlas is never copied per item.
- **GEAR_Trim** is for flat accent strips: rails, rings, clamps, fins. These carry the rarity colour, so give every
  item a few clearly visible trim parts.
- **GEAR_Glow** is for lights, cells and sights. It is dark on Standard-Issue and glowing on the higher tiers.
- Keep a few hundred vertices per held item (the Scrap Pistol has 260).

## Rarity look rules

Every rarity is one model with material swaps, never a separate mesh. The values live in
`data/gear_catalog.json` → `rarities`, read by both Blender (preview materials) and Godot (GearCatalog), so
Blender and the game can't drift apart.

| Tier | Item rarity | Body | Trim | Glow |
|---|---|---|---|---|
| Standard-Issue | Poor, Common | plain worn scrap | dull grey | off |
| Field-Tested | Uncommon | worn scrap | **green** | dim green status light |
| Reclaimed | Rare | **cleaner, brighter metal** (smoother, more metallic) | **blue** | soft blue |
| Prototype | Epic | clean, cool metal | **purple**, faintly glowing | **bright purple tech glow** |
| Relic | Legendary | **ancient bronze** | burnished orange, faint glow | **strong orange glow** |

- `body`: `tint` multiplies the atlas colour; `roughness_scale` / `metallic_scale` scale the MR texture.
- `trim`: `color`, `roughness`, `metallic`, optional `emission` + `emission_energy`.
- `glow`: `color` + emission `energy` (0 = dark).

## Catalog entry (data/gear_catalog.json → items)

```json
"scrap_pistol": {
  "display_name": "Scrap Pistol",
  "slot": "primary_weapon",
  "category": "weapons",
  "model": "res://assets/gear/weapons/scrap_pistol.glb",
  "attach": {"type": "bone", "bone": "RightHand", "position": [-0.0317, 0.1383, 0.0208], "rotation_degrees": [90, 90, 0]},
  "rarities": ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"]
}
```

- `attach.type`:
  - `"bone"`: a BoneAttachment3D on `bone` of the humanoid `%GeneralSkeleton`, with the model at `position` /
    `rotation_degrees` (Godot Euler) in that bone's space. Weapons are attached this way.
  - `"region"`: armour that replaces a body region of the modular character. Reserved, not implemented yet.
- **Calibrating a hand offset.** RightHand's +Y runs along the fingers. The Scrap Pistol's offset was measured from
  the original pack pistol prop (`assets/props/held/pistol.tscn`, which is validated against the original animated
  rig): its slide gives the barrel axis, its grip side gives "down", and its grip centre is the item origin.
  Re-check new held items with `tools/gear_contact_sheet.gd` (bottom row: in hand, Idle_Gun).

## Adding an item

1. Copy `build_scrap_pistol.py` to `build_<id>.py`; set `ID` and `CATEGORY`, then build the parts with
   `GearBuilder` (origin and axes as above, the three slots).
2. Add the item to `data/gear_catalog.json` → `items` (model path, slot, attach, rarities).
3. Build it headless, which writes `assets/gear/<category>/<id>.blend` and `<id>.glb`:
   `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup --python tools/blender/gear/build_<id>.py`
4. Import it in Godot (`godot --headless --path . --import`).
5. Give the Item a `gear_id` (loot, rewards, a class's `starter_weapon` in data/classes.json).
6. Render the contact sheet:
   `godot --path . --resolution 1920x1080 -s res://tools/gear_contact_sheet.gd -- <id> res://assets/renders/gear/<category>_<name>_rarities.png`
7. Run the verify scripts (`tools/verify_abilities.gd` checks the gear library).

## Blender Asset Browser

`assets/gear` is registered as the asset library **Hollowfront Gear** (Preferences → File Paths → Asset
Libraries; import method Append). Each build marks the item and its rarity duplicates as assets in the category's
catalog (`Gear/Weapons`, ...), with tags and a rendered preview, so they can be dragged into any scene. On another
machine, add the library once: Preferences → File Paths → Asset Libraries → + → `<repo>/assets/gear`.

## In game

`GearCatalog` (scripts/items/gear_catalog.gd):

- `tier_for_rarity(item.rarity)` picks the tier.
- `instantiate(id, tier)` loads the GLB and swaps the three slot materials (the variants are cached per tier).
- `attach(character, id, tier)` adds the `Held_<id>` BoneAttachment3D.

The player shows the equipped weapon's catalog model in the right rarity, and re-attaches it whenever the gear
changes. Weapons without a `gear_id` fall back to the class's held prop (the Soldier's baton and the Corpsman's
medstaff, `[item.*]` in data/npc_roster.cfg).
