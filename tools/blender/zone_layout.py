## The Ashen Reaches' layout: the three quest hubs, the sites each one sends you to, and the roads between them
## (docs/LEVELING.md). Blender XY metres, station at the origin, +y north (Godot: x, z = -y). Shared by zone_terrain.py
## (the zone's extent, the roads it flattens, the flat ground it keeps round the sites), zone_pois.py, zone_buildings.py
## and zone_field_hubs.py, so a site moved here moves everywhere. data/leveling.json (the areas' centres, Godot) and
## tools/place_mobs.gd ROADS (Godot) follow it by hand.
##
##   Ashfall Station (levels 1-4): the near desert -- the Gate Wastes outside the east gate, the Worker Camp.
##   Breaker's Yard (levels 4-8, west, ~235 m out on the west road): a fortified camp of scrappers and ship-breakers.
##       Its region: the Supply Camp (on the west road), the Old Relay Station, the Dry Reservoir and Pump Station 3
##       (south-west), the Mining Rig and the Hauler Wreck (north-west), the Sensor Array on its rise (west, the road's
##       end) and Kassius' rig in the south-west canyon.
##   Waystation Four (levels 8-13, east, ~325 m out beyond the crevasse): an old Kessler roadside post the Watch and a
##       handful of Ashfall people took back and walled in. Its region: the Foundry, the Ashwright Workers' Block
##       (north-east), the Quarantine Clinic (south-east), the Ash Dunes, Perimeter's Edge, The Breach and the Underdeep.

## The zone's extent: terrain to +-EXTENT_X / +-EXTENT_Y, the boundary cliffs rising over the last 28..8 m of it, the
## invisible walls just inside their crests. (It was +-300 m square before the hubs were spread out.)
EXTENT_X, EXTENT_Y = 420.0, 300.0

STATION = (-3.0, 2.0)
## the hubs (their centres; the camps' layouts are in zone_field_hubs.py)
YARD = (-235.0, 10.0)
WAYSTATION = (315.0, 70.0)
## Breaker's Yard's sites
SUPPLY_CAMP = (-160.0, 20.0)
RELAY_STATION = (-140.0, 70.0)
MINING_RIG = (-262.0, 140.0)
HAULER = (-350.0, 118.0)
SENSOR_ARRAY = (-340.0, 30.0)
PUMP_STATION = (-334.0, -108.0)
PUMP_FACING = (-280.0, -60.0)          # the pump hall's front (and its dry reservoir below the embankment) faces this way
KASSIUS_RIG = (-213.0, -132.0)
## Waystation Four's sites (the Foundry's hall and stacks stand in the outpost .blend at (165, 88); the crevasse, the
## cave descent and the Underdeep are zone_terrain.py's / cave_underdeep.py's)
FOUNDRY_HALL = (165.0, 88.0)
WORKERS_BLOCK = (352.0, 168.0)
WORKERS_BLOCK_FACING = (318.0, 120.0)
CLINIC = (358.0, -52.0)
CLINIC_FACING = (322.0, 0.0)
PERIMETER_EDGE = (250.0, -7.0)
## the station's own near desert
WORKER_CAMP = (78.0, -72.0)

## Road centrelines: draped strips over the local terrain (+-200 m), flattened into the ground in the zone ring.
ROADS = {
    # the mining road: out of the north gate and round to the Mining Rig, north-west in the yard's country
    "North_MiningRig": [(2, 28.6), (0, 60), (-14, 100), (-48, 126), (-108, 140), (-176, 146), (-240, 142)],
    # the west road: the west gate -> the Supply Camp -> Breaker's Yard's east gate ...
    "West_Yard": [(-41.2, 8), (-80, 10), (-140, 14), (-200, 13), (-216, 11)],
    # ... and on from its west gate up the rise to the Sensor Array
    "West_SensorArray": [(-254, 12), (-282, 18), (-310, 26), (-340, 30)],
    "SouthWest_Kassius": [(-120, 13), (-150, -40), (-180, -95), (-200, -116), (-210, -128)],
    # tracks out of the yard: south-west to the dry reservoir, north-west from the Mining Rig to the hauler
    "Track_Reservoir": [(-238, -6), (-252, -38), (-276, -62), (-296, -76)],
    "Track_Hauler": [(-276, 138), (-306, 130), (-334, 122)],
    "Spur_WorkerCamp": [(72, -10), (76, -40), (78, -64)],
    "Spur_Foundry": [(118, -10), (134, 22), (149, 52)],
    # the Foundry spur runs on east, north of the crevasse, to Waystation Four's west gate
    "East_Waystation": [(149, 52), (184, 68), (228, 78), (272, 78), (298, 71)],
    # tracks out of the waystation: north to the Workers' Block, south (east of the crevasse) to the Clinic
    "Track_WorkersBlock": [(316, 86), (322, 112), (336, 140)],
    "Track_Clinic": [(316, 54), (322, 26), (334, -18)],
}
## The main road east of the gate (zone_pois.py adds its beacons; the local terrain's own height function flattens it).
MAIN_ROAD = [(26, -7), (252, -7)]

## Ground kept free of mesas round the hubs and the sites built on it (centre, radius): zone_terrain.py damps its mesa
## noise there, so nothing new lands on a 9 m rock step.
CLEAR = [(YARD, 46.0), (WAYSTATION, 44.0), (SUPPLY_CAMP, 30.0), (MINING_RIG, 34.0), (HAULER, 36.0), (PUMP_STATION, 40.0),
         ((-300.0, -78.0), 32.0), (WORKERS_BLOCK, 30.0), (CLINIC, 30.0)]
