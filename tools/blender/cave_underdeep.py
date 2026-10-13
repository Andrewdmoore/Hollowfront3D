## The cave under Perimeter's Edge (Ashen Reaches): the crevasse's south arm is a walkable descent trench
## (zone_terrain.py, DESCENT) ending at a mine portal in the mesa; behind it an old collapsed mine tunnel runs ~29 m
## south-west and down into a cavern (~30 m across, 10 m ceiling) where something lives: resin growths, egg clusters,
## faint bioluminescence. A sealed tunnel at the back (rubble + resin) is the future Underdeep dungeon entrance.
## Run after zone_terrain.py (it rebuilds the terrain chunks, so the mouth has to be cut again).
## Collision: the rock shells face inwards and are named Terrain_Cave_* so the Godot import gives them trimesh
## (concave) collision; props are closed solids (convex hulls); _NoCol meshes get none.
import math
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
rng = np.random.default_rng(4040)
CC = "POI_Underdeep"                   # exported with the zone (Zone_* / POI_* collections)
MK = "Zone_Markers"
UP = Vector((0, 0, 1))

# ----------------------------------------------------------------------- clear a previous run
for o in list(bpy.data.collections[CC].objects) if bpy.data.collections.get(CC) else []:
    remove(o.name)
for o in list(bpy.data.objects):
    if o.name.startswith(("Light_CaveInterior_", "BroodSpawn_", "Cam_Cave")) or o.name in ("POI_Cavern", "POI_UnderdeepEntrance"):
        remove(o.name)
collection(CC)

# ----------------------------------------------------------------------- layout (Blender XY, metres)
FLOOR_MOUTH, FLOOR_CAVE = -8.0, -12.0
TUNNEL = [(270.4, -41.5), (268.9, -47.5), (264.4, -54.2), (258.0, -59.3), (252.3, -62.8)]    # mouth -> into the cavern
CAV_C = Vector((242.0, -70.0, 0.0))
CAV_H = 10.0
SEALED_DIR = D(212)                    # direction from the cavern centre to the sealed tunnel
CH = 2.2                               # tunnel profile centre above the floor


def cav_r(theta):
    return 15.0 * (1 + 0.1 * math.sin(3 * theta + 0.7) + 0.06 * math.sin(5 * theta + 2.0))


def resample(pts, step):
    P = [Vector((p[0], p[1], 0)) for p in pts]
    out, acc = [], [0.0]
    for a, b in zip(P[:-1], P[1:]):
        acc.append(acc[-1] + (b - a).length)
    total = acc[-1]
    n = max(2, int(total / step) + 1)
    for k in range(n):
        d = total * k / (n - 1)
        i = max(1, min(len(P) - 1, next((j for j in range(1, len(acc)) if acc[j] >= d), len(acc) - 1)))
        t = (d - acc[i - 1]) / max(acc[i] - acc[i - 1], 1e-6)
        out.append((P[i - 1].lerp(P[i], t), d))
    return out, total


def frames(pts, z0, z1, step=1.5):
    """[(pos (floor), tangent, lateral, s)] along a polyline with the floor going z0 -> z1."""
    S, total = resample(pts, step)
    F = []
    for i, (p, d) in enumerate(S):
        a = S[max(i - 1, 0)][0]; b = S[min(i + 1, len(S) - 1)][0]
        t = (b - a).normalized()
        F.append((Vector((p.x, p.y, z0 + (z1 - z0) * d / total)), t, Vector((-t.y, t.x, 0)), d))
    return F


def profile(phi, a=2.7, top=2.85, bot=2.6, n=2.6):
    """Tunnel cross-section around its centre (CH above the floor): (u lateral, v up)."""
    c, s = math.cos(phi), math.sin(phi)
    u = a * math.copysign(abs(c) ** (2 / n), c)
    v = (top if s > 0 else bot) * math.copysign(abs(s) ** (2 / n), s)
    return u, v


NP = 20
PHIS = [2 * math.pi * k / NP - math.pi / 2 for k in range(NP)]      # starts at the bottom


def orient(verts, faces, ref):
    """Flip faces so they look towards ref(centroid) (inward-facing shells)."""
    out = []
    for f in faces:
        P = [Vector(verts[i]) for i in f]
        n = Vector((0, 0, 0))
        for i in range(len(P)):
            a, b = P[i], P[(i + 1) % len(P)]
            n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
        c = sum(P, Vector()) / len(P)
        out.append(f if n.dot(ref(c) - c) >= 0 else tuple(reversed(f)))
    return out


def tube(F, jitter=0.22, sag=None, close_end=False):
    """Inward-facing rock tube along frames F; returns (verts, faces, centres per ring)."""
    verts, faces, centres = [], [], []
    for i, (p, t, l, s) in enumerate(F):
        cen = p + UP * CH
        centres.append(cen)
        for k, phi in enumerate(PHIS):
            u, v = profile(phi)
            if v > 0 and sag:
                v -= sag(i)
            if v > -2.0:                                   # keep the bottom (under the floor) clean
                u += rng.uniform(-jitter, jitter); v += rng.uniform(-jitter * 0.7, jitter * 0.7)
            verts.append(tuple(cen + l * u + UP * v))
    for i in range(len(F) - 1):
        for k in range(NP):
            a, b = i * NP + k, i * NP + (k + 1) % NP
            faces.append((a, b, b + NP, a + NP))
    if close_end:
        last = len(F) - 1
        faces.append(tuple(last * NP + k for k in range(NP)))
    def ref(c):
        j = min(range(len(centres)), key=lambda q: (centres[q] - c).length)
        return centres[j]
    return verts, orient(verts, faces, ref), centres


def floor_strip(F, half=2.3, lift=0.02):
    v, f = [], []
    for p, t, l, s in F:
        for u in (-half, 0.0, half):
            v.append(tuple(p + l * u + UP * lift))
    for i in range(len(F) - 1):
        for k in range(2):
            a = i * 3 + k
            f.append((a, a + 3, a + 4, a + 1))
    return v, orient(v, f, lambda c: c + UP)


def portal_slab(p, t, l, s0, s1, outer, jit=0.5):
    """A rock slab across the tunnel axis at floor point p: outer outline (a, top, bot) minus the tunnel bore,
    from s0 to s1 along t. Closed solid (normals fixed by fix_normals)."""
    cen = p + UP * CH
    a, top, bot = outer
    O, I = [], []
    for phi in PHIS:
        u, v = profile(phi, a, top, bot, n=2.2)
        O.append((u + rng.uniform(-jit, jit), v + rng.uniform(-jit, jit) if v > 0 else v))
        I.append(profile(phi, bot=3.8))         # bore bottom well under the floor (the floor strip covers it)
    verts = []
    for ss in (s0, s1):
        for u, v in O:
            verts.append(tuple(cen + t * ss + l * u + UP * v))
        for u, v in I:
            verts.append(tuple(cen + t * ss + l * u + UP * v))
    faces = []
    oF, iF, oB, iB = 0, NP, 2 * NP, 3 * NP
    for k in range(NP):
        j = (k + 1) % NP
        faces += [(oF + k, oF + j, iF + j, iF + k), (oB + j, oB + k, iB + k, iB + j),
                  (oF + j, oF + k, oB + k, oB + j), (iF + k, iF + j, iB + j, iB + k)]
    return verts, faces


# ======================================================================= main tunnel (collapsed mine)
t_join = math.atan2(TUNNEL[-2][1] - CAV_C.y, TUNNEL[-2][0] - CAV_C.x)      # where it meets the cavern wall
TUNNEL[-1] = (CAV_C.x + (cav_r(t_join) - 1.3) * math.cos(t_join), CAV_C.y + (cav_r(t_join) - 1.3) * math.sin(t_join))
FT = frames(TUNNEL, FLOOR_MOUTH, FLOOR_CAVE)
L_T = FT[-1][3]
collapse = lambda i: 0.35 * math.exp(-((FT[i][3] - 11.0) / 2.5) ** 2)     # the roof has sagged a bit mid-way
tv, tf, tcen = tube([(p - t * 0.9, t, l, s) if i == 0 else (p, t, l, s) for i, (p, t, l, s) in enumerate(FT)], sag=collapse)
obj("Terrain_Cave_Tunnel", [(tv, tf)], "rock", CC, dark_variant=True)
obj("Terrain_Cave_Tunnel_Floor", [floor_strip([(FT[0][0] - FT[0][1] * 2.5, FT[0][1], FT[0][2], -2.5)] + FT +
                                              [(FT[-1][0] + FT[-1][1] * 1.5, FT[-1][1], FT[-1][2], L_T + 1.5)])],
    "packed_dirt", CC, dark_variant=True)

# ----------------------------------------------------------------------- the mouth: cut the trench's end wall
p0, t0, l0, _ = FT[0]
terrain = bpy.data.objects["Terrain_Zone_E"]
tme = terrain.data
TB = BVHTree.FromPolygons([tuple(terrain.matrix_world @ v.co) for v in tme.vertices], [tuple(p.vertices) for p in tme.polygons])
hit_faces = set()
RAYF = [(p - t * 2.0, t, l, s) if i == 0 else (p, t, l, s) for i, (p, t, l, s) in enumerate(FT) if s < 18.0]
for (pa, ta, la, _), (pb, tb_, lb, _) in zip(RAYF[:-1], RAYF[1:]):
    for u in np.arange(-2.6, 2.61, 0.4):
        for v in np.arange(0.25, 5.0, 0.4):
            A = pa + la * u + UP * v; Bp = pb + lb * u + UP * v
            d = Bp - A; L = d.length; d.normalize()
            o = A.copy()
            for _ in range(8):
                h = TB.ray_cast(o, d, L - (o - A).length)
                if h[0] is None:
                    break
                hit_faces.add(h[2]); o = h[0] + d * 0.01
bm = bmesh.new(); bm.from_mesh(tme); bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in sorted(hit_faces)], context="FACES_ONLY")
bm.to_mesh(tme); bm.free(); tme.update()
print("mouth: removed %d terrain faces from %s" % (len(hit_faces), terrain.name))
obj("Terrain_Cave_MouthRock", [portal_slab(p0, t0, l0, -0.9, 4.2, (7.5, 19.0, 4.8), jit=0.8)], "rock", CC, dark_variant=True)
# old mine portal: timber frame, a cross plank, warning boards
pf = Frame(tuple(p0 - t0 * 1.15), math.atan2(t0.y, t0.x) - math.pi / 2)   # local +y = into the tunnel
obj("Cave_MinePortal_Timbers", [box(-2.3, -2.0, -0.15, 0.15, -0.1, 4.6), box(2.0, 2.3, -0.15, 0.15, -0.1, 4.6),
                                box(-2.7, 2.7, -0.2, 0.2, 4.6, 4.95), xform(roty(box(-1.0, 1.0, -0.05, 0.05, -0.12, 0.12), D(8)), Matrix.Translation((1.3, -0.2, 4.35)))],
    "wood_dark", CC, pf)
obj("Cave_MinePortal_Boards", [xform(roty(box(-0.9, 0.9, -0.03, 0.03, -0.22, 0.22), D(a)), Matrix.Translation((x, 0.2, z)))
                               for x, z, a in ((-3.4, 2.7, -6), (3.5, 3.2, 14))], "hazard", CC, pf, rusty=True)
obj("Cave_MinePortal_Boards_Paint_NoCol", [xform(roty(box(-0.7, 0.7, -0.035, -0.03, -0.05, 0.05), D(-6)), Matrix.Translation((-3.4, 0.19, 2.7)))],
    "dark_metal", CC, pf)

# ----------------------------------------------------------------------- timber sets, rails, cart, cables, lamps
sets_ok, sets_broken = [], []
for k, s in enumerate(np.arange(2.0, L_T - 2.0, 3.1)):
    i = min(range(len(FT)), key=lambda q: abs(FT[q][3] - s))
    p, t, l, _ = FT[i]
    M = Matrix.Translation(tuple(p)) @ Matrix.Rotation(math.atan2(t.y, t.x) - math.pi / 2, 4, "Z")   # local x across, y along
    if k == 3:     # collapsed set: one post snapped, its top half and the cap beam down along the wall
        parts = [box(-2.15, -1.9, -0.12, 0.12, -0.1, 4.25), box(1.9, 2.15, -0.12, 0.12, -0.1, 1.5),
                 xform(rotx(box(-0.12, 0.12, -0.12, 0.12, 0, 2.6), D(78)), Matrix.Translation((2.05, 0.4, 0.15))),
                 xform(rotz(box(-2.3, 2.3, -0.13, 0.13, 0.0, 0.25), D(80)), Matrix.Translation((2.15, -0.8, 0.0)))]
        sets_broken += [xform(x, M) for x in parts]
    elif k == 6:   # cracked cap beam sagging in a V (still above 4 m)
        parts = [box(-2.15, -1.9, -0.12, 0.12, -0.1, 4.3), box(1.9, 2.15, -0.12, 0.12, -0.1, 4.3),
                 xform(roty(box(-2.3, 0.0, -0.13, 0.13, 0, 0.25), D(-4)), Matrix.Translation((0.05, 0, 4.15))),
                 xform(roty(box(0.0, 2.3, -0.13, 0.13, 0, 0.25), D(4)), Matrix.Translation((-0.05, 0, 4.15)))]
        sets_broken += [xform(x, M) for x in parts]
    else:
        parts = [box(-2.15, -1.9, -0.12, 0.12, -0.1, 4.3), box(1.9, 2.15, -0.12, 0.12, -0.1, 4.3),
                 box(-2.4, 2.4, -0.14, 0.14, 4.3, 4.58)]
        sets_ok += [xform(x, M) for x in parts]
obj("Cave_Tunnel_TimberSets", sets_ok, "wood_dark", CC)
obj("Cave_Tunnel_TimberSets_Broken", sets_broken, "wood_dark", CC, rusty=True)
# rails from the trench into the cavern
FR = frames([tuple(FT[0][0] - FT[0][1] * 8.0)[:2]] + TUNNEL, FLOOR_MOUTH, FLOOR_CAVE, step=0.7)
FR = [(p if s > 8.0 else Vector((p.x, p.y, FLOOR_MOUTH)), t, l, s) for p, t, l, s in FR]
rails, sleepers = [], []
for (pa, ta, la, sa), (pb, tb_, lb, sb) in zip(FR[:-1], FR[1:]):
    if 13.0 < sa < 15.0:               # a gap where the rail is torn up near the collapse
        continue
    for g in (-0.55, 0.55):
        rails.append(seg(tuple(pa + la * g + UP * 0.1), tuple(pb + lb * g + UP * 0.1), 0.035, 4))
for k, (p, t, l, s) in enumerate(FR):
    if k % 1 == 0 and not (13.5 < s < 14.6):
        y = math.atan2(t.y, t.x)
        sleepers.append(xform(rotz(box(-0.11, 0.11, -0.8, 0.8, 0.0, 0.08), y), Matrix.Translation(tuple(p + UP * 0.02))))
obj("Cave_MineRails_NoCol", rails, "dark_metal", CC, rusty=True)
obj("Cave_MineRails_Sleepers_NoCol", sleepers, "wood_dark", CC)
# overturned ore cart against the right wall, ore spilled
ci = min(range(len(FT)), key=lambda q: abs(FT[q][3] - 18.5))
p, t, l, _ = FT[ci]
cf = Matrix.Translation(tuple(p + l * 2.1)) @ Matrix.Rotation(math.atan2(t.y, t.x), 4, "Z") @ Matrix.Rotation(D(-96), 4, "X")
cart = [xform(box(-0.75, 0.75, -0.45, 0.45, 0.0, 0.12), cf), xform(box(-0.75, 0.75, -0.45, -0.37, 0.12, 0.85), cf),
        xform(box(-0.75, 0.75, 0.37, 0.45, 0.12, 0.85), cf), xform(box(-0.75, -0.67, -0.45, 0.45, 0.12, 0.85), cf),
        xform(box(0.67, 0.75, -0.45, 0.45, 0.12, 0.85), cf)]
obj("Cave_OreCart", cart, "rust", CC)
obj("Cave_OreCart_Wheels", [xform(rotx(cylz(0, 0, -0.05, 0.05, 0.22, 8), D(90)), cf @ Matrix.Translation((x, y, -0.15)))
                            for x in (-0.5, 0.5) for y in (-0.47, 0.47)], "dark_metal", CC)
ore = [xform(cbox(0, 0, 0.1, rng.uniform(0.15, 0.32), rng.uniform(0.15, 0.3), rng.uniform(0.12, 0.25)),
             Matrix.Translation(tuple(p + l * rng.uniform(0.6, 1.5) + t * rng.uniform(-1.2, 1.2))) @ Matrix.Rotation(rng.uniform(0, 3), 4, "Z"))
       for _ in range(14)]
obj("Cave_OreCart_SpilledOre_NoCol", ore, "rock", CC, dark_variant=True)
# rubble from the collapse, kept to the sides (the middle 3.2 m stays clear)
rub = []
for s, side in ((9.5, -1), (10.7, 1), (11.6, -1), (12.4, 1), (21.0, -1), (25.5, 1)):
    i = min(range(len(FT)), key=lambda q: abs(FT[q][3] - s))
    p, t, l, _ = FT[i]
    rr = rng.uniform(0.45, 0.65)
    c = p + l * side * (2.25 + rng.uniform(0, 0.15)) + UP * (rr * 0.5)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rr)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-0.12, 0.12, 3))
    me = bpy.data.meshes.new("_tmp"); bm.to_mesh(me); bm.free()
    rub.append(([tuple(c + v.co) for v in me.vertices], [tuple(pp.vertices) for pp in me.polygons]))
    bpy.data.meshes.remove(me)
obj("Cave_Tunnel_Rubble", rub, "rock", CC)
# a sagging power cable along the right wall, with work lamps hanging off it (two dead, two dying)
cab, lamps_glass, lamps_lit, cages = [], [], [], []
anchors = [FT[min(range(len(FT)), key=lambda q: abs(FT[q][3] - s))] for s in np.arange(1.0, L_T, 3.1)]
for (pa, ta, la, sa), (pb, tb_, lb, sb) in zip(anchors[:-1], anchors[1:]):
    A = pa + la * 1.95 + UP * 4.15; Bp = pb + lb * 1.95 + UP * 4.15
    pts = [A.lerp(Bp, q / 6) - UP * 0.35 * 4 * (q / 6) * (1 - q / 6) for q in range(7)]
    cab += [seg(tuple(a), tuple(b), 0.025, 4) for a, b in zip(pts[:-1], pts[1:])]
lamp_at = [(4.0, "lit"), (10.5, "dead"), (17.0, "lit"), (23.5, "dead")]
for k, (s, state) in enumerate(lamp_at, 1):
    i = min(range(len(FT)), key=lambda q: abs(FT[q][3] - s))
    p, t, l, _ = FT[i]
    c = p + l * 1.95 + UP * 3.55
    cab.append(seg(tuple(c + UP * 0.25), tuple(c + UP * 0.55), 0.015, 4))
    cages += [cylz(c.x, c.y, c.z + 0.14, c.z + 0.22, 0.11, 8), cylz(c.x, c.y, c.z - 0.2, c.z - 0.18, 0.11, 8)]
    for q in range(4):
        a = q * math.pi / 2 + math.pi / 4
        cages.append(box(c.x + 0.1 * math.cos(a) - 0.01, c.x + 0.1 * math.cos(a) + 0.01, c.y + 0.1 * math.sin(a) - 0.01,
                         c.y + 0.1 * math.sin(a) + 0.01, c.z - 0.2, c.z + 0.14))
    (lamps_lit if state == "lit" else lamps_glass).append(cylz(c.x, c.y, c.z - 0.12, c.z + 0.08, 0.05, 8))
    if state == "lit":
        light(f"Light_CaveInterior_WorkLamp_{k:02d}", WORLD, tuple(c - UP * 0.25), 22.0, (1.0, 0.62, 0.3), coll=CC, radius=0.1)
obj("Cave_PowerCable_NoCol", cab, "dark_metal", CC)
obj("Cave_WorkLamp_Cages_NoCol", cages, "dark_metal", CC)
obj("Cave_WorkLamp_Bulbs_NoCol", lamps_lit, "amber", CC)
obj("Cave_WorkLamp_DeadBulbs_NoCol", lamps_glass, "glass_dark", CC)

# ======================================================================= the cavern
NT = 40
THETAS = [2 * math.pi * k / NT for k in range(NT)]
RINGS = [(1.0, -0.5), (1.04, 1.6), (1.02, 3.6), (0.95, 5.6), (0.8, 7.5), (0.57, 9.0), (0.3, 9.8)]
OPEN_ANG = [(t_join, 3.7), (SEALED_DIR, 3.7)]
cv, cf_ = [], []
for k, (rs, dz) in enumerate(RINGS):
    for th in THETAS:
        r = cav_r(th) * rs + (rng.uniform(-0.35, 0.35) if k > 0 else 0.0)
        z = FLOOR_CAVE + dz + (rng.uniform(-0.25, 0.25) if k > 0 else 0.0)
        cv.append((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), z))
apex = len(cv); cv.append((CAV_C.x, CAV_C.y, FLOOR_CAVE + CAV_H))
def angd(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)
removed = 0
for k in range(len(RINGS) - 1):
    for i in range(NT):
        j = (i + 1) % NT
        mid = (THETAS[i] + math.pi / NT)
        if k <= 2 and any(angd(mid, a) < w / cav_r(a) for a, w in OPEN_ANG):
            removed += 1
            continue
        cf_.append((k * NT + i, k * NT + j, (k + 1) * NT + j, (k + 1) * NT + i))
top = (len(RINGS) - 1) * NT
cf_ += [(top + i, top + (i + 1) % NT, apex) for i in range(NT)]
cf_ = orient(cv, cf_, lambda c: Vector((CAV_C.x, CAV_C.y, FLOOR_CAVE + 3.0)))
obj("Terrain_Cave_Cavern", [(cv, cf_)], "rock", CC, dark_variant=True)
# floor: gentle bumps, runs under the walls
fv, ff = [(CAV_C.x, CAV_C.y, FLOOR_CAVE)], []
for k, rs in enumerate((0.25, 0.5, 0.75, 0.92, 1.08), 1):
    for th in THETAS:
        r = cav_r(th) * rs
        bump = 0.0 if rs > 1.0 else 0.18 * math.sin(th * 3 + k) * math.sin(k * 1.3)
        fv.append((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), FLOOR_CAVE + bump))
ff += [(0, 1 + i, 1 + (i + 1) % NT) for i in range(NT)]
for k in range(4):
    for i in range(NT):
        j = (i + 1) % NT
        ff.append((1 + k * NT + i, 1 + (k + 1) * NT + i, 1 + (k + 1) * NT + j, 1 + k * NT + j))
ff = orient(fv, ff, lambda c: c + UP)
obj("Terrain_Cave_Cavern_Floor", [(fv, ff)], "packed_dirt", CC, dark_variant=True)
# where the tunnel comes in: a rock buttress around the opening
pj, tj, lj, _ = FT[-1]
pj = Vector((CAV_C.x + (cav_r(t_join) - 0.4) * math.cos(t_join), CAV_C.y + (cav_r(t_join) - 0.4) * math.sin(t_join), FLOOR_CAVE))
obj("Terrain_Cave_TunnelPortal", [portal_slab(pj, tj, lj, -1.2, 1.4, (6.2, 5.2, 4.6), jit=0.4)], "rock", CC, dark_variant=True)

# ----------------------------------------------------------------------- the sealed tunnel (future Underdeep entrance)
sd = Vector((math.cos(SEALED_DIR), math.sin(SEALED_DIR), 0))
s0 = CAV_C + sd * (cav_r(SEALED_DIR) - 1.4)
FS = frames([tuple(s0), tuple(CAV_C + sd * (cav_r(SEALED_DIR) + 8.0))], FLOOR_CAVE, FLOOR_CAVE - 0.3)
sv, sf, _ = tube(FS, close_end=True)
obj("Terrain_Cave_SealedTunnel", [(sv, sf)], "rock", CC, dark_variant=True)
obj("Terrain_Cave_SealedTunnel_Floor", [floor_strip(FS)], "packed_dirt", CC, dark_variant=True)
ps = Vector((CAV_C.x + (cav_r(SEALED_DIR) - 0.4) * sd.x, CAV_C.y + (cav_r(SEALED_DIR) - 0.4) * sd.y, FLOOR_CAVE))
obj("Terrain_Cave_SealedPortal", [portal_slab(ps, sd, Vector((-sd.y, sd.x, 0)), -1.2, 1.4, (6.0, 5.0, 4.6), jit=0.4)], "rock", CC, dark_variant=True)
# rubble plug in the last 3.5 m, resin poured over its face
plug = []
pe, te, le, se = FS[-1]
for q in range(16):
    s = rng.uniform(-3.4, -0.3); u = rng.uniform(-2.2, 2.2); rr = rng.uniform(0.6, 1.2)
    vz = rng.uniform(0.2, 4.0) * (1 - abs(u) / 3.5)
    c = pe + te * s + le * u + UP * vz
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rr)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-0.2, 0.2, 3))
    me = bpy.data.meshes.new("_tmp"); bm.to_mesh(me); bm.free()
    plug.append(([tuple(c + v.co) for v in me.vertices], [tuple(pp.vertices) for pp in me.polygons]))
    bpy.data.meshes.remove(me)
obj("Cave_SealedTunnel_Rubble", plug, "rock", CC)
# timber set at the sealed tunnel's mouth, half collapsed
sm = Matrix.Translation(tuple(FS[1][0])) @ Matrix.Rotation(math.atan2(sd.y, sd.x) - math.pi / 2, 4, "Z")
obj("Cave_SealedTunnel_Timbers", [xform(x, sm) for x in (box(-2.15, -1.9, -0.12, 0.12, -0.1, 4.3),
                                                          xform(roty(box(-0.12, 0.12, -0.12, 0.12, 0, 4.2), D(14)), Matrix.Translation((2.0, 0, 0))),
                                                          xform(roty(box(-2.3, 2.3, -0.14, 0.14, 0, 0.28), D(-4)), Matrix.Translation((0.1, 0, 4.25))))],
    "wood_dark", CC, rusty=True)
POI_SEAL = FS[-1][0] - FS[-1][1] * 5.2

# ======================================================================= what lives here: resin, eggs, glow
SH = BVHTree.FromPolygons(cv + tv + sv, [tuple(i for i in f) for f in cf_] + [tuple(i + len(cv) for i in f) for f in tf] +
                          [tuple(i + len(cv) + len(tv) for i in f) for f in sf])
resin, drips, glow, pools = [], [], [], []
def blob(c, n, size, flat=0.45):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-0.25, 0.25, 3))
    q = Vector((0, 0, 1)).rotation_difference(n)
    M = Matrix.Translation(c) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((size * rng.uniform(0.8, 1.3), size * rng.uniform(0.8, 1.3), size * flat, 1))
    me = bpy.data.meshes.new("_tmp"); bm.to_mesh(me); bm.free()
    out = ([tuple(M @ v.co) for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    bpy.data.meshes.remove(me)
    return out
def wall_hit(origin, d):
    h = SH.ray_cast(origin, d.normalized(), 40.0)
    return (h[0], h[1]) if h[0] is not None else (None, None)
# cavern walls: dense, more of it low down and on the far side
for _ in range(70):
    th = rng.uniform(0, 2 * math.pi)
    if angd(th, t_join) < 0.35:
        continue
    zc = FLOOR_CAVE + rng.uniform(0.6, 8.5)
    o = Vector((CAV_C.x, CAV_C.y, zc))
    pos, n = wall_hit(o, Vector((math.cos(th), math.sin(th), rng.uniform(-0.25, 0.35))))
    if pos is None:
        continue
    n = (o - pos).normalized()
    size = rng.uniform(0.6, 1.6)
    resin.append(blob(pos - n * size * 0.2, n, size))
    if rng.random() < 0.55:
        L = rng.uniform(0.6, 2.2)
        drips.append(seg(tuple(pos + n * 0.1), tuple(pos + n * 0.18 - UP * L), rng.uniform(0.04, 0.09), 5))
    if rng.random() < 0.4:
        glow.append(blob(pos + n * size * 0.3, n, rng.uniform(0.07, 0.14), flat=0.8))
# the last third of the tunnel: the first growths
for _ in range(14):
    s = rng.uniform(L_T * 0.62, L_T - 0.5)
    i = min(range(len(FT)), key=lambda q: abs(FT[q][3] - s))
    p, t, l, _ = FT[i]
    o = p + UP * rng.uniform(1.0, 4.0)
    pos, n = wall_hit(o, l * rng.choice([-1, 1]) + UP * rng.uniform(-0.2, 0.5))
    if pos is None:
        continue
    n = (o - pos).normalized()
    size = rng.uniform(0.3, 0.8)
    resin.append(blob(pos - n * size * 0.2, n, size))
    if rng.random() < 0.35:
        glow.append(blob(pos + n * size * 0.3, n, 0.07, flat=0.8))
# resin pooled on the floor along the cavern walls
for _ in range(10):
    th = rng.uniform(0, 2 * math.pi)
    if angd(th, t_join) < 0.4:
        continue
    r = cav_r(th) * rng.uniform(0.82, 0.92)
    pools.append(blob(Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), FLOOR_CAVE + 0.05)), UP, rng.uniform(1.0, 2.2), flat=0.12))
# the seal: a resin curtain over the rubble
for q in range(5):
    c = pe - te * 3.6 + le * rng.uniform(-1.8, 1.8) + UP * rng.uniform(0.6, 3.6)
    resin.append(blob(c, -te, rng.uniform(0.9, 1.5), flat=0.3))
    glow.append(blob(c - te * 0.35, -te, 0.1, flat=0.8))
for q in range(7):
    a = pe - te * 3.75 + le * rng.uniform(-2.0, 2.0) + UP * rng.uniform(2.5, 4.6)
    drips.append(seg(tuple(a), tuple(a - UP * rng.uniform(1.0, 2.6)), rng.uniform(0.05, 0.1), 5))
obj("Cave_Resin", resin, "olive", CC, dark_variant=True)
obj("Cave_Resin_Drips_NoCol", drips, "olive", CC, dark_variant=True)
obj("Cave_Resin_FloorPools_NoCol", pools, "olive", CC, dark_variant=True)          # walk-through, like a decal
# egg clusters on resin mounds by the walls
eggs, egg_mounds = [], []
egg_prof = [(0.0, 0.0), (0.22, 0.05), (0.33, 0.3), (0.31, 0.62), (0.2, 0.88), (0.0, 0.98)]
EGG_AT = []
for th in (D(40), D(95), D(150), D(275), D(320), D(10)):
    if angd(th, t_join) < 0.45 or angd(th, SEALED_DIR) < 0.45:
        continue
    r = cav_r(th) * 0.8
    c = Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), FLOOR_CAVE))
    EGG_AT.append(c)
    egg_mounds.append(blob(c + UP * 0.02, UP, rng.uniform(1.3, 1.8), flat=0.18))
    for q in range(rng.integers(5, 10)):
        a = rng.uniform(0, 2 * math.pi); rr = rng.uniform(0.0, 1.0)
        s = rng.uniform(0.8, 1.25)
        e = lathe([(x * s, z * s) for x, z in egg_prof], 8)
        M = Matrix.Translation(c + Vector((rr * math.cos(a), rr * math.sin(a), 0.05))) @ Matrix.Rotation(rng.uniform(-0.25, 0.25), 4, "X") \
            @ Matrix.Rotation(rng.uniform(-0.25, 0.25), 4, "Y")
        eggs.append(xform(e, M))
        if rng.random() < 0.6:
            glow.append(xform(cylz(0.0, 0.0, 0.0, 0.03, 0.06 * s, 6), M @ Matrix.Translation((0.31 * s, 0, 0.45 * s)) @ Matrix.Rotation(D(90), 4, "Y")))
    light(f"Light_CaveInterior_Biolum_{len(EGG_AT):02d}", WORLD, tuple(c + UP * 1.3), 40.0, (0.35, 0.95, 0.8), coll=CC, radius=0.5)
obj("Cave_EggClusters", eggs, "sand_ash", CC)
obj("Cave_EggClusters_Mounds_NoCol", egg_mounds, "olive", CC, dark_variant=True)
obj("Cave_Biolum_Glow_NoCol", glow, "coolant", CC)
light("Light_CaveInterior_Biolum_Seal", WORLD, tuple(pe - te * 4.6 + UP * 2.0), 30.0, (0.35, 0.95, 0.8), coll=CC, radius=0.6)
light("Light_CaveInterior_Biolum_Tunnel", WORLD, tuple(FT[-3][0] + UP * 2.6), 12.0, (0.35, 0.95, 0.8), coll=CC, radius=0.5)
# glowing patches on the walls, a little light each
for k, th in enumerate((D(-20), D(120), D(185), D(240), D(300)), 1):
    o = Vector((CAV_C.x, CAV_C.y, FLOOR_CAVE + 3.0))
    pos, n = wall_hit(o, Vector((math.cos(th), math.sin(th), 0.25)))
    if pos is not None:
        light(f"Light_CaveInterior_Biolum_Wall_{k}", WORLD, tuple(pos + (o - pos).normalized() * 1.2), 25.0, (0.3, 0.9, 0.85), coll=CC, radius=0.8)

# ----------------------------------------------------------------------- rock features: pillars, stalactites, boulders
pillars, tites, stones = [], [], []
PILLARS = [(D(70), 0.52, 1.3), (D(250), 0.55, 1.1)]
for th, rf, rad in PILLARS:
    r = cav_r(th) * rf
    c = Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), FLOOR_CAVE - 0.3))
    prof = [(rad * 1.5, 0.0), (rad * 1.05, 1.5), (rad * 0.8, 4.0), (rad * 0.75, 6.0), (rad * 1.0, 8.5), (rad * 1.8, 10.6)]
    pl = lathe(prof, 9, rot=rng.uniform(0, 1))
    pillars.append(([(x + rng.uniform(-0.15, 0.15) + c.x, y + rng.uniform(-0.15, 0.15) + c.y, z + c.z) for x, y, z in pl[0]], pl[1]))
for _ in range(14):
    th = rng.uniform(0, 2 * math.pi); r = cav_r(th) * rng.uniform(0.1, 0.5)
    c = Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), 0))
    ceil = SH.ray_cast(Vector((c.x, c.y, FLOOR_CAVE + 3.0)), UP, 20.0)[0]
    if ceil is None:
        continue
    Lt = rng.uniform(0.8, min(2.6, ceil.z - FLOOR_CAVE - 5.0))
    if Lt < 0.5:
        continue
    tites.append(xform(cylz(0, 0, -0.4, Lt, rng.uniform(0.25, 0.5), 6, 0.0), Matrix.Translation((c.x, c.y, ceil.z)) @ Matrix.Rotation(D(180), 4, "X")))
for _ in range(10):
    th = rng.uniform(0, 2 * math.pi)
    if any(angd(th, a) < 0.5 for a, _ in OPEN_ANG):
        continue
    r = cav_r(th) * rng.uniform(0.86, 0.95); rr = rng.uniform(0.5, 1.1)
    stones.append(blob(Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th), FLOOR_CAVE + rr * 0.3)), UP, rr, flat=0.7))
obj("Cave_Pillars", pillars, "rock", CC, dark_variant=True)
obj("Cave_Stalactites_NoCol", tites, "rock", CC, dark_variant=True)
obj("Cave_Boulders", stones, "rock", CC, dark_variant=True)

# ======================================================================= markers
marker("POI_Cavern", CAV_C.x, CAV_C.y, MK, z=FLOOR_CAVE)
marker("POI_UnderdeepEntrance", POI_SEAL.x, POI_SEAL.y, MK, yaw=math.atan2(-sd.y, -sd.x) - math.pi / 2, z=POI_SEAL.z)
taken = [Vector((x, y)) for x, y, _ in [tuple(c) for c in EGG_AT]] + \
        [Vector((CAV_C.x + cav_r(th) * rf * math.cos(th), CAV_C.y + cav_r(th) * rf * math.sin(th))) for th, rf, _ in PILLARS]
spawns = []
for k in range(7):
    th = 2 * math.pi * k / 7 + 0.3
    for rf in (0.55, 0.45, 0.65, 0.35, 0.72):
        r = cav_r(th) * rf
        p = Vector((CAV_C.x + r * math.cos(th), CAV_C.y + r * math.sin(th)))
        if all((p - q).length > 2.2 for q in taken + spawns):
            spawns.append(p)
            marker(f"BroodSpawn_{len(spawns)}", p.x, p.y, MK, yaw=math.atan2(CAV_C.y - p.y, CAV_C.x - p.x) - math.pi / 2,
                   kind="SPHERE", size=1.0, z=FLOOR_CAVE)
            break

# ======================================================================= Perimeter's Edge: tracks into the descent, settle props
remove("PerimeterEdge_Tracks_NoCol")
tracks = []
TP, _ = resample([(255, -5), (262, -7), (266, -16), (268.5, -25)], 1.4)
for k, (p, d) in enumerate(TP):
    a = TP[max(k - 1, 0)][0]; b = TP[min(k + 1, len(TP) - 1)][0]
    yaw = math.atan2((b - a).y, (b - a).x)
    off = Vector((-math.sin(yaw), math.cos(yaw), 0)) * (0.9 if k % 2 else -0.9)
    q = p + off
    zz = ground(q.x, q.y) + 0.06
    for toe in (-25, 0, 25):
        tracks.append(xform(rotz(box(0.0, 0.85, -0.09, 0.09, 0, 0.02), yaw + D(toe)), Matrix.Translation((q.x, q.y, zz))))
obj("PerimeterEdge_Tracks_NoCol", tracks, "ash_grey_dark", "POI_PerimeterEdge", dark_variant=True)
settled = []
for o in bpy.data.collections["POI_PerimeterEdge"].all_objects:
    if o.type != "MESH" or o.name == "PerimeterEdge_Tracks_NoCol":
        continue
    if o.name.startswith("PerimeterEdge_ShreddedDrone_6") and not o.get("moved_off_descent"):   # it was on the
        o.location.x -= 3.0                                                                     # trench centreline
        o["moved_off_descent"] = True
        bpy.context.view_layer.update()
    ws = [o.matrix_world @ v.co for v in o.data.vertices]
    gap = min(w.z - ground(w.x, w.y) for w in ws)
    cx = sum(w.x for w in ws) / len(ws); cy = sum(w.y for w in ws) / len(ws)
    if (gap > 0.3 or o.name.startswith("PerimeterEdge_ShreddedDrone_6")) and 255 < cx < 272 and -26 < cy < -4:   # over the trench
        o.location.z -= gap + 0.05
        settled.append("%s -%.2f" % (o.name, gap + 0.05))
print("settled into the trench:", settled)

# ======================================================================= render cameras (not exported)
def camera(name, loc, target, lens):
    remove(name)
    cd = bpy.data.cameras.new(name); cd.lens = lens; cd.clip_end = 1500
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.data.collections["_Render"].objects.link(co)
camera("Cam_CaveMouth", (269.4, -30.0, ground(269.4, -30.0) + 1.9), tuple(p0 + UP * 2.8 - t0 * 0.5), 20)
cj = CAV_C + Vector((math.cos(t_join), math.sin(t_join), 0)) * (cav_r(t_join) - 5.5)
camera("Cam_CaveCavern", (cj.x, cj.y, FLOOR_CAVE + 2.6), (CAV_C.x + sd.x * 10, CAV_C.y + sd.y * 10, FLOOR_CAVE + 2.4), 17)

fix_normals([n for n in NEW if n.startswith(("Cave_", "Terrain_Cave_MouthRock", "Terrain_Cave_TunnelPortal", "Terrain_Cave_SealedPortal"))])
finish()

# ======================================================================= checks
# 1. everything past the mouth is underground (the rock shells stay under the terrain surface)
G2 = BVHTree.FromPolygons([tuple(terrain.matrix_world @ v.co) for v in terrain.data.vertices] , [tuple(p.vertices) for p in terrain.data.polygons])
worst = 1e9
for nm in ("Terrain_Cave_Tunnel", "Terrain_Cave_Cavern", "Terrain_Cave_SealedTunnel"):
    o = bpy.data.objects[nm]
    for v in o.data.vertices:
        w = o.matrix_world @ v.co
        if nm == "Terrain_Cave_Tunnel" and (w - p0).dot(t0) < 3.0:
            continue
        h = GROUND.ray_cast(Vector((w.x, w.y, 300.0)), Vector((0, 0, -1)))
        if h[0] is not None:
            worst = min(worst, h[0].z - w.z)
print("cover: shells stay %.1f m under the terrain surface at the thinnest point" % worst)
# 2. walk the route: floor continuity, 4 m headroom and 3 m width in the tunnels
dg = bpy.context.evaluated_depsgraph_get()
bmw = bmesh.new()
for o in bpy.data.objects:
    if o.type == "MESH" and not o.name.endswith("_NoCol") and o.visible_get() and "InvisibleCol" not in o.name \
            and (o.name.startswith(("Terrain", "Cave_", "PerimeterEdge_"))):
        tmp = bmesh.new(); tmp.from_object(o, dg); tmp.transform(o.matrix_world)
        me = bpy.data.meshes.new("_w"); tmp.to_mesh(me); tmp.free(); bmw.from_mesh(me); bpy.data.meshes.remove(me)
W = BVHTree.FromBMesh(bmw); bmw.free()
route = [(258, -6), (262, -7), (266, -16), (269, -28), (270.2, -39)] + TUNNEL + [tuple(CAV_C), tuple(POI_SEAL)[:2]]
R_, total = resample(route, 0.4)
z_prev, worst_step, worst_head, worst_w, fails = None, 0.0, 99.0, 99.0, []
for p, d in R_:
    start = (z_prev if z_prev is not None else 3.0) + 2.0
    h = W.ray_cast(Vector((p.x, p.y, start)), Vector((0, 0, -1)), 8.0)
    if h[0] is None:
        fails.append(("no floor", round(d, 1))); continue
    z = h[0].z
    if z_prev is not None:
        worst_step = max(worst_step, abs(z - z_prev))
    z_prev = z
    up = W.ray_cast(Vector((p.x, p.y, z + 0.05)), UP, 30.0)
    head = (up[0].z - z) if up[0] is not None else 99.0
    k = R_.index((p, d))
    a = R_[max(k - 1, 0)][0]; b = R_[min(k + 1, len(R_) - 1)][0]
    lat = Vector((-(b - a).y, (b - a).x, 0)).normalized()
    wid = 0.0
    for sgn in (-1, 1):
        hh = W.ray_cast(Vector((p.x, p.y, z + 1.0)), lat * sgn, 20.0)
        wid += hh[3] if hh[0] is not None else 10.0
    in_tunnel = head < 30.0
    if in_tunnel:
        worst_head = min(worst_head, head)
        worst_w = min(worst_w, wid)
        if head < 4.0 or wid < 3.0:
            fails.append(("tight", round(d, 1), round(head, 2), round(wid, 2)))
print("walk: %.0f m route, max step %.2f m per 0.4 m, min headroom %.2f m, min width %.2f m, problems %s"
      % (total, worst_step, worst_head, worst_w, fails[:8]))
print("markers:", sorted(o.name for o in bpy.data.collections[MK].objects if o.name.startswith(("POI_Cav", "POI_Under", "BroodSpawn"))))
print("cave objects:", len([o for o in bpy.data.collections[CC].objects]), "| removed cavern wall faces for openings:", removed)
