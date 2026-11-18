# POLYGON Sci-Fi Worlds: add-ons as gear candidates

The v7 creator is basic (body type, face, hair, facial hair, brows, skin / eye / hair colours, starter-outfit
colours: [V7_CREATOR.md](V7_CREATOR.md)). Everything else the pack ships for its characters is listed here as a
**gear candidate**.

**Stage 2 status** ([V7_STAGE2.md](V7_STAGE2.md)): the Scavenger, Soldier and Spacesuit pieces are in loot as three
band families, Scavenger 5–8, Trooper 9–13 and Spacer 12–14. The other hats, helmets, masks, visors, the light
pauldrons and the pouch belts are v7 parts (NPC looks, later items).
- **Not yet:** the weapons (grip calibration), the shields, the backpacks other than the Field Pack, the chef set, and the Strider / Envoy families.
- **Dropped:** the Vac-Helms III–VI, whose glass bubble needs a transparent part shader.

**Columns**
- **Slot**: our gear slot (Headgear, Shoulders, Chest, Gloves, Belt, Legs, Boots, Back, Weapon).
- **Kind**: how it would be worn.
  - *bone*: a rigid mesh on one bone, like our weapons and props. The prefab tells us which bone and offset (`tools/v7_lib.gd placement()`).
  - *region*: a body-region piece that replaces the torso, legs or feet part, cut from one of the pack's whole characters by bone weight (`tools/v7_build_parts.gd`).
- **Family / tier**: a suggested gear family, existing or new, and the rarity it reads best at.
- **Levels**: a suggested level band. The Ashen Reaches are 1–13, the Underdeep 12–14, and "later" means zones after the Reaches.

**Recolouring.** Every piece bakes its atlas swatch per face as a vertex colour. The two most-used cloth or plate swatches become the `Cloth_Primary` / `Cloth_Secondary` colour roles; any glowing swatches become `Glow`; everything else stays as made. So every piece can take:
- our rarity tint ramp, from Standard-Issue (dull, worn) to Relic (bright trim, glow);
- the player's outfit colours.

The four atlas colour variants (A/B/C) give each piece two more free colourways, for example the same helmet at
Field-Tested and Reclaimed.

## Headgear (bone: Head)

| Pack piece | Our name (draft) | Hides | Family / tier | Levels |
|---|---|---|---|---|
| Hat_01 | Knit Beanie | hair → buzz | Scrap · Standard-Issue | 1–4 |
| Hat_02 | Trooper Beret | – | Frontier Guard · Field-Tested | 9–13 |
| Hat_03 | Peaked Cap | hair → buzz | Salvager · Standard-Issue | 5–8 |
| Hat_04 | Scav Wide Hat | hair | Salvager · Field-Tested | 5–8 |
| Helmet_01 | Combat Helmet | hair | Frontier Guard · Reclaimed | 9–13 |
| Helmet_02 | Pilot Helmet | hair | new *Void Pilot* · Field-Tested | later |
| Helmet_03 | Headset Helmet | hair | Salvager · Reclaimed | 5–8 |
| Helmet_04 | Visor Helmet | hair, face | Kessler Containment alt · Prototype | 12–14 |
| Helmet_05 | Heavy Helmet | hair, face | Frontier Guard · Prototype | 11–13 |
| Helmet_Space_01 / 03–06 (+ Glass) | Vac-Helm I–V | hair, face | new *Spacer* family · Field-Tested → Relic across the five | later (orbital zones) |
| Helmet_Space_02 | Open Vac-Helm (hangs on the back when open: Spine_03 in the prefab) | – | Spacer · Standard-Issue | later |
| Head_Mask_01 | Balaclava | hair | Cinder Rat · Field-Tested | any |
| Head_Mask_02 | Filter Face Mask | facial hair | Scrap · Field-Tested | 3–4 |
| GasMask_Thin_01 | Thin Gas Mask | facial hair | Salvager · Reclaimed | 6–8 |
| Goggles_Strap_01 | Strap Goggles | – | Salvager · Standard-Issue | 5–6 |
| VR_01 … VR_05 | Tactical Visors (VR-01 … 05) | – | Operator class flavour · Field-Tested → Prototype | 4–13 |
| VR_01–03 *with hair* (VR_0x_Hair_0x) | the same visors with a hairstyle baked in: use the plain visor plus the player's own hair instead | – | – | – |
| Chef_Hat_01 | Galley Toque | hair | vendor cosmetic (Tamsin) | any |
| Strider hood (Strider_Male_01's head region) | Strider Hood | hair, face | new *Strider* family · Reclaimed | later |

## Shoulders (bone: LeftShoulder / RightShoulder, Clavicle in the pack)

| Pack piece | Our name | Family / tier | Levels |
|---|---|---|---|
| Shoulder_Small_L_01 + Shoulder_Small_R_01 (Soldier_Male_02 places them) | Light Pauldrons | Frontier Guard · Field-Tested | 9–13 |
| Shoulder_Large_L_01, Shoulder_Large_L_02 (left only, no prefab placement) | Heavy Pauldron (single, left) | Cinder Rat / Frontier Guard · Reclaimed | 10–13 |

## Chest (region: torso)

| Pack piece | Our name | Family / tier | Levels |
|---|---|---|---|
| ChestPlate_01 (bone: UpperChest, over any torso) | Strap-on Chest Plate | Scrap · Field-Tested | 2–4 |
| Scavenger_01 torso | Scav Jacket | Salvager · Field-Tested | 5–8 |
| Scavenger_02 torso (Frame B) | Scav Wrap | Salvager · Field-Tested | 5–8 |
| Scavenger_03 torso (Frame B) | Scav Vest | Scrap · Reclaimed | 3–4 |
| Soldier_Male_01 torso | Trooper Armour | Frontier Guard · Reclaimed | 9–13 |
| Soldier_Male_02 / Soldier_Female torso | Rifleman Fatigues | Frontier Guard · Field-Tested | 9–12 |
| SpaceSuit_Male/Female_01 torso | Vac-Suit (Mk I) | Spacer · Field-Tested | later |
| SpaceSuit_Male/Female_02 torso | Vac-Suit (Mk II) | Spacer · Prototype | later |
| Strider_Male_01 torso (long coat) | Strider Duster | Strider · Reclaimed | later |
| SpaceSuit_Alien_Male/Female torso | Envoy Plate | new *Envoy* family · Relic | later (alien zones) |

## Gloves (region: the torso's hands)

The pack has no separate gloves: each character's hands are part of its mesh.

| Pack piece | Our name | Family / tier | Levels |
|---|---|---|---|
| Soldier_Male_01 / 02 hands | Trooper Gloves | Frontier Guard · Field-Tested | 9–13 |
| SpaceSuit_01 / 02 hands | Vac-Gloves | Spacer | later |
| Scavenger_01 hands | Wrapped Hands | Salvager · Standard-Issue | 5–8 |

Cutting gloves out needs a hand region in the part cut (Hand bones and below), as our gear already has; it isn't cut yet.

## Belt (bone: Hips / Spine; the pack hangs pouches individually)

| Pack piece(s) | Our name | Family / tier | Levels |
|---|---|---|---|
| Pouch_03 + Pouch_04 (Soldier_Male_02's placement) | Rifleman Pouches | Frontier Guard · Field-Tested | 9–13 |
| Pouch_02 + Pouch_01 (thigh) + 4× Grenade_Smoke_01 (Soldier_Male_01's) | Trooper Kit Belt | Frontier Guard · Reclaimed | 10–13 |
| Pouch_Repair_01 (Scavenger_01's) | Repair Pouch | Salvager · Field-Tested | 5–8 |
| Pouch_06 (Soldier_Female's) | Hip Pouch | Scrap · Standard-Issue | 1–4 |
| Pouch_05 (Strider's, on Chest) | Chest Pouch | Strider · Standard-Issue | later |
| Pouch_07, Pouch_Ammo_01, Pouch_Mag_01–03, Pouch_Medic_01, Pouch_Repair_01 (no prefab placement: place by hand) | Ammo / Mag / Medic belts | Medic: Corpsman flavour · Field-Tested; Ammo / Mag: Operator flavour | 4–13 |
| Patch_Ammo_01 / Patch_Medic_01 / Patch_Repair_01 | sleeve patches: decals on the shoulder, rarity-trim candidates rather than items | – | – |
| Chef_Pouch_01, Chef_Tank_01, Chef_Tool_01–04 | Galley Rig: cosmetic set or vendor / quest reward (Tamsin) | – | any |
| Bottle_01 | canteen on the belt: Botany / cooking profession flavour | – | any |

## Legs (region) and Boots (region: feet)

| Pack piece | Our name | Family / tier | Levels |
|---|---|---|---|
| Scavenger_01 / 02 / 03 legs | Scav Trousers / Wraps | Salvager / Scrap | 3–8 |
| Soldier legs | Trooper Fatigue Trousers | Frontier Guard · Field-Tested | 9–13 |
| SpaceSuit legs | Vac-Suit Legs | Spacer | later |
| Strider legs (shorts + greaves) | Strider Legwraps | Strider | later |
| Scavenger feet | Scav Boots | Salvager · Standard-Issue | 5–8 |
| Soldier feet | Combat Boots | Frontier Guard · Field-Tested | 9–13 |
| SpaceSuit feet | Mag-Boots | Spacer · Prototype | later |
| Civilian legs / feet | the base layer the creator uses (not gear) | – | – |

## Back (bone: UpperChest, Spine_03 in the pack)

| Pack piece | Our name | Family / tier | Levels |
|---|---|---|---|
| Backpack_Cloth_01 / 02 | Field Pack / Bedroll Pack | Scrap / Salvager · Standard-Issue | 1–8 |
| Backpack_Metal_01 | Plated Pack | Frontier Guard · Field-Tested | 9–13 |
| Backpack_Tanks_01 | Twin-Tank Pack | Spacer / Chemistry profession flavour · Reclaimed | later |
| Backpack_Large_01 | Expedition Frame Pack | Salvager · Reclaimed (bag-slot reward idea) | 6–8 |
| Backpack_Cage_01 | Cage Rack | Cinder Rat · Reclaimed | any |
| Neck_Mask_01 (Neck) | Neck Scarf: a Headgear-slot cosmetic, or part of the Balaclava set | – | – |

None of the backpacks has a prefab placement. They need a hand-set offset on UpperChest, one-off and checked in a
render.

## Weapons (bone: hand grips, as our weapons)

| Pack pieces | Count | Suggested use | Levels |
|---|---|---|---|
| Pistol_01–06 | 6 | Operator sidearms, Standard-Issue → Prototype | 1–13 |
| SMG_01–03, Assault_01–03 | 6 | Operator primaries, Field-Tested → Reclaimed | 5–13 |
| Shotgun_01–03 (+ Shell_01 prop) | 3 | Operator / Soldier close range | 6–13 |
| Sniper_01–03 (+ 8 scopes: Scope_Small_01–03, Scope_Sniper_01–03, Scope_Alien_01, Scope_Unique_01) | 3 + 8 | Operator long range, Reclaimed / Prototype; scopes as Prototype variants | 9–14 |
| Heavy_01–03, Launcher_01–03, Missile_01 | 7 | boss / Relic drops, later zones | 12+ |
| Alien_01–04 | 4 | Relic weapons (Underdeep / later alien zones) | 12+ |
| Sword_01a–08, Dagger_01–07, SmallAxe_01–05, BigAxe_01–07, Hammer_01–03 | 30 | Soldier melee: Scrap → Relic across the Reaches (the Cinder Rat set takes the spikier ones) | 1–14 |
| Shield_01–05 | 5 | Soldier off-hand, a new slot: not in our gear yet | later |

Grips need our usual calibration per model (`tools/calibrate_grips`-style). Static meshes, already in the atlas.

## Not candidates

- The five big-rig aliens (AlienArmor, AlienChef, AlienCombat, AlienRock, AlienSpikes): enemies or NPCs on their own rig, not gear.
- The base Male_01 / Female_01 outfit: the creator's base layer.
- The base heads: the creator's faces.
