## Walkability check for Ashfall Station: 0.25 m grid over the whole yard (incl. the social-district annex), a
## 0.3 m-radius / 1.8 m capsule with 0.35 m steps, A* from the gate to every building, NPC spot and the bar.
## _NoCol meshes have no collision in Godot, so they're left out. Prints one line per route; the paths are kept in
## bpy.app.driver_namespace["ashfall_nav"] for inspection.
import bpy, bmesh, math, heapq, time
from mathutils import Vector
from mathutils.bvhtree import BVHTree

t0 = time.time()
dg = bpy.context.evaluated_depsgraph_get()
RES, R, H, STEP = 0.25, 0.30, 1.80, 0.35
X0, X1, Y0, Y1 = -32.0, 43.0, -23.0, 49.0

bm = bmesh.new()
for o in bpy.data.objects:
    if o.type != "MESH" or not o.visible_get() or "Fog" in o.name or o.name.endswith("_NoCol") or o.name.startswith("_nav"):
        continue
    tmp = bmesh.new(); tmp.from_object(o, dg); tmp.transform(o.matrix_world)
    me = bpy.data.meshes.new("_nav_tmp"); tmp.to_mesh(me); tmp.free()
    bm.from_mesh(me); bpy.data.meshes.remove(me)
bm.normal_update()
bvh = BVHTree.FromBMesh(bm)
bm.free()
DOWN, UP, PX = Vector((0, 0, -1)), Vector((0, 0, 1)), Vector((1, 0, 0))

def floor_at(x, y):
    hit = bvh.ray_cast(Vector((x, y, 1.2)), DOWN, 3.0)
    return None if hit[0] is None else hit[0].z

def inside(p):
    loc, nor, idx, d = bvh.ray_cast(p, PX, 200)
    return loc is not None and nor.dot(PX) > 0

def body_clear(x, y, fz):
    best = 9.0
    for dz in (STEP + R, 1.05, H - R):
        p = Vector((x, y, fz + dz))
        loc, nor, idx, d = bvh.find_nearest(p, 2.0)
        if loc is not None:
            if d < R:
                return 0.0
            best = min(best, d)
        if inside(p):
            return 0.0
    return best

def indoor(x, y, fz):
    return bvh.ray_cast(Vector((x, y, fz + 1.9)), UP, 2.5)[0] is not None

nx, ny = int((X1 - X0) / RES) + 1, int((Y1 - Y0) / RES) + 1
FZ, CLR, IN = {}, {}, {}
for i in range(nx):
    x = X0 + i * RES
    for j in range(ny):
        y = Y0 + j * RES
        fz = floor_at(x, y)
        if fz is None:
            continue
        c = body_clear(x, y, fz)
        if c > 0:
            FZ[(i, j)] = fz; CLR[(i, j)] = c; IN[(i, j)] = indoor(x, y, fz)

def cell(x, y): return (int(round((x - X0) / RES)), int(round((y - Y0) / RES)))
def pos(c): return (X0 + c[0] * RES, Y0 + c[1] * RES)
NB = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]

def neighbours(c, indoor_only):
    for dx, dy in NB:
        d = (c[0] + dx, c[1] + dy)
        if d not in FZ or abs(FZ[d] - FZ[c]) > STEP or (indoor_only and not IN[d]):
            continue
        if dx and dy and ((c[0] + dx, c[1]) not in FZ or (c[0], c[1] + dy) not in FZ):
            continue
        yield d, math.hypot(dx, dy) * RES

def nearest_walkable(x, y, indoor_only=False, rad=6):
    c = cell(x, y); best = None
    for di in range(-rad, rad + 1):
        for dj in range(-rad, rad + 1):
            d = (c[0] + di, c[1] + dj)
            if d in FZ and (not indoor_only or IN[d]):
                k = di * di + dj * dj
                if best is None or k < best[0]:
                    best = (k, d)
    return None if best is None else best[1]

def astar(a, b, indoor_only=False):
    g = {a: 0.0}; prev = {}; pq = [(0.0, a)]
    while pq:
        f, c = heapq.heappop(pq)
        if c == b:
            path = [c]
            while c in prev:
                c = prev[c]; path.append(c)
            return path[::-1], g[b]
        for d, w in neighbours(c, indoor_only):
            ng = g[c] + w
            if ng < g.get(d, 1e18):
                g[d] = ng; prev[d] = c
                heapq.heappush(pq, (ng + math.hypot(d[0] - b[0], d[1] - b[1]) * RES, d))
    return None, None

print("grid %dx%d, walkable %d, indoor %d, built in %.1fs" % (nx, ny, len(FZ), sum(IN.values()), time.time() - t0))

def P(name, off=(0, 0)):
    o = bpy.data.objects[name]
    return Vector((o.matrix_world.translation.x + off[0], o.matrix_world.translation.y + off[1]))
def C(name):
    o = bpy.data.objects[name]
    return sum((o.matrix_world @ Vector(c) for c in o.bound_box), Vector()).to_2d() / 8
def door_front(name, d=1.2):
    o = bpy.data.objects[name]; r = o.matrix_world.to_euler().z
    return Vector((o.matrix_world.translation.x - math.sin(r) * d, o.matrix_world.translation.y + math.cos(r) * d))

GATE = Vector((36.0, -8.0))
targets = {
    "Hub / Concourse": Vector((0.6, 0.0)),
    "Command Post (A) via ext. door": P("Building_A_Floor"),
    "Trade Deck (B) via ext. door": P("Building_B_Floor"),
    "Drill Hall (C) via ext. door": P("Building_C_Floor"),
    "Med Bay": P("MedBay_Cot_Frame", (1.0, 0)),
    "Foreman Office door": P("ForemanOffice_Step"),
    "Mine Shaft collar": P("MineShaft_Collar", (-3.2, 0)),
    "Landing pad / shuttle ramp": P("Shuttle_Ramp"),
    "Fishing pool edge": P("NPC_Pip"),
    "The Last Light (inside the door)": door_front("LastLight_Door_Frame", -2.2),
    "The Last Light stage": P("LastLight_Stage_PerformerSpot"),
}
for k in range(1, 10):
    if bpy.data.objects.get("LastLight_Booth_%02d_Table" % k):
        targets["The Last Light booth %02d" % k] = C("LastLight_Booth_%02d_Table" % k)
for o in bpy.data.collections["NPC_Spawns"].objects:
    targets[o.name] = P(o.name)
ENCLOSED = {"NPC_Bartender"}           # stands inside the round bar's counter ring by design

def route(a, b, indoor=False):
    ca, cb = nearest_walkable(a.x, a.y, indoor), nearest_walkable(b.x, b.y, indoor)
    if ca is None or cb is None:
        return None, None
    return astar(ca, cb, indoor)

def tight(path, thresh=0.45):
    return sorted({tuple(round(v, 1) for v in pos(c)) for c in path if CLR[c] < thresh})

results, paths = {}, {}
for name, t in targets.items():
    if name in ENCLOSED:
        c = nearest_walkable(t.x, t.y, rad=2)
        ok = c is not None and route(GATE, t)[0] is None
        results[name] = ok
        print("%-40s %s" % ("GATE -> " + name, "enclosed by design, standing room inside: %s" % (c is not None) if ok else "NOT ENCLOSED"))
        continue
    if name.startswith("NPC_") and bpy.data.objects[name].get("booth"):
        # seated on a booth bench: check the booth itself is reachable
        t = C(bpy.data.objects[name]["booth"])
        name += " (seated, via its booth)"
    p, L = route(GATE, t)
    if not p and name.startswith("NPC_"):
        # spawn empties can sit inside the prop they belong to (terminals, boards): stand 1 m in front instead
        r = bpy.data.objects[name].matrix_world.to_euler().z
        t = t + Vector((-math.sin(r), math.cos(r)))
        p, L = route(GATE, t)
        name += " (1 m in front)"
    paths[name] = p
    results[name] = bool(p)
    print("%-40s %s%s" % ("GATE -> " + name, "OK %.1f m" % L if p else "BLOCKED",
                          ("  tight: %s" % tight(p)) if p and tight(p) else ""))
# the bar must also be reachable from the Concourse without going outside (corridor D)
bar_in = door_front("LastLight_Door_Frame", -2.2)
p, L = route(Vector((0.6, 0.0)), bar_in, indoor=True)
paths["concourse_bar_indoor"] = p
cor_mid = (P("Corridor_D_Floor") + P("LastLight_Floor")) / 2
print("%-40s %s" % ("Concourse -> Corridor D -> bar (indoor)", "OK %.1f m" % L if p else "BLOCKED"),
      "| via corridor:", bool(p) and min((Vector(pos(c)) - cor_mid).length for c in p) < 3.0, ("| tight: %s" % tight(p)) if p and tight(p) else "")
# the bar's exterior door: from the patio straight in
door_out = door_front("LastLight_Door_Frame", 1.5); door_in = door_front("LastLight_Door_Frame", -1.5)
p1, L1 = route(GATE, door_out); p2, L2 = route(door_out, door_in)
paths["bar_ext_door"] = (p1 or []) + (p2 or [])
print("%-40s %s" % ("GATE -> bar exterior door -> inside", "OK %.1f m" % (L1 + L2) if p1 and p2 else "BLOCKED"),
      "| straight through the door: %s" % (bool(p2) and L2 < 4.0))
# the round bar: walkable all the way round outside the stools
rc = C("LastLight_Bar_Counter_Top")
RING_R = 2.75                         # outside the six stools (at 2.2 m) plus the 0.3 m body
ring_cells = [nearest_walkable(rc.x + RING_R * math.cos(a), rc.y + RING_R * math.sin(a), rad=1)
              for a in [k * math.pi / 18 for k in range(36)]]
ring_ok = all(ring_cells) and all((astar(a, b)[1] or 99) < 1.2 for a, b in zip(ring_cells, ring_cells[1:] + ring_cells[:1]))   # no detours
print("%-40s %s" % ("round bar: walk all the way round", "OK" if ring_ok else "BLOCKED"))
print("ALL OK" if all(results.values()) and p and p1 and p2 and ring_ok else "SOME BLOCKED")
bpy.app.driver_namespace["ashfall_nav"] = dict(paths=paths, pos=pos, FZ=FZ)
