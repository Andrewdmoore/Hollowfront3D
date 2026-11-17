# Professions

Professions are based on the 2D gamebook's life-skill suite. Data lives in `data/professions.json`, code in
`scripts/professions/`, and the test is `tools/verify_professions.gd`.

| Profession | Kind | Major? | Trainer |
|---|---|---|---|
| Salvaging | gathering: scrap heaps, ferrite veins, hauler wrecks, looted drone wrecks | major | Grit Malloy, trade deck by Sol |
| Botany | gathering: Sporeleaf, Dune Thistle, Ashblossom, Glowcap | major | Sage Okafor, concourse by Pip's pool |
| Chemistry | crafting: tonics, energy draughts, combat stims | major | Sage Okafor |
| Field Engineering | crafting: plating kits (permanent armour upgrades), a calibration kit, repair patches, Survey Scanner, Deployable Turret, field-made Scrap / Salvager / Frontier Guard pieces | major | Tess Varga, landing pad |
| Cooking | crafting: fish, meat and plants into buff food (regen out of combat, then Well Fed) | secondary | Old Tamsin |
| Angling | fishing (`scripts/fishing/angling.gd`) | secondary | Pip |

## Rules

- **Professions per character:** at most two majors. Cooking and Angling are secondary, so anyone can learn them.
- **Skill and ranks:** skill runs 1–150 in this zone, in ranks bought from the trainer:
  - Apprentice: up to 75, costs 10 Credits.
  - Journeyman: up to 150, needs skill 50 and level 8, costs 60 Credits.
- **Skill-ups:** every gather and craft rolls a skill-up by the difficulty colour of what was worked:

  | Your skill over the requirement | Colour | Skill-up chance |
  |---|---|---|
  | under 15 | orange | always |
  | under 30 | yellow | 70% |
  | under 45 | green | 30% |
  | 45 or more | grey | none |

- **Recipes:**
  - Learning a profession teaches its skill-1 recipes.
  - The rest are sold by the trainer.
  - Recipe items come as drops (Cinder Rats, drones, wildlife, brood) and as quest rewards (`tamsins_pantry`, `salvage_rights`, `deep_fever`); you use them from your bags to learn the recipe.
- **Materials:** they stack in the bags and sell to Sol, who stocks Station Spice.
- **Cooking meat:** Skitters, Spitters, Young Ashbacks and Rust Spinners drop it.

## The world

**Resource nodes.** `tools/blender/zone_nodes.py` places 57 `ProfNode_<type>_NN` empties in the zone .blend, by level
band in each hub's country:

| Band | Nodes |
|---|---|
| Station (1–4) | scrap heaps, Sporeleaf |
| Breaker's Yard (4–8) | ferrite veins, Dune Thistle, Ashblossom |
| Waystation Four (8–13) | hauler wrecks, Glowcap |

`tools/build_outpost_test.gd` turns each empty into a `ResourceNode`. A node shows its name, light, sparkle and
minimap blip only to someone who knows its profession, or while a Survey Scanner marks it. Right-click to gather: a
cast bar, then the yield, then a respawn timer.

**Drone wrecks.** A looted drone's corpse becomes wreckage for Salvaging. It can be salvaged once and needs 10 skill
per drone level.

**Trainers.** The new trainers' markers are added to the station .blend by
`tools/blender/station_profession_trainers.py`.

## UI

- **Profession trainer window:** opened from the Professions button in a trainer's dialogue. It shows rank rows, recipes and Unlearn.
- **Crafting window (K):** a tab per crafting profession and a recipe list coloured by difficulty. It shows materials (have / need), a count, Craft and Craft All. Crafting runs as a queue of casts.
- **Proficiencies tab:** a skill bar for each profession.

## Rebuilding

1. Models: `blender -b --factory-startup --python tools/blender/gear/build_profession_props.py`, writing `assets/props/professions/`.
2. Icons: `godot --path . --resolution 1280x720 -s res://tools/build_profession_icons.gd`, writing `assets/icons/ui/` and the sheets in `assets/renders/professions/`. Run `--import` afterwards.
3. Nodes: `blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_nodes.py`, then `zone_export.py`, then `--import`, then `tools/build_outpost_test.gd`.
