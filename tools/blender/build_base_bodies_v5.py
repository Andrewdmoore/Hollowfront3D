## Bare base bodies v5, STAGE 1: a new body for both frames, built from scratch, for review. Nothing here is used by
## the game: the v4 body (tools/blender/gear/base_body_lib.py) stays in use until v5 is approved, rigged and fitted.
## The target is docs/Reference/Target_Body.jpg: level wide shoulders, a clear trapezius slope from the shoulder up to
## a thick short neck, a broad chest tapering to the waist, the arms hanging straight down beside the torso (in line
## with it from the side) with a small gap at the waist, the hands beside the thighs, an upright stand, in big flat
## facets. Frame B is a natural female version of the same athletic build.
##
## How it is built:
##  - On the pack rig's own joints (the humanoid skeleton every clip and every piece of gear is made for): the joints
##    are read from the packs' FBX, nothing is moved.
##  - IN THE STANCE, not in the T-pose. The shoulders are the point of this body, and a shoulder modelled with the arm
##    out sideways does not survive the arm coming down 80 degrees. So the rig is posed first (STANCE: the upper arm,
##    forearm and hand aimed down, the fingers curled a little; Pose is plain forward kinematics on the rest joints)
##    and every piece is modelled round the POSED joints. Stage 2 skins the mesh to the posed skeleton and takes the
##    pose back out, which gives the rest-pose mesh the game needs; the pose is saved in the .blend for that
##    (scene["v5_stance"]: per frame, the rest joints and each posed bone's rotation).
##  - Each piece is a loft of flat rings with few sides, flat shaded: the facets are the style. The pieces overlap where
##    they meet (the deltoid in the shoulder, the thighs in the pelvis), like v4's.
##  - The region split and the underwear are v4's: Body_Torso / Body_Arms / Body_Hands / Body_Legs / Body_Feet per
##    frame; boxers on both frames, a tube top on Frame B.
## Writes assets/characters/base_bodies/base_bodies_v5.blend (collections V5_Frame_A / V5_Frame_B, the default heads,
## the current v4 bodies in the same stance for comparison) and assets/renders/characters/v5/V5_COMPARE.png (the
## reference | per frame: front, side, back, 3/4, each as v4 | v5; composed by tools/v5_compare_sheet.py).
## Run (the packs must be in assets/packs/; python with PIL on PATH for the sheet):
##   blender -b --factory-startup --python tools/blender/build_base_bodies_v5.py [-- --preview <dir>] [-- --no-v4]
## (--preview: tiles and sheet into <dir>, no .blend, for looking while tuning.)
import bpy, bmesh, json, math, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "gear"))
from mathutils import Vector, Matrix, Quaternion
import gear_lib as G
import appearance_lib as A

REPO = G.REPO
OUT_BLEND = os.path.join(REPO, "assets", "characters", "base_bodies", "base_bodies_v5.blend")
OUT_DIR = os.path.join(REPO, "assets", "renders", "characters", "v5")
OUT_PNG = os.path.join(OUT_DIR, "V5_COMPARE.png")
SHEET_TOOL = os.path.join(REPO, "tools", "v5_compare_sheet.py")
FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))
X = Vector((1, 0, 0))            # the character's left
BODIES = ("masculine", "feminine")
LETTER = {"masculine": "A", "feminine": "B"}
PIECES = ("Torso", "Arms", "Hands", "Legs", "Feet")
SKIN, UNDER = "Skin", "Underwear"
UNDER_COLOR = (0.2, 0.2, 0.21)

## The stance the body is modelled in, in degrees as seen in the stand: "out" from the front (away from the midline),
## "fwd" from the side (forward of straight down). The fingers' three joints curl by "curl"; "thumb": how far forward of
## the hand's own line each thumb bone points (0 = along the fingers).
STANCE = {
    "UpperArm": {"out": 10.0, "fwd": -2.0},
    "LowerArm": {"out": 11.0, "fwd": 7.0},
    "Hand": {"out": 4.0, "fwd": 9.0},
    "curl": (16.0, 22.0, 16.0),
    "thumb": (0.55, 0.40, 0.30),
}

# ---------------------------------------------------------------- the rig and its pose

def load_rig(body):
    """The pack rig's bones: {name: {"head", "tail", "parent"}} in pack space (Z up, the front at -Y, metres)."""
    G.reset_scene()
    bpy.ops.import_scene.fbx(filepath=os.path.join(A.PACK_FBX[body], "Casual.fbx"))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mw = arm.matrix_world
    bones = {b.name: {"head": mw @ b.head_local, "tail": mw @ b.tail_local, "parent": b.parent.name if b.parent else None}
             for b in arm.data.bones}
    G.reset_scene()
    return bones


def chain(bones, finger, side=".L"):
    """A finger's bones, base first (the frames number them differently: Index1-3 / Index2-4)."""
    return sorted(n for n in bones if n.endswith(side) and n[:-2].rstrip("0123456789") == finger)


def mirror_q(q):
    return Quaternion((q.w, q.x, -q.y, -q.z))


class Pose:
    """Forward kinematics on the rest joints: rot[bone] turns the bone (and its children) about its own head, given in
    rest-space axes. A right-side bone takes its left twin's turn, mirrored."""

    def __init__(self, bones):
        self.bones = bones
        self.rot = {}
        self._m = {}

    def turn(self, name):
        if name in self.rot:
            return self.rot[name]
        if name.endswith(".R") and name[:-2] + ".L" in self.rot:
            return mirror_q(self.rot[name[:-2] + ".L"])
        return None

    def matrix(self, name):
        """Rest space -> posed space for what follows `name`."""
        if name is None:
            return Matrix.Identity(4)
        if name not in self._m:
            m = self.matrix(self.bones[name]["parent"])
            q = self.turn(name)
            if q is not None:
                h = self.bones[name]["head"]
                m = m @ Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h)
            self._m[name] = m
        return self._m[name]

    def head(self, name):
        return self.matrix(self.bones[name]["parent"]) @ self.bones[name]["head"]

    def tail(self, name):
        return self.matrix(name) @ self.bones[name]["tail"]

    def aim(self, name, direction, to=None):
        """Turns `name` so it points along `direction` (posed space); `to`: the rest point it points at (its tail)."""
        b = self.bones[name]
        rest = ((to if to is not None else b["tail"]) - b["head"]).normalized()
        parent = self.matrix(b["parent"]).to_3x3()
        self.rot[name] = rest.rotation_difference(parent.inverted() @ direction.normalized())
        self._m.clear()

    def flex(self, name, axis, deg):
        self.rot[name] = Quaternion(axis, math.radians(deg))
        self._m.clear()


def down(out, fwd):
    return Vector((math.tan(math.radians(out)), -math.tan(math.radians(fwd)), -1.0)).normalized()


def stance(bones):
    """The rig in the stance (left side set; the right mirrors it)."""
    pose = Pose(bones)
    pose.aim("UpperArm.L", down(**STANCE["UpperArm"]), bones["LowerArm.L"]["head"])
    pose.aim("LowerArm.L", down(**STANCE["LowerArm"]), bones["Hand.L"]["head"])
    pose.aim("Hand.L", down(**STANCE["Hand"]))
    # the fingers lie along +X at rest, palm down: curling them is a turn about +Y
    for f in ("Index", "Middle", "Ring", "Pinky"):
        for name, deg in zip(chain(bones, f), STANCE["curl"]):
            pose.flex(name, Vector((0, 1, 0)), deg)
    # the thumb points forward and out at rest: it is laid along the hand, a little forward of the palm's edge
    hand_dir = (pose.tail("Hand.L") - pose.head("Hand.L")).normalized()
    for name, fwd in zip(chain(bones, "Thumb"), STANCE["thumb"]):
        pose.aim(name, hand_dir + FRONT * fwd - X * 0.12)
    return pose


# ---------------------------------------------------------------- rings and lofts

def spow(c, e):
    return math.copysign(abs(c) ** e, c)


def pair(r):
    return r if isinstance(r, (tuple, list)) else (r, r)


def ring(c, u, v, ru, rv, n=8, a0=None, p=2.0):
    """A flat ring of n points round c in the plane of u and v: a superellipse (p: 2 round, higher boxier) with its own
    radius each way -- ru = (towards +u, towards -u), rv likewise. a0: the first point's angle from +u (default half a
    step, so a facet faces +u)."""
    ru, rv = pair(ru), pair(rv)
    a0 = math.pi / n if a0 is None else a0
    e = 2.0 / p
    out = []
    for k in range(n):
        a = a0 + 2 * math.pi * k / n
        cu, sv = spow(math.cos(a), e), spow(math.sin(a), e)
        if abs(cu) < 1e-9:
            cu = 0.0
        if abs(sv) < 1e-9:
            sv = 0.0
        out.append(c + u * (cu * (ru[0] if cu >= 0 else ru[1])) + v * (sv * (rv[0] if sv >= 0 else rv[1])))
    return out


def loft(rings, mats=SKIN, cap0=True, cap1=True):
    """[(polygon, material)]: quads between consecutive rings (mats: one name, or one per band), the ends capped."""
    out = []
    n = len(rings[0])
    band = (lambda i: mats) if isinstance(mats, str) else (lambda i: mats[min(i, len(mats) - 1)])
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for k in range(n):
            out.append(([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]], band(i)))
    if cap0:
        out.append((list(reversed(rings[0])), band(0)))
    if cap1:
        out.append((list(rings[-1]), band(len(rings) - 2)))
    return out


def mirrored(polys):
    return [([Vector((-v.x, v.y, v.z)) for v in reversed(p)], m) for p, m in polys]


def lerp(a, b, t):
    return a + (b - a) * t


def axes(d):
    """(out, front) across a limb running along d."""
    u = (X - d * X.dot(d)).normalized()
    return u, d.cross(u).normalized()


# ---------------------------------------------------------------- the shapes (metres, pack space)

## Torso rows, bottom to top: (z, half-width, front depth, back depth, boxiness). Round TORSO_Y (the spine's line; the
## shoulder joints sit at y -0.06, so the arm hangs on the torso's side midline). The last rows are the trapezius: a
## straight slope from the shoulder's edge up to the neck's base. Then the neck: NECK rows, and a top ring slanted
## from under the chin up to the nape (NECK_TOP: z at the front, z at the back, half-width, front, back).
SHAPE = {
    "masculine": {
        "torso_y": -0.05,
        "torso": [
            (0.985, 0.150, 0.098, 0.090, 2.8), (1.03, 0.142, 0.100, 0.090, 2.8), (1.10, 0.136, 0.102, 0.090, 2.8),
            (1.17, 0.142, 0.106, 0.094, 3.0), (1.24, 0.153, 0.112, 0.102, 3.0), (1.305, 0.168, 0.118, 0.112, 3.2),
            (1.322, 0.176, 0.146, 0.116, 3.8), (1.40, 0.186, 0.150, 0.122, 3.8), (1.44, 0.182, 0.118, 0.116, 3.0),
            (1.468, 0.156, 0.092, 0.108, 2.6), (1.495, 0.130, 0.078, 0.100, 2.4), (1.522, 0.106, 0.068, 0.092, 2.3),
            (1.545, 0.088, 0.062, 0.084, 2.3)],
        "neck": [(1.562, 0.078, 0.058, 0.076, 2.3)],
        "neck_top": (1.570, 1.630, 0.074, 0.054, 0.070),
        "tube": None,
        # the arm, shoulder to wrist: (segment, t along it, (out, in), (front, back), shift outward). Segment 0 runs
        # from the shoulder joint to the elbow (t < 0: above the joint, the deltoid's cap), 1 from the elbow to the wrist
        "arm": [
            (0, -0.20, (0.040, 0.050), (0.050, 0.048), -0.012),
            (0, -0.08, (0.072, 0.060), (0.070, 0.066), 0.006),
            (0, 0.12, (0.088, 0.060), (0.082, 0.078), 0.016),
            (0, 0.38, (0.078, 0.056), (0.074, 0.070), 0.012),
            (0, 0.60, (0.062, 0.056), (0.070, 0.064), 0.004),
            (0, 0.84, (0.054, 0.052), (0.060, 0.056), 0.0),
            (0, 1.00, (0.050, 0.050), (0.052, 0.054), 0.0),
            (1, 0.20, (0.058, 0.052), (0.058, 0.054), 0.0),
            (1, 0.55, (0.048, 0.045), (0.049, 0.046), 0.0),
            (1, 0.88, (0.032, 0.032), (0.040, 0.040), 0.0),
            (1, 1.00, (0.030, 0.030), (0.038, 0.038), 0.0)],
        "arm_p": 2.8,
        # the hand: the palm's half-thickness, a finger's half-width and half-thickness, the thumb's half-size
        "hand": {"palm": 0.020, "finger": (0.0125, 0.011), "thumb": 0.015},
        # the pelvis, top to bottom: (z, half-width, front, back, boxiness); the last row closes it at the crotch
        "pelvis": [
            (1.04, 0.142, 0.100, 0.092, 2.8), (1.00, 0.166, 0.104, 0.106, 2.8), (0.95, 0.196, 0.108, 0.128, 2.6),
            (0.905, 0.206, 0.104, 0.130, 2.4), (0.872, 0.176, 0.092, 0.114, 2.2)],
        # a leg: (segment, t, (out, in), (front, back)); segment 0 the thigh (hip joint to knee), 1 the shin
        "leg": [
            (0, -0.04, (0.050, 0.090), (0.096, 0.108)),
            (0, 0.14, (0.090, 0.108), (0.112, 0.116)),
            (0, 0.33, (0.090, 0.100), (0.118, 0.106)),
            (0, 0.60, (0.080, 0.084), (0.106, 0.092)),
            (0, 0.86, (0.068, 0.068), (0.084, 0.072)),
            (0, 1.00, (0.065, 0.064), (0.078, 0.066)),
            (1, 0.10, (0.063, 0.062), (0.068, 0.074)),
            (1, 0.28, (0.076, 0.068), (0.062, 0.094)),
            (1, 0.60, (0.058, 0.054), (0.054, 0.070)),
            (1, 0.86, (0.046, 0.043), (0.048, 0.052))],
        "leg_p": 2.8,
        "boxer": 0.33,
        # a foot: (how far forward of the ankle joint, (out, in), top above the ground)
        "foot": [(-0.062, (0.032, 0.030), 0.055), (-0.030, (0.046, 0.042), 0.105), (0.030, (0.050, 0.044), 0.098),
                 (0.085, (0.058, 0.048), 0.070), (0.150, (0.066, 0.052), 0.052), (0.200, (0.062, 0.050), 0.040),
                 (0.228, (0.048, 0.040), 0.030)],
    },
    "feminine": {
        "torso_y": -0.05,
        "torso": [
            (1.06, 0.130, 0.090, 0.088, 2.6), (1.11, 0.116, 0.086, 0.082, 2.6), (1.165, 0.108, 0.084, 0.080, 2.6),
            (1.22, 0.114, 0.088, 0.084, 2.7), (1.27, 0.126, 0.100, 0.092, 2.8), (1.31, 0.136, 0.122, 0.098, 3.0),
            (1.355, 0.142, 0.124, 0.100, 3.0), (1.395, 0.146, 0.104, 0.100, 2.9), (1.43, 0.144, 0.090, 0.096, 2.8),
            (1.458, 0.132, 0.078, 0.092, 2.6), (1.482, 0.110, 0.067, 0.085, 2.4), (1.506, 0.088, 0.059, 0.077, 2.3),
            (1.528, 0.070, 0.054, 0.068, 2.2)],
        "neck": [(1.552, 0.059, 0.051, 0.061, 2.2)],
        "neck_top": (1.572, 1.618, 0.056, 0.049, 0.058),
        "tube": (1.27, 1.395),
        "arm": [
            (0, -0.14, (0.032, 0.040), (0.040, 0.038), -0.008),
            (0, -0.05, (0.056, 0.048), (0.055, 0.052), 0.004),
            (0, 0.09, (0.066, 0.048), (0.063, 0.060), 0.011),
            (0, 0.33, (0.058, 0.046), (0.057, 0.054), 0.008),
            (0, 0.57, (0.049, 0.045), (0.054, 0.050), 0.002),
            (0, 0.83, (0.043, 0.042), (0.047, 0.045), 0.0),
            (0, 1.00, (0.040, 0.040), (0.042, 0.043), 0.0),
            (1, 0.20, (0.045, 0.041), (0.045, 0.043), 0.0),
            (1, 0.55, (0.037, 0.035), (0.038, 0.036), 0.0),
            (1, 0.88, (0.026, 0.026), (0.032, 0.032), 0.0),
            (1, 1.00, (0.025, 0.025), (0.031, 0.031), 0.0)],
        "arm_p": 2.6,
        "hand": {"palm": 0.016, "finger": (0.0105, 0.0095), "thumb": 0.0125},
        "pelvis": [
            (1.115, 0.116, 0.086, 0.084, 2.6), (1.07, 0.146, 0.092, 0.100, 2.6), (1.02, 0.172, 0.096, 0.122, 2.5),
            (0.975, 0.180, 0.094, 0.126, 2.4), (0.942, 0.154, 0.084, 0.110, 2.2)],
        "leg": [
            (0, -0.04, (0.048, 0.082), (0.090, 0.104)),
            (0, 0.13, (0.086, 0.090), (0.104, 0.114)),
            (0, 0.33, (0.084, 0.088), (0.106, 0.100)),
            (0, 0.60, (0.072, 0.076), (0.092, 0.082)),
            (0, 0.86, (0.058, 0.060), (0.072, 0.064)),
            (0, 1.00, (0.055, 0.055), (0.066, 0.058)),
            (1, 0.10, (0.053, 0.053), (0.058, 0.064)),
            (1, 0.28, (0.062, 0.056), (0.053, 0.080)),
            (1, 0.60, (0.048, 0.045), (0.046, 0.058)),
            (1, 0.86, (0.038, 0.036), (0.040, 0.044))],
        "leg_p": 2.6,
        "boxer": 0.28,
        "foot": [(-0.055, (0.027, 0.025), 0.048), (-0.027, (0.038, 0.035), 0.096), (0.028, (0.042, 0.037), 0.090),
                 (0.078, (0.049, 0.040), 0.062), (0.138, (0.055, 0.044), 0.046), (0.184, (0.052, 0.042), 0.035),
                 (0.210, (0.040, 0.034), 0.026)],
    },
}
TORSO_N = 12
LIMB_N = 8


def torso_ring(sh, z, W, F, B, p, tilt=0.0):
    """A torso section: 12 points, one on each midline and each side. tilt: how much higher the back is than the front."""
    pts = ring(Vector((0, sh["torso_y"], z)), X, FRONT, W, (F, B), TORSO_N, 0.0, p)
    if tilt:
        for q in pts:
            t = (q.y - (sh["torso_y"] - F)) / (F + B)             # 0 at the front, 1 at the back
            q.z += tilt * t
    return pts


def torso(sh):
    rows = sh["torso"] + sh["neck"]
    rings = [torso_ring(sh, *r) for r in rows]
    zf, zb, W, F, B = sh["neck_top"]
    rings.append(torso_ring(sh, zf, W, F, B, 2.2, tilt=zb - zf))
    mats = []
    for a, b in zip(rows, rows[1:] + [rows[-1]]):
        mid = (a[0] + b[0]) / 2
        mats.append(UNDER if sh["tube"] and sh["tube"][0] < mid < sh["tube"][1] else SKIN)
    return loft(rings, mats)


def arm(sh, pose):
    """The left arm round the posed joints, the deltoid's cap to the wrist."""
    S, E, W = pose.head("UpperArm.L"), pose.head("LowerArm.L"), pose.head("Hand.L")
    d = [(E - S).normalized(), (W - E).normalized()]
    ax = [axes(d[0]), axes(d[1])]
    mid = axes((d[0] + d[1]).normalized())
    rings = []
    for seg, t, ru, rv, shift in sh["arm"]:
        a, b = (S, E) if seg == 0 else (E, W)
        u, v = mid if (seg == 0 and t >= 1.0) else ax[seg]
        rings.append(ring(lerp(a, b, t) + u * shift, u, v, ru, rv, LIMB_N, None, sh["arm_p"]))
    return loft(rings)


def box(c, a, n, ha, hn):
    return [c + a * ha + n * hn, c - a * ha + n * hn, c - a * ha - n * hn, c + a * ha - n * hn]


def hand(sh, pose):
    """The left hand round the posed joints: the palm (wrist to knuckles), four fingers and the thumb, square in
    section, three segments each along the rig's finger bones."""
    bones = pose.bones
    hs = sh["hand"]
    W = pose.head("Hand.L")
    fingers = {f: chain(bones, f) for f in ("Index", "Middle", "Ring", "Pinky", "Thumb")}
    knuckle = {f: pose.head(fingers[f][0]) for f in fingers}
    centre = sum((knuckle[f] for f in ("Index", "Middle", "Ring", "Pinky")), Vector()) / 4
    d = (centre - W).normalized()
    a = knuckle["Index"] - knuckle["Pinky"]                     # across the palm, towards the thumb's side
    a = (a - d * a.dot(d)).normalized()
    n = d.cross(a).normalized()
    half = (knuckle["Index"] - knuckle["Pinky"]).length / 2 + hs["finger"][0]
    arm_w = sh["arm"][-1]
    out = loft([box(W - d * 0.004, a, n, arm_w[3][0] * 0.94, arm_w[2][0] * 0.9),
                box(lerp(W, centre, 0.42) + a * 0.004, a, n, half * 0.98, hs["palm"] * 1.12),
                box(centre + d * 0.004, a, n, half, hs["palm"] * 0.86)])
    for f, names in fingers.items():
        thumb = f == "Thumb"
        pts = [pose.head(x) for x in names] + [pose.tail(names[-1])]
        if thumb:                                               # (the thumb grows out of the palm's edge)
            pts = [lerp(W, knuckle["Index"], 0.22) + a * 0.012] + pts
        hw, ht = (hs["thumb"], hs["thumb"] * 0.9) if thumb else hs["finger"]
        rings = []
        for i, q in enumerate(pts):
            dd = ((pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])).normalized()
            fa = (a - dd * a.dot(dd)).normalized()
            fn = dd.cross(fa).normalized()
            k = 1.0 - 0.22 * i / (len(pts) - 1)
            if thumb and i == 0:
                k = 1.25
            rings.append(box(q, fa, fn, hw * k, ht * k))
        out += loft(rings)
    return out


def legs(sh, bones):
    """The pelvis and the left leg down to the ankle (the right leg is mirrored by the caller)."""
    rows = sh["pelvis"]
    pelvis = loft([ring(Vector((0, sh["torso_y"], z)), X, FRONT, W, (F, B), TORSO_N, 0.0, p) for z, W, F, B, p in rows], UNDER)
    H, K, An = bones["UpperLeg.L"]["head"], bones["LowerLeg.L"]["head"], bones["Foot.L"]["head"]
    rings, mats = [], []
    for seg, t, ru, rv in sh["leg"]:
        a, b = (H, K) if seg == 0 else (K, An)
        rings.append(ring(lerp(a, b, t), X, FRONT, ru, rv, LIMB_N, None, sh["leg_p"]))
        mats.append(UNDER if seg == 0 and t < sh["boxer"] - 1e-6 else SKIN)
    return pelvis, loft(rings, mats)


def foot(sh, bones):
    """The left foot: the ankle's stub and the foot itself, heel to toes, flat on the ground."""
    An = bones["Foot.L"]["head"]
    last = sh["leg"][-1]
    K = bones["LowerLeg.L"]["head"]
    top = lerp(K, An, last[1] - 0.04)
    stub = loft([ring(Vector((top.x, top.y, z)), X, FRONT, [r * k for r in last[2]], [r * k for r in last[3]], LIMB_N, None, sh["leg_p"])
                 for z, k in ((top.z, 1.0), (0.03, 1.12))])
    rings = []
    for fwd, w, h in sh["foot"]:
        c = Vector((An.x, An.y - fwd, h / 2))
        rings.append(ring(c, X, UP, w, h / 2, LIMB_N, None, 4.0))
    return stub + loft(rings)


def build(body, bones, pose):
    """{piece: [(polygon, material)]} of one frame, in the stance."""
    sh = SHAPE[body]
    pelvis, leg = legs(sh, bones)
    a, h, f = arm(sh, pose), hand(sh, pose), foot(sh, bones)
    return {"Torso": torso(sh), "Arms": a + mirrored(a), "Hands": h + mirrored(h),
            "Legs": pelvis + leg + mirrored(leg), "Feet": f + mirrored(f)}


# ---------------------------------------------------------------- objects

MATS = {}


def lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def make_materials(head_skin):
    """Skin: the default head's own Skin material's colour; the underwear: a plain dark neutral."""
    b = next(n for n in head_skin.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    skin = (tuple(b.inputs["Base Color"].default_value), b.inputs["Roughness"].default_value)
    for key, (col, rough) in ((SKIN, skin), (UNDER, ((*lin(UNDER_COLOR), 1.0), 0.85))):
        m = bpy.data.materials.new("BaseBodyV5_" + key)
        m.use_nodes = True
        bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = col
        bsdf.inputs["Roughness"].default_value = rough
        m.diffuse_color = col
        MATS[key] = m


def mesh_object(name, polys, coll):
    """Flat-shaded object of [(polygon, material)]."""
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    coll.objects.link(ob)
    bm = bmesh.new()
    names = []
    for poly, mat in polys:
        try:
            f = bm.faces.new([bm.verts.new(v) for v in poly])
        except ValueError:
            continue
        if mat not in names:
            names.append(mat)
        f.material_index = names.index(mat)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for m in names:
        me.materials.append(MATS[m])
    for p in me.polygons:
        p.use_smooth = False
    return ob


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


# ---------------------------------------------------------------- the current (v4) body, in the same stance

def v4_data(body):
    """The v4 sculpt as the library builds it (T-pose): {piece: [(polygon, material)]} and each vertex's weights."""
    import base_body_lib as BL
    built = BL.Body(BL.Frame(body))
    pieces = {}
    for piece in PIECES:
        mf = BL.mat_of(built.fr, piece)
        pieces[piece] = [([v.copy() for v in poly], UNDER if mf(sum(poly, Vector()) / len(poly)) == BL.UNDER else SKIN)
                         for poly, _ in built.pieces[piece]]
    weights = {k: dict(d["weights"]) for k, d in built.verts.items()}
    return pieces, weights, BL.key


def v4_posed(data, pose):
    """The v4 pieces skinned into `pose` (linear blend on the sculpt's own weights)."""
    pieces, weights, key = data
    cache = {}

    def at(v):
        k = key(v)
        if k not in cache:
            w = weights[k]
            total = sum(w.values()) or 1.0
            cache[k] = sum(((pose.matrix(b) @ v) * (x / total) for b, x in w.items() if b in pose.bones), Vector())
        return cache[k]

    return {piece: [([at(v) for v in poly], m) for poly, m in polys] for piece, polys in pieces.items()}


# ---------------------------------------------------------------- the review tiles

VIEWS = [("front", 0.0), ("side", 90.0), ("back", 180.0), ("q34", 35.0)]
TILE = (560, 1040)
TILE_HEIGHT = 2.0                # metres a tile shows, top to bottom


def stage(sc):
    """A camera and two suns on one pivot (turned per view, so every view is lit the same way), a plain grey world."""
    pivot = bpy.data.objects.new("ReviewPivot", None)
    sc.collection.objects.link(pivot)
    cam = bpy.data.objects.new("ReviewCam", bpy.data.cameras.new("ReviewCam"))
    sc.collection.objects.link(cam)
    cam.parent = pivot
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = TILE_HEIGHT
    cam.location = (0, -10, 0.94)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    for name, energy, rot in (("Key", 3.2, (55, 8, -32)), ("Fill", 1.1, (72, 0, 48)), ("Rim", 0.6, (110, 0, 175))):
        sun = bpy.data.objects.new("Review" + name, bpy.data.lights.new("Review" + name, "SUN"))
        sc.collection.objects.link(sun)
        sun.parent = pivot
        sun.data.energy = energy
        sun.data.angle = 0.0
        sun.rotation_euler = tuple(math.radians(a) for a in rot)
    sc.world = bpy.data.worlds.new("ReviewWorld")
    sc.world.use_nodes = True
    bg = next(n for n in sc.world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.36, 0.38, 0.41, 1)
    bg.inputs["Strength"].default_value = 1.0
    engines = [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        if eng in engines:
            try:
                sc.render.engine = eng
                break
            except TypeError:
                continue
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = TILE
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    return pivot


def render_tiles(sc, pivot, figures, out_dir):
    """figures: {tag: [objects]}; one tile per figure and view -> <out_dir>/<tag>_<view>.png."""
    everything = {o for obs in figures.values() for o in obs}
    for tag, obs in figures.items():
        for o in everything:
            o.hide_render = o not in obs
        for view, deg in VIEWS:
            pivot.rotation_euler = (0, 0, math.radians(deg))
            sc.render.filepath = os.path.join(out_dir, "%s_%s.png" % (tag, view))
            bpy.ops.render.render(write_still=True)
    for o in everything:
        o.hide_render = False


# ---------------------------------------------------------------- main

def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview = args[args.index("--preview") + 1] if "--preview" in args else None
    with_v4 = "--no-v4" not in args
    rigs = {body: load_rig(body) for body in BODIES}
    poses = {body: stance(rigs[body]) for body in BODIES}
    current = {body: v4_posed(v4_data(body), poses[body]) for body in BODIES} if with_v4 else {}
    new = {body: build(body, rigs[body], poses[body]) for body in BODIES}
    G.reset_scene()
    sc = bpy.context.scene
    heads = {}
    for body in BODIES:
        hc = bpy.data.collections.new("DefaultHead_" + LETTER[body])
        sc.collection.children.link(hc)
        heads[body] = []
        for p in default_head(body):
            heads[body] += import_glb(p, hc)
    head_skin = next(s.material for o in heads["masculine"] for s in o.material_slots if s.material and s.material.name.startswith("Skin"))
    make_materials(head_skin)
    figures = {}
    stats = {}
    for body in BODIES:
        L = LETTER[body]
        for tag, source in (("v5", new), ("v4", current)):
            if body not in source:
                continue
            name = ("V5_Frame_%s" if tag == "v5" else "V4_Current_%s") % L
            coll = bpy.data.collections.new(name)
            sc.collection.children.link(coll)
            obs = []
            for piece in PIECES:
                ob = mesh_object("%s_%sBody_%s" % (L, "" if tag == "v5" else "V4", piece), source[body][piece], coll)
                obs.append(ob)
                if tag == "v5":
                    stats["%s %s" % (L, piece)] = sum(len(p.vertices) - 2 for p in ob.data.polygons)
            # the figure as it is looked at: the body with the frame's default head
            figures["%s_%s" % (L, tag)] = obs + heads[body]
    print("[base_bodies_v5] triangles", stats, "| A", sum(v for k, v in stats.items() if k[0] == "A"),
          "B", sum(v for k, v in stats.items() if k[0] == "B"))
    for body in BODIES:
        p = poses[body]
        S, E, W = p.head("UpperArm.L"), p.head("LowerArm.L"), p.head("Hand.L")
        print("[base_bodies_v5] %s posed: shoulder %s elbow %s wrist %s" % (body, tuple(round(x, 3) for x in S), tuple(round(x, 3) for x in E), tuple(round(x, 3) for x in W)))
    sc["v5_stance"] = json.dumps({body: {
        "stance": STANCE,
        "rest": {n: {"head": tuple(b["head"]), "tail": tuple(b["tail"]), "parent": b["parent"]} for n, b in rigs[body].items()},
        "rotations": {n: tuple(q) for n, q in poses[body].rot.items()}} for body in BODIES})
    pivot = stage(sc)
    tiles = preview or tempfile.mkdtemp(prefix="v5_tiles_")
    os.makedirs(tiles, exist_ok=True)
    render_tiles(sc, pivot, figures, tiles)
    out_png = os.path.join(preview, "V5_COMPARE.png") if preview else OUT_PNG
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    done = subprocess.run(["python", SHEET_TOOL, tiles, out_png], capture_output=True, text=True)
    print("[base_bodies_v5] sheet:", done.stdout.strip(), done.stderr.strip())
    if not preview:
        os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
        print("[base_bodies_v5] ->", OUT_BLEND, out_png)


main()
