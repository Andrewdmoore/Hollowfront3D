# Blender build scripts

The world models are built by the scripts in this folder, then exported to GLBs that Godot imports with
`scenes/test/outpost_import.gd` (collision, light rescale, emission tiers). Gear, clothing, NPC gear and heads have their
own pipeline: `gear/README.md`.

| .blend | Exports | Built by |
|---|---|---|
| `assets/models/hollowfront_outpost.blend` | `hollowfront_outpost.glb` (the station, NPC spawns) and `ashen_reaches_terrain.glb` (the local terrain, ±200 m) | `ashfall_*.py`, `terrain_desert.py`, `last_light*.py`, `build_interiors.py` |
| `assets/models/zones/ashen_reaches.blend` (links the outpost's `Terrain_Ground`) | `zones/ashen_reaches.glb` | `zone_terrain.py`, `cave_underdeep.py`, `zone_pois.py`, `zone_export.py` |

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
4. `zone_export.py`: exports every local object of the `Zone_*` / `POI_*` collections to `zones/ashen_reaches.glb`
   (flat, extras, lights, no cameras).

`zone_build.py` runs all four. It saves the .blend only if steps 1-3 all ran:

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
```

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
