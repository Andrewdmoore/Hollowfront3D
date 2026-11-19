# v7 slim gear: region pieces the Synty way

Sheet: `assets/renders/characters/v7/SLIM_GEAR.png`. It shows each class starter and gear family on both frames, before | after,
beside the pack characters its pieces are cut from.

## What was wrong (measured: `tools/gear_offset_probe.gd`)

Silhouettes at rest, width × depth in cm (Frame A):

| | chest | waist | thigh |
|---|---|---|---|
| pack Scavenger_01, as shipped | 43 × 31 | 35 × 29 | 19 × 23 |
| pack Soldier_Male_02, as shipped | 38 × 34 | 34 × 26 | 19 × 22 |
| our family torsos / legs, before | 46–48 × 34–38 | 38–41 × 27–31 | 21 × 34 |
| the same, after | 38–46 × 31–38 | 32–38 × 26–29 | 16–19 × 22–24 |

- **Double layers.** Every gear region piece (families, starters, NPC garments) carried a whole copy of the undersuit inside
  it (591 torso / 918 legs / 330 feet triangles of `Base_*`). The garment was lifted clear of it, with a median 3–3.6 cm
  standoff capped at 4.5 cm (legs) and 6.5 cm (torso). The base region itself was already hidden when a slot had
  gear (`CharacterBuilder` overrides); the stacking was inside each piece.
- **Pack outfits bloated too.** `tools/v7_refit_gear.gd` "self-fitted" the pack's own outfits over the Civilian's
  jeans-cut undersuit. That put the undersuit inside them as well, and the trooper's thigh went from 16 × 24 to 20 × 30.

## The fix

- `tools/v7_refit_gear.gd` no longer self-fits pack outfits on their own frame. A region piece is that region of the
  body: the pack's cloth and skin, nothing under it.
- `tools/v7_slim_gear.gd` (run after the refit) rebuilds the torso / legs / feet of the three starter sets and six families
  from the pack's own region cuts, on the frame the pack made them for:

| set | Frame A | Frame B |
|---|---|---|
| Recruit Fatigues (Soldier) | Trooper (Soldier_Male_01) | Rifleman (Soldier_Female_01) |
| Recon Rags (Operator) | Scav Jacket (Scavenger_01) | Scav Wrap (Scavenger_02) |
| Field Scrubs (Corpsman) | Strider coat | Scav Vest (Scavenger_03) |
| Scrap | Scav Jacket | Scav Vest |
| Salvager | Strider coat | Scav Wrap |
| Frontier Guard | Rifleman (Soldier_Male_02) | Rifleman |
| Cinder Rat | Scav Jacket | Scav Vest |
| Kessler Containment | Vac-Suit | Vac-Suit |
| Brood-Chitin | Trooper | Rifleman |

  - **Colours.** Each family keeps its palette (`PALETTES`, taken from its old pieces). The pack's swatches map onto
    main / second / accent / dark by area rank, and the Trim surface stays the rarity colour.
  - **Starters.** The two largest swatches become `Cloth_Primary` / `Cloth_Secondary`, tinted by the creator's
    starter-outfit colours. Before tinting they use the old default cloth colours.
  - **Ragged look** (starters, Scrap, Cinder Rat): ~7% of cloth faces become `Patch`, which gets cleaner with rarity. The
    lowest 12 cm darken towards the hem, on top of per-face wear.
  - **Strider coat.** Built two-sided: its open front shows the inside.
- Identity pieces stay as separate slots: pauldrons (plates may stand off where they're plates), gloves, belts,
  headgear.
- The pack families' Frame B pieces are now the pack's own Frame B outfits (Scav Wrap, Rifleman) instead of Frame A
  pieces carried across (`tools/v7_pack_families.py`).
- Many families now share a cut with another set; what tells them apart is colour and the identity pieces.

## Tests

- **`verify_gear_fit`.** A Synty-shaped region piece (`slim_from`, or a pack outfit on its own frame) is judged as the
  region it is:
  - its own skin (an open collar's neck, bare forearms) is part of the piece;
  - there's no undersuit under it to float off or show through. Before, the reference undersuit's fatter knees were
    "seen" between the trouser legs;
  - inverted faces and spikes still count. A real hole in a closed piece shows its back faces, which the
    inverted-face test catches.
- **`verify_creator` seams.** Every torso / legs / feet pairing, mixed sets included, must meet with no gap. The ring
  rays now sit a hair off the exact cut heights and the x = 0 mirror seam. A miss is re-tried from 3 mm either side,
  because the pack meshes have hairline cracks along the mirror seam that are invisible on screen; a real gap is
  centimetres wide.

## Rebuild chain

`tools/v7_build_parts.gd` → `tools/v7_refit_gear.gd` → `tools/v7_slim_gear.gd` → `tools/v7_slim_npc_gear.gd` →
`python tools/v7_pack_families.py` →
`tools/build_gear_icons.gd -- <ids>` (then `git checkout assets/renders/gear/icons.png` and `--import`). Renders:
`tools/v7_shots.gd starters|families|pack <dir>`, then `python tools/v7_sheet.py --slim`.

## The named NPCs' own garments

`tools/v7_slim_npc_gear.gd` makes the `npc_gear` torso / legs pieces slim region pieces too. These are Kael's coat,
Hollis's vest, Mira's jacket, Iri's and Sol's coats, Tamsin's blouse, Pip's coveralls, Cyrus's shirt, Kassius's coat,
the Ashfall Security uniform, and each one's trousers. They keep their own cut, colours and weights, so each NPC is still
recognisably themselves:

- **No undersuit inside.** The undersuit faces a garment covers are dropped. The ones it leaves bare stay, such as a
  vest's arms.
- **The lift goes.** The garment's base layer comes down to 4 mm + 20% of its old height off the body. Detail above that
  layer (bands, scarves, the shell over its lining, collars, plates) keeps its first 8 mm and 75% of the rest. The moves
  are smoothed over 3 cm, so stacked layers move together. Squeezing everything evenly made Sol's sash fight with
  her coat.
- **Accessories on a garment move with it.** Aprons, coat tails, harnesses, belts and pouches follow the garment's
  smoothed move. Pieces riding the head or a hand (helmets, goggles, the ladle) stay as they are.
- Each slimmed part is flagged `"slim"`, and the tool skips groups that already carry the flag. Re-run
  `tools/v7_refit_gear.gd` first to rebuild from v4.
- `verify_gear_fit` now covers these garments as well, judged as Synty-shaped region pieces.

Torso pieces went from 20 to 15–16 mm median standoff (nearest body surface) and trousers from 11–13 to about 9 mm. The
chest depth is now about 30–31 cm, down from 34–37 cm.
