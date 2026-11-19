## Outpost-42 stage 1d: the POLYGON Sci-Fi Worlds pack's architecture where it fits (exec'd by
## tools/blender/outpost42_city_build.py; its "pack" step, last). The rest of stage 1d is in place where the pieces are
## made: pack pod buildings on a share of the street lots, the bridge set for skybridges and catwalks, pod corridors
## in the Underdecks, the pack's elevators, columns, corporate walls / towers / generator / radar / containment /
## loading bay, garage doors, landing pads, monitors, beds, cash registers, lamps and sign plates.
## This step adds what is instanced (geometry nodes -> glTF EXT_mesh_gpu_instancing -> a Godot MultiMesh each):
##  - FLOORS: the pack's Bld_Platform_Large tiles over every deck (5 m tiles, 2 x where the deck is big), clear of the
##    buildings, plazas, holes, pads and glass; our own textured deck stays under them as the base, showing at curved
##    edges (a kerb). In rings round the Concourse and along the Ring Promenade, Cartesian elsewhere;
##  - RAILINGS: every railing in the city as Bld_Railing_01 sections and Railing_Pillar_01 posts (outpost42_city_build.py
##    railing() gathered them);
## and the module mouths' pod airlocks, the Concourse gallery's ceiling lamps.

TILE_Z = 0.01 - 0.24                         # (a tile's top 1 cm over the base deck)
TILES = {"city": ["Bld_Platform_Large_01", "Bld_Platform_Large_02", "Bld_Platform_Large_03", "Bld_Platform_Large_04", "Bld_Platform_Large_05"],
         "clean": ["Bld_Platform_Large_02", "Bld_Platform_Large_05", "Bld_Platform_Large_09"],
         "hangar": ["Bld_Platform_Large_06", "Bld_Platform_Large_07", "Bld_Platform_Large_08"],
         "warm": ["Bld_Platform_Large_09", "Bld_Platform_Large_10", "Bld_Platform_Large_11"]}


class TileSet:
    """Tile placements for one district, by variant -> one instancer each."""

    def __init__(self, district, kind):
        self.district = district
        self.kind = kind
        self.by = collections.defaultdict(list)

    def add(self, x, y, yaw, size, z=TILE_Z):
        lo = [t for t in TILES[self.kind] if len(pack(t).polygons) <= 8] or ["Bld_Platform_Large_01"]   # (the 6-face tiles)
        v = lo[hash((round(x, 1), round(y, 1))) % len(lo)]
        s = size / 5.0
        self.by[v].append(((x, y, z), yaw, (s, s, 1.0)))

    def finish(self):
        n = 0
        for v, xs in self.by.items():
            instancer(D[self.district]["Arch"], "%s_FloorTiles_%s" % (self.district, v.split("_")[-1]), v, xs)
            n += len(xs)
        return n


def _corners(x, y, half, yaw=0.0):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    return [(x + c * dx - s * dy, y + s * dx + c * dy) for dx, dy in ((-half, -half), (half, -half), (half, half), (-half, half))]


def _in_building(x, y, prefix, pad=1.0):
    for b in BUILDINGS:
        if b[0] != prefix:
            continue
        c, w, d, face = b[1], b[2], b[3], b[5]
        f, rt = polar(1.0, face + 90.0), polar(1.0, face)
        v = Vector((x - c.x, y - c.y, 0))
        if abs(v.dot(rt)) < w / 2 + pad and abs(v.dot(f)) < d / 2 + pad:
            return True
    return False


def _in_plaza(x, y):
    r = math.hypot(x, y)
    a = math.degrees(math.atan2(y, x)) % 360.0
    for r0, r1, t0, t1 in PLAZAS:
        if r0 - 1.0 <= r <= r1 + 1.0 and (t0 % 360.0) - 0.5 <= a <= (t1 % 360.0) + 0.5:
            return True
    return False


def grid(ts, x0, y0, x1, y1, size, ok, z=TILE_Z):
    x = x0 + size / 2
    while x < x1:
        y = y0 + size / 2
        while y < y1:
            if all(ok(cx, cy) for cx, cy in _corners(x, y, size / 2 - 0.05)) and ok(x, y):
                ts.add(x, y, 0.0, size, z)
            y += size
        x += size


def rings(ts, c, r0, r1, size, ok, a0=0.0, a1=360.0):
    r = r0 + size / 2
    while r <= r1 - size / 2 + 0.01:
        n = max(1, int(math.radians(a1 - a0) * r / size))
        for i in range(n):
            a = a0 + (a1 - a0) * (i + 0.5) / n
            q = polar(r, a, 0, c)
            if ok(q.x, q.y):
                ts.add(q.x, q.y, a, size)
        r += size


def pack_pass():
    total = 0
    # ---------------------------------------------------------------- the Concourse: rings of 5 m tiles, r 25..70
    ts = TileSet("GrandConcourse", "clean")
    rings(ts, (0.0, 0.0), 25.0, 65.0, 10.0, lambda x, y: True)
    total += ts.finish()
    # ---------------------------------------------------------------- the boulevards: the boulevard (6 m), the arcades (4 m)
    ts = TileSet("Boulevards", "city")
    a0 = math.sqrt(R_CON ** 2 - FAC ** 2) + 1.0
    a1 = math.sqrt(R_IN ** 2 - FAC ** 2)
    for k in SPOKES:
        ax, pp = spoke_frame(k)
        yaw = SPOKES[k]
        for (p0, p1, size) in ((-SPOKE, SPOKE, 12.0), (SPOKE, FAC, 8.0), (-FAC, -SPOKE, 8.0)):
            along = a0 + size / 2
            while along < a1 - size / 2:
                perp = p0 + size / 2
                while perp < p1 - 0.01:
                    if not (k == "S" and 106.0 <= along <= 130.0 and -20.0 <= perp <= -12.5):
                        q = sp(k, along, perp)
                        ts.add(q.x, q.y, yaw, size)
                    perp += size
                along += size
    total += ts.finish()
    # ---------------------------------------------------------------- the Ring Promenade: four rows of 5 m tiles following the ring
    ts = TileSet("RingPromenade", "city")
    rings(ts, (0.0, 0.0), 290.5, 310.5, 10.0, lambda x, y: not (220.0 <= math.degrees(math.atan2(y, x)) % 360.0 <= 230.0 and math.hypot(x, y) < 305.0))
    total += ts.finish()
    # ---------------------------------------------------------------- the inner districts: 10 m tiles, clear of buildings and plazas
    for dist, pre, a_from, a_to, kind in (("CommerceRing", "Commerce", 0.0, 90.0, "city"), ("CivicQuarter", "Civic", 90.0, 180.0, "clean"),
                                           ("ResidentialRing", "Residential", 180.0, 270.0, "warm"), ("AcademyWing", "Academy", 270.0, 360.0, "clean")):
        ts = TileSet(dist, kind)
        ok = lambda x, y, a_from=a_from, a_to=a_to, pre=pre: in_wedge(x, y, a_from, a_to, R_CON + 3.0, R_IN - 2.0) and not _in_building(x, y, pre) and not _in_plaza(x, y)
        grid(ts, -300.0, -300.0, 300.0, 300.0, 10.0, ok)
        total += ts.finish()
    # ---------------------------------------------------------------- the Arrival Docks: the hangar (10 m), customs (5 m)
    ts = TileSet("ArrivalDocks", "hangar")
    def dock_ok(x, y):
        if math.hypot(x, y - 480.0) < 22.0:
            return False
        if any(abs(x - bx) < 18.0 and abs(y - by) < 18.0 for bx, by in ((-65.0, 520.0), (65.0, 528.0))):
            return False
        return -119.5 < x < 119.5 and 372.5 < y < 599.5
    grid(ts, -120.0, 372.0, 120.0, 600.0, 10.0, dock_ok)
    grid(ts, -44.0, 322.0, 44.0, 372.0, 5.0, lambda x, y: -44.0 < x < 44.0 and 322.0 < y < 372.0)
    total += ts.finish()
    # ---------------------------------------------------------------- the Spire: the pack's 20 m panels round the tower, 5 m in the forecourt
    ts = TileSet("KesslerSpire", "clean")
    for i in range(-3, 4):
        for j in range(-3, 4):
            x, y = 430.0 + i * 20.0, j * 20.0
            if math.hypot(x - 430.0, y) < 34.0 or not (352.0 < x - 10.0 and x + 10.0 < 510.0 and abs(y) + 10.0 < 70.0):
                continue
            ts.by["Bld_Platform_Large_12"].append(((x, y, 0.02), 0.0, (1.0, 1.0, 1.0)))
    grid(ts, 322.0, -28.0, 352.0, 28.0, 5.0, lambda x, y: 322.5 < x < 351.5 and abs(y) < 28.0)
    total += ts.finish()
    # ---------------------------------------------------------------- the Leisure Deck's hall (10 m), clear of the park, the rooms, the hatch
    ts = TileSet("LeisureDeck", "warm")
    def lei_ok(x, y):
        if math.hypot(x, y + 405.0) < 48.0:
            return False
        if abs(x) > 70.0 and -410.0 < y < -344.0:
            return False
        return -129.5 < x < 129.5 and -469.5 < y < -340.5
    grid(ts, -130.0, -470.0, 130.0, -340.0, 10.0, lei_ok)
    total += ts.finish()
    # ---------------------------------------------------------------- the Homestead Terraces: both terraces, clear of the plots, the ramp, the hatch
    ts = TileSet("ResidentialRing", "warm")
    plots = [(cx, cy) for cx in (-372.0, -452.0) for cy in (-62.0, -32.0, 32.0, 62.0)]
    def hs_ok(x, y):
        if any(abs(x - cx) < 12.0 and abs(y - cy) < 13.0 for cx, cy in plots):
            return False
        if -421.0 < x < -395.0 and abs(y) < 9.0:
            return False
        if -353.0 < x < -343.0 and 57.0 < y < 69.0:
            return False
        return -479.5 < x < -340.5 and abs(y) < 89.5 and not (-421.0 < x < -419.0)
    ts_up = TileSet("ResidentialRing", "warm")
    grid(ts, -420.0, -90.0, -340.0, 90.0, 10.0, hs_ok)
    grid(ts_up, -480.0, -90.0, -420.0, 90.0, 10.0, hs_ok, z=4.0 + TILE_Z)
    for v, xs in ts_up.by.items():
        ts.by[v + "@up"] = xs
    n = 0
    for v, xs in ts.by.items():
        instancer(D["ResidentialRing"]["Arch"], "Homestead_FloorTiles_%s" % v.split("_")[-1].replace("@", "_"), v.split("@")[0], xs)
        n += len(xs)
    total += n
    print("[o42] pack floor tiles:", total)
    # ---------------------------------------------------------------- railings, every district
    nr = 0
    for d in set(RAILS) | set(PILLARS):
        instancer(D[d]["Arch"], d + "_Railings", "Bld_Railing_01", RAILS.get(d, []))
        instancer(D[d]["Arch"], d + "_RailingPosts", "Bld_Railing_Pillar_01", PILLARS.get(d, []))
        nr += len(RAILS.get(d, []))
    print("[o42] pack railing sections:", nr)
    # ---------------------------------------------------------------- the modules' mouths: the pack's pod airlocks either side
    R = D["RingPromenade"]
    for k, a in SPOKES.items():
        for s in (-1, 1):
            q = polar(R_OUT + 3.0, a) + polar(1.0, a + 90.0) * s * (MODULE_HALF[k] - 3.5)
            place("Bld_Pod_Air_Lock_01", R["Dress"], q.to_tuple(), a + 90.0, scale=1.2, label="Ring_Airlock_%s_%d" % (k, (s + 1) // 2), nocol=False)
            marker(R["Markers"], "Airlock_%s_%d" % (k, (s + 1) // 2), q.to_tuple(), a + 180.0)
    # ---------------------------------------------------------------- the Concourse gallery's ceiling lamps (instanced)
    G = D["GrandConcourse"]
    xs = [(polar(60.0, k * 10.0 + 5.0, GAL - 1.05).to_tuple(), k * 10.0 + 5.0, (1.4, 1.4, 1.4)) for k in range(36)]
    instancer(G["Dress"], "Concourse_GalleryLamps", "Bld_Light_04", xs)
