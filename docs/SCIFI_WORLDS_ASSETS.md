# POLYGON Sci-Fi Worlds: environment assets

Every non-character model of the pack (1218 models), sorted by where it fits. **Placed** marks the pieces in the
world now, with the sites they stand at. Sheet of before / after shots: `assets/renders/world/scifi_worlds/`.

The pack stays outside the repo (`assets/packs/synty/scifi-worlds`, git-ignored). What the game uses is the
converted mesh saved in `hollowfront_outpost.blend` / `zones/ashen_reaches.blend` and exported with it.

## How a piece is fitted to Ashfall

`tools/blender/scifi_worlds_lib.py` converts a model once per .blend (one mesh shared by every placement):
- **Recoloured onto our own atlas** (`M_Outpost_Atlas`), so it shares the station's material.
  - The pack's swatch under each face becomes the nearest Ashfall tone: muted ash-grey, rust, dark
    gunmetal, faded Kessler grey-and-amber, sand and olive.
  - Its sci-fi whites become gunmetal, its blues and purples gunmetal and Kessler grey, and its bright paint is faded.
  - The chunky shapes are kept.
- **Weathered** by the atlas variant per face:
  - grime towards the ground on walls;
  - worn edges on metal and on top faces;
  - rust streaks down some sides.
- **In Godot, the weathering shader on top** (grime, dust, sand-blast, rust, peel; `outpost_import.gd` gives
  `SFW_*` surfaces the weathering material in the zone too).
- **Emissive swatches** (the pack's Emissive_Mask) glow amber (warm ones) or cyan (cool ones), our grimy
  amber / cyan scheme, on the station's emission tiers.

## How it is placed

`tools/blender/scifi_worlds_dress.py` is a one-time pass over each hand-edited .blend (the .blend stays the
source of truth). Each piece is asked for at an anchor and goes to the nearest free spot within its search
radius:
- on walkable ground (not on a roof or a prop; under an awning is fine);
- level enough (a big wreck may sit into the sand);
- near its anchor's height;
- clear of every walk route, road and marker (NPCs, guards, quest and spawn markers, gathering nodes, doors,
  seats, terminals) and of every existing mesh.
If no spot qualifies, it's left out and reported.
- **Collision:** the meshes never collide (`_NoCol`); the bigger ones stand in an `_InvisibleCol` box.
- **Lamps:** `Light_SFW_*`, amber, on the station's exterior lamp settings, joining the dusk / dawn switch.
- **Station placeholders:** the old six-faced crates were swapped for the pack's crate at the same place and size.
- **Performance:**
  - one mesh per model, shared;
  - one material (our atlas);
  - the zone's small props get distance ranges (`outpost_import.gd` SMALL / MEDIUM_PROP);
  - the station's meshes get size-based ranges (PerfManager).

## Ashfall Station and the Ashen Reaches

_frontier, industrial, mining, salvage: converted to Ashfall's palette when used (tools/blender/scifi_worlds_lib.py)_

### Refinery, pumps and pipework (mining / industrial) (40)

| model | placed |
|---|---|
| `Bld_Bridge_Mining_Laser_01` |  |
| `Bld_Scav_Refinery_01` |  |
| `Bld_Scav_Refinery_02` |  |
| `Bld_Scav_Refinery_03` |  |
| `Bld_Scav_Refinery_04` |  |
| `Bld_Scav_Refinery_Control_01` |  |
| `Bld_Scav_Refinery_Pipe_01` |  |
| `Bld_Scav_Refinery_Pipe_01_Bend_01` |  |
| `Bld_Scav_Refinery_Pipe_01_Bend_02` |  |
| `Bld_Scav_Refinery_Pipe_01_Bend_03` |  |
| `Bld_Scav_Refinery_Pipe_01_Connector_01` |  |
| `Bld_Scav_Refinery_Pipe_01_Connector_02` |  |
| `Bld_Scav_Refinery_Pipe_01_Half_01` |  |
| `Bld_Scav_Refinery_Pipe_01_Half_02` |  |
| `Bld_Scav_Refinery_Pipe_01_Half_03` |  |
| `Bld_Scav_Refinery_Pipe_01_Pillar_01` |  |
| `Bld_Scav_Refinery_Pipe_01_Pillar_02` |  |
| `Bld_Scav_Refinery_Pipe_01_Window_01` |  |
| `Bld_Scav_Refinery_Pipe_02` |  |
| `Bld_Scav_Refinery_Pipe_02_Bend_01` |  |
| `Bld_Scav_Refinery_Pipe_02_Bend_02` |  |
| `Bld_Scav_Refinery_Pipe_02_Connector_01` |  |
| `Bld_Scav_Refinery_Pipe_02_Connector_02` |  |
| `Bld_Scav_Refinery_Pipe_02_Half_01` | **1**: PumpStation |
| `Bld_Scav_Refinery_Pipe_02_Half_02` |  |
| `Bld_Scav_Refinery_Pipe_02_Half_03` |  |
| `Bld_Scav_Refinery_Pipe_02_Pillar_01` |  |
| `Bld_Scav_Refinery_Pipe_02_Pillar_02` |  |
| `Bld_Scav_Refinery_Pipe_Coupling_01` |  |
| `Bld_Scav_Refinery_Pipe_Hub_01` |  |
| `Bld_Scav_Refinery_Pump_01` |  |
| `Bld_Scav_Refinery_Silo_01` |  |
| `Bld_Scav_Refinery_Silo_02` |  |
| `Bld_Scav_Refinery_Silo_03` |  |
| `Bld_Scav_Refinery_Silo_04` |  |
| `Bld_Scav_Refinery_Silo_05` |  |
| `Bld_Scav_Refinery_Silo_06` |  |
| `Bld_Scav_Refinery_Smoke_Stack_01` |  |
| `Bld_Scav_Refinery_Smoke_Stack_02` |  |
| `Bld_Scav_Refinery_Tower_01` |  |

### Scav buildings and frontier structures (30)

| model | placed |
|---|---|
| `Bld_Crate_Building_01` |  |
| `Bld_Crate_Building_02` |  |
| `Bld_Crate_Building_03` |  |
| `Bld_Crate_Building_Balcony_01` |  |
| `Bld_Crate_Building_Balcony_02` |  |
| `Bld_Crate_Building_Frame_01` |  |
| `Bld_Crate_Building_Ladder_01` |  |
| `Bld_Crate_Building_Pillar_01` |  |
| `Bld_Crate_Building_Pillar_02` |  |
| `Bld_Crate_Building_Strut_01` |  |
| `Bld_Door_Garage_01` |  |
| `Bld_Door_Garage_02` |  |
| `Bld_Railing_01` |  |
| `Bld_Railing_Pillar_01` |  |
| `Bld_Scav_Dish_01` |  |
| `Bld_Scav_Dish_Background_01` |  |
| `Bld_Scav_Dish_Base_01` |  |
| `Bld_Scav_Garage_01` |  |
| `Bld_Scav_Garage_02` |  |
| `Bld_Vendor_01` |  |
| `Bld_Vendor_02` |  |
| `Bld_Vendor_03` |  |
| `Bld_Vendor_04` |  |
| `Bld_Vendor_05` |  |
| `Bld_Vendor_06` |  |
| `Bld_Vendor_07` |  |
| `Bld_Vendor_08` |  |
| `Bld_Vendor_09` |  |
| `Bld_Watertank_01` | **2**: PumpStation, WorkersBlock |
| `Bld_WindMill_01` |  |

### Lights (13)

| model | placed |
|---|---|
| `Bld_Light_01` | **6**: GateEast, GateNorth, GateWest |
| `Bld_Light_02` |  |
| `Bld_Light_03` |  |
| `Bld_Light_04` |  |
| `Bld_Light_05` |  |
| `Bld_Light_06` | **1**: Market |
| `Bld_Light_07` | **3**: Plaza, Waystation |
| `Bld_Light_08` |  |
| `Bld_Light_09` |  |
| `Bld_Light_10` |  |
| `Bld_Light_11` |  |
| `Bld_Light_12` |  |
| `Bld_Light_13` | **4**: Breach, SupplyCamp, WorkersBlock |

### Salvage yards and scrap (101)

| model | placed |
|---|---|
| `Bld_Scav_Attachment_01` |  |
| `Bld_Scav_Scrap_01` |  |
| `Bld_Scav_Scrap_02` |  |
| `Bld_Scav_Scrap_03` |  |
| `Bld_Scav_Scrap_04` |  |
| `Bld_Scav_Wreckage_01` |  |
| `Bld_Scav_Wreckage_02` |  |
| `Bld_Scav_Wreckage_03` | **1**: Roadside |
| `Env_Ground_Junk_01` |  |
| `Env_Ground_Junk_02` |  |
| `Env_Ground_Junk_03` |  |
| `Env_Ground_Junk_04` |  |
| `Env_Ground_Junk_05` |  |
| `Prop_Cardboard_Box_01` |  |
| `Prop_Cardboard_Box_02` |  |
| `Prop_Cardboard_Box_03` |  |
| `Prop_Cardboard_Box_04` |  |
| `Prop_Cardboard_Box_05` |  |
| `Prop_Junk_Cardboard_01` |  |
| `Prop_Junk_Cardboard_02` |  |
| `Prop_Junk_Cardboard_03` |  |
| `Prop_Junk_Cardboard_04` |  |
| `Prop_Junk_Cardboard_05` |  |
| `Prop_Junk_Cardboard_06` |  |
| `Prop_Junk_Cardboard_07` |  |
| `Prop_Junk_Cardboard_08` |  |
| `Prop_Junk_Paper_01` |  |
| `Prop_Junk_Paper_02` |  |
| `Prop_Junk_Paper_03` |  |
| `Prop_Junk_Paper_04` |  |
| `Prop_Junky_Female_01` |  |
| `Prop_Junky_Female_02` |  |
| `Prop_Junky_Female_03` |  |
| `Prop_Junky_Female_04` |  |
| `Prop_Junky_Female_05` |  |
| `Prop_Junky_Male_01` |  |
| `Prop_Junky_Male_02` |  |
| `Prop_Junky_Male_03` |  |
| `Prop_Junky_Male_04` |  |
| `Prop_Junky_Male_05` |  |
| `Prop_Scav_Barrel_01` | **4**: BreakersYard, GateEast, SupplyCamp |
| `Prop_Scav_Scrap_01` |  |
| `Prop_Scav_Scrap_02` |  |
| `Prop_Scav_Scrap_03` |  |
| `Prop_Scav_Scrap_04` |  |
| `Prop_Scav_Scrap_05` |  |
| `Prop_Scav_Scrap_06` |  |
| `Prop_Scav_Scrap_07` |  |
| `Prop_Scav_Scrap_08` |  |
| `Prop_Scav_Scrap_09` |  |
| `Prop_Scav_Scrap_10` |  |
| `Prop_Scav_Scrap_11` |  |
| `Prop_Scav_Scrap_12` |  |
| `Prop_Scav_Scrap_13` |  |
| `Prop_Scav_Scrap_14` |  |
| `Prop_Scav_Scrap_15` |  |
| `Prop_Scav_Scrap_16` |  |
| `Prop_Scav_Scrap_17` |  |
| `Prop_Scav_Scrap_18` |  |
| `Prop_Scav_Scrap_19` |  |
| `Prop_Scav_Scrap_20` |  |
| `Prop_Scav_Scrap_21` |  |
| `Prop_Scav_Scrap_22` |  |
| `Prop_Scav_Scrap_23` |  |
| `Prop_Scav_Scrap_24` |  |
| `Prop_Scav_Scrap_25` |  |
| `Prop_Scav_Scrap_26` |  |
| `Prop_Scav_Scrap_27` |  |
| `Prop_Scav_Scrap_28` |  |
| `Prop_Scav_Scrap_29` |  |
| `Prop_Scav_Scrap_30` |  |
| `Prop_Scav_Scrap_31` |  |
| `Prop_Scav_Scrap_32` |  |
| `Prop_Scav_Scrap_33` |  |
| `Prop_Scav_Scrap_34` |  |
| `Prop_Scav_Scrap_35` |  |
| `Prop_Scav_Scrap_36` |  |
| `Prop_Scav_Scrap_37` |  |
| `Prop_Scav_Scrap_38` |  |
| `Prop_Scav_Scrap_39` |  |
| `Prop_Scav_Scrap_40` |  |
| `Prop_Scav_Scrap_41` |  |
| `Prop_Scav_Scrap_42` |  |
| `Prop_Scav_Scrap_43` |  |
| `Prop_Scav_Scrap_44` |  |
| `Prop_Scav_Scrap_45` |  |
| `Prop_Scav_Scrap_46` |  |
| `Prop_Scav_Scrap_47` |  |
| `Prop_Scav_Scrap_48` |  |
| `Prop_Scav_Scrap_49` |  |
| `Prop_Scav_Scrap_50` |  |
| `Prop_Scav_Scrap_51` |  |
| `Prop_Scav_Scrap_52` |  |
| `Prop_Scav_Scrap_53` |  |
| `Prop_Scav_Scrap_54` |  |
| `Prop_Scav_Scrap_55` |  |
| `Prop_Scav_Scrap_56` |  |
| `Prop_Scav_Scrap_Pile_01` |  |
| `Prop_Scav_Scrap_Pile_02` |  |
| `Prop_Scav_Scrap_Pile_03` |  |
| `Prop_Scav_Scrap_Pile_04` |  |

### Signage and posters (64)

| model | placed |
|---|---|
| `Decal_Graffiti_01` |  |
| `Decal_Graffiti_02` |  |
| `Decal_Graffiti_03` |  |
| `Decal_Graffiti_04` |  |
| `Decal_Graffiti_05` |  |
| `Decal_Graffiti_06` |  |
| `Decal_Graffiti_07` |  |
| `Prop_Banner_01_A` |  |
| `Prop_Banner_01_B` |  |
| `Prop_Banner_01_C` |  |
| `Prop_Banner_01_D` |  |
| `Prop_Banner_01_E` |  |
| `Prop_Banner_01_F` |  |
| `Prop_Banner_01_G` |  |
| `Prop_Banner_01_H` |  |
| `Prop_Banner_02_A` |  |
| `Prop_Banner_02_B` |  |
| `Prop_Banner_02_C` |  |
| `Prop_Banner_02_D` |  |
| `Prop_Banner_02_E` |  |
| `Prop_Banner_02_F` |  |
| `Prop_Banner_02_G` |  |
| `Prop_Banner_02_H` |  |
| `Prop_Banner_03_A` |  |
| `Prop_Banner_03_B` |  |
| `Prop_Banner_03_C` |  |
| `Prop_Banner_03_D` |  |
| `Prop_Banner_03_E` |  |
| `Prop_Banner_03_F` |  |
| `Prop_Banner_03_G` |  |
| `Prop_Banner_03_H` |  |
| `Prop_Banner_04_A` |  |
| `Prop_Banner_04_B` |  |
| `Prop_Banner_04_C` |  |
| `Prop_Banner_04_D` |  |
| `Prop_Banner_04_E` |  |
| `Prop_Banner_04_F` |  |
| `Prop_Banner_04_G` |  |
| `Prop_Banner_04_H` |  |
| `Prop_Banner_05_A` |  |
| `Prop_Banner_05_B` |  |
| `Prop_Banner_05_C` |  |
| `Prop_Banner_05_D` |  |
| `Prop_Banner_05_E` |  |
| `Prop_Banner_05_F` |  |
| `Prop_Banner_05_G` |  |
| `Prop_Banner_05_H` |  |
| `Prop_Banner_06_A` |  |
| `Prop_Banner_06_B` |  |
| `Prop_Banner_06_C` |  |
| `Prop_Banner_06_D` |  |
| `Prop_Banner_06_E` |  |
| `Prop_Banner_06_F` |  |
| `Prop_Banner_06_G` |  |
| `Prop_Banner_06_H` |  |
| `Prop_Poster_01` |  |
| `Prop_Poster_02` |  |
| `Prop_Poster_03` |  |
| `Prop_Poster_04` |  |
| `Prop_Poster_05` |  |
| `Prop_Poster_06` |  |
| `Prop_Poster_07` |  |
| `Prop_Sign_01` | **1**: Plaza |
| `Prop_Sign_02` |  |

### Rocks, dead trees, ground detail (79)

| model | placed |
|---|---|
| `Env_Cliff_Curved_01` |  |
| `Env_Cliff_Curved_02` |  |
| `Env_Cliff_Curved_Large_01` |  |
| `Env_Cliff_Flat_01` |  |
| `Env_Cliff_Flat_02` |  |
| `Env_Cliff_Flat_03` |  |
| `Env_Cliff_Flat_04` |  |
| `Env_Cliff_Flat_05` |  |
| `Env_Cliff_Rough_01` |  |
| `Env_Cliff_Rough_02` |  |
| `Env_Cracked_Edge_01` |  |
| `Env_Cracked_Edge_02` |  |
| `Env_Crater_Edge_01` |  |
| `Env_Crater_Edge_02` |  |
| `Env_Crater_Edge_03` |  |
| `Env_Crater_Edge_04` |  |
| `Env_Detail_Bridge_01` |  |
| `Env_Detail_Crater_01` |  |
| `Env_Detail_Crater_02` |  |
| `Env_Detail_Crater_03` |  |
| `Env_Detail_Crater_04` |  |
| `Env_Detail_Crater_Fill_01` |  |
| `Env_Detail_Crater_Spike_01` |  |
| `Env_Detail_Crater_Spike_02` |  |
| `Env_Detail_Crater_Spike_03` |  |
| `Env_Detail_Crater_Spike_04` |  |
| `Env_Detail_Crater_Spiral_01` |  |
| `Env_Detail_Platform_01` |  |
| `Env_Detail_Platform_02` |  |
| `Env_Detail_Platform_03` |  |
| `Env_Detail_Round_01` |  |
| `Env_Detail_Round_02` |  |
| `Env_Detail_Round_03` |  |
| `Env_Detail_Round_Group_01` |  |
| `Env_Ground_01` |  |
| `Env_Ground_02` |  |
| `Env_Ground_03` |  |
| `Env_Ground_04` |  |
| `Env_Ground_05` |  |
| `Env_Ground_Blob_01` |  |
| `Env_Ground_Greeble_01` |  |
| `Env_Ground_Greeble_02` |  |
| `Env_Ground_Greeble_03` |  |
| `Env_Ground_Greeble_04` |  |
| `Env_Ground_Slope_01` |  |
| `Env_Ground_Slope_02` |  |
| `Env_LakeEdge_Corner_01` |  |
| `Env_LakeEdge_Corner_02` |  |
| `Env_LakeEdge_Corner_03` |  |
| `Env_LakeEdge_Corner_04` |  |
| `Env_LakeEdge_Corner_05` |  |
| `Env_Road_Corner_01` |  |
| `Env_Road_End_01` |  |
| `Env_Road_Slope_Down_01` |  |
| `Env_Road_Slope_Up_01` |  |
| `Env_Road_Straight_01` |  |
| `Env_Rock_01` |  |
| `Env_Rock_02` |  |
| `Env_Rock_03` |  |
| `Env_Rock_04` |  |
| `Env_Rock_05` |  |
| `Env_Rock_06` |  |
| `Env_Rock_07` |  |
| `Env_Rock_08` |  |
| `Env_Rock_Large_01` |  |
| `Env_Rock_Large_02` |  |
| `Env_Rock_Large_03` |  |
| `Env_Rock_Large_04` |  |
| `Env_Rock_Spike_01` |  |
| `Env_Rock_Spike_02` |  |
| `Env_Rock_Spike_03` |  |
| `Env_Rock_Spike_04` |  |
| `Generic_Small_Rocks_01` |  |
| `Generic_Small_Rocks_02` |  |
| `Generic_Small_Rocks_03` |  |
| `Generic_Small_Rocks_04` |  |
| `Generic_Small_Rocks_05` |  |
| `Generic_TreeDead_01` |  |
| `Generic_TreeStump_01` |  |

### Bones of old things (the wastes) (23)

| model | placed |
|---|---|
| `Env_Skeleton_Preset_01` |  |
| `Env_Skeleton_Preset_02` |  |
| `Env_Skeleton_Preset_03` |  |
| `Env_Skeleton_Preset_04` |  |
| `Env_Skeleton_Preset_05` |  |
| `Env_Skeleton_Preset_Flesh_01` |  |
| `Env_Skeleton_Preset_Flesh_02` |  |
| `Env_Skeleton_Preset_Flesh_03` |  |
| `Env_Skeleton_Preset_Flesh_04` |  |
| `Env_Skeleton_Preset_Flesh_05` |  |
| `Prop_Skeleton_Skull_01` |  |
| `Prop_Skeleton_Skull_Jaw_01` |  |
| `Prop_Skeleton_Spine_01` |  |
| `Prop_Skeleton_Spine_02` |  |
| `Prop_Skeleton_Spine_03` |  |
| `Prop_Skeleton_Spine_04` |  |
| `Prop_Skeleton_Spine_05` |  |
| `Prop_Skeleton_Spine_06` |  |
| `Prop_Skeleton_Spine_Broken_01` |  |
| `Prop_Skeleton_Spine_Broken_02` |  |
| `Prop_Skeleton_Spine_Broken_03` |  |
| `Prop_Skeleton_Spine_Broken_04` |  |
| `Prop_Skeleton_Spine_End_01` |  |

### Cables, power lines, tethers, antennas, dishes, solar (45)

| model | placed |
|---|---|
| `Prop_Antenna_01` |  |
| `Prop_Antenna_02` |  |
| `Prop_Antenna_03` |  |
| `Prop_Antenna_04` |  |
| `Prop_Antenna_05` | **1**: RelayStation |
| `Prop_Antenna_06` |  |
| `Prop_Antenna_07` | **1**: SupplyCamp |
| `Prop_Antenna_08` |  |
| `Prop_Antenna_09` |  |
| `Prop_Antenna_10` |  |
| `Prop_Antenna_11` |  |
| `Prop_BackbackSatellite_01` |  |
| `Prop_Buoy_01` |  |
| `Prop_Cable_01` |  |
| `Prop_Cable_02` |  |
| `Prop_Cable_03` |  |
| `Prop_Cable_04` |  |
| `Prop_Cable_05` |  |
| `Prop_Cable_06` |  |
| `Prop_Powerline_01` | **1**: RelayStation |
| `Prop_Powerline_Antenna_01` |  |
| `Prop_Satellite_01` |  |
| `Prop_Satellite_02` |  |
| `Prop_Satellite_03` |  |
| `Prop_Satellite_04` |  |
| `Prop_Satellite_05` | **1**: RelayStation |
| `Prop_Satellite_06` |  |
| `Prop_Satellite_07` | **1**: SensorArray |
| `Prop_Satellite_08` |  |
| `Prop_SolarPanel_01` |  |
| `Prop_SolarPanel_02` |  |
| `Prop_SolarPanel_03` |  |
| `Prop_SolarPanel_04` |  |
| `Prop_Tether_Pole_01` | **3**: Breach, LandingPad |
| `Prop_Tether_Pole_Tall_01` |  |
| `Prop_Tether_Pole_Tall_02` |  |
| `Prop_Tether_Wire_01` |  |
| `Prop_Tether_Wire_02` |  |
| `Prop_Tether_Wire_03` |  |
| `Prop_Tether_Wire_04` |  |
| `Prop_Tether_Wire_05` |  |
| `Prop_Tether_Wire_Broken_01` |  |
| `Prop_Tether_Wire_Broken_02` |  |
| `Prop_Tether_Wire_Ship_01` |  |
| `Prop_Tether_Wire_Tilt_01` |  |

### Crates, containers, barrels, power cells (30)

| model | placed |
|---|---|
| `Prop_BatteryPack_01` |  |
| `Prop_BatteryPack_02` |  |
| `Prop_BatteryPack_03` | **1**: LandingPad |
| `Prop_Container_01` | **3**: GateNorth, SupplyCamp, WorkersBlock |
| `Prop_Crate_01` |  |
| `Prop_Crate_02` | **1**: GateWest |
| `Prop_Crate_03` | **26**: Station (replaces CommandPost_Crate_01), Station (replaces CommandPost_Crate_02), Station (replaces Concourse_Crate_01), Station (replaces Concourse_Crate_02), Station (replaces DrillHall_Crate_01), Station (replaces DrillHall_Crate_02), Station (replaces ForemanOffice_LeanTo_Crate_01), Station (replaces ForemanOffice_LeanTo_Crate_02), Station (replaces Market_Crate_03), Station (replaces Plaza_Crate_01), Station (replaces Plaza_Crate_02), Station (replaces Pool_Crate_01), Station (replaces Pool_Crate_02), Station (replaces Station_Crate_01), Station (replaces Station_Crate_01_Top), Station (replaces Station_Crate_02), Station (replaces Station_Crate_03), Station (replaces Station_Crate_03_Top), Station (replaces Station_Crate_04), Station (replaces Station_Crate_05), Station (replaces Station_Crate_05_Top), Station (replaces Station_Crate_06), Station (replaces Station_Crate_07), Station (replaces Station_Crate_07_Top), Station (replaces Station_Crate_08), WorkersBlock |
| `Prop_Crate_04` | **2**: PumpStation, SupplyCamp |
| `Prop_Crate_05` | **2**: GateNorth, MiningRig |
| `Prop_Crate_06` |  |
| `Prop_Crate_07` |  |
| `Prop_Crate_08` |  |
| `Prop_Crate_09` |  |
| `Prop_Crate_10` |  |
| `Prop_Crate_11` |  |
| `Prop_Crate_12` | **1**: WorkersBlock |
| `Prop_Crate_13` | **3**: Breach, FoundryDrones, GateEast |
| `Prop_Crate_14` | **2**: LandingPad, Waystation |
| `Prop_Crate_15` |  |
| `Prop_Fuel_Cell_01` | **5**: BreakersYard, GateWest, LandingPad, MiningRig |
| `Prop_Locker_01` |  |
| `Prop_PowerCellCharger_01` | **3**: FoundryDrones, LandingPad, Waystation |
| `Prop_PowerCellCharger_02` |  |
| `Prop_PowerCellCharger_03` |  |
| `Prop_PowerCellCharger_04` |  |
| `Prop_PowerCell_01` |  |
| `Prop_PowerCell_02` |  |
| `Prop_PowerCell_03` |  |
| `Prop_PowerCell_04` |  |
| `Prop_TrashBin_01` | **2**: Plaza, WorkersBlock |

### Market and street life (69)

| model | placed |
|---|---|
| `Prop_Bench_Seat_01` |  |
| `Prop_Bench_Seat_02` |  |
| `Prop_Bike_Hitch_01` |  |
| `Prop_Bike_Hitch_02` |  |
| `Prop_Canopy_01` |  |
| `Prop_Canopy_02` |  |
| `Prop_Canopy_03` |  |
| `Prop_Canopy_Pole_01` |  |
| `Prop_Canopy_Preset_01` |  |
| `Prop_Canopy_Preset_02` |  |
| `Prop_Canopy_Preset_03` |  |
| `Prop_Chair_01` |  |
| `Prop_Chair_02` |  |
| `Prop_Chair_03` |  |
| `Prop_Chair_04` |  |
| `Prop_Hydroponic_Plant_01` |  |
| `Prop_Hydroponic_Plant_02` |  |
| `Prop_Hydroponic_Plant_03` | **1**: Trainers |
| `Prop_Hydroponic_Planter_01` |  |
| `Prop_Hydroponic_Planter_02` |  |
| `Prop_Hydroponic_Planter_02_Insert_01` |  |
| `Prop_Suit_Hanging_01` |  |
| `Prop_Table_Large_01` |  |
| `Prop_Table_Medium_01` |  |
| `Prop_Table_Small_01` |  |
| `Prop_Vendor_Arm_01` |  |
| `Prop_Vendor_Block_01` |  |
| `Prop_Vendor_Cooker_01` |  |
| `Prop_Vendor_Cooker_02` |  |
| `Prop_Vendor_Fork_01` |  |
| `Prop_Vendor_Ham_01` |  |
| `Prop_Vendor_Knife_01` |  |
| `Prop_Vendor_Knives_Hanging_01` |  |
| `Prop_Vendor_Pan_01` |  |
| `Prop_Vendor_Pan_02` |  |
| `Prop_Vendor_Pan_03` |  |
| `Prop_Vendor_Pan_04` |  |
| `Prop_Vendor_Pan_05` |  |
| `Prop_Vendor_Pan_06` |  |
| `Prop_Vendor_Pan_07` |  |
| `Prop_Vendor_Pan_08` |  |
| `Prop_Vendor_Pan_Bowl_01` |  |
| `Prop_Vendor_Pan_Bowls_01` |  |
| `Prop_Vendor_Pan_Insert_01` |  |
| `Prop_Vendor_Pan_Insert_02` |  |
| `Prop_Vendor_Pans_Hanging_01` |  |
| `Prop_Vendor_Pans_Hanging_02` |  |
| `Prop_Vendor_Pans_Hanging_03` |  |
| `Prop_Vendor_Plate_01` |  |
| `Prop_Vendor_Plate_02` |  |
| `Prop_Vendor_Product_01` |  |
| `Prop_Vendor_Product_02` |  |
| `Prop_Vendor_Product_03` |  |
| `Prop_Vendor_Product_04` |  |
| `Prop_Vendor_Product_05` |  |
| `Prop_Vendor_Product_06` |  |
| `Prop_Vendor_Product_07` |  |
| `Prop_Vendor_Product_08` |  |
| `Prop_Vendor_Product_09` |  |
| `Prop_Vendor_Product_10` |  |
| `Prop_Vendor_Product_11` |  |
| `Prop_Vendor_Product_12` |  |
| `Prop_Vendor_Product_13` |  |
| `Prop_Vendor_Product_14` |  |
| `Prop_Vendor_Rib_01` |  |
| `Prop_Vendor_Spatch_01` |  |
| `Prop_Vendor_TV_01` |  |
| `Prop_Vendor_Tool_01` |  |
| `Prop_Vendor_Tool_02` |  |

### Machinery, drills, generators (10)

| model | placed |
|---|---|
| `Prop_Drill_01` |  |
| `Prop_Drill_02` | **1**: MiningRig |
| `Prop_Drill_03` | **1**: Breach |
| `Prop_Drill_04` |  |
| `Prop_Drill_Plate_01` |  |
| `Prop_PowerGenerator_01` |  |
| `Prop_PowerGenerator_02` | **1**: WorkersBlock |
| `Prop_PowerGenerator_03` | **3**: Breach, SensorArray, Workshop |
| `Prop_Turbine_01` | **1**: BreakersYard |
| `Prop_Wall_Unit_01` | **1**: Workshop |

### Vehicles (working, parked, wrecked) (36)

| model | placed |
|---|---|
| `Prop_Drone_01` | **1**: FoundryDrones |
| `Prop_Drone_02` |  |
| `Prop_Drone_03` | **1**: SupplyCamp |
| `Prop_Drone_04` |  |
| `Veh_Apc_01` |  |
| `Veh_Apc_02` | **1**: Roadside |
| `Veh_Barge_01` |  |
| `Veh_Buggy_01` | **2**: Roadside, WorkersBlock |
| `Veh_Hover_Bike_01` | **2**: GateWest, Waystation |
| `Veh_Hover_Bike_02` | **1**: BreakersYard |
| `Veh_Hover_Bike_02_Attach_Cargo_01` |  |
| `Veh_Hover_Bike_02_Attach_Cargo_02` |  |
| `Veh_Hover_Bike_02_Attach_Dome_01` |  |
| `Veh_Hover_Bike_Attach_Bag_01` |  |
| `Veh_Hover_Bike_Attach_Bag_02` |  |
| `Veh_Hover_Bike_Attach_Bag_03` |  |
| `Veh_Hover_Bike_Attach_Bedroll_01` |  |
| `Veh_Scav_Lifter_01` |  |
| `Veh_Scav_Lifter_02` | **1**: BreakersYard |
| `Veh_Vendor_01` |  |
| `Veh_Vendor_Tug_01` | **1**: Roadside |
| `Veh_Vendor_Tug_01_Attach_Barrels_01` |  |
| `Veh_Vendor_Tug_01_Attach_Bow_01` |  |
| `Veh_Vendor_Tug_01_Attach_Fin_01` |  |
| `Veh_Vendor_Tug_01_Attach_Fin_02` |  |
| `Veh_Vendor_Tug_01_Attach_Fin_03` |  |
| `Veh_Vendor_Tug_01_Attach_Fin_04` |  |
| `Veh_Vendor_Tug_01_Attach_Front_Fin_01` |  |
| `Veh_Vendor_Tug_01_Attach_Port_01` |  |
| `Veh_Vendor_Tug_01_Attach_Roof_02` |  |
| `Veh_Vendor_Tug_01_Attach_Sail_01` |  |
| `Veh_Vendor_Tug_01_Attach_Shelves_01` |  |
| `Veh_Vendor_Tug_01_Attach_Sign_01` |  |
| `Veh_Vendor_Tug_01_Attach_Sign_02` |  |
| `Veh_Vendor_Tug_01_Attach_Sign_03` |  |
| `Veh_Vendor_Tug_01_Attach_Tech_01` |  |

### Consoles, terminals, monitors (17)

| model | placed |
|---|---|
| `Prop_Keyboard_01` |  |
| `Prop_Monitor_01` |  |
| `Prop_Monitor_02` | **1**: SensorArray |
| `Prop_Monitor_03` | **2**: Plaza, Waystation |
| `Prop_Monitor_04` |  |
| `Prop_Monitor_05` |  |
| `Prop_Monitor_06` |  |
| `Prop_Monitor_07` |  |
| `Prop_Monitor_08` |  |
| `Prop_Monitor_09` |  |
| `Prop_Monitor_10` |  |
| `Prop_Monitor_11` |  |
| `Prop_Monitor_12` |  |
| `Prop_Monitor_13` |  |
| `Prop_Monitor_14` |  |
| `Prop_Monitor_15` |  |
| `Prop_Scanner_01` |  |

## Outpost-42 (reserved: not used yet)

_the clean, sleek, high-tech city: left as the pack made it for when Outpost-42 is built_

### Platforms, barriers, stairs, elevators, portals (134)

| model | placed |
|---|---|
| `Bld_Billboard_07` |  |
| `Bld_Billboard_08` |  |
| `Bld_Billboard_09` |  |
| `Bld_Billboard_10` |  |
| `Bld_Billboard_11` |  |
| `Bld_Bridge_01` |  |
| `Bld_Bridge_End_01` |  |
| `Bld_Bridge_Platform_01` |  |
| `Bld_Bridge_Rail_01` |  |
| `Bld_Bridge_Rail_End_01` |  |
| `Bld_Bridge_Rail_Half_01` |  |
| `Bld_Bridge_Rail_Pillar_01` |  |
| `Bld_Bridge_Strut_01` |  |
| `Bld_Column_01` |  |
| `Bld_Column_02` |  |
| `Bld_Core_Antenna_Greeble_01` |  |
| `Bld_Core_Antenna_Greeble_02` |  |
| `Bld_Core_Observation_Greeble_01` |  |
| `Bld_Core_Observation_Greeble_02` |  |
| `Bld_Core_Observation_Greeble_Pipe_01` |  |
| `Bld_Core_Observation_Greeble_Pipe_Base_01` |  |
| `Bld_Core_Vent_01` |  |
| `Bld_Core_Vent_Blade_01` |  |
| `Bld_Core_Vent_Tunnel_01` |  |
| `Bld_Door_Double_01` |  |
| `Bld_Door_Double_02` |  |
| `Bld_Door_Double_03` |  |
| `Bld_Door_Double_04` |  |
| `Bld_Door_Double_05` |  |
| `Bld_Door_Double_To_Single_01` |  |
| `Bld_Door_Single_01` |  |
| `Bld_Door_Single_02` |  |
| `Bld_Door_Single_03` |  |
| `Bld_Door_Single_04` |  |
| `Bld_Door_Single_05` |  |
| `Bld_Elevator_Double_01` |  |
| `Bld_Elevator_Hover_Double_01` |  |
| `Bld_Elevator_Hover_Double_02` |  |
| `Bld_Elevator_Hover_Single_01` |  |
| `Bld_Elevator_Single_01` |  |
| `Bld_Greeble_01` |  |
| `Bld_Greeble_02` |  |
| `Bld_Greeble_03` |  |
| `Bld_Greeble_04` |  |
| `Bld_Greeble_05` |  |
| `Bld_Greeble_06` |  |
| `Bld_Greeble_07` |  |
| `Bld_Greeble_08` |  |
| `Bld_Greeble_09` |  |
| `Bld_Greeble_10` |  |
| `Bld_Greeble_11` |  |
| `Bld_Greeble_12` |  |
| `Bld_Greeble_13` |  |
| `Bld_Greeble_14` |  |
| `Bld_Greeble_15` |  |
| `Bld_Greeble_16` |  |
| `Bld_Greeble_17` |  |
| `Bld_Greeble_18` |  |
| `Bld_Greeble_19` |  |
| `Bld_Greeble_20` |  |
| `Bld_Greeble_21` |  |
| `Bld_Greeble_22` |  |
| `Bld_Greeble_23` |  |
| `Bld_Greeble_24` |  |
| `Bld_Greeble_25` |  |
| `Bld_Greeble_26` |  |
| `Bld_Greeble_27` |  |
| `Bld_Greeble_28` |  |
| `Bld_LaunchPad_01` |  |
| `Bld_LaunchPad_02` |  |
| `Bld_Overhang_01` |  |
| `Bld_Pillar_01` |  |
| `Bld_Pillar_02` |  |
| `Bld_Pillar_03` |  |
| `Bld_Planetary_Cannon_01` |  |
| `Bld_Platform_Barrier_Long_01` |  |
| `Bld_Platform_Barrier_Long_02` |  |
| `Bld_Platform_Barrier_Pillar_01` |  |
| `Bld_Platform_Barrier_Pillar_InnerCorner_01` |  |
| `Bld_Platform_Barrier_Pillar_Middle_01` |  |
| `Bld_Platform_Barrier_Short_01` |  |
| `Bld_Platform_Base_Large_01` |  |
| `Bld_Platform_Base_Large_02` |  |
| `Bld_Platform_Base_Large_Corner_01` |  |
| `Bld_Platform_Base_Small_01` |  |
| `Bld_Platform_Base_Small_02` |  |
| `Bld_Platform_Base_Small_02_Single_01` |  |
| `Bld_Platform_Base_Small_Corner_01` |  |
| `Bld_Platform_Large_01` |  |
| `Bld_Platform_Large_02` |  |
| `Bld_Platform_Large_03` |  |
| `Bld_Platform_Large_04` |  |
| `Bld_Platform_Large_05` |  |
| `Bld_Platform_Large_06` |  |
| `Bld_Platform_Large_07` |  |
| `Bld_Platform_Large_08` |  |
| `Bld_Platform_Large_09` |  |
| `Bld_Platform_Large_10` |  |
| `Bld_Platform_Large_11` |  |
| `Bld_Platform_Large_12` |  |
| `Bld_Platform_Large_Corner_01` |  |
| `Bld_Platform_Large_Corner_02` |  |
| `Bld_Platform_Large_Corner_03` |  |
| `Bld_Platform_Small_01` |  |
| `Bld_Platform_Small_02` |  |
| `Bld_Platform_Small_03` |  |
| `Bld_Platform_Small_04` |  |
| `Bld_Platform_Small_05` |  |
| `Bld_Platform_Small_06` |  |
| `Bld_Platform_Small_07` |  |
| `Bld_Platform_Small_08` |  |
| `Bld_Platform_Small_09` |  |
| `Bld_Platform_Small_Corner_01` |  |
| `Bld_Platform_Small_Corner_02` |  |
| `Bld_Platform_Small_Corner_03` |  |
| `Bld_Platform_Stairs_01` |  |
| `Bld_Portal_01` |  |
| `Bld_Portal_Ramp_01` |  |
| `Bld_Tower_Monitors_01` |  |
| `Bld_Window_01` |  |
| `Bld_Window_02` |  |
| `Bld_Window_03` |  |
| `Bld_Window_04` |  |
| `Bld_Window_05` |  |
| `Bld_Window_06` |  |
| `Bld_Window_07` |  |
| `Bld_Window_08` |  |
| `Bld_Window_09` |  |
| `Bld_Window_10` |  |
| `Bld_Window_11` |  |
| `Bld_Window_12` |  |
| `Bld_Window_13` |  |
| `Bld_Window_14` |  |
| `Bld_Window_15` |  |

### Corporate compound (walls, towers, comms, landing pad) (24)

| model | placed |
|---|---|
| `Bld_Corp_Barracks_01` |  |
| `Bld_Corp_Comms_01` |  |
| `Bld_Corp_Comms_Tower_01` |  |
| `Bld_Corp_Containment_01` |  |
| `Bld_Corp_Containment_02` |  |
| `Bld_Corp_Control_Tower_01` |  |
| `Bld_Corp_Generator_01` |  |
| `Bld_Corp_LandingPad_01` |  |
| `Bld_Corp_LandingPad_02` |  |
| `Bld_Corp_LandingPad_03` |  |
| `Bld_Corp_Loading_Bay_01` |  |
| `Bld_Corp_MobileSite_01` |  |
| `Bld_Corp_Platform_01` |  |
| `Bld_Corp_Radar_01` |  |
| `Bld_Corp_Wall_01` |  |
| `Bld_Corp_Wall_01_Half_01` |  |
| `Bld_Corp_Wall_01_Half_02` |  |
| `Bld_Corp_Wall_01_Ramp_01` |  |
| `Bld_Corp_Wall_02` |  |
| `Bld_Corp_Wall_03` |  |
| `Bld_Corp_Wall_04` |  |
| `Bld_Corp_Wall_Gate_01` |  |
| `Bld_Corp_Wall_Tower_01` |  |
| `Bld_Corp_Wall_Tower_Corner_01` |  |

### Pods, habs, corridors, airlocks (65)

| model | placed |
|---|---|
| `Bld_Pod_Air_Lock_01` |  |
| `Bld_Pod_Air_Lock_02` |  |
| `Bld_Pod_Base_01` |  |
| `Bld_Pod_Base_02` |  |
| `Bld_Pod_Base_03` |  |
| `Bld_Pod_Base_04` |  |
| `Bld_Pod_Corridor_Round_01` |  |
| `Bld_Pod_Corridor_Round_02` |  |
| `Bld_Pod_Corridor_Round_03` |  |
| `Bld_Pod_Corridor_Round_04` |  |
| `Bld_Pod_Corridor_Round_05` |  |
| `Bld_Pod_Corridor_Round_Connector_01` |  |
| `Bld_Pod_Corridor_Round_Door_Single_01` |  |
| `Bld_Pod_Corridor_Round_End_01` |  |
| `Bld_Pod_Corridor_Round_End_02` |  |
| `Bld_Pod_Corridor_Round_Ramp_01` |  |
| `Bld_Pod_Corridor_Round_Support_01` |  |
| `Bld_Pod_Corridor_Square_01` |  |
| `Bld_Pod_Corridor_Square_02` |  |
| `Bld_Pod_Corridor_Square_03` |  |
| `Bld_Pod_Corridor_Square_04` |  |
| `Bld_Pod_Corridor_Square_05` |  |
| `Bld_Pod_Corridor_Square_Connector_01` |  |
| `Bld_Pod_Corridor_Square_Door_Double_01` |  |
| `Bld_Pod_Corridor_Square_Door_Single_01` |  |
| `Bld_Pod_Corridor_Square_End_01` |  |
| `Bld_Pod_Corridor_Square_End_02` |  |
| `Bld_Pod_Corridor_Square_Ramp_01` |  |
| `Bld_Pod_Corridor_Switch_Connector_01` |  |
| `Bld_Pod_Hab_Large_01` |  |
| `Bld_Pod_Hab_Large_02` |  |
| `Bld_Pod_Hab_Small_01` |  |
| `Bld_Pod_Hab_Small_02` |  |
| `Bld_Pod_Hab_Small_03` |  |
| `Bld_Pod_Hab_Small_04` |  |
| `Bld_Pod_Hab_Small_05` |  |
| `Bld_Pod_Hub_01` |  |
| `Bld_Pod_Hub_02` |  |
| `Bld_Pod_Hub_03` |  |
| `Bld_Pod_Pad_01` |  |
| `Bld_Pod_Ramp_01` |  |
| `Bld_Pod_Ramp_02` |  |
| `Bld_Pod_Research_01` |  |
| `Bld_Pod_Research_02` |  |
| `Bld_Pod_Research_03` |  |
| `Bld_Pod_Research_04` |  |
| `Bld_Pod_Research_05` |  |
| `Bld_Pod_Research_06` |  |
| `Bld_Pod_Research_07` |  |
| `Bld_Pod_Research_08` |  |
| `Bld_Pod_Silo_01` |  |
| `Bld_Pod_Silo_02` |  |
| `Bld_Pod_Silo_03` |  |
| `Bld_Pod_Silo_04` |  |
| `Bld_Pod_Silo_05` |  |
| `Bld_Pod_Silo_06` |  |
| `Bld_Pod_Silo_07` |  |
| `Bld_Pod_Silo_08` |  |
| `Bld_Pod_Support_01` |  |
| `Bld_Pod_Support_02` |  |
| `Bld_Pod_Support_03` |  |
| `Prop_Pod_Pipe_01` |  |
| `Prop_Pod_Pipe_01_Connector_01` |  |
| `Prop_Pod_Pipe_01_Connector_02` |  |
| `Prop_Pod_Pipe_01_End_01` |  |

### City life (holo signs, vending, furniture, gadgets) (60)

| model | placed |
|---|---|
| `Prop_Bed_Double_01` |  |
| `Prop_Bed_Single_01` |  |
| `Prop_Billboard_01` |  |
| `Prop_Billboard_02` |  |
| `Prop_Billboard_03` |  |
| `Prop_Billboard_04` |  |
| `Prop_Billboard_05` |  |
| `Prop_Billboard_06` |  |
| `Prop_Billboard_07` |  |
| `Prop_Billboard_08` |  |
| `Prop_Billboard_09` |  |
| `Prop_Billboard_10` |  |
| `Prop_Billboard_11` |  |
| `Prop_Billboard_Large_01` |  |
| `Prop_Billboard_Large_02` |  |
| `Prop_CardReader_01` |  |
| `Prop_Cash_Register_01` |  |
| `Prop_GrenadeLauncher_01` |  |
| `Prop_Holosign_SynKyng_01` |  |
| `Prop_Holosign_SynKyng_01_Bottles_01` |  |
| `Prop_Holosign_SynKyng_01_Head_01` |  |
| `Prop_Holosign_SynKyng_01_Stars_01` |  |
| `Prop_HoverPad_01` |  |
| `Prop_PDA_01` |  |
| `Prop_Projection_Table_01` |  |
| `Prop_Sofa_01` |  |
| `Prop_SwipeCard_01` |  |
| `Prop_SwipeCard_02` |  |
| `Prop_Symbol_01` |  |
| `Prop_Symbol_02` |  |
| `Prop_Symbol_03` |  |
| `Prop_Symbol_04` |  |
| `Prop_Symbol_05` |  |
| `Prop_Symbol_06` |  |
| `Prop_Symbol_07` |  |
| `Prop_Symbol_08` |  |
| `Prop_Symbol_09` |  |
| `Prop_Symbol_10` |  |
| `Prop_Symbol_11` |  |
| `Prop_Symbol_12` |  |
| `Prop_Symbol_13` |  |
| `Prop_Symbol_14` |  |
| `Prop_Symbol_15` |  |
| `Prop_Symbol_16` |  |
| `Prop_Symbol_17` |  |
| `Prop_Symbol_18` |  |
| `Prop_Symbol_19` |  |
| `Prop_Symbol_20` |  |
| `Prop_Symbol_21` |  |
| `Prop_Symbol_22` |  |
| `Prop_Syncola_Can_01` |  |
| `Prop_Syncola_Can_02` |  |
| `Prop_Syncola_Can_Stack_01` |  |
| `Prop_Syncola_Can_Stack_02` |  |
| `Prop_Syncola_Can_Stack_03` |  |
| `Prop_Vending_Machine_01` |  |
| `Prop_Vending_Machine_02` |  |
| `Prop_Vending_Machine_03` |  |
| `Prop_Vending_Machine_04` |  |
| `Prop_Vending_Machine_05` |  |

### Military hardware, ships (20)

| model | placed |
|---|---|
| `Prop_Turret_Large_01` |  |
| `Prop_Turret_Large_02` |  |
| `Prop_Turret_Large_03` |  |
| `Prop_Turret_Medium_01` |  |
| `Ship_Block_01` |  |
| `Ship_Block_02` |  |
| `Ship_Block_03` |  |
| `Ship_Block_04` |  |
| `Veh_DropShip_01` |  |
| `Veh_HoverCraft_01` |  |
| `Veh_HoverTank_01` |  |
| `Veh_HoverTank_01_Base` |  |
| `Veh_HoverTank_02` |  |
| `Veh_HoverTank_02_Base` |  |
| `Veh_HoverTank_03` |  |
| `Veh_Rocket_01` |  |
| `Veh_Turret_Large_01` |  |
| `Veh_Turret_Large_02` |  |
| `Veh_Turret_Large_03` |  |
| `Veh_Turret_Medium_01` |  |

## Other future zones

_alien flora and terrain, other factions_

### Alien terrain, artifacts and ruins (92)

| model | placed |
|---|---|
| `Env_Artifact_AlienRuin_01` |  |
| `Env_Artifact_AlienRuin_02` |  |
| `Env_Artifact_AlienRuin_03` |  |
| `Env_Artifact_AlienRuin_04` |  |
| `Env_Artifact_AlienRuin_05` |  |
| `Env_Artifact_AlienRuin_06` |  |
| `Env_Artifact_AlienRuin_07` |  |
| `Env_Artifact_AlienRuin_08` |  |
| `Env_Artifact_AlienRuin_09` |  |
| `Env_Artifact_AlienRuin_10` |  |
| `Env_Artifact_AlienRuin_11` |  |
| `Env_Artifact_AlienRuin_12` |  |
| `Env_Artifact_AlienRuin_22` |  |
| `Env_Artifact_Arm_01` |  |
| `Env_Artifact_Head_01` |  |
| `Env_Artifact_Head_02` |  |
| `Env_Artifact_Head_03` |  |
| `Env_Asteroid_01` |  |
| `Env_Asteroid_02` |  |
| `Env_Blob_01` |  |
| `Env_Blob_02` |  |
| `Env_Blob_03` |  |
| `Env_Blob_04` |  |
| `Env_Blob_05` |  |
| `Env_Blob_06` |  |
| `Env_Core_01` |  |
| `Env_Core_01_Engine_01` |  |
| `Env_Core_Shell_01` |  |
| `Env_Core_Strut_01` |  |
| `Env_Core_Strut_02` |  |
| `Env_Detail_Spikey_01` |  |
| `Env_Detail_Spikey_Group_01` |  |
| `Env_Detail_Spikey_Group_02` |  |
| `Env_Detail_Spire_01` |  |
| `Env_Detail_Spire_02` |  |
| `Env_Detail_Spire_Group_01` |  |
| `Env_Floating_Crystal_01` |  |
| `Env_Floating_Crystal_02` |  |
| `Env_Floating_Rocks_01` |  |
| `Env_Floating_Rocks_02` |  |
| `Env_Floating_Rocks_03` |  |
| `Env_Floating_Rocks_Single_01` |  |
| `Env_Floating_Rocks_Single_02` |  |
| `Env_Floating_Rocks_Single_03` |  |
| `Env_Floating_Rocks_Single_04` |  |
| `Env_Floating_Rocks_Single_05` |  |
| `Env_Floating_Rocks_Single_06` |  |
| `Env_Floating_Rocks_Single_07` |  |
| `Env_Floating_Rocks_Single_08` |  |
| `Env_Floating_Rocks_Spiral_01` |  |
| `Env_Floating_Rocks_Spiral_02` |  |
| `Env_Snow_Pile_01` |  |
| `Env_Snow_Pile_02` |  |
| `Env_Snow_Pile_03` |  |
| `Env_Snow_Pile_04` |  |
| `Env_Snow_Pile_05` |  |
| `Prop_Alien_Letter_01` |  |
| `Prop_Alien_Letter_02` |  |
| `Prop_Alien_Letter_03` |  |
| `Prop_Alien_Letter_04` |  |
| `Prop_Alien_Letter_05` |  |
| `Prop_Alien_Letter_06` |  |
| `Prop_Alien_Letter_07` |  |
| `Prop_Alien_Letter_08` |  |
| `Prop_Alien_Letter_09` |  |
| `Prop_Alien_Letter_10` |  |
| `Prop_Alien_Letter_11` |  |
| `Prop_Alien_Letter_12` |  |
| `Prop_Alien_Letter_13` |  |
| `Prop_Alien_Letter_14` |  |
| `Prop_Alien_Letter_15` |  |
| `Prop_Alien_Letter_16` |  |
| `Prop_Alien_Letter_17` |  |
| `Prop_Alien_Letter_18` |  |
| `Prop_Alien_Letter_19` |  |
| `Prop_Alien_Letter_20` |  |
| `Prop_Alien_Letter_21` |  |
| `Prop_Alien_Letter_22` |  |
| `Prop_Alien_Letter_23` |  |
| `Prop_Alien_Letter_24` |  |
| `Prop_Alien_Letter_25` |  |
| `Prop_Alien_Letter_26` |  |
| `Prop_Alien_Letter_27` |  |
| `Prop_Alien_Letter_28` |  |
| `Prop_Alien_Letter_29` |  |
| `Prop_Alien_Letter_30` |  |
| `Prop_Alien_Letter_31` |  |
| `Prop_Alien_Letter_32` |  |
| `Prop_Alien_Letter_33` |  |
| `Prop_Alien_Letter_34` |  |
| `Prop_Alien_Letter_35` |  |
| `Prop_Alien_Letter_36` |  |

### Alien flora (83)

| model | placed |
|---|---|
| `Env_Grass_01` |  |
| `Env_Grass_02` |  |
| `Env_Grass_03` |  |
| `Env_Grass_04` |  |
| `Env_Grass_05` |  |
| `Env_Plant_Balloon_01` |  |
| `Env_Plant_Balloon_02` |  |
| `Env_Plant_Balloon_03` |  |
| `Env_Plant_Balloon_04` |  |
| `Env_Plant_Balloon_Group_01` |  |
| `Env_Plant_Balloon_Group_02` |  |
| `Env_Plant_Balloon_Group_03` |  |
| `Env_Plant_Balloon_Tall_01` |  |
| `Env_Plant_Balloon_Tall_02` |  |
| `Env_Plant_Bulb_01` |  |
| `Env_Plant_Bulb_02` |  |
| `Env_Plant_Cactus_01` |  |
| `Env_Plant_Cactus_02` |  |
| `Env_Plant_Cactus_03` |  |
| `Env_Plant_Coral_01` |  |
| `Env_Plant_Coral_02` |  |
| `Env_Plant_Coral_03` |  |
| `Env_Plant_Fern_01` |  |
| `Env_Plant_Fern_02` |  |
| `Env_Plant_Fester_01` |  |
| `Env_Plant_Fester_02` |  |
| `Env_Plant_Fester_03` |  |
| `Env_Plant_Fester_04` |  |
| `Env_Plant_Flower_01` |  |
| `Env_Plant_Flower_02` |  |
| `Env_Plant_Flower_03` |  |
| `Env_Plant_Flower_Large_01` |  |
| `Env_Plant_Flower_Large_02` |  |
| `Env_Plant_Flower_Large_03` |  |
| `Env_Plant_Flower_Large_Pod_01` |  |
| `Env_Plant_Flower_Large_Pod_02` |  |
| `Env_Plant_Grass_Flower_01` |  |
| `Env_Plant_Grass_Flower_02` |  |
| `Env_Plant_Grass_Flower_03` |  |
| `Env_Plant_Hallowed_01` |  |
| `Env_Plant_Hallowed_02` |  |
| `Env_Plant_Hallowed_03` |  |
| `Env_Plant_Kelp_01` |  |
| `Env_Plant_Kelp_02` |  |
| `Env_Plant_Kelp_03` |  |
| `Env_Plant_Kelp_04` |  |
| `Env_Plant_Kelp_05` |  |
| `Env_Plant_Kelp_06` |  |
| `Env_Plant_Large_Spiral_01` |  |
| `Env_Plant_Large_Spiral_02` |  |
| `Env_Plant_Large_Spiral_03` |  |
| `Env_Plant_Large_Spiral_04` |  |
| `Env_Plant_Large_Spiral_Preset_01` |  |
| `Env_Plant_Large_Spiral_Preset_02` |  |
| `Env_Plant_Large_Spiral_Preset_03` |  |
| `Env_Plant_Large_Spiral_Preset_04` |  |
| `Env_Plant_Mushroom_01` |  |
| `Env_Plant_Mushroom_02` |  |
| `Env_Plant_Mushroom_03` |  |
| `Env_Plant_Palm_01` |  |
| `Env_Plant_Palm_02` |  |
| `Env_Plant_Palm_03` |  |
| `Env_Plant_Pinecone_01` |  |
| `Env_Plant_Pinecone_02` |  |
| `Env_Plant_Pinecone_03` |  |
| `Env_Plant_Shrub_01` |  |
| `Env_Plant_Shrub_02` |  |
| `Env_Plant_Small_01` |  |
| `Env_Plant_Small_02` |  |
| `Env_Plant_Small_03` |  |
| `Env_Plant_Spikey_01` |  |
| `Env_Plant_Spikey_02` |  |
| `Env_Plant_Spikey_03` |  |
| `Env_Plant_Succulent_Large_01` |  |
| `Env_Plant_Succulent_Large_02` |  |
| `Env_Plant_Tall_01` |  |
| `Env_Plant_Tall_02` |  |
| `Env_Plant_Tall_03` |  |
| `Env_Plant_Tall_04` |  |
| `Generic_Tree_01` |  |
| `Generic_Tree_02` |  |
| `Generic_Tree_03` |  |
| `Generic_Tree_04` |  |

### Alien street food (other factions) (6)

| model | placed |
|---|---|
| `Prop_Vendor_Bug_01` |  |
| `Prop_Vendor_Bug_02` |  |
| `Prop_Vendor_Bug_03` |  |
| `Prop_Vendor_Bug_04` |  |
| `Prop_Vendor_Tentacle_01` |  |
| `Prop_Vendor_Tentacle_02` |  |

## Not world dressing

_characters and weapons (v7 creator / gear), placeholders, skies and effects_

### Characters, weapons, technical (177)

| model | placed |
|---|---|
| `Chr_Attach_Backpack_Cage_01` |  |
| `Chr_Attach_Backpack_Cloth_01` |  |
| `Chr_Attach_Backpack_Cloth_02` |  |
| `Chr_Attach_Backpack_Large_01` |  |
| `Chr_Attach_Backpack_Metal_01` |  |
| `Chr_Attach_Backpack_Tanks_01` |  |
| `Chr_Attach_Beard_01` |  |
| `Chr_Attach_Beard_02` |  |
| `Chr_Attach_Beard_03` |  |
| `Chr_Attach_Beard_04` |  |
| `Chr_Attach_Bottle_01` |  |
| `Chr_Attach_Chef_Hat_01` |  |
| `Chr_Attach_Chef_Pouch_01` |  |
| `Chr_Attach_Chef_Tank_01` |  |
| `Chr_Attach_Chef_Tool_01` |  |
| `Chr_Attach_Chef_Tool_02` |  |
| `Chr_Attach_Chef_Tool_03` |  |
| `Chr_Attach_Chef_Tool_04` |  |
| `Chr_Attach_ChestPlate_01` |  |
| `Chr_Attach_GasMask_Thin_01` |  |
| `Chr_Attach_Goggles_Strap_01` |  |
| `Chr_Attach_Grenade_Smoke_01` |  |
| `Chr_Attach_Hair_Female_01` |  |
| `Chr_Attach_Hair_Female_02` |  |
| `Chr_Attach_Hair_Female_03` |  |
| `Chr_Attach_Hair_Female_04` |  |
| `Chr_Attach_Hair_Male_01` |  |
| `Chr_Attach_Hair_Male_02` |  |
| `Chr_Attach_Hair_Male_03` |  |
| `Chr_Attach_Hair_Male_04` |  |
| `Chr_Attach_Hat_01` |  |
| `Chr_Attach_Hat_02` |  |
| `Chr_Attach_Hat_03` |  |
| `Chr_Attach_Hat_04` |  |
| `Chr_Attach_Head_Mask_01` |  |
| `Chr_Attach_Head_Mask_02` |  |
| `Chr_Attach_Helmet_01` |  |
| `Chr_Attach_Helmet_02` |  |
| `Chr_Attach_Helmet_03` |  |
| `Chr_Attach_Helmet_04` |  |
| `Chr_Attach_Helmet_05` |  |
| `Chr_Attach_Helmet_Space_01` |  |
| `Chr_Attach_Helmet_Space_02` |  |
| `Chr_Attach_Helmet_Space_03` |  |
| `Chr_Attach_Helmet_Space_04` |  |
| `Chr_Attach_Helmet_Space_05` |  |
| `Chr_Attach_Helmet_Space_06` |  |
| `Chr_Attach_Neck_Mask_01` |  |
| `Chr_Attach_Patch_Ammo_01` |  |
| `Chr_Attach_Patch_Medic_01` |  |
| `Chr_Attach_Patch_Repair_01` |  |
| `Chr_Attach_Pouch_01` |  |
| `Chr_Attach_Pouch_02` |  |
| `Chr_Attach_Pouch_03` |  |
| `Chr_Attach_Pouch_04` |  |
| `Chr_Attach_Pouch_05` |  |
| `Chr_Attach_Pouch_06` |  |
| `Chr_Attach_Pouch_07` |  |
| `Chr_Attach_Pouch_Ammo_01` |  |
| `Chr_Attach_Pouch_Mag_01` |  |
| `Chr_Attach_Pouch_Mag_02` |  |
| `Chr_Attach_Pouch_Mag_03` |  |
| `Chr_Attach_Pouch_Medic_01` |  |
| `Chr_Attach_Pouch_Repair_01` |  |
| `Chr_Attach_Shoulder_Large_L_01` |  |
| `Chr_Attach_Shoulder_Large_L_02` |  |
| `Chr_Attach_Shoulder_Small_L_01` |  |
| `Chr_Attach_Shoulder_Small_R_01` |  |
| `Chr_Attach_VR_01` |  |
| `Chr_Attach_VR_01_Hair_01` |  |
| `Chr_Attach_VR_01_Hair_02` |  |
| `Chr_Attach_VR_02` |  |
| `Chr_Attach_VR_02_Hair_01` |  |
| `Chr_Attach_VR_02_Hair_02` |  |
| `Chr_Attach_VR_03` |  |
| `Chr_Attach_VR_03_Hair_01` |  |
| `Chr_Attach_VR_03_Hair_02` |  |
| `Chr_Attach_VR_04` |  |
| `Chr_Attach_VR_05` |  |
| `Env_CloudRing_01` |  |
| `Env_CloudRing_02` |  |
| `FX_Skydome_01` |  |
| `FX_Skydome_Planet_01` |  |
| `FX_Skydone_Sun_01` |  |
| `Generic_CloudRing_01` |  |
| `Generic_CloudRing_02` |  |
| `Generic_CloudRing_03` |  |
| `Generic_Cloud_01` |  |
| `Generic_Cloud_02` |  |
| `Generic_Cloud_03` |  |
| `Generic_Cloud_04` |  |
| `Generic_Cloud_05` |  |
| `Generic_Ground_01` |  |
| `Generic_Ground_02` |  |
| `Generic_Ground_03` |  |
| `Generic_Ground_Flat_01` |  |
| `Generic_Ground_Tile_01` |  |
| `Generic_Ground_Tile_2` |  |
| `Generic_SkyDome_01` |  |
| `Generic_SkyDome_02` |  |
| `Gerneric_Grass_Patch_01` |  |
| `Gerneric_Grass_Patch_02` |  |
| `Gerneric_Grass_Patch_03` |  |
| `PropBillboard_10` |  |
| `Wep_Alien_01` |  |
| `Wep_Alien_02` |  |
| `Wep_Alien_03` |  |
| `Wep_Alien_04` |  |
| `Wep_Assault_01` |  |
| `Wep_Assault_02` |  |
| `Wep_Assault_03` |  |
| `Wep_BigAxe_01` |  |
| `Wep_BigAxe_02` |  |
| `Wep_BigAxe_03` |  |
| `Wep_BigAxe_04` |  |
| `Wep_BigAxe_05` |  |
| `Wep_BigAxe_06` |  |
| `Wep_BigAxe_07` |  |
| `Wep_Dagger_01` |  |
| `Wep_Dagger_02` |  |
| `Wep_Dagger_03` |  |
| `Wep_Dagger_04` |  |
| `Wep_Dagger_05` |  |
| `Wep_Dagger_06` |  |
| `Wep_Dagger_07` |  |
| `Wep_Hammer_01` |  |
| `Wep_Hammer_02` |  |
| `Wep_Hammer_03` |  |
| `Wep_Heavy_01` |  |
| `Wep_Heavy_02` |  |
| `Wep_Heavy_03` |  |
| `Wep_Launcher_01` |  |
| `Wep_Launcher_02` |  |
| `Wep_Launcher_03` |  |
| `Wep_Missile_01` |  |
| `Wep_Pistol_01` |  |
| `Wep_Pistol_02` |  |
| `Wep_Pistol_03` |  |
| `Wep_Pistol_04` |  |
| `Wep_Pistol_05` |  |
| `Wep_Pistol_06` |  |
| `Wep_SMG_01` |  |
| `Wep_SMG_02` |  |
| `Wep_SMG_03` |  |
| `Wep_Scope_Alien_01` |  |
| `Wep_Scope_Small_01` |  |
| `Wep_Scope_Small_02` |  |
| `Wep_Scope_Small_03` |  |
| `Wep_Scope_Sniper_01` |  |
| `Wep_Scope_Sniper_02` |  |
| `Wep_Scope_Sniper_03` |  |
| `Wep_Scope_Unique_01` |  |
| `Wep_Shield_01` |  |
| `Wep_Shield_02` |  |
| `Wep_Shield_03` |  |
| `Wep_Shield_04` |  |
| `Wep_Shield_05` |  |
| `Wep_Shotgun_01` |  |
| `Wep_Shotgun_01_Shell_01` |  |
| `Wep_Shotgun_02` |  |
| `Wep_Shotgun_03` |  |
| `Wep_SmallAxe_01` |  |
| `Wep_SmallAxe_02` |  |
| `Wep_SmallAxe_03` |  |
| `Wep_SmallAxe_04` |  |
| `Wep_SmallAxe_05` |  |
| `Wep_Sniper_01` |  |
| `Wep_Sniper_02` |  |
| `Wep_Sniper_03` |  |
| `Wep_Sword_01a` |  |
| `Wep_Sword_02` |  |
| `Wep_Sword_03` |  |
| `Wep_Sword_04` |  |
| `Wep_Sword_05` |  |
| `Wep_Sword_06` |  |
| `Wep_Sword_07` |  |
| `Wep_Sword_08` |  |

## Rebuild

```
blender -b assets/models/hollowfront_outpost.blend --python tools/blender/scifi_worlds_dress.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/scifi_worlds_dress.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
blender -b assets/models/hollowfront_outpost.blend --python tools/blender/outpost_export.py
blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_export.py
godot --headless --path . --import      (force: delete .godot/imported/<glb>-*.md5 and touch the .glb)
godot --headless --path . -s res://tools/build_seats.gd
godot --headless --path . -s res://tools/bake_navmesh.gd
godot --headless --path . -s res://tools/build_outpost_test.gd
godot --headless --path . -s res://tools/place_mobs.gd
godot --headless --path . -s res://tools/build_outpost_test.gd
godot --path . -s res://tools/render_zone_map.gd
godot --path . --resolution 1920x1080 -s res://tools/scifi_world_shots.gd -- res://assets/renders/world/scifi_worlds after
python tools/scifi_worlds_catalog.py
```

The dressing pass refuses to run twice on a dressed .blend. To change a placement, edit the .blend by hand, or
`git checkout` the .blend and re-run the pass with its lists changed.

104 placements in all.
