import math, random
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
D = math.radians
rnd = random.Random(23)
WC = "Ashen_Wastes"
collection(WC)
TERR = bpy.data.objects["Terrain_Ground"]
TM = TERR.matrix_world.inverted()


def ground(x, y):
    ok, loc, nor, idx = TERR.ray_cast(TM @ Vector((x, y, 200)), Vector((0, 0, -1)))
    return (TERR.matrix_world @ loc).z if ok else 0.0


def ground_min(x, y, r):
    return min(ground(x + dx, y + dy) for dx in (-r, 0, r) for dy in (-r, 0, r))


def seg(p0, p1, r, n=4):
    """Prism of radius r between two points."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0)
    L = d.length
    part = cylz(0, 0, 0, L, r, n)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return xform(part, Matrix.Translation(p0) @ q.to_matrix().to_4x4())


def tilt(part, rx, ry):
    return roty(rotx(part, rx), ry)


# ---------------------------------------------------------------- wrecked drones
for i, (x, y) in enumerate([(38.5, 7.0), (62.0, -24.0), (73.0, 10.0), (86.0, -19.0), (99.0, 4.0)], 1):
    rx, ry, yaw = D(rnd.uniform(-28, 28)), D(rnd.uniform(-35, 35)), rnd.uniform(0, 6.28)
    oct8 = [(0.55 * math.cos(D(22.5 + 45 * k)), 0.55 * math.sin(D(22.5 + 45 * k))) for k in range(8)]
    body = [prism(oct8, 0.0, 0.32), prism([(p[0] * 0.6, p[1] * 0.6) for p in oct8], 0.32, 0.45)]
    parts, rotors = [], []
    for k in range(4):
        a = D(45 + 90 * k)
        L = 0.95 if (k + i) % 3 else 0.45            # some arms snapped off
        arm = rotz(box(0.4, 0.4 + L, -0.06, 0.06, 0.1, 0.2), a)
        parts.append(arm)
        if L > 0.5:
            rotors.append(rotz(ring(0.4 + L, 0, 0.2, 0.26, 0.3, 0.38, 12), a))
    parts.append(cylz(0.0, -0.35, -0.12, 0.02, 0.12, 8))  # sensor pod
    gz = ground_min(x, y, 0.8) - 0.18
    obj(f"Wastes_DroneWreck_{i:02d}", [tilt(p, rx, ry) for p in body], "ash_grey_dark", WC, WORLD, (x, y, gz), yaw, rusty=True)
    obj(f"Wastes_DroneWreck_{i:02d}_Frame", [tilt(p, rx, ry) for p in parts], "dark_metal", WC, WORLD, (x, y, gz), yaw, rusty=True)
    if rotors:
        obj(f"Wastes_DroneWreck_{i:02d}_Rotors", [tilt(p, rx, ry) for p in rotors], "rust", WC, WORLD, (x, y, gz), yaw)
    # a loose arm / plate lying nearby
    dx, dy = rnd.uniform(-2.5, 2.5), rnd.uniform(-2.5, 2.5)
    obj(f"Wastes_DroneWreck_{i:02d}_Debris", [tilt(box(-0.5, 0.5, -0.07, 0.07, 0, 0.1), 0, D(8)), box(0.7, 1.1, -0.3, 0.1, 0, 0.05)],
        "dark_metal", WC, WORLD, (x + dx, y + dy, ground_min(x + dx, y + dy, 0.6) - 0.03), rnd.uniform(0, 6.28))

# ---------------------------------------------------------------- campfire ring with crate seats
CX, CY = 47.0, -19.0
cz = ground_min(CX, CY, 1.0)
CF = Frame((CX, CY, cz), 0)
stones = []
for k in range(10):
    a = 2 * math.pi * k / 10 + rnd.uniform(-0.1, 0.1)
    r = rnd.uniform(0.13, 0.19)
    stones.append(cylz(0.72 * math.cos(a), 0.72 * math.sin(a), -0.05, rnd.uniform(0.14, 0.24), r, 6, r * 0.6))
obj("Wastes_Campfire_Stones", stones, "rock", WC, CF)
obj("Wastes_Campfire_Ash_NoCol", [cylz(0, 0, -0.02, 0.02, 0.58, 12)], "ash_grey_dark", WC, CF, dark_variant=True)
logs = [rotz(cylx(-0.45, 0.45, 0, 0.1, 0.07, 6), D(30 + 60 * k)) for k in range(3)]
obj("Wastes_Campfire_Logs", logs, "wood_dark", WC, CF)
obj("Wastes_Campfire_Embers_NoCol", [cylz(0, 0, 0.02, 0.2, 0.22, 7, 0.05), cylz(0.1, -0.05, 0.02, 0.28, 0.1, 5, 0.02)], "amber", WC, CF)
light("Light_Campfire", CF, (0, 0, 0.6), 160, (1.0, 0.55, 0.22), coll=WC, radius=0.3)
for k, (a, tone, s) in enumerate([(20, "olive", (0.62, 0.5, 0.48)), (105, "wood", (0.55, 0.55, 0.45)),
                                  (190, "olive", (0.7, 0.5, 0.5)), (275, "rust", (0.6, 0.45, 0.46))], 1):
    px, py = CX + 2.1 * math.cos(D(a)), CY + 2.1 * math.sin(D(a))
    obj(f"Wastes_Campfire_CrateSeat_{k:02d}", [cbox(0, 0, s[2] / 2, *s)], tone, WC, WORLD,
        (px, py, ground_min(px, py, 0.35) - 0.04), D(a + 90 + rnd.uniform(-15, 15)))

# ---------------------------------------------------------------- dark sensor array tower
TX, TY = 61.0, 15.0
tz = ground_min(TX, TY, 2.0) - 0.2
TF = Frame((TX, TY, tz), D(20))
H = 14.0
legs, braces = [], []
base = [(-1.7, -1.7), (1.7, -1.7), (1.7, 1.7), (-1.7, 1.7)]
top = [(-0.55, -0.55), (0.55, -0.55), (0.55, 0.55), (-0.55, 0.55)]
def lerp2(k, t):
    return (base[k][0] + (top[k][0] - base[k][0]) * t, base[k][1] + (top[k][1] - base[k][1]) * t, H * t)
for k in range(4):
    legs.append(seg(lerp2(k, 0), lerp2(k, 1), 0.11, 4))
    for j in range(5):
        t0, t1 = j / 5, (j + 1) / 5
        braces.append(seg(lerp2(k, t0), lerp2((k + 1) % 4, t1), 0.04, 4))
        braces.append(seg(lerp2(k, t1), lerp2((k + 1) % 4, t1), 0.04, 4))
obj("Wastes_SensorTower_Legs", legs, "dark_metal", WC, TF, rusty=True)
obj("Wastes_SensorTower_Braces", braces, "dark_metal", WC, TF)
obj("Wastes_SensorTower_Footings", [box(x - 0.35, x + 0.35, y - 0.35, y + 0.35, -0.3, 0.45) for x, y in base], "concrete", WC, TF)
obj("Wastes_SensorTower_Platform", [box(-1.0, 1.0, -1.0, 1.0, H, H + 0.15), box(-0.5, 0.5, -0.5, 0.5, H + 0.15, H + 1.1)], "ash_grey_dark", WC, TF, rusty=True)
panels = []
for k in range(3):
    p = rotx(box(-0.55, 0.55, -0.04, 0.04, 0, 1.3), D(-15))
    panels.append(rotz(xform(p, Matrix.Translation((0, 0.62, H + 0.4))), D(120 * k)))
obj("Wastes_SensorTower_Panels", panels, "glass_dark", WC, TF)
obj("Wastes_SensorTower_Mast", [cylz(0, 0, H + 1.1, H + 4.0, 0.06, 6), cylz(0, 0, H + 4.0, H + 4.15, 0.12, 6)], "dark_metal", WC, TF)
dish = xform(rotx(cylz(0, 0, 0, 0.35, 0.15, 10, 0.8), D(70)), Matrix.Translation((0, -0.3, H + 1.5)))
obj("Wastes_SensorTower_Dish", [dish], "ash_grey_dark", WC, TF, rusty=True)
obj("Wastes_SensorTower_DeadLamp", [cylz(0, 0, H + 4.15, H + 4.35, 0.09, 6)], "glass_dark", WC, TF)

# ---------------------------------------------------------------- dim emergency beacons along the road east
for i, x in enumerate(range(40, 130, 14), 1):
    y = -12.4 + rnd.uniform(-0.3, 0.3)
    z = ground_min(x, y, 0.2) - 0.15
    BF = Frame((x, y, z), 0)
    obj(f"Wastes_RoadBeacon_{i:02d}", [box(-0.07, 0.07, -0.07, 0.07, 0, 1.25), box(-0.18, 0.18, -0.18, 0.18, 0, 0.12)], "dark_metal", WC, BF, rusty=True)
    obj(f"Wastes_RoadBeacon_{i:02d}_Band", [box(-0.075, 0.075, -0.075, 0.075, 0.75, 0.9)], "hazard", WC, BF)
    obj(f"Wastes_RoadBeacon_{i:02d}_Lamp", [cylz(0, 0, 1.25, 1.42, 0.09, 8)], "amber", WC, BF)
    light(f"Light_RoadBeacon_{i:02d}", BF, (0, 0, 1.6), 12, (1.0, 0.35, 0.15), coll=WC, radius=0.05)

# ---------------------------------------------------------------- distant dead foundry smokestacks
FX, FY = 165.0, 88.0
fz = ground_min(FX, FY, 12.0) - 1.0
FF = Frame((FX, FY, fz), D(-25))
obj("Wastes_Foundry_Hall", [box(-14, 14, -7, 7, 0, 9), box(-14, -2, -7, 7, 9, 12), box(6, 14, -7, 7, 9, 11)], "ash_grey_dark", WC, FF, rusty=True)
saw = []
for k in range(4):
    x0 = -1.5 + k * 1.9
    saw.append(prism([(x0, -7), (x0 + 1.7, -7), (x0 + 1.7, 7), (x0, 7)], 9, 9.6 + 0.6 * (k % 2)))
obj("Wastes_Foundry_RoofRibs", saw, "rust", WC, FF)
for i, (sx, sy, h, r) in enumerate([(-9, 11, 34, 2.1), (0, 12, 28, 1.8), (9, 11.5, 38, 2.3), (-17, 3, 21, 1.6)], 1):
    stack = [cylz(sx, sy, -1, h, r, 10, r * 0.72)]
    bands = [cylz(sx, sy, z, z + 0.7, r * (1 - 0.28 * z / h) + 0.12, 10) for z in (h * 0.3, h * 0.62, h - 1.2)]
    obj(f"Wastes_Foundry_Stack_{i:02d}", stack, "dark_metal", WC, FF, rusty=True)
    obj(f"Wastes_Foundry_Stack_{i:02d}_Bands", bands, "rust", WC, FF)
obj("Wastes_Foundry_Gantry", [box(-14, 14, 15, 16, 14, 15), box(-14, -13, 15, 16, -1, 14), box(13, 14, 15, 16, -1, 14)], "dark_metal", WC, FF, rusty=True)
obj("Wastes_Foundry_Slag", [cylz(20, -4, -1, 3, 6, 7, 1.5), cylz(-22, -8, -1, 2.2, 4.5, 7, 1)], "rock", WC, FF)

finish()
print("campfire z", round(cz, 2), "tower z", round(tz, 2), "foundry z", round(fz, 2))
