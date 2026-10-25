## Ashen Reaches zone terrain: a ring of 8 chunks from the local terrain's edge (+/-200 m) out to the zone's extent
## (zone_layout.py: +/-420 m east-west, +/-300 m north-south, so the three quest hubs lie far apart).
## Heights reproduce the local terrain's height function exactly at the seam (same grid, same 2.5 m step), then fade
## in zone features: bigger dunes, mesas, canyons, a rise for the sensor array, the crevasse at Perimeter's Edge,
## roads flattened into the ground, and boundary cliffs. Re-runnable (replaces the chunks).
## The crevasse's south arm is now the cave descent: a walkable trench from the plain down into the mesa, ending at
## the cave mouth. Run cave_underdeep.py after this script: it cuts the mouth into the trench's end wall and builds
## the mine tunnel and cavern underneath. Build order: tools/blender/README.md.
import bpy, bmesh, math
import numpy as np
from mathutils import Vector
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())

INNER, STEP = 200.0, 2.5
OX, OY = EXTENT_X, EXTENT_Y             # the chunks' outer edge
WIND = math.radians(20)
wdir = np.array((math.cos(WIND), math.sin(WIND)))
wperp = np.array((-wdir[1], wdir[0]))
ROAD_Y, ROAD_X0 = -7.0, 26.0
COLL = "Zone_Terrain"


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def vnoise(x, y, scale, seed):
    r = np.random.default_rng(seed).random((64, 64))
    gx, gy = x / scale, y / scale
    ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    fx, fy = gx - ix, gy - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    def R(a, b): return r[a % 64, b % 64]
    return (R(ix, iy) * (1 - fx) + R(ix + 1, iy) * fx) * (1 - fy) + (R(ix, iy + 1) * (1 - fx) + R(ix + 1, iy + 1) * fx) * fy


def main_road_mask(x, y):
    return (1 - smoothstep(5.0, 12.0, np.abs(y - ROAD_Y))) * smoothstep(ROAD_X0 - 2, ROAD_X0 + 2, x)


def dunes(x, y):
    s = x * wdir[0] + y * wdir[1]
    q = x * wperp[0] + y * wperp[1]
    h1 = 3.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 38 + 1.3 * np.sin(q * 2 * np.pi / 90))) ** 2
    h2 = 1.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 17 + 0.8 * np.sin(q * 2 * np.pi / 41) + 1.0)) ** 2
    n = 1.2 * vnoise(x, y, 23.0, 3)
    return h1 + h2 + n


def old_height(x, y):
    """The local terrain's height function far from the wall (its distance terms are saturated out here)."""
    return 1.25 * dunes(x, y) * (1 - 0.95 * main_road_mask(x, y))


def seg_dist(x, y, pts):
    """distance from points to a polyline, and the parameter along it (0..1)"""
    P = np.stack([x, y], -1)
    best = np.full(x.shape, 1e9)
    for a, b in zip(pts[:-1], pts[1:]):
        a, b = np.array(a, float), np.array(b, float)
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(P - (a + t[..., None] * ab), axis=-1)
        best = np.minimum(best, d)
    return best


# ---------------------------------------------------------------- zone layout (Blender XY, metres)
ROADS_RING = dict(ROADS, east=[(195, -7), (252, -7)])   # road centrelines (flattened + dirt-coloured where in the ring)
CANYONS = [  # [polyline, floor width, depth below the rim, rim height]
    ([(-196, -112), (-212, -130), (-240, -160), (-262, -192), (-282, -230)], 16.0, 9.0, 9.0),     # Kassius canyon (SW)
    ([(215, 120), (232, 150), (238, 190), (262, 228)], 12.0, 7.0, 8.0),                         # NE canyon past the foundry
    ([(-120, 215), (-160, 236), (-205, 240), (-240, 262)], 12.0, 6.0, 7.0),                      # NW canyon
    ([(120, -215), (150, -240), (190, -250)], 11.0, 6.0, 7.0),                                   # SE gully
    ([(-302, 226), (-338, 246), (-382, 254)], 11.0, 6.0, 7.0),                                   # far NW gully (west reaches)
    ([(318, -168), (352, -196), (384, -238)], 11.0, 6.0, 7.0),                                   # far SE gully (east reaches)
]
RISE = (SENSOR_ARRAY, 34.0, 7.5)                # sensor array rise: centre, radius, height
RISE_BASE = 3.0                                 # ground level the rise's dome stands on
CREVASSE = [(275, -9), (272, 4), (281, 26), (276, 52)]          # north arm: still a dark slot
## the cave descent: trench centreline, its floor height at the top (just under the plain) and at the bottom (the cave
## mouth), floor width. The floor runs on ~3 m past the last point before the end wall rises.
DESCENT = [(262, -6), (266, -16), (269, -28), (270, -37)]
DESCENT_Z = (1.0, -8.0)
DESCENT_W = 6.0
## the way down into the NW canyon (a closed trench otherwise): a ramp cut through its south wall at the east end, from
## the plain (just under it, 5 m clear of the local terrain's edge) down to the canyon floor; Ashjaw the Hollow lairs
## at the canyon's far west end (zone_buildings.py). Centreline, floor height at the top / the bottom, floor width.
LAIR_RAMP = [(-117.0, 205.0), (-118.5, 209.5), (-120.0, 214.0)]
LAIR_RAMP_Z = (1.0, -4.9)
LAIR_RAMP_W = 4.0
## ... and the canyon's floor from there to the lair, cut and filled to an even grade (its mesa noise and dunes made it
## a chain of basins with humps too steep to walk or navigate): the canyon's centreline, the floor's width, its
## height at the east end / the west end
LAIR_FLOOR = (CANYONS[2][0], 12.0, (-4.9, -5.0))
## Flat floors cut for points of interest that stand in the terrain itself (not on a sand_pad mound): centre, yaw of
## the floor's long axis (degrees, Blender: 0 = +X), flat half-length / half-width, how far it blends out along / across,
## floor height. Applied last, so nothing (a road's flattening, the canyon walls, dunes) leaves bumps on it. The chunks'
## grid is 2.5 m, so the flat part reaches a cell past what has to stand on it.
##   Kassius' rig: the kassius road runs down into the SW canyon and ends on the rig; with the road damping 90% of the
##   canyon cut there, the floor was a lumpy ramp (-6..+0.6 m under the rig) and the rig, set at its lowest point, sank
##   ~4 m into the rest. Its floor lies along the rig's hull axis (42 degrees, the canyon's NE-SW line within 5), the
##   road ramps down onto it from the NE over 12 m and the canyon floor runs on SW.
##   The secret canyon cave (zone_buildings.py): just down-canyon of the rig, the canyon climbs to a mesa step; its
##   floor carries the rig's floor on (same height) into a pocket for the cave's dome.
## the POI floors fade in over this much (m) of the ring past the seam (one grid cell: flat from the second vertex on)
SEAM_BLEND = 2.5
FLOORS = {"KassiusRig": ((-213.0, -132.0), 42.0, 13.0, 10.0, 12.0, 4.0, -4.5),
          "CanyonCave": ((-228.5, -146.5), 42.0, 7.5, 7.5, 6.0, 4.0, -4.5)}


def floor_info(x, y):
    """(mask, height): 1 on a POI floor fading to 0 over its blend, and that floor's height (0 where there is none)."""
    mask = np.zeros(x.shape)
    height = np.zeros(x.shape)
    for (cx, cy), yaw, hu, hv, bu, bv, z in FLOORS.values():
        c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
        u = (x - cx) * c + (y - cy) * s
        v = -(x - cx) * s + (y - cy) * c
        m = (1 - smoothstep(hu, hu + bu, np.abs(u))) * (1 - smoothstep(hv, hv + bv, np.abs(v)))
        height = np.where(m > mask, z, height)
        mask = np.maximum(mask, m)
    return mask, height


def descent_info(x, y, pts=DESCENT, width=DESCENT_W):
    """(mask, t): 1 on the trench floor fading to 0 over 2.5 m of wall; t = 0 at the top .. 1 at the mouth (the cave
    descent, or another trench: its centreline and floor width)."""
    P = np.stack([x, y], -1)
    best = np.full(x.shape, 1e9)
    tb = np.zeros(x.shape)
    segs = list(zip(pts[:-1], pts[1:]))
    lens = [float(np.hypot(b[0] - a[0], b[1] - a[1])) for a, b in segs]
    total, acc = sum(lens), 0.0
    for i, ((a, b), L) in enumerate(zip(segs, lens)):
        a, b = np.array(a, float), np.array(b, float)
        ab = b - a
        hi = 1.0 + (3.0 / L if i == len(segs) - 1 else 0.0)        # the floor runs on 3 m past the last point
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, hi)
        d = np.linalg.norm(P - (a + t[..., None] * ab), axis=-1)
        closer = d < best
        best = np.where(closer, d, best)
        tb = np.where(closer, (acc + np.minimum(t, 1.0) * L) / total, tb)
        acc += L
    mask = 1 - smoothstep(width * 0.5, width * 0.5 + 2.5, best)
    return mask, tb


def zone_height(x, y):
    s = np.maximum(np.abs(x), np.abs(y)) - INNER          # distance outside the local terrain square
    w = smoothstep(0.0, 18.0, s)
    h = old_height(x, y)
    road = np.zeros_like(x)
    for pts in ROADS_RING.values():
        road = np.maximum(road, 1 - smoothstep(3.0, 9.0, seg_dist(x, y, pts)))
    road = np.maximum(road, main_road_mask(x, y))
    feat = 0.7 * dunes(x, y)                                # bigger dunes further out
    mesa = 9.0 * smoothstep(0.62, 0.72, vnoise(x, y, 60.0, 77)) * smoothstep(20.0, 40.0, s)
    for (cx_, cy_), cr in CLEAR:                            # no mesa steps under the hubs and the sites built on the ground
        mesa *= smoothstep(cr, cr + 30.0, np.hypot(x - cx_, y - cy_))
    mesa *= smoothstep(8.0, 60.0, seg_dist(x, y, ROADS["Track_Clinic"]))   # (a broad ramped cut through the mesa, not a slot)
    feat += mesa
    for pts, width, depth, rim in CANYONS:
        d = seg_dist(x, y, pts)
        feat += rim * (1 - smoothstep(width * 0.5 + 6.0, width * 0.5 + 34.0, d))       # raised rims either side
        feat -= (rim + depth) * (1 - smoothstep(width * 0.5, width * 0.5 + 5.0, d))     # steep walls, flat floor
    feat *= (1 - 0.9 * road)
    # the rise goes on after the road flattening, so the west road climbs it as a ramp instead of cutting a trench
    # that ends in a wall, and the dune / mesa noise is damped over it so it's a smooth dome with a walkable top
    # (the plateau has to be reachable on the navmesh: slopes stay under ~31 degrees)
    (cx, cy), rr, rh = RISE
    rd = np.hypot(x - cx, y - cy)
    feat *= 1 - 0.85 * (1 - smoothstep(rr * 0.6, rr * 1.15, rd))
    feat += rh * (1 - smoothstep(rr * 0.45, rr, rd))
    h = h + w * feat
    # sensor-array rise: blend into a smooth dome (flat top, flanks under ~31 degrees) so the plateau is walkable and
    # reachable on the navmesh; weighted by w so the seam with the local terrain is untouched
    dome = RISE_BASE + rh * (1 - smoothstep(rr * 0.45, rr, rd))
    dm = w * (1 - smoothstep(rr * 0.8, rr * 1.3, rd))
    h = h * (1 - dm) + dome * dm
    cd = seg_dist(x, y, CREVASSE)
    h -= w * 15.0 * (1 - smoothstep(1.5, 4.5, cd + 1.2 * (vnoise(x, y, 7.0, 91) - 0.5)))
    edge = smoothstep(272.0, 292.0, np.maximum(np.abs(x) + 300.0 - OX, np.abs(y) + 300.0 - OY) + 4.0 * (vnoise(x, y, 18.0, 55) - 0.5))
    h += edge * (34.0 + 8.0 * vnoise(x, y, 25.0, 56))
    dm, dt = descent_info(x, y)
    floor = DESCENT_Z[0] + (DESCENT_Z[1] - DESCENT_Z[0]) * dt
    h -= dm * np.maximum(h - floor, 0.0)
    pts, fw_, (z0, z1) = LAIR_FLOOR
    cm, ct = descent_info(x, y, pts, fw_)
    h += cm * (z0 + (z1 - z0) * ct - h)
    rm, rt = descent_info(x, y, LAIR_RAMP, LAIR_RAMP_W)            # (cut and filled: an even grade, ~29 degrees)
    h += rm * (LAIR_RAMP_Z[0] + (LAIR_RAMP_Z[1] - LAIR_RAMP_Z[0]) * rt - h)
    # POI floors (flat, last), faded out over the ring's first grid cell (SEAM_BLEND): the seam vertices keep the local
    # terrain's height, so a floor cut near the edge meets it as a rock face, not an open step with nothing under the
    # local ground's edge (Kassius' rig floor reached past the seam: a 7.6 m slot you walked into and fell through)
    fm, fz = floor_info(x, y)
    fm = fm * smoothstep(0.0, SEAM_BLEND, s)
    h = h * (1 - fm) + fz * fm
    return h, w, road, cd


# ---------------------------------------------------------------- chunks
CHUNKS = {
    "N": (-INNER, INNER, INNER, OY), "S": (-INNER, INNER, -OY, -INNER),
    "E": (INNER, OX, -INNER, INNER), "W": (-OX, -INNER, -INNER, INNER),
    "NE": (INNER, OX, INNER, OY), "NW": (-OX, -INNER, INNER, OY),
    "SE": (INNER, OX, -OY, -INNER), "SW": (-OX, -INNER, -OY, -INNER),
}


def local_mat(name):
    return next(m for m in bpy.data.materials if m.name == name and m.library is None)


def srgb_to_lin(c):
    c = np.asarray(c, dtype=float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


coll = bpy.data.collections.get(COLL) or bpy.data.collections.new(COLL)
if coll.name not in bpy.context.scene.collection.children:
    bpy.context.scene.collection.children.link(coll)
M_SAND, M_DIRT = local_mat("M_Desert_Sand"), local_mat("M_Desert_PackedDirt")
SAND = np.array((0.74, 0.67, 0.56)); SAND_L = np.array((0.84, 0.77, 0.63)); SAND_D = np.array((0.62, 0.55, 0.45))
DIRT = np.array((0.56, 0.48, 0.39)); GRAVEL = np.array((0.53, 0.47, 0.40))
ROCK = np.array((0.50, 0.40, 0.33)); ROCK_D = np.array((0.36, 0.29, 0.25)); ABYSS = np.array((0.10, 0.08, 0.08))
stats = []
for key, (x0, x1, y0, y1) in CHUNKS.items():
    name = "Terrain_Zone_" + key
    old = bpy.data.objects.get(name)
    if old:
        m = old.data
        bpy.data.objects.remove(old, do_unlink=True)
        bpy.data.meshes.remove(m)
    nx, ny = int(round((x1 - x0) / STEP)) + 1, int(round((y1 - y0) / STEP)) + 1
    xs, ys = np.linspace(x0, x1, nx), np.linspace(y0, y1, ny)
    X, Y = np.meshgrid(xs, ys)
    H, W, ROAD, CD = zone_height(X.ravel(), Y.ravel())
    verts = np.stack([X.ravel(), Y.ravel(), H], -1)
    gi0, gj0 = int(round((x0 + 300.0) / STEP)), int(round((y0 + 300.0) / STEP))   # (the local terrain's grid parity)
    faces = []
    for j in range(ny - 1):
        for i in range(nx - 1):
            a, b, c, d = j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i
            if (gi0 + i + gj0 + j) % 2 == 0:      # same diagonal pattern as the local terrain grid
                faces += [(a, b, c), (a, c, d)]
            else:
                faces += [(a, b, d), (b, c, d)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts.tolist(), [], faces)
    me.validate()
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    me.materials.append(M_SAND)
    me.materials.append(M_DIRT)
    F = len(me.polygons)
    cen = np.zeros(F * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
    nor = np.zeros(F * 3); me.polygons.foreach_get("normal", nor); nor = nor.reshape(-1, 3)
    fx, fy, fz = cen[:, 0], cen[:, 1], cen[:, 2]
    _, fw, froad, fcd = zone_height(fx, fy)
    jit = np.random.default_rng(len(name)).random(F)
    col = np.tile(SAND, (F, 1))
    crest = np.clip(fz / 4.5, 0, 1)[:, None]
    col = col * (1 - crest) + SAND_L * crest
    lee = smoothstep(-0.05, -0.30, nor[:, 0] * wdir[0] + nor[:, 1] * wdir[1])[:, None]
    col = col * (1 - 0.45 * lee) + SAND_D * 0.45 * lee
    gn = vnoise(fx, fy, 14.0, 21) * 0.75 + vnoise(fx, fy, 5.0, 22) * 0.25
    gravel = smoothstep(0.68, 0.74, gn + 0.05 * (jit - 0.5))[:, None]
    col = col * (1 - 0.85 * gravel) + GRAVEL * 0.85 * gravel
    ffm, _ = floor_info(fx, fy)
    steep = (smoothstep(0.80, 0.55, nor[:, 2]) * np.maximum(fw, ffm))[:, None]   # cliffs / canyon walls read as rock
    rock = ROCK * (1 - 0.5 * jit[:, None]) + ROCK_D * 0.5 * jit[:, None]
    col = col * (1 - steep) + rock * steep
    pd = (froad * 0.9)[:, None]
    col = col * (1 - pd) + (DIRT * (1 - 0.5 * gravel) + GRAVEL * 0.5 * gravel) * pd
    abyss = (1 - smoothstep(2.0, 6.0, fcd))[:, None] * fw[:, None]          # the crevasse goes dark
    scorch = ((1 - smoothstep(10.0, 40.0, fcd)) * fw * 0.35)[:, None]
    col = col * (1 - scorch) + ROCK_D * scorch
    col = col * (1 - abyss) + ABYSS * abyss
    fdm, fdt = descent_info(fx, fy)                                       # the descent darkens towards the mouth
    dmk = (fdm * (0.35 + 0.5 * fdt))[:, None]
    col = col * (1 - dmk) + (ROCK_D * 0.75) * dmk
    col = col * (0.97 + 0.06 * jit)[:, None]
    lin = srgb_to_lin(np.clip(col, 0, 1))
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    lt = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", lt)
    lc = np.repeat(lin, lt, axis=0)
    attr.data.foreach_set("color", np.concatenate([lc, np.ones((len(lc), 1))], -1).astype(np.float32).ravel())
    me.color_attributes.active_color = attr
    me.attributes.default_color_name = "Col"
    mat_idx = (froad * 0.9 > 0.5).astype(int)
    me.polygons.foreach_set("material_index", mat_idx)
    me.polygons.foreach_set("use_smooth", np.zeros(F, dtype=bool))
    uvl = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
    lx, ly = verts[li, 0], verts[li, 1]
    s_ = lx * wdir[0] + ly * wdir[1]; q_ = lx * wperp[0] + ly * wperp[1]
    tile = np.where(np.repeat(mat_idx, lt) == 0, 6.0, 5.0)
    uvl.data.foreach_set("uv", np.stack([s_ / tile, q_ / tile], -1).astype(np.float32).ravel())
    me.update()
    stats.append((name, len(verts), F, round(float(H.min()), 1), round(float(H.max()), 1)))

# ---------------------------------------------------------------- seam check against the linked local terrain
old = bpy.data.objects["Terrain_Ground"]
ov = np.array([(old.matrix_world @ v.co)[:] for v in old.data.vertices])
border = ov[(np.abs(np.abs(ov[:, 0]) - INNER) < 1e-3) | (np.abs(np.abs(ov[:, 1]) - INNER) < 1e-3)]
zh, _, _, _ = zone_height(border[:, 0], border[:, 1])
print("seam: %d border vertices, max height difference %.5f m" % (len(border), float(np.abs(zh - border[:, 2]).max())))
for s in stats:
    print("chunk %-18s verts %6d tris %6d  z %.1f..%.1f" % s)
print("total tris", sum(s[2] for s in stats))
