## The Underdeep (Batch 8a): the first dungeon, levels 12-14 -- Kessler's old deep mining network, Shaft Nine and beyond
## (docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md). ONE-TIME builder: it makes assets/models/zones/underdeep.blend and refuses to
## run again once that file exists (the .blend is the hand-editable source of truth from then on, like station_v2.py).
## To start over: delete the .blend (or pass -- --rebuild) and run
##   blender -b --factory-startup --python tools/blender/underdeep_build.py [-- --rebuild]
## then export it (tools/blender/underdeep_export.py).
##
## A descent, tight to open, darker and more organic the deeper it goes (Blender metres, +z up; Godot z = -y):
##   1 Entry       the inside of Hale's collapsed seal: old Kessler mine works -- rails, ore carts, timber sets, the rusted
##                 lift, faded grey-and-amber signage, blast scars and rubble -- then the mine drift down to
##   2 Annex       the Kessler survey annex: a corridor, the sample-tank room, the terminal room and the sealed lab
##                 (its door welded shut; Hale's blast hole from the tank room is the way in), and off the corridor the
##                 containment hall: Containment Warden K-7's arena (Batch 8b) -- a 24 m concrete box floored with a 6 x 6
##                 grid of steam grates (its Purge Protocol), drone hatches in the ceiling, its charging cradle
##   3 Galleries   resin-coated tunnels and chambers, egg clusters, teal glow, narrow choke points for trash pulls
##   4 SideCavern  optional, off the second chamber: the Brood Matron's arena (egg walls for her adds)
##   5 Void        the smooth, unnatural chamber from the Ash Echoes ("walls are too smooth")
##   6 Nest        THE NEST, ~40 m across: The Maw's arena -- clear floor, eight pillars for line of sight (each its own
##                 object, UD_Nest_Pillar_<n>: The Maw's roar cracks and then shatters them), a nest built
##                 "too organized", and a dark passage at the back sealed with resin (something deeper)
## How it's built: every room / tunnel is a closed "air" solid; they overlap, one voxel remesh merges them into a single
## watertight surface (no seams, so no holes and no light through the joins), flipped to face inwards: the rock shell,
## split per section (Terrain_Cave_Underdeep_<Section>: trimesh collision, double-sided shadows on import). The walls
## are pushed out into the rock by noise (rougher deeper down), never in, and the floors stay flat.
## Markers (collection Underdeep_Markers): DungeonEntrance, DungeonExit, BossArena_Warden (`radius`, `tile`, `grid`: the
## grate grid), BossArena_Matron, BossArena_Maw, TrashPack_n (custom property `before`: "warden" / "matron" / "maw"),
## Lore_n (`lore_key`: data/secrets.json lore), Chest_n, DeeperPassage, ArenaDoor_<Boss> (`width`, `height`: the seal
## that closes behind you in a boss fight), QuarantineShutter (the corridor on to the galleries, down until K-7 falls),
## WardenDock_n (where its repair drones come in), BroodSac_n (the Matron's egg sacs).
## Lights are named Light_UD_<Kind>_* (outpost_import.gd UD_LIGHTS sets their energy and range); cameras Cam_UD_<Shot>
## frame the renders (tools/underdeep_render.gd).
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

REPO = r"C:\Dev\hollowfront3d"
OUT = os.path.join(REPO, "assets", "models", "zones", "underdeep.blend")
if "--out" in sys.argv:                                 # (a scratch copy: compare a rebuild with the hand-edited file)
    OUT = sys.argv[sys.argv.index("--out") + 1]
ZONE = os.path.join(REPO, "assets", "models", "zones", "ashen_reaches.blend")
if os.path.exists(OUT) and "--rebuild" not in sys.argv and "--out" not in sys.argv:
    raise SystemExit("underdeep.blend exists: it is the hand-edited source of truth now (delete it or pass -- --rebuild)")

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
with bpy.data.libraries.load(ZONE, link=False) as (src, dst):
    dst.materials = [m for m in src.materials if m in ("M_Outpost_Atlas", "M_Outpost_Atlas_Emissive")]
exec(open(os.path.join(REPO, "tools", "blender", "ashfall_lib.py")).read())
D = math.radians
UP = Vector((0, 0, 1))
rng = np.random.default_rng(8008)
SHELL, PROPS, DECOR, LIGHTS, MK, CAMS = "Underdeep_Shell", "Underdeep_Props", "Underdeep_Decor", "Underdeep_Lights", "Underdeep_Markers", "Underdeep_Cameras"
for c in (SHELL, PROPS, DECOR, LIGHTS, MK, CAMS):
    collection(c)


# ======================================================================= helpers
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


def seg(p0, p1, r, n=4):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    part = cylz(0, 0, 0, d.length, r, n)
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return xform(part, Matrix.Translation(p0) @ q.to_matrix().to_4x4())


def blob(c, n, size, flat=0.45, sub=1):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-0.25, 0.25, 3))
    q = Vector((0, 0, 1)).rotation_difference(n.normalized())
    M = Matrix.Translation(c) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((size * rng.uniform(0.8, 1.3), size * rng.uniform(0.8, 1.3), size * flat, 1))
    me = bpy.data.meshes.new("_tmp"); bm.to_mesh(me); bm.free()
    out = ([tuple(M @ v.co) for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    bpy.data.meshes.remove(me)
    return out


def rock(c, r, jit=0.18, sub=1):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    for vv in bm.verts:
        vv.co += Vector(rng.uniform(-jit, jit, 3)) * r
    me = bpy.data.meshes.new("_tmp"); bm.to_mesh(me); bm.free()
    out = ([tuple(Vector(c) + v.co) for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    bpy.data.meshes.remove(me)
    return out


EGG_PROF = [(0.0, 0.0), (0.22, 0.05), (0.33, 0.3), (0.31, 0.62), (0.2, 0.88), (0.0, 0.98)]


def egg(c, s, tilt=0.25):
    M = Matrix.Translation(c) @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "X") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "Y")
    return xform(lathe([(x * s, z * s) for x, z in EGG_PROF], 8), M), M


def fix_normals(names):
    for n in names:
        ob = bpy.data.objects.get(n)
        if ob is None or ob.type != "MESH":
            continue
        bm = bmesh.new(); bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(ob.data); bm.free()


def light(name, at, energy, color, radius=0.2):
    remove(name)
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy = energy; ld.color = color; ld.shadow_soft_size = radius
    ob = bpy.data.objects.new(name, ld)
    ob.location = Vector(at)
    collection(LIGHTS).objects.link(ob)
    return ob


def marker(name, at, yaw=0.0, size=1.5, **props):
    ob = empty(name, WORLD, tuple(at), yaw, MK, "ARROWS", size)
    for k, v in props.items():
        ob[k] = v
    return ob


def camera(name, loc, target, lens=18.0):
    cd = bpy.data.cameras.new(name); cd.lens = lens; cd.clip_start = 0.1; cd.clip_end = 400.0
    ob = bpy.data.objects.new(name, cd)
    ob.location = Vector(loc)
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    collection(CAMS).objects.link(ob)
    return ob


# ======================================================================= the air: closed solids, one per room / tunnel
AIR = []          # (verts, faces)
ANCHORS = []      # (point, section): the shell's faces go to the nearest anchor's section
AMP = {"Entry": 0.35, "Mine": 0.35, "Annex": 0.0, "Galleries": 0.6, "SideCavern": 0.7, "Void": 0.0, "Nest": 0.55}
TONES = {"Entry": ("rock", False), "Mine": ("rock", False), "Annex": ("concrete", False), "Galleries": ("rock", True),
         "SideCavern": ("rock", True), "Void": ("ash_grey_dark", True), "Nest": ("rock", True)}


def anchor_line(pts, section, step=1.5):
    for a, b in zip(pts[:-1], pts[1:]):
        a, b = Vector(a), Vector(b)
        n = max(1, int((b - a).length / step))
        for k in range(n + 1):
            ANCHORS.append((a.lerp(b, k / n), section))


def frames(ctrl, step=1.0):
    """ctrl: [(x, y, z_floor, half_width, height)] -> [(pos, tangent, lateral, s, hw, h)] every `step` m."""
    P = [Vector((c[0], c[1], c[2])) for c in ctrl]
    acc = [0.0]
    for a, b in zip(P[:-1], P[1:]):
        acc.append(acc[-1] + (Vector((b.x, b.y)) - Vector((a.x, a.y))).length)
    total = acc[-1]
    n = max(2, int(total / step) + 1)
    out = []
    for k in range(n):
        d = total * k / (n - 1)
        i = max(1, min(len(P) - 1, next((j for j in range(1, len(acc)) if acc[j] >= d - 1e-9), len(acc) - 1)))
        t = (d - acc[i - 1]) / max(acc[i] - acc[i - 1], 1e-6)
        p = P[i - 1].lerp(P[i], t)
        hw = ctrl[i - 1][3] + (ctrl[i][3] - ctrl[i - 1][3]) * t
        h = ctrl[i - 1][4] + (ctrl[i][4] - ctrl[i - 1][4]) * t
        out.append([p, None, None, d, hw, h])
    for k, f in enumerate(out):                         # smoothed flat tangents
        a = out[max(k - 2, 0)][0]; b = out[min(k + 2, n - 1)][0]
        t = Vector((b.x - a.x, b.y - a.y, 0)).normalized()
        f[1] = t; f[2] = Vector((-t.y, t.x, 0))
    return out


def tunnel(ctrl, section, ext0=3.5, ext1=3.5, wall=0.42, arch=12):
    """A closed tunnel solid: flat floor, upright walls to `wall` x height, then an arch. Returns its frames."""
    F = frames(ctrl)
    if ext0 > 0:
        p, t, l, s, hw, h = F[0]
        F.insert(0, [p - t * ext0, t, l, s - ext0, hw, h])
    if ext1 > 0:
        p, t, l, s, hw, h = F[-1]
        F.append([p + t * ext1, t, l, s + ext1, hw, h])
    prof = lambda hw, h: [(-hw, 0.0), (hw, 0.0)] + [(hw * math.cos(math.pi * k / arch), h * wall + h * (1 - wall) * math.sin(math.pi * k / arch)) for k in range(arch + 1)]
    v, f = [], []
    m = len(prof(1, 1))
    for p, t, l, s, hw, h in F:
        for u, w in prof(hw, h):
            v.append(tuple(p + l * u + UP * w))
    for i in range(len(F) - 1):
        for k in range(m):
            a, b = i * m + k, i * m + (k + 1) % m
            f.append((a, b, b + m, a + m))
    f.append(tuple(reversed(range(m))))
    f.append(tuple((len(F) - 1) * m + k for k in range(m)))
    AIR.append((v, f))
    anchor_line([tuple(fr[0] + UP * 1.0) for fr in F[::2]], section)
    return F


def dome(c, R, H, section, wob=(0.08, 0.05), rings=None, nt=48, seed=0.0):
    """A closed chamber solid: flat floor at c.z, wall radius R(theta), height H."""
    rings = rings or [(1.0, 0.0), (1.02, 0.22), (1.0, 0.45), (0.86, 0.68), (0.62, 0.84), (0.32, 0.95)]
    th = [2 * math.pi * k / nt for k in range(nt)]
    rad = lambda a: R * (1 + wob[0] * math.sin(3 * a + seed) + wob[1] * math.sin(5 * a + 2 * seed))
    v, f = [], []
    for rs, dz in rings:
        for a in th:
            v.append((c.x + rad(a) * rs * math.cos(a), c.y + rad(a) * rs * math.sin(a), c.z + dz * H))
    apex = len(v); v.append((c.x, c.y, c.z + H))
    for i in range(len(rings) - 1):
        for k in range(nt):
            a, b = i * nt + k, i * nt + (k + 1) % nt
            f.append((a, b, b + nt, a + nt))
    top = (len(rings) - 1) * nt
    f += [(top + k, top + (k + 1) % nt, apex) for k in range(nt)]
    f.append(tuple(reversed(range(nt))))
    AIR.append((v, f))
    for rr in (0.0, 0.45, 0.85):
        for a in th[::4] if rr else [0.0]:
            ANCHORS.append((Vector((c.x + rr * rad(a) * math.cos(a), c.y + rr * rad(a) * math.sin(a), c.z + 1.0)), section))
    return rad


def room(x0, x1, y0, y1, z0, z1, section):
    AIR.append(box(x0, x1, y0, y1, z0, z1))
    for x in np.linspace(x0 + 0.5, x1 - 0.5, max(2, int((x1 - x0) / 2))):
        for y in np.linspace(y0 + 0.5, y1 - 0.5, max(2, int((y1 - y0) / 2))):
            ANCHORS.append((Vector((x, y, z0 + 1.0)), section))


# ----------------------------------------------------------------------- 1 Entry: the seal hall and the lift
E0 = 0.0
room(0.0, 17.0, -6.0, 6.0, E0, E0 + 6.0, "Entry")
room(6.0, 10.5, 6.0, 9.8, E0, E0 + 5.0, "Entry")                    # the lift alcove
AIR.append(box(6.8, 9.8, 6.4, 9.4, E0, E0 + 13.0))                    # the lift shaft (blocked high up)
# the mine drift down to the annex
F_MINE = tunnel([(16.0, 0.0, E0, 2.8, 4.6), (28.0, -2.0, E0 - 1.6, 2.8, 4.6), (40.0, -5.0, E0 - 3.6, 2.8, 4.6), (49.5, -6.0, E0 - 5.0, 2.8, 4.6)], "Mine")
ZA = E0 - 5.0
# ----------------------------------------------------------------------- 2 the survey annex
room(48.0, 80.0, -8.5, -3.5, ZA, ZA + 4.2, "Annex")                 # corridor
room(51.0, 61.0, -3.5, 5.0, ZA, ZA + 4.0, "Annex")                  # R1 sample tanks
room(54.4, 57.6, -4.5, -2.5, ZA, ZA + 3.3, "Annex")                 # its door
room(63.0, 73.0, -17.0, -8.5, ZA, ZA + 4.0, "Annex")                # R2 terminals
room(66.4, 69.6, -9.5, -7.5, ZA, ZA + 3.3, "Annex")                 # its door
room(66.0, 77.0, -3.5, 5.5, ZA, ZA + 4.0, "Annex")                  # R3 the sealed lab
room(69.9, 73.1, -4.5, -2.5, ZA, ZA + 3.3, "Annex")                 # its (welded) door
F_BLAST = tunnel([(60.0, 1.5, ZA, 2.1, 3.6), (67.0, 1.2, ZA, 2.0, 3.5)], "Annex", ext0=1.0, ext1=1.0)   # Hale's blast hole
# the containment hall (Containment Warden K-7): a 24 m box south of the corridor, through a 5 m passage
WH = Vector((49.0, -24.0, ZA))
WH_HALF, WH_H, WH_TILE, WH_GRID = 12.0, 7.5, 4.0, 6
room(WH.x - WH_HALF, WH.x + WH_HALF, WH.y - WH_HALF, WH.y + WH_HALF, ZA, ZA + WH_H, "Annex")
room(53.0, 58.0, WH.y + WH_HALF - 0.6, -8.0, ZA, ZA + 4.2, "Annex")        # the passage from the corridor
# ----------------------------------------------------------------------- 3 the resin galleries (each tunnel ends level
# with the chamber floor it opens into: a drop there would be a ledge nobody climbs back up)
ZG = ZA
C1 = Vector((108.0, -24.0, ZG - 5.0))
F_G1 = tunnel([(79.0, -6.0, ZG, 2.6, 4.6), (89.0, -11.0, ZG - 2.0, 2.3, 4.2), (100.0, -19.0, C1.z, 2.4, 4.4)], "Galleries")
rad_c1 = dome(C1, 9.0, 7.5, "Galleries", seed=1.0)
C2 = Vector((126.0, -55.0, C1.z - 3.5))
F_G2 = tunnel([(C1.x + 3.0, C1.y - 6.0, C1.z, 2.5, 4.4), (117.0, -35.0, C1.z - 1.7, 2.3, 4.2), (123.0, -46.0, C2.z, 2.5, 4.4)], "Galleries")
rad_c2 = dome(C2, 10.0, 8.0, "Galleries", seed=2.3)
# ----------------------------------------------------------------------- 4 the side cavern (optional: the Brood Matron)
CS = Vector((166.0, -41.0, C2.z - 2.0))
F_S1 = tunnel([(C2.x + 6.0, C2.y + 4.0, C2.z, 2.6, 4.6), (141.0, -47.0, C2.z - 1.0, 2.8, 4.8), (152.0, -43.0, CS.z, 2.6, 4.6)], "SideCavern")
rad_cs = dome(CS, 13.0, 10.5, "SideCavern", wob=(0.07, 0.05), seed=0.6)
# ----------------------------------------------------------------------- back on the main line: down to the void
C3 = Vector((136.0, -91.0, C2.z - 5.0))
F_G3 = tunnel([(C2.x - 1.0, C2.y - 7.0, C2.z, 2.5, 4.4), (124.0, -70.0, C2.z - 2.5, 2.3, 4.2), (130.0, -83.0, C3.z, 2.5, 4.4)], "Galleries")
rad_c3 = dome(C3, 8.5, 7.0, "Galleries", seed=4.1)
F_G4 = tunnel([(C3.x + 6.0, C3.y - 4.0, C3.z, 2.5, 4.4), (148.0, -100.0, C3.z - 1.5, 2.6, 4.6)], "Galleries", ext1=7.0)   # (well into the void's bowl)
# ----------------------------------------------------------------------- 5 the void: smooth, unnatural
CV = Vector((160.0, -106.0, C3.z - 1.5))
VR, VH = 11.0, 10.0
v_rings = []
for k in range(14):
    z = VH * k / 13.0
    zc, cz = VH * 0.38, VH * 0.62                       # an ellipsoid whose lower part the floor cuts off
    q = (z - zc) / cz
    v_rings.append((math.sqrt(max(1 - q * q, 0.0)) if k < 13 else 0.08, z / VH))
v_rings[0] = (v_rings[0][0], 0.0)
rad_v = dome(CV, VR, VH, "Void", wob=(0.0, 0.0), rings=v_rings[:-1], nt=64)
# ----------------------------------------------------------------------- 6 THE NEST
CN = Vector((212.0, -114.0, CV.z - 3.5))
F_G5 = tunnel([(CV.x + 9.0, CV.y - 1.5, CV.z, 2.4, 4.4), (178.0, -110.0, CV.z - 1.7, 2.2, 4.2), (190.0, -113.0, CN.z, 2.6, 4.6)], "Nest")
NR, NH = 20.0, 16.0
rad_n = dome(CN, NR, NH, "Nest", wob=(0.03, 0.02), rings=[(1.0, 0.0), (1.02, 0.12), (1.0, 0.3), (0.93, 0.5), (0.78, 0.68), (0.55, 0.83), (0.28, 0.94)], nt=64)
F_DEEP = tunnel([(CN.x + 18.5, CN.y - 1.0, CN.z, 2.4, 4.4), (CN.x + 30.0, CN.y - 2.5, CN.z - 1.0, 2.2, 4.2)], "Nest", ext1=0.0)

# ======================================================================= one watertight shell
verts, faces = [], []
for v, f in AIR:
    o = len(verts); verts += v; faces += [tuple(i + o for i in fc) for fc in f]
me = bpy.data.meshes.new("UD_Air"); me.from_pydata(verts, [], faces); me.validate(); me.update()
air = bpy.data.objects.new("UD_Air", me); bpy.context.scene.collection.objects.link(air)
bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
rm = air.modifiers.new("Remesh", "REMESH"); rm.mode = "VOXEL"; rm.voxel_size = 0.45; rm.adaptivity = 0.0
dg = bpy.context.evaluated_depsgraph_get()
shell = bpy.data.meshes.new_from_object(air.evaluated_get(dg))
bpy.data.objects.remove(air, do_unlink=True); bpy.data.meshes.remove(me)
bm = bmesh.new(); bm.from_mesh(shell)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
for f in bm.faces:                                      # air outwards -> rock inwards
    f.normal_flip()
bm.normal_update()
kd = KDTree(len(ANCHORS))
for i, (p, s) in enumerate(ANCHORS):
    kd.insert(p, i)
kd.balance()
# push the walls and ceilings out into the rock (never in), floors untouched
moves = []
for vv in bm.verts:
    n = vv.normal                                       # points into the air
    if n.z > 0.55:
        continue
    amp = AMP[ANCHORS[kd.find(vv.co)[1]][1]]
    if amp <= 0:
        continue
    q = vv.co * 0.32
    h = 0.5 + 0.5 * noise.noise(q) + 0.25 * noise.noise(q * 2.7)
    fade = min(1.0, max(0.0, (0.55 - n.z) / 0.35))    # ease off towards the floor
    moves.append((vv, -n * amp * max(h, 0.0) * fade))
for vv, d in moves:
    vv.co += d
bm.normal_update()
# split per section
by_sec = {}
for f in bm.faces:
    c = f.calc_center_median()
    by_sec.setdefault(ANCHORS[kd.find(c)[1]][1], []).append(f)
vco = [tuple(v.co) for v in bm.verts]
for sec, fl in by_sec.items():
    idx, vv, ff = {}, [], []
    for f in fl:
        poly = []
        for v in f.verts:
            if v.index not in idx:
                idx[v.index] = len(vv); vv.append(vco[v.index])
            poly.append(idx[v.index])
        ff.append(tuple(poly))
    tone, dark = TONES[sec]
    obj("Terrain_Cave_Underdeep_" + sec, [(vv, ff)], tone, SHELL, dark_variant=dark)
SH = BVHTree.FromBMesh(bm)
bm.free()
print("[underdeep] shell:", {s: len(f) for s, f in by_sec.items()})


def hit(o, d, dist=40.0):
    h = SH.ray_cast(Vector(o), Vector(d).normalized(), dist)
    return (h[0], h[1]) if h[0] is not None else (None, None)


def floor_at(x, y, z_hint):
    h = SH.ray_cast(Vector((x, y, z_hint + 2.0)), Vector((0, 0, -1)), 8.0)
    return h[0].z if h[0] is not None else z_hint


def frame_at(F, s):
    return min(F, key=lambda f: abs(f[3] - s))


# ======================================================================= 1 Entry: Hale's seal and the Kessler mine works
# the seal: a slope of rubble against the west wall (it brought the roof down), resin creeping over it
rub = []
for q in range(34):
    y = rng.uniform(-5.5, 5.5); h = rng.uniform(0.2, 1.0) * (5.2 - abs(y) * 0.35)
    x = rng.uniform(0.1, 2.6 - h * 0.25)
    rub.append(rock((x, y, E0 + h * 0.55), rng.uniform(0.5, 1.1)))
obj("UD_Seal_Rubble", rub, "rock", PROPS)
obj("UD_Seal_Rubble_Scatter_NoCol", [rock((rng.uniform(2.4, 6.5), rng.uniform(-5.4, 5.4), E0 + 0.06), rng.uniform(0.12, 0.3)) for _ in range(40)], "rock", DECOR, dark_variant=True)
# blast scars: scorched patches on the walls and floor round the seal and down the drift
scars = []
for q in range(9):
    o = Vector((rng.uniform(3, 14), rng.uniform(-3, 3), E0 + rng.uniform(1.0, 4.0)))
    pos, n = hit(o, Vector((rng.uniform(-1, 1), rng.choice([-1, 1]) * 1.0, rng.uniform(-0.3, 0.6))))
    if pos is not None:
        scars.append(blob(pos + n * 0.03, n, rng.uniform(0.9, 1.7), flat=0.04))
for q in range(5):
    scars.append(blob(Vector((rng.uniform(2.5, 9.0), rng.uniform(-4.5, 4.5), E0 + 0.02)), UP, rng.uniform(1.0, 1.8), flat=0.02))
obj("UD_BlastScars_NoCol", scars, "ash_grey_dark", DECOR, dark_variant=True)
# rails: from the seal across the hall and down the drift (torn up where the charge went off)
rails, sleepers = [], []
RAIL = [(1.5, 0.0, E0)] + [(f[0].x, f[0].y, f[0].z) for f in F_MINE[1:-1]]
RP = frames([(x, y, z, 0, 0) for x, y, z in RAIL], step=0.75)
for a, b in zip(RP[:-1], RP[1:]):
    if 4.0 < a[3] < 6.0:
        continue
    for g in (-0.55, 0.55):
        rails.append(seg(tuple(a[0] + a[2] * g + UP * 0.1), tuple(b[0] + b[2] * g + UP * 0.1), 0.035, 4))
    if not (4.0 < a[3] < 6.5):
        sleepers.append(xform(rotz(box(-0.11, 0.11, -0.8, 0.8, 0.0, 0.08), math.atan2(a[1].y, a[1].x)), Matrix.Translation(tuple(a[0] + UP * 0.02))))
obj("UD_MineRails_NoCol", rails, "dark_metal", DECOR, rusty=True)
obj("UD_MineRails_Sleepers_NoCol", sleepers, "wood_dark", DECOR)


def cart(M, tipped=False):
    if tipped:
        M = M @ Matrix.Rotation(D(-96), 4, "X")
    parts = [box(-0.75, 0.75, -0.45, 0.45, 0.25, 0.37), box(-0.75, 0.75, -0.45, -0.37, 0.37, 1.1),
             box(-0.75, 0.75, 0.37, 0.45, 0.37, 1.1), box(-0.75, -0.67, -0.45, 0.45, 0.37, 1.1), box(0.67, 0.75, -0.45, 0.45, 0.37, 1.1)]
    wheels = [xform(rotx(cylz(0, 0, -0.05, 0.05, 0.22, 8), D(90)), Matrix.Translation((x, y, 0.22))) for x in (-0.5, 0.5) for y in (-0.47, 0.47)]
    return [xform(p, M) for p in parts], [xform(w, M) for w in wheels]


carts, wheels = [], []
for M, tip in ((Matrix.Translation((10.5, 0.0, E0)) @ Matrix.Rotation(D(0), 4, "Z"), False),
               (Matrix.Translation((13.5, -4.2, E0)) @ Matrix.Rotation(D(20), 4, "Z"), True)):
    c, w = cart(M, tip); carts += c; wheels += w
obj("UD_OreCarts", carts, "rust", PROPS)
obj("UD_OreCarts_Wheels", wheels, "dark_metal", PROPS)
obj("UD_OreCart_Ore_NoCol", [xform(cbox(0, 0, 0, rng.uniform(0.15, 0.3), rng.uniform(0.15, 0.3), rng.uniform(0.12, 0.25)),
                                   Matrix.Translation((10.5 + rng.uniform(-0.6, 0.6), rng.uniform(-0.35, 0.35), E0 + 1.0 + rng.uniform(0, 0.15)))) for _ in range(10)]
    + [xform(cbox(0, 0, 0, 0.25, 0.22, 0.18), Matrix.Translation((13.0 + rng.uniform(-1.4, 1.4), -3.3 + rng.uniform(-0.8, 0.8), E0 + 0.09))) for _ in range(12)],
    "rock", DECOR, dark_variant=True)
# timber sets: round the hall and down the drift (one snapped, one sagging)
timbers, broken = [], []
for x in (4.5, 8.5, 12.5):
    timbers += [box(x - 0.15, x + 0.15, -5.75, -5.45, E0, E0 + 5.2), box(x - 0.15, x + 0.15, 5.45, 5.75, E0, E0 + 5.2),
                box(x - 0.17, x + 0.17, -5.9, 5.9, E0 + 5.2, E0 + 5.55)]
for k, s in enumerate(np.arange(3.0, F_MINE[-1][3] - 2.0, 3.4)):
    p, t, l, _, hw, h = frame_at(F_MINE, s)
    M = Matrix.Translation(tuple(p)) @ Matrix.Rotation(math.atan2(t.y, t.x) - math.pi / 2, 4, "Z")
    post = lambda u, top: box(u - 0.12, u + 0.12, -0.12, 0.12, -0.1, top)
    if k == 4:
        broken += [xform(post(-2.15, 3.45), M), xform(post(2.15, 1.4), M),
                   xform(xform(rotx(box(-0.12, 0.12, -0.12, 0.12, 0, 2.2), D(80)), Matrix.Translation((2.05, 0.3, 0.15))), M)]
    elif k == 7:
        broken += [xform(post(-2.15, 3.4), M), xform(post(2.15, 3.4), M),
                   xform(xform(roty(box(-2.3, 0.0, -0.13, 0.13, 0, 0.25), D(-5)), Matrix.Translation((0.05, 0, 3.3))), M),
                   xform(xform(roty(box(0.0, 2.3, -0.13, 0.13, 0, 0.25), D(5)), Matrix.Translation((-0.05, 0, 3.3))), M)]
    else:
        timbers += [xform(post(-2.15, 3.45), M), xform(post(2.15, 3.45), M), xform(box(-2.4, 2.4, -0.14, 0.14, 3.45, 3.72), M)]
obj("UD_TimberSets", timbers, "wood_dark", PROPS)
obj("UD_TimberSets_Broken", broken, "wood_dark", PROPS, rusty=True)
# the rusted lift: a cage frame in the shaft, its car dropped and crumpled at the bottom, a dead call box
lift = []
for x, y in ((7.0, 6.6), (9.6, 6.6), (7.0, 9.2), (9.6, 9.2)):
    lift.append(box(x - 0.08, x + 0.08, y - 0.08, y + 0.08, E0, E0 + 12.5))
for z in np.arange(E0 + 2.5, E0 + 12.5, 2.5):
    lift += [box(6.92, 9.68, 6.52, 6.68, z, z + 0.12), box(6.92, 9.68, 9.12, 9.28, z, z + 0.12),
             box(6.92, 7.08, 6.52, 9.28, z, z + 0.12), box(9.52, 9.68, 6.52, 9.28, z, z + 0.12)]
car = [xform(x, Matrix.Translation((8.3, 7.9, E0)) @ Matrix.Rotation(D(8), 4, "Z") @ Matrix.Rotation(D(6), 4, "X"))
       for x in (box(-1.1, 1.1, -1.0, 1.0, 0.0, 0.15), box(-1.1, 1.1, -1.0, -0.92, 0.15, 1.6), box(-1.1, -1.02, -1.0, 1.0, 0.15, 1.3),
                 box(1.02, 1.1, -1.0, 1.0, 0.15, 2.0), box(-1.1, 1.1, -1.0, 1.0, 1.9, 2.0))]
obj("UD_Lift_Frame", lift, "dark_metal", PROPS, rusty=True)
obj("UD_Lift_Car", car, "rust", PROPS)
obj("UD_Lift_Rubble", [rock((rng.uniform(7.0, 9.6), rng.uniform(6.6, 9.2), E0 + 11.5 + rng.uniform(0, 1.2)), rng.uniform(0.6, 1.0)) for _ in range(8)], "rock", PROPS)
obj("UD_Lift_CallBox", [box(10.3, 10.45, 6.3, 6.8, E0 + 1.2, E0 + 1.9)], "ash_grey", PROPS, rusty=True)
# Kessler signage: grey boards with an amber band, faded
signs, bands = [], []
for (x, y, yaw, w) in ((5.0, -5.9, 0.0, 2.2), (11.0, 5.9, math.pi, 1.6), (15.4, -5.9, 0.0, 1.4), (8.25, 9.75, math.pi, 1.4)):
    M = Matrix.Translation((x, y, E0 + 2.8)) @ Matrix.Rotation(yaw, 4, "Z")
    signs.append(xform(box(-w / 2, w / 2, 0.0, 0.05, 0.0, 0.9), M))
    bands.append(xform(box(-w / 2, w / 2, 0.05, 0.07, 0.62, 0.8), M))
for s in (8.0, 21.0, 33.0):
    p, t, l, _, hw, h = frame_at(F_MINE, s)
    M = Matrix.Translation(tuple(p + l * (hw - 0.55) + UP * 2.2)) @ Matrix.Rotation(math.atan2(-l.y, -l.x) - math.pi / 2, 4, "Z")
    signs.append(xform(box(-0.6, 0.6, 0.0, 0.05, 0.0, 0.6), M))
    bands.append(xform(box(-0.6, 0.6, 0.05, 0.07, 0.4, 0.52), M))
obj("UD_KesslerSigns_NoCol", signs, "ash_grey", DECOR, rusty=True)
obj("UD_KesslerSigns_Band_NoCol", bands, "hazard", DECOR)
# work lamps on a sagging cable: some lit, some dead
cab, cages, bulbs, dead = [], [], [], []
LAMPS = [(3.0, 0.0, E0 + 5.0, True), (9.0, -3.5, E0 + 5.0, False), (14.0, 3.0, E0 + 5.0, True)]
for s in (5.0, 12.0, 19.0, 26.0, 32.0):
    p, t, l, _, hw, h = frame_at(F_MINE, s)
    c = p + l * 1.6 + UP * 3.25
    LAMPS.append((c.x, c.y, c.z, s not in (12.0, 26.0)))
for k, (x, y, z, lit) in enumerate(LAMPS, 1):
    c = Vector((x, y, z))
    cab.append(seg(tuple(c + UP * 0.2), tuple(c + UP * 0.6), 0.015, 4))
    cages += [cylz(c.x, c.y, c.z + 0.14, c.z + 0.2, 0.11, 8), cylz(c.x, c.y, c.z - 0.2, c.z - 0.17, 0.11, 8)]
    (bulbs if lit else dead).append(cylz(c.x, c.y, c.z - 0.12, c.z + 0.08, 0.05, 8))
    if lit:
        light(f"Light_UD_Lamp_{k:02d}", tuple(c - UP * 0.25), 30.0, (1.0, 0.62, 0.3))
obj("UD_WorkLamp_Cables_NoCol", cab, "dark_metal", DECOR)
obj("UD_WorkLamp_Cages_NoCol", cages, "dark_metal", DECOR)
obj("UD_WorkLamp_Bulbs_NoCol", bulbs, "amber", DECOR)
obj("UD_WorkLamp_DeadBulbs_NoCol", dead, "glass_dark", DECOR)
# side rubble down the drift (the middle stays clear)
dr = []
for s, side in ((6.0, 1), (9.5, -1), (15.0, 1), (22.5, -1), (29.0, 1)):
    p, t, l, _, hw, h = frame_at(F_MINE, s)
    dr.append(rock(tuple(p + l * side * (hw - 0.5) + UP * 0.35), rng.uniform(0.45, 0.7)))
obj("UD_Mine_Rubble", dr, "rock", PROPS)

# ======================================================================= 2 the Kessler survey annex
fl, panels, dead_p, frames_, benches, tanks, liquid, glass, terms, screens, dead_s, shelves, crates = ([] for _ in range(13))
for x0, x1, y0, y1 in ((48.3, 79.7, -8.3, -3.7), (51.2, 60.8, -3.3, 4.8), (63.2, 72.8, -16.8, -8.7), (66.2, 76.8, -3.3, 5.3)):
    for x in np.arange(x0, x1 - 0.5, 2.0):
        for y in np.arange(y0, y1 - 0.5, 2.0):
            fl.append(box(x + 0.02, min(x + 2.0, x1) - 0.02, y + 0.02, min(y + 2.0, y1) - 0.02, ZA + 0.0, ZA + 0.05))
obj("UD_Annex_FloorPlates_NoCol", fl, "floor_metal", DECOR)
# ceiling light panels (a few dead) and their lights
CEIL = [(52.0, -6.0, True), (60.0, -6.0, False), (68.0, -6.0, True), (76.0, -6.0, True), (56.0, 0.5, True), (68.0, -12.8, True),
        (71.5, 1.0, False), (71.5, 1.0, True)]
for k, (x, y, lit) in enumerate(CEIL[:7], 1):
    (panels if lit else dead_p).append(box(x - 0.9, x + 0.9, y - 0.25, y + 0.25, ZA + 3.75, ZA + 3.85))
    if lit:
        light(f"Light_UD_Panel_{k:02d}", (x, y, ZA + 3.3), 26.0, (0.82, 0.9, 0.95))
light("Light_UD_Panel_Lab", (71.5, 1.0, ZA + 3.3), 14.0, (0.6, 0.85, 0.95))
obj("UD_Annex_LightPanels_NoCol", panels, "white_panel", DECOR)
obj("UD_Annex_LightPanels_Dead_NoCol", dead_p, "glass_dark", DECOR)
# door frames, the welded lab door (hazard-striped, weld beads) and the blast hole's scorched rim
for x in (54.4, 66.4, 69.9):
    y = -3.5 if x != 66.4 else -8.5
    frames_ += [box(x - 0.15, x, y - 0.25, y + 0.25, ZA, ZA + 3.3), box(x + 3.2, x + 3.35, y - 0.25, y + 0.25, ZA, ZA + 3.3),
                box(x - 0.15, x + 3.35, y - 0.25, y + 0.25, ZA + 3.15, ZA + 3.35)]
obj("UD_Annex_DoorFrames", frames_, "ash_grey", PROPS, rusty=True)
obj("UD_Annex_LabDoor", [box(70.0, 73.0, -3.62, -3.38, ZA, ZA + 3.15)], "hazard", PROPS)
obj("UD_Annex_LabDoor_Welds_NoCol", [seg((70.02, -3.68, ZA + 0.1 + 0.3 * k), (70.02, -3.68, ZA + 0.35 + 0.3 * k), 0.04, 4) for k in range(10)]
    + [seg((72.98, -3.68, ZA + 0.1 + 0.3 * k), (72.98, -3.68, ZA + 0.35 + 0.3 * k), 0.04, 4) for k in range(10)], "rust", DECOR)
obj("UD_Annex_BlastHole_Scorch_NoCol", [blob(Vector((60.95, 1.5, ZA + 1.7)), Vector((-1, 0, 0)), 2.0, flat=0.05),
                                        blob(Vector((66.05, 1.2, ZA + 1.7)), Vector((1, 0, 0)), 2.0, flat=0.05)], "ash_grey_dark", DECOR, dark_variant=True)
obj("UD_Annex_BlastHole_Rubble", [rock((rng.uniform(61.5, 65.5), 1.3 + rng.choice([-1, 1]) * rng.uniform(1.75, 1.95), ZA + 0.25), rng.uniform(0.25, 0.4)) for _ in range(7)], "concrete", PROPS)
# R1: sample tanks along the walls (one cracked and drained), a bench
for k, (x, y) in enumerate(((52.4, 3.6), (54.8, 3.6), (57.2, 3.6), (59.6, 3.6), (52.4, -1.4), (59.6, -1.4))):
    tanks += [cylz(x, y, ZA, ZA + 0.4, 0.62, 12), cylz(x, y, ZA + 2.3, ZA + 2.6, 0.62, 12)]
    glass.append(cylz(x, y, ZA + 0.4, ZA + 2.3, 0.52, 12))
    if k not in (2, 5):
        liquid.append(cylz(x, y, ZA + 0.45, ZA + (1.4 + 0.5 * (k % 2)), 0.48, 12))
benches += [box(52.0, 55.5, 1.2, 2.1, ZA, ZA + 0.9), box(51.9, 55.6, 1.1, 2.2, ZA + 0.9, ZA + 0.98)]
light("Light_UD_Glow_Tanks", (56.0, 3.0, ZA + 1.6), 18.0, (0.35, 0.95, 0.75))
# R2: banks of dead terminals, one still faintly on
for k, x in enumerate((64.0, 66.2, 68.4, 70.6)):
    terms += [box(x, x + 1.8, -16.6, -15.8, ZA, ZA + 1.0), box(x + 0.1, x + 1.7, -16.5, -16.3, ZA + 1.0, ZA + 2.0)]
    (screens if k == 2 else dead_s).append(box(x + 0.25, x + 1.55, -16.3, -16.27, ZA + 1.15, ZA + 1.85))
terms += [box(64.0, 66.0, -10.5, -9.5, ZA, ZA + 0.9), box(69.0, 72.5, -11.8, -10.8, ZA, ZA + 0.9)]
light("Light_UD_Glow_Terminal", (69.4, -15.5, ZA + 1.6), 8.0, (0.5, 0.85, 1.0))
# R3, the sealed lab: benches, specimen shelving, a collapsed survey rig
benches += [box(67.0, 70.0, 3.5, 4.6, ZA, ZA + 0.95), box(73.0, 76.2, 3.5, 4.6, ZA, ZA + 0.95), box(73.6, 76.2, -1.5, -0.4, ZA, ZA + 0.95)]
for x in (67.2, 69.4):
    shelves += [box(x, x + 1.9, -3.2, -2.7, ZA, ZA + 0.05), box(x, x + 1.9, -3.2, -2.7, ZA + 1.0, ZA + 1.05),
                box(x, x + 1.9, -3.2, -2.7, ZA + 2.0, ZA + 2.05), box(x, x + 0.06, -3.2, -2.7, ZA, ZA + 2.1), box(x + 1.84, x + 1.9, -3.2, -2.7, ZA, ZA + 2.1)]
crates += [cbox(75.4, 1.8, ZA + 0.4, 0.9, 0.8, 0.8), cbox(52.2, 1.4, ZA + 0.35, 0.8, 0.8, 0.7), cbox(78.6, -4.6, ZA + 0.45, 1.0, 0.9, 0.9)]
obj("UD_Annex_Benches", benches, "ash_grey", PROPS, rusty=True)
obj("UD_Annex_Tanks_Frames", tanks, "dark_metal", PROPS, rusty=True)
obj("UD_Annex_Tanks_Glass", glass, "glass_dark", PROPS)
obj("UD_Annex_Tanks_Liquid_NoCol", liquid, "coolant", DECOR)
obj("UD_Annex_Terminals", terms, "ash_grey_dark", PROPS, rusty=True)
obj("UD_Annex_Terminals_Screen_NoCol", screens, "screen", DECOR)
obj("UD_Annex_Terminals_DeadScreens_NoCol", dead_s, "glass_dark", DECOR)
obj("UD_Annex_Shelving", shelves, "dark_metal", PROPS, rusty=True)
obj("UD_Annex_Crates", crates, "olive", PROPS)
signs, bands = [], []
for (x, y, yaw) in ((50.0, -3.55, math.pi), (62.0, -8.45, 0.0), (74.5, -3.55, math.pi)):
    M = Matrix.Translation((x, y, ZA + 2.2)) @ Matrix.Rotation(yaw, 4, "Z")
    signs.append(xform(box(-0.9, 0.9, 0.0, 0.05, 0.0, 0.7), M)); bands.append(xform(box(-0.9, 0.9, 0.05, 0.07, 0.45, 0.6), M))
obj("UD_Annex_Signs_NoCol", signs, "ash_grey", DECOR)
obj("UD_Annex_Signs_Band_NoCol", bands, "hazard", DECOR)
# the resin has found the annex's far end
early = []
for q in range(10):
    o = Vector((rng.uniform(74.0, 79.5), -6.0, ZA + rng.uniform(0.8, 3.5)))
    pos, n = hit(o, Vector((rng.uniform(-0.3, 0.6), rng.choice([-1, 1]), rng.uniform(-0.2, 0.6))))
    if pos is not None:
        early.append(blob(pos - n * 0.1, n, rng.uniform(0.3, 0.7)))
obj("UD_Annex_Resin", early, "olive", PROPS, dark_variant=True)
# the containment hall: a grate in every 4 m floor tile (the steam of K-7's Purge Protocol comes up through them), plate
# borders, a charging cradle in the middle, hazard bands round the walls, drone hatches overhead, QUARANTINE boards
grates, borders, cradle, hb, hatches, qsigns, qbands = ([] for _ in range(7))
x0, y0 = WH.x - WH_HALF, WH.y - WH_HALF
for i in range(WH_GRID):
    for j in range(WH_GRID):
        tx, ty = x0 + WH_TILE * i, y0 + WH_TILE * j
        borders.append(box(tx + 0.03, tx + WH_TILE - 0.03, ty + 0.03, ty + WH_TILE - 0.03, ZA, ZA + 0.04))
        grates += [box(tx + 0.7, tx + WH_TILE - 0.7, ty + 0.7 + 0.42 * q, ty + 0.7 + 0.42 * q + 0.22, ZA + 0.04, ZA + 0.06) for q in range(6)]
cradle += [xform(ring(0, 0, 0.0, 0.08, 2.0, 2.4, 32), Matrix.Translation(tuple(WH + UP * 0.04))),
           xform(ring(0, 0, 0.0, 0.06, 1.0, 1.15, 24), Matrix.Translation(tuple(WH + UP * 0.04)))]
for (ax, ay, bx, by) in ((x0, y0, x0 + 24.0, y0 + 0.12), (x0, y0 + 23.88, x0 + 24.0, y0 + 24.0), (x0, y0, x0 + 0.12, y0 + 24.0), (x0 + 23.88, y0, x0 + 24.0, y0 + 24.0)):
    hb.append(box(ax, bx, ay, by, ZA + 0.9, ZA + 1.2))
for (hx, hy) in ((x0 + 3.0, y0 + 3.0), (x0 + 21.0, y0 + 3.0), (x0 + 3.0, y0 + 21.0), (x0 + 21.0, y0 + 21.0)):
    hatches += [box(hx - 1.1, hx + 1.1, hy - 1.1, hy + 1.1, ZA + WH_H - 0.12, ZA + WH_H - 0.02)]
for (x, y, yaw) in ((WH.x - 6.0, y0 + 0.14, 0.0), (WH.x + 6.0, y0 + 0.14, 0.0), (x0 + 0.14, WH.y, -math.pi / 2), (x0 + 23.86, WH.y, math.pi / 2)):
    M = Matrix.Translation((x, y, ZA + 2.4)) @ Matrix.Rotation(yaw, 4, "Z")
    qsigns.append(xform(box(-1.4, 1.4, 0.0, 0.05, 0.0, 0.9), M)); qbands.append(xform(box(-1.4, 1.4, 0.05, 0.07, 0.6, 0.78), M))
pf = [box(53.0 - 0.15, 53.0, WH.y + WH_HALF - 0.25, WH.y + WH_HALF + 0.25, ZA, ZA + 4.2), box(58.0, 58.15, WH.y + WH_HALF - 0.25, WH.y + WH_HALF + 0.25, ZA, ZA + 4.2),
      box(53.0 - 0.15, 58.15, WH.y + WH_HALF - 0.25, WH.y + WH_HALF + 0.25, ZA + 4.0, ZA + 4.25)]
obj("UD_Warden_FloorPlates_NoCol", borders, "floor_metal", DECOR)
obj("UD_Warden_Grates_NoCol", grates, "dark_metal", DECOR)
obj("UD_Warden_Cradle_NoCol", cradle, "hazard", DECOR)
obj("UD_Warden_HazardBands_NoCol", hb, "hazard", DECOR)
obj("UD_Warden_Hatches_NoCol", hatches, "dark_metal", DECOR)
obj("UD_Warden_Signs_NoCol", qsigns, "ash_grey", DECOR)
obj("UD_Warden_Signs_Band_NoCol", qbands, "hazard", DECOR)
obj("UD_Warden_DoorFrame", pf, "ash_grey", PROPS, rusty=True)
for k, (dx, dy) in enumerate(((-6.0, -6.0), (6.0, -6.0), (-6.0, 6.0), (6.0, 6.0), (0.0, 0.0)), 1):
    light(f"Light_UD_Panel_W{k}", (WH.x + dx, WH.y + dy, ZA + WH_H - 0.6), 26.0, (0.82, 0.9, 0.95))
for k, (dx, dy) in enumerate(((-11.0, 0.0), (11.0, 0.0)), 1):
    light(f"Light_UD_Fill_WardenAlarm_{k}", (WH.x + dx, WH.y + dy, ZA + 4.5), 30.0, (1.0, 0.35, 0.25))

# ======================================================================= 3-6: resin, eggs, glow (denser deeper down)
resin, drips, glow, pools, eggs, mounds = ([] for _ in range(6))
GLOW_LIGHTS = []
# where tunnels open into chambers: nothing solid low down near these (a party comes through abreast)
MOUTHS = [Vector((f[0].x, f[0].y, f[0].z)) for F in (F_G1, F_G2, F_S1, F_G3, F_G4, F_G5, F_DEEP) for f in (F[0], F[-1])]


def in_mouth(p, reach=4.5, low=3.0):
    return any(Vector((p.x - m.x, p.y - m.y)).length < reach and p.z < m.z + low for m in MOUTHS)


def coat_tunnel(F, density, size=(0.4, 1.1), glow_p=0.35, light_every=None, tag="G"):
    L = F[-1][3] - F[0][3]
    for _ in range(int(L * density)):
        p, t, l, s, hw, h = frame_at(F, rng.uniform(F[0][3] + 1, F[-1][3] - 1))
        o = p + UP * rng.uniform(1.8, h - 0.6)                 # (above head height: it overhangs, never narrows the way)
        pos, n = hit(o, l * rng.choice([-1, 1]) + UP * rng.uniform(-0.2, 0.9) + t * rng.uniform(-0.3, 0.3))
        if pos is None:
            continue
        n = (o - pos).normalized(); sz = rng.uniform(*size)
        if in_mouth(pos):
            continue
        resin.append(blob(pos - n * sz * 0.2, n, sz))
        if rng.random() < 0.5:
            drips.append(seg(tuple(pos + n * 0.1), tuple(pos + n * 0.18 - UP * rng.uniform(0.6, 1.8)), rng.uniform(0.04, 0.08), 5))
        if rng.random() < glow_p:
            glow.append(blob(pos + n * sz * 0.3, n, rng.uniform(0.07, 0.13), flat=0.8))
    if light_every:
        for s in np.arange(F[0][3] + light_every * 0.5, F[-1][3], light_every):
            p, t, l, _, hw, h = frame_at(F, s)
            GLOW_LIGHTS.append((p + l * (hw - 0.6) * rng.choice([-1, 1]) + UP * 2.2, 22.0))


def coat_dome(c, rad, H, n_blobs, eggs_at=(), light_r=0.78, n_lights=4, size=(0.6, 1.6)):
    for _ in range(n_blobs):
        a = rng.uniform(0, 2 * math.pi)
        o = Vector((c.x, c.y, c.z + rng.uniform(1.8, H * 0.8)))
        pos, n = hit(o, Vector((math.cos(a), math.sin(a), rng.uniform(-0.1, 0.5))), 60.0)
        if pos is None or in_mouth(pos) or pos.z < c.z + 1.4:
            continue
        n = (o - pos).normalized(); sz = rng.uniform(*size)
        resin.append(blob(pos - n * sz * 0.2, n, sz))
        if rng.random() < 0.5:
            drips.append(seg(tuple(pos + n * 0.1), tuple(pos + n * 0.18 - UP * rng.uniform(0.6, 2.2)), rng.uniform(0.04, 0.09), 5))
        if rng.random() < 0.4:
            glow.append(blob(pos + n * sz * 0.3, n, rng.uniform(0.07, 0.14), flat=0.8))
    for a in eggs_at:
        r = rad(a) * 0.8
        e = Vector((c.x + r * math.cos(a), c.y + r * math.sin(a), c.z))
        if not in_mouth(e, reach=5.5):
            egg_cluster(e, rng.integers(5, 9))
    for k in range(n_lights):
        a = 2 * math.pi * (k + 0.5) / n_lights + rng.uniform(-0.2, 0.2)
        GLOW_LIGHTS.append((Vector((c.x + rad(a) * light_r * math.cos(a), c.y + rad(a) * light_r * math.sin(a), c.z + 2.4)), 30.0))


def egg_cluster(c, n, spread=1.0):
    mounds.append(blob(c + UP * 0.02, UP, rng.uniform(1.2, 1.7) * spread, flat=0.16))
    for _ in range(n):
        a = rng.uniform(0, 2 * math.pi); rr = rng.uniform(0.0, 1.0) * spread
        s = rng.uniform(0.8, 1.25)
        e, M = egg(c + Vector((rr * math.cos(a), rr * math.sin(a), 0.04)), s)
        eggs.append(e)
        if rng.random() < 0.6:
            glow.append(xform(cylz(0.0, 0.0, 0.0, 0.03, 0.06 * s, 6), M @ Matrix.Translation((0.31 * s, 0, 0.45 * s)) @ Matrix.Rotation(D(90), 4, "Y")))


coat_tunnel(F_G1, 1.2, light_every=11.0)
coat_tunnel(F_G2, 1.6, light_every=10.0)
coat_tunnel(F_S1, 1.8, light_every=10.0)
coat_tunnel(F_G3, 1.9, light_every=10.0)
coat_tunnel(F_G4, 2.2, light_every=9.0)
coat_tunnel(F_G5, 2.4, size=(0.5, 1.3), light_every=9.0)
coat_tunnel(F_DEEP, 3.0, size=(0.6, 1.4), glow_p=0.5)
coat_dome(C1, rad_c1, 7.5, 50, eggs_at=(D(60), D(200)))
coat_dome(C2, rad_c2, 8.0, 60, eggs_at=(D(130), D(250), D(320)))
coat_dome(C3, rad_c3, 7.0, 55, eggs_at=(D(30), D(190)))
# the side cavern: egg walls all round (the Matron's brood), the middle kept clear
coat_dome(CS, rad_cs, 10.5, 120, n_lights=6, light_r=0.7)
for a in np.arange(0, 2 * math.pi, 2 * math.pi / 14):
    th = a + rng.uniform(-0.1, 0.1)
    if abs(((th - math.atan2(F_S1[-1][0].y - CS.y, F_S1[-1][0].x - CS.x)) + math.pi) % (2 * math.pi) - math.pi) < 0.6:
        continue                                         # (the way in)
    r = rad_cs(th) * 0.84
    e = Vector((CS.x + r * math.cos(th), CS.y + r * math.sin(th), CS.z))
    if not in_mouth(e, reach=6.0):
        egg_cluster(e, rng.integers(6, 10), spread=1.2)
# resin floor pools along the walls of the chambers
for c, rad in ((C1, rad_c1), (C2, rad_c2), (C3, rad_c3), (CS, rad_cs)):
    for _ in range(6):
        a = rng.uniform(0, 2 * math.pi); r = rad(a) * rng.uniform(0.72, 0.85)
        pools.append(blob(Vector((c.x + r * math.cos(a), c.y + r * math.sin(a), c.z + 0.04)), UP, rng.uniform(1.0, 2.0), flat=0.1))

# ----------------------------------------------------------------------- 5 the void: smooth, almost nothing in it
survey = []
VE = F_G4[-1][0]
for k in range(5):                                       # Kessler survey stakes at its threshold, tape between them
    a = math.atan2(VE.y - CV.y, VE.x - CV.x) + D(-40 + 20 * k)
    p = Vector((CV.x + rad_v(a) * 0.6 * math.cos(a), CV.y + rad_v(a) * 0.6 * math.sin(a), CV.z))
    survey.append(cylz(p.x, p.y, CV.z, CV.z + 1.1, 0.03, 6))
obj("UD_Void_SurveyStakes_NoCol", survey, "hazard", DECOR)
tri = [seg((150.6, -104.0, CV.z), (151.0, -104.2, CV.z + 1.7), 0.03), seg((151.4, -104.0, CV.z), (151.0, -104.2, CV.z + 1.7), 0.03),
       seg((151.0, -103.4, CV.z), (151.0, -104.2, CV.z + 1.7), 0.03), cbox(151.0, -104.2, CV.z + 1.85, 0.35, 0.3, 0.3)]
obj("UD_Void_DeadFloodlight", tri, "dark_metal", PROPS, rusty=True)
obj("UD_Void_Satchel", [cbox(158.0, -96.5, CV.z + 0.18, 0.55, 0.35, 0.35)], "olive", PROPS)
for k in range(3):
    a = D(90 + 120 * k)
    GLOW_LIGHTS.append((Vector((CV.x + 6.5 * math.cos(a), CV.y + 6.5 * math.sin(a), CV.z + 3.5)), 12.0))

# ----------------------------------------------------------------------- 6 THE NEST: "too organized"
pil, pil_resin, ridges, ribs, inlay, membrane = ([] for _ in range(6))
NEST_WAYS = [math.atan2(F_G5[-1][0].y - CN.y, F_G5[-1][0].x - CN.x), math.atan2(F_DEEP[0][0].y - CN.y, F_DEEP[0][0].x - CN.x)]


def clear_of_ways(a, half=D(16)):
    """Not in front of the Nest's way in or its sealed passage (a party walks in abreast)."""
    return all(abs((a - w + math.pi) % (2 * math.pi) - math.pi) > half for w in NEST_WAYS)
PILLAR_R, PILLAR_N = 11.5, 8
# eight pillars for line of sight round the floor (The Maw's roar: each hides a party twice before it shatters), turned
# so that none stands in front of the way in or the sealed passage
P0 = max((D(q) for q in range(0, 45)), key=lambda o: min(abs((o + 2 * math.pi * k / PILLAR_N - w + math.pi) % (2 * math.pi) - math.pi)
                                                         for k in range(PILLAR_N) for w in NEST_WAYS))
PILLARS = []
for k in range(PILLAR_N):
    a = 2 * math.pi * k / PILLAR_N + P0
    c = Vector((CN.x + PILLAR_R * math.cos(a), CN.y + PILLAR_R * math.sin(a), CN.z - 0.3))
    PILLARS.append(c)
    top = CN.z + NH * 0.66
    one, one_resin = [xform(lathe([(1.9, 0.0), (1.35, 1.2), (1.1, 3.5), (1.05, (top - c.z) * 0.6), (1.4, top - c.z - 1.0), (2.4, top - c.z + 1.5)], 12), Matrix.Translation(c))], []
    for q in range(5):
        z = c.z + rng.uniform(0.6, 7.0); b = rng.uniform(0, 2 * math.pi)
        n = Vector((math.cos(b), math.sin(b), 0))
        one_resin.append(blob(c + n * 1.1 + Vector((0, 0, z - c.z)), n, rng.uniform(0.5, 0.9)))
    pil.append(one); pil_resin.append(one_resin)
for k in range(24):                                      # radial ridges from the wall, regular as ribs
    a = 2 * math.pi * k / 24
    if not clear_of_ways(a):
        continue
    r0, r1 = 16.0, rad_n(a) * 1.01
    p0 = Vector((CN.x + r0 * math.cos(a), CN.y + r0 * math.sin(a), CN.z))
    p1 = Vector((CN.x + r1 * math.cos(a), CN.y + r1 * math.sin(a), CN.z))
    w = 0.35; tl = Vector((-math.sin(a), math.cos(a), 0)) * w
    hgt = 0.7 if k % 2 == 0 else 0.45
    ridges.append(([tuple(p0 - tl), tuple(p1 - tl), tuple(p1 + tl), tuple(p0 + tl),
                    tuple(p0 - tl * 0.4 + UP * hgt * 0.5), tuple(p1 - tl * 0.4 + UP * hgt * 1.4), tuple(p1 + tl * 0.4 + UP * hgt * 1.4), tuple(p0 + tl * 0.4 + UP * hgt * 0.5)],
                   [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]))
for k in range(48):                                      # a ring of eggs between the ridges, evenly spaced
    a = 2 * math.pi * (k + 0.5) / 48
    if not clear_of_ways(a):
        continue
    r = 17.2 + (0.6 if k % 2 else 0.0)
    e, M = egg(Vector((CN.x + r * math.cos(a), CN.y + r * math.sin(a), CN.z + 0.03)), 1.05, tilt=0.06)
    eggs.append(e)
    glow.append(xform(cylz(0.0, 0.0, 0.0, 0.03, 0.065, 6), M @ Matrix.Translation((0.32, 0, 0.47)) @ Matrix.Rotation(D(90), 4, "Y")))
for k in range(12):                                      # ribs of resin up the dome, meeting over the centre
    a = 2 * math.pi * k / 12 + D(15)
    pts = []
    for q in range(9):
        f = q / 8
        r = rad_n(a) * (1.0 - 0.95 * f)
        z = CN.z + 2.5 + (NH - 3.2) * math.sin(f * math.pi / 2)
        pts.append(Vector((CN.x + r * math.cos(a), CN.y + r * math.sin(a), z)))
    ribs += [seg(tuple(p0), tuple(p1), 0.32 - 0.02 * q, 6) for q, (p0, p1) in enumerate(zip(pts[:-1], pts[1:]))]
for k in range(12):                                      # inlaid lines on the floor, from the rim towards the centre
    a = 2 * math.pi * k / 12
    for q in range(4):
        r = 6.0 + 2.2 * q
        c = Vector((CN.x + r * math.cos(a), CN.y + r * math.sin(a), CN.z + 0.03))
        inlay.append(xform(rotz(box(-0.75, 0.75, -0.12, 0.12, 0.0, 0.03), a), Matrix.Translation(tuple(c))))
inlay.append(xform(ring(0, 0, 0.0, 0.03, 4.6, 4.9, 48), Matrix.Translation(tuple(CN + UP * 0.03))))
# the deeper passage at the back: sealed by a membrane of resin that still glows
pe, te = F_DEEP[-1][0], F_DEEP[-1][1]
for q in range(9):
    c = pe - te * 1.2 + F_DEEP[-1][2] * rng.uniform(-1.8, 1.8) + UP * rng.uniform(0.4, 3.6)
    membrane.append(blob(c, -te, rng.uniform(1.0, 1.7), flat=0.35))
    glow.append(blob(c - te * 0.4, -te, 0.12, flat=0.8))
membrane.append(xform(box(-0.3, 0.3, -2.6, 2.6, 0.0, 4.4), Matrix.Translation(tuple(pe - te * 1.0)) @ Matrix.Rotation(math.atan2(te.y, te.x), 4, "Z")))
for k, (one, one_resin) in enumerate(zip(pil, pil_resin), 1):
    obj(f"UD_Nest_Pillar_{k}", one, "rock", PROPS, dark_variant=True)
    obj(f"UD_Nest_Pillar_{k}_Resin_NoCol", one_resin, "olive", DECOR, dark_variant=True)
obj("UD_Nest_Ridges", ridges, "olive", PROPS, dark_variant=True)
obj("UD_Nest_Ribs_NoCol", ribs, "olive", DECOR, dark_variant=True)
obj("UD_Nest_FloorInlay_NoCol", inlay, "olive", DECOR)
obj("UD_Nest_DeepSeal", membrane, "olive", PROPS, dark_variant=True)
for k in range(8):
    a = 2 * math.pi * (k + 0.5) / 8
    GLOW_LIGHTS.append((Vector((CN.x + 16.5 * math.cos(a), CN.y + 16.5 * math.sin(a), CN.z + 2.2)), 30.0))
light("Light_UD_Glow_DeepSeal", tuple(pe - te * 3.0 + UP * 2.0), 26.0, (0.35, 0.95, 0.8))
for k, h in enumerate((9.0,)):
    light("Light_UD_Fill_Nest", tuple(CN + UP * h), 60.0, (0.45, 0.75, 0.7))
for k in range(PILLAR_N):
    a = 2 * math.pi * k / PILLAR_N
    light(f"Light_UD_Fill_NestRing_{k:02d}", tuple(CN + Vector((7.0 * math.cos(a), 7.0 * math.sin(a), 6.0))), 22.0, (0.4, 0.8, 0.72))
light("Light_UD_Fill_Matron", tuple(CS + UP * 7.0), 40.0, (0.45, 0.8, 0.7))

obj("UD_Resin", resin, "olive", PROPS, dark_variant=True)
obj("UD_Resin_Drips_NoCol", drips, "olive", DECOR, dark_variant=True)
obj("UD_Resin_FloorPools_NoCol", pools, "olive", DECOR, dark_variant=True)
obj("UD_EggClusters", eggs, "sand_ash", PROPS)
obj("UD_EggClusters_Mounds_NoCol", mounds, "olive", DECOR, dark_variant=True)
obj("UD_Biolum_Glow_NoCol", glow, "coolant", DECOR)
for k, (p, e) in enumerate(GLOW_LIGHTS, 1):
    light(f"Light_UD_Glow_{k:02d}", tuple(p), e, (0.33, 0.95, 0.8))

# ======================================================================= markers
def fl_(x, y, z):
    return Vector((x, y, floor_at(x, y, z)))


marker("DungeonEntrance", fl_(4.0, 0.0, E0), yaw=D(-90))
marker("DungeonExit", fl_(3.0, 3.6, E0), yaw=D(90))
marker("BossArena_Warden", fl_(WH.x, WH.y, ZA), size=3.0, radius=float(WH_HALF - 1.0), tile=WH_TILE, grid=WH_GRID)
marker("BossArena_Matron", fl_(CS.x, CS.y, CS.z), size=3.0, radius=float(rad_cs(0.0) * 0.8))
marker("BossArena_Maw", fl_(CN.x, CN.y, CN.z), size=4.0, radius=float(NR))
marker("DeeperPassage", fl_(pe.x - te.x * 3.0, pe.y - te.y * 3.0, CN.z), yaw=math.atan2(te.y, te.x) - math.pi / 2)
PACKS = [((62.0, -6.0, ZA), "matron"), ((68.0, -13.0, ZA), "matron"), (tuple(frame_at(F_G1, 12.0)[0]), "matron"),
         (tuple(C1), "matron"), (tuple(frame_at(F_G2, 12.0)[0]), "matron"), (tuple(C2), "matron"),
         (tuple(frame_at(F_G3, 14.0)[0]), "maw"), (tuple(C3), "maw"), (tuple(frame_at(F_G4, 6.0)[0]), "maw"), (tuple(frame_at(F_G5, 14.0)[0]), "maw")]
for k, (p, before) in enumerate(PACKS, 1):
    marker(f"TrashPack_{k}", fl_(*p), size=2.0, before=("warden" if k <= 2 else before))
# the seals that close behind a party in a boss fight (an empty's -y faces the way in), the corridor shutter
marker("ArenaDoor_Warden", fl_(55.5, WH.y + WH_HALF + 1.0, ZA), yaw=0.0, size=1.0, width=5.6, height=4.4)
for name, F, back in (("ArenaDoor_Matron", F_S1, 4.0), ("ArenaDoor_Maw", F_G5, 4.0)):
    fr = frame_at(F, F[-1][3] - back)
    marker(name, fl_(fr[0].x, fr[0].y, fr[0].z), yaw=math.atan2(fr[1].y, fr[1].x) - math.pi / 2, size=1.0, width=float(2.0 * fr[4] + 0.8), height=4.8)
marker("QuarantineShutter", fl_(77.8, -6.0, ZA), yaw=-math.pi / 2, size=1.0, width=6.2, height=4.6)
for k, (dx, dy) in enumerate(((-9.0, -9.0), (9.0, -9.0), (-9.0, 9.0), (9.0, 9.0)), 1):
    marker(f"WardenDock_{k}", (WH.x + dx, WH.y + dy, ZA + WH_H - 0.8), size=0.8)
# the Matron's egg sacs: a ring half-way to the wall, none in front of the way in
way_s = math.atan2(F_S1[-1][0].y - CS.y, F_S1[-1][0].x - CS.x)
for k in range(6):
    a = way_s + D(60) + D(48) * k
    marker(f"BroodSac_{k + 1}", fl_(CS.x + rad_cs(a) * 0.58 * math.cos(a), CS.y + rad_cs(a) * 0.58 * math.sin(a), CS.z), size=0.8)
LORE = [((2.6, -3.8, E0), "UD_HaleOrder"), ((53.0, 1.2, ZA), "UD_SampleLog"), ((66.3, -15.6, ZA), "UD_SurveyLog"),
        ((74.6, 4.0, ZA), "UD_HeadOffice"), ((C1.x - 4.0, C1.y + 5.0, C1.z), "UD_OkonkwoNotes"), ((158.0, -96.5, CV.z), "UD_OkonkwoLast")]
for k, (p, key) in enumerate(LORE, 1):
    marker(f"Lore_{k}", fl_(*p), size=0.6, lore_key=key)
CHESTS = [(68.6, 0.6, ZA), (CS.x + 7.5, CS.y - 6.0, CS.z), (CN.x - 15.5, CN.y + 7.0, CN.z)]
for k, p in enumerate(CHESTS, 1):
    marker(f"Chest_{k}", fl_(*p), size=0.8)

# ======================================================================= cameras for the renders
camera("Cam_UD_Entry", (15.5, 4.5, E0 + 3.2), (2.0, -1.5, E0 + 1.6), 16.0)
camera("Cam_UD_Mine", (frame_at(F_MINE, 4.0)[0] + UP * 2.4), tuple(frame_at(F_MINE, 26.0)[0] + UP * 1.2), 20.0)
camera("Cam_UD_Annex", (49.5, -5.0, ZA + 2.6), (78.0, -7.0, ZA + 1.2), 18.0)
camera("Cam_UD_AnnexLab", (67.0, -2.5, ZA + 2.7), (75.5, 3.5, ZA + 0.9), 14.0)
camera("Cam_UD_WardenHall", (55.5, -11.0, ZA + 4.0), (WH.x - 2.0, WH.y - 4.0, ZA + 0.5), 14.0)
camera("Cam_UD_Galleries", tuple(frame_at(F_G2, 2.0)[0] + UP * 2.4), tuple(frame_at(F_G2, 20.0)[0] + UP * 1.3), 18.0)
camera("Cam_UD_Chamber", tuple(C2 + Vector((-6.0, 6.0, 4.0))), tuple(C2 + Vector((3.0, -4.0, 0.8))), 16.0)
camera("Cam_UD_SideCavern", tuple(CS + (F_S1[-1][0] - CS).normalized() * 8.0 + UP * 3.5), tuple(CS + Vector((4.0, 2.0, 1.0))), 14.0)
camera("Cam_UD_Void", tuple(CV + (F_G4[-1][0] - CV).normalized() * 6.5 + UP * 2.2), tuple(CV + Vector((5.0, -3.0, 2.5))), 16.0)
camera("Cam_UD_Nest", tuple(F_G5[-1][0] + UP * 3.5), tuple(CN + Vector((6.0, 0.0, 2.0))), 14.0)
camera("Cam_UD_NestBack", tuple(CN + Vector((-6.0, 4.0, 4.0))), tuple(pe - te * 2.0 + UP * 1.5), 18.0)

finish()
fix_normals([n for n in NEW if n.startswith("UD_") and bpy.data.objects.get(n) and bpy.data.objects[n].type == "MESH"])
bpy.ops.wm.save_as_mainfile(filepath=OUT, relative_remap=True)
print("[underdeep] saved", OUT)
