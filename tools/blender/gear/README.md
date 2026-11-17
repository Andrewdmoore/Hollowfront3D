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
scripts/items/gear_catalog.gd   GearCatalog: loads a model, applies a rarity, attaches it to a bone by its grip socket
scripts/items/hand_grip.gd      HandGrip: closes the hand's fingers into a fist while an item is held
tools/gear_contact_sheet.gd     renders an item in every rarity, alone and in hand
tools/gear_grip_calibration.gd  calibrates the shared hand offset: poses, fist / barrel numbers, a suggested offset
assets/renders/gear/        contact sheets (<category>_<short name>_rarities.png)
```

## Naming rules

- **Item id**: `snake_case`, describes the item, not its rarity: `scrap_pistol`, `tactical_helmet`.
  The id is the file stem (`<id>.blend`, `<id>.glb`, `build_<id>.py`), the catalog key, the root object
  name in the .blend, and an Item's `gear_id`.
- **Category** = the `assets/gear/` subfolder = the catalog's `category` = the Asset Browser catalog:
  `weapons`, `headgear`, `shoulders`, `back`, `chest`, `legs`, `boots`.
- **Rarity tier ids** (catalog keys, Blender object / material suffixes): `standard_issue`, `field_tested`,
  `reclaimed`, `prototype`, `relic`. Display names: Standard-Issue, Field-Tested, Reclaimed, Prototype, Relic.
- **Rarity assets** in the .blend: the base object `<id>` is Standard-Issue; the others are linked duplicates
  named `<id>.<tier>` (shared mesh, object-level material slots).
- **Materials**: three rarity slots, in this order, named exactly `GEAR_Body`, `GEAR_Trim`, `GEAR_Glow`.
  Rarity copies are `GEAR_<Slot>.<tier>`. Godot finds the slots by these names, so don't rename them. An item may add
  the optional **fixed** slots after them, `GEAR_Fluid` (slot 3: an emissive liquid, `G.fluid_material(color,
  energy)`) and `GEAR_Glass` (slot 4: alpha-blended glass, `G.glass_material(color, alpha)`). Rarity never touches
  these: use them only for something that is the item's identity, such as the Scrap Injector's green vials.
- **Asset tags**: `hollowfront-gear`, the category, item tags (e.g. `pistol`, `operator`), and the tier id.
- **Contact sheets**: `assets/renders/gear/<category>_<short name>_rarities.png`.

## Modelling rules

- Model every item with **+Y forward** (the barrel or blade) and **+Z up**. The glTF export turns that into Godot's
  -Z forward, +Y up. Held items attach by their **sockets** (below), so the mesh origin itself doesn't matter.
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

## Socket rule (weapons)

Every weapon carries two empties, added by `G.add_weapon_sockets(item, grip=..., muzzle=...)` and exported in the GLB
as plain nodes:

| Empty | Where | Orientation |
|---|---|---|
| `Socket_Grip` | the middle of the handle, where the palm wraps it: centred in the handle's thickness, halfway up the part the fingers close on | **+Y along the barrel / blade, +Z up** (the item's own axes when it's modelled as above; `grip_rotation` otherwise) |
| `Socket_Muzzle` | the barrel tip (the muzzle face or emitter), where shots and muzzle effects start | same as the grip: +Y = the shot direction |

- In game `GearCatalog.attach()` puts `Socket_Grip` on the hand bone at **one calibrated offset shared by every
  weapon** (`data/gear_catalog.json` → `attach.weapon`); the item mesh hangs off its grip socket. A new weapon only
  has to place its grip socket right. It never gets its own offset unless it is held differently (see overrides).
- Shots, tracers and muzzle effects leave from `Socket_Muzzle` (`GearCatalog.muzzle()`; the player's
  `muzzle_position()`).
- Every held weapon (pistol, the Corpsman's injector, a later rifle or staff) uses the same rule: Socket_Grip where the right
  hand holds it, Socket_Muzzle at its business end.
- Names are exact (Godot finds them by name). Only the exported item has them; the rarity preview duplicates don't.

## Rarity look rules

Every rarity is one model with material swaps, never a separate mesh. The values live in
`data/gear_catalog.json` → `rarities`, read by both Blender (preview materials) and Godot (GearCatalog), so
Blender and the game can't drift apart.

| Tier (= item rarity) | Colour | Body | Trim | Glow |
|---|---|---|---|---|
| Standard-Issue | gray | plain worn scrap | dull grey | off |
| Field-Tested | green | worn scrap | **green** | dim green status light |
| Reclaimed | blue | **cleaner, brighter metal** (smoother, more metallic) | **blue** | soft blue |
| Prototype | purple | clean, cool metal | **purple**, faintly glowing | **bright purple tech glow** |
| Relic | orange | **ancient bronze** | burnished orange, faint glow | **strong orange glow** |

- `body`: `tint` multiplies the atlas colour; `roughness_scale` / `metallic_scale` scale the MR texture.
- `trim`: `color`, `roughness`, `metallic`, optional `emission` + `emission_energy`.
- `glow`: `color` + emission `energy` (0 = dark).

## Rarity, secondary stats and loot

Items use Hollowfront's five tiers: Standard-Issue, Field-Tested, Reclaimed, Prototype and Relic. They share their ids
with the look tiers above. Old saves and data map Poor and Common to Standard-Issue, Uncommon to Field-Tested, Rare to
Reclaimed, Epic to Prototype and Legendary to Relic (QuestLog save version 3).

- Secondary stats on any gear: Potency (added to tech / spell damage), Healing Power (added to heals, HoT ticks and
  absorb shields), Haste, Critical Strike, Recovery and Armor. Ratings turn into percentages by level, as set in
  `data/classes.json` → `secondary_stats`.
- `stat_budget`: generated gear gets item level x `per_level` x the tier's `mult`. The primary attribute takes all of
  it; each secondary takes `secondary_share` of it. Standard-Issue has the primary only, Field-Tested +1 secondary,
  Reclaimed +2, Prototype +2 on a bigger budget, and Relic the same plus an effect.
- `profiles` decide what a slot or weapon rolls. Guns roll Reflex with Crit / Haste, melee weapons Might with Crit /
  Armor, armour pieces carry Armor by slot. Injectors, Focus Orbs, neural links and implants roll Synapse plus a
  Lifeline (Healing Power) or Blight (Potency) profile, or occasionally Lifeblight (both, at 60%).
- `drop_cap`: ordinary kills drop at most Reclaimed (the starter zone). An enemy's `max_loot_rarity` in
  `data/enemy_types.json` raises its own cap: Prototype is for dungeon bosses.
- `relic_effects`: Relics drop only at max level (60, `data/classes.json` → `max_level`) and always carry one effect:
  Echo Strike, Nanite Siphon, Bulwark Matrix, Overclock or Aegis Plating. A generated Relic from below max level (made
  while the cap was 10) loads as a Prototype without its effect.

## Weapon stats

Every weapon has `items.<id>.weapon_stats`, keyed by tier id (`standard_issue`, `field_tested`, `reclaimed`, `prototype`, `relic`). Each row has:

- `damage_min` / `damage_max`: the auto-attack roll, scaled by the class's main attribute (`auto_attack_scaling`)
- `weapon_speed`: seconds between swings or shots
- stat bonuses, by kind of weapon: `power` (+Might, melee), `precision` (+Reflex, guns), `synapse` and `healing_power`
  (injectors; Healing Power is added flat to every heal)

Stats a row leaves out are 0, and the numbers rise with rarity. `Item.from_dict()` applies the row for the item's
rarity, so a starter weapon, loot or a loaded save always shows the catalog's numbers. Tooltips show the damage range,
speed and damage per second; the character sheet shows the scaled range and DPS.

- `weapon_type`: `melee` or `ranged` (the default). A ranged weapon's swing timer pauses while a cast bar runs; a
  melee one keeps running and only the swing waits.
- `weapon_rules` (top level) covers weapons that aren't catalog items: LootGenerator drops (Blade, Battle Axe, Pulse
  Pistol, Rifle, Cannon). Each type is matched by the end of the item name, and unknown names use `default`. A type
  sets `weapon_type`, `weapon_speed`, level-1 `damage_min` / `damage_max` plus `damage_per_level`, and `stat` (the
  bonus every weapon of the type carries). Rarity scales damage (`rarity_damage`) and the stat (level x
  `rarity_stat`). `GearCatalog.apply_weapon_rule()` applies it, and the item keeps its `weapon_kind`. Old saves'
  statless drops get the same treatment on load: type from the name, level estimated from their biggest stat bonus.
  So no equippable weapon ever lacks damage or speed.
- `held_prop`: a weapon catalogued for its stats before it has a model (`"model": ""`). The hand shows that
  `[item.*]` prop from data/npc_roster.cfg instead.

## Catalog entry (data/gear_catalog.json → attach, items)

```json
"attach": {
  "weapon": {"type": "bone", "bone": "RightHand", "socket": "Socket_Grip",
             "position": [-0.0081, 0.1357, 0.0193], "rotation_degrees": [85.3, -85.5, 174.1],
             "grip_pose": {"animation": "Run_Shoot", "time": 0.0}}
},
"items": {
  "scrap_pistol": {
    "display_name": "Scrap Pistol",
    "slot": "primary_weapon",
    "category": "weapons",
    "model": "res://assets/gear/weapons/scrap_pistol.glb",
    "attach": {"rule": "weapon"},
    "rarities": ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"]
  }
}
```

- `attach` (top level) holds the shared rules. An item's `attach.rule` picks one (default `"weapon"`). Any other key
  in the item's `attach` overrides the rule's value for that item only, e.g. `{"rule": "weapon", "position": [...]}`
  for a weapon held deeper in the fist. Use overrides sparingly. The shared offset is the point.
- `type`:
  - `"bone"`: a BoneAttachment3D `Held_<id>` on `bone` of the humanoid `%GeneralSkeleton`. The model is placed so
    its `socket` sits at `position` / `rotation_degrees` (Godot Euler YXZ) in that bone's space.
  - `"region"`: armour that replaces a body region of the modular character. Reserved, not implemented yet.
- `grip_pose`: while the item is held, a `HandGrip` (SkeletonModifier3D `HandGrip_<id>`, freed with the item)
  overrides the hand's finger bones with that animation's fingers at `time`. Run_Shoot is the one gun clip with a
  closed fist. Idle_Gun, Gun_Shoot, Idle and Walk leave the hand open, so without this the fingers never close.

### Calibrating the shared offset

Because the fist is fixed in the hand's space, the offset is calibrated once, against that fist:

- **Position**: the grip socket at the centre of the curled fingers (proximal / intermediate / distal joints).
- **Rotation**: barrel along the character's forward and the grip's up along world up in the aim frames:
  Gun_Shoot's first frame and Run_Shoot. Not Gun_Shoot ~0.1 s in, which is the recoil kick: the barrel rises
  about 35° there by design. With this offset Idle_Gun, Idle and Walk hold the pistol pointing down along the leg,
  the way the clips carry it.

```
godot --path . --resolution 1920x1080 -s res://tools/gear_grip_calibration.gd -- <gear_id> <out.png> [px py pz rx ry rz]
```

This renders Idle_Gun, Gun_Shoot, Run_Shoot, Idle and Walk: from the right, and close on the palm. Per pose it prints
how far the grip is from the finger centre, each finger joint's distance from the handle axis, and where the barrel
points (forward / up / right). It ends with a `solve args:` line, the suggested offset. Pass six numbers to try an
offset without editing the catalog. Re-check a new weapon here and on its contact sheet (bottom row: aiming,
Gun_Shoot). If it looks wrong, move its `Socket_Grip` in Blender. Don't add an offset.

### Melee weapons (attach rule `melee`)

Batons, blades and axes are held differently from guns, so they share their own rule, `attach.melee`. Sockets come from
`G.add_melee_sockets(item, grip=..., tip=...)`: `Socket_Grip` in the middle of the handle, `Socket_Tip` at the
striking end (trails and impacts start there). Model them with **+Y along the shaft to the striking end** and **+Z the
leading edge**. In Godot that is -Z along the shaft and +Y the edge.

- **Hold**: the shaft runs through the curled fingers the way a fist holds a flashlight. It follows the knuckle line
  (little → index, out of the thumb side), tilted 45° towards the fingers so it crosses the palm diagonally. The edge
  faces the fingers. It is never along the palm normal: that runs the shaft sideways through the hand like a pin.
- **Position**: the fist centre, which differs between the frames. `body_position` gives the rule a position per body
  type (`feminine`: Frame B's smaller hand). `GearCatalog.attach_offset(settings, body)` picks it from the character's
  appearance.
- **Result**: in Idle / Walk / Run the weapon hangs down and forward from the fist. Idle_Sword holds it up and forward
  in a guard. In Sword_Slash the striking end leads the arc.
- **The clips**: the pack's Idle_Sword was Idle with sword fingers, and Sword_Slash's wind-up turned the thumb backward.
  `tools/build_melee_stance.gd` gives Idle_Sword a raised guard arm and bends the wrist forward through the wind-up in
  `assets/animations/humanoid_base.res`. Re-run it after `tools/bake_humanoid_animations.gd`.
- **Size**: one-handed, about 0.6-0.75 m in the hand, with a grip of about 0.15 m (the Scrap Baton is 0.65 m). The hand
  bone scales an item by about 0.96.
- **Check it by eye**, on both frames and in the creator:

```
godot --path . --resolution 1920x1080 -s res://tools/melee_grip_check.gd -- res://assets/renders/gear/melee_grip_check [gear_id ...]
```

  It renders Idle, Walk, Run, Idle_Sword and Sword_Slash (wind-up, strike, follow-through) from the side, the front
  and close on the palm, plus the creator preview (`creator_scrap_baton_<frame>.png` in Idle, `_guard.png` in the
  combat idle). It flags any pose where the shaft points backward or crosses a hanging forearm sideways, and exits 1
  if one does. `gear_grip_calibration.gd`'s melee solve prints the rule's offset from the fist.

## Adding an item

1. Copy `build_scrap_pistol.py` to `build_<id>.py`; set `ID` and `CATEGORY`, then build the parts with
   `GearBuilder` (axes as above, the three slots). For a weapon, add the sockets: `G.add_weapon_sockets(item,
   grip=..., muzzle=...)`.
2. Add the item to `data/gear_catalog.json` → `items` (model path, slot, `"attach": {"rule": "weapon"}`, rarities).
3. Build it headless, which writes `assets/gear/<category>/<id>.blend` and `<id>.glb`:
   `"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup --python tools/blender/gear/build_<id>.py`
4. Import it in Godot (`godot --headless --path . --import`).
5. Give the Item a `gear_id` (loot, rewards, a class's `starter_weapon` in data/classes.json).
6. Render the contact sheet:
   `godot --path . --resolution 1920x1080 -s res://tools/gear_contact_sheet.gd -- <id> res://assets/renders/gear/<category>_<name>_rarities.png`
7. Check the hold: `tools/gear_grip_calibration.gd -- <id> <out.png>` (fist centre a couple of cm away, barrel
   forward in Gun_Shoot / Run_Shoot), and add the item to the Items table at the end of this file.
8. Run the verify scripts (`tools/verify_abilities.gd` checks the gear library and the socket rule).

## Clothing (worn gear, WoW-style)

The creator only sets the body. Clothing is gear: Chest, Legs, Boots, Gloves, Shoulders and Headgear items worn over
a base layer.

- **Base layer**: the v2 bare base bodies (`base_body_lib.py`: sculpted procedurally, part class `base`), one piece
  per region so gear replaces exactly its region: torso (with the arms and hands), legs (the pelvis with the
  underwear) and feet. Skin is the faces' own Skin colour (so the skin tone tints body and head alike) with painted
  muscle shading as vertex colours (soft gradients over the muscle forms, 0.7-1: no bands under the game's light); the
  neck is the body's own column, thicker than the faces' necks, rising under the jaw and the skull to tuck into them; underwear is plain and dark (tinted by the starter outfit's secondary colour):
  boxers on both frames, a tube top on Frame B. Any look (players, and NPCs missing a region) shows these where
  nothing is worn. One neutral body per frame: the creator has no body sliders, so neither the bodies nor any gear
  piece carries shape keys, and gear only has to fit those two bodies. The library also makes the skin weights
  (smooth blends across every joint), written to `assets/gear/clothing/<body>/body_ref.json` for the converter.
- **Body-made garments**: the jackets, vests, shirts and trousers of every set (and the Recon Rags whole) are made
  from the frame's own body surface (`thick_shell` in `build_clothing.py`): the body's polygons offset out along its
  normals, an outer and a reversed inner skin with a rim along every open edge -- closed and double-sided, following
  this frame's chest, hips and limbs exactly, never a pack outfit fitted from outside (Frame B's pack jacket had no
  back; pack trousers folded into shards at the thighs). "Torn" is only small notches along hems and sleeve ends.
  Each piece's `<id>.pins.json` maps every such vertex to the body vertex it came from, and the converter gives it
  exactly that vertex's weights (the nearest body vertices can be on the other thigh). Scarves, wraps,
  tape, straps and knee panels are shells too (a band cast round one leg bridges to the other); trouser hems flare
  over the boots. Pauldrons ride each side's UpperArm bone rigidly (`weights_from: "upper_arms"`).
- **Gear over the v2 bodies**: the remaining pack outfit parts (boots, the scrubs smock) are subdivided and pushed out
  of the body (`base_body_lib.fit`) before the details go on; its own pack skin is dropped, and the base body's skin for that region is added wherever
  the piece leaves it showing (`covered`: bare arms, hands, the neck, a strip under every hem), cloth-coloured where it
  shows through a hole in the cloth (`patch_holes`). So every region meets its neighbours with the body's own skin --
  no fillers. verify_creator ray-checks every torso / legs / feet / gloves mix against its neighbours and the faces (no
  gap, no skin through gear); `clothing_contact_sheet.gd -- base` and `-- gearfit`
  render the mixes (assets/renders/gear/base_body_check.png, base_body_v2_gearfit.png).
- **Starter sets**: each class starts in its recruit set, real Chest / Legs / Boots items listed in
  `data/classes.json` → `starter_outfit`. They are equipped once into empty slots (QuestLog flag
  `starter_outfit:<class>`), which also migrates characters made before clothing was gear. The sets are Soldier:
  Recruit Fatigues, Corpsman: Field Scrubs and Operator: Recon Rags. The creator's starter outfit colours (Body tab)
  tint their `Cloth_Primary*` / `Cloth_Secondary*` surfaces.
- **Ragged line** (levels 1-10, catalog `"ragged": true`): Scrap Plate Vest, Taped Leg Guards, Scrap-Sole Boots,
  Taped Scrap Gloves, Scrap Pauldrons and the Dented Scrap Helmet, plus the Taped Sidearm, Rebar Cosh and Patchwork
  Injector. They come in all 5 rarities but stay scrappy: rarity tints a little `Trim` and cleans the `Patch`
  surfaces, and ragged weapons never glow. LootGenerator drops them up to `stat_budget.ragged_max_level`; the fancier
  looks drop above that.
- **Building**: `build_clothing.py` (helpers in `clothing_lib.py`) makes every piece for both frames from the packs'
  outfit parts, in pack space (T-pose, metres). It recolours the pack mesh onto named materials and adds surface-
  conforming slabs placed by ray casts round the bone axes: patches, scrap plates, padding, tape and wraps, armbands,
  bolts. Gloves are a shell pushed out over the hands, pauldrons are plates over the shoulders, and the helmet is a
  dome. `tools/convert_clothing_parts.gd` then skins each piece to the body skeleton from `body_ref.json`: the base
  pieces (and the body skin in gear) take the body's own weights and shading; gear cloth blends the weights of the
  nearest body vertices facing its way (or takes its pinned body vertex's), so it moves with the body. The output
  goes to `assets/characters/clothing/<body>/` and `data/character_parts.json` (`colors: named`).
- **Material roles** (by name): `Skin*` takes the skin tone, `Cloth_Primary*` / `Cloth_Secondary*` the starter
  colours, `Trim` the rarity's trim colour (muted), `Patch` gets cleaner with rarity, and everything else keeps its
  colour.
- **Overlay slots**: `shoulders` and `hands` are body layers that only gear fills.

```
blender -b --factory-startup --python tools/blender/gear/build_clothing.py
godot --headless --path . --import
godot --headless --path . -s res://tools/convert_clothing_parts.gd
godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- starter res://assets/renders/gear/clothing_starter_sets.png
godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- ragged res://assets/renders/gear/clothing_ragged_line.png
godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- base res://assets/renders/gear/base_body_check.png
godot --path . --resolution 1920x1080 -s res://tools/clothing_contact_sheet.gd -- gearfit res://assets/renders/gear/base_body_v2_gearfit.png
godot --path . --resolution 1280x720 -s res://tools/gear_fit_audit.gd   (every starter set and the ragged line, both frames,
                                                                    front / side / back / three-quarter: assets/renders/gear/fit_audit/)
godot --headless --path . -s res://tools/verify_gear_fit.gd [-- <debug_dir>]
                                                                    (every piece, both frames, rest pose and Idle, 8 views:
                                                                    holes, inverted faces, spikes, floating pieces)
godot --path . --resolution 1920x1080 -s res://tools/base_body_deform.gd          (the bare bodies through 9 clips)
godot --path . --resolution 1920x1080 -s res://tools/base_body_ingame.gd -- res://assets/renders/gear/base_body_v2_ingame <tag>
                                                                    (in the outpost, day and dusk, game camera + close-ups)
blender -b --factory-startup --python tools/blender/build_base_bodies_v2.py     (the sculpt's .blend, a review sheet)
```

### Proportions, stance and posture (v3, v4)

The bodies are shaped in three places; all of them are needed for the look:
- **Sculpt** (`base_body_lib.py`): v3 took the boxy chest shelf out (a soft pec plane, a straight shoulder slope with a
  trapezius ridge); v4 (a square, heroic build) widened the chest again, rounder (`TORSO`, `TORSO_P`), tapered the
  waist, rounded and filled the deltoids (`ARM` rows, the crown `lift`), thickened the arms (`ARM_A`, `ARM_B`) and legs
  (`LEG_THICK`) and made the hands a little bigger (`HAND_SIZE`, `HAND_LEN`); Frame B in her own proportions. Rebuild with `build_clothing.py` + `build_npc_gear.py`,
  `--import`, `convert_clothing_parts.gd`: every body gear piece is refitted to the new torso.
- **Skeleton** (`CharacterBuilder._proportions`, at build time): the Shoulder and UpperArm joints drawn in
  (`SHOULDER_IN`, per frame) and the Head bone scaled (`HEAD_SCALE`, 1.09 since v4). The shared clips only key rotations (and the
  hips' position), so these hold while they play; everything skinned or attached follows (faces, hair, headgear, worn
  gear, held items). The pack's own rest pose is untouched, so the Blender side still builds on the original joints.
- **Posture** (`scripts/characters/posture_modifier.gd`, a SkeletonModifier3D after RelaxedHands): straightens the upper
  spine, draws the shoulders back and lifts the chin on top of every clip; `set_target()` eases it down in combat
  (`COMBAT`), in emotes (`POSED`) and while sitting (0.6). The standing stance (arms beside the torso, feet under the
  hips) is built into the Idle / Idle_Neutral clips themselves (`tools/build_stance.gd` `STANCE`, solved through this
  modifier's constants), so every model and every tool that plays Idle -- the gear fit audit included -- sees it.
  `docs/POSTURE.md` has the diagnosis, the rebuild chain and `tools/verify_posture.gd`'s bands.

### The pelvis, the waist and the hems (v5)

- **One lower body** (`base_body_lib.legs`): the pelvis is two half shells (`PELVIS` rows, `PELVIS_N` points each, front
  midline round the hip to the back midline) meeting on the midline; at the crotch (`CROTCH`) each side's last ring
  closes with a gusset on the midline and carries on as the thigh's loft (`LEG`, `LEG_N` points from `LEG_A0`, so the
  rings line up) to the ankle. The hips flow into the thighs (`PELVIS_THIGH`: the thighs' fronts swell out of it,
  `PELVIS_GROIN`: the front curves back into the crotch, the glutes over a fold), and the thighs never cross the
  midline (`LEG_INNER`). No loft is plugged into another.
- **The belt line** (`BELT`, `WAISTBAND`): every pair of trousers (`build_clothing.trouser_shell` + `waistband()`,
  NPCs' too) covers the pelvis up to a waistband standing a little proud at the belt line; under trousers the pelvis
  above it is left out (the torso's bottom row is below the belt line on both frames).
- **Chest garments end at the waist** (`build_clothing.chest_polys`, `hem_flare`, `thick_shell(level=...)`): a level
  hem on the waistband's bottom ring -- shirts tucked inside the waistband (`TUCK`), jackets, vests and smocks hanging
  just over it (flared clear of it); never pelvis below it, so nothing hangs between the legs. Long coats and aprons
  (NPCs) are Hips skirts outside both legs.
- **What keeps it clean in motion**: a legs shell never crosses the midline (`thick_shell` caps the offset of vertices
  facing the other leg); `convert_clothing_parts.gd` finds a vertex's pin within a micrometre (a missed pin fell back
  to the nearest body vertices facing its way -- for an inner layer, the other thigh's -- and folded the trousers'
  inner layer out between the legs in Idle).
- `tools/hip_shots.gd -- <dir> <tag>` renders the hip close-ups (both frames, bare and each starter outfit, front / side
  / back; walk, run, sit): `assets/renders/characters/hips/before_*` and `after_*`.

The default Idle and Run are Mixamo clips since v4 (`tools/import_mixamo_clips.gd` `ASSIGN`; the pack's are
`Idle_Pack` / `Run_Pack`); `tools/anim_compare.gd` renders before / after sheets for a swap.
`tools/character_v3_shots.gd` (cantina: bare / geared, seated) and `tools/character_v4_shots.gd` (idle, combat idle,
walk, run, cast, dance) render the in-game shots; `tools/verify_sitting.gd` checks the proportions and the posture.

## NPC gear (the named NPCs' own looks)

Each named NPC is a creator look (face type, hair, facial hair, brows, details, colours; no mouth) wearing their own
NPC gear: part class `npc_gear`, never a catalog item, never loot, never offered by the creator. `build_npc_gear.py`
builds it on the NPC's frame the way `build_clothing.py` builds clothing (it imports that file's helpers):

- **Garments** (slots `torso` / `legs`): technician jacket, warden coat, field-medic coat, recon shirt, fishing vest,
  blouse with apron bib, bar vest, layered trader coat and each NPC's trousers. They are `thick_shell`s of the body's
  own polygons, closed and pinned, and take the body's weights like the starter sets. Boots come from the gear sets.
- **Accessories** (slot `accessory`, `CharacterAppearance.accessories`, NPC looks only): rigid pieces skinned to one
  SkeletonProfileHumanoid bone (`weights_from: "bone:<Bone>"`), so they ride that bone on any body with the profile.
  Head pieces are fitted to the NPC's own face and hair GLBs. Body pieces are fitted to the frame's cross-sections
  (support distances: belts, holsters, pouches, packs, rifles).
- **Skirts** (coat tails, aprons; `"skirt:<Bone>"`): on the Hips at the waistband, taking more of the nearest leg
  weights towards the hem (`SKIRT_FOLLOW`). A thigh swung forward in an idle then carries the cloth instead of poking
  through. Weights are sampled on a 5 cm grid, so the outer skin, the inner skin and small details on them bend as one.
- `data/npc_roster.cfg` holds each full look (`appearance` with `accessories`), plus an optional `stance`
  (`scripts/npc/npc_pose_modifier.gd`: `tablet`, `hand_on_hip`) and `cast_emitter` (a class whose emitter prop the
  NPC wears: Iri has the Corpsman's nanite bracer).

| NPC | Frame | Garments | Accessories (bone) | Silhouette |
|---|---|---|---|---|
| Tech-Adept Mira Sennit | B | technician jacket (hi-vis bands), work trousers | headset with boom mic (Head), tool belt with pouches and wrench (Hips), data tablet (LeftHand) | headset cups, tablet held up (`tablet` stance) |
| Warden Kael Drauggr | A | warden coat with chest plate and gorget, armoured trousers | three-lame pauldron (LeftShoulder), gun belt and holstered sidearm (Hips) | one huge shoulder |
| Lifewright Iri Calloway | B | field-medic coat with a green-cross armband, scrub trousers | coat tails to the knee (Hips, skirt), med pouch (Hips); nanite bracer | long open coat, ponytail |
| Deadeye Cyrus Vane | A | recon shirt with chest rig, trousers with thigh straps | long rifle slung across the back (UpperChest), targeting visor (Head) | barrel over the left shoulder, hand on hip |
| Pip | A | patched teal coolant-tech coveralls (hazard bands, name tape, knee pads) | tinted goggles (Head), rebreather hung round the neck and tool harness (UpperChest), tool belt with glowing sample vials (Hips); the telescoping rod is a held prop | wild gray hair, rod held out over his pool |
| Kassius Vol | A | long worn signal coat (high collar, lapels, patches) over a dark shirt, worn trousers | mane of long curls (Head; Hair* takes the hair colour), coat tails to the shin (Hips, skirt), signal harness with three lit antennae, a transceiver and cables (UpperChest); the instrument is a held prop | the mane, the antennae over his head |
| Ashfall Security (both frames) | A, B | security armour (plates, shoulder caps, bracers, amber unit stripe), armoured trousers | duty belt with holstered sidearm (Hips), helmet with the visor down or raised (two pieces, Head: fitted round every face of the frame over a buzz cut), radio pack with whip antenna (UpperChest, some of them); the carbine is a held prop | helmet, plates, carbine |
| Old Tamsin | B | blouse with rolled sleeves and apron bib, trousers | apron skirt (Hips, skirt), ladle (Hips), bun (Head; Hair* takes the hair colour) | bun on the crown, long apron |
| Barkeep Hollis Crane | A | shirt with rolled sleeves under a bar vest, trousers | bar towel over the right shoulder (UpperChest), dark half apron (Hips, skirt) | top knot, towel, half apron |
| Trader Sol | B | layered trader coat with scarf and sash, trousers | coat tails (Hips, skirt), goggles pushed up (Head), frame pack with wares (UpperChest) | towering pack, poles, lantern |

```
blender -b --factory-startup --python tools/blender/gear/build_npc_gear.py [-- mira kael ...]
godot --headless --path . --import
godot --headless --path . -s res://tools/convert_clothing_parts.gd
godot --path . --resolution 1920x1080 -s res://tools/npc_renders.gd     (assets/renders/npcs/: lineup, silhouettes,
                                                                    turnarounds, face close-ups)
godot --path . --resolution 1920x1080 -s res://tools/verify_npcs.gd [-- res://assets/renders/npcs/ingame]
```

The guards share one kit: `[uniform.security]` in the roster (one look per body type) under each `[Guard_*]`'s own
face, colours, helmet and radio (`CharacterCatalog.appearance_for`: the section's keys win, accessories add up).

**Held props** (`build_npc_props.py` -> `assets/props/npc/`: the security carbine, Pip's rod, Kassius' instrument and
amp) are gear-library primitives on the atlas, not items. Roster `props` hands one to
`scripts/npc/hold_pose_modifier.gd`, which places it in the body's own axes every frame and puts the hands on its
sockets (two-bone IK, fists from the `Run_Shoot` fingers): `rifle_ready` / `rifle_aim` / `rifle_slung`, `rod`,
`instrument` / `instrument_slung`; plus the `salute` / `nod` gestures and turning the head to look. `set_props` sets
one down beside the NPC (the amp), `fishing_line` hangs Pip's line from the rod tip to the water.

```
blender -b --factory-startup --python tools/blender/gear/build_npc_props.py
```

Mixamo clips worth downloading for them (Y Bot, "Without Skin", 30 fps, In Place; drop into `assets/packs/mixamo/`
named as the clip, then `tools/import_mixamo_clips.gd`): **Guitar Playing** -> `Guitar_Playing.fbx` (Kassius' roster
`play_clip`: picked up automatically, it then drives his hands instead of the procedural strum), **Salute**, **Rifle
Idle** / **Rifle Aiming Idle**, **Rifle Walk** / **Walking With Rifle**, **Head Nod Yes**, **Standing Idle Looking
Around** (gate guards) and something for Pip -- search "fishing" (a cast / idle-holding pose). Only `Guitar_Playing`
is wired up so far; the others would replace procedural poses.

`verify_npcs` checks each look against the roster: no mouth, the NPC's own garments, every accessory on its bone (a
bone both frames have), the stances and the bracer. It also renders flat-black silhouettes from the front and the side
and requires every pair to differ in at least 15% of their combined outline.

## Item icons

Every catalog item with a model gets a 64 x 64 inventory icon per rarity: `assets/icons/gear/<id>_<tier>.png`. Each one
is the model rendered from one angle per category (weapons diagonal, barrel or striking end to the top right;
headgear three-quarters from the front) on a dark rounded square tinted by the rarity, with a rarity rim. Rebuild them
after adding or changing a model, then import:

```
godot --path . --resolution 1280x720 -s res://tools/build_gear_icons.gd [-- <gear_id> ...]
godot --headless --path . --import
```

`GearCatalog.icon(item)` loads the icon for an item's `gear_id` and rarity. Generated Blade / Battle Axe drops take
their weapon rule's `gear_id`, so they get the model and the icon too. `ItemSlot` (bags, character-sheet gear slots,
the loot window, quest rewards) shows the icon, and the item tooltip shows it beside the name. Items without a model
keep the initials plate. The contact sheet of every icon is `assets/renders/gear/icons.png`.

## Blender Asset Browser

`assets/gear` is registered as the asset library **Hollowfront Gear** (Preferences → File Paths → Asset
Libraries; import method Append). Each build marks the item and its rarity duplicates as assets in the category's
catalog (`Gear/Weapons`, ...), with tags and a rendered preview, so they can be dragged into any scene. On another
machine, add the library once: Preferences → File Paths → Asset Libraries → + → `<repo>/assets/gear`.

## In game

`GearCatalog` (scripts/items/gear_catalog.gd):

- `tier_for_rarity(item.rarity)` picks the tier.
- `instantiate(id, tier)` loads the GLB and swaps the three slot materials (the variants are cached per tier).
- `attach(character, id, tier)` adds the `Held_<id>` BoneAttachment3D (grip socket on the shared offset) and the
  `HandGrip_<id>` fist. `muzzle(held)` returns its `Socket_Muzzle`.

The player shows the equipped weapon's catalog model in the right rarity, and re-attaches it whenever the gear
changes. Weapons without a `gear_id` fall back to the class's held prop (the Soldier's baton, `[item.*]` in
data/npc_roster.cfg).

## Items

| Id | Contact sheet | Notes |
|---|---|---|
| `scrap_pistol` | `assets/renders/gear/weapons_pistol_rarities.png` | Operator starter. 6-8 damage / 2.6 s, +1 Reflex (Standard-Issue) up to 18-24 / 2.1 s, +16 Reflex (Relic). |
| `scrap_baton` | `assets/renders/gear/melee_grip_check/scrap_baton_frame_a.png` | Soldier starter, sci-fi riot baton, 0.65 m in the hand, 0.15 m grip. `melee` rule. 4-6 / 2.8 s, +1 Might (Standard-Issue) up to 16-22 / 2.3 s, +16 Might (Relic). |
| `loot_blade` | `assets/renders/gear/melee_grip_check/loot_blade_frame_a.png` | Every generated "Blade" drop (weapon_rules gear_id): a machete-like scrap blade, edge on +Z. `melee` rule. |
| `loot_battle_axe` | `assets/renders/gear/melee_grip_check/loot_battle_axe_frame_a.png` | Every generated "Battle Axe" drop: a one-handed haft axe, bit on +Z. `melee` rule. |
| `scrap_injector` | `assets/renders/gear/weapons_injector_rarities.png` | Corpsman starter dart gun, auto-attack only. Three vials of green fluid on the right (the middle one cracked) in the fixed GEAR_Fluid / GEAR_Glass slots, so they stay green in every rarity. Fires glowing darts from Socket_Muzzle (data/classes.json `projectile`). Shared weapon offset, no override. Per-rarity `weapon_stats`: damage range, speed, +Synapse, +Healing Power. |

## Headgear (the packs' hats and helmets)

`build_pack_headgear.py` turns the Quaternius packs' headwear into Headgear items. The packs live in `assets/packs/`
and aren't in git. The items are Hard Hat, Straw Hat, Spacesuit Helmet, Tactical Helmet and Comms Headset.

- Each is the pack mesh split off its head. Its colours are mapped onto the rarity slots (GEAR_Body on a palette tone,
  GEAR_Trim, GEAR_Glow), with small lamps added where the original had no light.
- It's turned to the gear convention: +Y = facing, +Z = up. `Socket_Head` sits where the `helmet` attach rule puts it
  on the Head bone (rotation 180°: the packs face -Y), so each piece sits exactly as it did on the pack head.
- `attach.fit` scales an item for the frame it wasn't modelled on (feminine 0.9, or Frame B's headset x1.12 on Frame A).
  `hides` is hair / facial_hair / face / headwear. `hair_under: "buzz"` shows a buzz cut under a hat instead of a bald
  head.
- `loot` is the item's drop profile. LootGenerator's headgear drops are these items: primary, secondaries, and Armor
  scaled by `armor_scale`.
- The creator doesn't offer hats or helmets. The same pieces stay as NPC-only appearance headwear for roster looks.
- Contact sheet: `godot --path . --resolution 1920x1080 -s res://tools/gear_contact_sheet.gd -- headgear res://assets/renders/gear/headgear_rarities.png`

| Id | Stats (loot) | Hides |
|---|---|---|
| `hard_hat` | Vitality; Armor (x1.5), Recovery | hair (buzz cut under it) |
| `straw_hat` | Vitality; Recovery, Haste; light Armor | hair (buzz cut under it) |
| `spacesuit_helmet` | Vitality; Armor, Recovery | hair, facial hair, face |
| `tactical_helmet` | Might; Armor, Critical Strike | hair, facial hair, face |
| `comms_headset` | Synapse; Recovery, Haste; little Armor | nothing (only cosmetic headwear) |

Old saves: a Salvager Helmet (the retired placeholder cone) loads as a Tactical Helmet (Item.GEAR_MIGRATION).

## Class props

Built with the same library (palette, slots, sockets) but they aren't items: no rarities and no catalog entry. The
class data places them.

| Prop | Build | Notes |
|---|---|---|
| `assets/props/class/nanite_bracer.glb` | `build_nanite_bracer.py` | The Corpsman's left-wrist nanite emitter (data/classes.json `corpsman.cast_emitter`). `Socket_Wrist` is aligned to LeftLowerArm (80% of the way to the wrist, housing on the back of the forearm). `Socket_Emitter` is the lens where every Corpsman spell (effect_source `cast_hand`) leaves. Its GEAR_Fluid glows `glow_idle`, rising to `glow_casting` while a cast bar runs. Attached by `GearCatalog.attach_prop()`. |

## Appearance library (character heads)

The character creator's heads are built the same way, tagged as appearance assets instead of gear. Each piece is a
static mesh in the packs' character space, and the converter skins it onto the frames:

```
tools/blender/gear/
  appearance_lib.py         pack head import / split by material and island, radial shells, tubes, blobs, decals
  build_appearance.py       every piece of both frames (needs the Quaternius packs in assets/packs/)
assets/gear/appearance/
  <body>.blend              the source: every piece as an asset (catalog Appearance/<Slot>, tags hollowfront-appearance,
                            the slot, the frame, the style)
  <body>/<id>.glb           each piece alone (+Y up, flat-shaded, role-named materials)
  manifest.json             pieces (slot, style, display name, class, the face it fits, hides) + legacy_heads
tools/convert_appearance_parts.gd   skins the GLBs: assets/characters/appearance/<body>/<id>.scn + data/character_parts.json
```

| Slot | Pieces | Notes |
|---|---|---|
| `head` | 3 bald face types per frame | The pack face split from its hair. Frame B's open scalp is closed with a cranium shaped like Frame A's skull. Two variants per frame are shaped with gaussian bumps (jaw, cheekbones, brow, nose, chin). |
| `hair` | buzz cut, short crop, slicked back, mohawk, shaved sides + top knot, ponytail, long tied back, braids, dreadlocks, bob, messy + the packs' own | Radial shells over every face of the frame (so they fit them all), solidified, plus tubes / blobs. Bald = no piece. |
| `facial_hair` | Frame A: stubble, full, short boxed, goatee, mustache, mutton chops, braided + the pack's | One per face type. |
| `brows`, `scar`, `eyewear`, `face_paint`, `piercing` | brows ×6, cheek / eye / lip scars, eyepatch, ocular implant (Glow lens), 5 paint decals, 5 piercing sets | One per face type. Decals are strips projected onto the face from the front. |
| `headwear` | the packs' hard hats, straw hat (NPC), spacesuit and tactical helmets, comms headset | `hides`: hair (a buzz cut shows under hats), facial hair, the face. |

Material names are the roles Godot tints (CharacterBuilder): `Skin*`, `Eye`, `Hair*`, `FacialHair*`, `Brow`, `Scar`,
`Glow`. Every other name keeps its colour.

Build, import, convert, check:

```
blender -b --factory-startup --python tools/blender/gear/build_appearance.py [-- --preview <dir>]
godot --headless --path . --import
godot --headless --path . -s res://tools/convert_appearance_parts.gd
godot --headless --path . -s res://tools/verify_creator.gd
godot --path . --resolution 1920x1080 -s res://tools/creator_renders.gd -- hair|beards|faces <out.png>
```

