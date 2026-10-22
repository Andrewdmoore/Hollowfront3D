## Shared helpers for the Ashen Reaches zone props (on top of ashfall_lib: atlas tones, primitives, obj()).
import math, random
import numpy as np
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
from mathutils.bvhtree import BVHTree
D = math.radians

# this file also links the outpost (read-only): always use the local material copies
def local_mat(name):
    return next(m for m in bpy.data.materials if m.name == name and m.library is None)
M_ATLAS = local_mat("M_Outpost_Atlas")
M_EMIT = local_mat("M_Outpost_Atlas_Emissive")
if "red_optic" not in TONE_NAMES:
    TONE_NAMES.append("red_optic")
TI["red_optic"] = TONE_NAMES.index("red_optic")
EMISSIVE.add("red_optic")

# ---------------------------------------------------------------- ground (local terrain + zone chunks)
def _build_ground_bvh():
    verts, polys = [], []
    dg = bpy.context.evaluated_depsgraph_get()
    for o in bpy.data.objects:
        if o.type == "MESH" and (o.name == "Terrain_Ground" or o.name.startswith("Terrain_Zone_")):
            ev = o.evaluated_get(dg)
            me = ev.to_mesh()
            off = len(verts)
            verts += [tuple(o.matrix_world @ v.co) for v in me.vertices]
            polys += [tuple(off + i for i in p.vertices) for p in me.polygons]
            ev.to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)

GROUND = _build_ground_bvh()


def ground(x, y):
    hit = GROUND.ray_cast(Vector((x, y, 300.0)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else 0.0


def ground_min(x, y, r, n=3):
    return min(ground(x + dx, y + dy) for dx in np.linspace(-r, r, n) for dy in np.linspace(-r, r, n))


def ground_avg(x, y, r):
    return sum(ground(x + dx, y + dy) for dx in (-r, 0, r) for dy in (-r, 0, r)) / 9.0


def lathe(prof, seg=12, rot=0.0):
    v, f, rings = [], [], []
    for r_, z in prof:
        if r_ < 1e-6:
            rings.append([len(v)]); v.append((0.0, 0.0, z))
        else:
            idx = []
            for k in range(seg):
                a = rot + 2 * math.pi * k / seg
                idx.append(len(v)); v.append((r_ * math.cos(a), r_ * math.sin(a), z))
            rings.append(idx)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1:
            f += [(a[0], b[(k + 1) % seg], b[k]) for k in range(seg)]
        elif len(b) == 1:
            f += [(a[k], a[(k + 1) % seg], b[0]) for k in range(seg)]
        else:
            f += [(a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]) for k in range(seg)]
    if len(rings[0]) > 1: f.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1: f.append(tuple(rings[-1]))
    return v, f


def cyly(cx, cz, y0, y1, r, seg=10, r1=None):
    return xform(rotx(cylz(0, 0, y0, y1, r, seg, r1), D(-90)), Matrix.Translation((cx, 0, cz)))


def seg(p0, p1, r, n=4):
    """prism of radius r between two 3D points"""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    part = cylz(0, 0, 0, d.length, r, n)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return xform(part, Matrix.Translation(p0) @ q.to_matrix().to_4x4())


def truss(length, w, h, bays, r=0.07):
    """flat-lying lattice girder along +X from 0..length, w wide (Y), h tall (Z)"""
    parts = []
    corners = [(-w / 2, 0), (w / 2, 0), (-w / 2, h), (w / 2, h)]
    for cy, cz in corners:
        parts.append(seg((0, cy, cz), (length, cy, cz), r * 1.5, 4))
    for k in range(bays + 1):
        x = length * k / bays
        parts += [seg((x, -w / 2, 0), (x, w / 2, 0), r, 4), seg((x, -w / 2, h), (x, w / 2, h), r, 4),
                  seg((x, -w / 2, 0), (x, -w / 2, h), r, 4), seg((x, w / 2, 0), (x, w / 2, h), r, 4)]
        if k < bays:
            x2 = length * (k + 1) / bays
            parts += [seg((x, -w / 2, 0), (x2, -w / 2, h), r, 4), seg((x, w / 2, h), (x2, w / 2, 0), r, 4)]
    return parts


def fix_normals(names):
    for n in names:
        ob = bpy.data.objects.get(n)
        if ob is None or ob.type != "MESH":
            continue
        bm = bmesh.new(); bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(ob.data); bm.free()


def marker(name, x, y, coll, yaw=0.0, kind="ARROWS", size=2.0, z=None):
    zz = ground(x, y) if z is None else z
    return empty(name, WORLD, (x, y, zz), yaw, coll, kind, size)


# ---------------------------------------------------------------- roads (draped strips, no collision)
def polyline_points(pts, spacing):
    out = []
    for a, b in zip(pts[:-1], pts[1:]):
        a, b = Vector(a), Vector(b)
        n = max(1, int((b - a).length / spacing))
        out += [a.lerp(b, k / n) for k in range(n)]
    out.append(Vector(pts[-1]))
    return out


def road_strip(name, pts, coll, width=5.0, lift=0.12):
    """A dirt track draped over the ground: 5 vertices across, one row every 1.25 m."""
    remove(name)
    P = polyline_points(pts, 1.25)
    across = np.linspace(-width / 2, width / 2, 5)
    verts, faces, cols = [], [], []
    rng = np.random.default_rng(len(name))
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        nrm = Vector((-t.y, t.x))
        for a in across:
            q = p + nrm * a
            verts.append((q.x, q.y, ground(q.x, q.y) + lift))
    m = len(across)
    for i in range(len(P) - 1):
        for k in range(m - 1):
            a, b = i * m + k, i * m + k + 1
            faces.append((a, b, b + m, a + m))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    me.materials.append(local_mat("M_Desert_PackedDirt"))
    DIRT = np.array((0.56, 0.48, 0.39))
    F = len(me.polygons)
    lin = np.where(DIRT <= 0.04045, DIRT / 12.92, ((DIRT + 0.055) / 1.055) ** 2.4)
    colf = np.tile(lin, (F, 1)) * (0.94 + 0.08 * rng.random((F, 1)))
    edge = np.array([1.0 if (f % (m - 1)) in (0, m - 2) else 0.0 for f in range(F)])[:, None]
    SAND = np.array((0.74, 0.67, 0.56))
    sl = np.where(SAND <= 0.04045, SAND / 12.92, ((SAND + 0.055) / 1.055) ** 2.4)
    colf = colf * (1 - 0.45 * edge) + sl * 0.45 * edge                 # soft sandy shoulders
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    lt = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", lt)
    lc = np.repeat(colf, lt, axis=0)
    attr.data.foreach_set("color", np.concatenate([lc, np.ones((len(lc), 1))], -1).astype(np.float32).ravel())
    me.attributes.default_color_name = "Col"
    uvl = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
    V = np.array(verts)
    uvl.data.foreach_set("uv", (V[li, :2] / 5.0).astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.zeros(F, dtype=bool))
    ob = bpy.data.objects.new(name, me)
    collection(coll).objects.link(ob)
    return ob, P


# ---------------------------------------------------------------- beacons (same design as the local wastes beacons)
_beacon_n = [0]


def beacon(x, y, coll, lit=True, broken=False):
    _beacon_n[0] += 1
    i = _beacon_n[0]
    z = ground_min(x, y, 0.2) - 0.15
    BF = Frame((x, y, z), 0)
    tilt = (lambda p: roty(p, D(70))) if broken else (lambda p: p)
    obj(f"Zone_RoadBeacon_{i:02d}", [tilt(box(-0.07, 0.07, -0.07, 0.07, 0, 1.25)), box(-0.18, 0.18, -0.18, 0.18, 0, 0.12)],
        "dark_metal", coll, BF, rusty=True)
    obj(f"Zone_RoadBeacon_{i:02d}_Band", [tilt(box(-0.075, 0.075, -0.075, 0.075, 0.75, 0.9))], "hazard", coll, BF)
    obj(f"Zone_RoadBeacon_{i:02d}_Lamp", [tilt(cylz(0, 0, 1.25, 1.42, 0.09, 8))], "glass_dark" if broken else "amber", coll, BF)
    if lit and not broken:
        light(f"Light_ZoneBeacon_{i:02d}", BF, (0, 0, 1.6), 12, (1.0, 0.35, 0.15), coll=coll, radius=0.05)
    else:
        remove(f"Light_ZoneBeacon_{i:02d}")      # (a re-run with the roads changed: an earlier, lit beacon's light)


def beacons_along(P, coll, every=24.0, side=3.6, light_every=3, start=8.0, stop=8.0, broken_after=None):
    """Beacons along a road polyline, alternating sides; a real light on every `light_every`-th one."""
    total = 0.0
    dist = [0.0]
    for a, b in zip(P[:-1], P[1:]):
        total += (b - a).length
        dist.append(total)
    k = 0
    d = start
    while d < total - stop:
        i = next(j for j in range(1, len(dist)) if dist[j] >= d)
        a, b = P[i - 1], P[i]
        t = (d - dist[i - 1]) / max((b - a).length, 1e-6)
        p = a.lerp(b, t)
        tan = (b - a).normalized()
        nrm = Vector((-tan.y, tan.x)) * (side if k % 2 == 0 else -side)
        broken = broken_after is not None and d > broken_after
        beacon(p.x + nrm.x, p.y + nrm.y, coll, lit=(k % light_every == 0), broken=broken)
        k += 1
        d += every
    return k


# ---------------------------------------------------------------- rocks
_rock_n = [0]


def rock(x, y, size, coll, rng, tone="rock", sink=0.3, squash=1.0):
    _rock_n[0] += 1
    nm = f"Zone_Rock_{_rock_n[0]:03d}"
    remove(nm)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-0.22, 0.22, 3))
    sx, sy, sz = rng.uniform(1.0, 2.2) * size, rng.uniform(0.9, 1.8) * size, rng.uniform(0.7, 1.5) * size * squash
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
    bmesh.ops.transform(bm, matrix=Matrix.Rotation(rng.uniform(0, 6.28), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.25, 0.25), 4, "X"), verts=bm.verts)
    me = bpy.data.meshes.new(nm); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(nm, me)
    ob["atlas_tone"] = tone
    ob.location = (x, y, ground_min(x, y, size) - sink * sz)
    collection(coll).objects.link(ob)
    NEW.append(nm)
    return ob


def ridge(pts, coll, rng, n, size=(2.5, 6.0), avoid=()):
    """A rock ridge: n rocks scattered along a polyline, biggest in the middle."""
    P = polyline_points(pts, 1.0)
    made = 0
    for k in range(n):
        t = (k + rng.uniform(0.2, 0.8)) / n
        p = P[int(t * (len(P) - 1))]
        x, y = p.x + rng.uniform(-3, 3), p.y + rng.uniform(-3, 3)
        if any((Vector((x, y)) - Vector(c)).length < r for c, r in avoid):
            continue
        s = size[0] + (size[1] - size[0]) * math.sin(math.pi * t) * rng.uniform(0.6, 1.0)
        rock(x, y, s, coll, rng)
        made += 1
    return made


# ---------------------------------------------------------------- sand pads: flat walkable ground for structures
PAD_EDGE_TAPER = 3.75


def sand_pad(name, cx, cy, hw, hh, yaw, coll, slope=0.25, top=None, step=1.25):
    """Terrain_Pad_<name>: a sand mound whose flat top (rect hw x hh, rotated by yaw) sits at the highest ground under
    it (or `top`), with walkable slopes down until they meet the dunes. Returns the top height."""
    nm = "Terrain_Pad_" + name
    remove(nm)
    c, s = math.cos(yaw), math.sin(yaw)
    def world(u, v):
        return cx + c * u - s * v, cy + s * u + c * v
    if top is None:
        top = max(ground(*world(u, v)) for u in np.linspace(-hw, hw, 9) for v in np.linspace(-hh, hh, 7)) + 0.05
    lowest = min(ground(*world(u, v)) for u in np.linspace(-hw - 6, hw + 6, 9) for v in np.linspace(-hh - 6, hh + 6, 7))
    ext = min(32.0, (top - lowest) / slope + 3.0)
    us = np.arange(-hw - ext, hw + ext + 1e-6, step)
    vs = np.arange(-hh - ext, hh + ext + 1e-6, step)
    verts, raised = [], []
    for v in vs:
        for u in us:
            x, y = world(u, v)
            out = math.hypot(max(abs(u) - hw, 0.0), max(abs(v) - hh, 0.0))
            prof = top - slope * out
            g = ground(x, y) + 0.04
            # the mound's height over the ground tapers to nothing at the grid's border (where the ground falls away
            # further than `lowest` saw, the slope ends above it: an edge standing off the ground, a tent)
            edge = min(us[-1] - abs(u), vs[-1] - abs(v))
            prof = g + (prof - g) * min(max(edge / PAD_EDGE_TAPER, 0.0), 1.0) if prof > g else prof
            verts.append((x, y, max(prof, g)))
            raised.append(prof > g)
    nu = len(us)
    faces = []
    for j in range(len(vs) - 1):
        for i in range(nu - 1):
            q = (j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i)
            if any(raised[k] for k in q):
                faces.append(q)
    me = bpy.data.meshes.new(nm)
    me.from_pydata(verts, [], faces)
    me.validate()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    me.materials.append(local_mat("M_Desert_Sand"))
    F = len(me.polygons)
    rng_ = np.random.default_rng(len(nm))
    SAND = np.array((0.76, 0.69, 0.57))
    lin = np.where(SAND <= 0.04045, SAND / 12.92, ((SAND + 0.055) / 1.055) ** 2.4)
    nor = np.zeros(F * 3); me.polygons.foreach_get("normal", nor); nor = nor.reshape(-1, 3)
    shade = (0.93 + 0.1 * nor[:, 2:3]) * (0.97 + 0.06 * rng_.random((F, 1)))
    lt = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", lt)
    lc = np.repeat(np.tile(lin, (F, 1)) * shade, lt, axis=0)
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    attr.data.foreach_set("color", np.concatenate([lc, np.ones((len(lc), 1))], -1).astype(np.float32).ravel())
    me.attributes.default_color_name = "Col"
    uvl = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
    V = np.array([v.co[:] for v in me.vertices])
    wd = np.array((math.cos(math.radians(20)), math.sin(math.radians(20))))
    wp = np.array((-wd[1], wd[0]))
    uv = np.stack([V[li, :2] @ wd / 6.0, V[li, :2] @ wp / 6.0], -1)
    uvl.data.foreach_set("uv", uv.astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.zeros(F, dtype=bool))
    ob = bpy.data.objects.new(nm, me)
    collection(coll).objects.link(ob)
    return top
