## Bare base bodies v2 (STAGE 1: model + review render only -- not rigged, not in the game yet).
## Sculpted from scratch for both frames in the packs' character space (Blender metres, +Z up, facing -Y, T-pose) on the
## shared humanoid skeleton's own joint positions (read from the pack rig), so they can be rigged cleanly later:
##   Frame A (masculine) and Frame B (feminine), each as separate region pieces with matching cut lines --
##   Body_Torso (waist up to the neck: it meets the existing faces' neck), Body_Arms (shoulder to wrist),
##   Body_Hands (wrist to fingertips), Body_Legs (pelvis with the underwear, to the ankles), Body_Feet (ankle down)
## Chunky flat-shaded low poly like the Quaternius heads and pack outfits: dense lofted cross-sections whose muscle
## definition is modelled as displaced planes (torso_relief: the pec shelf, sternum, ab segments, serratus,
## obliques, lats, shoulder blades and the spine groove, the collarbone ridge; Frame B's chest under the tube top),
## the deltoid capping over the shoulder into thick biceps / triceps, legs with quad mass, inner thigh, kneecaps,
## calves and glutes, larger hands (knuckles, palm, thenar pad, fingers in loose groups, a three-part thumb) and feet
## (heel, arch, toe block). Underwear modelled in: Frame A boxer shorts, Frame B tube top + boxer shorts. Painted
## shading as vertex colours (Col: a multiplier on the skin) in the creases between those planes, strong enough to
## read at the game's camera distance. The skin is the default head's own Skin material (read from its GLB), so
## body and head are one colour.
## Writes assets/characters/base_bodies/base_bodies_v2.blend and two review renders:
##   assets/renders/gear/base_body_v2_stage1c.png        front / side / back / three-quarter of both frames, the
##                                                        CURRENT base bodies (as committed) beside the new ones
##   assets/renders/gear/base_body_v2_stage1c_lower.png  as the game camera sees them (4 m away, 70 deg field of
##                                                        view, 1080p), cropped and shown at 2x: the torsos (front,
##                                                        3/4, back) and from the waist down (side, back)
## both with the default heads (face, hair, brows).
## Run (the packs must be in assets/packs/):
##   blender -b --factory-startup --python tools/blender/build_base_bodies_v2.py
import bpy, bmesh, json, math, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "gear"))
from mathutils import Vector
import numpy as np
import gear_lib as G
import clothing_lib as C

REPO = G.REPO
OUT_BLEND = os.path.join(REPO, "assets", "characters", "base_bodies", "base_bodies_v2.blend")
OUT_PNG = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_stage1c.png")
OUT_TORSO = os.path.join(REPO, "assets", "renders", "gear", "base_body_v2_stage1c_lower.png")
UNDER = (0.2, 0.2, 0.21)
FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))
X = Vector((1, 0, 0))


def lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def smooth(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def gauss(d, s):
    return math.exp(-(d / s) ** 2)


# ---------------------------------------------------------------- cross-sections and lofts

def section(c, side, fwd, W, F, B, n, p=2.6, bumps=()):
    """`n` points round centre `c` in the plane of `side` / `fwd`: W the half-width along side, F / B the depth along
    +fwd / -fwd (a superellipse, exponent p: boxier as p grows). bumps: (angle, spread, amount) pushes outwards
    (angle 0 = fwd, +90 deg = side). Point i is at angle 2 pi i / n."""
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


def interp(table, z, cols):
    """Columns `cols` of a table of (z, ...) rows at z, smoothly between rows."""
    if z <= table[0][0]:
        return [table[0][c] for c in cols]
    for r0, r1 in zip(table, table[1:]):
        if z <= r1[0]:
            t = smooth(0.0, 1.0, (z - r0[0]) / (r1[0] - r0[0]))
            return [r0[c] + (r1[c] - r0[c]) * t for c in cols]
    return [table[-1][c] for c in cols]


# ---------------------------------------------------------------- the frames

class Frame:
    def __init__(self, body):
        G.reset_scene()
        self.body = body
        self.A = body == "masculine"
        rig = C.Rig(body)
        rig.part("Casual", "Body")
        self.b = {k: (h.copy(), t.copy()) for k, (h, t) in rig.bones.items()}
        self.face = C.face_pieces(body)
        skin = [v for k, ps in self.face.items() if k.startswith("Skin") for p in ps for v in p]
        self.face_low = min(v.z for v in skin)
        self.neck = self.b["Neck"][0]

    def bone(self, name):
        return self.b[name]


## Torso: (z, half-width, front depth, back depth) round the spine. The top widens to the acromion (the shoulder's
## edge, at the deltoid's height) and slopes up (trapezius) into the faces' neck.
TORSO = {
    "masculine": [
        (0.985, 0.135, 0.088, 0.088), (1.03, 0.138, 0.092, 0.09), (1.09, 0.142, 0.096, 0.09), (1.15, 0.148, 0.1, 0.093),
        (1.21, 0.156, 0.104, 0.097), (1.265, 0.166, 0.108, 0.101), (1.3, 0.176, 0.108, 0.105), (1.345, 0.186, 0.11, 0.108),
        (1.385, 0.193, 0.108, 0.108), (1.415, 0.197, 0.1, 0.102), (1.44, 0.198, 0.088, 0.092), (1.46, 0.192, 0.074, 0.08),
        (1.478, 0.172, 0.064, 0.07), (1.49, 0.13, 0.058, 0.062), (1.502, 0.088, 0.054, 0.056)],
    "feminine": [
        (1.1, 0.118, 0.082, 0.086), (1.145, 0.11, 0.078, 0.08), (1.19, 0.11, 0.08, 0.08), (1.235, 0.118, 0.085, 0.083),
        (1.275, 0.128, 0.088, 0.087), (1.31, 0.136, 0.09, 0.09), (1.345, 0.142, 0.09, 0.092), (1.378, 0.147, 0.088, 0.093),
        (1.41, 0.152, 0.084, 0.089), (1.438, 0.156, 0.076, 0.082), (1.46, 0.15, 0.066, 0.072), (1.478, 0.134, 0.058, 0.064),
        (1.495, 0.1, 0.054, 0.058), (1.515, 0.068, 0.051, 0.054), (1.53, 0.056, 0.05, 0.052)],
}
## extra ring heights so the relief's edges land on rings (ab grooves, the pec shelf, collarbones, shoulder blades)
TORSO_EDGES = {"masculine": [1.105, 1.17, 1.235, 1.288, 1.298, 1.32, 1.43, 1.448, 1.456],
               "feminine": [1.27, 1.282, 1.395, 1.4, 1.428, 1.444]}
TUBE = (1.27, 1.395)
SPINE_Y = -0.042


def neck_join(fr):
    """Where the torso meets the faces' neck: 1 cm above the Neck bone's head, or 1.2 cm above the face's lowest
    skin if that's higher (Frame B's faces end higher)."""
    return max(fr.neck.z + 0.01, fr.face_low + 0.012)


def torso_relief(body, q):
    """The torso's muscle planes: how far (m) the surface at q stands out from the base section (negative: a groove)."""
    ax, z = abs(q.x), q.z
    dy = q.y - SPINE_Y
    a = math.atan2(ax, -dy)                     # 0 front, pi/2 side, pi back
    front = smooth(0.2, 0.6, math.cos(a))
    back = smooth(0.2, 0.6, -math.cos(a))
    d = 0.0
    if body == "masculine":
        # pec shelf: a raised plate with a sharp lower edge, lifting off the sternum
        d += 0.017 * front * smooth(1.288, 1.298, z) * (1 - smooth(1.38, 1.43, z)) * smooth(0.012, 0.024, ax) * (1 - smooth(0.13, 0.17, ax))
        d -= 0.004 * front * (1 - smooth(0.008, 0.014, ax)) * smooth(1.29, 1.3, z) * (1 - smooth(1.41, 1.43, z))
        # ab segments: three rows each side of the centre line, grooves between
        if 1.02 < z < 1.285 and ax < 0.085:
            d += 0.006 * front
            d -= 0.007 * front * (1 - smooth(0.007, 0.013, ax))
            for zg in (1.105, 1.17, 1.235):
                d -= 0.006 * front * gauss(z - zg, 0.006)
            d -= 0.005 * front * gauss(ax - 0.078, 0.006)
        # serratus fingers, then the obliques above the hips
        if 0.1 < ax < 0.18:
            for zf in (1.2, 1.24, 1.28):
                d += 0.005 * smooth(0.5, 0.9, a) * (1 - smooth(1.6, 1.9, a)) * gauss(z - zf - (ax - 0.13) * 0.4, 0.011)
        d += 0.007 * smooth(0.9, 1.2, a) * (1 - smooth(1.9, 2.2, a)) * smooth(1.03, 1.06, z) * (1 - smooth(1.12, 1.16, z))
        # lats
        d += 0.008 * smooth(1.8, 2.1, a) * (1 - smooth(2.5, 2.8, a)) * smooth(1.22, 1.26, z) * (1 - smooth(1.37, 1.42, z))
        blade, spine, collar = 0.009, 0.006, 0.006
    else:
        # the chest under the tube top
        d += 0.03 * front * gauss(z - 1.332, 0.034) * gauss(ax - 0.068, 0.045) * smooth(1.268, 1.285, z)
        d += 0.003 * (1.0 if TUBE[0] <= z <= TUBE[1] else 0.0)
        d -= 0.003 * front * (1 - smooth(0.007, 0.013, ax)) * smooth(1.14, 1.16, z) * (1 - smooth(1.25, 1.27, z))
        blade, spine, collar = 0.006, 0.004, 0.004
    # shoulder blades: raised plates with a sharp inner and lower edge
    d += blade * back * smooth(0.032, 0.042, ax) * (1 - smooth(0.11, 0.13, ax)) * smooth(1.315, 1.33, z) * (1 - smooth(1.42, 1.45, z))
    # the spine groove
    d -= spine * back * (1 - smooth(0.008, 0.014, ax)) * smooth(1.0, 1.05, z) * (1 - smooth(1.44, 1.47, z))
    # collarbone ridge, a dip under it
    zc = 1.452 if body == "masculine" else 1.444
    d += collar * front * gauss(z - zc, 0.006) * smooth(0.018, 0.03, ax) * (1 - smooth(0.15, 0.18, ax))
    d -= 0.6 * collar * front * gauss(z - zc + 0.016, 0.006) * smooth(0.02, 0.03, ax) * (1 - smooth(0.14, 0.16, ax))
    return d


def torso(fr):
    n = 24
    rows = TORSO[fr.body]
    zs = sorted(set([round(rows[0][0] + 0.04 * i, 4) for i in range(int((rows[-1][0] - rows[0][0]) / 0.04) + 1)]
                    + [r[0] for r in rows] + TORSO_EDGES[fr.body]))
    zs = [z for z in zs if rows[0][0] <= z <= rows[-1][0]]
    rings = []
    for z in zs:
        W, F, B = interp(rows, z, (1, 2, 3))
        c = Vector((0.0, SPINE_Y, z))
        pts = section(c, X, FRONT, W, F, B, n, p=2.7)
        out = []
        for q in pts:
            h = Vector((q.x - c.x, q.y - c.y, 0.0))
            out.append(q + h.normalized() * torso_relief(fr.body, q) if h.length > 1e-6 else q)
        rings.append(out)
    # the neck: rises straight up into the faces' neck, centred over the shoulders (their own neck ring)
    join = neck_join(fr)
    ring = C.neck_ring(fr.face, fr.neck, join, n=n)
    tuck = [q - Vector((q.x - fr.neck.x, q.y - fr.neck.y, 0)).normalized() * 0.003
            for q in C.neck_ring(fr.face, fr.neck, join + 0.014, n=n)]
    base = [Vector((fr.neck.x + (r.x - fr.neck.x) * 1.12, fr.neck.y + (r.y - fr.neck.y) * 1.12,
                    rows[-1][0] + (join - rows[-1][0]) * 0.45)) for r in ring]
    rings += [base, ring, tuck]
    return loft(rings, cap_start=True, cap_end=False)


## Arms, along the bones (t: 0 shoulder joint .. 1 elbow .. 2 wrist; negative = into the torso): half-height (up /
## down), front depth, back depth, bumps (0 = front). Frame A: thick, muscular; Frame B: ARM_B of it, toned. The
## deltoid is broad front-to-back and only a little higher than the shoulder's edge, so it caps over it smoothly.
ARM = [
    (-0.3, 0.04, 0.045, 0.045, ()),
    (-0.15, 0.046, 0.058, 0.058, ()),
    (0.02, 0.05, 0.066, 0.066, ()),
    (0.2, 0.05, 0.064, 0.062, ()),
    (0.38, 0.05, 0.062, 0.06, ((0.0, 0.55, 0.01), (math.pi, 0.6, 0.008))),       # biceps / triceps
    (0.58, 0.048, 0.06, 0.058, ((0.0, 0.5, 0.012), (math.pi, 0.6, 0.008))),
    (0.78, 0.043, 0.05, 0.052, ((math.pi, 0.6, 0.006),)),
    (0.96, 0.037, 0.041, 0.044, ((math.pi, 0.35, 0.006),)),                       # elbow
    (1.12, 0.042, 0.046, 0.044, ((math.radians(60), 0.6, 0.006),)),              # forearm
    (1.35, 0.039, 0.042, 0.039, ()),
    (1.6, 0.032, 0.036, 0.032, ()),
    (1.85, 0.025, 0.031, 0.028, ()),
    (2.0, 0.021, 0.029, 0.026, ()),                                                 # wrist
    (2.04, 0.02, 0.028, 0.025, ()),
]
ARM_B = (0.8, 0.5)               # Frame B: size, muscle bumps


def arm(fr, side):
    sh, el = fr.bone("UpperArm" + side)
    _, wr = fr.bone("LowerArm" + side)
    L1 = (el - sh).length
    k, kb = (1.0, 1.0) if fr.A else ARM_B
    rings = []
    for (t, W, F, B, bumps) in ARM:
        if t < 0:
            c, axis = sh + (el - sh).normalized() * (t * L1), el - sh
        elif t <= 1.0:
            c, axis = sh.lerp(el, t), el - sh
        else:
            c, axis = el.lerp(wr, t - 1.0), wr - el
        a = axis.normalized()
        up = (UP - a * UP.dot(a)).normalized()
        fwd = (FRONT - a * FRONT.dot(a)).normalized()
        lift = 0.006 * smooth(-0.2, 0.0, t) * (1 - smooth(0.2, 0.4, t))      # (the deltoid's crown)
        rings.append(section(c + up * lift, up, fwd, W * k, F * k, B * k, 12, p=2.2,
                             bumps=[(an, s, m * k * kb) for (an, s, m) in bumps]))
    return loft(rings)


HAND_SIZE = {"masculine": 1.22, "feminine": 1.2}      # cross-sections vs the first sculpt (~20 % larger hands)


def hand(fr, side):
    """Palm from the wrist past the knuckles (knuckle ridges on the back, a thenar pad under the thumb), four fingers
    in loose groups along their bones (tips a little past the bone ends), a three-part thumb."""
    sgn = 1.0 if side == ".L" else -1.0
    wr = fr.bone("Hand" + side)[0]
    S = HAND_SIZE[fr.body] * (1.0 if fr.A else 0.9)
    chains = {}
    for name in fr.b:
        if name.endswith(side) and name[:-2].rstrip("0123456789") in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
            chains.setdefault(name[:-2].rstrip("0123456789"), []).append(name)
    joints = {}
    for f, names in chains.items():
        names.sort()
        pts = [fr.b[n][0] for n in names] + [fr.b[names[-1]][1]]
        if names[-1] + "_end" in fr.b:
            pts.append(fr.b[names[-1] + "_end"][1])
        joints[f] = pts
    polys = []
    fy = {f: joints[f][0].y for f in ("Index", "Middle", "Ring", "Pinky")}
    kx = sum(abs(joints[f][0].x) for f in fy) / 4 * sgn
    r_f = 0.0105 * S
    half_w = abs(fy["Index"] - fy["Pinky"]) / 2 + r_f * 1.05
    cy = (fy["Index"] + fy["Pinky"]) / 2
    ax = Vector((sgn, 0, 0))
    rings = []
    for t, wf, th in ((-0.04, 0.66, 0.85), (0.2, 0.82, 0.95), (0.45, 0.95, 1.0), (0.75, 1.0, 0.98), (1.0, 1.0, 0.9), (1.07, 0.96, 0.72)):
        x = wr.x + (kx - wr.x) * t
        c = Vector((x, cy + 0.008 * (1 - t), wr.z + 0.001))
        pts = section(c, UP, FRONT, 0.0165 * S * th, half_w * wf, half_w * wf, 10, p=3.2)
        out = []
        for q in pts:
            # knuckle ridges on the back of the hand
            if q.z > c.z and 0.9 <= t <= 1.0:
                q = q + UP * 0.0035 * max(gauss(q.y - fy[f], 0.008) for f in fy)
            # the thenar pad: the palm swells under the thumb
            if q.z < c.z and q.y < cy:
                q = q + Vector((0, -0.004, -0.006)) * gauss(t - 0.3, 0.2) * smooth(0.0, 0.03, cy - q.y)
            out.append(q)
        rings.append(out)
    polys += loft(rings)
    for f in ("Index", "Middle", "Ring", "Pinky"):
        js = joints[f]
        tip = js[-1] + (js[-1] - js[-2]).normalized() * 0.008 * S
        pts = [js[0] - ax * 0.014] + js[1:] + [tip]
        rings = []
        for i, p in enumerate(pts):
            t = i / (len(pts) - 1)
            a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            up = (UP - a * UP.dot(a)).normalized()
            r = r_f * (1 - 0.22 * t) * (0.88 if f == "Pinky" else 1.0)
            rings.append(section(p, up, a.cross(up).normalized(), r * 0.92, r, r, 6, p=2.4))
        polys += loft(rings, cap_start=False)
    js = joints["Thumb"]
    base = js[0].lerp(wr, 0.4)
    tip = js[-1] + (js[-1] - js[-2]).normalized() * 0.006 * S
    pts = [base, js[0].lerp(base, 0.4)] + js[1:] + [tip]
    rings = []
    for i, p in enumerate(pts):
        t = i / (len(pts) - 1)
        a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        up = (UP - a * UP.dot(a)).normalized()
        r = 0.0135 * S * (1.25 - 0.55 * t)
        rings.append(section(p, up, a.cross(up).normalized(), r * 0.9, r, r, 6, p=2.3))
    polys += loft(rings)
    return polys


## Legs (t: 0 hip joint .. 1 knee .. 2 ankle; negative = up into the pelvis): half-width, front, back depth, bumps
## (angle, spread, amount; "in" angles are towards the body's midline, mirrored per leg). Frame A: muscular -- quad
## mass, inner thigh, the teardrop over the knee, kneecaps, a two-headed calf. Frame B: LEG_B of it, toned.
LEG = [
    (-0.12, 0.055, 0.055, 0.06, ()),
    (0.05, 0.106, 0.1, 0.096, (("in", 90, 0.5, 0.008), ("", 180, 0.6, 0.004))),
    (0.25, 0.104, 0.102, 0.096, (("", 0, 0.6, 0.016), ("in", 90, 0.5, 0.014))),
    (0.45, 0.095, 0.098, 0.088, (("", 0, 0.6, 0.017), ("in", 90, 0.5, 0.011))),
    (0.65, 0.082, 0.087, 0.075, (("", 0, 0.6, 0.013), ("in", 45, 0.4, 0.013))),
    (0.82, 0.06, 0.074, 0.062, (("in", 40, 0.4, 0.014),)),
    (0.93, 0.058, 0.064, 0.056, (("", 0, 0.35, 0.012),)),           # kneecap
    (0.98, 0.055, 0.06, 0.055, (("", 0, 0.35, 0.01),)),
    (1.04, 0.052, 0.05, 0.056, ()),
    (1.15, 0.055, 0.05, 0.068, (("", 180, 0.5, 0.012), ("in", 145, 0.4, 0.01))),   # calf
    (1.3, 0.056, 0.048, 0.07, (("", 180, 0.5, 0.014), ("in", 145, 0.4, 0.008))),
    (1.45, 0.048, 0.045, 0.056, ()),
    (1.62, 0.041, 0.04, 0.045, ()),
    (1.78, 0.036, 0.037, 0.039, ()),
    (1.9, 0.034, 0.035, 0.036, ()),
]
LEG_B = {"thigh": (0.96, 0.95, 1.0), "lower": 0.86, "bumps": 0.55}
## The thighs' outline in front view (t: (outer x, inner x), m from the midline), replacing the table's width: Frame
## A's outer line runs straight from the compact pelvis (no wider than the waist) down to the knee, its mass to the
## front quad and the inner thigh; Frame B's keeps her hip curve, flush with the pelvis (no flare).
THIGH = {
    "masculine": {-0.12: (0.118, 0.03), 0.05: (0.145, 0.006), 0.25: (0.152, 0.014), 0.45: (0.16, 0.03), 0.65: (0.168, 0.048)},
    "feminine": {-0.12: (0.11, 0.03), 0.05: (0.172, 0.006), 0.25: (0.168, 0.012), 0.45: (0.158, 0.026), 0.65: (0.15, 0.04)},
}
## pelvis with the boxers: z, half-width, front, back, glute bump; a fold under the glutes
PELVIS = {
    "masculine": [(0.86, 0.118, 0.07, 0.078, 0.0), (0.9, 0.142, 0.088, 0.094, 0.012), (0.95, 0.145, 0.094, 0.102, 0.016),
                  (0.99, 0.143, 0.098, 0.1, 0.008), (1.025, 0.149, 0.103, 0.1, 0.0), (1.055, 0.151, 0.106, 0.1, 0.0)],
    "feminine": [(0.92, 0.14, 0.074, 0.094, 0.008), (0.96, 0.165, 0.086, 0.108, 0.022), (1.0, 0.174, 0.09, 0.114, 0.024),
                 (1.05, 0.168, 0.09, 0.112, 0.01), (1.11, 0.126, 0.084, 0.092, 0.0), (1.15, 0.114, 0.081, 0.084, 0.0)],
}
BOXER_THIGH = 0.33


def legs(fr):
    polys = []
    for side in (".L", ".R"):
        sgn = 1.0 if side == ".L" else -1.0
        hip, knee = fr.bone("UpperLeg" + side)
        _, ank = fr.bone("LowerLeg" + side)
        rings = []
        for (t, W, F, B, bumps) in LEG:
            if t < 0:
                c = hip + (hip - knee).normalized() * (-t * (knee - hip).length)
            elif t <= 1.0:
                c = hip.lerp(knee, t)
            else:
                c = knee.lerp(ank, t - 1.0)
            kw = kf = kbk = 1.0
            kbump = 1.0
            if not fr.A:
                if t < 1.0:
                    kw, kf, kbk = LEG_B["thigh"]
                else:
                    kw = kf = kbk = LEG_B["lower"]
                kbump = LEG_B["bumps"]
            if t in THIGH[fr.body]:
                outer, inner = THIGH[fr.body][t]
                c = Vector((sgn * (outer + inner) / 2, c.y, c.z))
                W, kw = (outer - inner) / 2, 1.0
            bb = []
            for (kind, deg, spread, amt) in bumps:
                ang = math.radians(deg)
                if kind == "in":                    # towards the midline: -x for the left leg (angle -90 = -x)
                    ang = -ang * sgn
                bb.append((ang, spread, amt * kbump))
            rings.append(section(c, X, FRONT, W * kw, F * kf, B * kbk, 12, p=2.3, bumps=bb))
        polys += loft(rings)
    rings = []
    for (z, W, F, B, glute) in PELVIS[fr.body]:
        c = Vector((0, -0.045 if fr.A else -0.06, z))
        rings.append(section(c, X, FRONT, W, F, B, 24, p=2.2,
                             bumps=((math.radians(148), 0.32, glute), (math.radians(-148), 0.32, glute),
                                    (math.pi, 0.14, -0.6 * glute))))                 # two glutes, the cleft between
    polys += loft(rings)
    return polys


## Feet (s: 0 heel .. 1 toe tip): top height, half-width; the arch lifts the inner sole, a groove before the toe block
FOOT = [(0.0, 0.045, 0.028), (0.06, 0.07, 0.036), (0.18, 0.09, 0.041), (0.35, 0.08, 0.045), (0.5, 0.062, 0.048),
        (0.65, 0.05, 0.05), (0.76, 0.044, 0.051), (0.79, 0.038, 0.05), (0.82, 0.041, 0.051), (0.93, 0.036, 0.048),
        (1.0, 0.025, 0.042)]
FOOT_LEN = {"masculine": 0.255, "feminine": 0.235}


def feet(fr):
    polys = []
    k = 1.0 if fr.A else 0.92
    L = FOOT_LEN[fr.body]
    for side in (".L", ".R"):
        sgn = 1.0 if side == ".L" else -1.0
        ank = fr.bone("Foot" + side)[0]
        rings = [section(Vector((ank.x, ank.y, z)), X, FRONT, r * k, r * k, r * k, 12, p=2.2)
                 for z, r in ((0.17, 0.036), (0.075, 0.043))]
        polys += loft(rings)
        rings = []
        for (s, h, w) in FOOT:
            y = ank.y + 0.055 - s * L
            c = Vector((ank.x, y, h * k * 0.5))
            pts = section(c, X, UP, w * k, h * k * 0.5, h * k * 0.5, 8, p=3.0)
            out = []
            for q in pts:
                inner = (ank.x - q.x) * sgn > 0.008
                if inner and q.z < h * k * 0.3:
                    q = q + UP * 0.013 * gauss(s - 0.45, 0.13)          # the arch
                out.append(q)
            rings.append(out)
        polys += loft(rings)
    return polys


# ---------------------------------------------------------------- painted shading (vertex colours)

def shade(body, part, p):
    """A multiplier (0..1) on the skin at p: darker in the creases between the modelled planes, strong enough to read
    at the game camera's distance."""
    m = 1.0
    ax, z = abs(p.x), p.z
    if part == "Torso":
        dy = p.y - SPINE_Y
        a = math.atan2(ax, -dy)
        front = smooth(0.2, 0.6, math.cos(a))
        back = smooth(0.2, 0.6, -math.cos(a))
        if body == "masculine":
            m -= 0.42 * front * gauss(z - 1.29, 0.011) * smooth(0.015, 0.03, ax) * (1 - smooth(0.14, 0.17, ax))   # under the pecs
            m -= 0.22 * front * (1 - smooth(0.008, 0.016, ax)) * smooth(1.03, 1.06, z) * (1 - smooth(1.4, 1.43, z))  # centre line
            if ax < 0.085:
                for zg in (1.105, 1.17, 1.235):
                    m -= 0.26 * front * gauss(z - zg, 0.007)                                                  # ab grooves
                m -= 0.18 * front * gauss(ax - 0.078, 0.007) * smooth(1.03, 1.06, z) * (1 - smooth(1.26, 1.29, z))
            if 0.1 < ax < 0.18:
                for zf in (1.22, 1.26):
                    m -= 0.14 * smooth(0.5, 0.9, a) * (1 - smooth(1.6, 1.9, a)) * gauss(z - zf - (ax - 0.13) * 0.4, 0.008)
            m -= 0.16 * smooth(0.9, 1.2, a) * (1 - smooth(1.9, 2.2, a)) * gauss(z - 1.025, 0.012)            # hip line
        else:
            m -= 0.34 * front * gauss(z - 1.272, 0.01) * smooth(0.015, 0.03, ax) * (1 - smooth(0.13, 0.16, ax))  # under the chest
            m -= 0.14 * front * (1 - smooth(0.007, 0.014, ax)) * smooth(1.14, 1.16, z) * (1 - smooth(1.25, 1.27, z))
            m -= 0.12 * smooth(1.1, 1.4, a) * (1 - smooth(1.8, 2.0, a)) * gauss(z - 1.17, 0.04)                  # the waist
        zc = 1.452 if body == "masculine" else 1.444
        m -= 0.28 * front * gauss(z - zc + 0.016, 0.007) * smooth(0.02, 0.03, ax) * (1 - smooth(0.14, 0.16, ax))  # under the collarbones
        m -= 0.3 * back * gauss(ax - 0.037, 0.007) * smooth(1.32, 1.34, z) * (1 - smooth(1.42, 1.45, z))          # shoulder blades
        m -= 0.26 * back * gauss(z - 1.322, 0.008) * smooth(0.035, 0.045, ax) * (1 - smooth(0.11, 0.13, ax))
        m -= 0.24 * back * (1 - smooth(0.007, 0.014, ax)) * smooth(1.02, 1.06, z) * (1 - smooth(1.44, 1.47, z))   # spine
    elif part == "Arms":
        sh = 0.15 if body == "masculine" else 0.12
        m -= 0.18 * gauss(ax - (sh + 0.085), 0.012) * smooth(-0.02, 0.0, p.z - 1.43)         # under the deltoid
        m -= 0.22 * gauss(ax - 0.334, 0.01) * smooth(0.0, 0.03, -(p.y + 0.06))                # the inside of the elbow
    elif part == "Legs":
        m -= 0.22 * gauss(z - (0.5 if body == "masculine" else 0.52), 0.012) * smooth(0.0, 0.03, -(p.y + 0.09))  # under the kneecaps
        m -= 0.16 * gauss(z - (0.6 if body == "masculine" else 0.62), 0.015) * smooth(0.0, 0.03, -(p.y + 0.09))  # over them
        m -= 0.14 * gauss(z - 0.84, 0.012) * smooth(0.0, 0.03, p.y + 0.0)                      # the glute fold
    elif part == "Feet":
        m -= 0.22 * gauss(p.z - 0.004, 0.01)                                                   # the sole's edge
    return max(0.45, m)


def build_object(name, part, polys, mat_of, coll, body):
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
        s = shade(body, part, ob.matrix_world @ v.co)
        ca.data[i].color = (s, s, s, 1.0)
    return ob


MATS = {}


def make_materials(head_skin):
    """Skin: the default head's own Skin material (its base colour, roughness, metallic) with the painted shading
    multiplied in; the underwear: plain dark neutral (same shading)."""
    b = next(n for n in head_skin.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    skin = (tuple(b.inputs["Base Color"].default_value), b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value)
    for key, (col, rough, metal) in (("Skin", skin), ("Underwear", ((*lin(UNDER), 1.0), 0.85, 0.0))):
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
        mix.inputs[6].default_value = col
        nt.links.new(attr.outputs["Color"], mix.inputs[7])
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.diffuse_color = col
        MATS[key] = m


def build_frame(fr, coll):
    stats = {}
    tube = lambda c: "Underwear" if (not fr.A and TUBE[0] - 0.004 <= c.z <= TUBE[1] + 0.004 and abs(c.x) < 0.17) else "Skin"
    obs = [build_object("Body_Torso", "Torso", torso(fr), tube, coll, fr.body)]
    obs.append(build_object("Body_Arms", "Arms", arm(fr, ".L") + arm(fr, ".R"), lambda c: "Skin", coll, fr.body))
    obs.append(build_object("Body_Hands", "Hands", hand(fr, ".L") + hand(fr, ".R"), lambda c: "Skin", coll, fr.body))
    mid = fr.bone("UpperLeg.L")[0].z + (fr.bone("UpperLeg.L")[1].z - fr.bone("UpperLeg.L")[0].z) * BOXER_THIGH
    obs.append(build_object("Body_Legs", "Legs", legs(fr), lambda c: "Underwear" if c.z > mid else "Skin", coll, fr.body))
    obs.append(build_object("Body_Feet", "Feet", feet(fr), lambda c: "Skin", coll, fr.body))
    for ob in obs:
        ob.name = "%s_%s" % ("A" if fr.A else "B", ob.name)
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
    """The base bodies the game uses now (as committed), from git."""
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


# ---------------------------------------------------------------- review renders

def label(text, loc, size, coll, rot=(math.radians(90), 0, 0), parent=None):
    cu = bpy.data.curves.new("L_" + text, "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    ob = bpy.data.objects.new("L_" + text, cu)
    ob.location = loc
    ob.rotation_euler = rot
    coll.objects.link(ob)
    if parent:
        ob.parent = parent
    m = bpy.data.materials.new("LabelMat")
    m.use_nodes = True
    em = m.node_tree.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (0.9, 0.9, 0.9, 1)
    out = next(n for n in m.node_tree.nodes if n.type == "OUTPUT_MATERIAL")
    m.node_tree.links.new(em.outputs[0], out.inputs[0])
    cu.materials.append(m)
    return ob


def stage(sc):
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
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    sc.view_settings.view_transform = "Standard"


def figure(view, objs, loc, deg, name):
    em = bpy.data.objects.new(name, None)
    view.objects.link(em)
    em.location = loc
    em.rotation_euler = (0, 0, math.radians(deg))
    for o in objs:
        c = o.copy()
        view.objects.link(c)
        c.parent = em
    return em


def review(groups):
    """groups: [(row label, [(column label, [objects])])] -> the full-figure comparison."""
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
                figure(view, objs, (x, 0, z0), deg, "V_%s_%s_%d" % (name, vname, r))
                label("%s, %s" % (name, vname), Vector((x, -1, z0 + 1.98)), 0.07, view)
            x0 += 0.3
    for c in bpy.data.collections:
        c.hide_render = c.name != "Review"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span + 0.9
    cam.location = (0, -12, -0.2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sc.render.resolution_x = 3840
    sc.render.resolution_y = int(3840 * 4.75 / (span + 0.9))
    sc.render.filepath = OUT_PNG
    bpy.ops.render.render(write_still=True)
    for o in list(view.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(view)
    bpy.data.objects.remove(cam, do_unlink=True)


def torso_sheet(groups, tmp):
    """The torsos as the game camera sees them: each figure alone, the camera 4 m away (the spring arm) a little above
    chest height, 70 deg vertical field of view at 1920 x 1080; the torso cropped and tiled at 2x (nearest), so the
    sheet shows exactly the pixels a player sees."""
    sc = bpy.context.scene
    # (view, turn, the camera's aim height): the torso, then the waist down
    shots = [[("front", 0.0, 1.3), ("3/4", 35.0, 1.3), ("back", 180.0, 1.3)],
             [("side, waist down", 90.0, 0.42), ("back, waist down", 180.0, 0.42)]]
    cam = bpy.data.objects.new("GameCam", bpy.data.cameras.new("GameCam"))
    sc.collection.objects.link(cam)
    cam.data.sensor_fit = "VERTICAL"
    cam.data.angle = math.radians(70)
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
    cw, ch = 300, 330                 # the crop round the torso (px at 1080p)
    tiles = []
    for (row, cols) in groups:
      for views in shots:
        line = []
        for vname, deg, aim in views:
            for (name, objs) in cols:
                view = bpy.data.collections.new("Shot")
                sc.collection.children.link(view)
                for c in bpy.data.collections:
                    c.hide_render = c.name != "Shot"
                figure(view, objs, (0, 0, 0), deg, "S")
                target = Vector((0, 0, aim))
                d = Vector((0, -1, 0.42)).normalized()
                cam.location = target + d * 4.0
                cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
                lab = label("%s %s, %s" % (row, name, vname), Vector((0, 0.232, -1.0)), 0.02, view, rot=(0, 0, 0), parent=cam)
                path = os.path.join(tmp, "shot_%d_%d.png" % (len(tiles), len(line)))
                sc.render.filepath = path
                bpy.ops.render.render(write_still=True)
                img = bpy.data.images.load(path)
                px = np.array(img.pixels[:], dtype=np.float32).reshape(1080, 1920, 4)[::-1]     # (top row first)
                bpy.data.images.remove(img)
                cy = 1080 // 2 - 10
                crop = px[cy - ch // 2 - 40: cy + ch // 2 - 40, 960 - cw // 2: 960 + cw // 2]
                line.append(np.repeat(np.repeat(crop, 2, axis=0), 2, axis=1))
                for o in list(view.objects):
                    bpy.data.objects.remove(o, do_unlink=True)
                bpy.data.collections.remove(view)
        tiles.append(line)
    gap = 12
    th, tw = tiles[0][0].shape[0], tiles[0][0].shape[1]
    H = len(tiles) * th + (len(tiles) + 1) * gap
    W = max(len(l) for l in tiles) * tw + (max(len(l) for l in tiles) + 1) * gap
    sheet = np.zeros((H, W, 4), dtype=np.float32)
    sheet[..., :3] = 0.03
    sheet[..., 3] = 1.0
    for r, line in enumerate(tiles):
        for c, t in enumerate(line):
            y, x = gap + r * (th + gap), gap + c * (tw + gap)
            sheet[y:y + th, x:x + tw] = t
    out = bpy.data.images.new("torso_sheet", W, H, alpha=False)
    out.pixels = sheet[::-1].ravel()
    out.filepath_raw = OUT_TORSO
    out.file_format = "PNG"
    out.save()
    bpy.data.objects.remove(cam, do_unlink=True)


# ---------------------------------------------------------------- main

def main():
    stats = {}
    tmp = tempfile.mkdtemp(prefix="bb2_")
    frames = {body: Frame(body) for body in ("masculine", "feminine")}
    G.reset_scene()
    rows = []
    sc = bpy.context.scene
    heads = {}
    for body in ("masculine", "feminine"):
        letter = "A" if body == "masculine" else "B"
        hc = bpy.data.collections.new("DefaultHead_" + letter)
        sc.collection.children.link(hc)
        heads[body] = []
        for p in default_head(body):
            heads[body] += import_glb(p, hc)
    head_skin = next(s.material for o in heads["masculine"] for s in o.material_slots if s.material and s.material.name.startswith("Skin"))
    make_materials(head_skin)
    for body in ("masculine", "feminine"):
        letter = "A" if body == "masculine" else "B"
        coll = bpy.data.collections.new("BaseBody_" + letter)
        sc.collection.children.link(coll)
        obs, st = build_frame(frames[body], coll)
        stats.update(st)
        cur = bpy.data.collections.new("CurrentBody_" + letter)
        sc.collection.children.link(cur)
        cur_objs = []
        for p in current_bodies(body, tmp):
            cur_objs += import_glb(p, cur)
        rows.append(("Frame %s" % letter, [("Current", cur_objs + heads[body]), ("New", obs + heads[body])]))
    total = {b: sum(v for k, v in stats.items() if k.startswith(b + "_")) for b in ("A", "B")}
    print("[base_bodies_v2] tris", stats, "total", total)
    stage(sc)
    review(rows)
    torso_sheet(rows, tmp)
    # the .blend keeps the sculpt and the reference heads; the current bodies and the lights go
    for c in list(bpy.data.collections):
        if c.name.startswith("CurrentBody_"):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(c)
    for c in bpy.data.collections:
        c.hide_render = False
    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print("[base_bodies_v2] ->", OUT_BLEND, OUT_PNG, OUT_TORSO)


main()
