# Performance

Measured on the reference machine (RTX 3070 Ti laptop GPU, 1920 x 1080, vsync off, dusk with every lamp on) with
`tools/perf_profile.gd` on the performance route (`tools/perf_route.gd`): gate -> Supply Camp -> a fight in the
Ashwright Workers' Block -> the Last Light's interior -> The Breach, the player unkillable and killing whatever aggroes.
`quick` mode (~130 s: each stop reached by teleport and a short walk) compares steps; `full` mode walks the whole
route and laps the stops for 10 minutes (memory over time). `tools/perf_ablate.gd` measures what each system costs at a
spot by switching it off. `tools/verify_performance.gd` (windowed) fails if the route's frame rate or memory regresses.

## Before and after (10-minute session)

| | Before | After |
|---|---|---|
| Average FPS | 20.2 | 116.3 |
| 1% low FPS | 7.9 | 63.9 |
| Frames over 33 ms / 50 ms | 9025 / 3964 (of 11915) | 6 / 1 (of 69638) |
| Worst frame | 500+ ms (multi-second stalls in the cantina) | 64 ms (one, in the Workers' Block fight) |
| Memory over the session | 463 -> 493 MB, still climbing at 10 min | 475-560 MB, no trend: the mobs' navigation tiles are built as camps near and freed a minute after (lap 1 474-538 MB, lap 2 485-530 MB) |
| Draw calls (average) | 8563 | ~1800 |
| Point / spot lights casting shadows | 155 | the 4 nearest (+ the sun), plus up to ~12 walled lights that would otherwise shine through a wall in view |
| Mobs running AI (of ~215) | 214 | 12 |
| Animation players running | 62 | 15 |
| Physics step | 16.6 ms | 2.9 ms |

Every stop averages 66-140 fps; the slowest is the cantina and the walk through the station plaza at dusk (1% lows
~49-63 fps: ~4000 draw calls, ~30 NPCs, every lamp lit). There the frame is CPU-bound (the GPU takes ~4 ms of a
~13 ms frame): draw submission ~5 ms, the NPCs' animation and scripts, the sun's shadow ~3 ms.

## What it was (the baseline, with numbers)

Frame time each system cost at a spot (ms per frame saved by switching it off; `tools/perf_ablate.gd`):

| System | Station plaza | Cantina | Desert road |
|---|---|---|---|
| NPCs (52, every one animated and posed at any distance) | 21 | 23 | 22 |
| Mob AI (219 mobs, all awake) | 13 | 15 | 19 |
| Point / spot light shadows (155 lights) | 16 | 15 | 0 |
| The station drawn (~20 000 draw calls with the shadow passes) | 19 | 19 | 3 |
| The sun's shadow (4 cascades to 150 m) | 8 | 8 | 12 |

and, found on the way down:

- **Navigation queries on the whole-zone navmesh.** Godot's map queries scan every polygon of the map: on the zone's
  ~78k-polygon mesh a closest-point look-up cost 2.4 ms and a path 4.8 ms. A Cinder Gunner picking cover makes a dozen;
  a room of them noticing you stalled frames for 100-300 ms (a Gunner alone measured 250-290 ms a physics frame).
- **Sleeping mobs weren't free.** Frozen but still in the physics world and the "enemies" group, ~200 far mobs cost
  5-7 ms: every awake mob's avoidance and crowding loops, the guards and the abilities walked all of them every frame.
- **Leaks.** One-shot combat effects (sparks, smoke: `CombatFX`) freed themselves on `GPUParticles3D.finished`,
  which never fires for an effect that didn't draw: 80 piled up in two minutes of fighting. `UIWindow.frame()` made a
  "Content" control it never added for windows framed in place (the dialogue box, the Wanted Board): the "ObjectDB
  instances leaked" / "2 RIDs of type CanvasItem were leaked" warnings at every exit.

## Step by step (quick route: average FPS / 1% lows, memory over the run)

| Step | Avg FPS | 1% low | Memory |
|---|---|---|---|
| Baseline | 20.9 | 8.2 | 468 -> 488 MB |
| 1. Leaks fixed | 21.0 | 7.3 | 468 -> 478 MB |
| 2. + draw distance (visibility ranges) | 21.9 | 7.3 | 465 -> 476 MB |
| 3. + occlusion culling | 21.3 | 7.7 | 467 -> 478 MB |
| 4. + far mobs / NPCs asleep | 54.1 | 21.6 | 466 -> 477 MB |
| 5. + shadow budget, light fade | 68.8 | 31.2 | 459 -> 467 MB |
| 6. + particles / audio by distance | 70.7 | 30.6 | 458 -> 467 MB |
| 7. + sleepers out of physics and the enemies group, sun 2 cascades to 100 m, NPCs asleep past 40 m | 103.6 | 45.8 | 456 -> 465 MB |
| 8. + NPC animation throttled past 15 m | 108.2 | 50.8 | 456 -> 463 MB |
| 9. + cover picks share the mobs' query budget | 109.3 | 50.3 | 458 -> 466 MB |
| 10. + mobs path on per-tile navigation maps (*) | 118.9 | 65.4 | 459 -> 466 MB |
| 11. tiles fixed (*), built lazily; walled lights keep their shadows; guards patrol | 102.4 | 49.2 | 765 -> 774 MB (all tiles at load) |
| 12. + lazy tiles evicted, smaller (80 m + 55 m), walled shadows only where a leak shows, dual-paraboloid | 104.1 | 56.8 | 496 -> 509 MB |
| 13. + off-screen NPCs throttled, NPCs past 20 m cast no shadows, the manager's tick spread over 4 frames | 111.0 | 62.9 | 496 -> 507 MB |

(*) Step 10's tile maps were empty by a bug (a packed array copied out of a dictionary and never put back), so the
mobs couldn't path at all -- its numbers flatter it. Step 11 is the honest restart: real tiles, real pathing, and
the leak-guard shadows `verify_atmosphere` asks for.

(Steps 2 and 3 barely moved the frame rate while the CPU was the bottleneck, and cut draw calls only a little -- 7634 ->
7290 on average, 5915 -> 4781 on the walk out -- they matter more on GPU-bound machines and from inside buildings.
Most of the draw calls were shadow passes: the shadow budget (step 5) took the average from 5521 to 2660, the sun's
two cascades (step 7) to 1809.)

## What does what

All of it lives in `scripts/world/perf_manager.gd` (the scene's `PerfManager` node) unless noted.

- **Draw distance.** Every static mesh of the station, the terrain and the zone gets a visibility range by its size
  (`RANGES`: under 0.6 m 45 m, 1.5 m 90 m, 3.5 m 160 m, 8 m 300 m, 20 m 500 m, bigger always; faded over 12 %), so clutter
  goes first and buildings and landmarks stay; the terrain always draws, and the dusk haze hides the cut. NPCs, mobs
  and their labels draw to 110 m. The GLBs already import with generated LODs (`meshes/generate_lods`), so distant
  buildings, rocks and terrain draw simpler meshes.
- **Occlusion culling** (`rendering/occlusion_culling/use_occlusion_culling`). Occluders are built at load: the terrain
  as a 6 m heightfield sunk 2.5 m under the lowest ground round each vertex (hills and dunes hide what's behind them,
  never what's in front), and the walls, roofs and floors of the station and the zone's buildings from their own
  triangles (8064 triangles from 182 meshes): inside a building the outdoors and the other rooms are culled.
- **Sleep.** Mobs more than 95 m from the player freeze -- no AI, pathing, avoidance, animation or physics, out of the
  physics world and moved from the "enemies" group to "enemies_asleep" (the minimap still shows them) -- and wake as a
  camp once any of them is within 80 m, far beyond aggro range, so no fight starts on a frozen mob; a mob fighting or
  walking home never sleeps. NPCs freeze past 40 m (wake at 32 m; guards, who patrol and defend the gates, 150 m)
  and animate on one frame in three past 15 m or off-screen (their mixers and skeleton pose modifiers in manual
  mode, advanced round robin); past 20 m they cast no shadows (2 ms at the plaza). The manager's 0.2 s tick runs one
  part a frame (mobs, NPCs, shadows, particles). Everything runs for its first 1.5 s so
  sleepers freeze in a pose, not the bind pose.
- **Navigation tiles** (`scripts/world/nav_tiles.gd`). Mobs query a small navigation map: their home's 80 m tile plus
  55 m round it (a leash is at most 50 m; ~5-8k polygons) instead of the zone's ~78k. Godot's map queries scan every
  polygon (splitting one map into regions doesn't help) and the server keeps ~1 KB a polygon, so all tiles at once
  cost ~300 MB: a camp's tile is built on a worker thread once it's within 100 m (it wakes at 80 m), the world's map
  serves until it's ready, and it's freed 30 s after nothing needs it. Ranged Cinder Rats' cover picks also share
  the mobs' per-frame query budget (`EnemyDrone.QUERIES_PER_FRAME`).
- **Lights and shadows.** Point and spot lights fade out by distance (55 m; interiors and the cave 28 m), so an
  interior's lights only run near or inside it. Only the 4 nearest of the lights built to cast shadows do -- except
  the walled ones (inside an interior or reaching into one) where a leak would show: another space's light reaching
  well into the room the player is in (the command post's lamps over the main hall, the plaza's into the trade
  deck), or an interior's lamp the player outdoors stands within reach of. Those cast cheaper dual-paraboloid
  shadows (2 passes, not 6). A room's own lamps need none while the player's inside it: they'd leak onto the far
  side of its walls, out of sight (`PerfManager.leaks_to`; `verify_atmosphere` checks it at night). The lamp
  controller (`scenes/test/outpost_lamps.gd`) still switches them at dusk and dawn -- it drives visibility and
  energy, the PerfManager shadows and fade (`verify_performance` checks the switch). The sun casts two cascades to
  100 m (`tools/build_outpost_test.gd`).
- **Particles and audio.** The atmosphere's smoke, fire and embers emit within 90 m (smoke columns 260 m); the ash
  and dust already follow the player. 3D sounds pause beyond their reach.
- **Shader warm-up.** At load every combat effect and mob model is shown once in front of the camera.
- **Leaks.** One-shot effects also expire on a timer (`CombatFX._expire`); `UIWindow.frame(..., reparent = false)`
  returns the panel instead of an orphan control.

## Chunks (streaming later)

`data/world_chunks.json` splits the world into chunks: the interiors (the Underdeep, the Workers' Block, Pump
Station 3, the Old Relay Station, the Quarantine Clinic), the station, and each hub's region (Breaker's Yard's west,
Waystation Four's east, the station's near desert). Every static mesh is filed under its chunk at load
(`PerfManager.chunk_of`), and `PerfManager.set_chunk_visible(id, on)` shows or hides one: the hook a streaming system
would load and unload through. Full streaming isn't implemented: with the numbers above (60+ fps 1% lows over the session
on the reference machine, memory bounded at ~475-560 MB) the zone doesn't need it yet -- the frame is bound by what's
round the player, not by the zone's size; the next zone can stream by these chunks.

## Run-to-run spread (2026-10-29)

The reference laptop's frame rate depends on how hot it is. On 2026-10-29, `verify_performance` on code identical to
55ac816 (no game change since) measured 76.9 / 30.9 fps (avg / 1% low) at the end of a 30-script suite, 90.1 / 51.7 and
89.8 / 49.9 on two runs back to back, then 100.2 / 58.2 after the machine had idled (`perf_profile quick`: 103.7 / 59.3);
the 55ac816 write-up has 111.0 / 62.9 for the same quick route. So a low reading after other GPU / CPU work is not a
regression: let the machine cool, close GPU-heavy apps (video editors, browsers playing video) and run it alone before
bisecting. Run `verify_performance` first in a full suite, not last.

`perf_ablate` measures the Workers' Block and the cantina too. That day, above its ~2-3 ms noise floor (pausing the
PerfManager freezes the throttled NPC animations, so every switch "saves" that much):
- Workers' Block (82 fps, 2100 draw calls): the fight itself, ~5 ms with the awake mobs, physics included.
- Cantina (68 fps, ~4700 draw calls, ~110 lights in range, ~35 animated NPCs): NPCs ~3.5 ms, the station drawn
  ~3.5 ms, the sun's shadow ~2 ms -- the CPU-bound frame described above, not something new.

## Navmesh edge-merge warnings (silenced, 2026-12-07)

Godot logged "Navigation region synchronization had N edge error(s)" for the station's navmesh and the mob tiles cut
from it. The bake leaves a few hundred places, where floors, steps and ramps meet, where three polygons share one
edge, measured at the map's 0.25 m cell. Godot joins the first two and leaves the third unjoined along that edge.
Navigation is not affected: the zone, quest, NPC, Outpost-42 and stairs checks all reach every target.

- **Removing the slivers doesn't work.** Dropping the third polygons (even only slivers under 1 m² whose
  neighbours stayed joined) cut real routes: the paths to RareSpawn_1 and to a pipe-valve pickup each depended on a
  pair of them. Godot's joins aren't exactly the edge-key model, so a removal can't be proven safe offline.
- **A smaller merge cell made it worse.** `navigation/3d/merge_rasterizer_cell_scale` = 0.1 raised the zone region's
  count from 13 to 688.

So the warning is off (`navigation/3d/warnings/navmesh_edge_merge_errors=false` in project.godot), and the navmesh is
as baked. Fixing it properly means a re-bake with a larger `cell_size` / `edge_max_error` and re-running every
reachability check.
