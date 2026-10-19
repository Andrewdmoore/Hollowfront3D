# Blender build scripts

The world models are built by the scripts in this folder, then exported to GLBs that Godot imports with
`scenes/test/outpost_import.gd` (collision, light rescale, emission tiers). Gear, clothing, NPC gear and heads have their
own pipeline: `gear/README.md`.

| .blend | Exports | Built by |
|---|---|---|
| `assets/models/hollowfront_outpost.blend` | `hollowfront_outpost.glb` (the station, NPC spawns: `outpost_export.py`) and `ashen_reaches_terrain.glb` (the local terrain, ±200 m) | `ashfall_*.py`, `terrain_desert.py`, `last_light*.py`, `build_interiors.py` |
| `assets/models/zones/ashen_reaches.blend` (links the outpost's `Terrain_Ground`) | `zones/ashen_reaches.glb` | `zone_terrain.py`, `cave_underdeep.py`, `zone_pois.py`, `zone_buildings.py`, `zone_export.py` |

## Ashen Reaches build order

Run the zone's steps in this order, inside the zone .blend:

1. `zone_terrain.py`: the ring of terrain chunks out to ±300 m. It adds dunes, mesas, canyons, the sensor-array rise,
   the crevasse and cave descent, roads flattened into the ground, boundary cliffs, and the flat `FLOORS` cut for
   points of interest that stand in the terrain itself (Kassius' rig in the SW canyon). It replaces the chunks.
2. `cave_underdeep.py`: cuts the cave mouth into the chunks, then builds the mine tunnel and the cavern. It also places
   the cavern markers (`POI_Cavern`, `POI_UnderdeepEntrance`, `BroodSpawn_*`) underground.
3. `zone_pois.py`: roads, beacons, ridges and the points of interest. Everything is placed on the ground as it now is:
   sand pads, Kassius' rig on its floor (the build stops if that floor isn't flat), markers lifted onto pads (never the
   underground cave markers), and the boundary. It must run after any terrain change; otherwise props keep the old
   ground's heights.
4. `zone_buildings.py`: the four enterable buildings (Ashwright Workers' Block, Pump Station 3, Old Relay Station,
   the Quarantine Clinic) with their interiors, dim lamps, markers (`POI_*`, `LooterSpawn_*`, `BossSpawn_Vex`,
   `Secret_PumpRoom`) and the paths to them. It also builds the secret canyon cave (`Secret_CanyonCave`: a cache,
   an echo log and a verse), Ashjaw's lair at the dead end of the NW canyon (`RareSpawn_1`, reached by
   `zone_terrain.py`'s `LAIR_RAMP`), the secrets (`EchoLog_1..12`, `Cache_1..6`, `KassiusVerse_1..5`), the easter eggs and a
   `Discovery_<Name>` empty at every named location. It clears its own collections first, so it is re-runnable,
   and it places the secrets on the points of interest step 3 just built.
5. `zone_export.py`: exports every local object of the `Zone_*` / `POI_*` collections to `zones/ashen_reaches.glb`
   (flat, extras, lights, no cameras).

`zone_build.py` runs all five. It saves the .blend only if steps 1-4 all ran:

```
blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_build.py
```

Then, in Godot:

```
godot --headless --path . --import
godot --headless --path . -s res://tools/bake_navmesh.gd          (the whole-zone navmesh)
godot --headless --path . -s res://tools/place_mobs.gd            (wild spawns: they depend on the ground and navmesh)
godot --headless --path . -s res://tools/build_outpost_test.gd    (the test scene: camps, spawns, triggers)
godot --path . -s res://tools/render_zone_map.gd                  (the minimap / zone map image; windowed)
godot --headless --path . --import
godot --headless --path . -s res://tools/verify_zone.gd
godot --headless --path . -s res://tools/verify_terrain.gd        (no holes, open seams or sand you can walk in under, whole zone)
godot --headless --path . -s res://tools/verify_discovery.gd      (Discovery_ triggers, the map reveal, building interiors)
godot --headless --path . -s res://tools/verify_collectibles.gd   (Ash Echoes, caches, verses, easter eggs, the journal)
godot --headless --path . -s res://tools/verify_faction.gd        (the Cinder Rats, Vex Harrow, Ashjaw, the quest chain)
godot --path . --resolution 1920x1080 -s res://tools/zone_buildings_render.gd   (the aerial and each building and the cave,
                                                                    inside and out: assets/renders/zone_buildings/)
```

The markers come alive in `build_outpost_test.gd`: `LooterSpawn_WB_n` / `LooterSpawn_PS_n` become Cinder Rat camps
(`LOOTER_CAMPS`, one entry per marker in order), `BossSpawn_Vex` and `RareSpawn_1` the named spawns
(`SPECIAL_SPAWNS`), `Discovery_<Key>` a discovery trigger (the key must be in `data/secrets.json` `discoveries`),
`EchoLog_n` / `Cache_n` / `KassiusVerse_n` inspectables (Ash Echo n is `secrets.json` `echoes[n - 1]`), and the
egg meshes and Vex's desk are named in `EGGS` / `LEDGER_MESH`. Adding a marker means adding its entry there too.
`Lore_<Key>` empties become lore inspectables (`secrets.json` `lore`), except `Lore_KesslerScreen`, which carries the
Relay Station's looping screen (`scripts/world/screen_loop.gd`). Which datapad holds which Ash Echo, and which plate
which verse, is the `marker` field in `secrets.json`. The texts themselves follow the canon in
`docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md` (`verify_collectibles.gd` compares them word for word). Kessler Deepworks'
chevron logos and posters (`Zone_Kessler`) are decals: `kessler_stamp()` ray-casts onto the named machinery and stops
the build if it can't reach it, so a renamed or moved machine needs its stamp updated.
The building walls (`*_Walls`) and `Terrain_SecretCave_Dome` also give the indoor areas (`atmosphere.gd`
`ZONE_INTERIORS`): renaming one needs the same change there.

After editing the outpost terrain, re-export both outpost GLBs first: the zone's roads drape over its `Terrain_Ground`.

## Points of interest standing in the terrain

A point of interest that can't sit on a `sand_pad` mound (a canyon floor, a trench) gets a flat floor in
`zone_terrain.py`'s `FLOORS`: centre, the yaw of its long axis, flat half-length and half-width, blend distances and
height. `FLOORS` is applied last, so roads, canyon walls and dunes leave no bumps on it. The chunks' grid is 2.5 m, so
make the flat part a cell wider than what stands on it. Then place the point of interest at `ground()` on that floor,
never at `ground_min()`: on uneven ground the lowest point buries the rest.

Kassius' rig used to sit at `ground_min()` where the kassius road ends inside the SW canyon. The road's flattening
damps the canyon cut by 90% there, so the floor under the rig ran from -6 m to +0.6 m, and the rig sank about 4 m.
`verify_zone.gd` now checks that the floor round its pad is level, that the pad and hull stand on it, and that there is
a walkway on the navmesh all round.

The floors fade back to the local terrain's height over the ring's first grid cell (`SEAM_BLEND`, 2.5 m past the
±200 m edge), so keep a floor's footprint at least that far from the edge. Kassius' floor once reached right to the
seam: the ring's edge dropped 7.6 m under the local terrain's, leaving an open slot you walked into and fell through
the map. Every sand surface (`sand_pad`, the Relay Station's drift) tapers its height above the ground to nothing
towards its open edges for the same reason: an edge standing off the ground is a tent you can walk in under.
`verify_terrain.gd` sweeps the whole zone for holes, open seams and such crawl spaces.

## Buildings: rules that keep them walkable

Walkable here means for the 1.8 m player and for the navmesh (agent radius 0.75 m, height 1.75 m, climb 0.5 m), as
`verify_zone.gd` checks. These rules came out of making that check pass:

- **Doorways and passages:** doorways are 2.2-2.6 m wide and 2.6 m tall. Walkways round obstacles are at least
  about 2.2 m wide, because the navmesh needs twice its radius plus a cell. A door leaf swung into a passage, or a
  heap of loot, closes it.
- **Stairs and climbs:** stairs are 3.3 m wide ramps under 30 degrees, with no floor slab over the ramp. The navmesh
  split where a slab overhung it. A crate climb uses steps under 0.4 m (one jump each) and a top crate as wide as the
  gap it leads through.
- **Walls:** walls are boxes cut at every opening edge (a window over a door is fine). Neighbouring strips overlap
  by 1 cm and alternate 2 mm in thickness, so no two boxes share a face.
- **Foundations:** each building's sand pad is cut away inside its footprint. A shallow concrete plinth covers the
  pad's ragged cut edge round the walls (no slot to fall into by a door), and the walls reach down into the terrain,
  so there is no hollow under the floor.
- **Lamps:** interior lamps are named `Light_<Place>_Interior_<What>`, so the day / night controller leaves them on.
- **Collision:** datapads and verse plates have no collision. Caches do.
- **Breakable walls:** a `*_Breakable` mesh gets a `BreakableWall` in the test scene
  (`scripts/world/breakable_wall.gd`). F kicks it in.
