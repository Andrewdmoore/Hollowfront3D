## Bare base bodies v2 (STAGE 1: model + review render only -- not rigged, not in the game yet).
## Sculpted from scratch for both frames in the packs' character space (Blender metres, +Z up, facing -Y, T-pose) on the
## shared humanoid skeleton's own joint positions (read from the pack rig), so they can be rigged cleanly later:
##   Frame A (masculine) and Frame B (feminine), each as separate region pieces with matching cut lines --
##   Body_Torso (waist up to the neck: it meets the existing faces' neck), Body_Arms (shoulder to wrist),
##   Body_Hands (wrist to fingertips), Body_Legs (pelvis with the underwear, to the ankles), Body_Feet (ankle down)
## Chunky flat-shaded low poly like the Quaternius heads and pack outfits: lofted cross-sections with readable planes
## (pecs / chest, collarbones, deltoids, shoulder blades, chest-to-waist taper, abs plane, obliques, Frame B's waist
## to hip curve; biceps / triceps / forearms, elbows, wrists, hands with grouped fingers and a separate thumb; thighs,
## knees, calves, ankles, feet with a toe block). Underwear modelled in: Frame A boxer shorts, Frame B tube top + boxer
## shorts. Painted shading as vertex colours (Col: a multiplier on the skin tone) under the chest, along the
## collarbones, between the abs and round the shoulder blades, so the flat planes read as muscle.
## Writes assets/characters/base_bodies/base_bodies_v2.blend and the review render
## assets/renders/gear/base_body_v2_stage1.png: front / side / back / three-quarter of both frames, the CURRENT base
## bodies (as committed) beside the new ones, both with the default heads (face, hair, brows).
## Run (the packs must be in assets/packs/):
##   blender -b --factory-startup --python tools/blender/build_base_bodies_v2.py
import bpy, bmesh, json, math, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "gear"))
from mathutils import Vector, Matrix
import gear_lib as G
import clothing_lib as C

REPO = G.REPO
OUT_BLEND = os.path.join(REPO, "assets", "characters", "base_bodies", "base_bodies_v2.blend")
OUT_PNG = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_stage1.png")
SKIN = (0.8078, 0.6784, 0.5255)            # the faces' skin colour (sRGB), so body and head match
UNDER = (0.2, 0.2, 0.21)
FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))


def lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


# ---------------------------------------------------------------- cross-sections and lofts

def section(c, t, side, fwd, W, F, B, n, p=2.6, bumps=(), lift=None):
    """`n` points round centre `c` in the plane across axis `t`: `side` / `fwd` the in-plane axes, W the half-width
    sideways, F / B the depth forwards / backwards (a superellipse, exponent p: boxier as p grows). bumps:
    (angle, spread, amount) pushes outwards (angle 0 = fwd, +90 deg = side), e.g. pecs, shoulder blades."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        s, co = math.sin(a), math.cos(a)
        x = W * math.copysign(abs(s) ** (2 / p), s)
        y = (F if co >= 0 else B) * math.copysign(abs(co) ** (2 / p), co)
        q = c + side * x + fwd * y
        d = (side * s + fwd * co).normalized()
        for (a0, spread, amt) in bumps:
            da = math.atan2(math.sin(a - a0), math.cos(a - a0))
            q = q + d * amt * math.exp(-(da / spread) ** 2)
        pts.append(q)
    return pts


def loft(rings, cap_start=True, cap_end=True):
    """Polygons joining rings of equal size (quads), with fan caps at the ends."""
    polys = []
    n = len(rings[0])
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            polys.append([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]])
    if cap_start:
        c = sum(rings[0], Vector()) / n
        polys += [[rings[0][(i + 1) % n], rings[0][i], c] for i in range(n)]
    if cap_end:
        c = sum(rings[-1], Vector()) / n
        polys += [[rings[-1][i], rings[-1][(i + 1) % n], c] for i in range(n)]
    return polys


def frame_for(t):
    """Side / forward axes across axis t (forward as close to -Y as possible; along -Y: up)."""
    t = t.normalized()
    f = FRONT - t * FRONT.dot(t)
    if f.length < 1e-3:
        f = UP - t * UP.dot(t)
    f.normalize()
    return t.cross(f).normalized() * -1.0, f


# ---------------------------------------------------------------- the frames

class Frame:
    def __init__(self, body):
        G.reset_scene()
        self.body = body
        self.rig = C.Rig(body)
        self.rig.part("Casual", "Body")
        self.b = {k: (h.copy(), t.copy()) for k, (h, t) in self.rig.bones.items()}
        self.face = C.face_pieces(body)
        skin = [v for k, ps in self.face.items() if k.startswith("Skin") for p in ps for v in p]
        self.face_low = min(v.z for v in skin)
        self.neck = self.b["Neck"][0]

    def bone(self, name):
        return self.b[name]


# Torso tables: (z, half-width, front depth, back depth, bumps) round a spine centre line. Frame A: broad shoulders,
# pecs, a V taper to the waist. Frame B: narrower shoulders, chest under the tube top, a waist curving out to the hips.
PEC = lambda amt: ((math.radians(32), 0.45, amt), (math.radians(-32), 0.45, amt))
BLADE = lambda amt: ((math.radians(150), 0.4, amt), (math.radians(-150), 0.4, amt))
COLLAR = lambda amt: ((math.radians(28), 0.5, amt), (math.radians(-28), 0.5, amt))
TORSO = {
    "masculine": [
        (0.985, 0.135, 0.088, 0.088, ()),
        (1.03, 0.137, 0.092, 0.09, ()),
        (1.09, 0.141, 0.097, 0.09, ()),
        (1.15, 0.147, 0.102, 0.093, ()),
        (1.21, 0.155, 0.107, 0.097, ()),
        (1.265, 0.165, 0.112, 0.101, ()),
        (1.305, 0.174, 0.112, 0.105, PEC(0.012) + BLADE(0.004)),
        (1.345, 0.186, 0.124, 0.11, PEC(0.022) + BLADE(0.012)),
        (1.385, 0.194, 0.122, 0.109, PEC(0.014) + BLADE(0.014)),
        (1.415, 0.196, 0.11, 0.102, BLADE(0.008)),
        (1.44, 0.184, 0.094, 0.091, COLLAR(0.008)),
        (1.462, 0.148, 0.076, 0.078, COLLAR(0.004)),
        (1.482, 0.11, 0.064, 0.066, ()),
        (1.498, 0.075, 0.056, 0.058, ()),
    ],
    "feminine": [
        (1.1, 0.118, 0.082, 0.086, ()),
        (1.145, 0.11, 0.078, 0.08, ()),
        (1.19, 0.11, 0.08, 0.08, ()),
        (1.235, 0.118, 0.086, 0.083, ()),
        (1.275, 0.13, 0.094, 0.087, PEC(0.012)),
        (1.31, 0.138, 0.104, 0.09, PEC(0.03) + BLADE(0.004)),
        (1.345, 0.144, 0.106, 0.092, PEC(0.032) + BLADE(0.01)),
        (1.378, 0.148, 0.098, 0.093, PEC(0.014) + BLADE(0.012)),
        (1.41, 0.148, 0.088, 0.088, BLADE(0.006)),
        (1.438, 0.138, 0.078, 0.078, COLLAR(0.006)),
        (1.462, 0.115, 0.066, 0.068, COLLAR(0.003)),
        (1.484, 0.088, 0.058, 0.06, ()),
        (1.505, 0.066, 0.053, 0.055, ()),
        (1.525, 0.054, 0.05, 0.052, ()),
    ],
}
## where the torso meets the faces' neck: 1 cm above the Neck bone's head, or 1.2 cm above the face's lowest skin if
## that's higher (Frame B's faces end higher)
def neck_join(fr):
    return max(fr.neck.z + 0.01, fr.face_low + 0.012)
## heroic limb thickness on top of the profile tables (per frame)
ARM_SCALE = {"masculine": 1.32, "feminine": 1.2}
LEG_SCALE = {"masculine": 1.22, "feminine": 1.15}
## tube top (Frame B): z range
TUBE = (1.27, 1.395)


def torso(fr):
    n = 20
    rows = TORSO[fr.body]
    spine_y = lambda z: -0.042
    rings = []
    for (z, W, F, B, bumps) in rows:
        c = Vector((0.0, spine_y(z), z))
        pts = section(c, UP, Vector((1, 0, 0)), FRONT, W, F, B, n, p=2.7, bumps=bumps)
        if fr.body == "feminine" and TUBE[0] <= z <= TUBE[1]:        # (the tube top stands 3 mm proud)
            pts = [c + (q - c) * 1.0 + ((q - Vector((c.x, c.y, q.z))).normalized() * 0.003) for q in pts]
        rings.append(pts)
    # the neck: rises straight up into the faces' neck, centred over the shoulders (their own neck ring)
    join = neck_join(fr)
    ring = C.neck_ring(fr.face, fr.neck, join, n=n)
    tuck = [q - Vector((q.x - fr.neck.x, q.y - fr.neck.y, 0)).normalized() * 0.003
            for q in C.neck_ring(fr.face, fr.neck, join + 0.014, n=n)]
    # (neck_ring orders by angle from the front, as section() does)
    base = [Vector((fr.neck.x, fr.neck.y, rows[-1][0])) + (r - Vector((fr.neck.x, fr.neck.y, r.z))) * 1.12 for r in ring]
    base = [Vector((q.x, q.y, rows[-1][0] + (join - rows[-1][0]) * 0.45)) for q in base]
    rings += [base, ring, tuck]
    return loft(rings, cap_start=True, cap_end=False), join


def arm(fr, side):
    """Shoulder to wrist along the arm bones: deltoid, biceps (front), triceps (back), elbow, forearm, wrist."""
    sx = 1.0 if side == ".L" else -1.0
    sh, el = fr.bone("UpperArm" + side)
    _, wr = fr.bone("LowerArm" + side)
    L1, L2 = (el - sh).length, (wr - el).length
    A = fr.body == "masculine"
    k = ARM_SCALE[fr.body] * (1.0 if A else 0.9)
    # (t along the arm 0 shoulder .. 1 elbow .. 2 wrist, half-width (up/down), front, back, bumps (0 = forward))
    prof = [
        (-0.28, 0.035, 0.035, 0.035, ()),
        (-0.12, 0.058, 0.055, 0.058, ((math.radians(180), 1.2, 0.0),)),
        (0.08, 0.062, 0.058, 0.06, ((0.0, 1.0, 0.006),)),          # deltoid
        (0.28, 0.052, 0.05, 0.052, ((0.0, 0.6, 0.008),)),
        (0.5, 0.045, 0.048, 0.047, ((0.0, 0.5, 0.009), (math.pi, 0.6, 0.006))),    # biceps / triceps
        (0.75, 0.04, 0.042, 0.044, ((math.pi, 0.6, 0.005),)),
        (0.97, 0.034, 0.036, 0.04, ((math.pi, 0.4, 0.006),)),     # elbow
        (1.2, 0.039, 0.04, 0.041, ((math.radians(60), 0.6, 0.005),)),   # forearm
        (1.45, 0.034, 0.036, 0.034, ()),
        (1.75, 0.026, 0.031, 0.029, ()),
        (2.0, 0.02, 0.028, 0.026, ()),                               # wrist (flatter)
        (2.04, 0.019, 0.027, 0.025, ()),
    ]
    rings = []
    for (t, W, F, B, bumps) in prof:
        if t <= 1.0:
            c = sh.lerp(el, t)
            axis = el - sh
        else:
            c = el.lerp(wr, t - 1.0)
            axis = wr - el
        if t < 0:
            c = sh + (el - sh).normalized() * (t * L1)
        u_side, f = frame_for(axis)
        # sections: "side" = up (z), front = -Y
        up = UP - axis.normalized() * UP.dot(axis.normalized())
        up.normalize()
        rings.append(section(c + up * (0.008 if 0 <= t <= 0.3 else 0.0), axis.normalized(), up, f, W * k, F * k, B * k, 10,
                             p=2.4, bumps=[(a, s, m * k) for (a, s, m) in bumps]))
    return loft(rings)


def hand(fr, side):
    """Palm block from the wrist to the knuckles, four fingers grouped along their bones, a separate thumb."""
    wr, hand_tip = fr.bone("Hand" + side)
    k = 1.15 if fr.body == "masculine" else 1.02
    chains = {}
    for name in fr.b:
        if name.endswith(side) and name[:-2].rstrip("0123456789") in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            chains.setdefault(name[:-2].rstrip("0123456789"), []).append(name)
    polys = []
    knuck = {}
    for f, names in chains.items():
        names.sort()
        h = fr.b[names[0]][0]
        tip = fr.b[names[-1]][1]
        if names[-1] + "_end" in fr.b:
            tip = fr.b[names[-1] + "_end"][1]
        knuck[f] = (h, tip, [fr.b[n][0] for n in names] + [tip])
    # palm: from the wrist to the knuckle line, as wide as index .. pinky
    ys = [knuck[f][0].y for f in ("Index", "Pinky")]
    kx = sum(knuck[f][0].x for f in ("Index", "Middle", "Ring", "Pinky")) / 4
    rings = []
    ax = Vector((kx - wr.x, 0, 0)).normalized()
    for t, wf, hf in ((-0.02, 0.62, 0.9), (0.25, 0.85, 1.0), (0.6, 1.0, 1.0), (1.0, 1.0, 0.85), (1.06, 0.95, 0.75)):
        x = wr.x + (kx - wr.x) * t
        c = Vector((x, (ys[0] + ys[1]) / 2 + (0.006 if t < 0.5 else 0.0), wr.z + 0.002))
        W = (abs(ys[0] - ys[1]) / 2 + 0.012) * wf
        rings.append(section(c, ax, Vector((0, 0, 1)), FRONT, 0.0155 * k * hf, W, W, 8, p=3.2))
    # (section(side=up): W is the half-thickness, the depths are the half-width across the palm)
    polys += loft(rings)
    for f in ("Index", "Middle", "Ring", "Pinky"):
        h, tip, joints = knuck[f]
        pts = [h + (h - wr).normalized() * -0.012] + joints[1:]
        r0 = 0.0118 * k                                          # (thick enough that the fingers sit together)
        rings = []
        for i, p in enumerate(pts):
            t = i / (len(pts) - 1)
            a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            up = UP - a * UP.dot(a)
            up.normalize()
            rings.append(section(p, a, up, a.cross(up).normalized() * -1.0 * (1 if side == ".L" else -1),
                                 r0 * (1 - 0.25 * t), r0 * (1 - 0.2 * t), r0 * (1 - 0.2 * t), 6, p=2.2))
        polys += loft(rings)
    h, tip, joints = knuck["Thumb"]
    pts = [h.lerp(wr, 0.35)] + joints
    rings = []
    for i, p in enumerate(pts):
        t = i / (len(pts) - 1)
        a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        up = UP - a * UP.dot(a)
        up.normalize()
        r = 0.0135 * k * (1 - 0.3 * t)
        rings.append(section(p, a, up, a.cross(up).normalized(), r, r, r, 6, p=2.2))
    polys += loft(rings)
    return polys


# legs: (t: 0 hip joint .. 1 knee .. 2 ankle; negative = up into the pelvis), half-width, front, back, bumps
LEG = [
    (-0.12, 0.05, 0.05, 0.055, ()),                              # (tucked inside the pelvis)
    (0.05, 0.075, 0.078, 0.08, ((math.radians(150), 0.5, 0.008),)),
    (0.28, 0.08, 0.083, 0.08, ((0.0, 0.6, 0.006),)),
    (0.52, 0.072, 0.075, 0.07, ((0.0, 0.5, 0.008),)),           # quads
    (0.76, 0.061, 0.064, 0.058, ((0.0, 0.5, 0.005),)),
    (0.93, 0.052, 0.056, 0.05, ((0.0, 0.35, 0.008),)),          # knee cap
    (1.03, 0.049, 0.05, 0.05, ()),
    (1.16, 0.052, 0.048, 0.06, ((math.pi, 0.6, 0.008),)),       # calf
    (1.32, 0.05, 0.046, 0.058, ((math.pi, 0.6, 0.006),)),
    (1.52, 0.043, 0.042, 0.046, ()),
    (1.75, 0.036, 0.037, 0.038, ()),
    (1.88, 0.033, 0.035, 0.035, ()),
]
## pelvis (with the boxers): z, half-width, front, back, bumps (glutes)
PELVIS = {
    "masculine": [(0.86, 0.15, 0.08, 0.095, ()), (0.92, 0.205, 0.098, 0.12, ((math.pi, 0.7, 0.012),)),
                  (0.98, 0.198, 0.1, 0.118, ((math.pi, 0.7, 0.01),)), (1.02, 0.17, 0.098, 0.104, ()),
                  (1.05, 0.152, 0.096, 0.096, ())],
    "feminine": [(0.93, 0.13, 0.07, 0.092, ()), (0.99, 0.172, 0.088, 0.122, ((math.pi, 0.7, 0.016),)),
                 (1.05, 0.176, 0.09, 0.12, ((math.pi, 0.7, 0.012),)), (1.11, 0.158, 0.088, 0.104, ()),
                 (1.15, 0.13, 0.086, 0.09, ())],
}
## boxers: from the waist down to this fraction of the thigh
BOXER_THIGH = 0.33


def legs(fr):
    polys = []
    kb = LEG_SCALE[fr.body] * (1.0 if fr.body == "masculine" else 0.93)
    for side in (".L", ".R"):
        hip, knee = fr.bone("UpperLeg" + side)
        _, ank = fr.bone("LowerLeg" + side)
        rings = []
        for (t, W, F, B, bumps) in LEG:
            if t <= 1.0:
                c = hip.lerp(knee, t)
            else:
                c = knee.lerp(ank, t - 1.0)
            if t < 0:
                c = hip + (hip - knee).normalized() * (-t * (knee - hip).length)
            fk = kb if t < 1.0 else LEG_SCALE[fr.body] * (0.95 if fr.body == "feminine" else 1.0)
            if fr.body == "feminine" and t < 0.6:
                fk = LEG_SCALE[fr.body]                          # (fuller thighs)
            rings.append(section(c, UP, Vector((1, 0, 0)), FRONT, W * fk, F * fk, B * fk, 10, p=2.3,
                                 bumps=[(a, s, m * fk) for (a, s, m) in bumps]))
        polys += loft(rings)
    rings = []
    for (z, W, F, B, bumps) in PELVIS[fr.body]:
        c = Vector((0, -0.045 if fr.body == "masculine" else -0.06, z))
        rings.append(section(c, UP, Vector((1, 0, 0)), FRONT, W, F, B, 20, p=2.2, bumps=bumps))
    polys += loft(rings)
    return polys


def feet(fr):
    polys = []
    L = 0.23 if fr.body == "masculine" else 0.21
    k = 1.18 if fr.body == "masculine" else 1.05
    for side in (".L", ".R"):
        ank = fr.bone("Foot" + side)[0]
        # the ankle, from inside the leg's end down into the foot
        rings = [section(Vector((ank.x, ank.y, z)), UP, Vector((1, 0, 0)), FRONT, r * k, r * k, r * k, 10, p=2.2)
                 for z, r in ((0.16, 0.034), (0.11, 0.036), (0.07, 0.04))]
        polys += loft(rings)
        # (s along the foot: 0 heel .. 1 toe tip, top height, half-width, toe block from 0.8)
        prof = [(-0.02, 0.05, 0.03), (0.06, 0.075, 0.038), (0.25, 0.085, 0.041), (0.5, 0.06, 0.045), (0.72, 0.042, 0.047),
                (0.8, 0.036, 0.046), (0.83, 0.038, 0.047), (0.95, 0.032, 0.044), (1.0, 0.024, 0.04)]
        rings = []
        for (s, h, w) in prof:
            y = ank.y + 0.05 - s * L
            c = Vector((ank.x, y, h * k * 0.5))
            rings.append(section(c, FRONT, Vector((1, 0, 0)), UP, w * k, h * k * 0.5, h * k * 0.5, 8, p=3.0))
        polys += loft(rings)
    return polys


# ---------------------------------------------------------------- painted shading (vertex colours)

def shade(body, p):
    """A multiplier (0..1) on the skin tone at p: darker in the creases that make the flat planes read as muscle."""
    g = lambda d, s: math.exp(-(d / s) ** 2)
    m = 1.0
    front = p.y < -0.07
    back = p.y > -0.01
    ax = abs(p.x)
    if body == "masculine":
        if front and 0.015 < ax < 0.15:
            m -= 0.22 * g(p.z - 1.297, 0.012)                      # under the pecs
        if front and ax < 0.014 and 1.29 < p.z < 1.41:
            m -= 0.1                                                # the sternum line
        if front and ax < 0.012 and 1.03 < p.z < 1.28:
            m -= 0.12                                               # between the abs
        if front and ax < 0.065:
            for z in (1.115, 1.185, 1.245):
                m -= 0.1 * g(p.z - z, 0.006)
        if ax > 0.12 and 1.05 < p.z < 1.2 and abs(p.x) < 0.2:
            m -= 0.08                                               # obliques
    else:
        if front and 0.015 < ax < 0.14:
            m -= 0.18 * g(p.z - 1.282, 0.012)                       # under the chest
        if front and ax < 0.01 and 1.15 < p.z < 1.26:
            m -= 0.08
        if 0.09 < ax < 0.16 and 1.13 < p.z < 1.24:
            m -= 0.08                                               # the waist
    if front and 0.02 < ax < 0.15 and abs(p.y) < 0.2:
        m -= 0.14 * g(p.z - (1.43 if body == "masculine" else 1.428), 0.008)      # under the collarbones
    if back and ax < 0.13 and p.z > 1.28:
        m -= 0.15 * g(ax - 0.04, 0.01) * (1.0 if 1.3 < p.z < 1.43 else 0.0)        # shoulder blades' inner edge
        m -= 0.12 * g(p.z - 1.32, 0.01) * (1.0 if 0.02 < ax < 0.11 else 0.0)        # ... and lower edge
    return max(0.55, m)


def build_object(name, polys, mat_of, coll, body):
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    bm = bmesh.new()
    index = {}
    mats = []
    for poly in polys:
        vs = []
        for v in poly:
            k = (round(v.x, 5), round(v.y, 5), round(v.z, 5))
            if k not in index:
                index[k] = bm.verts.new(v)
            vs.append(index[k])
        if len(set(vs)) < 3:
            continue
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        m = mat_of(sum(poly, Vector()) / len(poly))
        if m not in mats:
            mats.append(m)
        f.material_index = mats.index(m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(MATS[m])
    for p in me.polygons:
        p.use_smooth = False
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, v in enumerate(me.vertices):
        s = shade(body, ob.matrix_world @ v.co) if name.endswith(("Torso", "Arms", "Legs")) else 1.0
        ca.data[i].color = (s, s, s, 1.0)
    return ob


MATS = {}


def make_materials():
    for key, col in (("Skin", SKIN), ("Underwear", UNDER)):
        m = bpy.data.materials.new("BaseBody_" + key)
        m.use_nodes = True
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        mix.inputs[6].default_value = (*lin(col), 1.0)
        nt.links.new(attr.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.85
        m.diffuse_color = (*lin(col), 1.0)
        MATS[key] = m


def build_frame(fr, coll):
    stats = {}
    A = fr.body == "masculine"
    tp, join = torso(fr)
    tube = lambda c: "Underwear" if (not A and TUBE[0] - 0.004 <= c.z <= TUBE[1] + 0.004 and abs(c.x) < 0.17) else "Skin"
    obs = [build_object("Body_Torso", tp, tube, coll, fr.body)]
    ap = arm(fr, ".L") + arm(fr, ".R")
    obs.append(build_object("Body_Arms", ap, lambda c: "Skin", coll, fr.body))
    hp = hand(fr, ".L") + hand(fr, ".R")
    obs.append(build_object("Body_Hands", hp, lambda c: "Skin", coll, fr.body))
    lp = legs(fr)
    mid = fr.bone("UpperLeg.L")[0].z + (fr.bone("UpperLeg.L")[1].z - fr.bone("UpperLeg.L")[0].z) * BOXER_THIGH
    obs.append(build_object("Body_Legs", lp, lambda c: "Underwear" if c.z > mid else "Skin", coll, fr.body))
    obs.append(build_object("Body_Feet", feet(fr), lambda c: "Skin", coll, fr.body))
    for ob in obs:
        ob.name = "%s_%s" % ("A" if A else "B", ob.name)
        stats[ob.name] = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    return obs, stats


# ---------------------------------------------------------------- default heads, current bodies

def import_glb(path, coll):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        for c in o.users_collection:
            c.objects.unlink(o)
        coll.objects.link(o)
    return [o for o in new if o.type == "MESH"]


def default_head(body):
    parts = json.load(open(os.path.join(REPO, "data", "character_parts.json")))
    m = parts["legacy_heads"]["%s_casual_head" % body[0]]
    man = json.load(open(os.path.join(REPO, "assets", "gear", "appearance", "manifest.json")))["pieces"]
    return [os.path.join(REPO, man[m[k]]["glb"].replace("res://", "")) for k in ("head", "hair", "brows") if m.get(k)]


def current_bodies(body, tmp):
    """The base bodies as committed (the game's current ones), from git."""
    out = []
    for slot in ("torso", "legs", "feet"):
        rel = "assets/gear/clothing/%s/base_%s.glb" % (body, slot)
        dst = os.path.join(tmp, "%s_%s.glb" % (body, slot))
        data = subprocess.check_output(["git", "-C", REPO, "show", "HEAD:" + rel])
        if data.startswith(b"version https://git-lfs"):             # (stored in LFS: the pointer -> the file)
            data = subprocess.check_output(["git", "-C", REPO, "lfs", "smudge"], input=data)
        with open(dst, "wb") as f:
            f.write(data)
        out.append(dst)
    return out


# ---------------------------------------------------------------- review render

def label(text, loc, size, coll):
    cu = bpy.data.curves.new("L_" + text, "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    ob = bpy.data.objects.new("L_" + text, cu)
    ob.location = loc
    ob.rotation_euler = (math.radians(90), 0, 0)
    coll.objects.link(ob)
    m = bpy.data.materials.new("LabelMat")
    m.use_nodes = True
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.9, 0.9, 0.9, 1)
    out = next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL")
    m.node_tree.links.new(em.outputs[0], out.inputs[0])
    cu.materials.append(m)


def review(groups):
    """groups: [(row label, [(column label, [objects])])] -> the comparison render."""
    sc = bpy.context.scene
    view = bpy.data.collections.new("Review")
    sc.collection.children.link(view)
    # per view: current and new side by side (T-pose figures are ~1.7 m wide from the front, narrow from the side)
    views = [("front", 0.0, 1.8), ("side", 90.0, 0.7), ("back", 180.0, 1.8), ("3/4", 35.0, 1.6)]
    span = sum(w for _, _, w in views) * 2 + 0.3 * (len(views) - 1)
    for r, (row, cols) in enumerate(groups):
        z0 = -r * 2.35
        label(row, Vector((-span / 2 - 0.05, -1, z0 + 1.0)), 0.16, view)
        x0 = -span / 2
        for vname, deg, w in views:
            for (name, objs) in cols:
                x = x0 + w / 2
                x0 += w
                em = bpy.data.objects.new("V_%s_%s_%d" % (name, vname, r), None)
                view.objects.link(em)
                em.location = (x, 0, z0)
                em.rotation_euler = (0, 0, math.radians(deg))
                for o in objs:
                    c = o.copy()
                    view.objects.link(c)
                    c.parent = em
                label("%s, %s" % (name, vname), Vector((x, -1, z0 + 1.98)), 0.07, view)
            x0 += 0.3
    for c in bpy.data.collections:
        if c.name not in ("Review",):
            c.hide_render = True
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span + 0.9
    cam.location = (0, -12, -0.2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sc.collection.objects.link(sun)
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(60), math.radians(10), math.radians(-25))
    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", "SUN"))
    sc.collection.objects.link(fill)
    fill.data.energy = 1.0
    fill.rotation_euler = (math.radians(70), 0, math.radians(160))
    sc.world = bpy.data.worlds.new("W")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.05, 0.055, 0.06, 1)
    bg.inputs["Strength"].default_value = 1.0
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.render.resolution_x = 3840
    sc.render.resolution_y = int(3840 * 4.75 / (span + 0.9))
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = OUT_PNG
    bpy.ops.render.render(write_still=True)


# ---------------------------------------------------------------- main

def main():
    stats = {}
    keep = {}
    tmp = tempfile.mkdtemp(prefix="bb2_")
    frames = {}
    for body in ("masculine", "feminine"):
        fr = Frame(body)
        frames[body] = (fr.b, fr.face)
    G.reset_scene()
    make_materials()
    rows = []
    for body in ("masculine", "feminine"):
        letter = "A" if body == "masculine" else "B"
        coll = bpy.data.collections.new("BaseBody_" + letter)
        bpy.context.scene.collection.children.link(coll)
        fr = Frame.__new__(Frame)
        fr.body = body
        fr.b, fr.face = frames[body]
        skin = [v for k, ps in fr.face.items() if k.startswith("Skin") for p in ps for v in p]
        fr.face_low = min(v.z for v in skin)
        fr.neck = fr.b["Neck"][0]
        obs, st = build_frame(fr, coll)
        stats.update(st)
        heads = bpy.data.collections.new("DefaultHead_" + letter)
        bpy.context.scene.collection.children.link(heads)
        head_objs = []
        for p in default_head(body):
            head_objs += import_glb(p, heads)
        cur = bpy.data.collections.new("CurrentBody_" + letter)
        bpy.context.scene.collection.children.link(cur)
        cur_objs = []
        for p in current_bodies(body, tmp):
            cur_objs += import_glb(p, cur)
        rows.append(("Frame %s" % letter, [("Current", cur_objs + head_objs), ("New", obs + head_objs)]))
    total = {b: sum(v for k, v in stats.items() if k.startswith(b + "_")) for b in ("A", "B")}
    print("[base_bodies_v2] tris", stats, "total", total)
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    review(rows)
    # the .blend keeps the sculpt and the reference heads; the review copies and the current bodies go
    for c in list(bpy.data.collections):
        if c.name.startswith(("Review", "CurrentBody_")):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(c)
    for c in bpy.data.collections:
        c.hide_render = False
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("[base_bodies_v2] ->", OUT_BLEND, OUT_PNG)


main()
