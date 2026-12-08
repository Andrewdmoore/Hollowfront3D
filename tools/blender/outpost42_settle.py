## Outpost-42: props pushed back out of the walls (docs/OUTPOST42.md "Shrink pass"). Runs after outpost42_signs.py on
## every rebuild (idempotent: a settled prop isn't in a wall).
## The shrink (and the compact pass before it) moved pack props whole, at full size, while the walls behind them
## followed the warp: benches ended up half into the ring's bulkheads, planters and vending machines into the
## building fronts, crates into the shells (tools/verify_world_integrity.gd PROP_IN_WALL). Each one is pushed out:
##   instanced pack props   (Prop_*, Env_Plant*, Generic_Tree*: the point-cloud instancers) -- point by point
##   loose props            the listed objects (LOOSE)
##   the arcade             the game room's cabinets (a merged fill): moved as one, clear of the chess tables
##   stair tops             a gap between a flight's top step and the floor it lands on (the tram flights' tops: 0.4 to
##                          0.8 m short of the track deck; a player steps across, the navmesh stops): a plate across
##   cracks                 the audit's FLOOR_HOLE spots (o42_floor_cracks.json, from its report on the shrunk city): where the floor has a slot no wider
##                          than 1 m (between two warped deck pieces; the navmesh runs over it), a floor plate
##                          (O42Fix_FloorPatch_n); wider openings are reported, not covered
## How: rays from the footprint's centre along its own four axes at knee height; whatever architecture they meet
## inside the footprint pushes it back (+ MARGIN), as long as the floor is still under it there.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_settle.py
import bpy, bmesh, json, math, os
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())                 # (Part, mat)
SPOTS = os.path.join(HERE, "o42_floor_cracks.json")      # (the audit's FLOOR_HOLE spots on the shrunk city, before)
MARGIN = 0.05
MIN_PEN = 0.15           # (less than this into a wall: flush, left alone)
MAX_PUSH = 2.5           # (more: something else is wrong -- reported, not moved)
PROPS = ("Prop_", "Env_Plant", "Generic_Tree")
## Architecture: what a prop must stand clear of (our meshes by name; the pack's building kit by its instances).
ARCH = ("Shell", "Buildings", "Bulkheads", "Glass", "Tower", "Comms", "Wall", "Track", "Steps", "Pillar", "Column",
        "Facades", "RecordsTower")
KIT = ("Bld_Corp_", "Bld_Pod_", "Bld_Column", "Bld_Wall", "Bld_Railing", "Bld_Elevator", "Bld_Barrier")
LOOSE = ["Commerce_AlleyCrate_029_NoCol", "Docks_Cargo_02_NoCol", "Docks_Cargo_04_NoCol",
         "Academy_Botany_Planter_3_NoCol", "Underdecks_Market_Crate_2_NoCol", "Underdecks_Market_Crate_3_NoCol"]
ARCADE = "Leisure_GameRoom_Fill_NoCol"
SC = bpy.context.scene


# ------------------------------------------------------------------ the architecture, as BVH trees with bounds

TREES = []          # (bvh, lo, hi, name)


def _add_tree(verts, polys, name):
    if not polys:
        return
    a = np.array(verts)
    TREES.append((BVHTree.FromPolygons(verts, polys, all_triangles=False), a.min(axis=0), a.max(axis=0), name))


def build_arch():
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type != "MESH" or o.get("instances_of") or not any(k in o.name for k in ARCH):
            continue
        if o.name.startswith(("RO_",)) or "Holo" in o.name or "Neon" in o.name:
            continue
        me = o.evaluated_get(dg).to_mesh()
        mw = o.matrix_world
        _add_tree([tuple(mw @ v.co) for v in me.vertices], [tuple(p.vertices) for p in me.polygons], o.name)
        o.evaluated_get(dg).to_mesh_clear()
    for o, src, wp, yaw, s in placements(KIT):
        m = Matrix.Translation(wp) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))
        _add_tree([tuple(m @ v.co) for v in src.vertices], [tuple(p.vertices) for p in src.polygons], o.name)
    for o, src, pts in instancers(KIT):
        loc = [tuple(v.co) for v in src.vertices]
        polys = [tuple(p.vertices) for p in src.polygons]
        for (wp, yaw, s) in pts:
            m = Matrix.Translation(wp) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))
            _add_tree([tuple(m @ Vector(v)) for v in loc], polys, src.name)
    print("[o42_settle] %d architecture pieces" % len(TREES))


def ray(o, d, dist):
    """The nearest architecture hit along o + d * t, t <= dist: (t, normal, name) or None."""
    e = o + d * dist
    lo = np.minimum(o, e) - 0.01
    hi = np.maximum(o, e) + 0.01
    best = None
    for (t, a, b, nm) in TREES:
        if (b < lo).any() or (a > hi).any():
            continue
        loc, n, i, dd = t.ray_cast(o, d, dist)
        if loc is not None and (best is None or dd < best[0]):
            best = (dd, n, nm)
    return best


def floor_under(p, base):
    """Is there a floor (anything) within 0.35 m of `base` under point p?"""
    dg = bpy.context.evaluated_depsgraph_get()
    hit, loc, *_ = SC.ray_cast(dg, Vector((p.x, p.y, base + 0.3)), Vector((0, 0, -1)), distance=0.7)
    if hit:
        return True
    r = ray(Vector((p.x, p.y, base + 0.3)), Vector((0, 0, -1)), 0.7)
    return r is not None


# ------------------------------------------------------------------ the push

def push_for(c, axes, half, y):
    """How far (world xy) a footprint centred at c, with local axes `axes` and half extents `half`, must move to clear
    the architecture at height y."""
    push = Vector((0.0, 0.0, 0.0))
    for ax, h in zip(axes, half):
        for sgn in (1, -1):
            d = ax * sgn
            r = ray(Vector((c.x, c.y, y)), d, h)
            if r is None:
                continue
            pen = h - r[0]
            if pen > MIN_PEN:
                push -= d * (pen + MARGIN)
    return push


def placements(only):
    """The pack's placements of library meshes whose name has any of `only`: objects sharing an O42_* / O42G_* mesh
    (their own transform), as [(object, mesh, world position, yaw, scale)]."""
    out = []
    for o in bpy.data.objects:
        if o.type != "MESH" or o.get("instances_of") or not o.data.name.startswith(("O42_", "O42G_")):
            continue
        if not any(k in o.data.name for k in only):
            continue
        mw = o.matrix_world
        loc, rot, scl = mw.decompose()
        out.append((o, o.data, loc, rot.to_euler().z, (scl.x, scl.y, scl.z)))
    return out


def clear_at(c, axes, half, y):
    """Nothing of the architecture inside the footprint at c: no ray from c along its axes meets a wall before
    half - MIN_PEN, and none meets a back face (c inside a wall)."""
    for ax, h in zip(axes, half):
        for sgn in (1, -1):
            r = ray(Vector((c.x, c.y, y)), ax * sgn, h)
            if r is None:
                continue
            if r[1].dot(ax * sgn) > 0.0 or h - r[0] > MIN_PEN:
                return False
    return True


def search_clear(c, axes, half, y, base, reach=2.0):
    """The smallest move (0.25 m steps, `reach` round) that leaves the footprint clear, on floor: a Vector or None."""
    n = int(reach / 0.25)
    offs = sorted(((i * 0.25, j * 0.25) for i in range(-n, n + 1) for j in range(-n, n + 1)), key=lambda t: t[0] ** 2 + t[1] ** 2)
    for (dx, dy) in offs[1:]:
        if dx * dx + dy * dy > reach * reach:
            break
        q = c + Vector((dx, dy, 0.0))
        if clear_at(q, axes, half, y) and floor_under(q, base):
            return Vector((dx, dy, 0.0))
    return None


def instancers(only):
    out = []
    for o in bpy.data.objects:
        k = o.get("instances_of")
        if o.type != "MESH" or not k or not any(m.type == "NODES" for m in o.modifiers) or not any(s in k for s in only):
            continue
        src = bpy.data.meshes.get("O42_" + k) or bpy.data.meshes.get("O42G_" + k)
        if src is None:
            continue
        me = o.data
        n = len(me.vertices)
        co = np.zeros(n * 3)
        me.vertices.foreach_get("co", co)
        rot = np.zeros(n * 3)
        me.attributes["rot"].data.foreach_get("vector", rot)
        scl = np.zeros(n * 3)
        me.attributes["scl"].data.foreach_get("vector", scl)
        mw = o.matrix_world
        pts = [(mw @ Vector(co[i * 3:i * 3 + 3]), float(rot[i * 3 + 2]), scl[i * 3:i * 3 + 3]) for i in range(n)]
        out.append((o, src, pts))
    return out


def settle_instances(stats):
    for o, src, pts in instancers(PROPS):
        lo = Vector([min(v.co[i] for v in src.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in src.vertices) for i in range(3)])
        mwi = o.matrix_world.inverted()
        moved = 0
        for i, (wp, yaw, s) in enumerate(pts):
            R = Matrix.Rotation(yaw, 3, "Z")
            mid = R @ Vector(((lo.x + hi.x) / 2 * s[0], (lo.y + hi.y) / 2 * s[1], 0.0))
            half = ((hi.x - lo.x) / 2 * s[0], (hi.y - lo.y) / 2 * s[1])
            axes = (R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0)))
            base = wp.z + lo.z * s[2]
            y = base + min(0.6, (hi.z - lo.z) * s[2] * 0.5)
            total = Vector((0, 0, 0))
            for _ in range(3):
                p = push_for(wp + mid + total, axes, half, y)
                if p.length < 1e-3:
                    break
                total += p
            if total.length < 1e-3:
                continue
            if total.length > MAX_PUSH or not floor_under(wp + mid + total, base):
                stats["left"].append("%s at (%.1f, %.1f, %.1f): %.2f m" % (src.name, wp.x, -wp.y, wp.z, total.length))
                continue
            o.data.vertices[i].co = mwi @ (wp + total)
            moved += 1
        if moved:
            o.data.update()
            stats["instances"] += moved


def settle_placements(stats):
    moved = []          # (lo, hi (world xy box), base, top, push)
    riders = []
    for o, src, wp, yaw, s in placements(PROPS):
        if any(k in o.name for k in ("Holo", "Hang", "Sign", "Symbol", "Billboard")) or any(k in src.name for k in ("Symbol", "Billboard")):
            continue
        lo = Vector([min(v.co[i] for v in src.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in src.vertices) for i in range(3)])
        R = Matrix.Rotation(yaw, 3, "Z")
        mid = R @ Vector(((lo.x + hi.x) / 2 * s[0], (lo.y + hi.y) / 2 * s[1], 0.0))
        half = ((hi.x - lo.x) / 2 * s[0], (hi.y - lo.y) / 2 * s[1])
        axes = (R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0)))
        base = wp.z + lo.z * s[2]
        y = base + min(0.6, (hi.z - lo.z) * s[2] * 0.5)
        c = wp + mid
        if clear_at(c, axes, half, y):
            riders.append((o, c, base))
            continue
        total = Vector((0, 0, 0))
        for _ in range(3):
            p = push_for(c + total, axes, half, y)
            if p.length < 1e-3:
                break
            total += p
        if not clear_at(c + total, axes, half, y):
            # (pushed from both sides -- a rib through its middle: the nearest clear spot instead)
            total = search_clear(c, axes, half, y, base) or Vector((MAX_PUSH + 1, 0, 0))
        if total.length > MAX_PUSH or not floor_under(c + total, base):
            riders.append((o, c, base, "%s (%s) at (%.1f, %.1f, %.1f): %.2f m" % (o.name, src.name, wp.x, wp.z, -wp.y, total.length)))
            continue
        o.matrix_world = Matrix.Translation(total) @ o.matrix_world
        r = max(half)
        moved.append((c - Vector((r, r, 0)), c + Vector((r, r, 0)), base, base + (hi.z - lo.z) * s[2], total))
        stats["instances"] += 1
    # (what stands on a moved prop -- a palm in its planter -- goes with it)
    for rd in riders:
        o, c, base = rd[0], rd[1], rd[2]
        for (a0, a1, b0, b1, push) in moved:
            if a0.x <= c.x <= a1.x and a0.y <= c.y <= a1.y and b0 + 0.05 < base <= b1 + 0.1:
                o.matrix_world = Matrix.Translation(push) @ o.matrix_world
                stats["instances"] += 1
                break
        else:
            if len(rd) > 3:
                stats["left"].append(rd[3])


def settle_loose(stats):
    for nm in LOOSE:
        o = bpy.data.objects.get(nm)
        if o is None or o.type != "MESH":
            continue
        vs = [o.matrix_world @ v.co for v in o.data.vertices]
        lo = Vector([min(v[i] for v in vs) for i in range(3)])
        hi = Vector([max(v[i] for v in vs) for i in range(3)])
        c = (lo + hi) / 2
        total = Vector((0, 0, 0))
        for _ in range(3):
            p = push_for(c + total, (Vector((1, 0, 0)), Vector((0, 1, 0))), ((hi.x - lo.x) / 2, (hi.y - lo.y) / 2),
                         lo.z + min(0.6, (hi.z - lo.z) * 0.5))
            if p.length < 1e-3:
                break
            total += p
        if 1e-3 < total.length <= MAX_PUSH and floor_under(c + total, lo.z):
            o.matrix_world = Matrix.Translation(total) @ o.matrix_world
            stats["loose"] += 1
            print("[o42_settle] %s moved %.2f m" % (nm, total.length))
        elif total.length > MAX_PUSH:
            stats["left"].append("%s: %.2f m" % (nm, total.length))


# ------------------------------------------------------------------ the arcade

def settle_arcade(stats):
    """The game room's cabinets (the fill's loose parts standing on the floor, 0-2 m): as one group, to the nearest
    spot (0.25 m steps, 6 m round) where every cabinet stands on the bare floor, clear of the chess tables' chairs."""
    o = bpy.data.objects.get(ARCADE)
    if o is None:
        return
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    mw = o.matrix_world
    seen, groups = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        st, isl = [v], []
        seen.add(v.index)
        while st:
            a = st.pop()
            isl.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    st.append(b)
        ws = [mw @ x.co for x in isl]
        zs = [w.z for w in ws]
        groups.append((isl, ws, min(zs), max(zs)))
    cabs = [g for g in groups if g[2] < 0.05 and g[3] > 1.5 and max(w.x for w in g[1]) - min(w.x for w in g[1]) < 1.6]
    if not cabs:
        return
    # (the cabinets' parts: everything of the fill inside the cabinets' footprint, below 2.1 m)
    lo = Vector((min(min(w.x for w in g[1]) for g in cabs), min(min(w.y for w in g[1]) for g in cabs), 0))
    hi = Vector((max(max(w.x for w in g[1]) for g in cabs), max(max(w.y for w in g[1]) for g in cabs), 0))
    part = [g for g in groups if g[3] <= 2.1 and all(lo.x - 0.05 <= w.x <= hi.x + 0.05 and lo.y - 0.05 <= w.y <= hi.y + 0.05 for w in g[1])]
    chairs = [wp for (_, _, wp, _, _) in placements(("Chair", "Table", "Stool"))
              if lo.x - 6 < wp.x < hi.x + 6 and lo.y - 6 < wp.y < hi.y + 6]
    dg = bpy.context.evaluated_depsgraph_get()
    o.hide_set(True)
    o.hide_viewport = True
    dg.update()

    def clear(off):
        for g in cabs:
            gx0 = min(w.x for w in g[1]) + off.x
            gx1 = max(w.x for w in g[1]) + off.x
            gy0 = min(w.y for w in g[1]) + off.y
            gy1 = max(w.y for w in g[1]) + off.y
            for fx in (0.1, 0.5, 0.9):
                for fy in (0.1, 0.5, 0.9):
                    x = gx0 + (gx1 - gx0) * fx
                    yy = gy0 + (gy1 - gy0) * fy
                    hit, loc, *_ = SC.ray_cast(dg, Vector((x, yy, 2.4)), Vector((0, 0, -1)), distance=2.6)
                    if not hit or loc.z > 0.06:
                        return False
            for c in chairs:
                if gx0 - 0.4 < c.x < gx1 + 0.4 and gy0 - 0.4 < c.y < gy1 + 0.4:
                    return False
        return True

    best = None
    if clear(Vector((0, 0, 0))):
        best = Vector((0, 0, 0))
    else:
        for r in range(1, 25):
            for i in range(-r, r + 1):
                for j in range(-r, r + 1):
                    if max(abs(i), abs(j)) != r:
                        continue
                    off = Vector((i * 0.25, j * 0.25, 0))
                    if clear(off) and (best is None or off.length < best.length):
                        best = off
            if best is not None:
                break
    o.hide_set(False)
    o.hide_viewport = False
    if best is None:
        stats["left"].append("the arcade: no clear spot within 6 m")
        return
    if best.length < 1e-3:
        return
    # (then out of the wall it ends against)
    c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0)) + best
    p = push_for(c, (Vector((1, 0, 0)), Vector((0, 1, 0))), ((hi.x - lo.x) / 2, (hi.y - lo.y) / 2), 0.6)
    best = best + p
    inv = mw.inverted()
    for g in part:
        for v in g[0]:
            v.co = inv @ (mw @ v.co + best)
    bm.to_mesh(o.data)
    o.data.update()
    bm.free()
    stats["arcade"] = "%d cabinets moved (%.2f, %.2f) m" % (len(cabs), best.x, -best.y)
    print("[o42_settle] the arcade: %s" % stats["arcade"])


def patch_floors(stats):
    if not os.path.exists(SPOTS):
        return
    spots = json.load(open(SPOTS, encoding="utf-8"))
    dg = bpy.context.evaluated_depsgraph_get()
    n = len([o for o in bpy.data.objects if o.name.startswith("O42Fix_FloorPatch_")])
    for f in spots:
        gx, gy, gz = f["at"]
        cx, cy = gx, -gz
        cells = {}
        hits = []
        owner = None
        R = 8
        for i in range(-R, R + 1):
            for j in range(-R, R + 1):
                x, y = cx + i * 0.2, cy + j * 0.2
                ok, loc, nrm, _, ob, _ = SC.ray_cast(dg, Vector((x, y, gy + 0.8)), Vector((0, 0, -1)), distance=1.8)
                z = loc.z if ok and nrm.z > 0.7 and gy - 1.0 < loc.z < gy + 0.1 else None
                cells[(i, j)] = z
                if z is not None:
                    hits.append(z)
                    if owner is None or i * i + j * j < owner[0]:
                        owner = (i * i + j * j, ob.original)
        if len(hits) < 20 or owner is None:
            stats["holes"].append("(%.1f, %.1f, %.1f): no floor round it" % (gx, gy, gz))
            continue
        H = float(np.median(hits))
        gap = {k for k, z in cells.items() if z is None or abs(z - H) > 0.15}
        if not gap:
            continue                                     # (patched already, or nothing there)
        start = min(gap, key=lambda k: k[0] ** 2 + k[1] ** 2)
        comp, st = {start}, [start]
        while st:
            a = st.pop()
            for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                b = (a[0] + d[0], a[1] + d[1])
                if b in gap and b not in comp:
                    comp.add(b)
                    st.append(b)
        if start[0] ** 2 + start[1] ** 2 > 9:              # (no gap within 0.6 m of the spot)
            continue
        i0, i1 = min(k[0] for k in comp), max(k[0] for k in comp)
        j0, j1 = min(k[1] for k in comp), max(k[1] for k in comp)
        edge = i0 == -R or i1 == R or j0 == -R or j1 == R
        w = (min(i1 - i0, j1 - j0) + 1) * 0.2
        if w > 1.0 or (edge and w > 0.6 and min(i1 - i0, j1 - j0) * 0.2 > 1.0):
            stats["holes"].append("(%.1f, %.1f, %.1f): an opening %.1f m across, not a crack" % (gx, gy, gz, w))
            continue
        x0, x1 = cx + (i0 - 0.5) * 0.2 - 0.1, cx + (i1 + 0.5) * 0.2 + 0.1
        y0, y1 = cy + (j0 - 0.5) * 0.2 - 0.1, cy + (j1 + 0.5) * 0.2 + 0.1
        n += 1
        p = Part("O42Fix_FloorPatch_%d" % n)
        p.box(((x0 + x1) / 2, (y0 + y1) / 2, H - 0.05), (x1 - x0, y1 - y0, 0.1), "Floor")
        coll = owner[1].users_collection[0] if owner[1].users_collection else SC.collection
        p.finish(coll)
        stats["patches"] += 1
        print("[o42_settle] a floor plate over a %.1f x %.1f m crack at (%.1f, %.2f, %.1f) in %s" % (x1 - x0, y1 - y0, gx, H, gz, coll.name))


def stair_tops(stats):
    path = os.path.join(HERE, "..", "..", "assets", "models", "zones", "outpost42", "city", "stairs.json")
    if not os.path.exists(path):
        return
    dg = bpy.context.evaluated_depsgraph_get()
    for f in json.load(open(path, encoding="utf-8"))["stairs"]:
        nm = "O42Fix_Stairs_%s_TopPlate" % f["name"]
        if bpy.data.objects.get(nm):
            continue
        ft = Vector((f["foot"][0], -f["foot"][2], 0.0))
        tp = Vector((f["top"][0], -f["top"][2], 0.0))
        top = float(f["top"][1])
        nd = (tp - ft).normalized()
        pp = Vector((-nd.y, nd.x, 0.0))
        w = float(f["width"])
        gap_to = 0.0
        found = False
        x = 0.1
        while x <= 1.5:
            ok = True
            for lat in (-0.35, 0.0, 0.35):
                q = tp + nd * x + pp * (w * lat)
                h, loc, *_ = SC.ray_cast(dg, Vector((q.x, q.y, top + 0.5)), Vector((0, 0, -1)), distance=0.7)
                if not h or abs(loc.z - top) > 0.1:
                    ok = False
            if not ok:
                gap_to = x
            elif gap_to > 0.0:
                found = True
                break
            x += 0.1
        if not found:
            continue
        L = gap_to + 0.3                                 # (from the top step's edge onto the floor past the gap)
        c = tp + nd * (L / 2)
        p = Part(nm)
        p.box((c.x, c.y, top - 0.05), (L, w, 0.1), "Grate", yaw=math.atan2(nd.y, nd.x))
        o0 = bpy.data.objects.get("O42Fix_Stairs_%s_Rail" % f["name"])
        coll = o0.users_collection[0] if o0 and o0.users_collection else SC.collection
        p.finish(coll)
        stats["tops"] += 1
        print("[o42_settle] %s: a plate across the %.1f m gap at its top" % (f["name"], gap_to))


def main():
    stats = {"instances": 0, "loose": 0, "arcade": "", "left": [], "patches": 0, "holes": [], "tops": 0}
    stair_tops(stats)
    patch_floors(stats)
    build_arch()
    settle_arcade(stats)
    settle_loose(stats)
    settle_instances(stats)
    settle_placements(stats)
    print("[o42_settle] %d pack props and %d loose ones pushed out of walls; %s" % (stats["instances"], stats["loose"],
          stats["arcade"] or "the arcade clear"))
    for s in stats["left"]:
        print("[o42_settle] LEFT %s" % s)
    print("[o42_settle] %d floor plates over cracks" % stats["patches"])
    for s in stats["holes"]:
        print("[o42_settle] HOLE %s" % s)
    bpy.ops.wm.save_mainfile()


main()
