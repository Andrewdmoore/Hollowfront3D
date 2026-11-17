# v6 evaluation: Synty POLYGON Starter characters (stage 1)

Stage 1 is evaluate and preview only. Nothing here is in the game: v4, the gear, the creator and the game scenes are
untouched.

**Recommendation: do not use this pack for player bodies, and not as it stands for NPCs or enemies either.** Its two
rigged characters are single-colour mannequins with no clothes, no skin and no separable parts. What the trial does
show is that the Synty rig retargets onto our animation library cleanly and has the shoulder breadth v4 lacks, so a
*real* Synty character pack (a modular one) is worth a stage 2 trial. Details under "Recommendation" below.

Sheets: `assets/renders/characters/v6/V6_COMPARE.png` (reference | v4 | every Synty character, Idle, four views) and
`assets/renders/characters/v6/V6_ACTION.png` (run, sword slash, punch, shoot, cast beside v4).

## Where the pack is

`assets/packs/synty/polygon-starter/` (moved from `assets/characters/Synty/polygon-starter`). `assets/packs/` is
git-ignored; nothing from the pack is or ever was tracked (`git ls-files`, `git log --all` both empty for it).
`assets/characters/Synty/particle-fx` is a second raw Synty folder still sitting untracked outside `assets/packs/`: it
was not part of this task and has not been moved, but it should go the same way before anyone runs `git add -A`.

## 1. Inventory

The download is a Godot conversion of the Unity pack (a nested project with its own `project.godot`, prefabs as
`.tscn`, meshes extracted as `.res` / `.mesh`). Because of the nested `project.godot`, Godot skips the folder when it
scans our project; `tools/v6_synty_import.gd` copies the FBX and atlases into `assets/packs/synty/v6_work/` (also
ignored) and imports the copies, leaving the pack as downloaded.

**Characters (6):**

| Character | Format | Tris | Skeleton | Notes |
|---|---|---|---|---|
| `SM_Character_Male_01` | `Models/Characters.fbx` (+ extracted `.mesh`, prefab `.tscn`) | 1,167 | Synty POLYGON, 50 bones | 1.82 m, T-pose |
| `SM_Character_Female_01` | same FBX | 1,354 | the same skeleton (shared armature) | 1.80 m, T-pose |
| `SM_Bean_Cop_01` | `.res` mesh + prefab only (no FBX) | 648 | none (static mesh) | 2.12 m capsule figure |
| `SM_Bean_Cowboy_01` | `.res` + prefab only | 704 | none | 2.03 m |
| `SM_Bean_Female_01` | `.res` + prefab only | 398 | none | 1.72 m |
| `SM_Bean_Town_Female_01` | `.res` + prefab only | 688 | none | 1.94 m |

- **One FBX in the whole pack**: `Characters.fbx` (367 KB) holds both rigged characters on one armature. No animations
  in it (the pack ships none for the characters).
- **Modular parts, heads, hair, attachments: none.** Each rigged character is one mesh with one material. The hair,
  eyes and eyebrows are loose islands inside that mesh (male: body 504 verts, hair 75, brows 14, eyes 8 + 8; female:
  body 537, hair 105, brows 15 + 15, eyes 10 + 10), but they are not separate objects and there are no alternatives.
- **Skeleton**: Root, Hips, Spine_01-03, Neck, Head (+ Eyes, Eyebrows, Jaw), Clavicle / Shoulder / Elbow / Hand per
  side, UpperLeg / LowerLeg / Ankle / Ball / Toes per side. The hand has a three-bone thumb, a four-bone index finger
  and **one** more four-bone chain (`Finger_0x`): the middle, ring and little fingers are a single mitten. No blend
  shapes.
- **Textures**: `PolygonStarter_Texture_01..04.png`, 1024 x 1024 palette atlases (flat colour swatches, no painted
  detail). The four are identical except one swatch column (x 230-249, y 624-747) - blue, red, grey, yellow - which is
  the colour of the two rigged figures. Other textures (`Polygon_Plane_Texture_*`, `Simple_Sky_Texture_01`) belong to
  the pack's plane and sky. The rest of the pack is props: prototype blocks, trees, rocks, a house, a car, a stunt
  plane, a sword, a shield, three water guns.

## 2. Import

`tools/v6_synty_import.gd` (three runs with `--import` in between; the tool says which step is next):

- writes `assets/characters/bone_maps/synty_polygon.tres`, a `BoneMap` on `SkeletonProfileHumanoid`, and puts it in the
  FBX's `.import` exactly as the Quaternius and Mixamo packs are set up. The skeleton comes out as
  `%GeneralSkeleton` with profile bone names and plays `res://assets/animations/humanoid_base.res` unchanged.
- **The map is written out as a table, not made with the Import dock's Auto Mapping button.** Auto Mapping is an
  editor-only feature that a headless tool cannot call, so I have not tested whether it recognises this rig; the table
  is what our other packs use and survives re-imports. 42 of the profile's 56 bones are mapped. The 14 missing are the
  two eye bones and the ring and little fingers (12), so 12 finger tracks in our clips drive nothing; the mitten
  follows the middle finger.
- sets up the atlas as Godot materials: `synty_atlas_01..04.tres`, `StandardMaterial3D` with the atlas as albedo and
  roughness 0.8 (the pack's own settings), sampled unfiltered so swatches don't bleed.
- saves preview scenes (`synty_male.scn`, `synty_female.scn`, four `synty_bean_*.scn`) under
  `assets/packs/synty/v6_work/preview/`. They contain Synty meshes, so they are ignored and not committed.

`tools/v6_synty_shots.gd` renders the tiles in a plain studio (own lights, floor, camera; the outpost's ambient and
tonemapper) and `tools/v6_compare_sheet.py` lays out the sheets. Synty figures are at the pack's own size; they get the
game's `PostureModifier` as `CharacterBuilder` adds it.

## 3. The key questions

**Single meshes with clothes baked in, or split into parts?** Single meshes, and there are no clothes at all. Each
figure is a smooth one-colour mannequin: no skin tone, no garment geometry, nothing to hide or swap.

**Is there a bare base body we could put our gear over?** In a sense both figures *are* bare base bodies, but not
usable ones: no skin colour or UV layout to paint one on (the whole body sits on one swatch), a different skeleton
from the one our gear is weighted to, and different proportions (see below). Every garment in `assets/gear` and
`assets/characters/clothing` is a shell of the v2/v4 body's own polygons, pinned to its vertices; none of it would fit
without rebuilding the gear pipeline around the new body.

**Heads / hair separate, so the creator's options could work?** No. One head and one hairstyle per figure, welded
into the body mesh as islands. Our faces, hair, facial hair and colour options have nothing to attach to; the hair
island could be cut off in Blender, but the head under it is featureless (no face parts to swap).

**Male and female?** Yes, one of each, sharing one skeleton and near-identical proportions (the female differs in
chest, waist and hair only).

**Do they deform cleanly in our animations?** Mostly yes, better than I expected for an untuned retarget:

- Idle, Run, Sword_Slash, Gun_Shoot and Interact all read correctly; feet stay flat on the floor (the Hips track scales
  through `motion_scale` 0.876), no twisted limbs, head and spine upright.
- Measured in Idle (skeleton space, left side): upper arm 23 deg from vertical (v4 Frame B: 25), thigh 16 deg (20),
  hip height within 1 cm of rest. The clips' limb corrections were measured for our bodies' rest pose, yet they land
  within a few degrees on Synty's T-pose.
- Faults: (a) in Punch_Right's wind-up the shoulder cap spikes up behind the neck on both figures (v4 shows a smaller
  version of the same); (b) the arms are longer and the shoulders wider, so the hands hang about 12 cm further from
  the hips than v4's and lower (wrist at 0.80 m against 0.98 m); held-item grips and the "arms beside the torso" stance
  would need re-tuning; (c) the mitten hand cannot form our finger poses (RelaxedHands, HandGrip fists).

**How does the style match our world, gear and NPCs?** The *shapes* fit: faceted low-poly, similar head-to-body
ratio, and the shoulder joints are 0.191 m from the midline against v4's 0.153 (A) / 0.117 (B), which is much closer
to `docs/Reference/Target_Body.jpg` than v4 or v5 got. The *surface* does not fit at all: a flat blue (or red, grey,
yellow) figure beside a geared v4 player or Hollis reads as a placeholder dummy, which is what the pack intends it to
be. The beans are cartoon capsules from a different game altogether.

## 4. Recommendation

1. **Player bodies: no.** No skin, no clothes, no parts, one head each. Making them player bodies would mean
   re-texturing them, cutting and re-authoring heads and hair, and rebuilding all gear, clothing, NPC gear and the
   creator on a new skeleton - the whole v2-v4 pipeline again, with a body that is less detailed than v4.
2. **NPCs / enemies: not as characters.** The only honest uses are as training dummies or holo-targets (the flat
   colour suits that), or the grey figure as a prop mannequin. That is a small job (one roster entry plus the committed
   converted scene), but note the licence question below before committing any converted mesh.
3. **Worth keeping from this trial:** the import path. `synty_polygon.tres` and the tools work for any Synty POLYGON
   character on this skeleton. If the wide-shouldered look is wanted, the pack to trial next is one of Synty's modular
   character packs (separate body parts, heads, hair and attachments on this same rig); stage 2 would be the same
   three steps on that pack plus a fit test of one of our garments.

**Licence note (not checked by me):** the pack's licence text is not in the download. Synty's standard terms forbid
redistributing source assets, which is why the preview scenes stay ignored. Whether a converted `.scn` of a Synty mesh
may live in this repository depends on whether the repository is private; please confirm before any Synty mesh is
committed in a later stage.

## Rebuild

```
godot --headless --path . -s res://tools/v6_synty_import.gd     (x3, with `godot --headless --path . --import` between)
godot --path . --resolution 700x900 -s res://tools/v6_synty_shots.gd
python tools/v6_compare_sheet.py
```
