## The v2 bare base bodies, as a library: the sculpt (approved in tools/blender/build_base_bodies_v2.py's review
## renders, stages 1-1c), its skin weights on the shared humanoid skeleton and the smooth proxy the worn gear is fitted
## to. Each frame has one neutral body (the creator has no body sliders, the bodies and gear no shape keys). tools/blender/gear/build_clothing.py publishes the bodies through the clothing
## pipeline (tools/convert_clothing_parts.gd skins them in Godot) and refits every body gear piece to them.
##
## Both frames in the packs' character space (Blender metres, +Z up, facing -Y, T-pose) on the pack rig's own joints.
## Chunky flat-shaded low poly lofts of superellipse sections: the torso (waist up to the faces' neck), the arms
## (shoulder to wrist), the hands (palm, knuckles, thenar pad, four fingers, a three-part thumb), the pelvis with the
## underwear and the legs (to the ankles), the feet (heel, arch, toe block). Muscle definition is modelled as displaced
## planes (torso_relief) and painted as vertex shading (shade(): a multiplier on the skin colour).
##
## Body(fr) builds a frame:
##   pieces    {"Torso" | "Arms" | "Hands" | "Legs" | "Feet": [(polygon, material, tag), ...]}
##   weights() up to 4 (pack bone, weight) per vertex, from the polygon's tag (which loft: torso, arm.L, finger, ...)
##             and the vertex position: smooth blends across every joint (torso_weights, arm_weights, ...)
##   proxy     BVHs of the neutral body's lofts (torso, each arm, hand, leg and foot, the pelvis), 2 mm inflated: what gear
##             cloth is pushed out of (fit()); solid: the same, as sculpted (buried(): a vertex inside another loft)
## (Var keeps the sculpt's muscle / fat parameters: always the neutral body.)
import bpy, bmesh, glob, json, math, os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import gear_lib as G
import clothing_lib as C

FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))
X = Vector((1, 0, 0))
## The base pieces a body region's part is made of (CharacterParts.BASE_SLOTS)
SLOT_PIECES = {"torso": ("Torso", "Arms", "Hands"), "legs": ("Legs",), "feet": ("Feet",)}
TUBE = (1.27, 1.395)
SPINE_Y = -0.042
UNDER = "Cloth_Secondary_Underwear"


def smooth(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def gauss(d, s):
    return math.exp(-(d / s) ** 2)


def key(v):
    return (round(v.x, 5), round(v.y, 5), round(v.z, 5))


class Var:
    """The shape being built: muscle / fat in -1..1 (detail: the torso's muscle planes, 1 = as sculpted)."""
    muscle = 0.0
    fat = 0.0
    detail = 1.0

    @classmethod
    def set(cls, muscle=0.0, fat=0.0, detail=1.0):
        cls.muscle, cls.fat, cls.detail = muscle, fat, detail

    @classmethod
    def parts(cls):
        m, f = cls.muscle, cls.fat
        return m, f, max(f, 0.0), max(-f, 0.0)


# ---------------------------------------------------------------- cross-sections and lofts

def section(c, side, fwd, W, F, B, n, p=2.6, bumps=(), a0=0.0, span=2 * math.pi, closed=True):
    """`n` points round centre `c` in the plane of `side` / `fwd`: W the half-width along side, F / B the depth along
    +fwd / -fwd (a superellipse, exponent p: boxier as p grows). bumps: (angle, spread, amount) pushes outwards
    (angle 0 = fwd, +90 deg = side). Point i is at angle a0 + span i / n (closed: round the whole section) or
    a0 + span i / (n - 1) (open: from a0 to a0 + span, both ends included)."""
    pts = []
    for i in range(n):
        a = a0 + span * i / (n if closed else n - 1)
        s, co = math.sin(a), math.cos(a)
        x = W * math.copysign(abs(s) ** (2 / p), s)
        y = (F if co >= 0 else B) * math.copysign(abs(co) ** (2 / p), co)
        q = c + side * x + fwd * y
        d = (side * s + fwd * co).normalized()
        for (ab, spread, amt) in bumps:
            da = math.atan2(math.sin(a - ab), math.cos(a - ab))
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


# ---------------------------------------------------------------- the faces' neck

def face_types(body):
    """[{material: polygons}] of each face type of `body` (the appearance library's head GLBs)."""
    out = []
    for path in sorted(glob.glob(os.path.join(G.GEAR_DIR, "appearance", body, body[0] + "_head_*.glb"))):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        groups = {}
        for o in [o for o in bpy.data.objects if o not in before]:
            if o.type == "MESH":
                mw = o.matrix_world
                for p in o.data.polygons:
                    name = o.material_slots[p.material_index].name.split(".")[0] if o.material_slots else "Skin"
                    groups.setdefault(name, []).append([mw @ o.data.vertices[i].co for i in p.vertices])
            bpy.data.objects.remove(o, do_unlink=True)
        out.append(groups)
    return out


def face_pieces(body):
    """{material: polygons} of every face type of `body` as the game shows them (the appearance library's GLBs:
    assets/gear/appearance/<body>/<body letter>_head_*.glb), merged: what the body's neck has to meet."""
    out = {}
    for path in sorted(glob.glob(os.path.join(G.GEAR_DIR, "appearance", body, body[0] + "_head_*.glb"))):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in [o for o in bpy.data.objects if o not in before]:
            if o.type == "MESH":
                mw = o.matrix_world
                for p in o.data.polygons:
                    name = o.material_slots[p.material_index].name.split(".")[0] if o.material_slots else "Skin"
                    out.setdefault(name, []).append([mw @ o.data.vertices[i].co for i in p.vertices])
            bpy.data.objects.remove(o, do_unlink=True)
    return out


## How much thicker than the faces' necks the body's neck is (m): front, side, back
NECK_THICK = {"masculine": (0.005, 0.006, 0.006), "feminine": (0.004, 0.008, 0.006)}


def neck_column(fr, n=24):
    """The neck as the body's own: rings from the join up a column thicker than the faces' necks (NECK_THICK over the
    widest face type, round the Neck bone), each direction rising until every face type is wider than it -- under the
    jaw in front, the skull behind, the jaw's corner at the sides -- where it stops flush with the narrowest face and
    tucks 4 mm inside it (the seam sits in the crease under the jaw). Returns the rings, bottom first."""
    surfs = [C.Surface({k: v for k, v in f.items() if k.startswith(C.SKIN_NAMES)}) for f in fr.faces]
    o = fr.neck
    tf, ts, tb = NECK_THICK[fr.body]

    def radii(z, d):
        out = []
        for surf in surfs:
            hit = surf.tree.ray_cast(Vector((o.x, o.y, z)) + d * 0.25, -d, 0.25)[0]
            out.append((hit - Vector((o.x, o.y, z))).length if hit is not None else 0.0)
        return out

    cols = []
    for i in range(n):
        a = 2 * math.pi * i / n
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        c = math.cos(a)
        thick = (tf if c >= 0 else tb) * c * c + ts * math.sin(a) ** 2
        r = max(radii(fr.join, d)) + thick
        h = fr.join + 0.09
        z = fr.join + 0.004
        while z < fr.join + 0.09:
            if min(radii(z, d)) >= r - 0.001:
                h = z
                break
            z += 0.002
        pts = []
        for f in (0.0, 0.35, 0.7, 1.0):
            zz = fr.join + (h - fr.join) * f
            pts.append(Vector((o.x, o.y, zz)) + d * r)
        pts.append(Vector((o.x, o.y, h + 0.012)) + d * (r - 0.004))
        cols.append(pts)
    return [[cols[i][k] for i in range(n)] for k in range(len(cols[0]))]


def neck_ring(head_groups, center, z, n=16):
    """Points on the faces' neck surface (their skin, the outermost of them) at height z, `n` round the vertical axis
    through `center`, ordered by angle (0 = front)."""
    surf = C.Surface({k: v for k, v in head_groups.items() if k.startswith(C.SKIN_NAMES)})
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        o = Vector((center.x, center.y, z))
        hit, _, _, _ = surf.tree.ray_cast(o + d * 0.2, -d, 0.2)
        out.append(hit if hit is not None else o + d * 0.05)
    return out


class Frame:
    """A frame's pack joints (bones[name] = (head, tail)) and its faces' neck."""

    def __init__(self, body):
        G.reset_scene()
        self.body = body
        self.A = body == "masculine"
        rig = C.Rig(body)
        rig.part("Casual", "Body")
        self.b = {k: (h.copy(), t.copy()) for k, (h, t) in rig.bones.items()}
        self.face = face_pieces(body)
        self.faces = face_types(body)
        skin = [v for k, ps in self.face.items() if k.startswith("Skin") for p in ps for v in p]
        self.face_low = min(v.z for v in skin)
        self.neck = self.b["Neck"][0]
        # where the neck column starts: over the trapezius, at or above the faces' neck
        self.join = max(self.neck.z + 0.01, self.face_low + 0.012, TORSO[body][-1][0] + 0.012)
        self.neck_rings = neck_column(self, 24)

    def bone(self, name):
        return self.b[name]

    def chain(self, finger, side):
        """A finger's bones (base first) and its joints: the bones' heads, the last tail, the _end bone's tail."""
        names = sorted(n for n in self.b if n.endswith(side) and n[:-2].rstrip("0123456789") == finger)
        pts = [self.b[n][0] for n in names] + [self.b[names[-1]][1]]
        if names[-1] + "_end" in self.b:
            pts.append(self.b[names[-1] + "_end"][1])
        return names, pts


# ---------------------------------------------------------------- torso

## Torso: (z, half-width, front depth, back depth) round the spine. v4 proportions (a square, heroic build): a broad
## but rounded chest (wider than v3's, still short of v2's box; rounder sections, TORSO_P), a tapered waist, the
## shoulders' top a straight slope from the acromion (the shoulder's edge, at the deltoid's height) up to the neck
## column (neck_column()) with the trapezius on it (torso_relief). (CharacterBuilder also draws the shoulder and arm
## joints in a little in Godot: SHOULDER_IN.) The bottom row is inside the pelvis, below the belt line (BELT): the
## torso and the trousers' waistband always overlap.
TORSO = {
    "masculine": [
        (0.985, 0.135, 0.088, 0.088), (1.03, 0.132, 0.092, 0.09), (1.09, 0.135, 0.094, 0.09), (1.15, 0.143, 0.1, 0.093),
        (1.21, 0.158, 0.105, 0.097), (1.265, 0.166, 0.107, 0.1), (1.3, 0.172, 0.107, 0.103), (1.345, 0.178, 0.108, 0.106),
        (1.385, 0.182, 0.106, 0.106), (1.415, 0.183, 0.098, 0.101), (1.44, 0.181, 0.089, 0.093), (1.46, 0.172, 0.08, 0.087),
        (1.48, 0.154, 0.072, 0.083), (1.5, 0.139, 0.067, 0.079), (1.516, 0.122, 0.063, 0.074), (1.53, 0.104, 0.059, 0.066)],
    "feminine": [
        (1.05, 0.13, 0.082, 0.088), (1.1, 0.118, 0.082, 0.086), (1.145, 0.105, 0.078, 0.08), (1.19, 0.104, 0.08, 0.08), (1.235, 0.114, 0.085, 0.083),
        (1.275, 0.125, 0.089, 0.087), (1.31, 0.132, 0.091, 0.09), (1.345, 0.137, 0.091, 0.092), (1.378, 0.14, 0.089, 0.093),
        (1.41, 0.142, 0.085, 0.089), (1.438, 0.144, 0.078, 0.083), (1.46, 0.138, 0.07, 0.076), (1.48, 0.127, 0.062, 0.071),
        (1.5, 0.114, 0.058, 0.068), (1.52, 0.094, 0.055, 0.063), (1.54, 0.072, 0.052, 0.058)],
}
## the torso sections' superellipse exponent (lower = rounder; v2 / v3 had 2.7)
TORSO_P = 2.5
## extra ring heights so the relief's edges land on rings (ab grooves, the pec shelf, collarbones, shoulder blades)
TORSO_EDGES = {"masculine": [1.105, 1.17, 1.235, 1.288, 1.298, 1.32, 1.43, 1.448, 1.456],
               "feminine": [1.27, 1.282, 1.395, 1.4, 1.428, 1.444]}
## the sculpt's muscle / fat parameters round the torso (Var: always neutral now): the belly / waist band's centre, the chest band (z0, z1)
BELLY = {"masculine": 1.11, "feminine": 1.17}
CHEST_BAND = {"masculine": (1.22, 1.3), "feminine": (1.26, 1.32)}


def torso_relief(body, q):
    """The torso's muscle planes: how far (m) the surface at q stands out from the base section (negative: a groove).
    Scaled by the shape (more muscle: deeper, more fat: softer)."""
    m, f, fp, fn = Var.parts()
    k = max(0.0, (1 + 0.7 * m) * (1 - 0.65 * fp) * (1 + 0.2 * fn)) * Var.detail
    ax, z = abs(q.x), q.z
    dy = q.y - SPINE_Y
    a = math.atan2(ax, -dy)                     # 0 front, pi/2 side, pi back
    front = smooth(0.2, 0.6, math.cos(a))
    back = smooth(0.2, 0.6, -math.cos(a))
    d = 0.0
    if body == "masculine":
        # the pecs: a soft, nearly flat plane (v3: no shelf -- a shallow rise with a gentle lower edge)
        d += 0.007 * front * smooth(1.262, 1.31, z) * (1 - smooth(1.37, 1.43, z)) * smooth(0.012, 0.03, ax) * (1 - smooth(0.12, 0.165, ax))
        d -= 0.002 * front * (1 - smooth(0.008, 0.014, ax)) * smooth(1.28, 1.3, z) * (1 - smooth(1.41, 1.43, z))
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
        chest = 0.0
    else:
        # the chest under the tube top
        chest = 0.03 * (1 + 0.25 * fp - 0.1 * fn) * front * gauss(z - 1.332, 0.034) * gauss(ax - 0.068, 0.045) * smooth(1.268, 1.285, z)
        chest += 0.003 * (1.0 if TUBE[0] <= z <= TUBE[1] else 0.0)
        d -= 0.003 * front * (1 - smooth(0.007, 0.013, ax)) * smooth(1.14, 1.16, z) * (1 - smooth(1.25, 1.27, z))
        blade, spine, collar = 0.006, 0.004, 0.004
    # the trapezius: a low ridge along the slope from the neck down to the shoulder's edge, a little behind the middle,
    # so the neck runs into the shoulders instead of meeting a flat, square top
    trap, z_neck, ax_neck, ax_end = ((0.008, TORSO[body][-1][0], 0.05, 0.165) if body == "masculine"
                                     else (0.005, TORSO[body][-1][0], 0.04, 0.13))
    tz = z_neck - (ax - ax_neck) * 0.75
    d += trap * gauss(z - tz, 0.02) * smooth(ax_neck - 0.015, ax_neck + 0.01, ax) * (1 - smooth(ax_end - 0.03, ax_end, ax)) \
        * (0.35 + 0.65 * smooth(-0.4, 0.5, -math.cos(a)))
    # shoulder blades: raised plates with a sharp inner and lower edge
    d += blade * back * smooth(0.032, 0.042, ax) * (1 - smooth(0.11, 0.13, ax)) * smooth(1.315, 1.33, z) * (1 - smooth(1.42, 1.45, z))
    # the spine groove
    d -= spine * back * (1 - smooth(0.008, 0.014, ax)) * smooth(1.0, 1.05, z) * (1 - smooth(1.44, 1.47, z))
    # collarbone ridge, a dip under it
    zc = 1.452 if body == "masculine" else 1.444
    d += collar * front * gauss(z - zc, 0.006) * smooth(0.018, 0.03, ax) * (1 - smooth(0.15, 0.18, ax))
    d -= 0.6 * collar * front * gauss(z - zc + 0.016, 0.006) * smooth(0.02, 0.03, ax) * (1 - smooth(0.14, 0.16, ax))
    return d * k + chest


def torso_section(body, z, W, F, B, top):
    """The section's size at z for the current shape: fat fills the belly and waist (and softens the chest), muscle
    broadens the chest and back; nothing changes near the neck."""
    m, f, fp, fn = Var.parts()
    belly = gauss(z - BELLY[body], 0.07)
    c0, c1 = CHEST_BAND[body]
    chest = smooth(c0, c1, z) * (1 - smooth(1.42, 1.47, z))
    keep = 1 - smooth(top - 0.06, top - 0.02, z)
    W += ((0.036 * fp - 0.016 * fn) * belly + (0.02 * m + 0.01 * fp) * chest) * keep
    F += ((0.066 * fp - 0.014 * fn) * belly + (0.014 * m + 0.01 * fp) * chest) * keep
    B += ((0.02 * fp - 0.006 * fn) * belly + (0.012 * m + 0.006 * fp) * chest) * keep
    return W, F, B


def torso(fr):
    n = 24
    rows = TORSO[fr.body]
    zs = sorted(set([round(rows[0][0] + 0.04 * i, 4) for i in range(int((rows[-1][0] - rows[0][0]) / 0.04) + 1)]
                    + [r[0] for r in rows] + TORSO_EDGES[fr.body]))
    zs = [z for z in zs if rows[0][0] <= z <= rows[-1][0]]
    rings = []
    for z in zs:
        W, F, B = torso_section(fr.body, z, *interp(rows, z, (1, 2, 3)), rows[-1][0])
        c = Vector((0.0, SPINE_Y, z))
        pts = section(c, X, FRONT, W, F, B, n, p=TORSO_P)
        out = []
        for q in pts:
            h = Vector((q.x - c.x, q.y - c.y, 0.0))
            out.append(q + h.normalized() * torso_relief(fr.body, q) if h.length > 1e-6 else q)
        rings.append(out)
    # the neck: the trapezius rounds into the neck column (neck_column), centred over the shoulders
    col = fr.neck_rings
    base = [Vector((fr.neck.x + (r.x - fr.neck.x) * 1.15, fr.neck.y + (r.y - fr.neck.y) * 1.15,
                    rows[-1][0] + (fr.join - rows[-1][0]) * 0.5)) for r in col[0]]
    rings += [base] + [list(r) for r in col]
    return [(p, "torso") for p in loft(rings, cap_start=True, cap_end=False)]


# ---------------------------------------------------------------- arms

## Arms, along the bones (t: 0 shoulder joint .. 1 elbow .. 2 wrist; negative = into the torso): half-height (up /
## down), front depth, back depth, bumps (0 = front). Round sections (ARM_SIDES, nearly circular) tapering from the
## deltoid to the elbow to the wrist, the biceps / triceps / forearm as soft bulges -- no flat faces. Frame A: thick,
## muscular; Frame B: ARM_B of it, toned. The deltoid caps over the shoulder's edge.
ARM = [
    (-0.3, 0.04, 0.043, 0.043, ()),
    (-0.15, 0.05, 0.054, 0.054, ()),
    (0.02, 0.06, 0.063, 0.063, ()),                                                  # deltoid (v4: rounder, fuller)
    (0.2, 0.055, 0.057, 0.056, ()),
    (0.38, 0.049, 0.051, 0.05, ((0.0, 0.7, 0.009), (math.pi, 0.75, 0.008))),       # biceps / triceps
    (0.58, 0.047, 0.049, 0.048, ((0.0, 0.65, 0.01), (math.pi, 0.75, 0.007))),
    (0.78, 0.043, 0.044, 0.045, ((math.pi, 0.75, 0.005),)),
    (0.96, 0.037, 0.038, 0.04, ((math.pi, 0.45, 0.005),)),                          # elbow
    (1.12, 0.04, 0.042, 0.04, ((math.radians(60), 0.8, 0.006),)),                  # forearm
    (1.35, 0.037, 0.039, 0.036, ()),
    (1.6, 0.031, 0.033, 0.03, ()),
    (1.85, 0.025, 0.027, 0.024, ()),
    (2.0, 0.021, 0.024, 0.021, ()),                                                 # wrist
    (2.04, 0.02, 0.023, 0.02, ()),
]
ARM_B = (0.81, 0.5)              # Frame B: size, muscle bumps (of Frame A's ARM_A)
ARM_A = 1.15                     # Frame A: the table's size (v4: thicker arms; v2 / v3 1.08)
ARM_SIDES = 14


def arm(fr, side):
    m, f, fp, fn = Var.parts()
    sh, el = fr.bone("UpperArm" + side)
    _, wr = fr.bone("LowerArm" + side)
    L1 = (el - sh).length
    k, kb = (ARM_A, 1.0) if fr.A else (ARM_B[0] * ARM_A, ARM_B[1])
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
        lift = 0.009 * smooth(-0.2, 0.0, t) * (1 - smooth(0.2, 0.4, t))      # (the deltoid's crown: round, v4)
        upper = smooth(-0.2, 0.15, t) * (1 - smooth(0.85, 1.05, t))
        fore = smooth(0.95, 1.1, t) * (1 - smooth(1.6, 1.95, t))
        s = 1 + upper * (0.17 * m + 0.18 * fp - 0.1 * fn) + fore * (0.1 * m + 0.09 * fp - 0.06 * fn)
        kbump = max(0.0, (1 + 0.8 * m) * (1 - 0.5 * fp))
        rings.append(section(c + up * lift, up, fwd, W * k * s, F * k * s, B * k * s, ARM_SIDES, p=2.05,
                             bumps=[(an, sp, am * k * kb * kbump) for (an, sp, am) in bumps]))
    return [(p, "arm" + side) for p in loft(rings)]


# ---------------------------------------------------------------- hands

HAND_SIZE = {"masculine": 1.11, "feminine": 1.11}     # cross-sections vs the first sculpt (Frame B: x 0.9 more)
## The hand drawn in towards the wrist (the pack rig's hand bones are long): its joints at this fraction of the bones'
## distance from the wrist, so the hand is about a face long; the fingers are weighted along these drawn-in joints.
HAND_LEN = 0.87


def hand_chain(fr, f, side):
    """A finger's bones and its drawn-in joints (HAND_LEN towards the wrist)."""
    names, pts = fr.chain(f, side)
    wr = fr.bone("Hand" + side)[0]
    return names, [wr + (p - wr) * HAND_LEN for p in pts]


def hand_frame(fr, side):
    """The palm's layout: wrist, knuckle line x, finger base y's, the palm's centre y, finger radius, scale."""
    sgn = 1.0 if side == ".L" else -1.0
    wr = fr.bone("Hand" + side)[0]
    S = HAND_SIZE[fr.body] * (1.0 if fr.A else 0.9)
    fy = {f: hand_chain(fr, f, side)[1][0].y for f in ("Index", "Middle", "Ring", "Pinky")}
    kx = sum(abs(hand_chain(fr, f, side)[1][0].x) for f in fy) / 4 * sgn
    return sgn, wr, S, fy, kx


def hand(fr, side):
    """Palm from the wrist past the knuckles (a thick palm, the back of the hand arched, knuckle ridges, a thenar pad
    under the thumb), four fingers in loose groups along their (drawn-in) bones, a three-part thumb."""
    sgn, wr, S, fy, kx = hand_frame(fr, side)
    r_f = 0.0105 * S
    half_w = abs(fy["Index"] - fy["Pinky"]) / 2 + r_f * 1.05
    cy = (fy["Index"] + fy["Pinky"]) / 2
    ax = Vector((sgn, 0, 0))
    out_polys = []
    rings = []
    for t, wf, th in ((-0.04, 0.66, 0.85), (0.2, 0.82, 0.95), (0.45, 0.95, 1.0), (0.75, 1.0, 0.98), (1.0, 1.0, 0.9), (1.07, 0.96, 0.72)):
        x = wr.x + (kx - wr.x) * t
        c = Vector((x, cy + 0.008 * (1 - t), wr.z + 0.001))
        pts = section(c, UP, FRONT, 0.02 * S * th, half_w * wf, half_w * wf, 10, p=2.5)
        out = []
        for q in pts:
            # the back of the hand arches (highest over the middle knuckles)
            if q.z > c.z:
                q = q + UP * 0.004 * S * gauss((q.y - cy) / (half_w * wf), 0.65) * smooth(0.0, 0.3, t)
            # knuckle ridges on the back of the hand
            if q.z > c.z and 0.9 <= t <= 1.0:
                q = q + UP * 0.0035 * max(gauss(q.y - fy[f], 0.008) for f in fy)
            # the thenar pad: the palm swells under the thumb
            if q.z < c.z and q.y < cy:
                q = q + Vector((0, -0.004, -0.006)) * gauss(t - 0.3, 0.2) * smooth(0.0, 0.03, cy - q.y)
            out.append(q)
        rings.append(out)
    out_polys += [(p, "palm" + side) for p in loft(rings)]
    for f in ("Index", "Middle", "Ring", "Pinky"):
        _, js = hand_chain(fr, f, side)
        tip = js[-1] + (js[-1] - js[-2]).normalized() * 0.008 * S
        pts = [js[0] - ax * 0.014] + js[1:] + [tip]
        rings = []
        for i, p in enumerate(pts):
            t = i / (len(pts) - 1)
            a = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            up = (UP - a * UP.dot(a)).normalized()
            r = r_f * (1 - 0.22 * t) * (0.88 if f == "Pinky" else 1.0)
            rings.append(section(p, up, a.cross(up).normalized(), r * 0.92, r, r, 6, p=2.4))
        out_polys += [(p, f + side) for p in loft(rings, cap_start=False)]
    _, js = hand_chain(fr, "Thumb", side)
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
    out_polys += [(p, "Thumb" + side) for p in loft(rings)]
    return out_polys


# ---------------------------------------------------------------- legs, pelvis

## The lower body is one surface: the pelvis is two half shells (each side's, from the front midline round the hip to
## the back midline: PELVIS_N points) that meet on the midline, from the waist (inside the torso's bottom) down to the
## crotch; there each side's last half ring closes into a full ring with a gusset along the midline (the crotch seam:
## both legs share it) and the thigh carries on as a loft of full rings (LEG_N points, the first at the front-inner
## LEG_A0, so ring point j sits under the pelvis' point j) to the ankle. No piece is plugged into another: the hips
## run into the thighs from every side, the glutes into the hamstrings below the glute fold, and the inner thighs only
## ever touch at the midline.
##
## Legs (t: 0 hip joint .. 1 knee .. 2 ankle; below the crotch): half-width, front, back depth, bumps (angle, spread,
## amount; "in" angles are towards the body's midline). Frame A: muscular -- quad mass (lower down the thigh: no
## bulbous top), inner thigh, the teardrop over the knee, kneecaps, a two-headed calf. Frame B: LEG_B of it, toned.
LEG = [
    (0.25, 0.104, 0.08, 0.096, (("", 0, 0.6, 0.006), ("in", 90, 0.5, 0.008))),
    (0.45, 0.095, 0.09, 0.088, (("", 0, 0.6, 0.013), ("in", 90, 0.5, 0.011))),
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
LEG_N = 16
LEG_A0 = math.radians(-45)
## The thighs' outline in front view (t: (outer x, inner x), m from the midline), replacing the table's width: the
## outer line carries on from the hips (PELVIS) down to the knee; the inner thighs come close below the crotch, never
## across the midline (LEG_INNER), and KNEE_IN brings the knees and shins a little in.
THIGH = {
    "masculine": {0.25: (0.153, 0.006), 0.45: (0.159, 0.014), 0.65: (0.164, 0.03)},
    "feminine": {0.25: (0.166, 0.006), 0.45: (0.157, 0.014), 0.65: (0.148, 0.026)},
}
## the closest a thigh comes to the midline below the crotch (m)
LEG_INNER = 0.003
## The pelvis (both frames' boxers), bottom up: z, half-width, front depth, back depth, glute bump round PELVIS_Y.
## Its top sits just outside the torso's bottom (contain()); the waist widens over the iliac crest to the hips' widest
## at the trochanters, the glutes stand out behind (the fold under them at the crotch) and the front runs flat from
## the lower belly to the crotch.
PELVIS = {
    "masculine": [(0.878, 0.152, 0.093, 0.094, 0.01), (0.91, 0.154, 0.093, 0.104, 0.02), (0.945, 0.152, 0.095, 0.106, 0.024),
                  (0.98, 0.147, 0.095, 0.1, 0.016), (1.015, 0.14, 0.094, 0.094, 0.006), (1.04, 0.138, 0.094, 0.09, 0.0)],
    "feminine": [(0.948, 0.17, 0.072, 0.108, 0.014), (0.99, 0.174, 0.07, 0.12, 0.026), (1.03, 0.168, 0.07, 0.122, 0.028),
                 (1.07, 0.15, 0.07, 0.114, 0.016), (1.11, 0.124, 0.068, 0.102, 0.004), (1.14, 0.111, 0.065, 0.098, 0.0)],
}
PELVIS_Y = {"masculine": -0.045, "feminine": -0.06}
## the front of each thigh swelling out of the pelvis (m at the crotch, nothing at the hip joint's height): the thighs'
## fronts carry on from it with no ledge
PELVIS_THIGH = {"masculine": 0.02, "feminine": 0.008}
## the groin: the front's middle curving back over the last few centimetres to the crotch (m at the crotch), so the
## front runs down into the thighs' inner fronts with no shelf under it
PELVIS_GROIN = {"masculine": 0.022, "feminine": 0.016}
PELVIS_N = 13
## The crotch (the pelvis' bottom ring, where the legs part) and the belt line: the top of every trouser's waistband
## (BELT - WAISTBAND .. BELT), where every chest garment ends (tucked in, or hanging just over the waistband).
CROTCH = {"masculine": 0.878, "feminine": 0.948}
BELT = {"masculine": 1.005, "feminine": 1.08}
WAISTBAND = 0.03
## a tucked shirt's hem: this far under the belt line -- the waistband's bottom (inside it, the trousers' top under it;
## with no trousers, still over the boxers)
TUCK = WAISTBAND
BOXER_THIGH = 0.33
## How far the knees and shins sit in from the leg bones (m): straight legs under the hips, not bowed
KNEE_IN = {"masculine": 0.009, "feminine": 0.006}
## Frame A's thighs' depth at the neutral shape (front / back: the quad and hamstring mass)
THIGH_A = 1.06
## v4: every leg section (both frames) this much thicker
LEG_THICK = 1.04


def leg_t(fr, side, z):
    """A height's place along the leg: 0 hip joint, 1 knee, 2 ankle (negative above the hip)."""
    hip, knee = fr.bone("UpperLeg" + side)
    ank = fr.bone("LowerLeg" + side)[1]
    if z >= knee.z:
        return (hip.z - z) / (hip.z - knee.z)
    return 1.0 + (knee.z - z) / (knee.z - ank.z)


def pelvis_zs(fr):
    """The pelvis' ring heights, bottom (the crotch) up: its rows, halfway between them, and the belt line's (BELT,
    the waistband's bottom, a tucked hem: these win over a row closer than 6 mm)."""
    rows = PELVIS[fr.body]
    belt = BELT[fr.body]
    fixed = [belt, belt - TUCK, belt - WAISTBAND]
    zs = [r[0] for r in rows] + [(a[0] + b[0]) / 2 for a, b in zip(rows, rows[1:])]
    zs = [z for z in zs if z in (rows[0][0], rows[-1][0]) or min(abs(z - k) for k in fixed) >= 0.006]
    return sorted(set(round(z, 4) for z in zs + fixed))


def pelvis_half(fr, z):
    """The left half ring of the pelvis at z: PELVIS_N points from the front midline round the hip (+x) to the back
    midline (both ends exactly on it)."""
    m, f, fp, fn = Var.parts()
    W, F, B, glute = interp(PELVIS[fr.body], z, (1, 2, 3, 4))
    W += 0.026 * fp - 0.008 * fn
    B += 0.016 * fp + 0.005 * m
    F += 0.028 * fp * smooth(0.95, 1.03, z)
    glute *= max(0.0, 1 + 0.4 * m + 0.3 * fp - 0.2 * fn)
    c = Vector((0.0, PELVIS_Y[fr.body], z))
    quad = PELVIS_THIGH[fr.body] * smooth(fr.bone("UpperLeg.L")[0].z, CROTCH[fr.body], z)
    groin = PELVIS_GROIN[fr.body] * smooth(CROTCH[fr.body] + 0.045, CROTCH[fr.body], z)
    pts = section(c, X, FRONT, W, F, B, PELVIS_N, p=2.2, a0=0.0, span=math.pi, closed=False,
                  bumps=((math.radians(148), 0.32, glute), (math.pi, 0.14, -0.6 * glute),     # a glute, the cleft
                         (math.radians(35), 0.8, quad), (0.0, 0.4, -groin)))                 # the thigh's front, the groin
    for i in (0, -1):
        pts[i].x = 0.0
    return pts


def leg_ring(fr, t, W, F, B, bumps):
    """The left thigh / leg's ring at t (a LEG row), LEG_N points from LEG_A0, never across LEG_INNER."""
    m, f, fp, fn = Var.parts()
    hip, knee = fr.bone("UpperLeg.L")
    _, ank = fr.bone("LowerLeg.L")
    c = hip.lerp(knee, t) if t <= 1.0 else knee.lerp(ank, t - 1.0)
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
        c = Vector(((outer + inner) / 2, c.y, c.z))
        W, kw = (outer - inner) / 2, 1.0
    if fr.A and t < 1.0:
        kf *= THIGH_A * (1 - smooth(0.7, 1.0, t)) + smooth(0.7, 1.0, t)
        kbk *= THIGH_A * (1 - smooth(0.7, 1.0, t)) + smooth(0.7, 1.0, t)
    c = c - X * KNEE_IN[fr.body] * smooth(0.55, 0.9, t) * (1 - smooth(1.4, 1.85, t))
    thigh = smooth(-0.12, 0.1, t) * (1 - smooth(0.8, 1.0, t))
    calf = smooth(1.0, 1.15, t) * (1 - smooth(1.55, 1.8, t))
    s = 1 + thigh * (0.11 * m + 0.16 * fp - 0.09 * fn) + calf * (0.09 * m + 0.1 * fp - 0.07 * fn)
    kbump *= max(0.0, (1 + 0.8 * m) * (1 - 0.4 * fp))
    bb = [(-math.radians(deg) if kind == "in" else math.radians(deg), spread, amt * kbump)   # ("in": towards -x)
          for (kind, deg, spread, amt) in bumps]
    g = LEG_THICK
    pts = section(c, X, FRONT, W * kw * s * g, F * kf * s * g, B * kbk * s * g, LEG_N, p=2.3, bumps=bb, a0=LEG_A0)
    for q in pts:
        q.x = max(q.x, LEG_INNER)
    return pts


def strip(rings):
    """Quads joining open rings (point strips) of equal size, no wrap."""
    return [[rings[k][i], rings[k][i + 1], rings[k + 1][i + 1], rings[k + 1][i]]
            for k in range(len(rings) - 1) for i in range(len(rings[0]) - 1)]


def legs(fr):
    """The pelvis (both half shells, tag "pelvis") and the legs ("leg.L" / ".R") as one surface (see above); the
    right side is the left mirrored (the rig's legs are symmetric to a millimetre)."""
    zs = pelvis_zs(fr)
    halves = [pelvis_half(fr, z) for z in reversed(zs)]       # the waist first, the crotch last
    crotch = halves[-1]
    zc = zs[0]
    # the gusset: the crotch ring's inner points, on the midline from the back to the front, dipping a little
    gusset = []
    n_in = LEG_N - PELVIS_N
    for k in range(1, n_in + 1):
        u = k / (n_in + 1)
        gusset.append(Vector((0.0, crotch[-1].y + (crotch[0].y - crotch[-1].y) * u, zc - 0.004 * math.sin(math.pi * u))))
    rings = [crotch + gusset] + [leg_ring(fr, t, W, F, B, bumps) for (t, W, F, B, bumps) in LEG]
    left_pelvis = strip(halves)
    left_leg = loft(rings, cap_start=False, cap_end=True)
    mirror = lambda poly: [Vector((-v.x, v.y, v.z)) for v in poly]
    return ([(p, "pelvis") for p in left_pelvis] + [(mirror(p), "pelvis") for p in left_pelvis]
            + [(p, "leg.L") for p in left_leg] + [(mirror(p), "leg.R") for p in left_leg])


# ---------------------------------------------------------------- feet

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
        polys += [(p, "foot" + side) for p in loft(rings)]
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
        polys += [(p, "foot" + side) for p in loft(rings)]
    return polys


# ---------------------------------------------------------------- the whole body

def loft_of(tag):
    """The body part a loft tag belongs to (what gear over it follows): torso, arm.L / .R, hand.L / .R, leg.L / .R,
    pelvis, foot.L / .R."""
    if tag.startswith(("palm", "Index", "Middle", "Ring", "Pinky", "Thumb")):
        return "hand" + tag[-2:]
    return tag


def slot_of(tag):
    """The body region (CharacterParts.BASE_SLOTS) a loft tag belongs to."""
    if tag.startswith(("leg", "pelvis")):
        return "legs"
    if tag.startswith("foot"):
        return "feet"
    return "torso"


def mat_of(fr, piece):
    """The material of a polygon (by its centre): the underwear (Frame B's tube top, both frames' boxers) or skin."""
    if piece == "Torso":
        return lambda c: UNDER if (not fr.A and TUBE[0] - 0.004 <= c.z <= TUBE[1] + 0.004 and abs(c.x) < 0.17) else "Skin"
    if piece == "Legs":
        ul = fr.bone("UpperLeg.L")
        mid = ul[0].z + (ul[1].z - ul[0].z) * BOXER_THIGH
        return lambda c: UNDER if c.z > mid else "Skin"
    return lambda c: "Skin"


def generate(fr):
    """{piece: [(polygon, tag)]} at the current Var shape; the torso and the arms are kept apart where they overlap."""
    out = {"Torso": torso(fr), "Arms": arm(fr, ".L") + arm(fr, ".R"), "Hands": hand(fr, ".L") + hand(fr, ".R"),
           "Legs": legs(fr), "Feet": feet(fr)}
    separate(fr, out)
    contain(fr, out)
    return out


def contain(fr, pieces, margin=0.003):
    """The boxers' waistband stays outside the torso's bottom at every shape: each pelvis vertex level with the torso
    is pushed out (horizontally, from the spine) to `margin` beyond the torso's surface in its direction."""
    tors = [p for p, _ in pieces["Torso"]]
    verts, faces, index = [], [], {}
    for poly in tors:
        f = []
        for v in poly:
            k = key(v)
            if k not in index:
                index[k] = len(verts)
                verts.append(v.copy())
            f.append(index[k])
        faces.append(f)
    tree = BVHTree.FromPolygons(verts, faces)
    low = TORSO[fr.body][0][0]
    seen = set()
    for poly, tag in pieces["Legs"]:
        if tag != "pelvis":
            continue
        for v in poly:
            if id(v) in seen or v.z < low - 0.01:
                continue
            seen.add(id(v))
            o = Vector((0.0, SPINE_Y, max(v.z, low + 0.002)))
            d = Vector((v.x, v.y - SPINE_Y, 0.0))
            if d.length < 1e-6:
                continue
            d.normalize()
            hit = tree.ray_cast(o, d, 0.4)[0]
            if hit is None:
                continue
            need = (hit - o).length + margin
            have = Vector((v.x, v.y - SPINE_Y, 0.0)).length
            if have < need:
                v += d * (need - have)


def separate(fr, pieces):
    """The torso's shoulder and the deltoid ran within a few mm of each other (flat-shaded, they could flicker): every
    torso vertex within `depth` of an arm's surface sinks to `depth` under it, then every arm vertex that close to the
    torso's surface sinks under the torso's, so one surface is always clearly in front. Nothing else moves: the torso
    under the deltoid keeps its shape for when the arm swings away."""
    def tree_of(polys):
        verts, faces, index = [], [], {}
        for poly in polys:
            f = []
            for v in poly:
                k = key(v)
                if k not in index:
                    index[k] = len(verts)
                    verts.append(v.copy())
                f.append(index[k])
            faces.append(f)
        return BVHTree.FromPolygons(verts, faces)

    def sink(mine, other, outward, skip, depth):
        tree = tree_of(other)
        seen = set()
        for poly in mine:
            for v in poly:
                if id(v) in seen:
                    continue
                seen.add(id(v))
                if skip(v):
                    continue
                loc, n, _, dist = tree.find_nearest(v)
                if loc is None or dist > 0.02:
                    continue
                o = outward(loc)
                if o.length < 1e-6:
                    continue
                o.normalize()
                if n.dot(o) < 0:
                    n = -n
                d = (v - loc).dot(n)                         # > 0: outside the other surface
                if abs(d) > depth:                           # (clearly in front or behind already: as sculpted)
                    continue
                v -= n * (d + depth)

    arms = [p for p, _ in pieces["Arms"]]
    tors = [p for p, _ in pieces["Torso"]]
    sink(tors, arms, lambda q: q - arm_axis_point(fr, q), lambda v: v.z < 1.3 or abs(v.x) < 0.09, 0.004)
    sink(arms, tors, lambda q: Vector((q.x, q.y - SPINE_Y, 0.0)), lambda v: arm_t(fr, v) > 0.35, 0.004)


def arm_axis_point(fr, v):
    side = ".L" if v.x > 0 else ".R"
    sh, el = fr.bone("UpperArm" + side)
    _, wr = fr.bone("LowerArm" + side)
    t = arm_t(fr, v)
    if t <= 1.0:
        return sh + (el - sh) * t
    return el.lerp(wr, min(t - 1.0, 1.0))


def arm_t(fr, v):
    """A point's place along its arm: 0 shoulder joint, 1 elbow, 2 wrist (negative: in towards the torso)."""
    side = ".L" if v.x > 0 else ".R"
    sh, el = fr.bone("UpperArm" + side)
    _, wr = fr.bone("LowerArm" + side)
    ax = abs(v.x)
    if ax <= abs(el.x):
        return (ax - abs(sh.x)) / (abs(el.x) - abs(sh.x))
    return 1.0 + (ax - abs(el.x)) / (abs(wr.x) - abs(el.x))


# ---------------------------------------------------------------- skin weights

def blend_chain(z, joints, bones, halves):
    """Weights along a vertical chain: bones[i] between joints[i-1] and joints[i] (bones[0] below joints[0], the
    last above the last joint), each joint blended over +-halves[i]."""
    s = [smooth(-h, h, z - j) for j, h in zip(joints, halves)]
    w = {bones[0]: 1 - s[0]}
    for i in range(1, len(bones) - 1):
        w[bones[i]] = w.get(bones[i], 0.0) + s[i - 1] - s[i]
    w[bones[-1]] = w.get(bones[-1], 0.0) + s[-1]
    return w


def spine_weights(fr, z):
    j = [fr.bone("Abdomen")[0].z, fr.bone("Torso")[0].z, fr.bone("Chest")[0].z, fr.bone("Neck")[0].z]
    return blend_chain(z, j, ["Hips", "Abdomen", "Torso", "Chest", "Neck"], [0.04, 0.05, 0.05, 0.022])


def mix(*parts):
    """Sum of (weight, {bone: w}) parts."""
    out = {}
    for k, w in parts:
        if k <= 0.0:
            continue
        for b, x in w.items():
            out[b] = out.get(b, 0.0) + k * x
    return out


def torso_weights(fr, v):
    side = ".L" if v.x > 0 else ".R"
    ax = abs(v.x)
    sh = fr.bone("Shoulder" + side)[0]
    ua = fr.bone("UpperArm" + side)[0]
    # the shoulder girdle: the top of the torso out towards the arm follows the shoulder bone, and right on top of the
    # joint (under the deltoid's cap) a little of the upper arm -- not the parts in front of or behind it, which would
    # swing up with the arm
    ws = smooth(abs(sh.x) - 0.02, abs(ua.x) - 0.005, ax) * smooth(ua.z - 0.13, ua.z - 0.035, v.z)
    top = smooth(-0.01, 0.025, (v.z - ua.z) - 0.6 * abs(v.y - ua.y))
    wu = 0.4 * smooth(abs(ua.x) - 0.01, abs(ua.x) + 0.035, ax) * top
    return mix((1 - ws, spine_weights(fr, v.z)), (ws * (1 - wu), {"Shoulder" + side: 1.0}), (ws * wu, {"UpperArm" + side: 1.0}))


def arm_weights(fr, v, side):
    t = arm_t(fr, v)
    wu = smooth(-0.3, 0.4, t)
    wl = smooth(0.9, 1.1, t)
    wh = smooth(1.92, 2.04, t)
    core = mix((1 - wu, {"Shoulder" + side: 1.0}), (wu * (1 - wl), {"UpperArm" + side: 1.0}),
               (wl * (1 - wh), {"LowerArm" + side: 1.0}), (wh, {"Hand" + side: 1.0}))
    # the root, deep in the torso, moves with the torso round it (the spine), so it never pokes out of the back or
    # the chest when the shoulder rolls
    deep = 1 - smooth(-0.3, 0.05, t)
    return mix((1 - deep, core), (deep, spine_weights(fr, v.z)))


def chain_weights(v, names, pts, before, before_reach=0.012):
    """Weights along a finger: names[i] from joint pts[i] to pts[i+1] (the last on to the tip), blended over +-4 mm
    at each joint; before the first joint (in the palm) blended into `before` (the hand) over +-before_reach."""
    cum = [0.0]
    for i in range(len(pts) - 1):
        cum.append(cum[-1] + (pts[i + 1] - pts[i]).length)
    best = None
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        s = (v - a).dot(ab) / ab.length_squared
        s = min(s, 1.0) if i == 0 else max(0.0, min(1.0, s)) if i < len(pts) - 2 else max(s, 0.0)
        d = (a + ab * s - v).length
        if best is None or d < best[0]:
            best = (d, cum[i] + s * ab.length)
    u = best[1]
    joints = [cum[j] for j in range(len(names))]
    return blend_chain(u, joints, [before] + list(names), [before_reach] + [0.004] * (len(names) - 1))


def finger_weights(fr, v, f, side):
    names, pts = hand_chain(fr, f, side)
    return chain_weights(v, names, pts, "Hand" + side, 0.014 if f != "Thumb" else 0.03)


def palm_weights(fr, v, side):
    sgn, wr, S, fy, kx = hand_frame(fr, side)
    tp = (abs(v.x) - abs(wr.x)) / (abs(kx) - abs(wr.x))
    # near the knuckles: share with the fingers' base bones (by how close the finger is across the palm)
    near = sorted(((abs(v.y - fy[f]), f) for f in fy))[:2]
    d0, d1 = near[0][0], near[1][0]
    k0 = d1 / (d0 + d1) if d0 + d1 > 1e-6 else 1.0
    wf = smooth(0.82, 1.08, tp) * 0.6
    fingers = {fr.chain(near[0][1], side)[0][0]: k0, fr.chain(near[1][1], side)[0][0]: 1 - k0}
    # the thumb's root swells the palm: a little of its first bone there
    th = hand_chain(fr, "Thumb", side)[1][0]
    wt = 0.35 * gauss((v - th).length, 0.016)
    wl = (1 - smooth(-0.06, 0.1, tp)) * 0.45                  # the wrist end shares with the forearm
    hand = {"Hand" + side: 1.0}
    return mix((1 - wf - wt - wl, hand), (wf, fingers), (wt, {fr.chain("Thumb", side)[0][0]: 1.0}), (wl, {"LowerArm" + side: 1.0}))


def foot_blend(z):
    """The anatomical ankle: the pack's Foot bone pivots at the ground under it."""
    return 1 - smooth(0.06, 0.11, z)


def leg_weights(fr, v, side):
    if abs(v.x) < 1e-4:                                       # (the crotch's gusset: both legs' own, shared evenly)
        return pelvis_weights(fr, v)
    t = leg_t(fr, side, v.z)
    wu = smooth(-0.1, 0.25, t)
    wl = smooth(0.9, 1.1, t)
    wf = foot_blend(v.z)
    return mix((1 - wu, spine_weights(fr, v.z)), (wu * (1 - wl) * (1 - wf), {"UpperLeg" + side: 1.0}),
               (wl * (1 - wf) * wu, {"LowerLeg" + side: 1.0}), (wf * wu, {"Foot" + side: 1.0}))


def pelvis_weights(fr, v):
    """The pelvis follows the thighs below the hip joints; the crotch's middle follows both thighs evenly (so it
    neither pinches in a squat nor tears in a stride)."""
    t = leg_t(fr, ".L", v.z)
    wleg = smooth(-0.1, 0.25, t)
    kl = smooth(-0.05, 0.05, v.x)                             # share of the left thigh (1 well left of the middle)
    return mix((1 - wleg, spine_weights(fr, v.z)), (wleg * kl, {"UpperLeg.L": 1.0}), (wleg * (1 - kl), {"UpperLeg.R": 1.0}))


def foot_weights(fr, v, side):
    ank = fr.bone("Foot" + side)[0]
    wf = max(foot_blend(v.z), smooth(0.0, 0.04, ank.y - v.y) * (1 - smooth(0.08, 0.12, v.z)))
    return mix((1 - wf, {"LowerLeg" + side: 1.0}), (wf, {"Foot" + side: 1.0}))


def weights_of(fr, v, tag):
    if tag == "torso":
        w = torso_weights(fr, v)
    elif tag.startswith("arm"):
        w = arm_weights(fr, v, tag[3:])
    elif tag.startswith("palm"):
        w = palm_weights(fr, v, tag[4:])
    elif tag[:-2] in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
        w = finger_weights(fr, v, tag[:-2], tag[-2:])
    elif tag.startswith("leg"):
        w = leg_weights(fr, v, tag[3:])
    elif tag == "pelvis":
        w = pelvis_weights(fr, v)
    else:
        w = foot_weights(fr, v, tag[4:])
    top = sorted(((x, b) for b, x in w.items() if x > 1e-4), reverse=True)[:4]
    total = sum(x for x, _ in top)
    return [(b, x / total) for x, b in top]


# ---------------------------------------------------------------- painted shading (vertex colours)

def shade(body, part, p):
    """A multiplier (0.7..1) on the skin at p: soft gradients that follow the muscle forms (under the pecs and the
    chest, between the abs, round the shoulder blades and under the collarbones, the spine, the knees, the glute
    fold), wide enough to fall across several faces so they read as shape under the game's lighting, never as bands."""
    m = 1.0
    ax, z = abs(p.x), p.z
    if part == "Torso":
        dy = p.y - SPINE_Y
        a = math.atan2(ax, -dy)
        front = smooth(0.1, 0.7, math.cos(a))
        back = smooth(0.1, 0.7, -math.cos(a))
        side = smooth(0.6, 1.2, a) * (1 - smooth(1.8, 2.4, a))
        if body == "masculine":
            # under the pecs: darkest at the fold, fading up over the pec and down onto the abs
            m -= 0.2 * front * gauss(z - 1.285, 0.026) * smooth(0.0, 0.04, ax) * (1 - smooth(0.13, 0.19, ax))
            # the abs: a soft central furrow and shallow dips between the rows, lighter on the blocks
            m -= 0.08 * front * gauss(ax, 0.016) * smooth(1.03, 1.08, z) * (1 - smooth(1.36, 1.42, z))
            for zg in (1.105, 1.17, 1.235):
                m -= 0.06 * front * gauss(z - zg, 0.016) * (1 - smooth(0.06, 0.1, ax))
            m -= 0.06 * front * gauss(ax - 0.085, 0.02) * smooth(1.03, 1.08, z) * (1 - smooth(1.24, 1.3, z))
            # the obliques / serratus side: a gentle shade down the flank, darker towards the hips
            m -= 0.08 * side * gauss(z - 1.08, 0.06)
        else:
            # under the chest and the tube top: a soft shadow, the waist's curve at the sides
            m -= 0.16 * front * gauss(z - 1.268, 0.024) * smooth(0.0, 0.04, ax) * (1 - smooth(0.12, 0.17, ax))
            m -= 0.05 * front * gauss(ax, 0.014) * smooth(1.13, 1.17, z) * (1 - smooth(1.24, 1.28, z))
            m -= 0.07 * side * gauss(z - 1.17, 0.06)
        zc = 1.452 if body == "masculine" else 1.444
        m -= 0.1 * front * gauss(z - zc + 0.018, 0.018) * smooth(0.02, 0.04, ax) * (1 - smooth(0.13, 0.17, ax))   # under the collarbones
        # the shoulder blades: soft shadow along their inner and lower edges, the spine's furrow between
        m -= 0.1 * back * gauss(ax - 0.035, 0.018) * smooth(1.3, 1.34, z) * (1 - smooth(1.42, 1.46, z))
        m -= 0.08 * back * gauss(z - 1.315, 0.022) * smooth(0.03, 0.05, ax) * (1 - smooth(0.11, 0.14, ax))
        m -= 0.07 * back * gauss(ax, 0.016) * smooth(1.02, 1.08, z) * (1 - smooth(1.42, 1.48, z))
    elif part == "Arms":
        sh = 0.15 if body == "masculine" else 0.12
        m -= 0.07 * gauss(ax - (sh + 0.09), 0.03) * smooth(-0.02, 0.0, p.z - 1.43)        # under the deltoid
        m -= 0.08 * gauss(ax - 0.334, 0.025) * smooth(0.0, 0.04, -(p.y + 0.06))             # the inside of the elbow
    elif part == "Legs":
        kz = 0.5 if body == "masculine" else 0.52
        m -= 0.08 * gauss(z - kz, 0.03) * smooth(0.0, 0.04, -(p.y + 0.09))                  # round the kneecaps
        m -= 0.07 * gauss(z - CROTCH[body] + 0.012, 0.025) * smooth(0.0, 0.04, p.y)       # the glute fold
    elif part == "Feet":
        m -= 0.08 * gauss(p.z - 0.004, 0.015)                                                # the sole's edge
    return max(0.7, m)


# ---------------------------------------------------------------- the body: neutral, shape keys, weights, proxy

class Body:
    """One frame, built: see the module doc."""

    def __init__(self, fr):
        self.fr = fr
        Var.set()
        self.pieces = generate(fr)
        self._orient()
        # the fitting proxy: each loft on its own (a union would leave the lofts' buried surfaces -- the thighs' tops
        # in the pelvis -- for cloth to settle on inside the body), 2 mm inflated
        lofts = {}
        for ps in self.pieces.values():
            for p, tag in ps:
                if tag.startswith(("palm", "Index", "Middle", "Ring", "Pinky", "Thumb")):
                    tag = "hand" + tag[-2:]
                lofts.setdefault(tag, []).append(p)
        self.proxy = {tag: self._tree(polys, inflate=0.002) for tag, polys in lofts.items()}
        self.solid = {tag: self._tree(polys) for tag, polys in lofts.items()}
        # per vertex (keyed by its position): tag, piece, weights, shade, neck (meets the face)
        self.verts = {}
        for piece, polys in self.pieces.items():
            for i, (poly, tag) in enumerate(polys):
                for j, v in enumerate(poly):
                    k = key(v)
                    if k in self.verts:
                        continue
                    self.verts[k] = {"pos": v.copy(), "tag": tag, "piece": piece,
                                     "shade": shade(fr.body, piece, v), "neck": piece == "Torso" and v.z >= fr.join - 0.003}
        for d in self.verts.values():
            d["weights"] = weights_of(fr, d["pos"], d["tag"])
        self._normals()

    @staticmethod
    def _tree(polys, inflate=0.0):
        verts, faces, index = [], [], {}
        for poly in polys:
            f = []
            for v in poly:
                k = key(v)
                if k not in index:
                    index[k] = len(verts)
                    verts.append(v.copy())
                f.append(index[k])
            faces.append(f)
        bm = bmesh.new()
        bv = [bm.verts.new(v) for v in verts]
        for f in faces:
            try:
                bm.faces.new([bv[i] for i in f])
            except ValueError:
                pass
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        if inflate:
            for v in bm.verts:
                v.co += v.normal * inflate
            bm.normal_update()
        tree = BVHTree.FromBMesh(bm)
        bm.free()
        return tree

    def _orient(self):
        """Every polygon wound facing out (the lofts' winding depends on their axes): each piece's faces made
        consistent and outward."""
        for piece, polys in self.pieces.items():
            bm = bmesh.new()
            index = {}
            faces = {}
            for i, (poly, _) in enumerate(polys):
                vs = []
                for v in poly:
                    k = key(v)
                    if k not in index:
                        index[k] = bm.verts.new(v)
                    vs.append(index[k])
                if len(set(vs)) < 3:
                    continue
                try:
                    faces[i] = bm.faces.new(vs)
                except ValueError:
                    pass
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.normal_update()
            for i, f in faces.items():
                poly = polys[i][0]
                n = Vector()
                for a in range(len(poly)):
                    n += poly[a].cross(poly[(a + 1) % len(poly)])
                if n.dot(f.normal) < 0:
                    polys[i] = (list(reversed(poly)), polys[i][1])
            bm.free()

    def _normals(self):
        """Smooth vertex normals of the neutral body, facing out (each piece's faces made consistent, outwards)."""
        for piece, polys in self.pieces.items():
            bm = bmesh.new()
            index = {}
            for poly, _ in polys:
                vs = []
                for v in poly:
                    k = key(v)
                    if k not in index:
                        index[k] = bm.verts.new(v)
                    vs.append(index[k])
                if len(set(vs)) < 3:
                    continue
                try:
                    bm.faces.new(vs)
                except ValueError:
                    pass
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.normal_update()
            for k, bv in index.items():
                if k in self.verts and "normal" not in self.verts[k]:
                    n = bv.normal.copy()
                    self.verts[k]["normal"] = n if n.length > 0.5 else Vector((0, 0, 1))
            bm.free()

    def buried(self, v, tag, depth=0.003, any_slot=False):
        """Is v (a vertex of loft `tag`) more than `depth` inside another loft of the same body region (slot)? (the
        thighs' inner sides inside each other, the arms' roots in the torso: never seen. Another region's piece -- the
        pelvis round the torso's bottom -- may be swapped for gear, so it doesn't count.)"""
        own = "hand" + tag[-2:] if tag.startswith(("palm", "Index", "Middle", "Ring", "Pinky", "Thumb")) else tag
        slot = slot_of(own)
        for t, tree in self.solid.items():
            if t == own or (slot_of(t) != slot and not any_slot):     # (another region's piece may not be worn)
                continue
            loc, n, _, dist = tree.find_nearest(v, 0.2)
            if loc is not None and (v - loc).dot(n) < -depth:
                return True
        return False

    def slot_polys(self, slot):
        """{material: polygons} of a body region's base part (SLOT_PIECES)."""
        out = {}
        for piece in SLOT_PIECES[slot]:
            mf = mat_of(self.fr, piece)
            for poly, tag in self.pieces[piece]:
                out.setdefault(mf(sum(poly, Vector()) / len(poly)), []).append(poly)
        return out

    def ref(self):
        """The body's reference for tools/convert_clothing_parts.gd: the pack bones' heads (to find the skeleton's
        bones) and per vertex: position, normal, shade, neck flag, weights by pack bone."""
        bones = {n: [round(h.x, 6), round(h.y, 6), round(h.z, 6)] for n, (h, t) in self.fr.b.items()}
        verts = []
        for d in self.verts.values():
            p, n = d["pos"], d["normal"]
            verts.append({"p": [round(p.x, 6), round(p.y, 6), round(p.z, 6)], "n": [round(n.x, 4), round(n.y, 4), round(n.z, 4)],
                          "part": loft_of(d["tag"]),
                          "s": round(d["shade"], 4), "neck": d["neck"], "w": [[b, round(x, 5)] for b, x in d["weights"]]})
        return {"bones": bones, "verts": verts}


# ---------------------------------------------------------------- fitting gear to the body

def subdivide(groups, max_edge=0.03, levels=2):
    """{material: polygons} split evenly (each polygon into quads round its centre and edge midpoints, the midpoints
    shared with the neighbours: no cracks), up to `levels` times while the mean edge is longer than `max_edge` -- so a
    big flat face of a pack outfit can bend round the body instead of cutting through it."""
    for _ in range(levels):
        edges = [(p[i] - p[(i + 1) % len(p)]).length for polys in groups.values() for p in polys for i in range(len(p))]
        if not edges or sum(edges) / len(edges) < max_edge:
            break
        mids = {}

        def mid(a, b):
            k = tuple(sorted((key(a), key(b))))
            if k not in mids:
                mids[k] = (a + b) * 0.5
            return mids[k]
        out = {}
        for name, polys in groups.items():
            new = []
            for p in polys:
                c = sum(p, Vector()) / len(p)
                n = len(p)
                for i in range(n):
                    new.append([p[i], mid(p[i], p[(i + 1) % n]), c, mid(p[(i - 1) % n], p[i])])
            out[name] = new
        groups = out
    return groups


def fit(groups, body, margin=0.007, iterations=4, snug=0.012):
    """{material: polygons} pushed out of the body (its proxy lofts, a little inflated) by `margin` where they sit
    inside it or closer than that -- a pack outfit made for the pack's body, refitted to this one. The outfit is
    subdivided first (subdivide()), and the push is smoothed over its own connectivity (so it moves as cloth, not as
    spikes), then enforced again."""
    groups = subdivide(groups)
    index, verts, adj = {}, [], []
    polys_idx = {}
    for name, polys in groups.items():
        out = []
        for poly in polys:
            f = []
            for v in poly:
                k = key(v)
                if k not in index:
                    index[k] = len(verts)
                    verts.append(v.copy())
                    adj.append(set())
                f.append(index[k])
            for a in range(len(f)):
                adj[f[a]].add(f[(a + 1) % len(f)])
                adj[f[(a + 1) % len(f)]].add(f[a])
            out.append(f)
        polys_idx[name] = out
    disp = [Vector() for _ in verts]

    def push_needed():
        """Per vertex: the push out of every loft it's inside or within `margin` of (None: clear of them all); round
        an arm (the nearest loft, clearly nearer than the torso), a pull in to `snug` if the cloth hangs further out
        (sleeves wrap the arm, centred on it, no step where the arm comes out)."""
        need = []
        for i, v in enumerate(verts):
            p = v + disp[i]
            total = None
            near = {}
            for tag, tree in body.proxy.items():
                loc, n, _, dist = tree.find_nearest(p, 0.25)
                if loc is None:
                    continue
                d = (p - loc).dot(n)
                near[tag] = (dist, d, n)
                if d < margin:
                    total = (total or Vector()) + n * (margin - d)
            if snug and total is None and near:
                tag = min(near, key=lambda t: near[t][0])
                torso = near.get("torso", (1.0,))[0]
                dist, d, n = near[tag]
                if tag.startswith("arm") and dist < torso - 0.015 and snug < d < 0.06:
                    total = n * (snug - d)
            need.append(total)
        return need

    for it in range(iterations):
        need = push_needed()
        for i, nv in enumerate(need):
            if nv is not None:
                disp[i] += nv
        for _ in range(3):                                    # smooth the push over the cloth
            disp = [(disp[i] * 0.5 + sum((disp[j] for j in adj[i]), Vector()) * (0.5 / len(adj[i]))) if adj[i] else disp[i]
                    for i in range(len(verts))]
    need = push_needed()                                      # (the smoothing may have pulled some back in: once more)
    for i, nv in enumerate(need):
        if nv is not None:
            disp[i] += nv
    moved = [verts[i] + disp[i] for i in range(len(verts))]
    return {name: [[moved[i] for i in f] for f in fs] for name, fs in polys_idx.items()}


def covered(body, slot, cloth_polys, reach=0.06):
    """The base part's polygons for `slot` that some of the cloth leaves showing ({material: polygons}). A point is
    under the cloth when rays out from it (along the body's normal, and tilted 30 deg four ways; starting 6 mm under
    the skin, so cloth lying right on it counts) hit the cloth within `reach` -- the straight one and another: skin
    stays under a real hole, or where a strap only half wraps the wrist -- or when it's buried in another loft. A
    polygon stays while any corner shows (so the skin always runs on under the cloth's edge); when most or all of its
    corners are hidden, its centre decides (the crotch's caps and seams go; a face reaching from under a cuff to the
    palm, hidden at both ends, stays)."""
    if not cloth_polys:
        return body.slot_polys(slot)
    tree = Body._tree(cloth_polys)

    def hidden_at(v, n, tag):
        u = n.orthogonal().normalized()
        w = n.cross(u).normalized()
        dirs = [n] + [(n * math.cos(0.52) + t * math.sin(0.52)).normalized() for t in (u, -u, w, -w)]
        hit = [tree.ray_cast(v - n * 0.006, dv, reach)[0] is not None for dv in dirs]
        return (hit[0] and sum(hit) >= 2) or (tag is not None and body.buried(v, tag))

    hidden = {}
    out = {}
    for name, polys in body.slot_polys(slot).items():
        for poly in polys:
            flags = []
            for v in poly:
                k = key(v)
                if k not in hidden:
                    d = body.verts.get(k)
                    hidden[k] = hidden_at(v, d["normal"] if d else Vector((0, 0, 1)), d["tag"] if d else None)
                flags.append(hidden[k])
            if sum(flags) * 2 > len(flags):           # (all or most corners hidden: the centre decides)
                n = Vector()
                for i in range(len(poly)):
                    n += poly[i].cross(poly[(i + 1) % len(poly)])
                c = sum(poly, Vector()) / len(poly)
                d = body.verts.get(key(poly[0]))
                if n.length > 1e-9 and hidden_at(c, n.normalized(), d["tag"] if d else None):
                    continue
            out.setdefault(name, []).append(poly)
    return out


def patch_holes(groups, kept, reach=0.1, body=None):
    """Body polygons (`kept`, from covered()) showing through a hole in the cloth (`groups`: {material: polygons}) --
    cloth above and below them, or either side of them, within `reach` -- take the nearest cloth's material, so the hole reads as cloth (a pack
    jacket's cut-away backpack). Returns `kept` with those moved to their cloth materials."""
    cloth = [(name, p) for name, polys in groups.items() for p in polys]
    if not cloth:
        return kept
    tree = Body._tree([p for _, p in cloth])
    names = [name for name, _ in cloth]
    out = {}
    for name, polys in kept.items():
        for poly in polys:
            c = sum(poly, Vector()) / len(poly)
            n = Vector()
            for i in range(len(poly)):
                n += poly[i].cross(poly[(i + 1) % len(poly)])
            side = n.cross(Vector((0, 0, 1)))
            side = side.normalized() if side.length > 1e-9 else Vector((1, 0, 0))
            o = c + (n.normalized() * 0.012 if n.length > 1e-9 else Vector())      # (at the cloth's depth)
            hit = lambda d: tree.ray_cast(c, d, reach)[0] is not None or tree.ray_cast(o, d, reach)[0] is not None
            d = body.verts.get(key(poly[0])) if body else None
            if d and any(body.buried(v, d["tag"], depth=0.0005, any_slot=True) for v in poly + [c]):   # (partly inside the body: stays skin)
                out.setdefault(name, []).append(poly)
            elif (hit(Vector((0, 0, 1))) and hit(Vector((0, 0, -1)))) or (hit(side) and hit(-side)):
                near = tree.find_nearest(c)
                out.setdefault(names[near[2]] if near[2] is not None and near[2] < len(names) else name, []).append(poly)
            else:
                out.setdefault(name, []).append(poly)
    return out
