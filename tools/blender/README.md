# Blender build scripts

The world models are built by the scripts in this folder, then exported to GLBs that Godot imports with
`scenes/test/outpost_import.gd` (collision, light rescale, emission tiers). Gear, clothing, NPC gear and heads have their
own pipeline: `gear/README.md`.

| .blend | Exports | Built by |
|---|---|---|
| `assets/models/hollowfront_outpost.blend` | `hollowfront_outpost.glb` (the station, NPC spawns: `outpost_export.py`) and `ashen_reaches_terrain.glb` (the local terrain, ±200 m, outcrops, wastes props: `terrain_export.py`) | **by hand**: the .blend is the source of truth (`station_v2.py` made the layout once); `terrain_desert.py` rebuilds the ground from the wall posts |
| `assets/models/zones/ashen_reaches.blend` (links the outpost's `Terrain_Ground`) | `zones/ashen_reaches.glb` | `zone_terrain.py`, `cave_underdeep.py`, `zone_pois.py`, `zone_buildings.py`, `zone_export.py` |
| `assets/models/zones/underdeep.blend` | `zones/underdeep.glb` (the first dungeon: `underdeep_export.py`) | `underdeep_build.py` (rebuilt for Batch 8b, 2026-10-30; no hand edits) |
| `assets/models/zones/outpost42_exterior.blend` | `zones/outpost42_exterior.glb` (Outpost-42 in orbit: the title screen, later the shuttle and the arrival hub's exterior; `scripts/world/outpost42.gd` spins its RingA / RingB, blinks its Blink_* groups, runs ships to its Dock_* cradles) and `ships/courier.glb`, `ships/hauler.glb`, `ships/ashfall_shuttle.glb` (the outpost .blend's shuttle, read only) | `outpost42_build.py` (no hand edits: re-run it; renders by `tools/title_render.gd`) |

## Ashfall Station (the outpost .blend): edit it by hand

The station is a walled frontier town round an open central plaza. `station_v2.py` built that layout once (2026-10-22)
on the old hub-and-corridors station and is kept as the record of how; it refuses to run again. From now on, change the
station in Blender itself and export it. The scripts that built the old layout are in `legacy_station_v1/` for
reference only: they would rebuild the old station, so don't run them on this .blend.

Layout (Blender metres, +y north; Godot z = -y): the perimeter wall runs x -40..31, y -30..28, with a walkway deck at
3.2 m all round (stairs up beside each gate) and three gates: the main east gate (31, -7) on the Reaches road, the north
gate (2, 28) on the mining road and the small west gate (-40, 8). Round the plaza (x -16..10, y -9..9, the drill
monument at its centre):

- **Main Hall** (north, two storeys): the Concourse below (Tamsin's galley, tables), the Command Post above (Mira, the
  monitor wall, the map table). The balcony over the plaza and the exterior stair on the east side lead up to it.
- **Trade Deck** (west): an open-front market hall, Sol behind her counter, two stalls under the awning.
- **Drill Hall** (south): Kael's dummies inside, Cyrus' firing range in the fenced yard beside it.
- **Med Bay** (on the west street): Iri.
- **The Last Light** (east): the cantina's approved interior, turned so its door opens onto the plaza (the old
  corridor throat is its back door), with the band corner raised for Kassius (NPC_Kassius_Night).
- **Pip's pool** (the north-west pocket behind the Main Hall): toxic green water (palette tone `toxic`, atlas tile 23),
  rusted pipes down the hall's wall dripping into it (`Pool_DripSpout_*` empties: `atmosphere.gd` drips), the signs,
  Pip's lean-to.
- The sealed mine shaft and the foreman's shack (north-east), the landing pad and the shuttle (south-east), a cargo yard
  (south-west), a guard booth inside each gate.

**POLYGON Sci-Fi Worlds pieces (2026-11-18):** `scifi_worlds_dress.py` dressed both .blends once (it refuses to run
again): consoles, machinery, crates, cables, lamps and vehicles from the pack, converted onto our atlas and palette by
`scifi_worlds_lib.py`, in the `Hollowfront_Outpost/SciFi_Worlds` and `Zone_SciFiWorlds` collections (`SFW_*`, `_NoCol`
meshes in `_InvisibleCol` boxes; `Light_SFW_*` lamps); the station's six-faced placeholder crates became `SFW_Swap_*`.
It keeps clear of what `tools/scifi_worlds_keepclear.gd` lists (NPCs, pickups, camps...). docs/SCIFI_WORLDS_ASSETS.md.

**Weathered (2026-10-22):** `station_weathering.py` made the town beaten and run-down once (it refuses to run again,
like `station_v2.py`). Its decals, drifts and clutter are in the `Weathering` collection, the market shelter in
`Trade_Deck/Market`, the plaza's ground in `Plaza` (`Plaza_Ground_*_NoCol` slabs and plates over `Plaza_Paving`, now
the 2 cm bedding and the plaza's collision). It added eight atlas tones in the free rows (tiles 24..31: `paving`,
`plating`, `canvas`, `decal`, `spray`, `patch`, `plank`, `paintover`, eight variants each; an object's
`atlas_variant` / `atlas_mode` properties say which) and painted `red_optic` (tile 22) for the neon. When adding to it
by hand:

- Decorations are `_NoCol`. A heap of small pieces that should still block (sandbags, barricades, junk) stands in one
  `*_InvisibleCol` box. Keep 1.2 m clear of `verify_outpost_test.gd`'s routes and 1.4 m of the NPC / guard markers.
- Seats: the market's `Market_Seat_*` (crates, cut-down drums, a spool: one closed solid each, top 0.35..0.7 m, its stand spot 0.3 m
  from a `Market_Table_*`) and `Market_ShipSeat_??` (a back, like a bench) are found by `tools/build_seats.gd`.
- Dead lamps have no light and a `glass_dark` lamp mesh; flickering ones are listed in `scripts/fx/atmosphere.gd`
  `STATION_FLICKER`. Lights hung beside a building's open front are named `Light_Market_*` / `Light_Pole_*` so they
  cast shadows (`outpost_import.gd` `SHADOWED_EXTERIOR`) and stop at the walls.
- In Godot every atlas surface of the station and the local terrain gets the weathering material
  (`scripts/fx/weathering.gd`, `assets/shaders/weathering.gdshader`: grime toward the ground, sand-blasted lower walls,
  dust on top, rust runs on metal, peeling paint, worn edges); `Weathering.apply(node)` does the same for any prop.
  `tools/station_weathered_render.gd` renders the before / after pairs (`assets/renders/station_v2/weathered/`).

Names the game relies on (keep them when editing):

- `NPC_*` empties (collection `NPC_Spawns`) are the NPC spawns (`data/npc_roster.cfg`; the empty's +Y is the way the NPC
  faces; custom properties `spawn_kind`, `role`, optional `schedule`). Kassius' day spot, `NPC_Kassius_Day`, is in the
  zone .blend at his rig (`zone_pois.py`).
- `GuardPost_<Gate>_Booth` / `GuardPost_<Gate>_Gate` empties mark guard spawns, and `GuardPatrol_<Wall>_NN` empties
  (in order along each wall, at deck height) the patrol paths on the walkway. Both are in the `Guard_Markers` collection.
  Ashfall Security uses them (`[Guard_*]` in data/npc_roster.cfg, scripts/npc/guard_3d.gd): a guard at each post, one
  patrol per wall, and the `_Gate` posts are the gates the guards defend -- keep the names when moving them.
- The rooms' floor meshes (`MainHall_Floor`, `CommandPost_Floor`, `TradeDeck_Floor`, `DrillHall_Floor`, `MedBay_Floor`,
  `GuardBooth_*_Floor`, `LastLight_Floor`) make the indoor areas (`atmosphere.gd` `INTERIOR_FLOORS`). Each floor's
  origin is at the floor surface, and the area reaches 3.5 m up from there. Interior lamps are
  `Light_<Place>_Interior_*` (always on).
- `PerimeterWall_Post_*` give the wall line the terrain is flattened inside (`terrain_desert.py`). The atmosphere's
  `PERIMETER` and the zone's roads (`zone_pois.py` `ROADS`, and `place_mobs.gd` `ROADS`) start at the gates.
- Seats are found by name (`tools/build_seats.gd`: `*_Bench_??`, `*_Stool_*_Seat`, `Pool_Bench_Seat`,
  `Pool_Crate_*`...). Re-run it after moving furniture.
- Collision follows the importer's rules (below, "Buildings"): walls are separate boxes cut at every opening, `_NoCol`
  meshes have no collision, and window panes are solid.

After editing the station:

```
blender -b assets/models/hollowfront_outpost.blend --python tools/blender/outpost_export.py     (hollowfront_outpost.glb)
```

After moving the perimeter wall (its posts), rebuild the ground and export it too, then rebuild the zone (its roads
drape over this ground):

```
blender -b assets/models/hollowfront_outpost.blend --python tools/blender/terrain_desert.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
blender -b assets/models/hollowfront_outpost.blend --python tools/blender/terrain_export.py    (ashen_reaches_terrain.glb)
blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_build.py
```

Then, in Godot: `--import`, `tools/build_seats.gd`, `tools/bake_navmesh.gd`, `tools/build_outpost_test.gd`,
`tools/place_mobs.gd`, `tools/build_outpost_test.gd` again, `tools/render_zone_map.gd` (windowed), and the verify suite.
`tools/station_v2_render.gd` (windowed) renders the aerial, the plaza and every interior to
`assets/renders/station_v2/`. `tools/verify_outpost_test.gd` walks a capsule along a route into every building, up
the stair and onto the balcony; add a route when you add a building.

**Integrity fixes (tools/verify_world_integrity.gd's ashfall report), already applied to the .blend:**
`station_integrity_fix.py`.
- Props sunk into the deck or floating are set down: the landing-pad light masts, the battery pack, junk and debris,
  the plaza planter and the west gate's pillars.
- The East, North and West walkway stairs get deck landings with rails at the top.
- The North guard booth moves 2 m off the North stair's foot.
- Every step is keyed on a scene flag, so the script can be rerun.

The stairs' nav links are `WALKWAY_LINKS` in `tools/build_outpost_test.gd`.

## Ashen Reaches build order

Where everything stands is `zone_layout.py`: the zone's extent (±420 m east-west, ±300 m north-south), the three quest
hubs (Ashfall Station, Breaker's Yard ~235 m west, Waystation Four ~325 m east), the sites each one's region holds, the
roads between them and the ground kept clear of mesas round them. Every step below reads it, so a site moved there moves
everywhere; then update `data/leveling.json` (the areas' centres, Godot x, z = -y), `data/zone_content.json` (the quest
camps, lairs and pickups) and `tools/place_mobs.gd` `ROADS` / `SAFE_SPOTS` to match.

Run the zone's steps in this order, inside the zone .blend:

1. `zone_terrain.py`: the ring of terrain chunks out to the zone's extent. It adds dunes, mesas, canyons, the sensor-array rise,
   the crevasse and cave descent, roads flattened into the ground, boundary cliffs, and the flat `FLOORS` cut for
   points of interest that stand in the terrain itself (Kassius' rig in the SW canyon). It replaces the chunks.
2. `cave_underdeep.py`: cuts the cave mouth into the chunks, then builds the mine tunnel and the cavern. It also places
   the cavern markers (`POI_Cavern`, `POI_UnderdeepEntrance`, `BroodSpawn_*`) underground.
3. `zone_pois.py`: roads, beacons, ridges and the points of interest (it clears its own collections first). Everything is placed on the ground as it now is:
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
5. `zone_field_hubs.py`: the two field quest hubs (`docs/LEVELING.md`): Breaker's Yard, the scrappers' fortified camp
   at the end of the west road (a hull-plate wall with three gates, the gantry, the scrap heap behind one
   `_InvisibleCol` box, the repair shack, Nell's stall, Vosk's still, tents, the Watch's radio table, a watchtower, the
   Wanted Board; the Worker Camp's people `NPC_CampBoss` .. `NPC_WorkerAnsel` and `NPC_YardSergeant`), and Waystation
   Four, the old Kessler post walled in far out east beyond the crevasse (the cabin with the company mark, the
   scrapper's awning, mast, the infirmary and `NPC_WaystationMedic`, a concrete T-wall with three gates, a watchtower,
   floodlights, the Wanted Board, the roadside sign). Each gets its sand pad, `POI_*` / `Discovery_*`, a `RestSpot_*` on
   its fire, `NPC_WantedBoard_<Hub>` and `GuardPost_<Hub><Gate>_Gate` empties (the gate guards: `[Guard_Yard_*]`,
   `[Guard_Waystation_*]` in data/npc_roster.cfg). The Worker Camp is a plain location again. Re-runnable.
6. `zone_export.py`: exports every local object of the `Zone_*` / `POI_*` collections to `zones/ashen_reaches.glb`
   (flat, extras, lights, no cameras).

`zone_build.py` runs all six. It saves the .blend only if steps 1-5 all ran:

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

**Integrity fixes (the reaches report):** `zone_integrity_fix.py` is already applied to `ashen_reaches.blend`. It
moves the WorkerCamp crates down onto the ground, and sets down or lifts the supply crate, the sensor hut, the clinic's
warning light and showers, the pump station's smokestack, the foundry crucible and road beacon 19.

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

## The Underdeep (the first dungeon, levels 12-14): edit it by hand

`assets/models/zones/underdeep.blend` is its own level file, the source of truth. `underdeep_build.py` made it and
refuses to run again while the file exists (delete it or pass `-- --rebuild` to start over from the script). The .blend
has had no hand edits since: Batch 8b changed the script and rebuilt it (the build is deterministic; `-- --out <file>`
writes a scratch copy, so a rebuild can be compared object by object with the file first). It is
Kessler's deep mining network (docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md), a descent from the inside of Hale's seal:
the Entry (mine works, the rusted lift, signage, blast scars), the mine drift, the Kessler survey annex (sample tanks,
terminals, the sealed lab reached through Hale's blast hole, and the containment hall: Containment Warden K-7's 24 m
arena, floored with a 6 x 6 grid of 4 m steam grates), the resin galleries (three chambers), the optional side cavern
(the Brood Matron), the void and THE NEST (The Maw, ~40 m across, eight pillars -- each its own object,
`UD_Nest_Pillar_<n>`, so The Maw's roar can crack and shatter them one by one -- and its sealed deeper passage).

- The rock is one watertight shell, split per section: `Terrain_Cave_Underdeep_<Section>` (inward-facing, trimesh
  collision and double-sided shadows on import). The build made it from overlapping "air" solids merged by a voxel
  remesh, so the joins have no seams; when editing, keep it closed (no holes: no light or player gets out) and keep
  floors where tunnels meet chambers level (a drop is a ledge nobody climbs back up).
- Collections: `Underdeep_Shell`, `Underdeep_Props` (collide), `Underdeep_Decor` (`_NoCol`), `Underdeep_Lights`,
  `Underdeep_Markers`, `Underdeep_Cameras`. Everything in them is exported.
- Markers the game uses: `DungeonEntrance`, `DungeonExit`, `BossArena_Warden` (`radius`, `tile`, `grid`: the grate
  grid), `BossArena_Matron`, `BossArena_Maw` (`radius`), `ArenaDoor_<Warden|Matron|Maw>` (`width`, `height`: the seal
  that closes behind a party in the fight; its -Z faces the way in), `QuarantineShutter` (shut until K-7 falls),
  `WardenDock_<n>` (K-7's repair drones come in here), `BroodSac_<n>` (the Matron's egg sacs), `TrashPack_<n>`
  (`before`: "warden" / "matron" / "maw"; what stands there is `Underdeep.PACKS`), `Lore_<n>` (`lore_key`:
  data/secrets.json lore), `Chest_<n>`, `DeeperPassage`.
- Lights are `Light_UD_Lamp_*` (work lamps), `Light_UD_Panel_*` (the annex), `Light_UD_Glow_*` (bioluminescence),
  `Light_UD_Fill_*` (the arenas): `outpost_import.gd` `UD_LIGHTS` gives each kind its energy and range.
  `Cam_UD_<Shot>` cameras frame `tools/underdeep_render.gd`'s shots.
- Keep 4.5 m+ clear of anything solid low down where tunnels open into chambers, and tunnels 4.5 m+ wide: the
  party check (`verify_underdeep.gd`) walks a 2.4 m wide body to both bosses.

After editing:

```
blender -b assets/models/zones/underdeep.blend --python tools/blender/underdeep_export.py      (underdeep.glb)
godot --headless --path . --import
godot --headless --path . -s res://tools/bake_underdeep_nav.gd                                (its mobs' navmesh: underdeep_nav.res)
godot --headless --path . -s res://tools/verify_underdeep.gd
godot --path . --resolution 1920x1080 -s res://tools/underdeep_render.gd                     (each section; windowed)
godot --path . --resolution 1920x1080 -s res://tools/underdeep_boss_shots.gd                 (the fights, with the HUD; windowed)
```

In the game, the portal at Hale's seal in The Breach (`DungeonPortal` at `POI_UnderdeepEntrance`, placed by
`tools/build_outpost_test.gd`) loads a fresh instance of `scenes/dungeons/underdeep.tscn` (`scripts/world/underdeep.gd`)
at `Underdeep.ORIGIN`, far from the zone, behind a loading screen: its own navigation map, its packs, the three boss
fights (`scripts/combat/warden_k7_fight.gd`, `brood_matron_fight.gd`, `maw_fight.gd` on `boss_encounter.gd`), the
chests; leaving frees it. Inside, the sun is off and its shells count as underground for `atmosphere.gd`.

## Outpost-42 (the capital city): edit it by hand -- FROZEN

`assets/models/zones/outpost42.blend` is the hand-editable source of truth (docs/OUTPOST42.md). It is FROZEN as of
stage 1d: edit the .blend in Blender from now on.

- **Built by:** `outpost42_city_build.py` (with `o42_lib.py`, `outpost42_city_blocks.py`, `outpost42_city_docks.py`,
  `outpost42_city_extras.py`, `outpost42_city_neon.py`, `outpost42_city_pack.py`).
- **Never overwrites it:** the build refuses to run while the file exists unless given `-- --force`. `-- --nosave`
  builds in memory only, for testing changes to the scripts.
- **Before any `--force` run:**
  - **check `git diff`/`git log` on the .blend:** a forced rebuild throws away every hand edit;
  - **port hand edits first:** carry them into the scripts, or don't rebuild.
- **Textures** come from `tools/outpost42_textures.py` (PIL): `assets/models/zones/outpost42/` (decks, facades, screens,
  neon). Re-run it only if you mean to change them. The .blend loads them by path.
- **Pack pieces:**
  - `o42_lib.pack()` converts POLYGON Sci-Fi Worlds models clean: the pack's swatch colours go into a `Col` attribute,
    and its emissives glow our cyan or amber.
  - The raw pack stays in `assets/packs/synty/` (git-ignored).
  - `FIX_SCALE` lists the models the importer's centimetre rule shrank by mistake.
- **Instancing:** floor tiles and railings are geometry-node instancers (`*_FloorTiles_*`, `*_Railings`,
  `*_RailingPosts`) over library objects in `O42_Library`. Export with `export_gpu_instances` so Godot gets MultiMeshes.
  The library collection itself is hidden and not exported.
- **Collections:** one per district, chunked for streaming: `O42_<District>` with `_Arch` / `_Dress` / `_Lights` /
  `_Markers`. `O42_Views` holds the scenery outside the station; `O42_RenderOnly` is for review renders only.
- **Renders:** `blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_city_render.py -- 01_ 03_`.
  Render 2–3 shots per run (memory); the render never saves the .blend.
- **Fix passes, in order, after the build:** `outpost42_shrink.py`, `outpost42_stairs.py`, `outpost42_signs.py`,
  `outpost42_settle.py`, then `outpost42_edges.py`.
  - The edges pass lays the ceiling decks, the backing panels over gaps that show the sky, the guard rails at the open
    edges, and moves the ring palms and the Commerce trees (docs/OUTPOST42.md "The edges pass").
  - Before the edges pass, run `tools/verify_world_integrity.gd -- city --voids` so that it has the current escaping
    view rays.
  - The settle pass is not idempotent (it adds floor plates each run). The edges pass is.
  - Then `outpost42_qol.py` (the QOL pass: doors' roles, the diner and the karaoke, storefronts, shutters, kiosks, the
    spoke gates' floors; docs/OUTPOST42.md "QOL pass"). It runs once per .blend (`scene["o42_qol"]`). After it, dump the
    void rays again and rerun `outpost42_edges.py`, then export and bake, and run `python tools/o42_people.py`.
