## Outpost-42's stairs, smooth (docs/OUTPOST42.md "Colour and stairs"): every flight in the city rebuilt as
##   steps    the visible flight, RISE (0.19 m) a step, TREAD deep -- no collision (*_Steps_NoCol)
##   ramp     an invisible ramp under them carrying the collision (*_StairRamp_*_ColOnly: o42_import.gd keeps its
##            collision and drops its mesh) -- the player and the NPCs glide up it instead of stepping 0.3 m at a time
##   rails    handrails both sides (with collision: you can't walk off the side)
## ending at the same landing as before. The flights: the compact polish's (outpost42_polish.py flights(): the spokes'
## galleries, the tram platforms, the Underdecks' stairwells, the Docks' catwalks and stage), the Grand Concourse's four
## grand staircases (never rebuilt: 0.375 m steps) and the Docks' control booths' stairs. The old catwalk-to-booth
## flights (they ran into the rebuilt booths' back walls) are gone.
## Writes assets/models/zones/outpost42/city/stairs.json (every flight's foot, top and width in Godot city space) for
## tools/verify_stairs.gd. Safe to re-run (scene["o42_stairs"] = STAIRS_VERSION; it rebuilds what it built).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_stairs.py [-- --dry]
import bpy, bmesh, json, math, os, sys
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_p = open(os.path.join(HERE, "outpost42_polish.py"), encoding="utf-8").read()
exec(_p[:_p.index("\ndef main():")])                  # (o42_lib, the warp W, flights(), remove_old(), W3(), BOOTH...)

STAIRS_VERSION = 3
RISE_V2 = 0.19
TREAD_V2 = 0.30
## Dropped: the old catwalk -> booth flights (they ran into the rebuilt booths' back walls) and the two secret
## ladders (they rose into the street's deck under the hatches; the hatches carry you through: o42_places.gd).
DROP = ("Docks_Booth_-1", "Docks_Booth_1", "Underdecks_Secret1", "Underdecks_Secret4")
HEADROOM = 2.5
LANDING = 0.8
## What a ray up from a flight may hit and simply be moved off it (an island of a merged decoration object, or a whole
## small object); anything else (decks, shells, roofs) gets a stairwell cut through it.
MOVABLE = ("Sign", "Neon", "Holo", "Lit", "Cable", "Banner", "Lamp", "Light", "Clutter", "Dress", "Strip", "Screen", "Drone")
OUT = os.path.join(REPO_ROOT, "assets", "models", "zones", "outpost42", "city", "stairs.json")
REG = []


def concourse_specs():
    out = []
    for k in range(4):
        a = math.radians(45 + 90 * k)
        d = Vector((math.cos(a), math.sin(a), 0.0))
        out.append(("Concourse_%d" % (k + 1), d * 37.0, d, 10.0, 9.0, 19.4, 24, True, "GrandConcourse"))
    return out


def flight(name, foot, nd, w, z0, rise, coll, m="Floor", rail_m="Bronze", rails=True):
    """A flight from `foot` (front edge's middle, at z0) along `nd` up `rise`: visible steps, the ramp, the rails."""
    nd = Vector((nd.x, nd.y, 0.0)).normalized()
    pp = Vector((-nd.y, nd.x, 0.0))
    n = max(2, int(math.ceil(rise / RISE_V2 - 1e-6)))
    R = n * TREAD_V2
    yaw = math.atan2(nd.y, nd.x)
    steps = Part("O42Fix_Stairs_" + name + "_Steps")
    for i in range(n):
        h = rise * (i + 1) / n
        c = foot + nd * (TREAD_V2 * (i + 0.5))
        steps.box((c.x, c.y, z0 + h / 2), (TREAD_V2, w, h), m, yaw=yaw)
    steps.finish(coll, nocol=True)
    # the ramp: through the steps' middles (never more than half a step above or below a tread), flat the last half tread
    ramp = Part("O42Fix_StairRamp_" + name)
    _poly = ramp.poly
    ramp.poly = lambda pts, mm: _poly(list(reversed(pts)), mm)     # (the faces below listed clockwise: outward = flipped)
    # (from the floor half a tread in front of the first step: no lip at the foot)
    prof = [(-TREAD_V2 / 2, z0), (R - TREAD_V2 / 2, z0 + rise), (R, z0 + rise)]
    base = z0 - 0.3
    L = [foot + pp * (-w / 2) + nd * x for x, _ in prof]
    Rr = [foot + pp * (w / 2) + nd * x for x, _ in prof]
    zs = [z for _, z in prof]
    for i in range(len(prof) - 1):
        ramp.poly([(L[i].x, L[i].y, zs[i]), (Rr[i].x, Rr[i].y, zs[i]), (Rr[i + 1].x, Rr[i + 1].y, zs[i + 1]), (L[i + 1].x, L[i + 1].y, zs[i + 1])], "Grate")
        ramp.poly([(L[i].x, L[i].y, base), (L[i].x, L[i].y, zs[i]), (L[i + 1].x, L[i + 1].y, zs[i + 1]), (L[i + 1].x, L[i + 1].y, base)], "Grate")
        ramp.poly([(Rr[i + 1].x, Rr[i + 1].y, base), (Rr[i + 1].x, Rr[i + 1].y, zs[i + 1]), (Rr[i].x, Rr[i].y, zs[i]), (Rr[i].x, Rr[i].y, base)], "Grate")
        ramp.poly([(L[i + 1].x, L[i + 1].y, base), (Rr[i + 1].x, Rr[i + 1].y, base), (Rr[i].x, Rr[i].y, base), (L[i].x, L[i].y, base)], "Grate")
    e = len(prof) - 1
    ramp.poly([(L[0].x, L[0].y, base), (Rr[0].x, Rr[0].y, base), (Rr[0].x, Rr[0].y, zs[0]), (L[0].x, L[0].y, zs[0])], "Grate")
    ramp.poly([(Rr[e].x, Rr[e].y, base), (L[e].x, L[e].y, base), (L[e].x, L[e].y, zs[e]), (Rr[e].x, Rr[e].y, zs[e])], "Grate")
    ramp.finish(coll, name=ramp.name + "_ColOnly")
    if rails:
        rp = Part("O42Fix_Stairs_" + name + "_Rail")
        for s in (-1, 1):
            a = foot + pp * s * (w / 2 + 0.12) + Vector((0, 0, z0 + 1.0))
            b = a + nd * R + Vector((0, 0, rise))
            rp.beam(a, b, 0.08, rail_m)
        rp.finish(coll)
    top = foot + nd * R
    gd = lambda v, z: [round(v.x, 2), round(z, 2), round(-v.y, 2)]
    REG.append({"name": name, "foot": gd(foot, z0), "top": gd(top, z0 + rise), "width": round(w, 2), "steps": n})
    FLIGHTS.append((name, foot.copy(), nd.copy(), w, z0, rise, R, coll))
    return R


FLIGHTS = []


def _surface(x, z0, rise, R):
    return z0 + rise * min(max((x + TREAD_V2 / 2) / R, 0.0), 1.0)


def _mine(o, name):
    return o.name.startswith(("O42Fix_Stairs_" + name + "_", "O42Fix_StairRamp_" + name + "_", "O42Fix_StairWell_" + name))


def _hits(f):
    """What the rays up from flight `f` (and its landing) hit inside HEADROOM: [(object, face index, location)]."""
    name, foot, nd, w, z0, rise, R, _ = f
    pp = Vector((-nd.y, nd.x, 0.0))
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    out = []
    x = 0.0
    while x <= R + LANDING + 1e-6:
        zs = _surface(x, z0, rise, R)
        for k in (-0.47, -0.25, 0.0, 0.25, 0.47):
            o = foot + nd * x + pp * (w * k)
            org = Vector((o.x, o.y, zs + (0.08 if x <= R - 0.05 else 0.4)))    # (a kerb at the landing: a step)
            for _ in range(4):                               # (past our own stair's parts)
                ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, org, Vector((0, 0, 1)), distance=HEADROOM + 0.05 - (org.z - zs))
                if not ok:
                    break
                orig = ob.original
                if _mine(orig, name) or orig.name.startswith(("O42Fix_StairRamp_", "O42Fix_Stairs_", "RO_")) \
                        or "Door" in orig.name or "O42_RenderOnly" in [c.name for c in orig.users_collection]:
                    org = loc + Vector((0, 0, 0.02))
                    continue
                out.append((orig, idx, loc.copy(), x))
                break
        x += 0.5
    return out


def _cutter(f):
    """A closed prism over the flight: from 0.3 m above its walking line to HEADROOM + 0.2 above, the flight's width."""
    name, foot, nd, w, z0, rise, R, _ = f
    pp = Vector((-nd.y, nd.x, 0.0))
    xs = [-0.6, R - TREAD_V2 / 2, R + LANDING + 0.4]
    zb = [_surface(x, z0, rise, R) + 0.05 for x in xs]
    zt = [z + HEADROOM - 0.1 for z in zb]
    bm = bmesh.new()
    L = [bm.verts.new((foot + nd * x + pp * (-w / 2)).to_tuple()) for x in xs]
    Rv = [bm.verts.new((foot + nd * x + pp * (w / 2)).to_tuple()) for x in xs]
    for i, v in enumerate(L):
        v.co.z = zb[i]
    for i, v in enumerate(Rv):
        v.co.z = zb[i]
    Lt = [bm.verts.new((v.co.x, v.co.y, zt[i])) for i, v in enumerate(L)]
    Rt = [bm.verts.new((v.co.x, v.co.y, zt[i])) for i, v in enumerate(Rv)]
    for i in range(len(xs) - 1):
        bm.faces.new((L[i], L[i + 1], Rv[i + 1], Rv[i]))
        bm.faces.new((Lt[i], Rt[i], Rt[i + 1], Lt[i + 1]))
        bm.faces.new((L[i], Lt[i], Lt[i + 1], L[i + 1]))
        bm.faces.new((Rv[i], Rv[i + 1], Rt[i + 1], Rt[i]))
    bm.faces.new((L[0], Rv[0], Rt[0], Lt[0]))
    e = len(xs) - 1
    bm.faces.new((L[e], Lt[e], Rt[e], Rv[e]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("O42_StairCutter")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("O42_StairCutter", me)
    SC.collection.objects.link(ob)
    return ob


def _cut(o, f, lo=0.05, x_end=None):
    """Object `o`'s faces split along the clearance's edges (both sides, both ends) near the flight, and every face
    inside the clearance (from 0.3 m over the walking line to HEADROOM + 0.2) deleted: the stairwell."""
    name, foot, nd, w, z0, rise, R, _ = f
    pp = Vector((-nd.y, nd.x, 0.0))
    mw = o.matrix_world
    inv = mw.inverted()
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.transform(mw)
    x0, x1 = -0.6, (R + LANDING + 0.4) if x_end is None else x_end

    def local(v):
        d = v - foot
        return d.dot(nd), d.dot(pp)

    def near(fc):
        xs, ys = zip(*[local(v.co) for v in fc.verts])
        return max(xs) > x0 - 0.5 and min(xs) < x1 + 0.5 and max(ys) > -w / 2 - 0.5 and min(ys) < w / 2 + 0.5

    planes = [(foot + pp * (w / 2), pp), (foot - pp * (w / 2), pp)]
    xx = x0
    while xx < x1 + 1e-6:                                   # (pieces 1 m long: each tested against the sloped band)
        planes.append((foot + nd * xx, nd))
        xx += 1.0
    planes.append((foot + nd * x1, nd))
    for (pt, nrm) in planes:
        faces = [fc for fc in bm.faces if near(fc)]
        if not faces:
            continue
        edges = list({e for fc in faces for e in fc.edges})
        verts = list({v for fc in faces for v in fc.verts})
        bmesh.ops.bisect_plane(bm, geom=faces + edges + verts, plane_co=pt, plane_no=nrm)
    kill = []
    for fc in bm.faces:
        c = fc.calc_center_median()
        x, y = local(c)
        if not (x0 + 0.01 < x < x1 - 0.01 and abs(y) < w / 2 - 0.01):
            continue
        zb = _surface(x, z0, rise, R) + (lo if x <= R - 0.05 else 0.4)
        lo_z = min(v.co.z for v in fc.verts)
        hi_z = max(v.co.z for v in fc.verts)
        if hi_z > zb + 0.02 and lo_z < zb + HEADROOM - 0.1:       # (any of it in the band: slab edges too)
            kill.append(fc)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bm.transform(inv)
    bm.to_mesh(o.data)
    o.data.update()
    bm.free()
    return len(kill)


def _move_island(o, face_index, f):
    """The decoration island (or the whole small object) out of the flight's way, sideways past its edge."""
    name, foot, nd, w, z0, rise, R, _ = f
    pp = Vector((-nd.y, nd.x, 0.0))
    mw = o.matrix_world
    if face_index < 0 or len(o.data.polygons) < 400 or not o.data.polygons:
        vs = [mw @ Vector(c) for c in o.bound_box]
        off = _side_shift(vs, foot, pp, w)
        o.matrix_world = Matrix.Translation(off) @ o.matrix_world
        return "%s moved %.1f m aside" % (o.name, off.length)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    if face_index < 0 or face_index >= len(bm.faces):
        bm.free()
        return None
    f0 = bm.faces[face_index]
    isl, seen, stack = [], {f0.index}, [f0]
    while stack:
        fc = stack.pop()
        isl.append(fc)
        for e in fc.edges:
            for g in e.link_faces:
                if g.index not in seen:
                    seen.add(g.index)
                    stack.append(g)
    verts = {v for fc in isl for v in fc.verts}
    vs = [mw @ v.co for v in verts]
    size = max(max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3))
    if size > 8.0:
        bm.free()
        return None
    off = _side_shift(vs, foot, pp, w)
    loc = mw.inverted().to_3x3() @ off
    for v in verts:
        v.co += loc
    bm.to_mesh(o.data)
    o.data.update()
    bm.free()
    return "an island of %s (%.1f m) moved %.1f m aside" % (o.name, size, off.length)


def _side_shift(vs, foot, pp, w):
    """How far sideways (along pp) points `vs` must go to clear the flight's width (+0.3 m), towards their own side."""
    d = [(v - foot).dot(pp) for v in vs]
    mid = (max(d) + min(d)) / 2
    if mid >= 0:
        return pp * max(0.0, w / 2 + 0.3 - min(d))
    return -pp * max(0.0, max(d) + w / 2 + 0.3)


def clear_instances():
    """Instanced pack props (railings, lamps, crates: the point-cloud instancers) standing in a flight's walking space
    or across its landing: their points deleted."""
    import numpy as np
    samples = []
    for f in FLIGHTS:
        name, foot, nd, w, z0, rise, R, _ = f
        pp = Vector((-nd.y, nd.x, 0.0))
        pts = []
        x = -0.3
        while x <= R + LANDING + 1e-6:
            zs = _surface(x, z0, rise, R)
            for k in (-0.5, -0.45, -0.4, -0.2, 0.0, 0.2, 0.4, 0.45, 0.5):
                c = foot + nd * x + pp * (w * k)
                for h in (0.02, 0.08, 0.3, 0.8, 1.3, 1.8, 2.2):
                    pts.append((c.x, c.y, zs + h))
            x += 0.1
        samples.append((name, np.array(pts)))
    # small whole objects (signs, plates, props) whose bounds take in a point of the walking space: moved aside
    flights = {f[0]: f for f in FLIGHTS}
    for o in list(bpy.data.objects):
        if o.type != "MESH" or o.get("instances_of") or o.name.startswith(("O42Fix_", "RO_", "LIB_")) or "Door" in o.name                 or o.hide_render or "O42_RenderOnly" in [c.name for c in o.users_collection] or not o.users_collection:
            continue
        if o.users_collection[0].name == "O42_Library":
            continue
        bb = np.array([list(o.matrix_world @ Vector(c)) for c in o.bound_box])
        lo, hi = bb.min(axis=0), bb.max(axis=0)
        if (hi - lo).max() > (16.0 if "Sign" in o.name else 6.0):
            continue
        for name, pts in samples:
            inside = ((pts > lo + 0.02) & (pts < hi - 0.02)).all(axis=1)
            if inside.any():
                print("[o42_stairs] %s: %s" % (name, _move_island(o, -1, flights[name])))
                break
    for o in list(bpy.data.objects):
        if o.type != "MESH" or not o.get("instances_of") or not any(m.type == "NODES" for m in o.modifiers):
            continue
        src = bpy.data.meshes.get("O42_" + o["instances_of"]) or bpy.data.meshes.get("O42G_" + o["instances_of"])
        if src is None:
            continue
        lo = np.array([min(v.co[i] for v in src.vertices) for i in range(3)])
        hi = np.array([max(v.co[i] for v in src.vertices) for i in range(3)])
        me = o.data
        n = len(me.vertices)
        co = np.zeros(n * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(n, 3)
        rot = np.zeros(n * 3)
        me.attributes["rot"].data.foreach_get("vector", rot)
        rot = rot.reshape(n, 3)
        scl = np.zeros(n * 3)
        me.attributes["scl"].data.foreach_get("vector", scl)
        scl = scl.reshape(n, 3)
        mw = np.array(o.matrix_world)
        kill = set()
        for name, pts in samples:
            bb0, bb1 = pts.min(axis=0) - 6, pts.max(axis=0) + 6
            for i in range(n):
                wp = mw[:3, :3] @ co[i] + mw[:3, 3]
                if (wp < bb0).any() or (wp > bb1).any():
                    continue
                c, sn = math.cos(-rot[i][2]), math.sin(-rot[i][2])
                d = pts - wp
                lx = (c * d[:, 0] - sn * d[:, 1]) / max(scl[i][0], 1e-4)
                ly = (sn * d[:, 0] + c * d[:, 1]) / max(scl[i][1], 1e-4)
                lz = d[:, 2] / max(scl[i][2], 1e-4)
                inside = (lx > lo[0]) & (lx < hi[0]) & (ly > lo[1]) & (ly < hi[1]) & (lz > lo[2]) & (lz < hi[2])
                if inside.any():
                    kill.add(i)
                    print("[o42_stairs] %s: a %s (%s) out of its way" % (name, o["instances_of"], o.name))
        if kill:
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.verts[i] for i in sorted(kill)], context="VERTS")
            bm.to_mesh(me)
            me.update()
            bm.free()
            o["instance_count"] = len(me.vertices)


def clear_overhead():
    """Every flight: what's over it inside HEADROOM moved off (decoration) or cut through (decks, roofs, shells: a
    stairwell), with guard rails round the cut on the floor above."""
    for f in FLIGHTS:
        name, foot, nd, w, z0, rise, R, coll = f
        for attempt in range(3):
            hits = _hits(f)
            if not hits:
                break
            cut_targets = {}
            for (o, idx, loc, x) in hits:
                if o.type != "MESH":
                    continue
                if any(k in o.name for k in MOVABLE) or o.data.get("sfw_source"):
                    msg = _move_island(o, idx, f)
                    if msg:
                        print("[o42_stairs] %s: %s" % (name, msg))
                        continue
                cut_targets.setdefault(o.name, (o, []))[1].append((loc, x))
            if not cut_targets:
                continue
            for oname, (o, locs) in cut_targets.items():
                if o.data.users > 1:
                    o.data = o.data.copy()
                gone = _cut(o, f)
                print("[o42_stairs] %s: a stairwell cut through %s (%d ray hits, %d faces out)" % (name, oname, len(locs), gone))
        for _ in range(4):                              # (what the cuts left -- the faces the rays still hit -- out)
            left = [h for h in _hits(f) if not any(k in h[0].name for k in MOVABLE) and not h[0].data.get("sfw_source")]
            if not left:
                break
            by = {}
            for (o, idx, loc, x) in left:
                by.setdefault(o.name, (o, set()))[1].add(idx)
            for oname, (o, idxs) in by.items():
                bm = bmesh.new()
                bm.from_mesh(o.data)
                bm.faces.ensure_lookup_table()
                kill = [bm.faces[i] for i in idxs if 0 <= i < len(bm.faces)]
                bmesh.ops.delete(bm, geom=kill, context="FACES")
                bm.to_mesh(o.data)
                o.data.update()
                bm.free()
                print("[o42_stairs] %s: %d more face(s) of %s out" % (name, len(kill), oname))
        left = _hits(f)
        if left:
            print("[o42_stairs] %s: STILL %d hits over it (%s) at %s" % (name, len(left), sorted({h[0].name for h in left}),
                  sorted({(round(h[3], 1), round(h[2].z - _surface(h[3], z0, rise, R), 2)) for h in left})))


def lips():
    """Anything with collision standing proud of a flight's walking line (an old step left behind, a slab's edge, a
    kerb): rays down from 0.45 m over the line to it; what they meet more than 3 cm above it is cut away (decoration
    moved aside) -- the climb is the ramp's alone."""
    dg = bpy.context.evaluated_depsgraph_get()
    for f in FLIGHTS:
        name, foot, nd, w, z0, rise, R, _ = f
        pp = Vector((-nd.y, nd.x, 0.0))
        for attempt in range(10):
            dg = bpy.context.evaluated_depsgraph_get()
            dg.update()
            found = {}
            x = 0.0
            while x <= R - 0.05 + 1e-6:                     # (the flight only: a kerb at the landing is a step)
                zs = _surface(x, z0, rise, R)
                for k in (-0.4, -0.2, 0.0, 0.2, 0.4):
                    c = foot + nd * x + pp * (w * k)
                    org = Vector((c.x, c.y, zs + 0.45))
                    for _ in range(4):
                        ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, org, Vector((0, 0, -1)), distance=org.z - (zs + 0.03))
                        if not ok:
                            break
                        o = ob.original
                        if o.name.startswith(("O42Fix_Stairs_", "O42Fix_StairRamp_", "O42Fix_StairWell_", "RO_")) or "NoCol" in o.name or "Door" in o.name or o.type != "MESH" or any(k2 in o.name for k2 in ("Holo", "Neon", "Strip", "Lit_", "Glow", "Light")):
                            org = loc - Vector((0, 0, 0.01))
                            continue
                        found.setdefault(o.name, (o, []))[1].append((idx, round(loc.z - zs, 2), round(x, 1)))
                        break
                x += 0.25
            if not found:
                break
            for oname, (o, hits) in found.items():
                if any(k in o.name for k in MOVABLE) or o.data.get("sfw_source"):
                    print("[o42_stairs] %s: lip from %s -- %s" % (name, oname, _move_island(o, hits[0][0], f)))
                    continue
                if o.data.users > 1:
                    o.data = o.data.copy()
                if attempt == 0:
                    gone = _cut(o, f, lo=0.03, x_end=R - 0.05)
                else:                                       # (what the split left: the faces the rays met)
                    bm = bmesh.new()
                    bm.from_mesh(o.data)
                    bm.faces.ensure_lookup_table()
                    mwl = o.matrix_world

                    def inside(fc):
                        for v in fc.verts:
                            d = mwl @ v.co - foot
                            if d.dot(nd) > R - 0.05 or d.dot(nd) < -0.6 or abs(d.dot(pp)) > w / 2 + 0.3:
                                return False
                        return True
                    kill = list({bm.faces[h[0]] for h in hits if 0 <= h[0] < len(bm.faces) and inside(bm.faces[h[0]])})
                    bmesh.ops.delete(bm, geom=kill, context="FACES")
                    bm.to_mesh(o.data)
                    o.data.update()
                    bm.free()
                    gone = len(kill)
                print("[o42_stairs] %s: a lip in %s cut away (%d faces; up to %.2f m proud, at %s m)" % (name, oname, gone, max(h[1] for h in hits), sorted({h[2] for h in hits})[:6]))


SIDE = 1.4          # how much of a flight's top a side landing opens (m)


def side_landings():
    """A flight whose top has no floor straight ahead but one beside it (the Docks' catwalk stairs arrive alongside
    their catwalk): its handrail on that side stops SIDE m short of the top, a grate plate bridges from its edge to the
    floor there (with collision), and the railings / posts standing in that gap go."""
    import numpy as np
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()

    def floor(p, z):
        org = Vector((p.x, p.y, z + 0.6))
        for _ in range(6):
            ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, org, Vector((0, 0, -1)), distance=max(0.05, org.z - (z - 0.4)))
            if not ok or loc.z < z - 0.4:
                return False
            o = ob.original
            if o.name.startswith(("O42Fix_Stairs_", "O42Fix_StairRamp_", "RO_")) or "NoCol" in o.name:
                org = loc - Vector((0, 0, 0.01))
                continue
            return abs(loc.z - z) < 0.35
        return False

    for f in FLIGHTS:
        name, foot, nd, w, z0, rise, R, coll = f
        pp = Vector((-nd.y, nd.x, 0.0))
        top = z0 + rise
        end = foot + nd * R
        if floor(end + nd * LANDING, top):
            continue
        side = None
        reach = 1.0
        for off in (1.0, 1.4, 1.8):                      # (how far out the floor beside it starts)
            for sgn in (1, -1):
                if floor(end - nd * 0.5 + pp * sgn * (w / 2 + off), top):
                    side, reach = sgn, off
                    break
            if side is not None:
                break
        if side is None:
            print("[o42_stairs] %s: NO floor straight on or beside its top" % name)
            continue
        # the handrail on that side: rebuilt stopping SIDE short of the top
        old = bpy.data.objects.get("O42Fix_Stairs_" + name + "_Rail")
        rail_m = "Hazard" if old and any(m and m.name == "O42_Hazard" for m in old.data.materials) else "Bronze"
        if old:
            bpy.data.objects.remove(old, do_unlink=True)
        rp = Part("O42Fix_Stairs_" + name + "_Rail")
        for sgn in (-1, 1):
            a = foot + pp * sgn * (w / 2 + 0.12) + Vector((0, 0, z0 + 1.0))
            L = R - (SIDE if sgn == side else 0.0)
            b = a + nd * L + Vector((0, 0, rise * L / R))
            rp.beam(a, b, 0.08, rail_m)
        rp.finish(coll)
        # the bridge: from the flight's edge out onto that floor, along its last SIDE m, at the top's height
        bw = reach + 0.2
        bp = Part("O42Fix_Stairs_" + name + "_SideLanding")
        c = end - nd * (SIDE / 2) + pp * side * (w / 2 + bw / 2)
        bp.box((c.x, c.y, top - 0.08), (SIDE, bw, 0.16), "Grate", yaw=math.atan2(nd.y, nd.x))
        bp.finish(coll)
        # what stands in the gap: instanced railings and posts out
        pts = []
        xx = R - SIDE
        while xx <= R + 1e-6:
            for lat in [w / 2 - 0.1] + [w / 2 + 0.2 + 0.3 * i for i in range(int(bw / 0.3) + 1)]:
                q = foot + nd * xx + pp * side * lat
                for h in (0.1, 0.5, 0.9):
                    pts.append((q.x, q.y, top + h))
            xx += 0.1
        _clear_points_in(name, np.array(pts))
        print("[o42_stairs] %s: a side landing on its %s side" % (name, "left" if side > 0 else "right"))


def _clear_points_in(name, pts):
    """Instanced pack props (point-cloud instancers) whose bounds take in any of `pts`: their points deleted."""
    import numpy as np
    for o in list(bpy.data.objects):
        if o.type != "MESH" or not o.get("instances_of") or not any(m.type == "NODES" for m in o.modifiers):
            continue
        src = bpy.data.meshes.get("O42_" + o["instances_of"]) or bpy.data.meshes.get("O42G_" + o["instances_of"])
        if src is None:
            continue
        lo = np.array([min(v.co[i] for v in src.vertices) for i in range(3)])
        hi = np.array([max(v.co[i] for v in src.vertices) for i in range(3)])
        me = o.data
        n = len(me.vertices)
        co = np.zeros(n * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(n, 3)
        rot = np.zeros(n * 3)
        me.attributes["rot"].data.foreach_get("vector", rot)
        rot = rot.reshape(n, 3)
        scl = np.zeros(n * 3)
        me.attributes["scl"].data.foreach_get("vector", scl)
        scl = scl.reshape(n, 3)
        mw = np.array(o.matrix_world)
        bb0, bb1 = pts.min(axis=0) - 6, pts.max(axis=0) + 6
        kill = []
        for i in range(n):
            wp = mw[:3, :3] @ co[i] + mw[:3, 3]
            if (wp < bb0).any() or (wp > bb1).any():
                continue
            c, sn = math.cos(-rot[i][2]), math.sin(-rot[i][2])
            d = pts - wp
            lx = (c * d[:, 0] - sn * d[:, 1]) / max(scl[i][0], 1e-4)
            ly = (sn * d[:, 0] + c * d[:, 1]) / max(scl[i][1], 1e-4)
            lz = d[:, 2] / max(scl[i][2], 1e-4)
            if ((lx > lo[0]) & (lx < hi[0]) & (ly > lo[1] - 0.05) & (ly < hi[1] + 0.05) & (lz > lo[2]) & (lz < hi[2])).any():
                kill.append(i)
        if kill:
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.verts[i] for i in kill], context="VERTS")
            bm.to_mesh(me)
            me.update()
            bm.free()
            o["instance_count"] = len(me.vertices)
            print("[o42_stairs] %s: %d %s out of its side landing" % (name, len(kill), o["instances_of"]))


def wells():
    """Guard rails on the floor above round each opening over a flight (cut by clear_overhead, now or on an earlier
    run): rays down along the flight at the landing's level find where that floor resumes (x_edge); an opening longer
    than 2 m gets rails both sides, and one across at x_edge where the floor's there to stand on."""
    for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_StairWell_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    dg = bpy.context.evaluated_depsgraph_get()
    for f in FLIGHTS:
        name, foot, nd, w, z0, rise, R, coll = f
        top = z0 + rise
        x = R - 0.4
        x_edge = None
        while x > 0.0:
            c = foot + nd * x
            org = Vector((c.x, c.y, top + 0.6))
            ok = False
            for _ in range(6):
                ok, loc, nrm, idx, ob, mtx = SC.ray_cast(dg, org, Vector((0, 0, -1)), distance=max(0.05, org.z - (top - 0.3)))
                if ok and (ob.original.name.startswith(("O42Fix_", "RO_")) or "NoCol" in ob.original.name):
                    org = loc - Vector((0, 0, 0.01))
                    ok = False
                    continue
                break
            if ok and abs(loc.z - top) < 0.35:
                x_edge = x
                break
            x -= 0.25
        if x_edge is None or R - x_edge <= 2.0:            # (a free-standing flight, or only a lip trimmed: no well)
            continue
        well(f, x_edge, True)
        print("[o42_stairs] %s: rails round its well from %.1f m" % (name, x_edge))


def well(f, x_open, cross=True):
    """Guard rails on the floor above round the opening over flight `f` (both long sides; across at x_open)."""
    name, foot, nd, w, z0, rise, R, coll = f
    pp = Vector((-nd.y, nd.x, 0.0))
    top = z0 + rise
    p = Part("O42Fix_StairWell_%s_%d" % (name, len([o for o in bpy.data.objects if o.name.startswith("O42Fix_StairWell_" + name)])))
    for s in (-1, 1):
        a = foot + nd * x_open + pp * s * (w / 2 + 0.15)
        b = foot + nd * (R - 0.2) + pp * s * (w / 2 + 0.15)
        p.beam((a.x, a.y, top + 1.0), (b.x, b.y, top + 1.0), 0.06, "Bronze")
        p.beam((a.x, a.y, top + 0.5), (b.x, b.y, top + 0.5), 0.04, "Bronze")
        k = max(1, int((b - a).length / 1.5))
        for i in range(k + 1):
            c = a + (b - a) * (i / k)
            p.box((c.x, c.y, top + 0.5), (0.08, 0.08, 1.0), "Bronze")
    if cross:
        a = foot + nd * x_open + pp * (-(w / 2 + 0.15))
        b = foot + nd * x_open + pp * (w / 2 + 0.15)
        p.beam((a.x, a.y, top + 1.0), (b.x, b.y, top + 1.0), 0.06, "Bronze")
        p.beam((a.x, a.y, top + 0.5), (b.x, b.y, top + 0.5), 0.04, "Bronze")
    p.finish(coll)


## Flights set aside from their warped line (m, to their right going up): the Docks' catwalk stairs ran 0.23 m under
## the edge of the catwalk deck along the hangar wall beside them (you brushed it on the way down).
SHIFT = {"Docks_Catwalk_1": -0.35, "Docks_Catwalk_-1": 0.35}


def rebuild(spec, coll):
    """The polish's flight (or the Concourse's), at RISE_V2 / TREAD_V2, ending at the same warped landing."""
    name, start, d, width, rise, run, n_old, rails, _ = spec
    d = d.normalized()
    t = W3(*(start + d * run).xy)
    f0 = W3(*start.xy)
    nd = (t - f0).normalized() if (t - f0).length > 0.01 else (W3(start.x + d.x, start.y + d.y) - f0).normalized()
    pp_old = Vector((-d.y, d.x, 0))
    # its width: from the squeeze alone, not a doorway's stretch (one at its foot made a Concourse flight 7.5 m wide,
    # under balustrades warped for 6 m)
    k = (Vector(W_plain(*(start + pp_old).xy)) - Vector(W_plain(*start.xy))).length
    w = max(1.6, min(width, width * k))
    n = max(2, int(math.ceil(rise / RISE_V2 - 1e-6)))
    foot = t - nd * (n * TREAD_V2) + Vector((-nd.y, nd.x, 0.0)) * SHIFT.get(name, 0.0)
    R = flight(name, foot, nd, w, start.z, rise, coll, m="Floor" if start.z >= -1 else "Grate",
               rail_m="Hazard" if spec[8] in ("ArrivalDocks", "Underdecks") else "Bronze", rails=rails)
    print("[o42_stairs] %-20s %d steps of %.2f m, %.1f m long, %.1f m wide" % (name, n, rise / n, R, w))


def booth_stairs():
    """The control booths: their stair (inside the booth's own Part) out, a smooth flight in to the same door."""
    wall_y = W(70.0, 372.0)[1]
    for x in (-70.0, 70.0):
        s = 1 if x > 0 else -1
        ob = bpy.data.objects.get("O42Fix_Booth_%d" % s)
        if ob is None:
            print("[o42_stairs] no booth %d" % s)
            continue
        cx = W(x, 376.0)[0]
        y0 = wall_y + 0.6
        door = cx - s * BOOTH[0] / 2
        top_x = door - s * 0.15
        sy = y0 + (DOOR[0] + DOOR[1]) / 2
        # its old steps and handrails: everything of the Part outside the booth's box (below its floor, beyond its door)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        kill = []
        for isl in _islands(bm):
            vs = {v for fc in isl for v in fc.verts}
            mx = (max(v.co.x for v in vs) + min(v.co.x for v in vs)) / 2
            my = (max(v.co.y for v in vs) + min(v.co.y for v in vs)) / 2
            if (mx - door) * s < -0.4 and abs(my - sy) < 1.2:
                kill += isl
        bmesh.ops.delete(bm, geom=list(set(kill)), context="FACES")
        bm.to_mesh(ob.data)
        ob.data.update()
        bm.free()
        R, fx = booth_flight(s, ob)
        print("[o42_stairs] booth %d: %d faces of old stair out; new flight %.1f m from x %.1f" % (s, len(set(kill)), R, fx))




def booth_flight(s, ob):
    """A booth's stair: a switchback beside it, on the hangar floor. From a landing at its door a flight runs down into
    the hangar (+y) along the booth's side, turns on a landing half way down and comes back beside itself to the floor
    by the hangar's inner wall. Both legs stand outside the mouth of the way to the Concourse (|x| 17.1 m): a straight
    flight from the floor was 24 m long and, with the city shrunk, walled that mouth off; one from the catwalk ring left
    the controllers out of the navmesh (the catwalk is 1.3 m of grating). Returns (length, foot x)."""
    vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
    cx = (max(v.x for v in vs) + min(v.x for v in vs)) / 2
    y0 = min(v.y for v in vs)
    door = cx - s * BOOTH[0] / 2
    sy = y0 + (DOOR[0] + DOOR[1]) / 2
    w, gap, top = 1.6, 0.2, 15.2
    n = int(math.ceil(top / RISE_V2 - 1e-6))
    n1 = n // 2
    z_mid = top * (n - n1) / n                       # (the lower leg takes the odd step)
    run1 = n1 * TREAD_V2
    run2 = (n - n1) * TREAD_V2
    x1 = door - s * (0.25 + w / 2)                   # the upper leg, next to the booth
    x2 = x1 - s * (w + gap)                          # the lower leg, inside it
    ya = sy + 0.8                                    # the door landing's far edge: the upper leg's top
    yb = ya + max(run1, run2)                        # the turn landing's near edge
    coll = ob.users_collection[0]
    R1 = flight("Docks_BoothStair_%d_Upper" % s, Vector((x1, ya + run1, 0.0)), Vector((0.0, -1.0, 0.0)), w, z_mid,
                top - z_mid, coll, m="Grate", rail_m="Hazard")
    R2 = flight("Docks_BoothStair_%d" % s, Vector((x2, yb - run2, 0.0)), Vector((0.0, 1.0, 0.0)), w, 0.0, z_mid, coll,
                m="Grate", rail_m="Hazard")
    xo, xi = door - s * 0.05, x2 - s * (w / 2 + 0.05)        # outer and inner x of the turn landing
    lp = Part("O42Fix_Stairs_Docks_BoothStair_%d_Landing" % s)
    # at the door (it bridges the booth's sill to the upper leg)
    lp.box(((door + x1 - s * (w / 2)) / 2, sy, top - 0.1), (abs(door - (x1 - s * (w / 2))), 1.6, 0.2), "Grate")
    ex = x1 - s * (w / 2 + 0.06)
    lp.beam((ex, sy - 0.8, top + 1.0), (ex, ya, top + 1.0), 0.08, "Hazard")
    lp.beam((door, sy - 0.86, top + 1.0), (ex, sy - 0.86, top + 1.0), 0.08, "Hazard")
    # the turn
    lp.box(((xo + xi) / 2, yb + 0.9, z_mid - 0.1), (abs(xo - xi), 1.8, 0.2), "Grate")
    if run2 > run1:                                  # the upper leg ends short of yb: its landing tongue
        lp.box((x1, (ya + run1 + yb) / 2, z_mid - 0.1), (w + 0.1, yb - ya - run1, 0.2), "Grate")
    lp.beam((xo, yb + 1.86, z_mid + 1.0), (xi, yb + 1.86, z_mid + 1.0), 0.08, "Hazard")
    lp.beam((xo + s * 0.06, yb - (yb - ya - run1), z_mid + 1.0), (xo + s * 0.06, yb + 1.86, z_mid + 1.0), 0.08, "Hazard")
    lp.beam((xi - s * 0.06, yb, z_mid + 1.0), (xi - s * 0.06, yb + 1.86, z_mid + 1.0), 0.08, "Hazard")
    lp.finish(coll)
    return R1 + R2, x2


def clear_mine():
    for o in [o for o in bpy.data.objects if o.name.startswith(("O42Fix_Stairs_", "O42Fix_StairRamp_"))]:
        bpy.data.objects.remove(o, do_unlink=True)


def main():
    if not SC.get("o42_polish"):
        raise SystemExit("run outpost42_polish.py first")
    first = int(SC.get("o42_stairs", 0)) == 0
    specs = {s[0]: s for s in flights()}
    colls = {}
    for o in bpy.data.objects:
        if o.name.startswith("O42Fix_Stairs_") and not o.name.endswith(("_Steps_NoCol", "_Rail")):
            colls[o.name[len("O42Fix_Stairs_"):]] = o.users_collection[0]
    if first:
        # the Concourse's grand staircases: the old steps out (the compact pass only warped them)
        objs = [o for o in bpy.data.collections["Outpost42_City"].all_objects
                if o.type == "MESH" and not o.data.name.startswith(("O42_", "O42G_")) and not o.modifiers and o.parent is None]
        for spec in concourse_specs():
            gone, owner = remove_old(spec, objs)
            colls[spec[0]] = owner.users_collection[0] if owner else bpy.data.collections["GrandConcourse_Arch"]
            print("[o42_stairs] %s: old steps out of %d object(s)" % (spec[0], gone))
    for k, c in list(colls.items()):
        if k.startswith("Concourse_") or k in specs:
            continue
        colls.pop(k)
    clear_mine()
    for spec in list(specs.values()) + concourse_specs():
        if spec[0] in DROP:
            print("[o42_stairs] %s: dropped (it led nowhere)" % spec[0])
            continue
        coll = colls.get(spec[0]) or bpy.data.collections[spec[8] + "_Arch"]
        rebuild(spec, coll)
    if first:
        booth_stairs()
    else:
        # (re-run: the booths' flights were cleared with the rest; lay them again)
        for s in (-1, 1):
            R, fx = booth_flight(s, bpy.data.objects["O42Fix_Booth_%d" % s])
            print("[o42_stairs] booth %d: flight %.1f m from x %.1f" % (s, R, fx))
    clear_overhead()
    clear_instances()
    lips()
    side_landings()
    wells()
    SC["o42_stairs"] = STAIRS_VERSION
    REG.sort(key=lambda r: r["name"])
    with open(OUT, "w", newline="\n") as fh:
        json.dump({"stairs": REG}, fh, indent="\t")
    print("[o42_stairs] %d flights -> %s" % (len(REG), OUT))
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_stairs] saved")


main()
