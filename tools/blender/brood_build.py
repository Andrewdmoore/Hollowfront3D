## Hollowfront's Brood (hostile insectoid xeno-fauna) and two frontier wildlife creatures, built procedurally into
## assets/models/enemies/brood.blend: low-poly, flat-shaded, atlas tiles like the outpost (own small atlas,
## T_Brood_Atlas.png: dark ash-brown / black chitin, sickly green-yellow glow on eyes, joints and acid sacs).
## Each creature: one skinned mesh (every part rigidly bound to one bone: segmented chitin doesn't bend), a simple
## armature, and Idle / Walk / Run / Attack / Hit / Death on NLA tracks (exported as those animation names).
## Origin on the ground, facing +Y. Exported one .glb per creature; brood_lineup.png renders them against a 1.8 m figure.
## Run in a fresh Blender session (it starts from an empty file).
import bpy, bmesh, math, os, json, struct
import numpy as np
from mathutils import Vector, Matrix, Quaternion

D = math.radians
OUT = r"C:\Dev\hollowfront3d\assets\models\enemies"
REND = r"C:\Dev\hollowfront3d\assets\renders\brood_lineup.png"
FPS = 24
rng = np.random.default_rng(13)

bpy.ops.wm.read_homefile(use_empty=True)
sc = bpy.context.scene
sc.render.fps = FPS

# ======================================================================= atlas
TONES = [  # name, sRGB hex, emissive
    ("chitin", "3a2f29", False), ("chitin_dark", "1d1917", False), ("chitin_edge", "5c4b3f", False),
    ("underbelly", "6a5c4f", False), ("claw", "b49e78", False), ("membrane", "4b4a2f", False),
    ("glow", "c6ee4a", True), ("glow_dim", "8eac36", True), ("eye", "e9ff6c", True), ("acid", "a4e43c", True),
    ("egg", "c4bb8a", False), ("rock_hide", "706659", False), ("rock_hide_dark", "48423b", False),
    ("hide", "7b6a57", False), ("rust", "8c4b2b", False), ("rust_dark", "5b3423", False), ("metal_dark", "3b3d41", False),
    ("rust_glow", "ff6a2a", True), ("tusk", "d4c9ad", False), ("figure", "9aa3ad", False), ("label", "2b2e33", False),
]
TI = {n: i for i, (n, _, _) in enumerate(TONES)}
EMIT = {n for n, _, e in TONES if e}
TS, COLS = 32, 8
ROWS = (len(TONES) + COLS - 1) // COLS
W, H = TS * COLS, TS * ROWS
px = np.zeros((H, W, 4), dtype=np.float32)
for i, (n, hx, _) in enumerate(TONES):
    c = np.array([int(hx[k:k + 2], 16) / 255 for k in (0, 2, 4)])
    r, col = divmod(i, COLS)
    tile = np.tile(c, (TS, TS, 1)) * (1 + 0.04 * (rng.random((TS, TS, 1)) - 0.5))
    px[r * TS:(r + 1) * TS, col * TS:(col + 1) * TS, :3] = np.clip(tile, 0, 1)
    px[r * TS:(r + 1) * TS, col * TS:(col + 1) * TS, 3] = 1.0
img = bpy.data.images.new("T_Brood_Atlas", W, H, alpha=False)
img.pixels.foreach_set(px.ravel())
os.makedirs(OUT, exist_ok=True)
img.filepath_raw = os.path.join(OUT, "T_Brood_Atlas.png")
img.file_format = "PNG"
img.save()
img.filepath = os.path.join(OUT, "T_Brood_Atlas.png")      # made relative when the .blend is saved (end of script)
img.reload()


def tile_uv(tone):
    r, col = divmod(TI[tone], COLS)
    return ((col + 0.5) * TS / W, (r + 0.5) * TS / H)


def make_mat(name, emissive):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img; tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.72
    if emissive:
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.5
    return m


M_ATLAS, M_GLOW = make_mat("M_Brood_Atlas", False), make_mat("M_Brood_Glow", True)


# ======================================================================= primitives (verts, faces)
def ellip(c, r, seg=8, rings=5, rot=None):
    v = [(0, 0, 1)]
    for i in range(1, rings):
        ph = math.pi * i / rings
        v += [(math.sin(ph) * math.cos(2 * math.pi * k / seg), math.sin(ph) * math.sin(2 * math.pi * k / seg), math.cos(ph)) for k in range(seg)]
    v.append((0, 0, -1))
    f = [(0, 1 + k, 1 + (k + 1) % seg) for k in range(seg)]
    for i in range(rings - 2):
        a = 1 + i * seg
        f += [(a + k, a + seg + k, a + seg + (k + 1) % seg, a + (k + 1) % seg) for k in range(seg)]
    last = len(v) - 1; a = 1 + (rings - 2) * seg
    f += [(a + k, last, a + (k + 1) % seg) for k in range(seg)]
    M = rot if rot is not None else Matrix.Identity(3)
    return [tuple(Vector(c) + M @ Vector((x * r[0], y * r[1], z * r[2]))) for x, y, z in v], f


def tube(p0, p1, r0, r1, n=5, tip=False):
    """Tapered prism from p0 to p1 (radius r0 -> r1), or a cone if tip."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0).normalized()
    a = d.orthogonal().normalized(); b = d.cross(a)
    v = [tuple(p0 + (a * math.cos(2 * math.pi * k / n) + b * math.sin(2 * math.pi * k / n)) * r0) for k in range(n)]
    if tip:
        v.append(tuple(p1))
        f = [tuple(reversed(range(n)))] + [(k, (k + 1) % n, n) for k in range(n)]
    else:
        v += [tuple(p1 + (a * math.cos(2 * math.pi * k / n) + b * math.sin(2 * math.pi * k / n)) * r1) for k in range(n)]
        f = [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(k, (k + 1) % n, n + (k + 1) % n, n + k) for k in range(n)]
    return v, f


def chain(pts, r0, r1, n=5, tip=True):
    """A tapering limb through several points (one closed piece per segment)."""
    out = []
    rs = np.linspace(r0, r1, len(pts))
    for i in range(len(pts) - 1):
        last = i == len(pts) - 2
        out.append(tube(pts[i], pts[i + 1], rs[i], rs[i + 1] if not (last and tip) else 0.0, n, tip=(last and tip)))
    return out


def box(c, s, rot=None):
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    v = [(x, y, z) for z in (-hz, hz) for y in (-hy, hy) for x in (-hx, hx)]
    f = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    M = rot if rot is not None else Matrix.Identity(3)
    return [tuple(Vector(c) + M @ Vector(p)) for p in v], f


def Rx(a): return Matrix.Rotation(a, 3, "X")
def Ry(a): return Matrix.Rotation(a, 3, "Y")
def Rz(a): return Matrix.Rotation(a, 3, "Z")
def mirror(p): return (-p[0], p[1], p[2])


# ======================================================================= creature container
class Creature:
    def __init__(self, name, height, gait="insect", walk=24, run=16):
        self.name, self.height, self.gait = name, height, gait
        self.walk_frames, self.run_frames = walk, run
        self.bones, self.parts, self.legs = [], [], []
        self.attack = None
        self.extra_idle = None

    def bone(self, name, head, tail, parent=None):
        self.bones.append((name, Vector(head), Vector(tail), parent))
        return name

    def add(self, bone, part, tone):
        if isinstance(part, list):
            for p in part:
                self.parts.append((bone, p, tone))
        else:
            self.parts.append((bone, part, tone))

    def leg(self, parent, side, idx, pts, r, tone="chitin", low_tone="chitin_dark", glow=True, prefix="Leg", n=5):
        """Two-bone leg: pts = [hip, knee, foot] (or hip, knee, ankle, foot: the last two share the lower bone)."""
        s = "R" if side > 0 else "L"
        up = self.bone(f"{prefix}{s}{idx}_Up", pts[0], pts[1], parent)
        lo = self.bone(f"{prefix}{s}{idx}_Low", pts[1], pts[-1], up)
        self.add(up, tube(pts[0], pts[1], r, r * 0.75, n), tone)
        self.add(lo, chain(pts[1:], r * 0.7, r * 0.12, n), low_tone)
        if glow:
            self.add(up, ellip(pts[1], (r * 0.8,) * 3, 6, 3), "glow_dim")
        dh = Vector(pts[1]) - Vector(pts[0]); dh.z = 0
        self.legs.append(dict(up=up, low=lo, side=side, idx=idx, dir=dh.normalized() if dh.length > 1e-6 else Vector((side, 0, 0))))

    def legs_pair(self, parent, idx, hip, knee, foot, r, **kw):
        self.leg(parent, 1, idx, [hip, knee, foot], r, **kw)
        self.leg(parent, -1, idx, [mirror(hip), mirror(knee), mirror(foot)], r, **kw)


# ======================================================================= the creatures
CREATURES = []


def plated(cr, bone, centres, radii, tone_a="chitin", tone_b="chitin_edge", seg=8, plate=True):
    """A segmented body: an ellipsoid per segment, alternating plate tones, a dorsal plate on top of each."""
    for k, (c, r) in enumerate(zip(centres, radii)):
        cr.add(bone, ellip(c, r, seg, 5), tone_a if k % 2 == 0 else "chitin_dark")
        if plate:
            cr.add(bone, ellip((c[0], c[1], c[2] + r[2] * 0.55), (r[0] * 0.92, r[1] * 0.8, r[2] * 0.5), seg, 4), tone_b)


def eyes(cr, bone, centre, spread, n=2, r=0.03, tone="eye"):
    for k in range(n):
        side = 1 if k % 2 == 0 else -1
        row = k // 2
        cr.add(bone, ellip((centre[0] + side * spread * (1 + 0.35 * row), centre[1] - row * spread * 0.6, centre[2] + row * spread * 0.45), (r, r, r), 6, 3), tone)


# ---- (1) Skitter: ~0.6 m, fast six-legged swarmer
def build_skitter():
    c = Creature("Skitter", 0.6, walk=16, run=10)
    c.bone("Root", (0, 0, 0), (0, 0.25, 0))
    body = c.bone("Body", (0, -0.08, 0.36), (0, 0.2, 0.37), "Root")
    abd = c.bone("Abdomen", (0, -0.1, 0.36), (0, -0.62, 0.32), body)
    head = c.bone("Head", (0, 0.22, 0.38), (0, 0.42, 0.4), body)
    c.add(body, ellip((0, 0.05, 0.37), (0.15, 0.2, 0.11), 8, 5), "chitin")
    c.add(body, ellip((0, 0.05, 0.43), (0.13, 0.17, 0.06), 8, 4), "chitin_edge")
    plated(c, abd, [(0, -0.22, 0.37), (0, -0.4, 0.36), (0, -0.55, 0.33)], [(0.17, 0.12, 0.12), (0.15, 0.11, 0.11), (0.1, 0.09, 0.08)])
    c.add(abd, ellip((0, -0.38, 0.45), (0.05, 0.12, 0.03), 6, 3), "glow_dim")
    c.add(head, ellip((0, 0.3, 0.39), (0.11, 0.1, 0.08), 8, 4), "chitin_dark")
    eyes(c, head, (0, 0.37, 0.42), 0.045, n=4, r=0.018)
    for s in (1, -1):
        mb = c.bone(f"Mandible{'R' if s > 0 else 'L'}", (s * 0.05, 0.36, 0.35), (s * 0.03, 0.46, 0.34), head)
        c.add(mb, tube((s * 0.05, 0.36, 0.35), (s * 0.015, 0.47, 0.33), 0.018, 0, 4, tip=True), "claw")
        c.add(head, chain([(s * 0.04, 0.38, 0.45), (s * 0.12, 0.52, 0.58), (s * 0.18, 0.6, 0.6)], 0.008, 0.004, 4), "chitin_dark")
    for i, (y, ky, fy) in enumerate(((0.16, 0.24, 0.36), (0.05, 0.06, 0.04), (-0.07, -0.12, -0.3))):
        c.legs_pair(body, i, (0.12, y, 0.35), (0.38, ky, 0.55), (0.55, fy, 0.0), 0.028)
    c.attack = dict(kind="lunge", reach=0.25, bones={"Head": D(-25)}, snap=["MandibleR", "MandibleL"])
    return c


# ---- (2) Mite Cluster: ~0.3 m, a writhing clump of tiny mites (one enemy)
def build_mites():
    c = Creature("MiteCluster", 0.3, walk=12, run=8)
    c.bone("Root", (0, 0, 0), (0, 0.15, 0))
    spots = [(0.0, 0.05, 0.07, 0), (0.15, -0.06, 0.07, 30), (-0.14, -0.04, 0.07, -25), (0.05, -0.17, 0.07, 170),
             (-0.06, 0.18, 0.07, 10), (0.03, -0.03, 0.23, 15), (-0.06, -0.1, 0.21, -40)]
    for k, (x, y, z, yaw) in enumerate(spots):
        R = Rz(D(yaw))
        o = Vector((x, y, z))
        b = c.bone(f"Mite{k}", o + R @ Vector((0, -0.05, 0)), o + R @ Vector((0, 0.07, 0)), "Root")
        c.add(b, ellip(o, (0.055, 0.075, 0.045), 7, 4, R), "chitin" if k % 2 else "chitin_dark")
        c.add(b, ellip(o + R @ Vector((0, -0.02, 0.035)), (0.035, 0.04, 0.015), 6, 3, R), "glow_dim")
        c.add(b, ellip(o + R @ Vector((0, 0.075, 0.0)), (0.03, 0.03, 0.025), 6, 3, R), "chitin_dark")
        c.add(b, ellip(o + R @ Vector((0.014, 0.095, 0.01)), (0.008,) * 3, 5, 3, R), "eye")
        c.add(b, ellip(o + R @ Vector((-0.014, 0.095, 0.01)), (0.008,) * 3, 5, 3, R), "eye")
        for i, ly in enumerate((0.04, 0.0, -0.04)):
            for s in (1, -1):
                hip = o + R @ Vector((s * 0.04, ly, -0.005))
                knee = o + R @ Vector((s * 0.09, ly + 0.01 * (1 - i), 0.03))
                foot = Vector(o + R @ Vector((s * 0.12, ly * 1.6, 0)))
                foot.z = max(0.0, z - 0.07)
                c.leg(b, s, i, [tuple(hip), tuple(knee), tuple(foot)], 0.008, glow=False, prefix=f"M{k}Leg", n=4)
    c.attack = dict(kind="hop")
    return c


# ---- (3) Spitter: ~1.4 m, bloated acid sac on its back, raised spitting head
def build_spitter():
    c = Creature("Spitter", 1.4, walk=24, run=16)
    c.bone("Root", (0, 0, 0), (0, 0.4, 0))
    body = c.bone("Body", (0, -0.15, 0.55), (0, 0.25, 0.6), "Root")
    sac = c.bone("Sac", (0, -0.35, 0.9), (0, -0.35, 1.25), body)
    neck = c.bone("Neck", (0, 0.25, 0.65), (0, 0.5, 1.05), body)
    head = c.bone("Head", (0, 0.5, 1.05), (0, 0.78, 1.18), neck)
    c.add(body, ellip((0, 0.05, 0.58), (0.3, 0.42, 0.22), 9, 5), "chitin")
    c.add(body, ellip((0, -0.45, 0.55), (0.28, 0.3, 0.2), 9, 5), "chitin_dark")
    c.add(sac, ellip((0, -0.35, 0.98), (0.42, 0.52, 0.38), 10, 6), "acid")
    for k, y in enumerate((-0.7, -0.45, -0.2, 0.05)):                         # chitin straps over the sac
        c.add(sac, ellip((0, y * 0.9 - 0.02, 1.0 + 0.1 * math.cos(y * 3)), (0.44, 0.06, 0.39 * (1 - 0.35 * abs(y + 0.35))), 10, 4), "chitin_edge")
    c.add(sac, ellip((0, -0.35, 1.36), (0.12, 0.35, 0.05), 6, 3), "chitin_dark")
    c.add(neck, chain([(0, 0.25, 0.65), (0, 0.38, 0.86), (0, 0.5, 1.05)], 0.13, 0.09, 7, tip=False), "chitin_edge")
    c.add(head, ellip((0, 0.62, 1.12), (0.16, 0.2, 0.13), 8, 5), "chitin")
    c.add(head, tube((0, 0.72, 1.08), (0, 0.9, 1.02), 0.07, 0.05, 7), "chitin_dark")          # spitting proboscis
    c.add(head, ellip((0, 0.91, 1.02), (0.05, 0.02, 0.04), 6, 3), "acid")
    eyes(c, head, (0, 0.72, 1.2), 0.07, n=4, r=0.028)
    for s in (1, -1):
        c.add(head, chain([(s * 0.08, 0.6, 1.22), (s * 0.18, 0.55, 1.36), (s * 0.24, 0.42, 1.4)], 0.03, 0.01, 4), "chitin_dark")
    for i, (y, ky, fy) in enumerate(((0.25, 0.4, 0.62), (0.0, 0.0, 0.0), (-0.3, -0.45, -0.75))):
        c.legs_pair(body, i, (0.25, y, 0.5), (0.7, ky, 0.85), (0.95, fy, 0.0), 0.05)
    c.attack = dict(kind="spit")
    c.extra_idle = dict(pulse="Sac")
    return c


# ---- (4) Lurker: ~1.2 m, low flat burrower with big digging claws
def build_lurker():
    c = Creature("Lurker", 1.2, walk=24, run=16)
    c.bone("Root", (0, 0, 0), (0, 0.4, 0))
    body = c.bone("Body", (0, -0.5, 0.32), (0, 0.4, 0.34), "Root")
    head = c.bone("Head", (0, 0.45, 0.3), (0, 0.8, 0.28), body)
    for k, y in enumerate((0.25, -0.05, -0.35, -0.62, -0.85)):
        w = 0.62 - 0.08 * max(0, k - 1)
        c.add(body, ellip((0, y, 0.3), (w, 0.2, 0.14), 10, 4), "chitin_dark" if k % 2 else "chitin")
        c.add(body, ellip((0, y - 0.05, 0.4), (w * 0.95, 0.18, 0.05), 10, 3), "chitin_edge")
    c.add(head, ellip((0, 0.65, 0.26), (0.45, 0.28, 0.1), 10, 4), "chitin_edge")             # shovel plate
    c.add(head, ellip((0, 0.6, 0.2), (0.28, 0.22, 0.1), 8, 4), "chitin_dark")
    eyes(c, head, (0, 0.62, 0.33), 0.12, n=6, r=0.025)
    c.add(head, box((0, 0.88, 0.2), (0.6, 0.06, 0.04)), "claw")                               # digging lip
    for s in (1, -1):
        S = "R" if s > 0 else "L"
        arm = c.bone(f"Claw{S}_Up", (s * 0.42, 0.35, 0.36), (s * 0.78, 0.55, 1.12), body)
        blade = c.bone(f"Claw{S}_Blade", (s * 0.78, 0.55, 1.12), (s * 0.7, 1.05, 0.25), arm)
        c.add(arm, tube((s * 0.42, 0.35, 0.36), (s * 0.78, 0.55, 1.12), 0.1, 0.08, 6), "chitin")
        c.add(arm, ellip((s * 0.78, 0.55, 1.12), (0.09,) * 3, 6, 3), "glow_dim")
        c.add(blade, tube((s * 0.78, 0.55, 1.12), (s * 0.74, 0.8, 0.6), 0.09, 0.07, 6), "chitin_dark")
        for k, dx in enumerate((-0.09, 0.0, 0.09)):                                            # three digging talons
            c.add(blade, tube((s * 0.74 + dx, 0.8, 0.6), (s * 0.7 + dx * 1.6, 1.08, 0.18), 0.05, 0, 4, tip=True), "claw")
    for i, (y, fy) in enumerate(((-0.25, -0.2), (-0.7, -0.85))):
        c.legs_pair(body, i, (0.45, y, 0.28), (0.85, y - 0.05, 0.45), (1.05, fy, 0.0), 0.06)
    c.attack = dict(kind="rake", claws=[("ClawR_Up", "ClawR_Blade", 1), ("ClawL_Up", "ClawL_Blade", -1)], reach=0.2)
    return c


# ---- (5) Carapace: ~2.2 m, heavily armoured shell-backed wall
def build_carapace():
    c = Creature("Carapace", 2.2, walk=32, run=22)
    c.bone("Root", (0, 0, 0), (0, 0.6, 0))
    body = c.bone("Body", (0, -0.8, 0.9), (0, 0.9, 0.9), "Root")
    head = c.bone("Head", (0, 0.9, 0.7), (0, 1.5, 0.6), body)
    c.add(body, ellip((0, 0.0, 0.8), (0.9, 1.3, 0.55), 10, 5), "underbelly")
    # the shell: overlapping domed plates front to back, a ridge of spikes, glowing vents along the rim
    for k, (y, sx, sz) in enumerate(((0.9, 0.95, 0.75), (0.45, 1.15, 1.05), (-0.05, 1.22, 1.2), (-0.55, 1.15, 1.08), (-1.0, 0.95, 0.8))):
        sz *= 0.86
        c.add(body, ellip((0, y, 1.12), (sx, 0.42, sz), 12, 5), "chitin" if k % 2 == 0 else "chitin_dark")
        c.add(body, ellip((0, y - 0.18, 1.12), (sx * 1.02, 0.12, sz * 1.02), 12, 4), "chitin_edge")
        c.add(body, tube((0, y, 1.12 + sz * 0.95), (0, y - 0.15, 1.12 + sz * 0.95 + 0.14 + 0.03 * k), 0.08, 0, 5, tip=True), "claw")
        for s in (1, -1):
            c.add(body, ellip((s * sx * 0.98, y, 0.62), (0.05, 0.12, 0.05), 6, 3), "glow_dim")
    c.add(head, ellip((0, 1.2, 0.62), (0.45, 0.4, 0.35), 9, 5), "chitin_dark")
    c.add(head, ellip((0, 1.3, 0.9), (0.6, 0.35, 0.14), 10, 4), "chitin_edge")                # brow plate
    for s in (1, -1):
        c.add(head, chain([(s * 0.3, 1.45, 0.95), (s * 0.55, 1.8, 1.05), (s * 0.6, 2.05, 0.9)], 0.1, 0.02, 6), "claw")  # horns
    eyes(c, head, (0, 1.55, 0.72), 0.12, n=4, r=0.04)
    for i, (y, fy) in enumerate(((0.7, 0.95), (0.0, 0.0), (-0.7, -0.95))):
        c.legs_pair(body, i, (0.75, y, 0.6), (1.35, y, 0.85), (1.5, fy, 0.0), 0.16, glow=True)
    c.attack = dict(kind="bash")
    return c


# ---- (6) Ravager: ~2.5 m, lean charging predator with scythe forelimbs
def build_ravager():
    c = Creature("Ravager", 2.5, walk=24, run=14)
    c.bone("Root", (0, 0, 0), (0, 0.6, 0))
    body = c.bone("Body", (0, -0.4, 1.15), (0, 0.4, 1.45), "Root")
    abd = c.bone("Abdomen", (0, -0.4, 1.15), (0, -1.6, 0.85), body)
    chest = c.bone("Chest", (0, 0.4, 1.45), (0, 0.75, 2.0), body)
    head = c.bone("Head", (0, 0.75, 2.0), (0, 1.15, 2.15), chest)
    plated(c, abd, [(0, -0.6, 1.1), (0, -0.95, 1.0), (0, -1.3, 0.9), (0, -1.6, 0.78)],
           [(0.28, 0.22, 0.2), (0.25, 0.2, 0.18), (0.2, 0.18, 0.15), (0.13, 0.14, 0.1)])
    c.add(body, ellip((0, 0.0, 1.3), (0.24, 0.42, 0.2), 8, 5), "chitin")
    c.add(chest, chain([(0, 0.4, 1.45), (0, 0.6, 1.75), (0, 0.75, 2.0)], 0.2, 0.14, 7, tip=False), "chitin_dark")
    c.add(chest, ellip((0, 0.62, 1.8), (0.22, 0.12, 0.3), 8, 4), "chitin_edge")
    c.add(head, ellip((0, 0.95, 2.08), (0.16, 0.28, 0.13), 8, 5), "chitin_dark")
    c.add(head, tube((0, 0.9, 2.18), (0, 0.55, 2.45), 0.08, 0, 5, tip=True), "chitin_edge")    # swept crest
    eyes(c, head, (0, 1.12, 2.12), 0.06, n=2, r=0.035)
    for s in (1, -1):
        S = "R" if s > 0 else "L"
        up = c.bone(f"Scythe{S}_Up", (s * 0.2, 0.62, 1.8), (s * 0.45, 1.05, 2.3), chest)
        bl = c.bone(f"Scythe{S}_Blade", (s * 0.45, 1.05, 2.3), (s * 0.5, 1.35, 1.2), up)
        c.add(up, tube((s * 0.2, 0.62, 1.8), (s * 0.45, 1.05, 2.3), 0.09, 0.07, 6), "chitin")
        c.add(up, ellip((s * 0.45, 1.05, 2.3), (0.08,) * 3, 6, 3), "glow")
        c.add(bl, chain([(s * 0.45, 1.05, 2.3), (s * 0.5, 1.4, 1.95), (s * 0.5, 1.45, 1.5), (s * 0.48, 1.3, 1.15)], 0.07, 0.01, 4), "claw")
        c.add(bl, tube((s * 0.5, 1.38, 1.9), (s * 0.5, 1.2, 1.55), 0.035, 0, 4, tip=True), "claw")
    for i, (y, ky, fy) in enumerate(((0.05, 0.2, 0.55), (-0.45, -0.6, -1.05))):
        c.legs_pair(body, i, (0.2, y, 1.15), (0.85, ky, 1.55), (1.0, fy, 0.0), 0.07)
    c.attack = dict(kind="scythe", arms=[("ScytheR_Up", "ScytheR_Blade"), ("ScytheL_Up", "ScytheL_Blade")])
    return c


# ---- (7) The Maw: boss ~5 m, armoured ambush predator with an enormous jaw
def build_maw():
    c = Creature("Maw", 5.0, walk=40, run=28)
    c.bone("Root", (0, 0, 0), (0, 1.0, 0))
    body = c.bone("Body", (0, -2.5, 2.2), (0, 1.0, 2.6), "Root")
    head = c.bone("Head", (0, 1.0, 2.6), (0, 3.6, 3.0), body)
    jaw = c.bone("Jaw", (0, 1.3, 1.9), (0, 3.6, 1.2), head)
    plated(c, body, [(0, 0.2, 2.4), (0, -1.0, 2.3), (0, -2.1, 2.1), (0, -3.0, 1.8), (0, -3.7, 1.5)],
           [(1.6, 0.8, 1.2), (1.5, 0.75, 1.15), (1.3, 0.7, 1.0), (1.0, 0.6, 0.8), (0.65, 0.5, 0.55)], seg=10)
    for y in (0.2, -1.0, -2.1):
        for s in (1, -1):
            c.add(body, tube((s * 0.7, y, 3.4), (s * 0.95, y - 0.4, 4.3), 0.2, 0, 5, tip=True), "claw")
    # head: armoured skull, brow crests up to ~5 m, a ring of small eyes, a glowing throat
    c.add(head, ellip((0, 2.0, 3.0), (1.55, 1.6, 0.95), 12, 5), "chitin")
    c.add(head, ellip((0, 2.2, 3.55), (1.45, 1.4, 0.45), 12, 4), "chitin_edge")
    for s in (1, -1):
        c.add(head, chain([(s * 0.9, 1.6, 3.8), (s * 1.3, 1.0, 4.6), (s * 1.35, 0.4, 5.0)], 0.3, 0.05, 6), "chitin_dark")
    c.add(head, tube((0, 2.6, 3.9), (0, 1.6, 4.85), 0.35, 0, 6, tip=True), "chitin_dark")
    for k in range(6):
        a = D(-50 + 20 * k)
        c.add(head, ellip((1.25 * math.sin(a), 2.0 + 1.4 * math.cos(a), 3.25), (0.08,) * 3, 6, 3), "eye")
    c.add(head, ellip((0, 2.6, 2.25), (1.2, 1.1, 0.35), 10, 4), "membrane")                       # palate
    c.add(head, ellip((0, 2.4, 2.1), (0.7, 0.6, 0.25), 8, 4), "glow")                             # throat glow
    for k in range(9):                                                                             # upper teeth
        t = k / 8
        x = math.sin((t - 0.5) * math.pi) * 1.35; y = 2.0 + 1.5 * math.cos((t - 0.5) * math.pi)
        c.add(head, tube((x, y, 2.35), (x * 0.95, y * 0.98, 1.65), 0.12, 0, 4, tip=True), "tusk")
    c.add(jaw, ellip((0, 2.4, 1.55), (1.4, 1.5, 0.45), 12, 5), "chitin_dark")
    c.add(jaw, ellip((0, 2.4, 1.35), (1.3, 1.4, 0.35), 12, 4), "chitin_edge")
    for k in range(9):
        t = k / 8
        x = math.sin((t - 0.5) * math.pi) * 1.25; y = 2.2 + 1.35 * math.cos((t - 0.5) * math.pi)
        c.add(jaw, tube((x, y, 1.75), (x * 0.95, y * 0.98, 2.35), 0.11, 0, 4, tip=True), "tusk")
    for i, (y, fy) in enumerate(((0.3, 0.6), (-1.3, -1.3), (-2.8, -3.2))):
        c.legs_pair(body, i, (1.3, y, 1.9), (2.6, y, 2.6), (3.0, fy, 0.0), 0.32)
    c.attack = dict(kind="maw")
    return c


# ---- (8) Brood Matron: boss ~6 m, bloated hive-mother with egg sacs
def build_matron():
    c = Creature("BroodMatron", 6.0, walk=48, run=32)
    c.bone("Root", (0, 0, 0), (0, 1.0, 0))
    body = c.bone("Body", (0, -0.5, 2.0), (0, 1.5, 2.3), "Root")
    abd = c.bone("Abdomen", (0, -0.6, 2.4), (0, -4.0, 3.6), body)
    head = c.bone("Head", (0, 1.5, 2.4), (0, 2.6, 2.6), body)
    c.add(body, ellip((0, 0.5, 2.2), (0.9, 1.2, 0.7), 10, 5), "chitin")
    c.add(body, ellip((0, 0.6, 2.75), (0.8, 1.0, 0.25), 10, 4), "chitin_edge")
    # the bloated abdomen: membrane with chitin bands over the top, up to ~6 m
    c.add(abd, ellip((0, -2.6, 3.4), (2.3, 2.8, 2.5), 14, 7), "membrane")
    for k, y in enumerate((-0.6, -1.5, -2.5, -3.5, -4.4)):
        rr = 2.5 * math.sqrt(max(0.05, 1 - ((y + 2.6) / 2.9) ** 2))
        c.add(abd, ellip((0, y, 3.45), (rr * 0.93, 0.3, rr * 1.0), 14, 4), "chitin" if k % 2 == 0 else "chitin_dark")
    c.add(abd, ellip((0, -2.6, 5.85), (0.5, 1.6, 0.15), 8, 3), "glow_dim")
    eggs = []
    for s in (1, -1):
        sb = c.bone(f"EggSac{'R' if s > 0 else 'L'}", (s * 1.9, -2.0, 2.4), (s * 2.3, -2.6, 1.3), abd)
        for k in range(9):
            y = -1.3 - 0.35 * k + rng.uniform(-0.1, 0.1)
            z = 1.6 + 0.9 * math.sin(k * 1.7) * 0.4 + rng.uniform(-0.2, 0.2)
            x = s * (2.1 + 0.15 * math.cos(k))
            sz = rng.uniform(0.28, 0.4)
            c.add(sb, ellip((x, y, z), (sz, sz * 0.9, sz * 1.25), 8, 5), "egg")
            c.add(sb, ellip((x + s * sz * 0.85, y, z), (sz * 0.25,) * 3, 6, 3), "glow")
        c.add(sb, ellip((s * 2.0, -2.5, 1.9), (0.5, 1.8, 0.7), 10, 4), "membrane")
    c.add(head, ellip((0, 1.9, 2.5), (0.5, 0.55, 0.45), 9, 5), "chitin_dark")
    c.add(head, ellip((0, 1.95, 2.95), (0.6, 0.4, 0.2), 9, 4), "chitin_edge")
    eyes(c, head, (0, 2.35, 2.6), 0.14, n=6, r=0.06)
    for s in (1, -1):                                                                             # crown spines
        c.add(head, chain([(s * 0.3, 1.8, 3.0), (s * 0.7, 1.4, 3.8), (s * 0.85, 1.0, 4.2)], 0.12, 0.02, 5), "claw")
        S = "R" if s > 0 else "L"
        up = c.bone(f"Arm{S}_Up", (s * 0.6, 1.4, 2.1), (s * 1.2, 2.3, 2.8), body)
        cl = c.bone(f"Arm{S}_Claw", (s * 1.2, 2.3, 2.8), (s * 1.0, 3.1, 1.4), up)
        c.add(up, tube((s * 0.6, 1.4, 2.1), (s * 1.2, 2.3, 2.8), 0.16, 0.12, 6), "chitin")
        c.add(up, ellip((s * 1.2, 2.3, 2.8), (0.14,) * 3, 6, 3), "glow")
        c.add(cl, chain([(s * 1.2, 2.3, 2.8), (s * 1.15, 2.9, 2.3), (s * 1.0, 3.1, 1.4)], 0.12, 0.02, 5), "claw")
    for i, (y, ky, fy) in enumerate(((0.9, 1.4, 2.3), (0.1, 0.1, 0.0), (-0.7, -1.2, -2.0))):
        c.legs_pair(body, i, (0.8, y, 1.9), (2.6, ky, 3.3), (3.6, fy, 0.0), 0.2)
    c.attack = dict(kind="matron")
    c.extra_idle = dict(pulse="Abdomen", sway=["EggSacR", "EggSacL"])
    return c


# ---- (9) Ashback: ~3.5 m, mutated native beast with a rocky hide (wildlife: four legs, hunched)
def build_ashback():
    c = Creature("Ashback", 3.5, gait="quad", walk=36, run=22)
    c.bone("Root", (0, 0, 0), (0, 1.0, 0))
    body = c.bone("Body", (0, -1.6, 2.0), (0, 1.2, 2.5), "Root")
    head = c.bone("Head", (0, 1.4, 2.2), (0, 2.6, 1.4), body)
    tail = c.bone("Tail", (0, -2.2, 1.9), (0, -3.6, 1.0), body)
    c.add(body, ellip((0, 0.6, 2.35), (1.15, 1.2, 1.05), 10, 5), "hide")                         # shoulders
    c.add(body, ellip((0, -1.2, 2.0), (0.95, 1.4, 0.85), 10, 5), "hide")
    for k in range(16):                                                                           # rocky plates
        y = rng.uniform(-2.2, 1.4); x = rng.uniform(-0.7, 0.7)
        top = 2.35 + 1.05 * math.sqrt(max(0, 1 - ((y - 0.6) / 1.4) ** 2)) if y > -0.4 else 2.0 + 0.85 * math.sqrt(max(0, 1 - ((y + 1.2) / 1.5) ** 2))
        s_ = rng.uniform(0.3, 0.55)
        c.add(body, ellip((x, y, top - 0.1), (s_, s_ * 1.1, s_ * 0.7), 6, 3, Rz(rng.uniform(0, 3))), "rock_hide" if k % 3 else "rock_hide_dark")
    for k, y in enumerate((0.9, 0.4, -0.2, -0.8)):
        c.add(body, tube((0, y, 3.1 - 0.15 * k), (0, y - 0.3, 3.5 - 0.25 * k), 0.22, 0, 5, tip=True), "rock_hide_dark")
    c.add(head, ellip((0, 2.0, 1.85), (0.6, 0.75, 0.55), 9, 5), "hide")
    c.add(head, ellip((0, 1.9, 2.3), (0.65, 0.6, 0.25), 8, 4), "rock_hide")
    for s in (1, -1):
        c.add(head, chain([(s * 0.35, 2.4, 1.5), (s * 0.75, 2.7, 1.55), (s * 0.85, 2.9, 2.0)], 0.13, 0.02, 5), "tusk")
        c.add(head, ellip((s * 0.4, 2.45, 2.0), (0.06,) * 3, 6, 3), "rust_glow")
    c.add(tail, chain([(0, -2.2, 1.9), (0, -2.9, 1.5), (0, -3.6, 1.0)], 0.35, 0.08, 6), "hide")
    for i, (y, kn) in enumerate(((0.8, 0.15), (-1.6, -0.2))):
        for s in (1, -1):
            c.leg(body, s, i, [(s * 0.85, y, 1.9), (s * 0.95, y + kn, 0.95), (s * 0.95, y - 0.05, 0.0)], 0.3, tone="hide",
                  low_tone="rock_hide_dark", glow=False, n=6)
    c.attack = dict(kind="headbutt")
    return c


# ---- (10) Rust Widow: ~2.5 m, spider-like with a rusted metallic hide (wildlife)
def build_widow():
    c = Creature("RustWidow", 2.5, walk=28, run=16)
    c.bone("Root", (0, 0, 0), (0, 0.6, 0))
    body = c.bone("Body", (0, -0.3, 1.3), (0, 0.5, 1.35), "Root")
    abd = c.bone("Abdomen", (0, -0.3, 1.35), (0, -1.6, 1.6), body)
    c.add(body, ellip((0, 0.15, 1.3), (0.45, 0.5, 0.28), 10, 5), "rust")
    c.add(body, ellip((0, 0.15, 1.5), (0.35, 0.38, 0.08), 8, 3), "metal_dark")
    c.add(abd, ellip((0, -0.95, 1.55), (0.7, 0.85, 0.6), 12, 6), "rust_dark")
    for k, (y, z) in enumerate(((-0.6, 1.95), (-0.95, 2.05), (-1.3, 1.9))):
        c.add(abd, ellip((0, y, z), (0.5, 0.15, 0.12), 10, 3), "rust")
    for k in range(14):                                                                           # rivets / corroded studs
        a = rng.uniform(0, 2 * math.pi); h = rng.uniform(-0.4, 0.9)
        c.add(abd, ellip((0.68 * math.cos(a) * math.sqrt(1 - h * h * 0.6), -0.95 + 0.8 * math.sin(a) * 0.9, 1.55 + 0.55 * h), (0.04,) * 3, 5, 3), "metal_dark")
    eyes(c, body, (0, 0.62, 1.42), 0.07, n=8, r=0.035, tone="rust_glow")
    for s in (1, -1):
        S = "R" if s > 0 else "L"
        fb = c.bone(f"Fang{S}", (s * 0.1, 0.6, 1.25), (s * 0.08, 0.75, 1.0), body)
        c.add(fb, tube((s * 0.1, 0.6, 1.25), (s * 0.06, 0.78, 0.98), 0.05, 0, 5, tip=True), "metal_dark")
    for i, (y, ky, fy) in enumerate(((0.45, 1.1, 1.9), (0.2, 0.5, 0.75), (0.0, -0.3, -0.6), (-0.2, -0.95, -1.8))):
        c.legs_pair(body, i, (0.38, y, 1.25), (1.2, ky, 2.5), (1.9, fy, 0.0), 0.07, tone="rust", low_tone="metal_dark", glow=False)
    c.attack = dict(kind="stab")
    return c


# ======================================================================= build objects
def build(cr):
    ad = bpy.data.armatures.new(cr.name + "_Rig")
    arm = bpy.data.objects.new(cr.name, ad)
    sc.collection.objects.link(arm)
    ad.display_type = "STICK"
    bpy.context.view_layer.objects.active = arm
    with bpy.context.temp_override(active_object=arm, object=arm, selected_objects=[arm], view_layer=bpy.context.view_layer):
        bpy.ops.object.mode_set(mode="EDIT")
    for name, h, t, parent in cr.bones:
        eb = ad.edit_bones.new(name)
        eb.head, eb.tail = h, t
        if (t - h).length < 1e-4:
            eb.tail = h + Vector((0, 0.05, 0))
        eb.roll = 0.0
        if parent:
            eb.parent = ad.edit_bones[parent]
    with bpy.context.temp_override(active_object=arm, object=arm, selected_objects=[arm], view_layer=bpy.context.view_layer):
        bpy.ops.object.mode_set(mode="OBJECT")
    # mesh: every part rigidly bound to its bone
    verts, faces, mats, uvs, groups = [], [], [], [], {}
    for bone, (v, f), tone in cr.parts:
        o = len(verts)
        verts += v
        groups.setdefault(bone, []).extend(range(o, o + len(v)))
        for fc in f:
            faces.append(tuple(i + o for i in fc))
            mats.append(1 if tone in EMIT else 0)
            uvs.append(tile_uv(tone))
    me = bpy.data.meshes.new(cr.name + "_Mesh")
    me.from_pydata(verts, [], faces)
    me.validate()
    me.materials.append(M_ATLAS); me.materials.append(M_GLOW)
    me.polygons.foreach_set("material_index", mats)
    me.polygons.foreach_set("use_smooth", [False] * len(faces))
    uvl = me.uv_layers.new(name="UVMap")
    lt = np.zeros(len(me.polygons), dtype=int); me.polygons.foreach_get("loop_total", lt)
    uvl.data.foreach_set("uv", np.repeat(np.array(uvs, dtype=np.float32), lt, axis=0).ravel())
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    mo = bpy.data.objects.new(cr.name + "_Body", me)
    sc.collection.objects.link(mo)
    mo.parent = arm
    for bone, idx in groups.items():
        vg = mo.vertex_groups.new(name=bone)
        vg.add(idx, 1.0, "REPLACE")
    mod = mo.modifiers.new("Armature", "ARMATURE"); mod.object = arm
    leg_bones = {lg["up"] for lg in cr.legs} | {lg["low"] for lg in cr.legs}
    cr.clearance = min(min(p[1] for p in v) if False else min(pt[2] for pt in v)
                       for bone, (v, f), tone in cr.parts if bone not in leg_bones and not bone.startswith(("Arm", "Claw", "Scythe")))
    cr.back_top = max(max(pt[2] for pt in v)
                      for bone, (v, f), tone in cr.parts if bone not in leg_bones and not bone.startswith(("Arm", "Claw", "Scythe")))
    return arm, mo


# ======================================================================= animation
def qaxis(axis, ang):
    return Quaternion(Vector(axis).normalized(), ang)


def to_local(arm, bname, q_arm):
    M = arm.data.bones[bname].matrix_local.to_3x3().normalized().to_quaternion()
    return M.inverted() @ q_arm @ M


def loc_local(arm, bname, v_arm):
    M = arm.data.bones[bname].matrix_local.to_3x3().normalized()
    return M.inverted() @ Vector(v_arm)


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def gait_pose(cr, phase, amp_sw, amp_lift):
    """Leg rotations for a walk / run cycle at phase 0..1."""
    out = {}
    for lg in cr.legs:
        grp = (lg["idx"] + (1 if lg["side"] > 0 else 0)) % 2
        if cr.name == "MiteCluster":
            grp = (grp + int(lg["up"][1])) % 2
        ph = 2 * math.pi * phase + grp * math.pi
        sw, lift = amp_sw * math.sin(ph), amp_lift * max(0.0, math.cos(ph))
        if cr.gait == "quad":
            out[lg["up"]] = qaxis((1, 0, 0), sw)
            out[lg["low"]] = qaxis((1, 0, 0), -lift * 1.4)
        else:
            lax = lg["dir"].cross(Vector((0, 0, 1)))
            out[lg["up"]] = qaxis((0, 0, 1), lg["side"] * sw) @ qaxis(lax, lift)
            out[lg["low"]] = qaxis(lax, -lift * 0.5)
    return out


def attack_pose(cr, t):
    """t 0..1 over the attack: wind-up (0..0.35), strike (0.35..0.55), recover."""
    a = cr.attack; k = a["kind"]
    wind = ease(t / 0.35) * (1 - ease((t - 0.35) / 0.2))
    strike = ease((t - 0.35) / 0.2) * (1 - ease((t - 0.6) / 0.4))
    R, L, S = {}, {}, {}
    h = cr.height
    if k == "lunge":
        L["Root"] = (0, -0.08 * wind + a["reach"] * strike, 0.04 * strike)
        R["Body"] = qaxis((1, 0, 0), D(8) * wind - D(10) * strike)
        R["Head"] = qaxis((1, 0, 0), D(15) * wind - D(25) * strike)
        for m, s in (("MandibleR", 1), ("MandibleL", -1)):
            R[m] = qaxis((0, 0, 1), s * (D(35) * wind - D(25) * strike))
    elif k == "hop":
        for b, *_ in cr.bones:
            if b.startswith("Mite") and "Leg" not in b:
                i = int(b[4:])
                tt = min(max((t - 0.08 * i) / 0.5, 0), 1)
                L[b] = (0, 0.18 * math.sin(tt * math.pi * 0.5), 0.1 * math.sin(tt * math.pi))
                R[b] = qaxis((1, 0, 0), -D(25) * math.sin(tt * math.pi))
    elif k == "spit":
        R["Neck"] = qaxis((1, 0, 0), D(25) * wind - D(30) * strike)
        R["Head"] = qaxis((1, 0, 0), D(10) * wind - D(20) * strike)
        S["Sac"] = 1.0 + 0.08 * wind - 0.15 * strike
        L["Root"] = (0, -0.05 * wind, 0)
    elif k == "rake":
        L["Root"] = (0, a["reach"] * strike, 0)
        R["Body"] = qaxis((1, 0, 0), D(10) * wind - D(5) * strike)
        for up, bl, s in a["claws"]:
            R[up] = qaxis((1, 0, 0), D(35) * wind - D(45) * strike) @ qaxis((0, 1, 0), s * D(15) * strike)
            R[bl] = qaxis((1, 0, 0), D(20) * wind - D(55) * strike)
    elif k == "bash":
        L["Root"] = (0, -0.1 * wind + 0.35 * strike, 0.25 * wind)
        R["Body"] = qaxis((1, 0, 0), D(14) * wind - D(8) * strike)
        R["Head"] = qaxis((1, 0, 0), D(10) * wind - D(15) * strike)
    elif k == "scythe":
        L["Root"] = (0, 0.3 * strike, 0)
        R["Chest"] = qaxis((1, 0, 0), D(15) * wind - D(18) * strike)
        for up, bl in a["arms"]:
            R[up] = qaxis((1, 0, 0), D(40) * wind - D(55) * strike)
            R[bl] = qaxis((1, 0, 0), D(30) * wind - D(70) * strike)
    elif k == "maw":
        L["Root"] = (0, -0.3 * wind + 1.4 * strike, 0)
        R["Head"] = qaxis((1, 0, 0), D(18) * wind - D(6) * strike)
        R["Jaw"] = qaxis((1, 0, 0), -D(38) * wind + D(38) * strike * (1 if t > 0.5 else 0.3) - D(0) )
        R["Body"] = qaxis((1, 0, 0), -D(4) * strike)
    elif k == "matron":
        R["Body"] = qaxis((1, 0, 0), D(18) * wind - D(10) * strike)
        for s in ("R", "L"):
            R[f"Arm{s}_Up"] = qaxis((1, 0, 0), D(45) * wind - D(55) * strike)
            R[f"Arm{s}_Claw"] = qaxis((1, 0, 0), D(20) * wind - D(50) * strike)
        S["Abdomen"] = 1.0 + 0.04 * wind
    elif k == "headbutt":
        L["Root"] = (0, -0.2 * wind + 1.0 * strike, 0)
        R["Head"] = qaxis((1, 0, 0), -D(18) * wind + D(22) * strike)
        R["Body"] = qaxis((1, 0, 0), -D(6) * wind + D(4) * strike)
    elif k == "stab":
        R["Body"] = qaxis((1, 0, 0), D(15) * wind - D(8) * strike)
        for s in (1, -1):
            S_ = "R" if s > 0 else "L"
            R[f"Leg{S_}0_Up"] = qaxis((1, 0, 0), D(55) * wind - D(70) * strike)
            R[f"Leg{S_}0_Low"] = qaxis((1, 0, 0), D(30) * wind - D(40) * strike)
            R[f"Fang{S_}"] = qaxis((0, 0, 1), s * D(20) * wind)
    return R, L, S


def bake(cr, arm, action_name, frames, fn, step=2):
    act = bpy.data.actions.new(f"{cr.name}_{action_name}")
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    pbs = arm.pose.bones
    for pb in pbs:
        pb.rotation_mode = "QUATERNION"
    keys = sorted(set(list(range(0, frames + 1, step)) + [frames]))
    for fr in keys:
        R, L, S = fn(fr / frames)
        for pb in pbs:
            n = pb.name
            pb.rotation_quaternion = to_local(arm, n, R[n]) if n in R else Quaternion()
            pb.location = loc_local(arm, n, L[n]) if n in L else Vector()
            pb.scale = (S[n],) * 3 if n in S else (1, 1, 1)
            pb.keyframe_insert("rotation_quaternion", frame=fr)
            pb.keyframe_insert("location", frame=fr)
            pb.keyframe_insert("scale", frame=fr)
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, frames
    track = arm.animation_data.nla_tracks.new()
    track.name = action_name
    track.strips.new(action_name, 0, act)
    arm.animation_data.action = None
    return act


def animate(cr, arm):
    h = cr.height
    big = h >= 3.0

    def idle(t):
        R, L, S = {}, {}, {}
        b = math.sin(2 * math.pi * t)
        L["Root"] = (0, 0, 0.012 * h * b)
        for n, *_ in cr.bones:
            if n in ("Head", "Neck") or n.startswith("Mite"):
                R[n] = qaxis((0, 0, 1), D(6) * math.sin(2 * math.pi * t + 1.0)) @ qaxis((1, 0, 0), D(3) * b)
        if cr.extra_idle:
            if cr.extra_idle.get("pulse"):
                S[cr.extra_idle["pulse"]] = 1.0 + 0.04 * b
            for n in cr.extra_idle.get("sway", []):
                R[n] = qaxis((0, 1, 0), D(4) * math.sin(2 * math.pi * t * 2))
        for lg in cr.legs:                                       # a restless leg now and then
            if lg["idx"] == 0:
                R[lg["up"]] = qaxis((0, 0, 1), lg["side"] * D(4) * math.sin(2 * math.pi * t * 2 + lg["side"]))
        return R, L, S

    def mover(amp_sw, amp_lift, bob, lean):
        def fn(t):
            R = gait_pose(cr, t, amp_sw, amp_lift)
            L = {"Root": (0, 0, bob * h * abs(math.sin(2 * math.pi * t)))}
            R["Body"] = qaxis((0, 1, 0), D(3) * math.sin(2 * math.pi * t)) @ qaxis((1, 0, 0), -lean)
            if "Abdomen" in [b[0] for b in cr.bones]:
                R["Abdomen"] = qaxis((0, 0, 1), D(4) * math.sin(2 * math.pi * t))
            return R, L, {}
        return fn

    def hit(t):
        k = math.sin(min(t / 0.3, 1) * math.pi * 0.5) * (1 - ease((t - 0.3) / 0.7))
        R = {"Body": qaxis((1, 0, 0), D(12 if not big else 6) * k) @ qaxis((0, 1, 0), D(6) * k)}
        if "Head" in [b[0] for b in cr.bones]:
            R["Head"] = qaxis((1, 0, 0), D(15) * k)
        return R, {"Root": (0, -0.08 * h * k, 0)}, {}

    def death(t):
        k = ease(t / 0.7)
        R, L, S = {}, {}, {}
        if cr.gait == "quad" or big:
            R["Root"] = qaxis((0, 1, 0), D(5) * k)
            L["Root"] = (0, 0, -0.55 * cr.clearance * k)          # the belly comes down towards the ground
        else:
            R["Root"] = qaxis((0, 1, 0), D(172) * k)               # insects flip over onto their backs
            L["Root"] = (0, 0, k * (0.95 * cr.back_top + 0.02) + 0.25 * h * math.sin(k * math.pi))   # lands on its back
            for n, *_ in cr.bones:                                  # claws / scythes / arms fold in first
                if n.startswith(("Claw", "Scythe", "Arm")) and n.endswith("_Up"):
                    R[n] = qaxis((1, 0, 0), -D(110) * ease(t / 0.4))
                elif n.startswith(("Claw", "Scythe", "Arm")):
                    R[n] = qaxis((1, 0, 0), -D(40) * ease(t / 0.4))
        for lg in cr.legs:
            lax = lg["dir"].cross(Vector((0, 0, 1)))
            curl = ease((t - 0.15) / 0.6)
            if cr.gait == "quad":                                   # legs fold under the slumping body
                R[lg["up"]] = qaxis((1, 0, 0), D(45) * curl * (1 if lg["idx"] == 0 else -1))
                R[lg["low"]] = qaxis((1, 0, 0), -D(75) * curl * (1 if lg["idx"] == 0 else -1))
            elif big:                                               # bosses: legs splay out as it sinks
                R[lg["up"]] = qaxis(lax, D(14) * curl)
                R[lg["low"]] = qaxis(lax, D(18) * curl)
            else:                                                   # flipped: legs fold in over the belly
                R[lg["up"]] = qaxis(lax, -D(25) * curl)
                R[lg["low"]] = qaxis(lax, -D(85) * curl)
        if "Head" in [b[0] for b in cr.bones]:
            R["Head"] = qaxis((1, 0, 0), D(20) * k)
        if "Jaw" in [b[0] for b in cr.bones]:
            R["Jaw"] = qaxis((1, 0, 0), -D(8) * k)
        return R, L, S

    sl = 0.08 if not big else 0.04
    bake(cr, arm, "Idle", 48 if not big else 64, idle, step=4)
    bake(cr, arm, "Walk", cr.walk_frames, mover(D(18), D(22), 0.012, 0.0))
    bake(cr, arm, "Run", cr.run_frames, mover(D(28), D(32), 0.03, D(4)))
    bake(cr, arm, "Attack", 24 if not big else 36, lambda t: attack_pose(cr, t))
    bake(cr, arm, "Hit", 12 if not big else 16, hit)
    bake(cr, arm, "Death", 40 if not big else 56, death)


# ======================================================================= build, export, check
BUILDERS = [build_mites, build_skitter, build_lurker, build_spitter, build_carapace, build_ravager, build_widow,
            build_ashback, build_maw, build_matron]
built = []
for fn in BUILDERS:
    cr = fn()
    arm, mo = build(cr)
    animate(cr, arm)
    dg = bpy.context.evaluated_depsgraph_get()
    zs = [v.co.z for v in mo.data.vertices]
    ys = [v.co.y for v in mo.data.vertices]; xs = [v.co.x for v in mo.data.vertices]
    built.append((cr, arm, mo, max(zs), min(zs), max(xs) - min(xs), max(ys) - min(ys)))
    print("%-12s height %.2f (target %.1f) | min z %.2f | footprint %.1f x %.1f m | bones %d tris %d" %
          (cr.name, max(zs), cr.height, min(zs), max(xs) - min(xs), max(ys) - min(ys), len(cr.bones),
           sum(len(p.vertices) - 2 for p in mo.data.polygons)))


def glb_animations(path):
    with open(path, "rb") as fh:
        data = fh.read()
    n = struct.unpack_from("<I", data, 12)[0]
    js = json.loads(data[20:20 + n])
    return ([(a["name"], len(a["channels"])) for a in js.get("animations", [])], len(js.get("skins", [])), len(js.get("nodes", [])),
            len(js.get("images", [])))


for cr, arm, mo, *_ in built:
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm.select_set(True); mo.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(OUT, cr.name.lower() + ".glb")
    win = bpy.context.window or bpy.context.window_manager.windows[0]
    with bpy.context.temp_override(window=win, active_object=arm, object=arm, selected_objects=[arm, mo], view_layer=bpy.context.view_layer):
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=True,
                                  export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_apply=False,
                                  export_yup=True, export_skins=True, export_def_bones=False, export_extras=True)
    anims, skins, nodes, images = glb_animations(path)
    print("exported %-28s skins %d nodes %d images %d animations %s" % (os.path.basename(path), skins, nodes, images, [a for a, _ in anims]))

# lineup layout (kept in the .blend for viewing; the exports above were made at the origin)
x = 0.0
ref = []
ref.append(box((0, 0, 0.45), (0.14, 0.14, 0.9)))
fig = [box((-0.1, 0, 0.45), (0.13, 0.15, 0.9)), box((0.1, 0, 0.45), (0.13, 0.15, 0.9)), box((0, 0, 1.18), (0.4, 0.22, 0.6)),
       box((-0.27, 0, 1.15), (0.1, 0.1, 0.62)), box((0.27, 0, 1.15), (0.1, 0.1, 0.62)), ellip((0, 0, 1.64), (0.12, 0.13, 0.16), 8, 5)]
v, f = [], []
for pv, pf in fig:
    o = len(v); v += pv; f += [tuple(i + o for i in fc) for fc in pf]
fm = bpy.data.meshes.new("RefFigure_1.8m"); fm.from_pydata(v, [], f); fm.validate()
fm.materials.append(M_ATLAS); fm.uv_layers.new(name="UVMap")
for l in fm.uv_layers[0].data:
    l.uv = tile_uv("figure")
figo = bpy.data.objects.new("RefFigure_1.8m", fm); sc.collection.objects.link(figo)
items = [(figo, None, 0.5, 1.8)] + [(arm, cr, max(max(fw, fl) * 0.8, 0.6), top) for cr, arm, mo, top, low, fw, fl in built]
gap = 1.2
for obj_, cr, wdt, top in items:
    obj_.location = (x + wdt / 2, 0, 0)
    if cr is None:
        x += 1.2                                       # room for the reference label
    obj_.rotation_euler = (0, 0, D(-145)) if cr else (0, 0, 0)
    x += wdt + gap
for cr, arm, mo, *_ in built:
    arm.animation_data.action = None
# labels
for obj_, cr, wdt, top in items:
    nm = "Reference 1.8 m" if cr is None else "%s %.1f m" % (cr.name, cr.height)
    cu = bpy.data.curves.new("Label_" + nm, "FONT"); cu.body = nm; cu.size = 0.42 if (cr is None or cr.height < 3) else 0.6
    cu.align_x = "CENTER"
    lo = bpy.data.objects.new("Label_" + nm, cu); sc.collection.objects.link(lo)
    lo.location = (obj_.location.x, 0.0, top + 0.35); lo.rotation_euler = (D(90), 0, 0)
    mt = bpy.data.materials.new("M_Label"); mt.diffuse_color = (0.08, 0.08, 0.09, 1)
    mt.use_nodes = True; next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.06, 0.06, 0.07, 1)
    cu.materials.append(mt)
total = x - gap
# floor, light, camera
flm = bpy.data.meshes.new("LineupFloor")
flm.from_pydata([(-0.5, -0.5, 0), (0.5, -0.5, 0), (0.5, 0.5, 0), (-0.5, 0.5, 0)], [], [(0, 1, 2, 3)])
flo = bpy.data.objects.new("LineupFloor", flm); sc.collection.objects.link(flo)
flo.location = (total / 2, 0, 0); flo.scale = (total + 20, 30, 1)
fmat = bpy.data.materials.new("M_Floor"); fmat.use_nodes = True
next(n for n in fmat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.42, 0.4, 0.37, 1)
flo.data.materials.append(fmat)
sun = bpy.data.objects.new("LineupSun", bpy.data.lights.new("LineupSun", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 3.5; sun.rotation_euler = (D(50), D(-15), D(-30))
sc.world = bpy.data.worlds.new("LineupWorld"); sc.world.use_nodes = True
bgn = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
bgn.inputs["Color"].default_value = (0.55, 0.57, 0.6, 1); bgn.inputs["Strength"].default_value = 0.9
cd = bpy.data.cameras.new("LineupCam"); cd.type = "ORTHO"; cd.ortho_scale = total + 5.0
cam = bpy.data.objects.new("LineupCam", cd); sc.collection.objects.link(cam)
cam.location = (total / 2, -60, 8.4); cam.rotation_euler = (D(85.5), 0, 0)
sc.camera = cam
r = sc.render
try:
    r.engine = "BLENDER_EEVEE"
except TypeError:
    pass
r.resolution_x, r.resolution_y = 3200, int(3200 * 8.8 / (total + 5.0))
r.filepath = REND
win = bpy.context.window or bpy.context.window_manager.windows[0]
with bpy.context.temp_override(window=win):
    bpy.ops.render.render(write_still=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "brood.blend"))
    img.filepath = "//T_Brood_Atlas.png"
    bpy.ops.wm.save_mainfile()
print("lineup %.1f m wide -> %s (%dx%d) | saved brood.blend" % (total, REND, r.resolution_x, r.resolution_y))
