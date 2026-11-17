# v6 stage 1: Synty bodies with the creator's colours and heads (preview)

The Synty POLYGON Starter figures (SM_Character_Male_01 = Frame A, SM_Character_Female_01 = Frame B) as player base
bodies, built by the unchanged `CharacterBuilder` from a second part library. **Preview only**: the game still reads
`data/character_parts.json` and builds v4; v4's parts, gear, creator and scenes are untouched. (Earlier evaluation:
`docs/V6_SYNTY_EVAL.md`.)

Sheets, in `assets/renders/characters/v6/`:

- `V6_STAGE1.png` - both frames, default colours, front / side / back / 3/4, v4 beside v6; six Randomize looks, the
  same look built from each library.
- `V6_STAGE1_DEFORM.png` - both frames in Idle, Walk, Run, the combat idles, attacks, casting, sitting, emotes.
- `V6_STAGE1_PIECES.png` - every refitted head piece on the v6 heads.

## What was built

| | |
|---|---|
| `assets/characters/v6/skeleton.scn` | the retargeted Synty skeleton (both frames share it) |
| `assets/characters/v6/<body>/*.scn` | 94 parts: per frame a head, bare torso / legs / feet, and the head library |
| `data/character_parts_v6.json` | the v6 part library, same shape and same ids as v4's |
| `tools/blender/build_v6_bodies.py` | cuts, colours and heads the pack figures (needs the raw pack) |
| `tools/v6_convert_parts.gd` | skins the pieces onto the skeleton, writes the library |
| `tools/v6_env.gd` | lets a tool build from the v6 library (the game never calls it) |
| `tools/v6_stage1_shots.gd`, `tools/v6_stage1_sheet.py` | the renders and sheets |

The raw pack and everything exported straight from it stay in `assets/packs/synty/` (ignored). The committed parts are
converted Synty meshes; the repository is private, which is why I committed them (see "Open points").

One existing file changed: `tools/blender/gear/build_appearance.py` got an `if __name__ == "__main__":` guard round
its `main()` call, so the v6 build can import its generators. It runs exactly as before.

## 1. Colouring

Colour regions are material names, the roles `CharacterBuilder` already reads, so no shader or atlas work was needed
and the creator's pickers drive them as they do on v4:

| Region | Material | Driven by |
|---|---|---|
| skin | `Skin` | Skin tone |
| mouth | `Skin_Dark_Lips` (the pack's own mouth patch) | Skin tone, 14% darker: a subtle line, no geometry added |
| eyes | `Eye` (the pack's eye quads) | Eye colour |
| underwear | `Cloth_Secondary_Underwear` | Starter outfit: secondary (the picker v4's underwear uses) |
| eyebrows | `Brow` (a separate brows part) | Brow colour, else the hair colour |

The underwear is modelled, not painted: the mesh is cut along level hems and the faces between them become a shell
6 mm off the body with a rim down to the skin. Frame A: boxers. Frame B: shorts and a tube top. Fingernails (optional)
are not done.

## 2. Heads

The Synty head shape is kept; hair and brows welded into the pack mesh are split off. Our library is procedural, so
rather than warping v4's pieces onto a very different head I generated the library again on the Synty heads (same
generators, same style names and ids). Three things the Synty head needed:

- its face is much longer below the eyes (eye to chin 17 cm against v4's 10), so the generators run on the head with
  those heights squeezed onto v4's and the pieces are mapped back;
- its ears are large boxes reaching above the hairline, so hair is laid on the skull with the ears pressed flat (they
  stand out through the hair);
- its skull has hard edges, so hair is laid on the outermost surface within 7.5 degrees of each direction (thin shells
  otherwise showed skin along every edge).

Per frame there is **one face type** ("Standard"), where v4 has three.

**Refitted cleanly** (both frames unless noted):
hair - buzz, short crop, slicked back, mohawk, top knot, ponytail, long tied, braids, dreadlocks, bob, messy, and the
Classic styles adventurer, beach, casual, casual II, suit (A) / adventurer, casual, formal, punk, scifi, soldier,
worker (B); facial hair (A) - stubble, full, boxed, goatee, mustache, mutton chops, braided; brows - natural, thick,
thin, arched, stern, scar-split; scars - cheek, eye, lip; eyewear - eyepatch, ocular implant; face paint - war stripe,
cheek marks, chin tattoo, brow sigil, half mask; piercings - ear hoops, ear studs, nose ring, brow bar, full set.

**Not clean** (in the library so you can see them, but I would drop or remake them):

- **Punk (Classic) hair, Frame A** - scalp shows through the shaved sides (coarse pack triangles over the boxy skull).
- **Adventurer (Classic) beard, Frame A** - the opening round the mouth comes out far too large on the longer face.
- **Punk (Classic) beard, Frame A** - shrinks to a small chin strip.

**Judgement calls you should look at:**

- **Frame A's own brow** is one heavy bar across the whole face. It is kept as the "Natural" style, but the default
  look uses "Thick": beside short hair the bar reads as a visor.
- **A nose was added.** The pack face is a flat plane; it gets the library's generated nose so the face reads from the
  side and the nose ring has somewhere to sit. Easy to remove if you want the pure Synty face.
- **Small details are small on the bigger head**: ear studs, the brow bar and the scars are hard to see even close up
  (the scars are as faint on v4).
- Headwear (NPC-only hats) is not refitted.

## 3. Faces at game distance

Eyes and brows read clearly in the full-figure tiles of `V6_STAGE1.png`: the eyes are solid quads in the eye colour
(pale eye colours read as light squares, as on v4), brows are dark shapes above them. No mouth geometry; the mouth is
the tinted patch only.

## 4. Deformation

Checked on both frames (`V6_STAGE1_DEFORM.png`): Idle, Walk, Run, Idle_Gun, Idle_Sword, Sword_Slash, Gun_Shoot,
casting (Interact), Wave, /dance, Roll, Death, sitting. The body deforms without tears or twisted limbs, the feet stay
on the floor, and the underwear shell follows the body with no skin showing through.

Faults, all from the longer Synty limbs rather than the skinning:

- **Sitting**: the thighs sink into the seat and the shins into its front (SitPoseModifier is tuned to v4's legs).
- **Run**: the trailing hand brushes the hip / thigh.
- **Punch wind-up**: the shoulder cap spikes behind the neck (from the earlier evaluation; not re-rendered here).
- **Hands**: the pack hand is a thumb, an index finger and one mitten, so finger poses are coarse.

## Open points before stage 2

- **Licence**: converted Synty meshes are now in the (private) repository. I have not read the pack's licence; please
  confirm that is acceptable, and that the repository stays private.
- `assets/characters/Synty/particle-fx` is still an untracked raw Synty folder outside `assets/packs/`.
- Saves that use v4's other face types (Rugged, Lean, Sharp, Soft) would need mapping to "Standard" at swap time.
- Not started: gear and clothing on the new body, NPCs, held-item grips, the sit and stance tuning, the creator UI.
- No verify scripts were run: no game data, scene or script changed.

## Rebuild

```
blender -b --factory-startup --python tools/blender/build_v6_bodies.py
godot --headless --path . -s res://tools/v6_convert_parts.gd
godot --path . --resolution 700x900 -s res://tools/v6_stage1_shots.gd -- review     (and: deform)
godot --path . --resolution 500x500 -s res://tools/v6_stage1_shots.gd -- audit
python tools/v6_stage1_sheet.py
```
(`tools/v6_synty_import.gd` must have imported the pack first; see `docs/V6_SYNTY_EVAL.md`.)
