## The professions' resource nodes in the Ashen Reaches (data/professions.json nodes): one ProfNode_<node id>_NN empty
## per node in the collection Zone_ProfessionNodes (zone_export.py exports it with the rest of the Zone_* collections;
## tools/build_outpost_test.gd puts a ResourceNode, scripts/professions/resource_node.gd, at each).
## Placed by level band, each in its hub's country (zone_layout.py), on open ground: deterministic (seeded), at least
## ROAD_GAP from every road, clear of the sites' flat ground (CLEAR) and the hubs' walls, not on a slope, the ground the
## first thing a ray from the sky meets (no roofs, rocks or props over it), apart from each other. Veins sit at the
## foot of rock (a steeper rise within reach); plants on the flats.
## Re-runnable (it clears its collection first). Run inside the zone .blend, then export:
##   blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_nodes.py
##   blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/zone_export.py
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())

COLL = "Zone_ProfessionNodes"
ROAD_GAP = 7.0
NODE_GAP = 14.0
## Each node type: [count, areas] -- an area is (centre, inner radius, outer radius): its band's country
STATION_RING = (STATION, 55.0, 175.0)
PLACES = {
    "scrap_heap": [9, [STATION_RING, (WORKER_CAMP, 15.0, 60.0)]],
    "sporeleaf_patch": [9, [STATION_RING]],
    "ferrite_vein": [8, [(YARD, 50.0, 120.0), (MINING_RIG, 36.0, 80.0), (RELAY_STATION, 25.0, 70.0)]],
    "dune_thistle": [9, [(SUPPLY_CAMP, 32.0, 75.0), (YARD, 50.0, 110.0), (RELAY_STATION, 20.0, 60.0)]],
    "ashblossom": [8, [(RELAY_STATION, 20.0, 70.0), (SUPPLY_CAMP, 32.0, 70.0), (FOUNDRY_HALL, 30.0, 70.0)]],
    "hauler_wreck": [6, [(WAYSTATION, 50.0, 110.0), (PERIMETER_EDGE, 20.0, 60.0), (WORKERS_BLOCK, 32.0, 70.0)]],
    "glowcap": [8, [(WAYSTATION, 50.0, 120.0), (CLINIC, 32.0, 80.0), (WORKERS_BLOCK, 32.0, 80.0)]],
}
## The station's walls (no node inside: the station .blend is the outpost's) and the hubs' camps
KEEP_OUT = [(STATION, 52.0), (YARD, 48.0), (WAYSTATION, 46.0)] + [(c, r + 4.0) for c, r in CLEAR]


def road_dist(x, y):
    best = 1e9
    for pts in list(ROADS.values()) + [MAIN_ROAD]:
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            dx, dy = bx - ax, by - ay
            t = max(0.0, min(1.0, ((x - ax) * dx + (y - ay) * dy) / max(dx * dx + dy * dy, 1e-6)))
            best = min(best, math.hypot(x - (ax + dx * t), y - (ay + dy * t)))
    return best


def sky_hits_ground(x, y):
    """The first thing straight down from the sky at (x, y) is the terrain (no roof, rock or prop)."""
    dg = bpy.context.evaluated_depsgraph_get()
    hit, loc, _n, _i, ob, _m = bpy.context.scene.ray_cast(dg, Vector((x, y, 400.0)), Vector((0, 0, -1)))
    if not hit or ob is None:
        return False
    return ob.name == "Terrain_Ground" or ob.name.startswith("Terrain_Zone_")


def slope(x, y, r=1.5):
    hs = [ground(x + dx, y + dy) for dx, dy in ((r, 0), (-r, 0), (0, r), (0, -r))]
    return max(hs) - min(hs)


def rock_nearby(x, y):
    """A rise of rock within reach (veins sit at the foot of it)."""
    g = ground(x, y)
    return any(ground(x + math.cos(a) * 7.0, y + math.sin(a) * 7.0) - g > 1.6 for a in np.linspace(0, 2 * math.pi, 8, endpoint=False))


def ok(x, y, placed, kind):
    if abs(x) > EXTENT_X - 40 or abs(y) > EXTENT_Y - 40:
        return False
    if any(math.hypot(x - c[0], y - c[1]) < r for c, r in KEEP_OUT):
        return False
    if road_dist(x, y) < ROAD_GAP or any(math.hypot(x - px, y - py) < NODE_GAP for px, py in placed):
        return False
    if slope(x, y) > (1.4 if kind == "ferrite_vein" else 0.7) or not sky_hits_ground(x, y):
        return False
    if kind == "ferrite_vein" and not rock_nearby(x, y):
        return False
    return ground(x, y) > -4.0                     # (not down in the crevasse)


rng = np.random.default_rng(7150)
if COLL in bpy.data.collections:
    for o in list(bpy.data.collections[COLL].objects):
        remove(o.name)
placed = []
total = 0
for kind, (count, areas) in PLACES.items():
    n = 0
    tries = 0
    while n < count and tries < 6000:
        tries += 1
        (cx, cy), r0, r1 = areas[(n + tries) % len(areas)]
        a = rng.uniform(0, 2 * math.pi)
        r = math.sqrt(rng.uniform(r0 * r0, r1 * r1))
        x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        if not ok(x, y, placed, kind):
            continue
        n += 1
        placed.append((x, y))
        ob = empty("ProfNode_%s_%02d" % (kind, n), WORLD, (x, y, ground(x, y)), rng.uniform(0, 2 * math.pi), COLL, "SPHERE", 0.8)
        ob["node_type"] = kind
    total += n
    print("[zone_nodes] %-16s %d of %d (%d tries)" % (kind, n, count, tries))
    if n < count:
        raise SystemExit("[zone_nodes] FAIL: only %d %s placed" % (n, kind))
bpy.ops.wm.save_mainfile()
print("[zone_nodes] %d nodes placed, saved" % total)
