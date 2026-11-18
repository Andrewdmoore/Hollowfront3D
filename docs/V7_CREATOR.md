# v7 creator, stage 1: POLYGON Sci-Fi Worlds

> **Stage 2 is done**, and v7 is the game's bodies: see [V7_STAGE2.md](V7_STAGE2.md). This page describes stage 1.
> Since then the Civilian base layer is a plain undersuit, the alien faces are NPC-only, and the gear is refitted, so the
> "Known limits" below no longer apply.

Branch `wip/v7-creator`, cut from `wip/v6` with v6 kept intact. Review sheet:
`assets/renders/characters/v7/V7_CREATOR.png`. The pack's extra pieces are catalogued as gear candidates in
[V7_GEAR_FROM_PACK.md](V7_GEAR_FROM_PACK.md).

## The pack

**POLYGON Sci-Fi Worlds v1.01** (Synty), a Unity package: an uncompressed tar of GUID folders, 3,829 entries.
- **Location:** moved to `assets/packs/synty/scifi-worlds/`, which is git-ignored. Nothing from it is tracked.
- **Extraction:** `tools/unitypackage_extract.py` rebuilds the paths from each entry's `pathname` into `extracted/`, adds a `.gdignore`, and writes `guids.json`.
- **Prefabs:** `tools/v7_prefabs.py` reads the character prefabs (Unity YAML) into `v7_work/prefabs.json`, recording which mesh, atlas and attachments each one uses and which bone each attachment sits on.

## Inventory

**Characters: WHOLE, not modular.** Each character is one skinned mesh using one atlas. Hair, beards, hats, helmets,
masks, packs, pouches and pads are separate static meshes that the prefabs hang on bones.

| Rig | Characters | Frame A (male) | Frame B (female) |
|---|---|---|---|
| Standard Synty rig (50 bones), `Characters.fbx` | 15 | Male_01, Scavenger_01, Soldier_Male_01 / 02, SpaceSuit_Male_01 / 02, Strider_Male_01, SpaceSuit_Alien_Male_01 | Female_01, Scavenger_02 / 03, Soldier_Female_01, SpaceSuit_Female_01 / 02, SpaceSuit_Alien_Female_01 |
| "Big rig" (51 bones, +Belly_01, wider and taller), `BR_Characters.fbx` | 5 | AlienArmor, AlienChef, AlienCombat, AlienRock, AlienSpikes (+ tail) | – |

**Skeleton.** The standard rig is the POLYGON Starter rig, the same one v6 uses. Retargeted through
`bone_maps/synty_scifi.tres`, every bone's rest matches v6's skeleton to 0.0° and 0.0 cm. So v7 plays v6's clip
library, with the natural Synty stance from `tools/build_v6_anim.gd`, unchanged; no pack-specific clip set is needed.
- **Fingers:** a thumb, an index finger and a "mitten" chain, as in v6. This FBX names both hands' finger bones alike; the importer suffixes the right hand's `_2`.
- **Big rig:** the rest pose differs (offsets up to 40 cm), so our clips don't fit it. Those aliens would need their own clip set if they become NPCs.

**Faces.** Every human character shares one head mesh per frame; only the atlas swatches differ, and skin is the
creator's colour. The suited aliens have the only other head. So there are **two faces per frame: Human and Alien.**

**Atlas.** One 4K palette atlas in **12 colour variants** (`Texture_01..04_A/B/C`), plus **12 skin-tone alternates**
that are the same atlas with the skin swatches changed.
- **Recolour shader:** the pack's `ColourChange` shader layers primary, secondary, skin, hair and emissive colours over the atlas through masks. Its masks mark prop swatches, though, not character regions.
- **Our recolour:** the skin-alternate difference marks the skin swatches and `Hair_Mask` marks the hair. Those two, plus the Eyes / Eyebrows bones, drive our colour roles.
- **Variants per character:** the prefabs use 01_A (most), 02_C (the soldiers) and 03_C (Scavenger_01).

**Attachments: 79.**
- Hair: Hair_Male_01–04, Hair_Female_01–04, and 6 VR hair+headset combinations.
- Beards: 4.
- Headwear: 4 hats, 5 helmets, 6 space helmets (glass is a second mesh), 2 head masks, a gas mask, strap goggles, 5 VR visors, a chef hat.
- Neck: a neck mask.
- Back: 6 backpacks.
- Shoulders: 4 pads.
- Belt and body: 13 pouches, 3 patches, a chest plate, a bottle, a smoke grenade, 4 chef tools.
- Weapons: 74 weapon and scope prefabs.

## What the creator is (basic)

Body type (the male / female icons), face (Human / Alien), hair (8 styles on both frames), facial hair (4 beards,
Frame A), brows (the pack's own, tinted), skin tone, eye colour, hair / facial-hair / brow colours, and the
starter-outfit colours. Everyone wears the Civilian clothes (Male_01 / Female_01) as the base layer. The starter
outfit colours tint that base layer's two main swatches (`Cloth_Primary` / `Cloth_Secondary`). The creator UI,
icons, name rules, class selection and save format are untouched: it builds whatever library is active.

## Pipeline

1. `tools/unitypackage_extract.py`
2. `tools/v7_prefabs.py`
3. `tools/v7_import.gd`: copies into `assets/packs/synty/v7_work`, imports, and writes the BoneMap into the `.import`. Run it until it says it's done.
4. `tools/v7_build_parts.gd`: writes `assets/characters/v7/` and `data/character_parts_v7.json`.
5. `tools/v7_shots.gd <set>` renders the tiles, then `tools/v7_sheet.py` lays out the sheet.

**The parts library** follows v6's conventions: mesh space is rest space / 100, +Z up, triangles flat-shaded. The
Civilian is cut into regions by the bone each triangle follows most: head, brows, torso (arms and hands included),
legs, feet. Colour roles come from material names, as CharacterBuilder already reads them. Each triangle's atlas
swatch is baked into its vertex colour, so an untinted part looks exactly as the pack made it.

**Hair and beards** are rigid on Head, at the prefabs' placement (bone rest × Unity offset, mirrored in X). The
pack lineup in the sheet confirms the placements: hats, helmets, VR visors and hair all sit where Synty put them.

## Switch, migration, game code

- **Switch:** `CharacterParts.PATHS` gains `v7`. On this branch `project.godot` sets `characters/body_version="v7"`; set it to `v6` or `v4` to fall back. `HOLLOWFRONT_BODY_VERSION` overrides it per run.
- **Shared rig:** `CharacterParts.synty_rig()` (v6 and v7) picks the Synty clip library and the sitting offsets.
- **Migration:** existing characters and the NPC roster migrate through the library's `migrate` map (415 ids):
  - every v4 / v6 face → Human;
  - hairstyles and beards → the closest pack style;
  - every brow style → Natural;
  - outfits → the Civilian base layer;
  - scars, eyewear, paint, piercings and headwear → none.
- **Gear:** `CharacterGear.apply` skips a gear region whose part the library lacks, so the body's own part stays. Bone-attached gear (weapons, props, the Corpsman bracer) works unchanged, since the bone names are the same.

## Gear plan (not done in stage 1)

**How our gear maps.** Gear is body-region swaps (torso / legs / feet / hands / shoulders / waist / head parts per
frame) plus bone attachments (weapons, props).

1. **Bone attachments work today.** v7's skeleton is v6's, bone for bone, so weapon grips, held items, the bracer and the helmet hide rules carry over as they are.
2. **The six families can reuse v6's refits.** `assets/characters/v6/*` (217 parts: Scrap, Salvager, Frontier Guard, Cinder Rat, Kessler, Brood-Chitin, the starter sets and NPC gear) are skinned to the same skeleton, so they load on v7 bodies unchanged. Refitting needs:
   - **(a)** Copy their part entries into `character_parts_v7.json`, plus the `npc_gear` pieces.
   - **(b)** Check the seams against v7's own regions. v6's gear meets the v6 Starter body at level cuts (waist 0.955 m, ankle 0.095 m), while v7's base layer is cut by bone weight. Where a gear torso meets the Civilian jeans, a gap or an overlap at the waist is likely. Fix: give v7's base layer the same level cuts and overlap strips as v6 (`build_v6_bodies.py`'s cut / OVERLAP), or refit (`v6_refit_gear.gd`) against the v7 Civilian.
   - **(c)** Helmets against the pack hair. Our `hair_under` buzz style maps to Crew Cut.
   - **(d)** Run `verify_gear_fit` / `verify_gear_families` on v7.
   
   Expect about a day, most of it (b).
3. **The pack's outfits as gear regions.** Each pack character's torso / legs / feet cut the same way is a ready region piece. Their colour roles take our rarity tint and outfit colours. [V7_GEAR_FROM_PACK.md](V7_GEAR_FROM_PACK.md) lists them by slot, family, tier and level band. To make one an item:
   - give it a gear catalog entry whose `parts` name the v7 part;
   - add a v6 version (refit) if v6 must keep working.

## Known limits (stage 1)

- **Space helmet glass:** the second mesh in those FBXs is not carried. Gear-list item only.
- **Creator HEAD-tab zoom:** frames the Synty head a little tight. Tune `ZOOM_MIN` if the creator ships on v7.
- **NPCs on v7:** they lose their NPC gear pieces (not refitted) and wear the Civilian base layer.
- **Gear-region items on v7:** they show the base layer until the plan above is done. The v7 test suite (gear fit, NPC looks) is red for the same reason.
- **Randomize:** picks the Alien face half the time (two faces). Weight it if that's too many.
- **Licence:** the converted parts (derived from Synty assets) are committed, as for v6. The raw pack never is.
