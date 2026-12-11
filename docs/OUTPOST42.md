# Outpost-42: the capital city

Outpost-42 is the grand orbital station above Ashfall's world, where Kessler Deepworks' executives live. The player
arrives by shuttle after saving Ashfall. It is a sanctuary: no combat.

Stage 1 is the city's architecture and layout:

- every district, its landmarks and name signs;
- the windows and views;
- the maglev tram;
- basic set dressing;
- the markers the game will read.

There are no NPCs or gameplay yet.

- **Source of truth:** `assets/models/zones/outpost42.blend`, a hand-editable file.
  - `tools/blender/outpost42_city_build.py` made it once. That script now refuses to overwrite it unless given
    `-- --force`.
  - Edit the .blend by hand from here on.
- **Review renders:** `assets/renders/outpost42/`:
  - `00_overview_map.png`, the top-down map;
  - `01`–`15`, a hero shot per district plus the views from the dome and the Observation Lounge;
  - `15_aerial`, an aerial view.

## How it reads as the same station

It reuses the title screen exterior's look (`outpost42_exterior`, `tools/blender/outpost42_build.py`):

- **Materials:** the same palette (pale hull plating, gunmetal, bronze belts and ribs, cyan light strips with magenta
  accents, warm windows).
- **Shape:** the same plan, seen from inside:
  - the **Grand Concourse** is the hub under a glass dome ringed with two cyan bands, like the exterior's crown;
  - four **spokes** run out to a **ring**, as RingA has four spokes;
  - the **Kessler Spire** repeats the exterior's executive crown: a drum, a glass dome, a needle with bronze rings and a
    red beacon, and masts;
  - the **Arrival Docks** look out on docking cradles with red and green harbour lights.
- **The views:** the windows show the station's own outer habitat ring at r 1500 m with lit windows, its spokes, and
  the city's hull below (`O42_Views`).

## Scale and levels

Blender metres, +Z up, +Y north (Godot: +Y up, −Z north).

- **Footprint:** about 1.3 km north–south (the hangar's window wall at y 600 to the lounge glass at y −600) and 1 km
  east–west.
  - Walking it end to end takes about 3½ minutes at a run (5–6 m/s), longer on foot.
- **Levels:**

| level | z |
|---|---|
| City deck | 0 |
| Galleries (Concourse ring and spoke galleries) | 9 |
| Concourse upper terrace | 18 |
| Tram deck | 11 |
| Underdecks floor | −12 (ceiling −2.5) |

- **Ceilings:** the inner quadrants are 30 m high, the spoke vaults 18–26 m, the ring's vault 26 m, the hangar 56 m.
- **Doors and gates:** the pack's doors are 3.5–3.9 m tall. Quadrant gates are 8 × 7 m, ring gates 12 × 8 m, and the
  spokes 24 m across (40 m with their arcades).
- **Connections:**
  - **Stairs:** four 10 m grand staircases from the Concourse floor to its gallery; 6 m stairs at the ring end of every
    spoke gallery; tram platform stairs.
  - **Lifts:** four glass lifts serving both Concourse galleries; one at every tram station; the Underdecks freight
    lift.
  - **Ramps:** the Homestead Terraces ramp.

## Layout

Positions are given as polar coordinates round the Concourse at the origin (0° = east, 90° = north).

| # | District | Where | Look | Landmarks |
|---|---|---|---|---|
| 1 | **Arrival Docks** | north module, y 316–600 | Industrial-clean: a 240 × 228 × 56 m hangar, hazard lanes, skylight bands | The **window wall** onto the docking cradles (ships docked, red / green harbour lights); the **hangar mouth**, a cyan force field; the landing pad "42" with the **Ashfall shuttle's spot**; the **customs gate** (4 scanner arches, barriers); the **ceremony stage** (east: podium, Kessler banners, "IN HONOR OF ASHFALL", 30 benches); the **ship terminal** (west: departure board, gates 1–3, seating, a gangway to a docked ship) |
| 2 | **The Grand Concourse** | r < 72 | Polished floor with a bronze compass inlay, a glass dome on bronze ribs (z 26–70) | **The Orrery** (a pool, a stepped plinth, a 26 m bronze spire, glowing Ashfall in three tilted orbits); OUTPOST-42 over the north arch; two galleries; 4 grand stairs; 4 glass lifts; notice boards at every spoke mouth; reserved **bank** (67.5°), **auction house** (112.5°), **mail** (22.5°), the concierge and the Orbit Cafe under the gallery |
| — | **the spokes** | r 72–290 | 24 m boulevards under glass barrel vaults, galleried shopfronts, a gate (8 m) into each quadrant | **Arrival Way** (N): hanging banners. **Meridian Avenue** (E): bronze obelisks lit cyan, aimed at the Spire. **Horizon Walk** (S): a water channel and trees. **Hearth Row** (W): planters and benches |
| — | **Ring Promenade** | r 290–320 | 30 m wide under a glass vault; floor-to-ceiling windows onto space between the modules | The **maglev** (deck z 11 on pylons, 8 stations); benches facing the windows; palms; vending machines; gates into the quadrants |
| 3 | **Commerce Ring** | NE quadrant | Shopfronts, awnings, holo signs, market stalls | The **Market Arc** (r 150): Aegis Outfitters (armour), Kessler Arms Exchange (weapons), Starlight Provisions (consumables), Guildsmith Supply Co. (profession supplies), Orbital Sundries (general goods); 9 market stalls; the **Artisans' Court** (8 crafting stations round a bronze court); the **Exchange Tower** (monitor tower) |
| 4 | **Academy Wing** | SE quadrant | Military / institutional | **Soldier Barracks** (4 barracks round a drill yard, dummies, weapon racks); **Corpsman Medical Institute** (a white hall with a cyan cross, beds); **Operator Tactical Range** (70 m hall, 8 booths, ring targets at 15 m); 5 guild workshops: Salvagers, Botany Conservatory (glass), Chemists, Field Engineers, Culinary; the **Academy Tower** |
| 5 | **Leisure Deck** | south module, y −316 to −600 | Warm, glass-roofed | The **Observation Lounge** (a half-ring of floor-to-ceiling glass, 130 m radius, onto Ashfall; two carpeted tiers of sofas; telescopes); **The Event Horizon** (east: bar with a magenta-lit counter, bottle wall, stools, booths, the **stage** reserved for Kassius, a back room); **The Gambit Lounge** game room (west: 6 chess tables, 4 holo-card tables, 10 arcade cabinets); **The Arboretum** (a 46 m grass island, 26 trees and alien plants, paths, benches, a fishing pond) |
| 6 | **The Kessler Spire** | east module | Sleek corporate: dark marble, gold inlay, its own glass pressure dome | A 200 m tower (octagonal shaft, bronze rings, cyan / magenta strips, the crown dome, the needle); the public **forecourt** ends at the **sealed gate** ("KESSLER DEEPWORKS – AUTHORIZED PERSONNEL ONLY"), with 4 guard posts and a receptionist; the sanctum behind is walled off for later story |
| 7 | **The Underdecks** | below the south spoke, the ring's SW quarter and the Residential Ring, z −12 | Grimy, weathered (`O42G_` pack variants, rust, grates, pipes, steam, dim amber lamps) | The **Steamworks** (boilers); the south corridor; **the Pipeway** (under the ring, 178°–272°); 3 **smugglers' nooks**; **The Backwash** black market (8 stalls under tarps); a hidden **vault** |
| 8 | **Residential Ring** | SW quadrant + the west module | Apartment towers (20–27 m) with balconies and lit windows | A pocket **park**; the **Homestead Terraces** (west module): 8 reserved **housing plots** on two terraces (z 0 / 4) with a ramp, under a glass vault, with a window wall |
| 9 | **Civic Quarter** | NW quadrant | Civic / official | **Security HQ** (the control tower in a walled compound with a gate and a comms mast); **Med Bay** (clinic, green cross; also the graveyard spawn); **Embassy Hall** (white, a gold roof, 8 columns, faction banners, 5 reserved embassy spots) |

Underdecks entrances:

- **Public:** a maintenance stairwell in Horizon Walk's west arcade, and the freight lift at 225° on the ring.
- **Secret:** see `Secret_n`.

Every district has at least one lit name sign at its entrance. Spokes have street signs at both ends, the ring has
signs over its quadrant gates, and every tram station is signed. From any open space you can find your way by these
landmarks:

- the dome and the Orrery (centre);
- the Spire (east, 200 m, seen through the glass roofs);
- the hangar (north);
- the lounge glass (south).

## The views

Everything outside is placed now; the motion comes later.

- **In the .blend:**
  - the station's outer ring, its spokes and the city's hull below (`O42_Views`);
  - frozen traffic along the ship paths: pack drop ships and hull blocks, plus our courier and hauler (the title
    screen's).
- **In the game:**
  - the sky is the game's own: `assets/shaders/space_sky`, `ashfall_planet`, `ashfall_atmosphere`, as on the title
    screen;
  - `O42_RenderOnly` holds the review renders' planet, ringed gas giant, star / nebula world and sun. It is not for
    the game.
- **Ship paths:** `ShipPath_<n>` is an empty; its children `ShipPath_<n>_<kk>` are the points in order. Its
  `description` says what it is, and `loop` marks the orbit.

| path | what |
|---|---|
| 1 | Approach to the hangar mouth, landing on the pad (the Ashfall shuttle's arrival) |
| 2 | Departure from the docks |
| 3 | Orbit round the station (loop) |
| 4 | Lane past the Observation Lounge |
| 5 | Lane past the Spire |
| 6 | Lane in the west |
| 7 | High lane over the dome |
| 8 | Shuttle lane down to Ashfall |

## Markers (empties; +Y is the way a marker faces, i.e. Godot −Z)

| pattern | where / what |
|---|---|
| `District_<Name>` | One per district (`display` = its name) |
| `Discovery_<Name>` | Discovery spheres (`radius`): every district plus the Orrery, Artisans' Court, the Arboretum, the Event Horizon, the Gambit Lounge, the Observation Lounge, the Steamworks, the Pipeway, the Backwash, the boulevards |
| `Spawn_Arrival` | By the shuttle pad, facing customs. `Spawn_Graveyard`: the Med Bay |
| `Tram_Station_1..8` | Platforms (`station`, `track_angle`): 1 Docks, 2 Commerce, 3 Spire Gate, 4 Academy, 5 Leisure, 6 Residential, 7 Homestead, 8 Civic |
| `Elevator_*` | Lifts (`levels`): Concourse 1–4, Tram 1–8, Freight (Underdecks) |
| `NPC_Trainer_Soldier / Corpsman / Operator` | Class trainers |
| `NPC_ProfTrainer_<Profession>` | Salvaging, Botany, Chemistry, FieldEngineering, Cooking |
| `NPC_Vendor_Armor / Weapons / Consumables / ProfessionSupplies / General`, `NPC_Vendor_Stall_1..9` | Commerce Ring |
| `NPC_Bartender`, `NPC_Kassius_EventHorizon` (reserved), `Stage_EventHorizon` | The Event Horizon |
| `NPC_CeremonySpeaker`, `Ceremony_HonoreeSpot` | The ceremony stage |
| `NPC_ShipTerminalAttendant`, `Reserved_ShipTerminal_Gate_1..3` | The ship terminal |
| `NPC_CustomsOfficer_1..4` | Customs |
| `NPC_Guard_*` | Concourse, spokes, Docks, Spire (4), Commerce, Residential, Security HQ; `NPC_Guard_Captain` |
| Other NPCs | `NPC_Concierge`, `NPC_TownCrier`, `NPC_Medic`, `NPC_Ambassador_Kessler`, `NPC_Kessler_Receptionist`, `NPC_BlackMarket_Vendor_1..8`, `NPC_BlackMarket_Boss`, `NPC_Smuggler_1..3` |
| `Reserved_Bank / AuctionHouse / Mail`, `Reserved_Embassy_1..5`, `Reserved_Housing_01..08` | Future systems |
| `Craft_<Station>` | Artisans' Court: Forge, Workbench, ChemLab, CookingRange, EngineeringBench, SalvagePress, Loom, Workbench2 |
| `Fishing_Spot_1..4` | Round the Arboretum pond (`pool` = arboretum_pond) |
| `Chess_Table_1..6`, `HoloCard_Table_1..4`, `Arcade_Cabinet_1..10`, `Telescope_1..3`, `TrainingDummy_1..6`, `RangeTarget_1..8` | Props to interact with |
| `Sit_*` | Seats: benches, sofas, stools, booths, chess / card chairs, ceremony and terminal seating (the seat surface, facing the way a sitter faces) |
| `Secret_1` | Event Horizon back-room hatch → stair → crawlway → the Pipeway's south end (`Secret_1_Exit`) |
| `Secret_2` | Loose panel in the Pipeway (210°) → the Backwash's west door |
| `Secret_3` | The Backwash's back door → the smugglers' vault |
| `Secret_4` | Homestead Terraces hatch → the Pipeway's west end |
| `Cache_1..7` | Smugglers' nooks (1–3), the vault (4), behind the Pipeway's pipes (5, 6), the Steamworks (7) |
| `Steam_*` | Steam vents (particles later) |
| `NoticeBoard_N/E/S/W`, `Spire_SealedGate` (`sealed`), `ShuttlePad_Ashfall`, `View_ObservationLounge` | Misc |

## Collections: chunks for streaming

`Outpost42_City` holds one collection per district:

- the nine districts: `O42_ArrivalDocks`, `O42_GrandConcourse`, `O42_CommerceRing`, `O42_AcademyWing`,
  `O42_LeisureDeck`, `O42_KesslerSpire`, `O42_Underdecks`, `O42_ResidentialRing` (with the Homestead Terraces),
  `O42_CivicQuarter`;
- plus `O42_RingPromenade` (with the tram) and `O42_Boulevards`.

Each district collection has four parts:

- `_Arch`: shells, floors, walls, roofs, glass; collides;
- `_Dress`: pack props and signs; `_NoCol`;
- `_Lights`: `Light_O42_*` lamps;
- `_Markers`.

Besides them, `O42_Views` holds the scenery outside, and `O42_RenderOnly` the review-render backdrop (not for the
game).

Naming follows the station's:

- `_NoCol` objects never collide;
- the `o42_roof` property marks ceilings and roofs (the map hides them);
- glass casts no shadow.

## Assets

**Pack pieces** (`tools/blender/o42_lib.py` `pack()`):

- These are POLYGON Sci-Fi Worlds models, mostly from the Outpost-42 set reserved in `docs/SCIFI_WORLDS_ASSETS.md`:
  doors, portals, corporate walls / gate / barracks / control tower / comms tower, research tower, monitor tower,
  billboards, lights, vending machines, sofas, benches, chairs, tables, beds, lockers, projection table, hydroponic
  planters, trees and alien plants, crates, greebles, the drop ship, hull blocks, the hover craft.
- They are converted **clean**:
  - each face keeps the pack's own swatch colour, sampled from its atlas into a colour attribute `Col`;
  - their emissive faces glow our cyan (cool) or amber (warm);
  - no Ashfall recolouring or weathering;
  - no pack texture enters the repo: the colours live in the mesh.
- The Underdecks use `pack(name, grime=True)` (`O42G_*`): darker, browner, dirtier.
- The raw pack stays in `assets/packs/synty/` (git-ignored).
- 99 models are converted, with one shared mesh per model.

**Our own pieces:** the low-poly flat-shaded architecture the pack has no kit for:

- the Concourse drum, dome and Orrery;
- the vaults and gallery decks;
- the ring and its window walls;
- the tram (track, platforms, cars);
- the hangar, the Spire tower and its dome;
- the arcade cabinets, chess and card tables, the bar, the targets;
- the Underdecks' pipes and steam.

All of these use the `O42_*` palette in `o42_lib.py`.

**Ships:** the courier and the hauler come from `assets/models/ships` (the title screen's).

**Lighting:** warm city light (3000 K-ish point lights, `Light_O42_*`), amber and cyan emissive strips, cool tram and
customs light, dim amber in the Underdecks.

## Performance notes (for stage 2)

- **Triangles:** about 1.35M in the whole city, views included.
  - Most of them are shared pack meshes repeated: drop ships 78k, benches 87k, sofas 46k, doors 112k, planters 61k.
  - Each chunk is a few hundred thousand triangles at most.
- **Before import, plan to:**
  - turn repeated props into MultiMeshes;
  - give doors and small props the station's size-based visibility ranges (PerfManager);
  - swap the hover craft and drop ships for lighter LODs;
  - stream the four outer modules and the Underdecks by chunk.
- **Lights:** about 190 `Light_O42_*` lamps. They need PerfManager's light budget and shadows only near the player,
  as at Ashfall.

## Stage 1b: density, detail and the space feel

- **The inner districts are city streets** (`tools/blender/outpost42_city_blocks.py`). Each quadrant has the same
  street plan, so the gates and the walk flow are unchanged:
  - arc streets at r 120, r 183 (the main street, joining both spoke gates) and r 245;
  - radial streets at the middle (ring gate to Concourse) and ±22°.
- **The blocks between the streets:**
  - multi-storey buildings: lit window facades, shopfronts with lit interiors or walk-in open shops, awnings,
    balconies, roof clutter and holo-billboards;
  - alleys, skybridges over the main street;
  - plazas holding the landmarks:
    - **Commerce:** the named shops on Market Street, the Bazaar, the Artisans' Court, Exchange Plaza.
    - **Academy:** the Quad, the barracks yard, the Medical Institute, the range, the guild halls.
    - **Civic:** Council Plaza with Security HQ, the Med Bay, Embassy Hall, Council Hall.
    - **Residential:** apartment blocks, Hearthside Park.
- **The Arrival Docks** (`outpost42_city_docks.py`):
  - **Open to space:** the hangar's whole north side is open behind a blue shield (`Shield_Docks`).
  - **Bays:** Bay 1 holds a freighter, Bay 2 a drop ship, the pad the Ashfall shuttle.
  - **Fill:** containers, two overhead cranes (`Crane_n`), loading gantries, fuel lines, catwalks, control booths
    with live screens, bay and lane markings.
  - **Moved:** the terminal is now south-west, the ceremony stage south-east.
- **The space feel** (`outpost42_city_extras.py`):
  - bulkhead frames with airlock / gravity / atmosphere panels at every gate;
  - ring viewport frames;
  - **glass viewing ledges** along the ring windows and the lounge glass, and **the Concourse oculus** round the
    Orrery, all looking straight down at Ashfall (the city's underside has an open core);
  - Underdecks portholes;
  - planet-glow and starlight lights (`Light_O42_PlanetGlow`, `Light_O42_Starlight`).
- **Our own textures** (`tools/outpost42_textures.py` → `assets/models/zones/outpost42/`): deck plating, hull panels,
  three window facades, and a 49-cell screen atlas (`screens.json`). Every screen shows content.

## Stage 1c: the neon pass (`outpost42_city_neon.py`)

Cyberpunk under perpetual station night: rich corporate top, sleazy neon underbelly.

- **Corporate top:** the Spire and the Civic Quarter are cold and clean.
  - Ice-tinted facades (`FacadeIce`) and icy light.
  - Three giant rotating Kessler holo-logos round the Spire, and Kessler / Outpost-42 logos over Council Plaza.
  - Ice light beams up the tower.
  - Security drones (`Drone_*`).
- **Commerce:** dense neon.
  - Every building gets signs, blade signs, stacked signs and neon tubes.
  - Giant holo-ads drift over Market Street, and cables with lanterns are strung across it.
  - Six street-food stalls (`NPC_StreetVendor_n`, `Steam_*`), vending machines, puddles.
- **Leisure:** nightlife.
  - Event Horizon and Gambit Lounge neon, club spots.
  - The arboretum glows: bioluminescent pods, a lit pond.
- **Underdecks:** flickering broken neon (`O42_NeonFlicker*`) and red / purple light.
- **Residential:** coloured window light (`FacadeC`) and small neon at the shops.
- **Docks:** big ARRIVALS and OUTPOST-42 neon, drones.
- **Boulevards, ring, Concourse:** neon over the shopfronts and drifting holo-ads.
- **Everywhere:**
  - glossy floors;
  - the light rig re-tinted for night;
  - haze: `FogVolume_<District>` markers (extents, density, albedo) for Godot fog volumes. The review renders use
    render-only volumes instead.
- **Textures:** neon atlases `T_O42_Neon.png` (34 signs and the two logos) and `T_O42_NeonV.png` (12 blade signs).
  Every name is Outpost-42's own.
- **Animate-ready:**

| what | how Godot drives it |
|---|---|
| `O42_NeonFlicker*` materials | flicker |
| `O42_HoloAd` material | scroll |
| `O42_HoloLogo` material | pulse |
| Holograms and drones | separate objects with `o42_anim` = rotate / scroll / hover |

The materials carry `o42_anim` as a property.

- **Triangles:** about 1.69M with the views; neon is quads, so the whole neon pass added about 48k.

## Stage 1d: the pack's architecture

**The .blend is now FROZEN as the hand-editable source** (`tools/blender/README.md`).

### Pack pieces used

- **Floors:**
  - **Tiles:** the city's decks are paved with the pack's `Bld_Platform_Large` tiles: 2,065 placed, the 6-face
    variants. Tile size by area:

| area | tile |
|---|---|
| boulevards | 12 m |
| arcades | 8 m |
| Concourse, ring | 10 m, in rings that follow the curve |
| quadrants, hangar, Leisure Deck, Homestead Terraces | 10 m |
| customs, Spire forecourt | 5 m |
| round the Spire | `Platform_Large_12` (20 m panels) |

  - **Base deck:** our textured deck stays under the tiles, so curved edges show it as a kerb. The tiles skip
    buildings, plazas, stairwells, hatches, pads and glass.
  - **Pads:** the shuttle pad is `Corp_LandingPad_02`, raised, with its ramp toward customs. The bays are 32 m octagon
    panels (`Platform_Large_12` × 1.6).
  - **Scale fix:** the `FIX_SCALE` entries correct the pads and big pods that the importer's centimetre rule had shrunk
    100× (24–96 m pieces).
- **Buildings:** 28 street lots are pack pods (39 modules), mixed with the custom facade buildings. Street layout and
  walk flow are unchanged.
  - **Residential:** `Pod_Hab_Large_01/02` and `Hab_Small_03`, stacked up to two high, turned on alternate levels.
  - **Commerce:** `Pod_Hub` and `Pod_Research_02/04/08`, with hubs on their roofs.
  - **Civic:** research pods, plus `Pod_Research_07` as the Hall of Records.
  - **Neon:** the neon pass dresses the pods like any other building.
- **Underdecks:** the Backwash passage and the four secret ways are pod-corridor chains (grimy variants: `Square` and
  `Round` sections with connectors). The module mouths have `Pod_Air_Lock_01` pairs (`Airlock_<k>_<n>` markers). The
  module necks stay wide for walk flow.
- **Lifts:**
  - Concourse: `Elevator_Double_01` at each level.
  - Tram stations: `Elevator_Single_01`.
  - Freight lift: `Elevator_Hover_Double_02`.
- **Railings, bridges, columns:**
  - **Railings:** every railing is `Bld_Railing_01` (787 sections) with `Railing_Pillar_01` posts.
  - **Skybridges:** the `Bld_Bridge_01` deck with `Bridge_Rail_01`.
  - **Docks catwalks and boarding arms:** `Bridge_01` sections.
  - **Colonnades:** `Bld_Column_02` for the Academy Quad, Embassy Hall and Council Hall.
- **Corporate and industrial pieces:**
  - **The Spire's sanctum:** `Corp_Wall_03` sections, `Wall_Tower_Corner` / `Wall_Tower`, generator, radar,
    containment.
  - **Security HQ:** corner towers, generator, radar.
  - **The Docks:** `Door_Garage_02` bay doors, `Corp_Loading_Bay_01`, containment, generator.
  - **`Bld_Overhang_01`:** it's a pod tower with a bridge arm, not a canopy, so it stands at the ends of the outer
    docking arms.
- **Furnishings:**
  - `Prop_Monitor_05` / `_01` in the control booths, at customs and at the terminal gates.
  - `Prop_Bed_Single_01` in the Medical Institute's and the Med Bay's new open wards.
  - `Prop_Cash_Register_01` at shop counters.
  - Lamps: `Bld_Light_01/02/06/13` on the streets, `Bld_Light_04` under the Concourse gallery.
  - `Prop_Sign_02` wayfinding posts with the city map on them (`Wayfinding_*`).
  - `Prop_Symbol` plates by the named shops and guild halls.
  - The SynKyng brand set is not used.

### Budget

- **Total:** 1,586,244 triangles, every instance counted (`tools/blender/outpost42_audit.py`).
- **Before:** 1.69M before this pass, whose count missed nothing; a mid-pass count of 1.64M had missed the
  instancers.
- **Where the savings came from:**
  - sign lettering flattened and coarsened (`text_mesh`: resolution 2, no extrusion): about 300k;
  - drop ships 8 → 2 (distant traffic is now hull blocks);
  - lighter variants of the heavy repeats (planters, billboards, silos, vending machines, doors);
  - fewer containers, sofas and hovercraft.
- **Instancing:** floor tiles, railings and gallery lamps are geometry-node instancers (glTF GPU instancing → Godot
  MultiMesh).
- **Pack share:** 91% of placements and 86% of triangles are now pack models: 154 models, 4,571 placements.
- **Still custom:** shells, walls, vaults, the dome, the ring, the tram, the Spire tower, the custom facade
  buildings, and our textures, neon and screens.

## Rebuild / renders

```
python tools/outpost42_textures.py                                                      (our textures: decks, facades, screens, neon)
blender -b --factory-startup --python tools/blender/outpost42_city_build.py -- --force   (regenerates the .blend: check git diff for hand edits first)
blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_city_render.py -- 01_ 02_   (2-3 shots per run: memory)
```

The render opens the .blend, adds its cameras and map labels, and never saves.

## Stage 2: the city in the game

The city is a zone of its own in the game scene (`scripts/world/outpost42_city.gd`, class `Outpost42City`), loaded at
`ORIGIN` (−6000, 0, 6000) when the shuttle brings the player up and freed when they fly home. While you're inside, the
Ashen Reaches (terrain, station, zone, ash) are hidden, and the city's sky goes on: space, Ashfall 7 km below, and a
cool station key light. The day/night clock keeps running behind it.

### From the .blend to the game

```
blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_export.py     (chunks, library, markers)
(force a reimport: delete .godot/imported/<chunk>.glb-*.md5, touch the GLBs)
godot --headless --path . --import                                                          (scenes/outpost42/o42_import.gd)
godot --headless --path . -s res://tools/bake_o42_nav.gd                                    (nav.res, routes.json)
python tools/o42_people.py                                                                  (only if the NPC markers or the tables change)
godot --headless --path . -s res://tools/verify_outpost42.gd
godot --path . --resolution 1920x1080 -s res://tools/verify_performance.gd -- city          (the city part alone)
godot --path . --resolution 1920x1080 -s res://tools/o42_shots.gd                            (assets/renders/outpost42/ingame/)
```

**`outpost42_export.py` writes `assets/models/zones/outpost42/city/`:**

- **Chunk GLBs:** one per district, from its `Arch` + `Dress` + `Lights` collections.
  - The Ring Promenade's and the boulevards' dressing is split into four sectors (N / E / S / W).
  - Their shells (`*_Arch`), the Concourse and the views are always loaded.
  - The ships the game flies itself (`Traffic_*`, the inbound / outbound couriers, the docked Ashfall shuttle) are left
    out.
- **`lib.glb`:** every mesh placed three or more times, once, plus the geometry-node instancers' sources.
- **`instances.json`:** the placements of the library meshes, per chunk. Godot draws them as one MultiMesh per mesh per
  chunk. `col` placements get collision; the floor tiles, `_NoCol` pieces and doors don't.
- **`markers.json`:** every empty, in Godot coordinates, with its custom properties.
- **`tram.glb`:** the three maglev cars.
- **`city.json`:** the chunk list, with each chunk's occupied 20 m cells, which drive streaming. The quadrants' boxes
  all reach the Concourse's middle, so a box can't decide what's near.

**`scenes/outpost42/o42_import.gd`** handles each chunk on import:

- **Collision:** trimesh for the floors, shells and pack building pieces (corridors are walked through); convex for
  small props. None for see-through or decorative meshes, doors, the views, the library or the tram.
- **Draw ranges:** by size.
- **Lights:** Blender watts brought to Godot energies, faded with distance, no shadows. The city lets the nearest four
  cast them.

**`scripts/world/o42_materials.gd`** swaps each `O42_<name>` material, by name, for a shared game material:

- the palette (mirroring `o42_lib.PALETTE`);
- the pack pieces' vertex colours (`assets/shaders/o42_vc.gdshader`; the exporter makes `Col` the active colour
  attribute, or glTF drops it);
- neon that flickers or pulses (`o42_neon.gdshader`);
- holo-ads and screens with rolling scanlines (`o42_holo.gdshader`);
- glass, water, steam and the force field.

### Streaming and performance

- **Streaming:** a chunk loads in the background when the player is within `LOAD_DIST` (70 m) of one of its cells, and
  goes past `UNLOAD_DIST` (110 m). `LOAD_DIST_BY` overrides this: the Spire, the city's landmark, loads from 520 m, the
  Docks from 140 m.
- **Threads:** a chunk is built on a worker thread (instanced, its materials, its MultiMeshes, their collision), so
  adding it to the tree is all the main thread does. The library's collision shapes are made up front.
- **Floor tiles:** the pack's floor tiles (`Bld_Platform_Large_*`) wear our deck texture in world space
  (`O42Materials.tile_material`, triplanar).
- **People:** each chunk's people come and go with it.
- **Shadows:** at most `SHADOW_BUDGET` (4) lights cast shadows: the nearest ones.
- **Fog:** each `FogVolume_<District>` marker becomes a real `FogVolume` (volumetric fog).
- **Measuring:** `tools/verify_performance.gd` walks a route through the city: the Docks, Arrival Way, the Concourse,
  Meridian Avenue, a Commerce street, the Ring, the Arboretum, the Event Horizon and the Observation Lounge. It fails
  under a 60 fps average or 40 fps 1% lows, or on streaming hitches.

### Travel

- **Up:** handing **Up the Well** in to Milo launches the shuttle (`scripts/world/shuttle_flight.gd`):
  - a short flight in its own world: the title screen's station (`OrbitView`), Ashfall's haze below, captions;
  - music from the `up_the_well` slot (`assets/audio/music/up_the_well.mp3`), if the file is there;
  - the city loads behind it, and the player steps out at `Spawn_Arrival`.
  - After that, the terminal at Ashfall's pad (`ShuttleTerminal`, "ashfall") flies you up any time.
- **Home:** the terminal on the Docks pad (`ShuttleTerminal`, "docks") or the Ship Terminal Attendant. The flight goes
  down into the haze and sets you on Ashfall's landing pad.
- **Recall Beacon:** an item (`scripts/world/recall_beacon.gd`) Director Voss gives you at the ceremony.
  - Use it from the bags: a 10 s channel, a 15 min cooldown, and it's never used up.
  - It's keyed by an innkeeper: Concierge Adaeze Okoro on the Concourse, or Tamsin at Ashfall (the default).

### Arrival: the ceremony

**A Hero's Welcome** (`data/quests.json`) is taken when Up the Well is handed in. On the Docks
(`scripts/world/o42_ceremony.gd`):

- an audience sits on the ceremony benches, a crowd stands round the stage, and the Councillor and Kessler's envoy flank
  Director Halvard Voss at the podium;
- stepping onto the honoree's spot starts the speeches, with subtitles, Say lines and two rounds of applause (the crowd
  cheers; `Synth.applause`);
- Voss thanks you for Ashfall, and Envoy Marrow presses a little too hard about what you found below;
- the Recall Beacon, then the quest hands itself in and the city is yours.

### People (`scripts/world/o42_people.gd`, `o42_walker.gd`)

- **Named NPCs:** every `[O42_*]` section of `data/npc_roster.cfg`, written by `tools/o42_people.py` from the `NPC_*`
  markers. That script also writes their dialogue (`data/npc_dialogue.json`), the city's shops (`data/vendors.json`)
  and the masters (`data/talents.json` / `data/professions.json` `master_trainer`).
  - The class trainers teach every rank; Ashfall's stop at level 20 (`TrainerWindow.ASHFALL_CAP`).
  - The profession masters also teach Expert (cap 225).
  - Vendors stock gear for levels 12–20, supplies, food, and drinks at the Event Horizon.
- **Looks:** built from each section's `look_*` keys: a face from `look_seed`, a POLYGON Sci-Fi Worlds outfit family
  (trooper for Outpost Security, envoy for officials, vacsuit for the docks...), and colours.
- **Unreachable markers:** `tools/bake_o42_nav.gd` checks every NPC can be walked up to and talked to.
  - Those it can't reach stand at the nearest reachable spot (`routes.json` `npc_spots`): the dock controllers' raised
    booths, and the Embassy hall whose door is a solid model.
  - The bake also records each NPC's talk point (`npc_talk`).
- **Crowds:** walkers on routes baked offline over the navmesh (`routes.json`). Each sits on benches, sofas and bar
  stools (taking the seat), browses stalls, plays the arcade cabinets, and looks through telescopes. Some seats are
  simply occupied.
- **Security:** walks its beats (the spokes, the ring) in corporate uniform.
- **Performance:** walkers have no physics and run no navigation queries; their animation is throttled by distance.
  Named NPCs sleep beyond 45 m.

### Places (`scripts/world/o42_places.gd`)

- **Lifts:** every `Elevator_*`, a panel per level. The tram platforms, the Concourse galleries and the Underdecks'
  freight lift work this way.
- **Seats:** every `Sit_*` is a `Sittable` you can sit on anywhere.
- **Discoveries:** every `Discovery_*` (`O42_*` keys in `data/secrets.json`). They're kept off the Reaches' map.
- **Fishing:** the Arboretum pond is a `FishingSpot`, pool `arboretum_pond`. Its own catches in `data/fishing.json`
  carry `"pool": "arboretum_pond"`.
- **Secrets:** the hidden passages `Secret_n` → `Secret_n_Exit` (the Event Horizon's hatch, the Pipeway's loose panel,
  the west ladder), the smugglers' vault door, and seven stashes (`Cache_n`: `Secrets.open_cache(n, "o42cache")`).
- **Placeholders and toys:**
  - chess tables: sit down and play (docs/CHESS.md);
  - arcade cabinets, telescopes and notice boards.
- **Barriers:**
  - the hangar mouth's force field is an invisible wall;
  - the Kessler Spire's gate is sealed: an invisible wall, a plaque, Kessler's guards and receptionist.

### Atmosphere

- **The maglev** (`scripts/world/o42_tram.gd`): three trains circle the ring, dwelling 8 s at each of the 8 stations.
  - Each platform has a terminal: pick a stop, ride it seated (`TestPlayer3D.seat_locked`), and get set down on the
    destination's platform.
  - Lifts join the platforms to the promenade.
- **Ships** (`o42_traffic.gd`) fly the `ShipPath_*` lanes past the windows; the Ashfall shuttle sits on its pad.
- **Neon and holo-ads:** the neon flickers and pulses, and the holo-ads scroll in their shaders. Holo logos and drones
  turn and hover (`o42_anim`), and the docks' cranes run on their rails.
- **Sanctuary:** no hostile ability and no auto-attack anywhere in the city (`Outpost42City.in_sanctuary`).
- **Sound** (`o42_audio.gd`) uses the ambient slots in `assets/audio/ambient/README.md`: crowd, hum, announcements,
  tram, bar music and the Underdecks. Until the files come, `Synth` makes a murmur and a hum.

## Compact pass

The stage-1 layout was far too big: 1.3 km end to end, about 3½ minutes at a run, with wide empty floors.
`tools/blender/outpost42_compact.py` pulled it in once, on the hand-edited .blend (`scene["o42_compact"]` stops a second
run). Every district, landmark, shop, NPC spot, secret and view is kept. **The layout tables above give the old
(stage 1) numbers.**

- **The warp:** a planar map W (heights untouched):
  - the Grand Concourse at 80% (r 72 → 58: it stays grand);
  - the quadrants and spokes radially: the building lots at 30%, the arc streets at 55% (12–14 m streets → 6.5–8 m);
  - the ring at half its width (r 290–320 → 136–151; the tram's track with it);
  - the outer modules pulled in to the ring and compressed: the Docks and the Leisure Deck to 34% along their axis, the
    Spire and Homestead to 47%, all four to 47% across.
- **The result:** north to south, about 490 m: the Docks' shield to the lounge glass, about 80–90 s at a run.
- **How each kind of thing moved:**
  - our architecture (walls, floors, vaults, buildings) follows W vertex by vertex, so buildings became tall, narrow
    towers. Its small loose parts (counters, kiosks, sign plates, screens, neon: 6 m and under) move whole, at their
    size;
  - pack props, doors, lamps and trees move whole; big pack pieces over 9 m are squeezed in xy;
  - markers, lights and ships move too; discovery radii, fog extents, the shield's width and the cranes' rails are
    scaled to match;
  - the pack floor tiles are gone. The floors' deck UVs are re-mapped in metres.
- **Density:** the four quadrants' arc streets now carry skybridges, sagging cables, hanging neon (both faces) and
  street clutter along their edges: vending machines, crates, planters, lamps.
- **Stairs:** the spokes' gallery stairs and the tram platforms' stairs are steep now. The lifts serve the tram
  platforms and the Underdecks.
- **The tram:** still all eight stations, as a short scenic loop.
- **NPCs off their markers:** the bake stands NPCs whose marker can't be reached nearby (`npc_spots`): the dock
  controllers' raised booths, the ceremony speaker's podium edge, one Residential guard.
- **Passages:** they land you on the nearest floor at their end (`O42Places.landing`).
- **Streaming distances:** shrunk with the city: `LOAD_DIST` 45 m, `UNLOAD_DIST` 75 m.
- **Labels:** the minimap and the map read "Outpost-42 · <district>" (`Outpost42City.district_at`).

Shots: `godot --path . --resolution 1920x1080 -s res://tools/o42_shots.gd -- arrival commerce concourse bar --game --out compact`
use the player's own camera (`assets/renders/outpost42/compact/`; `overview` is the top-down view).

## Not yet

- Kassius at the Event Horizon (his marker is reserved).
- The bank, auction house and mail.
- Housing.
- The embassies.
- The Spire's interior and its story.

## Compact polish

- **Facades:** `tools/blender/outpost42_polish.py` re-UVs the 586 warped `O42_Facade*` quads so one window bay keeps its
  proportions (bay = storey × 12/14.4), and `O42Materials.FACADE_GLOW` 0.55 tones the lit windows down.
- **Stairs:** the warped spoke-gallery, tram-platform, Underdecks, secret, Docks catwalk and stage flights are replaced
  by `O42Fix_Stairs_*` flights at rise 0.30 / tread 0.45 (walkable: player step 0.35, nav climb 0.5). The lifts stay.
- **Reachability:** the Docks control booths are rebuilt (`O42Fix_Booth_±1`, 7.5 × 6 m, a door and a 23 m stair from
  the hangar floor); NPC_Guard_Residential_1 stands on the street. The nav bake moves no NPC off its marker.
  The script is staged by scene flags (`o42_polish`, `o42_polish2`, `o42_polish3`, `o42_booths` = BOOTHS_VERSION).
- **Concourse performance:** the import adds an `OccluderInstance3D` (ArrayOccluder3D) of each chunk's buildings,
  shells and roofs, skipping glass and neon. Inside the drum, the quadrant districts behind it (BEHIND_DRUM) don't
  stream in, and only one district enters the tree per frame. Named NPCs and a pool of 56 walkers are built while the
  city prepares (behind the flight or the loading screen) and are parked or activated, never spawned mid-walk.
  verify_performance checks the Grand Concourse's 1% low (at least 45).
- Shots: `assets/renders/outpost42/polish_before/` and `polish_after/` (facade, stairs, concourse).

## Colour and stairs

**Colour.** The city looked plain grey because `o42_lib.pack()` baked every POLYGON Sci-Fi Worlds face to one colour
sampled from the atlas and dropped the UVs, which lost every panel, stripe and decal.
- **UVs back:** `tools/blender/outpost42_uv_restore.py` re-imports each piece's FBX and writes its UVs back onto the
  frozen .blend (176 meshes, all matched). `pack()` keeps them from now on.
- **Atlas:** `assets/models/zones/outpost42/atlas/T_O42_PackAtlas.png` is the pack's 12 colour variants (01–04 A/B/C) at
  2048, imported as a 4 × 3 texture array. `o42_vc.gdshader` samples it and keeps the old per-face colour for surfaces
  without UVs.
- **District looks:** `O42Materials.LOOKS` gives each district its pack variant, a tint and grime, a hull tint, a paint
  stripe colour (hazard chevrons in the Docks and Underdecks), lit window-slot colour and the facades' glow tint.
  `O42Materials.dress()` sets these as per-instance shader parameters on each chunk as it streams in, so the materials
  stay shared.
- **Hull walls:** `o42_hull.gdshader` adds a paint stripe and trim every 9.6 m on outside walls, plus rows of lit window
  slots on building walls (`windows` 0 on Hull / White: pillars and trim).
- **Facades:** `o42_facade.gdshader` glows in the district's tint.
- **HUD:** the minimap's location plate shrinks its font (19 down to 11) until "Outpost-42 · <district>" fits whole.

**Stairs.** `tools/blender/outpost42_stairs.py` replays from the committed .blend (after `outpost42_uv_restore.py`) and
ends by writing `city/stairs.json`.
- **Flights:** every flight is rebuilt with visible 0.18–0.19 m steps (`*_Steps_NoCol`) over an invisible ramp
  (`*_StairRamp_*_ColOnly`). Godot's importer turns `_ColOnly` into a static body with no mesh, so players and NPCs
  glide up. Handrails keep their collision.
- **Overhead (2.5 m headroom):** the pass cuts stairwells through gallery decks and shells over the spoke and Underdecks
  flights, with guard rails round each opening on the floor above. Signs, holo ads and sign plates in the way are moved
  aside, and instanced railings and posts across a landing are removed.
- **Lips:** anything standing proud of the ramp is cut. The Concourse's glass balustrade crossed the top of each grand
  staircase; the old booth step was also left behind.
- **Side landings:** the Docks catwalk flights arrive beside their catwalk, so each gets a gap in its handrail and a
  grate bridge.
- **Dropped flights:** the two secret ladders, which rose into the street deck (the hatches carry you), and the old
  catwalk→booth flights.
- **Concourse:** the four grand staircases are rebuilt too.

**Signs.** `tools/blender/outpost42_signs.py` runs after the stairs. Neon signs and holo logos covered within 1.2 m (sunk
into pillars or side walls, e.g. RETRO DINER) are nudged off the wall, slid along it, or shrunk until whole.

**Ashfall Station.** `tools/blender/station_stair_clear.py` turns the East gate's sandbags along the stair instead of
across its foot.

**Check.** `tools/verify_stairs.gd` walks every flight in the station, the Reaches and the city, up and down. It uses a
body the player's shape with the player's 0.35 m step-up, which is allowed only in the first and last 0.8 m; on the
flight itself a step-up is a fail. It also checks 2.5 m headroom over the flight and its landing, and that no prop
stands in the walking space. It loads every chunk within 40 m of a flight first.
`STAIRS_TRACE=<name>[,<name>]` traces walks; `STAIRS_ONLY=station` skips the city.

**Rebuild chain.**
1. `git checkout` the .blend.
2. `outpost42_uv_restore.py`
3. `outpost42_stairs.py`
4. `outpost42_signs.py`
5. Export, force a reimport, then `bake_o42_nav.gd`.
6. `verify_stairs.gd`, `verify_outpost42.gd`, `verify_performance.gd -- city`.

Shots are in `assets/renders/outpost42/color_stairs/before|after/`.

## Shrink pass

The compact city still took 80–90 s to cross at a run. `tools/blender/outpost42_shrink.py` pulled it in about 20 % more,
once, on the committed .blend (`scene["o42_shrink"]` stops a second run). **The compact pass's numbers above are the old
ones.**

- **The result:** the walk on the navmesh from the arrival to the Observation Lounge is 375 m (it was 486), about 61–69 s
  at a run. The ring's outer edge is at r 122 (151); the arrival marker at z −151 (−196).
- **The map** (`o42_shrink_map.py`): S2 squeezes the Concourse, the ring and the streets more than the lots, and pulls
  the outer modules in and shortens them, blended into the radial map over 6 m so there is no seam. On top of S2, four
  per-axis stretches (along x, y and both diagonals) undo the squeeze round every **anchor**: a doorway or narrow way
  the compact navmesh runs through (`o42_shrink_anchors.py` finds them; `o42_shrink_anchors.json`). Round an anchor,
  the map is rigid along the opening, so doors, gates, booths and alleys keep their width. Composed one axis at a time,
  the map has no folds (its smallest Jacobian is 0.12).
- **What stays full size:** doors, stairs, counters, seats, kiosks, sign plates and every pack prop and character move
  whole. A loose part next to an anchor moves with the opening's own displacement (`_rigid_shift`), not its centre's,
  so two counters either side of a 1.8 m door keep it 1.8 m. Flat parts and thin upright panels follow the walls per
  vertex instead (moved whole, a jamb's bottom cap lay across its doorway, and the ring gates' wall panels stuck
  0.9 m into them).
- **Facades:** re-UV'd as in the polish, so the windows keep their proportions. Faces the map would turn over are
  triangulated and subdivided until none do (`unfold_faces`).
- **By hand:** `ADJUST` moves Residential_Pod_001_0 1 m clear of a Concourse pillar; `MARKER_ADJUST` moves
  Secret_2_Exit off the pod above it.
- **Stairs:** `outpost42_stairs.py` reads the shrink and rebuilds every flight at full size. A flight's width comes
  from the squeeze alone (`W_plain`), not from a doorway's stretch at its foot. The Docks' control booths are reached
  by a switchback on the hangar floor (`Docks_BoothStair_±1` and `_Upper`, with a turn landing), not by the catwalk.
  The catwalk flights sit 0.35 m clear of the deck edge beside them.
- **Navmesh:** 0.15 m cells. Path checks use `query_path` with `path_search_max_polygons = 0`; `map_get_path`'s
  default limit of 4096 polygons reports long paths at that cell size as unreachable.
- **Streaming:** unchanged. Distances are measured to chunk bounds, which shrank with the city.
- **Rebuild chain:** `git checkout` the .blend, then `outpost42_shrink.py`, `outpost42_stairs.py`,
  `outpost42_signs.py`, then export, force a reimport and `bake_o42_nav.gd`.
  The bake must report 0 "can't be walked" and 0 unreachable.
- **Tests:** `verify_performance` (the city averages 144 fps, with 1 % lows of 125 fps), `verify_outpost42`,
  `verify_stairs`. The tests and `o42_shots.gd` use the shrunk coordinates.
- **Shots:** `assets/renders/outpost42/audit/shrink/`.

## World integrity

`tools/verify_world_integrity.gd` checks a world for holes and loose props. Run it with
`godot --headless --path . -s res://tools/verify_world_integrity.gd -- city ashfall reaches`.
Add `--step N` to change the grid spacing. Add `AUDIT_PROBE="x,y,z>x,y,z;..."` to print every hit along the rays you give it.

It drops rays on a grid across the walkable ground and checks for:

- holes and cracks in floors (`FLOOR_HOLE`);
- views out into the void (`VOID_VIEW`) and open edges with nothing below (`FALL_VOID`);
- navmesh missing from open floor (`NAV_HOLE`);
- floating, sunk or in-wall props (`PROP_FLOAT`, `PROP_SUNK`, `PROP_IN_WALL`);
- stairs whose top or foot can't be reached from the arrival (`STAIR_NOWHERE`);
- doors that open onto a wall or a drop (`DOOR_NOWHERE`, `DOOR_DROP`).

Spots for each world go to `assets/renders/outpost42/audit/<world>_spots.json`. Before-shots and the baseline report are
in `audit/before/`; after-shots and the current report are in `audit/after/`.

- **Allowed by design:** `tools/world_integrity_allow.json` lists the exceptions, each with its reason:
  - the Docks booths built into the hangar wall;
  - garage doors set into the shell;
  - the radar on the security tower;
  - district doors in glass fronts;
  - the Arboretum presets;
  - the player-only Docks catwalk, which is too narrow for an NPC;
  - the spokes' closed shop-front doors.
- **How the audit reads the city:**
  - Instanced props: the audit gets their transforms from the city's instance table, because a headless
    MultiMesh returns none.
  - Doors: the "wall" ray starts at the door's face, not inside its own collision.
  - Sunk props: a prop only counts as sunk if a floor rises beside it. Props bedded in terrain outdoors don't count.
  - Floor rays: each one retries a few centimetres to the side, because a ray down a terrain triangle edge can slip
    through.
- **The settle pass** (`tools/blender/outpost42_settle.py`) runs after the signs pass, on the committed .blend. It:
  - pushes pack props and loose props out of walls (174 and 6). Palms in planters move with their planters.
    Ring_Palm_144 and 288 stayed in their ribs until the edges pass;
  - moves the GameRoom's 32 arcade cabinets together, about 7 m, off the Gambit Lounge's back wall;
  - lays grate plates across the gaps at the tops of 10 flights (Concourse_2 and 4, Docks_Stage, Tram_1–8);
  - lays 23 floor plates over the cracks listed in `tools/blender/o42_floor_cracks.json`. That list was frozen from
    the report taken before any patching. Openings wider than 1 m are reported as `HOLE` and not patched.
- **The edges pass** (`tools/blender/outpost42_edges.py`) runs after the settle pass. It can be rerun: it rebuilds its
  own `O42Fix_EdgeRailing_*` / `O42Fix_Backing_*` pieces, and its moves are keyed on scene flags. It:
  - **ceiling decks:** lays a dark deck 0.4 m over each district's ceiling lattice (`*_Ceiling`): Academy, Civic,
    Commerce, Residential, about 2,600 m² each. Looking up between the tiles now shows the deck, not the sky;
  - **backing panels:** reads the escaping view rays (`verify_world_integrity.gd -- city --voids` writes
    `assets/renders/outpost42/audit/city_void_rays.json`). Every ray it has seen is kept in
    `tools/blender/o42_void_rays.json`, so a ray that a panel has already closed still gets its panel on the next
    rebuild. For each ray:
    - rings of rays around it find the gap's rim;
    - where the rim is the building's skin (shell, glass, bulkheads, walls, ceiling), a panel in the rim's own
      material goes just behind it;
    - 314 panels in all;
  - **guard rails:** traces the walkable edges with a drop behind them (more than 1 m, or nothing), round the four
    real openings and the 40 `FALL_VOID` spots frozen in `tools/blender/o42_edge_spots.json`. Each unguarded run gets:
    - posts, a mid rail and a top rail, with a glass infill and collision;
    - a trim skirt down the edge's face;
    - Hazard yellow in the Docks and the ring, Bronze elsewhere;
    - 93 runs, 244 m;
    - small enclosed holes (up to 8 m²) are filled with floor instead of being railed;
    - the no-collision dressing is hidden while the edges are traced, because benches stand face to face on the floor;
  - **palms:** moves Ring_Palm_144 and 288, and 072, 216 and 336, each with its planter, out from the ring's inner
    window wall, where the ribs are, by 0.7–1.9 m;
  - **Commerce trees:** sets the 8 plaza trees into their planters' soil. They had stood on the rims, 0.4 m up.
- The settle pass's two "openings" on the Concourse ground floor, at (−30, 0.4, ±21), are solid floor. Its rays had
  met the fog volumes, so they are left alone.
- **Rebuild chain:** shrink, stairs, signs, settle, **edges**, then export, reimport and bake. Before the edges pass,
  run the audit with `--voids` so that it has the current escaping rays.
- **Result for the city:**
  - Failing spots went from 970 to 362.
  - `PROP_IN_WALL` went from 466 to 30, `PROP_SUNK` from 115 to 18, and `FLOOR_HOLE` from 31 to 0.
  - `STAIR_NOWHERE`: every flight's top and foot can now be reached; the only ones left are the catwalk ends, which
    the allow file covers.
  - Still open after the settle pass: `VOID_VIEW` 208, `FALL_VOID` 38, `NAV_HOLE` 54, and `PROP_FLOAT` 14.
- **Result after the edges pass:**
  - Failing spots: 142.
  - `VOID_VIEW`: 55 (from 208), with escaping rays down from 1,061 to 165. The rest look up beside the Kessler
    Spire, or out past the Underdecks rim, where no rim of skin frames the gap (signs or lamps stand in front of it).
    These are open vistas rather than seams.
  - `FALL_VOID`: 1 (from 38). It is the Underdecks edge at (−7, −11.6, 121).
  - `NAV_HOLE`: 31. `PROP_IN_WALL`: 35, mostly ring benches against the bulkheads, which is pre-existing.
  - No new findings compared with the report from before the pass.
  - The audit now loads the Views chunk on a layer of its own: view rays only. A window onto the outer ring or the
    planet sees the station, not the void.

## QOL pass

Every door is honest, and the city is easy to find your way round. Blender: `tools/blender/outpost42_qol.py`.
Game: `scripts/world/o42_doors.gd`, plus the map, tram, player and prompt changes listed below.

- **Doors audit:** every street front with a sign or a shop look (170) has exactly one role. The inventory, with each
  front's signs, role and vendor, is in `assets/models/zones/outpost42/city/fronts.json`. Each front also has a
  `Door_*` marker carrying its props.
  - **Interior (4):** the named venues, small furnished rooms you walk into with no loading screen:
    - The Event Horizon (the bar) and The Gambit Lounge (the city's arcade) on the Leisure Deck;
    - **The Retro Diner** (Commerce), built in a shop building's ground floor. It has a counter, stools, side-wall
      booths, a jukebox, a menu screen, and a cook, Dolores "Dot" Reyes, who sells food: Astro Burger, Comet Fries,
      Nebula Shake and Noodle Bowl;
    - **Starlight Karaoke** (Residential), with velvet walls, a stage with a lyrics screen and a mirror ball, booths
      facing the stage, and a host, Lux Marlowe, who sells drinks. `[F] Sing` on the stage picks a song; the lyrics
      run as notifications and you dance.
    - Each venue has a `Venue_<Key>` marker. A magenta name sign floats over each venue's entrance.
  - **Storefront (23):** every open shop. The shop's back wall (its glowing shelves) is pushed back about 1.1–1.4 m.
    The bay's sides are walled (`O42QOL_ShopBay_*`), and a shopkeeper stands between the shelves and the counter:
    `NPC_Shopkeeper_<n>`, or the five named shops' own vendors, moved there. Their stock is in `data/vendors.json`,
    set by the shop's kind (food, drink, goods, armour, tech). An amber name sign floats over each shop.
  - **Closed (143):**
    - Shop fronts get a rolled shutter, which the `o42_shutter.gdshader` slats, and a CLOSED neon.
    - Lobby and landmark doors get a lock plate and a PRIVATE / STAFF ONLY neon.
    - Each closed front is a locked door in the game (`O42LockedDoor`): `[F] Try the door (Closed)` says it's locked.
  - Street clutter moves out of every venue's and shop's doorway, and out from under the shutters. Each prop goes to
    the first spot clear of the buildings; if no spot is clear, it is taken away (4 were).
- **Backing panels:** the panels visible from the navmesh were checked with `tools/o42_panel_views.gd`.
  - Nearly all of them are the ceiling decks (y ≈ 28–31) or patches high on the dome.
  - The ones at eye level are floor or ceiling patches, or infills in the facade's or hull's own material.
  - None reads as a barricade, so none was replaced.
- **The Residential sector was cut off:** its streets were an island in the navmesh. The spoke gates had floor gaps
  down to the Underdecks shell, so 8 NPCs, the karaoke among them, could not be reached from the arrival.
  - The spoke gates' floor gaps are now bridged (`O42QOL_GateFloor_*`, at 11 gates).
  - Clutter is cleared from the gates.
  - The edges pass, rerun after this pass, backs the gaps that the newly reachable streets show.
- **Wayfinding:**
  - **Minimap and full map (M):** in the city, both draw a top-down render of it. The render is
    `assets/ui/maps/outpost42_map.png`, from `tools/blender/o42_city_map.py` and `tools/o42_map_tint.py`. Labelled
    icons mark the venues, shops, tram stops and directories (`MapMarkers.city_marks`). The full map adds a directory
    list (each venue with its district and nearest tram stop) and a legend.
  - **Directory kiosks:** one beside every tram station's lift (`Kiosk_*`, 8). `[F]` opens the full map with a
    pulsing "YOU ARE HERE".
  - **Name signs:** float over every venue's and shop's entrance.
- **Movement:**
  - Auto-run: R or Num Lock. Back, a seat or a conversation cancels it.
  - Sprint: Ctrl, ×1.6, in the sanctuary.
  - The maglev's map: boarding a train or using a station terminal opens the ring of stops (`TramMap` in `o42_tram.gd`).
    It shows the trains, the venues near each stop and "you are here". Click a stop to ride there, or to change
    destination while riding.
- **Prompts:** `Interaction` shows one HUD prompt, `[F] <what>`, for the focused usable thing, and hides every other
  hint label. The text comes from `interact_prompt()`, then the thing's own hint, then "Talk to X (shop)". The
  prompts cover doors, seats, vendors, chess tables, arcade cabinets (`[F] Play <game>`), fishing spots, lifts,
  kiosks, the stage and tram terminals.
- **Verify:** `tools/verify_outpost42.gd` step "QOL" checks that:
  - every Door marker has one of the three roles, and they match `fronts.json`;
  - the four named venues are interiors;
  - every interior's floor can be reached from the arrival on the navmesh, through its door;
  - every storefront's shopkeeper stands at its counter and sells;
  - a locked door stands at each closed front, with its prompt and message;
  - the signs, the map icons and the kiosks are all there;
  - auto-run, sprint and the maglev's map work.
- **Counter staff** (shopkeepers, the cook, the host, the bartender) are talked to across their counters, from the
  customers' side (`bake_o42_nav.gd` `COUNTER`).
- **Shots:** `godot --path . --resolution 1920x1080 -s res://tools/o42_qol_shots.gd` writes to
  `assets/renders/outpost42/qol/`. They show each new interior and its front, the two Leisure Deck venues' fronts, a
  storefront, a closed front, a kiosk, the full map, the minimap and the maglev's map.
- **Rebuild chain:** shrink, stairs, signs, settle, edges, **QOL**. Then dump the void rays
  (`verify_world_integrity.gd -- city --voids`), run **edges** again, export, reimport, bake the navmesh, and run
  `python tools/o42_people.py`. The QOL pass runs once per .blend; to rerun it, start from the .blend before it
  (commit 78b63e22).
- **Audit after the pass:**
  - The city has 152 failing spots, against 142 at HEAD before the pass.
  - The difference is 12 `VOID_VIEW`s: 11 in the Residential sector and 1 in Commerce. They are old gaps that the
    audit could not reach before, because the Residential sector was cut off. Rays cast in Blender escape the same
    way before and after the pass.
  - Every prop the pass had pushed into a wall or a shutter is clear.

## Visual sweep and pop-in

`tools/visual_sweep.gd` looks at a world the way a player does. It walks the game's own third-person camera, at its
normal zoom, across every walkable spot and shoots each one. It works for any of the three worlds:
`godot --path . --resolution 1600x900 -s res://tools/visual_sweep.gd -- <city|ashfall|reaches>`.

- **Spots:**
  - The navmesh on a 12 m grid, one spot per cell and level (decks, galleries, stairs, the Underdecks, tram
    platforms), plus the middle of every venue.
  - Only ground reachable from the arrival counts. Lifts and passages are included.
  - At each spot it takes six views: north, east, south, west, up and down. The HUD is hidden.
- **What each view is measured for:**
  - The view is drawn a second time with the sky swapped for flat magenta, with fog and glow off.
  - A pixel that turns magenta is the void: sky or space. Every other pixel is a surface.
  - `dark` is the share of surface pixels drawn near-black. `void` is the share of sky. `lum` is the surfaces' mean
    brightness.
  - A view is flagged when `dark` > 12%, when `lum` < 0.07 (pitch dark), or when a level view is more than 40% void.
- **ID pass:** each flagged view is drawn once more with every mesh in a flat colour of its own. The dark pixels are
  counted back to the meshes they belong to. At the end of the run, the objects that make the dark are ranked, which
  points straight at what to fix.
- **Output:** written to `user://visual_sweep/<world>_<tag>/`:
  - a thumbnail of every view;
  - a full-size copy of every flagged view;
  - contact sheets, one row per spot, with flagged views framed red;
  - `index.json`.
- **Re-shooting the same spots:** use `--spots-from <tag>`. `--compare <a> <b>` writes before / after sheets of the
  spots flagged in run `a` to `assets/renders/visual_sweep/<world>/`.
- **Pop-in walk** (`--popin`): walks the spots as one route at sprint speed (8 m/s), along the navmesh's path, with the
  camera looking where it goes. It watches everything that draws. Anything over 1 m that starts drawing within 40 m,
  in view and not behind a wall, is pop-in. The check fails on any.

**What the sweep found and what fixed it:**

| World | Flagged views before | After |
|---|---|---|
| City (661 spots) | 2807 | 12 |
| Ashfall (1186 spots) | 0 | 0 |
| The Reaches (4892 spots) | 50, all in the brood cavern | 3 |

The 12 left in the city are close-up undersides right over the camera: a stair sign, a sofa above a lower deck, and
facade soffits.

- **Underdecks walls.** `O42_Grime` (0.28 sRGB) on a 0.5 texture, under the district's 0.7 tint, came to about
  0.015 linear: black. Grime and GrimeWall are now 0.40, and the tint 0.86.
- **Puddles.** A 0.02-black mirror reflected black space, so the puddles read as holes in Commerce's floor. They are
  now a dark wet sheen.
- **The pack atlas.** Its black swatches get a slate floor (0.05 linear) in `o42_vc.gdshader`; a 37 m Arboretum stalk
  drew as a black slab.
- **The brood cavern** (the Reaches):
  - The ambient underground is now 0.34 of the sky's (it was 0.16).
  - The player's own light is 1.0 energy over 7.5 m (it was 0.75 over 5.5 m).
  - Dim, shadowless teal fills hang under the cavern's roof (`Atmosphere._build_cavern_glow`).
- **Before / after sheets** are in `assets/renders/visual_sweep/<world>/`.

**Light (the city):**
- The ambient light is 1.1, a cool grey (it was 0.32). The station's shadowless key light is 0.3 (it was 0.12).
- Metalness is halved (`O42Materials.METAL_SCALE`). In orbit every reflection is of black space, so a metal surface
  facing no lamp rendered black.
- The darkest palette colours are lifted to about 0.3 sRGB. A 0.15 grey is 0.02 linear: black under any lamp the city
  has.
- The ceiling decks over the districts' lattices wear `o42_ceiling.gdshader`: hull plating with recessed light panels
  in the district's colour.

**Draw distances (the city, `Outpost42City.RANGES`):**
- Every mesh draws to a range set by its size: 36, 75, 140 or 260 m, and anything bigger always draws. It fades over
  the last 15% of the range (dithered) rather than snapping.
- Library MultiMeshes are split into 24 m cells. A MultiMesh's draw range is measured from the centre of its bounds,
  so one that spread across a whole district appeared all at once, wherever its pieces stood.
- Chunks load at 45 m and unload at 75 m. Streaming also loads round the point the player will reach in 2 s at their
  current pace, so a district is in before it comes into view.
  - A wider reach (60 / 90 m) was tried. It pulled the heavy districts behind the Grand Concourse's drum in while the
    player was still inside it, and the 1% lows fell from 48.5 to 31 fps.
  - Inside the drum, a district behind it stays loaded only within 45 m (`DRUM_KEEP`): the one you came in from.
- Pop-in walk (`--popin`):
  - city: 2.6 km walked, 0 pops (it was 60 on 873 m before this pass);
  - Ashfall: 1.3 km, 0;
  - the Reaches: 1.7 km, 0.
- The Outpost-42 route (`verify_performance`): 73.3 fps average, 1% lows 48.8 fps (74.3 / 48.5 before).
- Ashfall and the Reaches already ranged their meshes by size with a fade (`PerfManager.RANGES`: 45 m under 0.6 m,
  90 m or more above).
- Godot generates LODs for every imported chunk mesh (`meshes/generate_lods`).

## Open city

The QOL pass left 89 shop fronts shuttered and the city felt dead. `tools/blender/outpost42_open.py` (once, flag
`o42_open`, after `outpost42_lid.py`) opens all but `KEEP_CLOSED` of them: each front's building has its ground floor
carved into a small walk-in shop (the venues' way: the shell lifted to the first floor) with an open door, a counter,
lit shelves of goods, the neon word over the door when the business has one, and a shopkeeper marker
(`NPC_Shopkeeper_O<n>`, props `shop`, `shop_name`, `business`). The Door marker becomes a storefront (its `display`,
`shop`, `vendor`). Businesses per district (`MIX`): the Commerce Ring's shops branched out (outfitter, arms,
provisions, supplies, general store: the named vendors' stock) and new ones -- noodle bars, street food, bars,
cybernetics, pharmacies, a tailor, pawn shops, hydroponic flowers, datachips and books, holo-ink tattoos, repairs, a
transit office, a credit exchange, a games shop. `tools/o42_people.py` gives each keeper a vendor table by its kind
(`SHOP_GOODS`, `SHOP_STOCK_OF`) and a greeting (`BUSINESS_DIALOGUE`); the flavour businesses (`tickets`, `flavor`)
have a keeper to talk to and nothing for sale. The shut ones carry a reason (BACK SOON, under renovation).
Maps: a sold-from shop is an amber square, a flavour shop a dim one. Chain after it: export, reimport, `bake_o42_nav`,
`o42_people.py`, the integrity / outpost42 / stairs verifies.

## A living city

- **Station hours** (`scripts/world/station_clock.gd`): a 48-minute station day from the system clock. Walkers per
  route by phase and district (commuters on the boulevards in the morning, the Commerce Ring at midday, the Leisure
  Deck at night, quiet homes at night), more people on the bars' and lounges' seats after dark.
- **Chatter** (`scripts/world/o42_life.gd`, lines in `data/city_life.json`): groups of 2-4 citizens (O42People's pool,
  lent and given back) at the chatter spots `bake_o42_nav.gd` finds (open floor 3 m beside the routes, reachable,
  14 m apart). Only the `MAX_GROUPS` nearest within 30 m have people. Speech bubbles within 14 m, a talking gesture per
  line; a conversation's first line voiced within 9 m, then the voices rest `VOICE_GAP` s. Topics by the hour and the
  player's deeds (`needs`: quest turned in / flag).
- **Hawkers**: the shops' keepers call out their goods when you pass (a cooldown each).
- **Events** every 70-140 s near the player: a busker (tip 5 Credits), a security stop, a drunk thrown out of the
  Event Horizon, a delivery drone, a glitching holo-ad, an argument at a stall, a voiced Kessler announcement.
- **Things to do**: the Gambit Lounge's cabinets play three games (`arcade_games.gd`, `ArcadeWindow`: high scores per
  character), holo-cards at its four tables (`holo_cards.gd`, `HoloCardsWindow`), drone races over the Concourse every
  150 s with a betting terminal (`drone_race.gd`), the karaoke stage, food and drink buffs (`scripts/items/city_food.gd`:
  one food, one drink buff), vanity toys from the new shops, the daily odd-jobs board at every notice board and three
  neighbours' side stories (`city_jobs.gd`, `JobsWindow`; reputation with the city), fishing at the Arboretum pond.
- Tests: `tools/verify_city_games.gd` (mini-games, odd-jobs, stories, food), `verify_outpost42` "a living city".

## Placement and glow

A playtest found chairs on top of the Gambit Lounge's tables, holo-card tables and pendant lamps glowing white, a
closed "Renovation" shutter on a staircase, and the HOTEL blade sign cutting through a "Residences" poster. This pass
fixes those and every case like them, and adds checks so they don't come back.

### Fixes (`tools/blender/outpost42_placement.py`)

The pass is split into versioned sections; the scene flag `o42_placement` records the last one applied. Re-running the
script applies only the newer sections. `-- --only <names>` runs the named sections; `-- --dry` changes nothing.

- **gambit**: the Gambit Lounge's card and chess tables rebuilt, chairs on the floor round them facing in, sofas
  against the wall, pendants over the tables, the white hologram slabs gone.
- **fronts**: closed shutters that stood on stairs removed (the Renovation one and seven others); a stall slid off
  its flight. `tools/o42_fronts_sync.py` then drops their entries from the game's front list.
- **blades**: blade signs seated on their wall with a bracket (`O42Fix_BladeMounts_*`), slid clear of flat signs,
  removed if nowhere fits; the HOTEL blade lifted out of the deck it poked through.
- **furn**: furniture pulled apart where pieces overlapped, duplicates removed, seats that ended up inside a table
  removed (their sit markers follow the seats).
- **fit / fit3 / signs**: every flat sign face measured the way the audit does. One cut by a wall, deck or ceiling is
  slid clear, shrunk to fit, or removed. A named sign (its plate, letters and sub-line) moves as one piece.
- **unclash**: where two signs overlap, a generic screen, ad or neon panel gives way to a named sign or billboard;
  of two generic ones, the smaller goes; billboards standing up through a deck are removed.
- **clear** (v4): each named sign is sampled across its face. Anything poking through it (a shopfront's lit window
  panels, a colonnade, a curved wall) pushes the sign out past it, at most 1.5 m. A sign whose ends alone sink into a
  curved wall is narrowed instead. `-- --banners` also moves the gateway banners out onto their wall's face. Tram
  street signs that the platform stairs were built through (stations 1, 3, 4 and 5) are removed; each station keeps
  the sign over its platform.
- **auditfix** (`-- --only auditfix`): works from the audit's report (`audit/city_spots.json`; it won't re-apply the
  same report). It slides or shrinks what the audit still finds in a wall, narrows a gateway banner's letters, removes
  billboards and pack prop signs that sit in a wall or over a named sign, and adds a dark patch where a removed sign
  had covered a view into the void.

The loop: run the pass, then export, re-import the changed GLBs, re-bake the nav (if anything with collision moved),
re-sync the fronts and people, and audit. Repeat `auditfix` and the audit until the report is clean.

### Checks (`tools/verify_world_integrity.gd`)

- `FURN_STACKED`: furniture standing on other furniture, or raised over the floor with nothing of its own under it.
  Parts of one built piece don't count (a seat on its frame, a top on its base, a cabinet's doors on its drawers,
  papers on a desk), via the part words in `PIECE_PARTS`.
- `FURN_CLIP`: furniture inside another piece, or a seat pushed in under something.
- `SIGN_OVERLAP`: two signs in one spot (one over the other, or through it). The parts of one pack model or one word
  count as one sign.
- `SIGN_IN_WALL`: a sign that runs into a wall, deck or ceiling. The report includes the direction and the room on
  the other side, which `auditfix` uses.
- `DOOR_ON_STAIRS`: a door, shutter or shopfront standing on a flight of stairs.
- The gateway banners that span an opening (the four ring gates, Residential, Spire, Lounge, the Docks ceremony
  backdrop) and the Botany sign behind its clear glass are allowlisted, each with its reason.

**Fixed along the way (pre-existing):** since the streaming rework, the audit and `bake_o42_nav.gd` loaded an empty
city: a chunk counted as ready even though it was never added to the tree. Both now add the chunks, so the city audit
and navmesh cover the whole city again. The first real audit found 1408 failures; after this pass the city has
0 failures outside the allowlist.

### Glow

- Emission is capped at `EMIT_CAP` 1.5 in `o42_materials.gd`, and at `STRIP_CAP` 0.8 for light strips and lit
  ceiling panels (the Docks' cyan ceiling panels read as white slabs before). The strips' base colour is dimmed too.
  The neon and holo shaders cap their brightest channel the same way, keeping the hue.
- Glow strength is down (`GLOW_INTENSITY` 0.3), and lamps' volumetric fog is capped (spot 0.25, omni 0.5), so lamps
  no longer draw white cones.
- The holo-card tables show a dealt hand (`T_O42_HoloCards.png`, `o42_holo_hand.gd` bobs the standing cards).

Before/after contact sheets: `assets/renders/visual_sweep/placement/`.
