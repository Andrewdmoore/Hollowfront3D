## Ashfall Station expansion (~40% more enclosed area): the north-east wall run (segments 034-042) is replaced by a
## new wall around a district annex north-east of the Hub, the terrain inside is flattened (lower-only, the North
## road west of x = -1.5 keeps its ground), the plaza dirt / wall grime is recoloured, and props whose ground moved
## are re-seated. The annex is laid out on the district axis AX (local +y = 72 deg, the Hub's NNE face).
## Run once on hollowfront_outpost.blend, before last_light.py.
import math
import numpy as np
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
from mathutils.bvhtree import BVHTree
D = math.radians
sc = bpy.context.scene
assert not sc.get("ashfall_expanded"), "already expanded"

AX = Frame((0, 0, 0), D(-18))
def W(u, v):
    p = AX.at(u, v)
    return Vector((p.x, p.y))

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

# ---------------------------------------------------------------- old wall line (as terrain_desert.py built it)
def post_xy(name):
    return Vector(bpy.data.objects[name].location.xy)
old_posts = [o.location.xy.copy() for o in bpy.data.objects if o.name.startswith("PerimeterWall_Post_")]
ocx = sum(p.x for p in old_posts) / len(old_posts); ocy = sum(p.y for p in old_posts) / len(old_posts)
OLD_POLY = np.array(sorted([(p.x, p.y) for p in old_posts], key=lambda p: math.atan2(p[1] - ocy, p[0] - ocx)))

def seg_ends(name):
    m = bpy.data.objects[name].matrix_world
    return [(m @ Vector((sx * 1.52, 0, 0))).xy for sx in (-1, 1)]
S = max(seg_ends("PerimeterWall_Seg_033"), key=lambda p: p.y)
E = max(seg_ends("PerimeterWall_Seg_043"), key=lambda p: p.x)

# ---------------------------------------------------------------- replace segments 034-042
for k in range(34, 43):
    for n in (f"PerimeterWall_Seg_{k:03d}", f"PerimeterWall_Post_{k:03d}", f"PerimeterWall_Light_{k:03d}",
              f"Light_PerimeterWall_Light_{k:03d}"):
        remove(n)

AMBER_L = bpy.data.objects["Light_PerimeterWall_Light_006"].data
CYAN_L = bpy.data.objects["Light_PerimeterWall_Light_012"].data
corners = [S, W(29, 24), W(29, 45), W(25, 50), W(1, 50), W(-4.5, 45), E]
segs = []
for e, (a, b) in enumerate(zip(corners, corners[1:])):
    n = max(1, round((b - a).length / 3.04))
    for i in range(n):
        p0 = a + (b - a) * (i / n); p1 = a + (b - a) * ((i + 1) / n)
        segs.append((e, i, n, (p0 + p1) / 2, (p1 - p0).length, math.atan2((p1 - p0).y, (p1 - p0).x)))
# walk-through gaps (3 m, like the old wall): middle of the east run and of the north run
GAPS = {k for k, s in enumerate(segs) if s[0] in (1, 3) and s[1] == s[2] // 2}
new_posts = []
lamp = 0
for k, (e, i, n, c, L, ang) in enumerate(segs):
    if k in GAPS:
        new_posts.append(c.copy())          # keeps the terrain wall line closed across the gap, as before
        continue
    num = 101 + k
    tone = "rust" if (k + 1) % 5 == 0 else "ash_grey_dark"
    obj(f"PerimeterWall_Seg_{num}", [box(-L / 2 - 0.02, L / 2 + 0.02, -0.28, 0.28, -1.5, 1.5)], tone, "PerimeterWalls",
        WORLD, (c.x, c.y, 1.5), ang)
    obj(f"PerimeterWall_Post_{num}", [cylz(0, 0, -0.18, 0.18, 0.12, 6)], "dark_metal", "PerimeterWalls", WORLD, (c.x, c.y, 3.18))
    new_posts.append(c.copy())
    if (k + 1) % 6 == 3:
        amber = lamp % 2 == 0; lamp += 1
        obj(f"PerimeterWall_Light_{num}", [box(-0.08, 0.08, -0.08, 0.08, -0.08, 0.08)], "amber" if amber else "cyan",
            "PerimeterWalls", WORLD, (c.x, c.y, 3.4))
        remove(f"Light_PerimeterWall_Light_{num}")
        lo = bpy.data.objects.new(f"Light_PerimeterWall_Light_{num}", (AMBER_L if amber else CYAN_L).copy())
        lo.location = (c.x, c.y, 3.4)
        collection("Lights").objects.link(lo)
        NEW.append(lo.name)

# new wall line in chain order: old 001-033, new run, old 043-060
def idx(o):
    return int(o.name[-3:])
olds = sorted([o for o in bpy.data.objects if o.name.startswith("PerimeterWall_Post_0")], key=idx)
NEW_POLY = np.array([(o.location.x, o.location.y) for o in olds if idx(o) <= 33] + [(p.x, p.y) for p in new_posts]
                    + [(o.location.x, o.location.y) for o in olds if idx(o) >= 43])

def area(P):
    return abs(np.sum(P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1])) / 2
print("wall area %.0f -> %.0f m2 (x%.3f), new segments %d, gaps %d" % (area(OLD_POLY), area(NEW_POLY),
      area(NEW_POLY) / area(OLD_POLY), len(segs) - len(GAPS), len(GAPS)))

# ---------------------------------------------------------------- terrain (same field as terrain_desert.py)
WIND = math.radians(20)
wdir = np.array((math.cos(WIND), math.sin(WIND))); wperp = np.array((-wdir[1], wdir[0]))
ROAD_Y, ROAD_X0 = -7.0, 26.0

def vnoise(x, y, scale, seed):
    r = np.random.default_rng(seed).random((64, 64))
    gx, gy = x / scale, y / scale
    ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    fx, fy = gx - ix, gy - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    def R(a, b): return r[a % 64, b % 64]
    return (R(ix, iy) * (1 - fx) + R(ix + 1, iy) * fx) * (1 - fy) + (R(ix, iy + 1) * (1 - fx) + R(ix + 1, iy + 1) * fx) * fy

def outside_dist(x, y, poly):
    A, B = poly, np.roll(poly, -1, axis=0)
    P = np.stack([x, y], -1)[..., None, :]
    AB = (B - A)[None]
    t = np.clip(((P - A[None]) * AB).sum(-1) / (AB * AB).sum(-1), 0, 1)
    d = np.linalg.norm(P - (A[None] + t[..., None] * AB), axis=-1).min(-1)
    xi, yi = x[..., None], y[..., None]
    cond = ((A[:, 1] > yi) != (B[:, 1] > yi)) & (xi < (B[:, 0] - A[:, 0]) * (yi - A[:, 1]) / (B[:, 1] - A[:, 1] + 1e-12) + A[:, 0])
    return np.where(cond.sum(-1) % 2 == 1, -d, d)

def road_mask(x, y):
    return (1 - smoothstep(5.0, 12.0, np.abs(y - ROAD_Y))) * smoothstep(ROAD_X0 - 2, ROAD_X0 + 2, x)

def height(x, y, poly):
    d = outside_dist(x, y, poly)
    s = x * wdir[0] + y * wdir[1]; q = x * wperp[0] + y * wperp[1]
    h1 = 3.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 38 + 1.3 * np.sin(q * 2 * np.pi / 90))) ** 2
    h2 = 1.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 17 + 0.8 * np.sin(q * 2 * np.pi / 41) + 1.0)) ** 2
    n = 1.2 * vnoise(x, y, 23.0, 3)
    amp = 0.4 + np.clip(d / 60.0, 0, 1) * 0.85
    ramp = smoothstep(5.0, 22.0, d) * (1 - 0.95 * road_mask(x, y))
    return ramp * amp * (h1 + h2 + n)

ter = bpy.data.objects["Terrain_Ground"]; me = ter.data
NV = len(me.vertices)
co = np.zeros(NV * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
faces_v = [tuple(p.vertices) for p in me.polygons]
bvh_old = BVHTree.FromPolygons([tuple(v) for v in co], faces_v)
X, Y, H_old = co[:, 0], co[:, 1], co[:, 2].copy()
H_new = height(X, Y, NEW_POLY)
# only inside the annex and a ~15 m skirt around it (the far dunes and everything placed on them stay put), and
# keep the North road's ground (x < -1.5) as it was
w = smoothstep(-1.5, 2.0, X) * smoothstep(4.0, 8.0, Y) * (1 - smoothstep(10.0, 18.0, outside_dist(X, Y, NEW_POLY)))
H = H_old - w * np.maximum(H_old - H_new, 0.0)
co[:, 2] = H
me.vertices.foreach_set("co", co.ravel())
me.update()
print("terrain: %d verts lowered, max drop %.2f m" % (int((H_old - H > 1e-4).sum()), float((H_old - H).max())))

# recolour the faces whose wall distance or shape changed (same palette / rules as terrain_desert.py)
def srgb_to_lin(c):
    c = np.asarray(c, dtype=float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
F = len(me.polygons)
cen = np.zeros(F * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
nor = np.zeros(F * 3); me.polygons.foreach_get("normal", nor); nor = nor.reshape(-1, 3)
fx, fy, fz = cen[:, 0], cen[:, 1], cen[:, 2]
fd_old = outside_dist(fx, fy, OLD_POLY); fd = outside_dist(fx, fy, NEW_POLY)
vchg = np.abs(H_old - H) > 1e-4
fchg = np.array([any(vchg[i] for i in f) for f in faces_v])
changed = ((np.abs(fd - fd_old) > 0.02) & (np.minimum(fd, fd_old) < 12.0)) | fchg    # dirt / grime saturate by 10.5 m
jit = np.random.default_rng(5).random(F)
SAND = np.array((0.74, 0.67, 0.56)); SAND_L = np.array((0.84, 0.77, 0.63)); SAND_D = np.array((0.62, 0.55, 0.45))
DIRT = np.array((0.56, 0.48, 0.39)); GRAVEL = np.array((0.53, 0.47, 0.40)); BASE_DARK = np.array((0.47, 0.40, 0.33))
col = np.tile(SAND, (F, 1))
crest = np.clip(fz / 4.5, 0, 1)[:, None]
col = col * (1 - crest) + SAND_L * crest
lee = smoothstep(-0.05, -0.30, nor[:, 0] * wdir[0] + nor[:, 1] * wdir[1])[:, None]
col = col * (1 - 0.45 * lee) + SAND_D * 0.45 * lee
gn = vnoise(fx, fy, 14.0, 21) * 0.75 + vnoise(fx, fy, 5.0, 22) * 0.25
gravel = smoothstep(0.68, 0.74, gn + 0.05 * (jit - 0.5))[:, None]
col = col * (1 - 0.85 * gravel) + GRAVEL * 0.85 * gravel
pd_raw = 1 - smoothstep(2.0, 9.0, fd + 3.0 * (vnoise(fx, fy, 6.0, 31) - 0.5))
pd = np.maximum(pd_raw, road_mask(fx, fy) * 0.9 * (1 - smoothstep(4.0, 12.0, np.abs(fy - ROAD_Y))))
col = col * (1 - pd[:, None]) + (DIRT * (1 - 0.5 * gravel) + GRAVEL * 0.5 * gravel) * pd[:, None]
near_base = (1 - smoothstep(0.0, 2.5, np.abs(fd)))[:, None]
col = col * (1 - 0.6 * near_base) + BASE_DARK * 0.6 * near_base
col = col * (0.97 + 0.06 * jit)[:, None]
lin = srgb_to_lin(np.clip(col, 0, 1))

loop_tot = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", loop_tot)
loop_start = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_start", loop_start)
attr = me.color_attributes["Col"]
rgba = np.zeros(len(me.loops) * 4, dtype=np.float32); attr.data.foreach_get("color", rgba); rgba = rgba.reshape(-1, 4)
mat_idx = np.zeros(F, dtype=int); me.polygons.foreach_get("material_index", mat_idx)
uvl = me.uv_layers["UVMap"]
uvs = np.zeros(len(me.loops) * 2, dtype=np.float32); uvl.data.foreach_get("uv", uvs); uvs = uvs.reshape(-1, 2)
li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
for f in np.nonzero(changed)[0]:
    sl = slice(loop_start[f], loop_start[f] + loop_tot[f])
    rgba[sl, :3] = lin[f]; rgba[sl, 3] = 1.0
    mat_idx[f] = int(pd[f] > 0.5)
    lx, ly = co[li[sl], 0], co[li[sl], 1]
    tile = 6.0 if mat_idx[f] == 0 else 5.0
    uvs[sl, 0] = (lx * wdir[0] + ly * wdir[1]) / tile
    uvs[sl, 1] = (lx * wperp[0] + ly * wperp[1]) / tile
attr.data.foreach_set("color", rgba.ravel())
me.polygons.foreach_set("material_index", mat_idx)
uvl.data.foreach_set("uv", uvs.ravel())
me.update()
print("terrain faces recoloured", int(changed.sum()))

# ---------------------------------------------------------------- props: move the outcrop out of the annex, re-seat
bvh_new = BVHTree.FromPolygons([tuple(v) for v in co], faces_v)
def gz(bvh, x, y):
    hit = bvh.ray_cast(Vector((x, y, 100)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else 0.0
moved = []
for o in bpy.data.collections["Desert_Outcrops"].objects:
    if o.name.startswith("Outcrop_04_"):
        x0, y0 = o.location.x, o.location.y
        o.location.x += 8.0; o.location.y += 24.0
        o.location.z += gz(bvh_new, o.location.x, o.location.y) - gz(bvh_old, x0, y0)
        moved.append(o.name)
reseated = []
for cn in ("Debris", "Desert_Outcrops", "Ashen_Wastes"):
    for o in bpy.data.collections[cn].objects:
        if o.name in moved or o.type not in ("MESH", "LIGHT"):
            continue
        x, y = o.matrix_world.translation.xy
        dz = gz(bvh_new, x, y) - gz(bvh_old, x, y)
        if abs(dz) > 0.01:
            o.location.z += dz
            reseated.append("%s %+.2f" % (o.name, dz))
print("outcrop moved:", moved)
print("re-seated:", reseated)

sc["ashfall_expanded"] = True
sc["ashfall_annex_corners"] = [tuple(c) for c in corners]
finish()
