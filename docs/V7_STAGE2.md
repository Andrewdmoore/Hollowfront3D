# v7 stage 2: the POLYGON Sci-Fi Worlds bodies in the game

Stage 1 ([V7_CREATOR.md](V7_CREATOR.md)) put the pack's characters on our skeleton as a basic creator. Stage 2 makes
v7 the game's bodies: a plain base layer, every piece of our gear refitted, the pack's own pieces as loot, the NPCs
dressed on v7. Review sheet: `assets/renders/characters/v7/V7_STAGE2.png`.

## The library (build order)

```
godot --headless --path . -s res://tools/v7_build_parts.gd     # base layer, faces, hair, pack outfits + worn pieces
godot --headless --path . -s res://tools/v7_refit_gear.gd      # our gear + face details from v4, pack outfits to the other frame, migrate
godot --headless --path . -s res://tools/v7_slim_gear.gd       # starters and families from the pack's own outfit cuts (docs/V7_SLIM_GEAR.md)
godot --headless --path . -s res://tools/v7_slim_npc_gear.gd   # the named NPCs' garments, the same way
godot --headless --path . -s res://tools/v7_cull_covered_skin.gd   # skin under the clothes tucked in, rips closed
python tools/v7_pack_families.py                               # the pack families in data/gear_catalog.json (text edit)
godot --path . --resolution 1280x720 -s res://tools/build_gear_icons.gd -- <new item ids>   # then restore assets/renders/gear/icons.png, --import
```

Always run `v7_refit_gear.gd` after `v7_build_parts.gd`: the refit reads the base layer it writes, and completes the
same `data/character_parts_v7.json`.

## Base layer: a worn undersuit

The Civilian (Male_01 / Female_01) is cut into torso / legs / feet at **v6's level cuts** (waist 0.955 / 0.965 m, ankle
0.095 m, an 8 mm overlap strip each), so every piece refitted from v4 meets it where it met v6. Its swatches are
replaced by fixed muted colours:
- a grey-brown top;
- olive-brown trousers, with the jeans' rips closed;
- dark brown boots with darker soles.

Each face gets a few percent of steady "wear" shading. There's no pattern and no tint: the creator's starter-outfit
colours tint the class starter sets, not this.
- **Ids:** `<p>_base_torso` / `_legs` / `_feet`, v4's and v6's own, so saves and gear find them.
- **Frame B's wrists:** a thin skin tube closes them (`Skin_Plug`). Her sleeves end short of her hands, which left a slit.

## Faces

- **Players:** the creator offers the pack's one human head per frame.
- **Aliens:** the suited aliens' heads (`<p>_head_alien`) are kept as `npc_only` faces for NPCs from other worlds.
- **Big-rig aliens:** the five need their own clip set. They stay in the pack folder (`tools/v7_import.gd` imports them for the lineup).
- **Face details:** our scars (cheek, eye, lip), the eyepatch, the ocular implant (its lens glows in the eye colour), five face paints and five piercings, refitted from v4's Standard face onto the human head as `<..>_human`.
  - They use the v6 refit's head mapping (v7's head is the same Synty head) and sit at least 2.5 mm off the skin.

## Gear

**Our gear, refitted.** `tools/v7_refit_gear.gd` is `tools/v6_refit_gear.gd`'s method aimed at v7, measuring cloth
against the undersuit. It covers every worn part of the v4 library (class `gear` / `npc_gear`):
- the six families;
- the class starter sets: Recruit Fatigues, Field Scrubs, Recon Rags;
- the ragged line;
- belts, headgear, the NPCs' own garments and accessories.

On top of v6's method, the v7 refit has these rules. They are what took `verify_gear_fit` from 101 failing checks to
all 284 passing.

**Shapes**
- **The undersuit stays under every garment.** A hole in a garment shows undersuit, not the void. Only its skin is taken out where covered.
- **Gloves are shells of the undersuit's own hand.** The hand and the forearm faces the glove covers are lifted 5 mm along their normals, each face taking the nearest glove face's material and colour. v6's mapping turned glove thumbs inside out; a shell can't. The pack's gloves are re-made the same way.
- **Pack outfits are fitted over their own frame's undersuit.** Cloth that lay inside the Civilian, like the Soldier's slimmer trousers, goes onto its surface. The gloved hands of pack torsos are lifted 4 mm, fading out over the wrist.

**Caps (how far a piece may stand off the undersuit)**

| Piece | Rule |
|---|---|
| Boot soles | Within the undersuit boots' own width and length, plus 1.2 cm, per foot. Triangles bridging the feet are dropped. |
| Belts | At most 5 cm off the waist. |
| Pauldrons | At most 5.5 cm from the nearest undersuit point, on the vertex's own side of the body. |
| Trousers and boots | At most 4.5 cm. |
| Torsos | At most 6.5 cm (vac-suits 5.5 cm). |

**Weights (what moves the cloth)**
- **The arm's root.** The armpit and shoulder tip take the undersuit's weights there, so cloth follows the arm when Idle lowers it.
- **Pauldron plates.** Each rigid plate takes one weighting as a whole: half the undersuit's at its centre, half a shoulder / upper-arm share by how far out it lies.
- **Wrong side.** A vertex well to one side never follows the other side's bones. The pack skins a left toe cap to the right toes.
- **Rigid pack pieces** (pouches, pauldrons, the Field Pack) are skinned like the body under them.

**Folds**
- Faces the mapping folded so they face the body, with nothing of the garment over them, are turned round.
- Round the arm's root, on pauldrons, and on our jackets' hem bands, each face also gets a reversed twin 1 mm behind it. That's about 144,000 extra triangles in all; `verify_performance` still averages 116 fps.

**Gear from old libraries.** `CharacterGear` sends a part id the library lacks through its migrate map. The Field
Vest finds the Scav Jacket, and the Field Pack finds `m_field_pack`, the pack's cloth backpack set against the
undersuit's back.

**The pack's pieces as loot** (`tools/v7_pack_families.py`, per [V7_GEAR_FROM_PACK.md](V7_GEAR_FROM_PACK.md)): three band
families, armour only.

| Family | Levels | Shares the band with | Headgear | Shoulders | Chest | Gloves | Legs | Boots | Belt |
|---|---|---|---|---|---|---|---|---|---|
| Scavenger | 5–8 | Salvager | Wide-Brim Hat | – | Patched Jacket | Work Gloves | Canvas Trousers | Dust Boots | Repair Pouch |
| Trooper | 9–13 | Frontier Guard | Combat Helmet | Light Pauldrons | Plate Armour | Trooper Gloves | Fatigue Trousers | Combat Boots | Kit Belt |
| Spacer | 12–14 | Frontier Guard | Vac-Helm | – | Vac-Suit | Vac-Gloves | Vac-Suit Leggings | Mag-Boots | Hip Pouch |

- **Shared bands:** a random drop in a shared band comes from either family (`LootGenerator.family_for`).
- **Weapons:** their weapon drops are the partner's (`weapons_from`). The pack's guns need grip calibration first.
- **Other bodies:** a pack family only drops on a library that has its parts, so v4 / v6 loot is as before.
- **Rarity:** each piece's accent swatch is its `Trim`, which takes the rarity colour.
- **Colours:** the rest is the pack's swatches muted for Ashfall, on a surface named for the piece (`Pack_<piece>`), so each family keeps its own palette.
- **Frames:** pieces the pack made for one frame only are carried to the other by the refit; the Trooper's gloves are the exception (below).
- **Icons:** all five rarities of every piece.

**Gear-only pack pieces.** These are parts (both frames) for NPC looks and later items:
- the remaining hats, helmets, masks, goggles and visors (`npc_only`);
- the light pauldrons and pouch belts.

**Dropped.** The Vac-Helms III–VI: their glass is a bubble over the whole head, and our part shader has no transparency.

## NPCs

`CharacterCatalog.appearance_for` reads a section's `appearance_v7` (laid over `appearance`) and a uniform's
`<body>_v7` look when the v7 library is in use. The other versions read the plain keys. Old ids pass through the
migrate map:
- v4 faces become the human face, and hair and beards the closest pack style.
- Face details become their `_human` versions.
- The old packs' outfits become the closest Sci-Fi Worlds outfit: Soldier → Rifleman, SWAT → Trooper, Worker / Adventurer → Scav Jacket, Punk → Scav Vest, Spacesuit → Vac-Suit.

| Who | On v7 |
|---|---|
| Named NPCs (Kael, Cyrus, Pip, Sol, Mira, Iri, Tamsin, Hollis, Kassius) | their own garments and accessories, refitted; faces, hair and details migrated |
| Ashfall Security (`[uniform.security]`) | the pack's Rifleman fatigues, gloves and pouches, under their own security helmets and radios |
| Milo (the shuttle pilot) | Vac-Suit Mk II |
| Workers, quartermasters, the camp boss | Scav Jacket / Scav Wrap / Scav Vest, a peaked cap |
| Yard Sergeant, Waystation Lieutenant | Trooper armour, kit belt / beret |
| Still-runner Vosk | the Strider coat and a gas mask |
| Cinder Rats (`pack_outfits` in data/enemy_types.json) | a Scavenger outfit under their scrap helmets, pauldrons and gloves (the war stripe kept); Vex in the Strider coat |
| Companions, the intro's shuttle volunteers | built from the library in use: v7 bodies and faces, their gear refitted |

**Profession trainers.** Grit Malloy stands at the trade deck's workbench and Tess Varga on the landing pad. Sage Okafor
moved 1.3 m off the wall she stood against (`tools/blender/station_profession_trainers.py`). `tools/trainer_shots.gd`
renders each in place and prints the open space round them.

## Saves

`CharacterAppearance.from_dict` passes every id through the migrate map, so a v4 / v6 character loads as the closest
v7 look. Players keep the undersuit and their gear; creator headwear is dropped as before. Two fixes go with this:
- **Faces for pack outfits:** a pack outfit has no head of its own, so `from_outfit()` gives it the template's.
- **Legacy saves:** the pre-character save's migration falls back to the default look when its outfit is gone.

## Tests (v7 profile)

`verify_creator` checks v7's own library when it is in use:
- one human face per frame;
- the pack's 8 hairstyles and 4 beards;
- the face details on that face;
- the plain undersuit;
- v4 / v6 looks migrating.

**Changes in other tests:**
- `verify_creator -- seams` runs only the region seam check.
- `verify_gear_families` covers nine families. The undersuit kept under garments doesn't count as a family colour.
- `verify_gear_fit`:
  - It also checks every part a gear item wears (the pack pieces) and back items.
  - A rigid pack piece floats only if one of its separate pieces is nowhere near the body (3 cm; headwear 6 cm). A hat's brim stands off by design.
  - The documented exception for a sleeve's cuff seen end-on is now implemented.
- `verify_posture` and `verify_sitting` use the Synty rig's own expectations on v7, as on v6.
- `verify_guards` reads the uniform the roster gives the bodies in use.
- `verify_npcs` compares each NPC against its version's look (`appearance_for`).
- `verify_legacy` accepts the v5 stage-1 source in `base_bodies/`, and on v6 / v7 checks their own base layer.

## Hands and proportions (follow-up)

Sheet: `assets/renders/characters/v7/HANDS_PROPORTIONS.png` (`tools/hands_shots.gd body|hands <tag>`, then
`python tools/v7_sheet.py --hands`). `tools/hands_probe.gd` measures the game's v7 skeleton against the pack's raw FBX.

**Proportions were never stretched.** Bone lengths, shoulder width and head size match the pack within 0.3% (one
uniform scale, 1.005, to 1.80 m). The lanky read came from the Synty Idle (`tools/build_v6_anim.gd`, shared by v6 / v7):
- the Mixamo stand rolled the collar bones 17 deg forward and 12 deg down from the Synty rest: shoulders 3 cm low and
  rounded. They now stand on the chest as modelled, 3 deg relaxed (`CLAVICLE_DROP`);
- the arms hung near straight (9 deg at the elbow), so the long Synty arms put the wrists at mid-thigh (0.76 m). The
  stance now bends the elbows ~23 deg, upper arms 9 deg out: wrists at the upper thigh (0.80 m).
`verify_posture`'s Synty bands follow (elbow 15-30, forearm forward, wrist ahead of the shoulder); the collar bones are
held to v4's never-rolled-forward band. Its old band comment called the droop the Synty rest; the probe measures from rest.

**Hands.** A Synty hand has a thumb, an index finger and one chain for the other three (`Middle*`; no Ring / Little).
- `RelaxedHands` found no Little finger and did nothing, and the clips' finger keys (converted from v4's five fingers)
  left a splayed claw. `SyntyHands` poses the fingers from rest instead: a relaxed curl, baked into every Synty clip by
  `build_v6_anim.gd` (a per-frame modifier on every character cost ~10 fps on the perf route).
- `HandGrip` on a Synty hand closes `SyntyHands.fist()` instead of the Run_Shoot frame.
- Grip offsets: `attach.<rule>.synty` in `data/gear_catalog.json`, used on the Synty rig (`GearCatalog.attach_rule`).
  `tools/synty_grip_solve.gd` carries each v4 offset over through the hand's anatomy (along / knuckle line / palm, about
  the fist's centre, scaled by hand length), so each weapon, blade and the rod sits in the Synty fist as in v4's.
- `verify_gear_fit`'s spike test ignores garment more than 10 cm behind a point (another surface: the far sleeve seen
  past a hem's edge, which the bent arms now put there).

## Audit (V7_AUDIT.png)

`assets/renders/characters/v7/V7_AUDIT.png` covers:

- both body types, still and in motion: idle, walk, run, rifle aimed, running fire, a blade swing, and seated on a 0.45 m
  bench;
- the hands, relaxed and round each kind of weapon;
- the creator's faces, hair, beards and face details, plus Randomize and the creator screens;
- the class starters and every gear family;
- the named NPCs of Ashfall and Outpost-42, the guards, and Outpost-42's crowd pool.

Rebuild it with:

1. `tools/v7_shots.gd` for the sets `bodies motion faces attach details random creator starters families npcs o42 crowds`;
2. `tools/hands_shots.gd -- hands audit`;
3. `python tools/v7_sheet.py --audit`.

- **Fixed:** Outpost-42's named NPCs and its crowd all had the suited aliens' head. `o42_people.dress()` drew faces
  from `npc_only` alone, and in v7 the alien head is the only `npc_only` face. It now draws from `player` and
  `npc_only`, and keeps about one alien in five.
- **Fixed (the shot tool):** seated shots put the model on the bench backwards. The seat anchor was the model's root,
  which CharacterBuilder turns half round.
- **Open:** on Frame A's undersuit, forearm skin under the long sleeve shows through at the inner elbow when the arm
  bends (Idle, Walk, seated). The fault is in the pack's Civilian mesh. Fixing it needs the skin under the sleeve culled
  in `tools/v7_build_parts.gd`, then the gear refitted.
- **Done (follow-up):** rifles are two-handed. See "Rifles" below.
- **Note:** Outpost-42's crowd uses the creator's full hair palette, pink and blue included, which is loud next to
  Ashfall's hand-made roster.

## Rifles

Gear catalog weapons with `"two_handed": true` (the six rifles) carry a `foregrip` point in the weapon model's space.
`tools/build_rifle_clips.gd` (run after `tools/build_v6_anim.gd`) bakes five clips into `humanoid_base_v6.res`:
`Rifle_Idle` (low ready), `Rifle_Aim` (stock shouldered, cheek on the stock), `Rifle_Shoot` (0.4 s recoil),
`Rifle_Run_Shoot` (`Run` legs with the aimed upper body) and `Rifle_Reload` (2.2 s: the left hand goes from the foregrip
to the magazine, a pouch, back to the magazine and the foregrip, the head following). They are baked from the
`HoldPoseModifier` two-hand IK over the existing clips: Mixamo needs an account and the Quaternius library could not be
downloaded from here. A downloaded rifle clip set can replace them by name through `tools/import_mixamo_clips.gd`.

At runtime `RifleGrip` (`scripts/items/rifle_grip.gd`) keeps the left hand on the held rifle's foregrip, whatever the
right hand is doing, at a weight. The player (`test_player_3d.gd`) swaps the armed stance, both shots and the reload
for the Rifle_* clips when the primary weapon is two-handed. The grip is on while standing armed and while shooting,
and off while running with the rifle down, reloading or using the knife. Companions and Cinder Rats holding a rifle use
the same clips. Pistols keep `Idle_Gun` / `Gun_Shoot` / `Run_Shoot`. `verify_abilities` fires every Operator ability
from the rifle (17), checking the clip, the muzzle and the left hand (within 8 cm of its wrist target).
Render: `assets/renders/characters/v7/V7_RIFLE_BEFORE_AFTER.png`.

## Skin under clothes

`tools/v7_cull_covered_skin.gd` is the last step of the parts pipeline. It runs after the refit and the two slim
passes, `v7_slim_gear.gd` and `v7_slim_npc_gear.gd`, and edits the skin of every torso / legs / feet part:

- **What counts as covered.** A skin point is covered when two conditions hold:
  - a ray along its normal and four rays tilted 35° from it each meet cloth within 7 cm;
  - the nearest cloth on each ray is the garment's outside (a face turned the way the ray goes), not a lining.
  At each cuff and at the neckline a tilted ray escapes, so a band of skin stays.
- **Tucking.** A covered corner is tucked up to 1.5 cm inward, stopping short of any cloth behind it. Under a sleeve,
  the skin then stays inside the cloth when the elbow bends.
- **Nothing is deleted** (`DELETE` is off). On the pack outfits the skin is the piece's own surface, so a deleted
  triangle is a hole. Through that hole you see the garment's inside: verify_gear_fit counts inverted faces on the
  scav jacket.
- **Wrists and armpits are left alone.** Nothing within 6 cm of the hand joint is touched, and nothing within 12 cm of
  the upper arm's joint. The cuff ends at the wrist, and skin pulled in under its edge opened a slit (verify_creator's
  wrist seam). At the armpit the jacket folds in the rest pose.
- **Closing rips.** A patch of at most 16 skin triangles that the cloth surrounds on every edge is a tear, and becomes
  cloth. The Civilian shirt's torn flank, and the pale diamond seen at Frame A's elbow, were such tears. Bigger
  enclosed patches are left as skin, because they are design: bare forearms between an armband and a glove.

The pass skips parts already marked `skin_culled`. On the current parts it closes 155 rip triangles and tucks 368
corners, over 52 parts. Render: `V7_ELBOWS_BEFORE_AFTER.png` (Idle and Rifle_Aim, both frames, the base look, the
starters and the families).
