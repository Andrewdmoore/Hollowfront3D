## Ashen Reaches: roads, beacons, ridges, the 8 points of interest, markers and the zone boundary.
## Blender XY metres, station at the origin, gate at (33.5, -8), main road along y = -7 (east). The station's other gates
## (tools/blender/station_v2.py): north (2, 28) for the mining road (round to the Mining Rig, north-west), west (-40, 8)
## for the west road to Breaker's Yard. Where the sites stand and how the roads run: zone_layout.py.
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())
rng = np.random.default_rng(2026)
MK = "Zone_Markers"

# ======================================================================= start clean (re-runnable: a road, beacon, rock or prop
# this run doesn't make again -- the old south road to the hauler, beacons past a shorter road's end -- doesn't linger)
for c in ("Zone_Roads", "Zone_Beacons", "Zone_Ridges", "Zone_Boundary", "POI_SupplyCamp", "POI_WorkerCamp", "POI_Foundry",
          "POI_MiningRig", "POI_Hauler", "POI_SensorArray", "POI_PerimeterEdge", "POI_KassiusRig"):
    if c in bpy.data.collections:
        for o in list(bpy.data.collections[c].objects):
            remove(o.name)

# ======================================================================= roads (+ beacons)
RC, BC = "Zone_Roads", "Zone_Beacons"
# ROADS (zone_layout.py): draped strips over the local terrain; they continue into the zone ring, where the ground is
# flattened. The roads into the hubs stop at their gates (zone_field_hubs.py builds the camps).
road_pts = {}
for nm, pts in ROADS.items():
    _, P = road_strip(f"Road_{nm}_NoCol", pts, RC)
    road_pts[nm] = P
n_beacons = 0
for nm, P in road_pts.items():
    if nm.startswith("Track_"):
        continue                                          # (dirt tracks: no beacons)
    n_beacons += beacons_along(P, BC, every=24.0, start=14.0 if nm.startswith(("North", "South", "West_Yard")) else 10.0)
# main road east of the existing beacons (x 40..124 every 14 m on the south edge): continue to the far end,
# the last ones near Perimeter's Edge knocked over and dark
for x in range(138, 252, 14):
    beacon(x, -12.4 + rng.uniform(-0.3, 0.3), BC, lit=((x - 138) // 14) % 2 == 0 and x < 220, broken=x >= 234)
    n_beacons += 1

AVOID = [(SUPPLY_CAMP, 22), (WORKER_CAMP, 18), ((153, 63), 30), (MINING_RIG, 26), (HAULER, 30), (SENSOR_ARRAY, 30),
         (PERIMETER_EDGE, 26), (KASSIUS_RIG, 18), ((0, 0), 45), ((47, -19), 10), (YARD, 40), (WAYSTATION, 40),
         (RELAY_STATION, 22), (PUMP_STATION, 40), ((-300.0, -78.0), 26), (WORKERS_BLOCK, 26), (CLINIC, 26)]
for P in road_pts.values():
    for p in P[::6]:
        AVOID.append(((p.x, p.y), 7.0))
for x in range(26, 260, 6):
    AVOID.append(((x, -7), 9.0))

# ======================================================================= rock ridges (break sightlines in the inner area)
RG = "Zone_Ridges"
ridges = 0
for pts, n in [([(-55, 55), (-85, 80), (-105, 100)], 12), ([(55, 110), (85, 125), (110, 140)], 11),
               ([(-65, -55), (-90, -78), (-112, -98)], 12), ([(95, -105), (120, -118), (150, -128)], 10),
               ([(-150, 115), (-165, 135), (-180, 160)], 9), ([(-60, -150), (-90, -165), (-115, -185)], 10),
               ([(175, 150), (190, 170)], 6), ([(60, 40), (68, 60)], 5), ([(-45, 125), (-60, 140)], 5),
               # the far reaches either side (the zone grew east-west when the hubs were spread out)
               ([(-286, 64), (-300, 82), (-318, 96)], 8), ([(-392, -40), (-384, -70), (-372, -96)], 8),
               ([(286, 150), (300, 168), (310, 190)], 7), ([(376, 64), (384, 92), (382, 120)], 8)]:
    ridges += ridge(pts, RG, rng, n, avoid=AVOID)

# ======================================================================= (1) Supply Route Drone Camp (east, on the main road)
# (each point of interest draws from its own seeded stream: a road or ridge added above doesn't re-roll its props)
rng = np.random.default_rng(2026_01)
C1 = "POI_SupplyCamp"
SX, SY = SUPPLY_CAMP


def road_dist(x, y):
    """distance from (x, y) to the nearest road centreline"""
    best = 1e9
    for P in road_pts.values():
        for a, b in zip(P[:-1], P[1:]):
            ab = b - a
            t = max(0.0, min(1.0, (Vector((x, y)) - a).dot(ab) / max(ab.length_squared, 1e-9)))
            best = min(best, (Vector((x, y)) - (a + ab * t)).length)
    return best


F1 = Frame((SX, SY, ground_avg(SX, SY, 6)), 0)
# overturned supply crawler: on its side, north of the road
cz = ground_min(SX - 4, SY + 10, 5) - 0.2
CR = Frame((SX - 4, SY + 10, cz), D(12))
crawler_body = [box(-6.0, 4.0, 0.0, 2.4, 0.0, 3.0), box(4.0, 7.2, 0.2, 2.6, 0.0, 2.6)]          # cargo bed + cab (lying on side)
obj("SupplyCamp_Crawler_Hull", crawler_body, "olive", C1, CR, rusty=True)
obj("SupplyCamp_Crawler_Cab_Glass", [box(6.0, 7.0, 2.6, 2.65, 0.5, 2.2)], "glass_dark", C1, CR)
wheels = [cylz(x, 3.0, 0.4, 1.0, 0.75, 10) for x in (-4.5, -1.5, 1.5, 5.5)] + [cylz(x, 3.0, 2.2, 2.8, 0.75, 10) for x in (-4.5, -1.5, 1.5, 5.5)]
obj("SupplyCamp_Crawler_Wheels", wheels, "dark_metal", C1, CR)
obj("SupplyCamp_Crawler_Stripe", [box(-6.0, 4.0, -0.02, 0.0, 1.2, 1.6)], "hazard", C1, CR)
# spilled cargo
for k in range(14):
    x, y = SX + rng.uniform(-14, 10), SY + rng.uniform(-6, 16)
    if road_dist(x, y) < 3.0:
        continue
    s = rng.uniform(0.6, 1.3)
    obj(f"SupplyCamp_Crate_{k + 1:02d}", [cbox(0, 0, s * 0.45, s * 1.1, s * 0.9, s * 0.9)], rng.choice(["olive", "rust", "wood", "ash_grey_dark"]),
        C1, WORLD, (x, y, ground(x, y) - 0.05), rng.uniform(0, 6.28), rusty=True)
# defensive barriers in a broken ring, taken over by the drones (red tap lights bolted on)
bar, taps = [], []
for k in range(11):
    a = D(15 + k * 30 + rng.uniform(-6, 6))
    if 255 <= math.degrees(a) % 360 <= 290 or 65 <= math.degrees(a) % 360 <= 110:
        continue                                          # gaps where the road runs through
    x, y = SX + 15 * math.cos(a), SY + 13 * math.sin(a)
    if road_dist(x, y) < 3.5:
        continue                                          # (and where the west road runs through)
    zb = ground(x, y) - 0.1
    BF = Frame((x, y, zb), a + D(90))
    obj(f"SupplyCamp_Barrier_{k + 1:02d}", [prism([(-1.6, -0.45), (1.6, -0.45), (1.6, 0.45), (-1.6, 0.45)], 0, 0.3),
                                             prism([(-1.6, -0.2), (1.6, -0.2), (1.6, 0.2), (-1.6, 0.2)], 0.3, 1.05)], "concrete", C1, BF, rusty=True)
    obj(f"SupplyCamp_Barrier_{k + 1:02d}_Stripe", [box(-1.6, 1.6, -0.205, -0.2, 0.55, 0.75)], "hazard", C1, BF)
    obj(f"SupplyCamp_Barrier_{k + 1:02d}_DroneTap", [box(-0.15, 0.15, 0.2, 0.32, 0.75, 0.95)], "dark_metal", C1, BF)
    obj(f"SupplyCamp_Barrier_{k + 1:02d}_DroneTap_Eye_NoCol", [box(-0.07, 0.07, 0.32, 0.33, 0.82, 0.9)], "red_optic", C1, BF)
# sandbag nest + a hijacked warning beacon with a red light
for k, (dx, dy) in enumerate([(6, -12), (-10, 12)]):
    x, y = SX + dx, SY + dy
    NF = Frame((x, y, ground(x, y) - 0.1), D(rng.uniform(0, 360)))
    bags = [rotz(cbox(1.6, 0, 0.25 + 0.42 * (j // 6), 0.9, 0.5, 0.42), D(30 * (j % 6) + 15 * (j // 6))) for j in range(12)]
    obj(f"SupplyCamp_Sandbags_{k + 1}", bags, "sand_light", C1, NF)
HF = Frame((SX + 2, SY + 3, ground(SX + 2, SY + 3)), 0)
obj("SupplyCamp_HackedBeacon", [box(-0.1, 0.1, -0.1, 0.1, 0, 3.2), box(-0.4, 0.4, -0.4, 0.4, 0, 0.2)], "dark_metal", C1, HF, rusty=True)
obj("SupplyCamp_HackedBeacon_Lamp", [cylz(0, 0, 3.2, 3.5, 0.18, 8)], "red_optic", C1, HF)
light("Light_SupplyCamp_HackedBeacon", HF, (0, 0, 3.8), 30, (1.0, 0.15, 0.1), coll=C1, radius=0.1)
marker("POI_SupplyCamp", SX, SY, MK)
for k, (dx, dy) in enumerate([(-8, -2), (6, 6), (10, -9), (-3, 13)], 1):
    marker(f"DroneSpawn_SupplyCamp_{k}", SX + dx, SY + dy, MK, kind="SPHERE", size=1.0)

# ======================================================================= (2) Worker tent camp (south-east of the gate campfire)
# (its crews moved out to Breaker's Yard: the tents stand empty, the fire's cold -- a plain location again)
C2 = "POI_WorkerCamp"
WX, WY = WORKER_CAMP
for k, (dx, dy, yaw, tone) in enumerate([(-6, 4, 20, "olive"), (0, 7, -5, "sand_light"), (6, 3, -30, "olive"), (-4, -5, 160, "rust")], 1):
    x, y = WX + dx, WY + dy
    TF = Frame((x, y, ground_min(x, y, 2) - 0.05), D(yaw))
    tent = [prism([(-1.4, 0), (1.4, 0), (0, 1.7)], 0, 1)]
    tent = [(tuple((p[0], p[2] * 3.2 - 1.6, p[1]) for p in tent[0][0]), tent[0][1])]   # stand the triangle up, 3.2 m long
    obj(f"WorkerCamp_Tent_{k}", tent, tone, C2, TF)
    obj(f"WorkerCamp_Tent_{k}_Poles", [cylz(0, y_, 0, 1.75, 0.04, 5) for y_ in (-1.6, 1.6)], "wood_dark", C2, TF)
    obj(f"WorkerCamp_Tent_{k}_Cot", [box(-0.4, 0.4, -1.0, 1.0, 0.0, 0.35)], "ash_grey", C2, TF, at=(0.0, 0.2, 0.0))
CF2 = Frame((WX, WY, ground(WX, WY)), 0)
stones = [cylz(0.7 * math.cos(a), 0.7 * math.sin(a), -0.05, 0.18, 0.16, 6, 0.1) for a in np.linspace(0, 6.28, 9)[:-1]]
obj("WorkerCamp_FirePit", stones, "rock", C2, CF2)
obj("WorkerCamp_FirePit_Ash_NoCol", [cylz(0, 0, -0.02, 0.03, 0.55, 10)], "ash_grey_dark", C2, CF2, dark_variant=True)
obj("WorkerCamp_Table", [box(-1.2, 1.2, -0.5, 0.5, 0.72, 0.78), box(-1.1, -1.0, -0.4, 0.4, 0, 0.72), box(1.0, 1.1, -0.4, 0.4, 0, 0.72)],
    "wood", C2, CF2, (3.0, -2.0, ground(WX + 3, WY - 2) - CF2.o.z))
obj("WorkerCamp_Crates", [cbox(-3.5, -2.5, 0.4, 0.8, 0.8, 0.8), cbox(-3.4, -2.4, 1.1, 0.6, 0.6, 0.6), cbox(-2.5, -3.2, 0.35, 0.9, 0.7, 0.7)], "olive", C2, CF2)
obj("WorkerCamp_Line", [seg((-6, 4, 1.7), (6, 3, 1.7), 0.015, 4)], "ash_grey", C2, CF2)
obj("WorkerCamp_Laundry_NoCol", [box(x - 0.3, x + 0.3, 3.5 - 0.01, 3.5 + 0.01, 1.0, 1.65) for x in (-3, -1.5, 1.2)], "sign_paint", C2, CF2)
obj("WorkerCamp_Lantern", [cylz(0, 0, 0.78, 1.0, 0.07, 6)], "bulb", C2, CF2, (3.0, -2.0, ground(WX + 3, WY - 2) - CF2.o.z))
light("Light_WorkerCamp_Lantern", CF2, (3.0, -2.0, ground(WX + 3, WY - 2) - CF2.o.z + 1.3), 35, (1.0, 0.7, 0.4), coll=C2, radius=0.1)
marker("POI_WorkerCamp", WX, WY, MK)

# ======================================================================= (3) Collapsed Foundry (north-east; the hall + stacks already stand at (165, 88))
rng = np.random.default_rng(2026_03)
C3 = "POI_Foundry"
FF = Frame((165.0, 88.0, 0.0), D(-25))
annex_c = FF.at(0, -27)
pad = sand_pad("Foundry", annex_c.x, annex_c.y, 17.0, 12.0, D(-25), C3)     # flat ground for the walkable ruin
az = pad - 0.25
AF = Frame((annex_c.x, annex_c.y, az), D(-25))         # annex frame: x along the hall, +y towards the hall
# floor slab and broken walls (30 x 20 m; gaps wide enough to walk through)
obj("Foundry_Annex_Floor", [box(-15, 15, -10, 10, -1.5, 0.25)], "concrete", C3, AF, rusty=True)
walls = []
for (x0, x1, y0, y1, h) in [(-15, -6, -10.4, -9.6, 4.5), (-2, 9, -10.4, -9.6, 3.0), (12, 15, -10.4, -9.6, 6.0),     # south (entrance gaps)
                            (-15.4, -14.6, -10, -1, 6.5), (-15.4, -14.6, 3, 10, 2.5),                          # west
                            (14.6, 15.4, -10, 4, 5.0),                                                         # east (gap at the north end)
                            (-15, -4, 9.6, 10.4, 7.0), (3, 15, 9.6, 10.4, 3.5)]:                               # north (gap to the old hall)
    n_ = max(1, int(max(x1 - x0, y1 - y0) / 3))
    for k in range(n_):
        if x1 - x0 > y1 - y0:
            a, b = x0 + (x1 - x0) * k / n_, x0 + (x1 - x0) * (k + 1) / n_
            walls.append(box(a, b, y0, y1, 0, h * rng.uniform(0.55, 1.0)))
        else:
            a, b = y0 + (y1 - y0) * k / n_, y0 + (y1 - y0) * (k + 1) / n_
            walls.append(box(x0, x1, a, b, 0, h * rng.uniform(0.55, 1.0)))
obj("Foundry_Annex_Walls", walls, "ash_grey_dark", C3, AF, rusty=True)
pillars = [box(x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0, rng.uniform(3.5, 8.0)) for x in (-9, 0, 9) for y in (-3.5, 4.5)]
obj("Foundry_Annex_Pillars", pillars, "concrete", C3, AF, rusty=True)
# fallen roof beams and a collapsed gantry lying across the floor
beams = [rotz(rotx(box(-0.3, 0.3, -9, 9, 0, 0.6), D(rng.uniform(-8, 8))), D(rng.uniform(70, 110)), (0, 0, 0)) for _ in range(3)]
beams = [xform(b, Matrix.Translation((x, rng.uniform(-3, 3), 0.25))) for b, x in zip(beams, (-6, 2, 8))]
obj("Foundry_Annex_FallenBeams", beams, "rust", C3, AF)
g = truss(22.0, 1.4, 1.6, 8, 0.08)
g = [xform(rotz(roty(p, D(-9)), D(32)), Matrix.Translation((-11, -6, 0.3))) for p in g]
obj("Foundry_Annex_FallenGantry", g, "dark_metal", C3, AF, rusty=True)
# cold furnaces and crucible
for k, x in enumerate((-8.5, 6.0), 1):
    furn = [cylz(x, 3.0, 0.25, 4.6, 2.0, 12, 1.7), cylz(x, 3.0, 4.6, 6.2, 1.0, 10, 0.7), box(x - 2.2, x + 2.2, 2.6, 3.4, 0.25, 1.0)]
    obj(f"Foundry_Furnace_{k}", furn, "dark_metal", C3, AF, rusty=True)
    obj(f"Foundry_Furnace_{k}_Mouth_NoCol", [box(x - 0.6, x + 0.6, 0.95, 1.0, 0.8, 1.8)], "ash_grey_dark", C3, AF, dark_variant=True)
obj("Foundry_Crucible", [xform(roty(lathe([(0.0, 0.0), (1.1, 0.1), (1.3, 1.4), (1.2, 1.5), (0.0, 1.5)], 10), D(70)), Matrix.Translation((1.5, -5.5, 0.9)))],
    "rust", C3, AF)
# rusted pipe runs along the walls and over the yard
pipes = [cylx(-14.3, 14.3, -9.0, 2.4, 0.22, 8), cylx(-14.3, 6.0, -8.5, 3.3, 0.15, 8),
         xform(cylx(0, 12, 0, 0, 0.3, 8), Matrix.Translation((14.0, 6.0, 3.0))),
         seg((-14.0, 8.5, 0.3), (-14.0, 8.5, 6.0), 0.25, 8), seg((-14.0, 8.5, 6.0), (-6.0, 8.5, 6.4), 0.25, 8),
         xform(rotz(cylx(-4, 4, 0, 0, 0.35, 8), D(17)), Matrix.Translation((4.0, -7.0, 0.55)))]   # a burst pipe on the floor
obj("Foundry_Pipes", pipes, "rust", C3, AF)
rubble = [cbox(rng.uniform(-14, 14), rng.uniform(-9, 9), 0.4, rng.uniform(0.6, 1.6), rng.uniform(0.6, 1.4), rng.uniform(0.3, 0.8)) for _ in range(18)]
obj("Foundry_Rubble", [rotz(r, rng.uniform(0, 3)) for r in rubble], "concrete", C3, AF)
# outer yard: broken perimeter wall stubs and a toppled tank
stubs = []
for k in range(9):
    a = D(200 + k * 18)
    x, y = 22 * math.cos(a), 14 * math.sin(a) - 6
    stubs.append(rotz(box(-2, 2, -0.3, 0.3, -4.0, rng.uniform(0.8, 2.8)), a + D(90), (0, 0, 0)))
    stubs[-1] = xform(stubs[-1], Matrix.Translation((x, y, 0)))
obj("Foundry_Yard_WallStubs", stubs, "ash_grey_dark", C3, AF, rusty=True)
tank_c = AF.at(20, -14)
obj("Foundry_Yard_ToppledTank", [cylx(-4, 4, 0, 1.8, 1.8, 12), cylx(4, 4.4, 0, 1.8, 1.2, 10)], "rust", C3,
    Frame((tank_c.x, tank_c.y, ground_min(tank_c.x, tank_c.y, 3) - 0.4), D(-25 + 40)), rusty=True)
marker("POI_Foundry", annex_c.x, annex_c.y, MK, z=az + 0.25)
for k, (lx, ly) in enumerate([(-9, -3), (8, 5), (0, -16), (18, -6)], 1):
    p = AF.at(lx, ly)
    marker(f"DroneSpawn_Foundry_{k}", p.x, p.y, MK, kind="SPHERE", size=1.0, z=(az + 0.25) if abs(lx) <= 15 and abs(ly) <= 10 else None)

# ======================================================================= (4) Abandoned Mining Rig (north-west, Breaker's Yard's country)
C4 = "POI_MiningRig"
MX, MY = MINING_RIG
pz = sand_pad("MiningRig", MX, MY, 9.0, 8.0, D(15), C4) - 0.4
MF = Frame((MX, MY, pz), D(15))
obj("MiningRig_Pad", [box(-7, 7, -6, 6, -0.6, 0.4)], "concrete", C4, MF, rusty=True)
obj("MiningRig_WellHead", [cylz(0, 0, 0.4, 1.6, 1.3, 10), ring(0, 0, 1.6, 1.9, 0.6, 1.4, 12)], "dark_metal", C4, MF, rusty=True)
obj("MiningRig_WellHead_Hole_NoCol", [cylz(0, 0, 1.9, 1.91, 0.6, 12)], "ash_grey_dark", C4, MF, dark_variant=True)
obj("MiningRig_Winch", [box(3.0, 6.5, -5.5, -1.5, 0.4, 3.4), box(3.2, 6.3, -5.3, -1.7, 3.4, 3.7)], "olive", C4, MF, rusty=True)
obj("MiningRig_WinchDrum", [cylx(1.5, 3.0, -3.5, 1.6, 0.9, 10)], "rust", C4, MF)
# toppled drill tower: a 30 m lattice lying across the dunes from the pad, tilted where it hit
tw = truss(30.0, 2.4, 2.4, 10, 0.1)
tw = [xform(rotz(roty(p, D(-6)), D(-115)), Matrix.Translation((0.8, 1.0, 0.8))) for p in tw]
obj("MiningRig_ToppledTower", tw, "rust", C4, MF)
obj("MiningRig_TowerCrown", [xform(rotz(box(28.5, 31.5, -2.0, 2.0, -0.2, 3.2), D(-115)), Matrix.Translation((0.8, 1.0, -2.0)))], "dark_metal", C4, MF, rusty=True)
obj("MiningRig_DrillString", [xform(rotz(cylx(4, 26, 0, 1.2, 0.18, 8), D(-112)), Matrix.Translation((0, 3.0, -0.3)))], "dark_metal", C4, MF)
# half-buried excavator
ex_c = MF.at(12, 6)
EF = Frame((ex_c.x, ex_c.y, ground(ex_c.x, ex_c.y) - 1.1), D(15 + 140))
obj("MiningRig_Excavator_Tracks", [box(-3.2, 3.2, -2.2, -1.2, 0, 1.2), box(-3.2, 3.2, 1.2, 2.2, 0, 1.2)], "dark_metal", C4,
    Frame((EF.o.x, EF.o.y, EF.o.z), EF.yaw), rusty=True)
obj("MiningRig_Excavator_Body", [box(-2.4, 2.0, -1.8, 1.8, 1.2, 3.0), box(0.4, 2.0, -1.8, -0.2, 3.0, 4.6)], "hazard", C4, EF, rusty=True)
obj("MiningRig_Excavator_CabGlass", [box(0.42, 2.02, -1.82, -0.18, 3.4, 4.4)], "glass_dark", C4, EF)
boom = [xform(roty(box(0, 5.5, -0.35, 0.35, -0.35, 0.35), D(-35)), Matrix.Translation((2.0, 0.6, 3.0))),
        xform(roty(box(0, 4.0, -0.3, 0.3, -0.3, 0.3), D(55)), Matrix.Translation((6.5, 0.6, 6.1)))]
obj("MiningRig_Excavator_Boom", boom, "hazard", C4, EF, rusty=True)
obj("MiningRig_Excavator_Bucket", [xform(roty(prism([(0, -0.8), (1.4, -0.8), (1.4, 0.8), (0, 0.8)], 0, 1.0), D(20)), Matrix.Translation((8.6, 0.0, 2.4)))],
    "dark_metal", C4, EF, rusty=True)
marker("POI_MiningRig", MX, MY, MK, z=pz + 0.4)
for k, (lx, ly) in enumerate([(-5, 8), (8, -6), (-14, -4)], 1):
    p = MF.at(lx, ly)
    marker(f"DroneSpawn_MiningRig_{k}", p.x, p.y, MK, kind="SPHERE", size=1.0)

# ======================================================================= (5) Wrecked Hauler (far north-west) - walk-in hull, the Rust Widow's lair
C5 = "POI_Hauler"
HX, HY = HAULER
hz = sand_pad("Hauler", HX, HY, 21.0, 9.0, D(28), C5) - 2.6     # sunk: the deck sits level with the drift around it
HF5 = Frame((HX, HY, hz), D(28))
L, Wd, Ht = 36.0, 12.0, 8.0                    # hull: x = length (bow at +x), y = width, z = height
for old_name in ["Hauler_Hull", "Hauler_ExposedRibs", "Hauler_Bow", "Hauler_Cockpit_Glass", "Hauler_Stripes", "Hauler_Engines",
                 "Hauler_TornPlates", "Hauler_SandRamp", "Hauler_Deck"]:
    remove(old_name)
# cross-section (y, z), port side (-y) .. starboard (+y): a ship's hull, not a box
SEC = [(-3.6, 0.0), (-6.0, 2.4), (-6.0, 5.4), (-4.4, 7.5), (-2.0, 8.0), (2.0, 8.0), (4.4, 7.5), (6.0, 5.4), (6.0, 2.4), (3.6, 0.0)]
PANELS = ["bottom_p", "side_lo_p", "side_hi_p", "shoulder_p", "roof", "shoulder_s", "side_hi_s", "side_lo_s", "bottom_s"]
TILT = Matrix.Translation((0, 0, 2.4)) @ Matrix.Rotation(D(-4), 4, "Y") @ Matrix.Rotation(D(7), 4, "X") @ Matrix.Translation((0, 0, -2.4))


def panel(x0, x1, a, b, t=0.35):
    """thick hull plate between section points a -> b, from x0 to x1 (outer face + inner face offset toward the axis)"""
    a, b = Vector((0, a[0], a[1])), Vector((0, b[0], b[1]))
    c = Vector((0, 0, 4.0))
    ia, ib = a + (c - a).normalized() * t, b + (c - b).normalized() * t
    v = [(x0, a.y, a.z), (x0, b.y, b.z), (x0, ib.y, ib.z), (x0, ia.y, ia.z),
         (x1, a.y, a.z), (x1, b.y, b.z), (x1, ib.y, ib.z), (x1, ia.y, ia.z)]
    f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return v, f


def missing(name, x0, x1):
    torn = x1 > -9 and x0 < -3                                   # starboard flank torn open (walk-in)
    caved = x1 <= -4                                             # aft roof caved in
    if torn and name in ("side_lo_s", "side_hi_s"):
        return True
    if torn and name == "shoulder_s":
        return True
    if caved and name in ("roof", "shoulder_s"):
        return True
    return False


hull, ribs = [], []
stations = list(range(-18, 15, 4))
for x0, x1 in zip(stations[:-1], stations[1:]):
    for k, nm_ in enumerate(PANELS):
        if not missing(nm_, x0, x1):
            hull.append(panel(x0, x1, SEC[k], SEC[k + 1]))
    ribs += [panel(x0 - 0.2, x0 + 0.2, SEC[k], SEC[k + 1], 0.55) for k in range(3, 7)] if x1 <= -4 else []
hull += [panel(-18.0, -17.6, SEC[k], SEC[k + 1]) for k in (0, 1, 7, 8)]                # stern frame (cargo door gap mid)
bow = [prism([(14, -6.0), (21, -2.4), (21, 2.4), (14, 6.0)], 1.2, 6.8), prism([(14, -4.4), (19.5, -1.8), (19.5, 1.8), (14, 4.4)], 6.8, 7.8)]
deck = [box(-17.6, 14, -5.3, 5.3, 2.2, 2.6)]
obj("Hauler_Hull", [xform(p, TILT) for p in hull], "ash_grey", C5, HF5, rusty=True)
obj("Hauler_ExposedRibs", [xform(p, TILT) for p in ribs], "dark_metal", C5, HF5, rusty=True)
obj("Hauler_Bow", [xform(p, TILT) for p in bow], "ash_grey", C5, HF5, rusty=True)
obj("Hauler_Deck", [xform(p, TILT) for p in deck], "floor_metal", C5, HF5, rusty=True)
obj("Hauler_Cockpit_Glass", [xform(box(18.0, 20.4, -2.2, 2.2, 4.8, 6.6), TILT)], "glass_dark", C5, HF5)
obj("Hauler_Stripes", [xform(box(-6, 14, -6.02, -5.98, 4.2, 4.8), TILT)], "hazard", C5, HF5)
obj("Hauler_Engines", [xform(cylx(-22.5, -18.0, y, 5.2, 1.6, 10, 1.9), TILT) for y in (-3.4, 3.4)], "dark_metal", C5, HF5, rusty=True)
torn = [xform(xform(rotx(box(-1.6, 1.6, -0.15, 0.15, 0, 3.2), D(a)), Matrix.Translation((x, 7.0, 2.5))), TILT) for x, a in ((-7.5, 58), (-4.2, 75))]
obj("Hauler_TornPlates", torn, "ash_grey_dark", C5, HF5, rusty=True)
obj("Hauler_InnerDrift", [xform(prism([(-L / 2 + 2, -5.2), (-4, -5.2), (-4, -1), (-L / 2 + 2, 2)], 2.6, 3.0), TILT)], "sand_ash", C5, HF5)
marker("POI_Hauler", *HF5.at(0, 0)[:2], MK, z=hz + 2.6)

# ======================================================================= (6) Perimeter Sensor Array (far west, on the rise at the west road's end)
C6 = "POI_SensorArray"
AX, AY = SENSOR_ARRAY
top = ground(AX, AY)
for k in range(8):
    a = D(k * 45 + 10)
    x, y = AX + 14 * math.cos(a), AY + 14 * math.sin(a)
    PF = Frame((x, y, ground_min(x, y, 0.8) - 0.3), a)
    obj(f"SensorArray_Pylon_{k + 1}", [box(-0.6, 0.6, -0.6, 0.6, 0, 0.8), cylz(0, 0, 0.8, 8.0, 0.32, 6, 0.18),
                                       box(-0.5, 0.5, -0.1, 0.1, 6.5, 8.6)], "ash_grey_dark", C6, PF, rusty=True)
    obj(f"SensorArray_Pylon_{k + 1}_Head", [rotz(box(-0.7, 0.7, -0.08, 0.08, 7.0, 8.2), D(90)), cylz(0, 0, 8.6, 9.0, 0.22, 8)], "dark_metal", C6, PF)
    obj(f"SensorArray_Pylon_{k + 1}_DeadLamp", [cylz(0, 0, 9.0, 9.2, 0.14, 8)], "glass_dark", C6, PF)
HUT = Frame((AX, AY, top - 0.2), D(10))
obj("SensorArray_ControlHut", [box(-2.5, 2.5, -2.0, 2.0, 0, 2.8), box(-2.8, 2.8, -2.3, 2.3, 2.8, 3.0)], "concrete", C6, HUT, rusty=True)
obj("SensorArray_ControlHut_Door", [box(-0.6, 0.6, -2.02, -2.0, 0, 2.0)], "dark_metal", C6, HUT)
obj("SensorArray_ControlHut_DeadScreens_NoCol", [box(1.0, 2.0, 2.0, 2.02, 1.2, 1.9)], "glass_dark", C6, HUT)
cables = []
for k in range(8):
    a = D(k * 45 + 10)
    p = Vector((14 * math.cos(a), 14 * math.sin(a)))
    pts = [Vector((0, 0)).lerp(p, t) for t in np.linspace(0, 1, 6)]
    for a_, b_ in zip(pts[:-1], pts[1:]):
        za = ground(AX + a_.x, AY + a_.y) - top + 0.08
        zb = ground(AX + b_.x, AY + b_.y) - top + 0.08
        cables.append(seg((a_.x, a_.y, za), (b_.x, b_.y, zb), 0.05, 4))
obj("SensorArray_Cables_NoCol", cables, "dark_metal", C6, Frame((AX, AY, top), 0))
marker("POI_SensorArray", AX, AY, MK, z=top)
for k, a in enumerate((60, 150, 240, 330), 1):
    marker(f"DroneSpawn_SensorArray_{k}", AX + 8 * math.cos(D(a)), AY + 8 * math.sin(D(a)), MK, kind="SPHERE", size=1.0)

# ======================================================================= (7) Perimeter's Edge (far east, end of the road): what killed the drone camp
rng = np.random.default_rng(2026_07)
C7 = "POI_PerimeterEdge"
# the way in: from the main road's end into the cave descent stays clear of the wreckage (verify_cave walks it)
DESCENT_WAY = [(238.0, -7.0), (258.0, -6.0), (262.0, -6.5), (267.0, -18.0)]


def on_descent_way(x, y, clear=4.5):
    p = Vector((x, y))
    for a, b in zip(DESCENT_WAY[:-1], DESCENT_WAY[1:]):
        a, b = Vector(a), Vector(b)
        t = max(0.0, min(1.0, (p - a).dot(b - a) / (b - a).length_squared))
        if (p - (a + (b - a) * t)).length < clear:
            return True
    return False
EX, EY = PERIMETER_EDGE
# smashed barriers, torn open
for k in range(7):
    a = D(rng.uniform(0, 360))
    x, y = EX + rng.uniform(-12, 12), EY + rng.uniform(-12, 12)
    if abs(y + 7) < 2.5 or on_descent_way(x, y):
        continue
    BF = Frame((x, y, ground(x, y) - 0.15), a)
    obj(f"PerimeterEdge_SmashedBarrier_{k + 1}", [rotx(prism([(-1.6, -0.45), (1.6, -0.45), (1.6, 0.45), (-1.6, 0.45)], 0, 0.3), D(rng.uniform(40, 95))),
                                                  xform(rotz(prism([(-0.7, -0.2), (0.7, -0.2), (0.7, 0.2), (-0.7, 0.2)], 0, 0.9), D(30)), Matrix.Translation((2.2, 0.8, 0)))],
        "concrete", C7, BF, rusty=True)
# shredded drones: halves and loose parts flung about
for k in range(6):
    x, y = EX + rng.uniform(-14, 14), EY + rng.uniform(-14, 14)
    if on_descent_way(x, y):
        continue
    DF = Frame((x, y, ground(x, y) - 0.15), D(rng.uniform(0, 360)))
    half = [lathe([(0.0, 0.0), (0.45, 0.05), (0.55, 0.3), (0.0, 0.32)], 8)]
    obj(f"PerimeterEdge_ShreddedDrone_{k + 1}", [rotx(h, D(rng.uniform(60, 120))) for h in half], "ash_grey_dark", C7, DF, rusty=True)
    obj(f"PerimeterEdge_ShreddedDrone_{k + 1}_Parts",
        [cbox(rng.uniform(-2, 2), rng.uniform(-2, 2), 0.06, rng.uniform(0.2, 0.7), 0.08, rng.uniform(0.1, 0.3)) for _ in range(5)],
        "dark_metal", C7, DF)
    obj(f"PerimeterEdge_ShreddedDrone_{k + 1}_DeadOptic_NoCol", [cylz(0.3, 0.6, 0.05, 0.1, 0.12, 8)], "glass_dark", C7, DF)
# armoured plates with deep claw gouges (dark slashes cut through the face)
for k, (dx, dy, yaw) in enumerate([(-6, 8, 30), (5, -9, -70), (11, 6, 110)], 1):
    x, y = EX + dx, EY + dy
    PF = Frame((x, y, ground(x, y) - 0.2), D(yaw))
    obj(f"PerimeterEdge_GougedPlate_{k}", [rotx(box(-1.8, 1.8, -0.12, 0.12, 0, 2.4), D(-12))], "ash_grey", C7, PF, rusty=True)
    gouges = [rotx(xform(rotz(box(-0.04, 0.04, -0.13, 0.13, 0, 1.6), D(-18)), Matrix.Translation((gx, 0, 0.35))), D(-12))
              for gx in (-0.55, -0.2, 0.15, 0.5)]
    obj(f"PerimeterEdge_GougedPlate_{k}_Gouges_NoCol", gouges, "ash_grey_dark", C7, PF, dark_variant=True)
# acid-scorched ground (dark splashes) and tracks leading to the crevasse
scorch = []
for _ in range(9):
    x, y = EX + rng.uniform(-12, 18), EY + rng.uniform(-14, 14)
    r = rng.uniform(1.0, 2.8)
    scorch.append(xform(cylz(0, 0, 0, 0.02, r, 9, r * rng.uniform(0.6, 0.9)), Matrix.Translation((x - EX, y - EY, ground(x, y) - ground(EX, EY) + 0.06))))
obj("PerimeterEdge_AcidScorch_NoCol", scorch, "olive", C7, Frame((EX, EY, ground(EX, EY)), 0), dark_variant=True)
tracks = []
for k in range(14):
    t = k / 13
    x = EX + 6 + t * 21
    y = EY + 3 * math.sin(t * 3.0) + (1.0 if k % 2 else -1.0)
    zz = ground(x, y) - ground(EX, EY) + 0.06
    for toe in (-25, 0, 25):
        tracks.append(xform(rotz(box(0.0, 0.85, -0.09, 0.09, 0, 0.02), D(toe)), Matrix.Translation((x - EX, y - EY, zz))))
obj("PerimeterEdge_Tracks_NoCol", tracks, "ash_grey_dark", C7, Frame((EX, EY, ground(EX, EY)), 0), dark_variant=True)
marker("POI_PerimeterEdge", EX, EY, MK)

# ======================================================================= (8) Kassius's signal rig (far south-west, in the canyon)
C8 = "POI_KassiusRig"
KX, KY = KASSIUS_RIG
# the rig stands on the flat canyon floor zone_terrain.py cuts for it (FLOORS["KassiusRig"]), on a pad of bolted deck
# plates; its footprint (the pad, +/-6.2 x 7.6, and the masts' guy anchors) must be flat or the build stops (its NE corner
# comes within 3 m of the local terrain's edge, where the floor fades back up to the seam: zone_terrain.SEAM_BLEND)
KYAW = D(-48)
foot = [ground(KX + u * math.cos(KYAW) - v * math.sin(KYAW), KY + u * math.sin(KYAW) + v * math.cos(KYAW))
        for u in np.linspace(-6.0, 6.0, 7) for v in np.linspace(-8.5, 8.5, 9)]        # (rig space: x across, y along)
kg = ground(KX, KY)
assert max(foot) - min(foot) < 0.15, "Kassius' rig floor isn't flat (%.2f..%.2f): run zone_terrain.py first" % (min(foot), max(foot))
PAD_TOP = 0.15
kz = kg + PAD_TOP
KF = Frame((KX, KY, kz), KYAW)
obj("KassiusRig_Pad", [box(-6.2, 6.2, -7.6, 7.6, -PAD_TOP - 0.45, 0.0)], "concrete", C8, KF, rusty=True)
obj("KassiusRig_Pad_Plates_NoCol", [box(x0, x0 + 3.0, y0, y0 + 3.6, 0.0, 0.02) for x0 in (-6.0, -2.9, 0.2, 3.1)
                                    for y0 in (-7.4, -3.7, 0.0, 3.7)], "dark_metal", C8, KF, rusty=True)
ship = [lathe([(0.0, -5.5), (1.2, -5.0), (2.0, -2.5), (2.1, 2.0), (1.6, 4.5), (0.0, 5.6)], 10)]
ship = [xform(rotx(p, D(90)), Matrix.Translation((0, 0, 2.6))) for p in ship]       # hull lying along Y, 11 m
obj("KassiusRig_Hull", ship, "ash_grey", C8, KF, rusty=True)
obj("KassiusRig_HullPatches", [box(-2.15, -2.0, -2.0, 0.5, 1.6, 3.6), box(1.7, 2.2, 1.0, 3.0, 2.2, 3.4), box(-1.0, 1.0, -3.6, -2.2, 4.4, 4.7)],
    "rust", C8, KF)
obj("KassiusRig_Tarp", [box(-1.8, 1.8, -1.0, 2.4, 4.6, 4.75)], "olive", C8, KF)
obj("KassiusRig_Struts", [seg((x, y, 0), (x * 0.7, y * 0.85, 1.6), 0.12, 6) for x in (-1.8, 1.8) for y in (-3.5, 3.0)], "dark_metal", C8, KF)
obj("KassiusRig_Canopy", [cyly(0, 3.6, -5.0, -3.9, 1.0, 8, 0.5)], "glass_dark", C8, KF)
dish = xform(rotx(lathe([(0.0, 0.0), (1.6, 0.6), (1.7, 0.7), (0.0, 0.12)], 12), D(-55)), Matrix.Translation((3.6, -2.0, 4.8)))
obj("KassiusRig_Dish", [dish, seg((3.6, -2.0, 0.0), (3.6, -2.0, 4.6), 0.12, 6)], "ash_grey_dark", C8, KF, rusty=True)
masts = [((-3.0, 2.5), 9.0), ((2.8, 4.0), 7.0), ((-0.5, -6.5), 11.0)]
obj("KassiusRig_Masts", [cylz(x, y, 0, h, 0.09, 6) for (x, y), h in masts] + [box(x - 0.6, x + 0.6, y - 0.02, y + 0.02, h - 1.0, h - 0.8) for (x, y), h in masts],
    "dark_metal", C8, KF)
cab = []
for (x, y), h in masts:
    for gx, gy in ((x + 2.5, y + 1.5), (x - 2.0, y - 2.0)):
        cab.append(seg((x, y, h - 0.3), (gx, gy, 0.05), 0.02, 4))
cab.append(seg((-3.0, 2.5, 8.7), (0.0, 0.5, 4.7), 0.025, 4))
obj("KassiusRig_GuyLines_NoCol", cab, "dark_metal", C8, KF)
obj("KassiusRig_InstrumentRacks", [box(-4.6, -3.2, -1.0, 0.0, 0, 1.6), box(-4.6, -3.2, 0.3, 1.3, 0, 1.2)], "dark_metal", C8, KF, rusty=True)
obj("KassiusRig_Rack_Lights_NoCol", [box(-3.21, -3.19, -0.8, -0.2, 1.0, 1.4)], "screen", C8, KF)
obj("KassiusRig_Generator", [box(3.0, 5.0, 1.5, 3.0, 0, 1.2), cylz(4.6, 2.2, 1.2, 2.0, 0.12, 6)], "olive", C8, KF, rusty=True)
obj("KassiusRig_GroundCables_NoCol", [seg((-3.9, -0.5, 0.05), (0.0, 0.0, 0.05), 0.04, 4), seg((4.0, 2.2, 0.05), (1.2, 0.8, 0.05), 0.04, 4)],
    "dark_metal", C8, KF)
light("Light_KassiusRig_Lamp", KF, (-3.9, -0.4, 2.4), 8, (0.9, 0.75, 0.55), coll=C8, radius=0.1)
marker("POI_KassiusRig", KX, KY, MK, z=kz)
# Kassius Vol himself, by day: at his instrument racks, turned to the road's end (NpcSpawner, data/npc_roster.cfg
# NPC_Kassius_Day; by night he plays the Last Light's band corner: NPC_Kassius_Night in the outpost .blend)
kp = KF.at(-2.5, -1.6, 0.0)
road_end = ROADS["SouthWest_Kassius"][-1]
kd = empty("NPC_Kassius_Day", WORLD, (kp.x, kp.y, kz), math.atan2(-(road_end[0] - kp.x), road_end[1] - kp.y), C8)
kd["spawn_kind"] = "npc"; kd["role"] = "kassius"; kd["schedule"] = "day"

# ======================================================================= sealed boundary: invisible collision walls just inside the cliff crests
BD = "Zone_Boundary"
BX_, BY_ = EXTENT_X, EXTENT_Y
for nm, (x0, x1, y0, y1) in {"N": (-BX_, BX_, BY_ - 6, BY_ - 2), "S": (-BX_, BX_, 2 - BY_, 6 - BY_),
                             "E": (BX_ - 6, BX_ - 2, -BY_, BY_), "W": (2 - BX_, 6 - BX_, -BY_, BY_)}.items():
    obj(f"Zone_Boundary_{nm}_InvisibleCol", [box(x0, x1, y0, y1, -20, 120)], "ash_grey", BD)

fix_normals(NEW)
finish()

# ======================================================================= lift markers onto the walkable surface
# marker() samples the terrain height function, which doesn't know about the sand pads / floors built on top, so a
# marker can end up under a pad. Raycast down through props to the first ground-like surface and lift any marker
# more than 5 cm below it (markers placed deliberately on a deck / floor above the ground are left alone). The
# Underdeep's markers are underground on purpose (cave_underdeep.py sets them on the cavern floor): left alone too.
UNDERGROUND = ("BroodSpawn_", "POI_Cavern", "POI_UnderdeepEntrance")
def _groundlike(o):
    n = o.name
    return n.startswith("Terrain") or "Floor" in n or "Pad_" in n or n.endswith("_Pad") or n.endswith("Deck")
_dg = bpy.context.evaluated_depsgraph_get()
lifted = []
for m in bpy.data.collections[MK].objects:
    if m.name.startswith(UNDERGROUND):
        continue
    p = m.matrix_world.translation.copy()
    org = Vector((p.x, p.y, p.z + 40.0))
    for _ in range(30):
        ok, loc, _n, _i, hit, _m = bpy.context.scene.ray_cast(_dg, org, Vector((0, 0, -1)))
        if not ok:
            break
        if _groundlike(hit) and not hit.hide_render:
            if loc.z > p.z + 0.05:
                m.location.z += loc.z - p.z
                lifted.append("%s +%.2f" % (m.name, loc.z - p.z))
            break
        org = loc + Vector((0, 0, -0.01))
print("lifted markers:", lifted)
print("beacons", n_beacons, "| ridge rocks", ridges, "| new objects", len(NEW),
      "| markers", sorted(o.name for o in bpy.data.collections[MK].objects))
