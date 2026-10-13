## The Last Light: a small, cramped frontier cantina (~14 x 10 m, dome ~5 m at the centre). Pale worn plaster walls and
## dome over dark gunmetal ribs, pipes and machinery, a dark scuffed floor, arched doorways and porthole windows.
## Inside: a round bar for six stools (bartender in the ring) under a hanging machinery hub with a slow vent fan and
## dispenser tubes, four booths tucked into wall alcoves each under one low lamp, a tiny band corner with three salvaged
## instruments, two tall tables made from machine parts, pipes and an old screen.
## Lighting is dim and patchy: amber pools over the bar and each booth, cyan only on screens and the bar hub.
## No courtyard: the ground north of the bar is plain outpost ground again.
## Replaces everything in the Last_Light / _Interior / _Patio collections and keeps what last_light.py made outside
## them (the Hub's 72 deg opening and corridor D). The building has its own frame BF2 (origin at the room centre, same
## yaw as last_light.py's bar frame BF), placed so corridor D (which ends at BF y = -6) meets its south-west corner and
## the west side stays clear of the perimeter wall.
## Run on hollowfront_outpost.blend after ashfall_expand.py and last_light.py.
import math, random
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
STRUCT.add("sand_ash")                             # plaster gets the grimy wall variant like the other walls
D = math.radians
rng = random.Random(11)
sc = bpy.context.scene
assert sc.get("ashfall_expanded"), "run ashfall_expand.py first"
assert bpy.data.objects.get("Corridor_D_Floor"), "run last_light.py first (hub opening + corridor D)"

ROOT = bpy.data.collections["Hollowfront_Outpost"]
SD = collection("Social_District", ROOT)
BAR = "Last_Light"; INT = "Last_Light_Interior"; PAT = "Last_Light_Patio"
for c in (BAR, INT):
    collection(c, SD)
AX = Frame((0, 0, 0), D(-18))
BF0 = Frame(AX.at(7.0, 29.0), D(-18))             # last_light.py's bar frame (corridor D is built against it)
OFF = Vector((-2.2, -1.4))                         # room centre in BF0
BF = Frame(BF0.at(OFF.x, OFF.y), BF0.yaw)
UP = Vector((0, 0, 1))

# ----------------------------------------------------------------------- clear the previous bar (and the courtyard)
for c in (BAR, INT, PAT):
    if bpy.data.collections.get(c):
        for o in list(bpy.data.collections[c].objects):
            remove(o.name)
pc = bpy.data.collections.get(PAT)
if pc:
    bpy.data.collections.remove(pc)
for o in list(bpy.data.objects):
    if (o.name.startswith(("Light_LastLight_", "NPC_Patron_")) or o.name == "NPC_Bartender"
            or (o.name.startswith("Cam_") and o.name.endswith("_LastLight"))):
        remove(o.name)
sc["ashfall_new_objects"] = [n for n in sc.get("ashfall_new_objects", []) if bpy.data.objects.get(n)]

# ----------------------------------------------------------------------- geometry helpers (BF-local coordinates)
def grow(part, d=0.006):
    """Push every vertex 6 mm out from the part's centre. Neighbouring pieces then overlap instead of sharing
    vertices: Godot's import (outpost_import.gd) welds at 1 mm and would otherwise split each piece into fragments."""
    v, f = part
    c = sum((Vector(p) for p in v), Vector()) / len(v)
    return [tuple(Vector(p) + (Vector(p) - c).normalized() * d) for p in v], f


def hexa(bot, top):
    """Closed 8-vertex solid from a bottom and a top quad (corresponding corners)."""
    bot = [Vector(p) for p in bot]; top = [Vector(p) for p in top]
    a = sum(bot[i].x * bot[(i + 1) % 4].y - bot[(i + 1) % 4].x * bot[i].y for i in range(4))
    if a < 0:
        bot.reverse(); top.reverse()
    f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return grow(([tuple(p) for p in bot + top], f))


def beam(p, q, w=0.12, h=0.12, side=None):
    """Square-section beam from p to q; `side` sets the w axis (default: horizontal, perpendicular to the beam)."""
    p, q = Vector(p), Vector(q)
    d = (q - p).normalized()
    s = Vector(side).normalized() if side is not None else d.cross(UP)
    if s.length < 1e-6:
        s = Vector((1, 0, 0))
    s.normalize(); u = s.cross(d).normalized()
    c = [s * (w / 2) * i + u * (h / 2) * j for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    v = [tuple(p + o) for o in c] + [tuple(q + o) for o in c]
    f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return v, f


def cylx(x0, x1, y, z, r, seg=10, r1=None):
    """Cylinder along X. Replaces ashfall_lib's cylx, whose faces all point inwards (inside-out mesh)."""
    return xform(cylz(-z, y, x0, x1, r, seg, r1), Matrix.Rotation(math.pi / 2, 4, "Y"))


def cyly(y0, y1, x, z, r, seg=10, r1=None):
    """Cylinder along Y."""
    return rotz(cylx(y0, y1, -x, z, r, seg, r1), math.pi / 2)


def pipe(p, q, r, seg=6):
    p, q = Vector(p), Vector(q); d = q - p
    return xform(cylx(0, d.length, 0, 0, r, seg),
                 Matrix.Translation(p) @ Vector((1, 0, 0)).rotation_difference(d.normalized()).to_matrix().to_4x4())


def sector(cx, cy, z0, z1, r0, r1, a0, a1, seg=4):
    a = [a0 + (a1 - a0) * k / seg for k in range(seg + 1)]
    pts = [(cx + r1 * math.cos(t), cy + r1 * math.sin(t)) for t in a] + \
          [(cx + r0 * math.cos(t), cy + r0 * math.sin(t)) for t in reversed(a)]
    return prism(pts, z0, z1)


def sectors(cx, cy, z0, z1, r0, r1, a0=0.0, a1=2 * math.pi, n=16):
    """A ring / arc as n separate closed pieces, so each one gets a tight convex collision shape in Godot."""
    return [grow(sector(cx, cy, z0, z1, r0, r1, a0 + (a1 - a0) * k / n, a0 + (a1 - a0) * (k + 1) / n, 3)) for k in range(n)]


def at(part, x, y, yaw=0.0, z=0.0):
    return xform(part, Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Z"))


def face_yaw(frm, to):
    """Local yaw that turns local +y from `frm` towards `to` (NPC empties and seats face local +y)."""
    return math.atan2(to[1] - frm[1], to[0] - frm[0]) - math.pi / 2


def wedge(p, n, w, depth, h):
    """Sand drift: a ramp leaning on a wall at p (outward normal n), w half-width, `depth` out, `h` high."""
    p = Vector((p[0], p[1], 0)); n = Vector((n[0], n[1], 0)).normalized(); t = Vector((-n.y, n.x, 0))
    v = []
    for s in (-1, 1):
        b = p + t * w * s
        v += [tuple(b), tuple(b + n * depth), tuple(b + UP * h)]
    f = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
    return v, f


def spot(name, x, y, z, energy, color, size=110, blend=0.8, target=None, coll="Lights"):
    ob = light(name, BF, (x, y, z), energy, color, coll=coll, kind="SPOT", radius=0.2)
    ob.data.spot_size = D(size); ob.data.spot_blend = blend
    tgt = BF.at(*(target if target is not None else (x, y, 0.0)))
    ob.rotation_euler = Vector((0, 0, -1)).rotation_difference((tgt - ob.location).normalized()).to_euler()
    return ob


def text_obj(name, body, size, tone, coll, frame, at_, n, extrude=0.015, up=(0, 0, 1)):
    """Flat text mesh facing n (reading direction = up x n), centred at frame-local `at_`."""
    remove(name)
    cu = bpy.data.curves.new(name + "_crv", "FONT")
    cu.body = body; cu.size = size; cu.extrude = extrude
    cu.align_x = "CENTER"; cu.align_y = "CENTER"
    tmp = bpy.data.objects.new(name + "_tmp", cu)
    bpy.context.scene.collection.objects.link(tmp)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp); bpy.data.curves.remove(cu)
    n = Vector(n).normalized(); u = Vector(up).normalized(); r = u.cross(n)
    M = Matrix(((r.x, u.x, n.x, 0), (r.y, u.y, n.y, 0), (r.z, u.z, n.z, 0), (0, 0, 0, 1)))
    me.transform(M); me.name = name
    ob = bpy.data.objects.new(name, me)
    ob.location = frame.at(*at_); ob.rotation_euler = (0, 0, frame.yaw)
    ob["atlas_tone"] = tone
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


AMBER = (1.0, 0.6, 0.28); AMBER_SOFT = (1.0, 0.68, 0.38); CYAN = (0.35, 0.82, 1.0)

AMBER = (1.0, 0.6, 0.28); AMBER_SOFT = (1.0, 0.68, 0.38); CYAN = (0.35, 0.82, 1.0)
PLASTER, GUN, FLOOR_T = "sand_ash", "dark_metal", "dark_metal"

# ======================================================================= the shell outline
## Inner face of the main wall: a rounded rectangle (half extents A x B, corner radius R), walked counter-clockwise
## from the middle of the south side; t is the arc length along it.
A, B, R = 6.5, 4.4, 3.0
WH, RISE = 2.6, 2.2                    # wall height at the inner face, dome rise above it (inside ~4.8, outside ~5.05)
T0, T1 = 0.5, 0.4                      # wall thickness at the floor / at the top (battered outer face)
ax_, by_ = A - R, B - R
PIECES = [("L", (0, -B), (ax_, -B)), ("A", (ax_, -by_), -90), ("L", (A, -by_), (A, by_)), ("A", (ax_, by_), 0),
          ("L", (ax_, B), (-ax_, B)), ("A", (-ax_, by_), 90), ("L", (-A, by_), (-A, -by_)), ("A", (-ax_, -by_), 180),
          ("L", (-ax_, -B), (0, -B))]


def plen(p):
    return (Vector(p[2]) - Vector(p[1])).length if p[0] == "L" else R * math.pi / 2


PER = sum(plen(p) for p in PIECES)


def outline(t):
    """(point, outward normal) on the inner wall face at arc length t."""
    t %= PER
    for p in PIECES:
        L = plen(p)
        if t <= L + 1e-9:
            if p[0] == "L":
                a, b = Vector(p[1]), Vector(p[2]); d = (b - a).normalized()
                return a + d * t, Vector((d.y, -d.x))
            ang = D(p[2]) + t / R
            n = Vector((math.cos(ang), math.sin(ang)))
            return Vector(p[1]) + n * R, n
        t -= L
    return outline(0.0)


def nearest_t(pt):
    pt = Vector(pt)
    return min((k * 0.01 for k in range(int(PER / 0.01))), key=lambda t: (outline(t)[0] - pt).length)


def thick(z):
    return T0 + (T1 - T0) * min(max(z / WH, 0.0), 1.0)


def tdist(a, b):
    return abs((a - b + PER / 2) % PER - PER / 2)


def inner_y(x):
    """The room's inner face on the south side at x."""
    if abs(x) <= ax_:
        return -B
    return -by_ - math.sqrt(max(0.0, R * R - (abs(x) - ax_) ** 2))


# corridor D in this frame: inside walls at x CX0..CX1, ending at y = CY_END
CX0, CX1 = -8.1 - OFF.x, -5.9 - OFF.x
CY_END = -6.0 - OFF.y
CXC = (CX0 + CX1) / 2
tc0, tc1 = nearest_t((CX0, inner_y(CX0))), nearest_t((CX1, inner_y(CX1)))
T_COR, W_COR = (tc0 + tc1) / 2, abs(tc1 - tc0) / 2 + 0.05
DOOR_X = 0.6
T_DOOR = nearest_t((DOOR_X, B))
ALCOVES = [("01", nearest_t((-2.9, B))), ("02", nearest_t((A, 0.0))),
           ("03", nearest_t((ax_ + R * math.cos(D(-45)), -by_ + R * math.sin(D(-45))))), ("04", nearest_t((1.2, -B)))]
AD, AW = 1.3, 1.4                      # alcove depth beyond the inner face / mouth half-width
COR_SPRING, COR_RISE = 1.9, 0.55       # arches stay under the 2.6 m wall top
DOOR_SPRING, DOOR_RISE = 1.8, 0.55
OPEN = [dict(t=T_COR, w=W_COR, spring=COR_SPRING, rise=COR_RISE, kind="corridor"),
        dict(t=T_DOOR, w=1.1, spring=DOOR_SPRING, rise=DOOR_RISE, kind="door")] + \
       [dict(t=t, w=AW, spring=1.4, rise=0.6, kind="alcove") for _, t in ALCOVES]


def opening_at(t, pad=0.0):
    for o in OPEN:
        if tdist(t, o["t"]) < o["w"] + pad:
            return o
    return None


def arch_z(o, t):
    d = min(tdist(t, o["t"]), o["w"])
    return o["spring"] + o["rise"] * math.sqrt(max(0.0, 1 - (d / o["w"]) ** 2))


# ======================================================================= main wall, framing, floor
ts = [k * PER / int(PER / 0.3) for k in range(int(PER / 0.3))]
for o in OPEN:
    ts += [(o["t"] - o["w"]) % PER, (o["t"] + o["w"]) % PER]
ts.sort()
ts = [t for i, t in enumerate(ts) if i == 0 or t - ts[i - 1] > 0.04]
walls, beam_ring = [], []
for i, ta in enumerate(ts):
    tb = ts[(i + 1) % len(ts)]
    span = (tb - ta) % PER
    o = opening_at((ta + span / 2) % PER)
    (pa, na), (pb, nb) = outline(ta), outline(tb)
    za = arch_z(o, ta) if o else 0.0
    zb = arch_z(o, tb) if o else 0.0
    walls.append(hexa([(pa.x, pa.y, za), (pb.x, pb.y, zb), (*(pb + nb * thick(zb)), zb), (*(pa + na * thick(za)), za)],
                      [(pa.x, pa.y, WH), (pb.x, pb.y, WH), (*(pb + nb * T1), WH), (*(pa + na * T1), WH)]))
    beam_ring.append(hexa([(*(pa + na * (T1 - 0.02)), WH - 0.24), (*(pb + nb * (T1 - 0.02)), WH - 0.24),
                           (*(pb + nb * (T1 + 0.07)), WH - 0.24), (*(pa + na * (T1 + 0.07)), WH - 0.24)],
                          [(*(pa + na * (T1 - 0.02)), WH + 0.02), (*(pb + nb * (T1 - 0.02)), WH + 0.02),
                           (*(pb + nb * (T1 + 0.07)), WH + 0.02), (*(pa + na * (T1 + 0.07)), WH + 0.02)]))
obj("LastLight_Walls", walls, PLASTER, BAR, BF)
obj("LastLight_Frame_RingBeam_NoCol", beam_ring, GUN, BAR, BF)
posts = []
for k in range(int(PER / 2.6)):
    t = k * PER / int(PER / 2.6) + 0.5
    if opening_at(t, 0.5):
        continue
    p, n = outline(t); tg = Vector((-n.y, n.x))
    def fp(z, off, s, p=p, n=n, tg=tg):
        return (*(p + n * (thick(z) + off) + tg * 0.08 * s), z)
    posts.append(hexa([fp(0, -0.02, -1), fp(0, -0.02, 1), fp(0, 0.11, 1), fp(0, 0.11, -1)],
                      [fp(WH - 0.24, -0.02, -1), fp(WH - 0.24, -0.02, 1), fp(WH - 0.24, 0.11, 1), fp(WH - 0.24, 0.11, -1)]))
obj("LastLight_Frame_Posts", posts, GUN, BAR, BF)
FLOOR = [tuple(outline(t)[0] + outline(t)[1] * 0.25) for t in [k * PER / 80 for k in range(80)]]
obj("LastLight_Floor", [prism(FLOOR, 0.0, 0.1)], FLOOR_T, BAR, BF)

# ======================================================================= dome with exposed ribs
RINGS = [1.0, 0.84, 0.66, 0.46, 0.26, 0.12]
ND, DT = 40, 0.25


def dome_z(s):
    return WH + RISE * (1 - s * s) ** 0.55


def dome_pt(t, s, lift=0.0):
    p = outline(t)[0] * s
    return (p.x, p.y, dome_z(s) + lift)


dts = [k * PER / ND for k in range(ND)]
panels = []
for i, ta in enumerate(dts):
    tb = dts[(i + 1) % ND]
    for s0, s1 in zip(RINGS, RINGS[1:]):
        bot = [dome_pt(ta, s0), dome_pt(tb, s0), dome_pt(tb, s1), dome_pt(ta, s1)]
        panels.append(hexa(bot, [(x, y, z + DT) for x, y, z in bot]))
    (pa, na), (pb, nb) = outline(ta), outline(tb)
    panels.append(hexa([(pa.x, pa.y, WH), (pb.x, pb.y, WH), (*(pb + nb * (T1 + 0.12)), WH), (*(pa + na * (T1 + 0.12)), WH)],
                       [(pa.x, pa.y, WH + DT), (pb.x, pb.y, WH + DT), (*(pb + nb * (T1 + 0.12)), WH + 0.1),
                        (*(pa + na * (T1 + 0.12)), WH + 0.1)]))
panels.append(prism([dome_pt(t, RINGS[-1])[:2] for t in dts], dome_z(RINGS[-1]), dome_z(RINGS[-1]) + DT))
obj("LastLight_Dome", panels, PLASTER, BAR, BF)
ribs = []
for k in range(8):
    t = k * PER / 8 + 0.9
    p, n = outline(t)
    if not opening_at(t, 0.3):
        q = p - n * 0.08
        ribs.append(beam((q.x, q.y, 0.9), (q.x, q.y, WH - 0.05), 0.15, 0.15))
    pts = [dome_pt(t, s, -0.09) for s in RINGS]
    pts[0] = (*(p - n * 0.08), WH - 0.05)
    ribs += [beam(a, b, 0.13, 0.13) for a, b in zip(pts, pts[1:])]
crown = [dome_pt(t, RINGS[-1], -0.1) for t in dts[::5]]
ribs += [beam(a, b, 0.15, 0.15) for a, b in zip(crown, crown[1:] + crown[:1])]
obj("LastLight_Dome_Ribs_NoCol", ribs, GUN, INT, BF)


def local_m(p, n):
    """BF-local matrix of a wall frame: origin p, local +y = n (outward), local +x along the wall."""
    return Matrix.Translation((p.x, p.y, 0)) @ Matrix.Rotation(math.atan2(n.y, n.x) - math.pi / 2, 4, "Z")


def porthole_parts(M, z, depth_at):
    """Round window through a wall: glass plug plus a frame ring on each face (wall frame M, local +y outward)."""
    rx = Matrix.Rotation(D(-90), 4, "X"); tz = Matrix.Translation((0, 0, z))
    d = depth_at(z)
    glass = [xform(cylz(0, 0, -0.03, d + 0.03, 0.24, 16), M @ tz @ rx)]
    rims = [xform(ring(0, 0, -0.05, 0.01, 0.24, 0.33, 16), M @ tz @ rx),
            xform(ring(0, 0, d - 0.01, d + 0.05, 0.24, 0.33, 16), M @ tz @ rx)]
    return glass, rims


# ======================================================================= booth alcoves (four, tight)
alc_walls, alc_caps, alc_floors, glass_all, rims_all = [], [], [], [], []
BOOTH = {}
for key, t in ALCOVES:
    p, n = outline(t); tg = Vector((-n.y, n.x))
    def e(phi, extra=0.0, p=p, n=n, tg=tg):
        return p + n * ((AD + extra) * math.cos(phi)) + tg * ((AW + extra) * math.sin(phi))
    phis = [D(-90 + 180 * j / 12) for j in range(13)]
    for a, b in zip(phis, phis[1:]):
        alc_walls.append(hexa([(*e(a), 0), (*e(b), 0), (*e(b, 0.4), 0), (*e(a, 0.4), 0)],
                              [(*e(a), 2.4), (*e(b), 2.4), (*e(b, 0.4), 2.4), (*e(a, 0.4), 2.4)]))
    alc_caps.append(prism([tuple(e(a, 0.4)) for a in phis], 2.05, 2.4))
    alc_floors.append(prism([tuple(e(a, 0.05)) for a in phis], 0.0, 0.1))
    M = local_m(p, n)
    BOOTH[key] = (M, math.atan2(n.y, n.x) - math.pi / 2)
    g, r_ = porthole_parts(local_m(p + n * AD, n), 1.6, lambda z: 0.4)
    glass_all += g; rims_all += r_
    # booth: round table, a curved bench wrapping the back (in pieces), one low hanging lamp
    tbl = [cylz(0, 0.3, 0.1, 0.16, 0.24, 10), cylz(0, 0.3, 0.16, 0.72, 0.06, 6), cylz(0, 0.3, 0.72, 0.78, 0.42, 14)]
    seat = sectors(0, 0.3, 0.1, 0.44, 0.62, 0.95, D(-20), D(200), 8)
    cush = sectors(0, 0.3, 0.44, 0.52, 0.64, 0.86, D(-20), D(200), 8)
    back = sectors(0, 0.3, 0.44, 1.05, 0.85, 0.95, D(-20), D(200), 8)
    obj(f"LastLight_Booth_{key}_Table", [xform(x, M) for x in tbl], "wood_dark", INT, BF)
    obj(f"LastLight_Booth_{key}_Bench", [xform(x, M) for x in seat + back], "wood", INT, BF)
    obj(f"LastLight_Booth_{key}_Cushions_NoCol", [xform(x, M) for x in cush], "rust", INT, BF)
    obj(f"LastLight_Booth_{key}_Shade_NoCol", [xform(x, M) for x in (cylz(0, 0.3, 1.5, 1.66, 0.22, 10, 0.07),
                                                                     cylz(0, 0.3, 1.66, 2.06, 0.008, 4))], GUN, INT, BF)
    obj(f"LastLight_Booth_{key}_Lamp_NoCol", [xform(cylz(0, 0.3, 1.47, 1.52, 0.065, 8), M)], "amber", INT, BF)
    lp = M @ Vector((0, 0.3, 0))
    spot(f"Light_LastLight_Interior_Booth_{key}", lp.x, lp.y, 1.42, 38.0, AMBER, 115, 0.85)
obj("LastLight_Alcove_Walls", alc_walls, PLASTER, BAR, BF)
obj("LastLight_Alcove_Roofs", alc_caps, PLASTER, BAR, BF)
obj("LastLight_Alcove_Floors", alc_floors, "wood_dark", INT, BF)
for pt in ((-A, 1.9), (-1.7, -B)):
    p, n = outline(nearest_t(pt))
    g, r_ = porthole_parts(local_m(p, n), 1.6, thick)
    glass_all += g; rims_all += r_
obj("LastLight_Portholes_Glass_NoCol", glass_all, "glass_dark", BAR, BF)
obj("LastLight_Portholes_Rims_NoCol", rims_all, GUN, BAR, BF)

# ======================================================================= corridor throat (corridor D -> the room)
strips = []
for k in range(10):
    x0, x1 = CX0 + (CX1 - CX0) * k / 10, CX0 + (CX1 - CX0) * (k + 1) / 10
    xm = (x0 + x1) / 2
    zb = COR_SPRING + COR_RISE * math.sqrt(max(0.0, 1 - ((xm - CXC) / 1.1) ** 2))
    strips.append(grow(box(x0, x1, CY_END - 0.05, inner_y(xm) + 0.05, zb, 3.42)))
strips += [grow(box(CX0 - 0.35, CX0, CY_END - 0.05, inner_y(CX0) + 0.05, 0.0, 3.42)),
           grow(box(CX1, CX1 + 0.35, CY_END - 0.05, inner_y(CX1) + 0.05, 0.0, 3.42)),
           grow(box(CX0 - 0.35, CX1 + 0.35, CY_END - 0.2, CY_END + 1.2, 3.42, 3.5))]
obj("LastLight_Throat", strips, PLASTER, BAR, BF)
obj("LastLight_Throat_Floor", [box(CX0, CX1, CY_END, inner_y(CXC) + 0.3, 0.0, 0.1)], FLOOR_T, BAR, BF)
arch = []
for k in range(12):
    a0, a1 = D(180 - 15 * k), D(180 - 15 * (k + 1))
    arch.append(beam((CXC + 1.18 * math.cos(a0), CY_END + 0.05, COR_SPRING + (COR_RISE + 0.08) * math.sin(a0)),
                     (CXC + 1.18 * math.cos(a1), CY_END + 0.05, COR_SPRING + (COR_RISE + 0.08) * math.sin(a1)), 0.16, 0.14, (0, 1, 0)))
arch += [box(CX0 - 0.2, CX0, CY_END - 0.05, CY_END + 0.15, 0.0, COR_SPRING), box(CX1, CX1 + 0.2, CY_END - 0.05, CY_END + 0.15, 0.0, COR_SPRING)]
obj("LastLight_Throat_Arch", arch, GUN, BAR, BF)
spot("Light_LastLight_Interior_Throat", CXC, CY_END + 1.0, 2.25, 26.0, AMBER_SOFT, 100, 0.85)

# ======================================================================= door and entry
DOOR_Y = B + T0
DF = Frame(BF.at(DOOR_X, DOOR_Y), BF.yaw)          # local +y = out to the yard
fparts = [box(-1.3, -1.1, -0.1, 0.08, 0.0, DOOR_SPRING), box(1.1, 1.3, -0.1, 0.08, 0.0, DOOR_SPRING)]
for k in range(12):
    a0, a1 = D(180 - 15 * k), D(180 - 15 * (k + 1))
    fparts.append(beam((1.2 * math.cos(a0), -0.01, DOOR_SPRING + (DOOR_RISE + 0.1) * math.sin(a0)),
                       (1.2 * math.cos(a1), -0.01, DOOR_SPRING + (DOOR_RISE + 0.1) * math.sin(a1)), 0.18, 0.2, (0, 1, 0)))
obj("LastLight_Door_Frame", fparts, GUN, BAR, DF)
obj("LastLight_Door_Shutter_NoCol", [cylx(-1.4, 1.4, 0.3, 2.62, 0.17, 10), box(-1.5, -1.4, -0.15, 0.36, 2.45, 2.78),
                                     box(1.4, 1.5, -0.15, 0.36, 2.45, 2.78)], GUN, BAR, DF)
par = []
for k in range(10):
    x0, x1 = -2.0 + 4.0 * k / 10, -2.0 + 4.0 * (k + 1) / 10
    xm = (x0 + x1) / 2
    par.append(grow(box(x0, x1, -0.52, -0.1, 2.5, WH + 0.2 + 0.7 * math.sqrt(max(0.0, 1 - (xm / 2.0) ** 2)))))
obj("LastLight_Door_Parapet", par, PLASTER, BAR, DF)
txt = text_obj("LastLight_Sign_Text_NoCol", "THE LAST LIGHT", 0.26, "amber", BAR, BF, (DOOR_X, DOOR_Y - 0.03, 3.1), (0, 1, 0))
tw = max(v.co.x for v in txt.data.vertices) - min(v.co.x for v in txt.data.vertices)
obj("LastLight_Sign_Plate", [box(-tw / 2 - 0.18, tw / 2 + 0.18, -0.1, -0.03, 2.88, 3.32)], "rust", BAR, DF)
spot("Light_LastLight_Sign", DOOR_X, DOOR_Y + 1.1, 3.7, 24.0, AMBER_SOFT, 60, 0.6, target=(DOOR_X, DOOR_Y, 3.1))


def cage_lamp(parts, x, y, z, arm_from):
    parts["cage"] += [cylz(x, y, z - 0.06, z, 0.12, 8), cylz(x, y, z - 0.36, z - 0.34, 0.12, 8)]
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        parts["cage"].append(box(x + 0.11 * math.cos(a) - 0.01, x + 0.11 * math.cos(a) + 0.01,
                                 y + 0.11 * math.sin(a) - 0.01, y + 0.11 * math.sin(a) + 0.01, z - 0.36, z - 0.06))
    parts["bulb"].append(cylz(x, y, z - 0.28, z - 0.1, 0.055, 8))
    parts["arm"] += [beam(arm_from, (x, y, z + 0.08), 0.05, 0.05), beam((x, y, z + 0.08), (x, y, z), 0.03, 0.03)]


dl = {"cage": [], "bulb": [], "arm": []}
for dx in (-1.65, 1.65):
    cage_lamp(dl, DOOR_X + dx, DOOR_Y + 0.22, 2.3, (DOOR_X + dx, DOOR_Y - 0.12, 2.48))
    spot(f"Light_LastLight_Door_{'W' if dx < 0 else 'E'}", DOOR_X + dx, DOOR_Y + 0.22, 1.95, 20.0, AMBER, 120, 0.85)
obj("LastLight_Door_CageLamp_Cages_NoCol", dl["cage"], GUN, BAR, BF)
obj("LastLight_Door_CageLamp_Bulbs_NoCol", dl["bulb"], "amber", BAR, BF)
obj("LastLight_Door_CageLamp_Brackets_NoCol", dl["arm"], GUN, BAR, BF)
SY = B - 0.7
obj("LastLight_Entry_Grating_NoCol", [box(DOOR_X - 1.15, DOOR_X + 1.15, SY - 0.8, B + 0.5, 0.1, 0.12)], "floor_metal", INT, BF)
drifts = [wedge((DOOR_X - 1.4, B - 0.02), (0, -1), 0.4, 0.7, 0.14), wedge((DOOR_X - 1.9, DOOR_Y + 0.02), (0, 1), 0.6, 0.9, 0.25),
          wedge((DOOR_X + 2.0, DOOR_Y + 0.02), (0, 1), 0.5, 0.8, 0.2)]
for k in range(12):
    t = k * PER / 12 + 0.7
    p, n = outline(t)
    if opening_at(t, 1.0) or n.x < -0.6:        # none on the west side: the perimeter wall is right behind it
        continue
    drifts.append(wedge(p + n * (T0 - 0.05), n, rng.uniform(0.5, 1.1), rng.uniform(0.6, 1.1), rng.uniform(0.18, 0.38)))
obj("LastLight_SandDrifts_NoCol", drifts, "sand_light", BAR, BF)

# ======================================================================= the round bar (six stools)
RB = Vector((-0.5, -0.3))
BRO, BRI = 1.7, 1.25                   # counter body outer / inner radius
STOOL_R = 2.2
segs = 12
body_a, body_b, tops, shelves = [], [], [], []
for k in range(segs):
    a0, a1 = 2 * math.pi * k / segs, 2 * math.pi * (k + 1) / segs
    (body_a if k % 2 == 0 else body_b).append(grow(sector(RB.x, RB.y, 0.1, 1.02, BRI, BRO, a0, a1, 3)))
    tops.append(grow(sector(RB.x, RB.y, 1.02, 1.1, BRI - 0.08, BRO + 0.16, a0, a1, 3)))
    shelves.append(grow(sector(RB.x, RB.y, 0.1, 0.85, BRI - 0.16, BRI, a0, a1, 3)))
obj("LastLight_Bar_Counter_Panels_A", body_a, GUN, INT, BF)
obj("LastLight_Bar_Counter_Panels_B", body_b, "ash_grey_dark", INT, BF)
obj("LastLight_Bar_Counter_Top", tops, "wood", INT, BF)
obj("LastLight_Bar_Counter_Shelving", shelves, GUN, INT, BF)
obj("LastLight_Bar_Counter_Rivets_NoCol", [cylz(RB.x + (BRO + 0.005) * math.cos(a), RB.y + (BRO + 0.005) * math.sin(a), z, z + 0.03, 0.022, 5)
                                           for a in [2 * math.pi * k / 24 for k in range(24)] for z in (0.3, 0.85)], GUN, INT, BF)
obj("LastLight_Bar_FootRail_NoCol", sectors(RB.x, RB.y, 0.24, 0.28, BRO + 0.07, BRO + 0.12, n=18), GUN, INT, BF)
obj("LastLight_Bar_CoreUnit", [cylz(RB.x, RB.y, 0.1, 0.95, 0.3, 12), cylz(RB.x, RB.y, 0.95, 1.0, 0.36, 12)], GUN, INT, BF)
bot = {"glass_dark": [], "amber": []}
for k in range(8):
    a = 2 * math.pi * k / 8 + rng.uniform(-0.1, 0.1); rr = rng.uniform(0.18, 0.28)
    tone = "amber" if k in (1, 4, 6) else "glass_dark"
    h = rng.uniform(0.14, 0.2); r = rng.uniform(0.024, 0.032)
    x, y = RB.x + rr * math.cos(a), RB.y + rr * math.sin(a)
    bot[tone] += [cylz(x, y, 1.0, 1.0 + h, r, 6), cylz(x, y, 1.0 + h, 1.0 + h + 0.06, r * 0.4, 6)]
obj("LastLight_Bottles_Glass_NoCol", bot["glass_dark"], "glass_dark", INT, BF)
obj("LastLight_Bottles_Amber_NoCol", bot["amber"], "amber", INT, BF)
crates = []
for a, s, z0 in ((D(-50), 0.4, 0.1), (D(-100), 0.44, 0.1), (D(-100), 0.34, 0.54), (D(-150), 0.4, 0.1)):
    x, y = RB.x + 0.75 * math.cos(a), RB.y + 0.75 * math.sin(a)
    crates.append(at(box(-s / 2, s / 2, -s * 0.4, s * 0.4, 0, s * 0.95), x, y, a + rng.uniform(-0.2, 0.2), z0))
obj("LastLight_Bar_SupplyCrates", crates, "olive", INT, BF)
stools, seats_ = [], []
for k in range(6):
    a = 2 * math.pi * k / 6 + D(15)
    x, y = RB.x + STOOL_R * math.cos(a), RB.y + STOOL_R * math.sin(a)
    stools += [cylz(x, y, 0.1, 0.14, 0.19, 8), cylz(x, y, 0.14, 0.74, 0.035, 6), cylz(x, y, 0.4, 0.43, 0.15, 8)]
    seats_.append(cylz(x, y, 0.74, 0.82, 0.19, 10))
obj("LastLight_Bar_Stools", stools, GUN, INT, BF)
obj("LastLight_Bar_StoolSeats", seats_, "rust", INT, BF)
empty("NPC_Bartender", BF, (RB.x, RB.y + 0.72, 0.1), 0.0)
nb = bpy.data.objects["NPC_Bartender"]; nb["spawn_kind"] = "npc"; nb["role"] = "bartender"

# --- the machinery hub over the bar (gunmetal; cyan only on its screens and sight-glasses)
HZ0, HZ1 = 3.0, 3.55
obj("LastLight_Hub_Drum", [cylz(RB.x, RB.y, HZ0, HZ1, 0.78, 14), cylz(RB.x, RB.y, HZ1, HZ1 + 0.1, 0.6, 14)], GUN, INT, BF)
obj("LastLight_Hub_Collar_NoCol", [cylz(RB.x, RB.y, HZ0 - 0.05, HZ0 + 0.05, 0.84, 14), cylz(RB.x, RB.y, HZ0 + 0.38, HZ0 + 0.43, 0.81, 14)],
    "ash_grey_dark", INT, BF)
arms, tubes, glass_bands = [], [], []
for k in range(6):
    a = 2 * math.pi * k / 6 + D(15)
    c, s = math.cos(a), math.sin(a)
    arms.append(beam((RB.x + 0.7 * c, RB.y + 0.7 * s, HZ0 + 0.08), (RB.x + 1.55 * c, RB.y + 1.55 * s, HZ0 + 0.08), 0.07, 0.07))
    x, y = RB.x + 1.5 * c, RB.y + 1.5 * s
    tubes += [cylz(x, y, 2.05, HZ0 + 0.12, 0.032, 6), cylz(x, y, 1.95, 2.05, 0.045, 6, 0.028)]
    glass_bands.append(cylz(x, y, 2.35, 2.47, 0.044, 6))
obj("LastLight_Hub_Arms_NoCol", arms, GUN, INT, BF)
obj("LastLight_Hub_DispenserTubes_NoCol", tubes, GUN, INT, BF)
obj("LastLight_Hub_SightGlass_NoCol", glass_bands, "coolant", INT, BF)
struts, vents = [], []
for k in range(4):
    cp = dome_pt(k * PER / 4 + 0.9, RINGS[-1], -0.1)
    d = (Vector(cp[:2]) - RB).normalized()
    struts.append(beam((RB.x + d.x * 0.5, RB.y + d.y * 0.5, HZ1 + 0.08), cp, 0.09, 0.09))
for dx, dy, r in ((0.28, 0.15, 0.09), (-0.25, 0.22, 0.07)):
    x, y = RB.x + dx, RB.y + dy
    vents += [cylz(x, y, HZ1, WH + RISE + 0.65, r, 8), cylz(x, y, WH + RISE + 0.65, WH + RISE + 0.74, r * 1.9, 8)]
obj("LastLight_Hub_Struts_NoCol", struts, GUN, INT, BF)
obj("LastLight_Hub_VentPipes", vents, GUN, BAR, BF)
scr, bez = [], []
for k in range(3):
    a = 2 * math.pi * k / 3 + D(90)
    M = Matrix.Translation((RB.x, RB.y, 0)) @ Matrix.Rotation(a - math.pi / 2, 4, "Z")
    bez.append(xform(box(-0.28, 0.28, 0.76, 0.9, HZ0 + 0.08, HZ0 + 0.42), M))
    scr.append(xform(box(-0.22, 0.22, 0.9, 0.912, HZ0 + 0.13, HZ0 + 0.37), M))
obj("LastLight_Hub_ScreenBezels_NoCol", bez, GUN, INT, BF)
obj("LastLight_Hub_Screens_NoCol", scr, "screen", INT, BF)
fan = [cylz(0, 0, -0.07, 0.07, 0.14, 10), cylz(0, 0, 0.07, 0.2, 0.05, 6)]
for k in range(5):
    fan.append(rotz(xform(box(0.12, 0.7, -0.08, 0.08, -0.01, 0.01), Matrix.Rotation(D(14), 4, "X")), k * 2 * math.pi / 5))
obj("LastLight_Hub_Fan_NoCol", fan, GUN, INT, BF, (RB.x, RB.y, HZ0 - 0.2))
for k in range(4):
    a = 2 * math.pi * k / 4 + D(45)
    c, s = math.cos(a), math.sin(a)
    spot(f"Light_LastLight_Interior_Bar_{k + 1:02d}", RB.x + 0.95 * c, RB.y + 0.95 * s, HZ0 - 0.05, 70.0, AMBER, 46, 0.75,
         target=(RB.x + 1.5 * c, RB.y + 1.5 * s, 1.1))
light("Light_LastLight_Interior_HubScreens", BF, (RB.x, RB.y, HZ0 - 0.35), 5.0, CYAN, radius=0.3)

# ======================================================================= tiny band corner (north-east)
ts0, ts1 = nearest_t((A, 1.6)), nearest_t((2.2, B))
back_ = [outline(ts0 + (ts1 - ts0) * k / 10) for k in range(11)]
back_ = [tuple(p + n * 0.05) for p, n in back_]
def bez(t, p0=(2.2, B), c=(3.2, 1.6), p1=(A, 1.6)):
    return tuple((1 - t) ** 2 * p0[i] + 2 * t * (1 - t) * c[i] + t * t * p1[i] for i in range(2))
SZ = 0.35
obj("LastLight_Stage", [prism(back_ + [bez(k / 10) for k in range(1, 10)], 0.0, SZ)], "wood_dark", INT, BF)
fp_ = [bez(k / 10) for k in range(11)]
obj("LastLight_Stage_Lip_NoCol", [beam((*a, SZ - 0.04), (*b, SZ - 0.04), 0.06, 0.08) for a, b in zip(fp_, fp_[1:])], GUN, INT, BF)
PERF = (4.3, 2.7)
empty("LastLight_Stage_PerformerSpot", BF, (*PERF, SZ), face_yaw(PERF, RB), coll=INT, kind="SINGLE_ARROW")
spk_m = Matrix.Translation((3.0, 3.85, SZ)) @ Matrix.Rotation(D(-25), 4, "Z")
obj("LastLight_Stage_SpeakerStack", [xform(box(-0.3, 0.3, -0.26, 0.26, 0.0, 0.62), spk_m), xform(box(-0.25, 0.25, -0.22, 0.22, 0.62, 1.12), spk_m)],
    GUN, INT, BF)
obj("LastLight_Stage_SpeakerCones_NoCol", [xform(cyly(-0.31, -0.26, 0, z, r, 10), spk_m) for z, r in ((0.32, 0.17), (0.88, 0.12))],
    "ash_grey_dark", INT, BF)
# instrument 1: barrel drums with a pan-lid cymbal
obj("LastLight_Stage_Drums", [cylz(5.0, 3.0, SZ, SZ + 0.52, 0.25, 10), cylz(4.6, 3.4, SZ, SZ + 0.42, 0.18, 8),
                              cylz(5.45, 2.55, SZ, SZ + 0.42, 0.18, 8)], "rust", INT, BF)
obj("LastLight_Stage_PanLid_NoCol", [cylz(5.3, 3.4, SZ, SZ + 1.2, 0.014, 4), cylz(5.3, 3.4, SZ + 1.2, SZ + 1.22, 0.2, 10)], "hazard", INT, BF)
# instrument 2: a long-necked string thing from a gas bottle and a pipe, leaning on the wall
obj("LastLight_Stage_StringRig_NoCol", [xform(cylz(0, 0, 0.0, 0.5, 0.15, 8), Matrix.Translation((5.8, 2.2, SZ)) @ Matrix.Rotation(D(-10), 4, "Y")),
                                        pipe((5.84, 2.2, SZ + 0.45), (6.15, 2.25, SZ + 1.65), 0.028)], "wood", INT, BF)
# instrument 3: a horn of bent pipe on a stand
hp = [(3.75, 3.25, SZ + 0.95), (3.62, 3.12, SZ + 1.22), (3.48, 2.95, SZ + 1.3), (3.4, 2.78, SZ + 1.22)]
horn = [pipe(a, b, 0.035) for a, b in zip(hp, hp[1:])] + [xform(cylx(0, 0.26, 0, 0, 0.045, 10, 0.14),
        Matrix.Translation(hp[-1]) @ Vector((1, 0, 0)).rotation_difference(Vector(hp[-1]) - Vector(hp[-2])).to_matrix().to_4x4()),
        cylz(3.75, 3.25, SZ, SZ + 0.95, 0.014, 4), cylz(3.75, 3.25, SZ, SZ + 0.03, 0.14, 8)]
obj("LastLight_Stage_Horn_NoCol", horn, "rust", INT, BF)
obj("LastLight_Stage_MicStand_NoCol", [cylz(4.0, 2.4, SZ, SZ + 0.03, 0.13, 8), cylz(4.0, 2.4, SZ, SZ + 1.45, 0.013, 4)], GUN, INT, BF)
spot("Light_LastLight_Interior_Stage", 4.5, 2.9, 2.75, 50.0, AMBER, 80, 0.8, target=(4.6, 3.0, SZ))

# ======================================================================= walls: pipes, conduits, grates, screen
pipes_, brk = [], []
pts = [k * PER / int(PER / 0.6) for k in range(int(PER / 0.6))]
for ta, tb in zip(pts, pts[1:] + pts[:1]):
    o = opening_at((ta + ((tb - ta) % PER) / 2) % PER, 0.2)
    (pa, na), (pb, nb) = outline(ta), outline(tb)
    if not (o and o["kind"] != "alcove"):
        pipes_.append(pipe((*(pa - na * 0.13), 2.2), (*(pb - nb * 0.13), 2.2), 0.065))
        pipes_.append(pipe((*(pa - na * 0.1), 2.4), (*(pb - nb * 0.1), 2.4), 0.04))
    if not o:
        pipes_.append(pipe((*(pa - na * 0.1), 0.4), (*(pb - nb * 0.1), 0.4), 0.045))
for k in range(int(PER / 1.8)):
    t = k * PER / int(PER / 1.8)
    o = opening_at(t, 0.2)
    if o and o["kind"] != "alcove":
        continue
    p, n = outline(t); tg = Vector((-n.y, n.x))
    q = [p + tg * 0.04, p - tg * 0.04, p - n * 0.22 - tg * 0.04, p - n * 0.22 + tg * 0.04]
    brk.append(hexa([(*v, 2.1) for v in q], [(*v, 2.48) for v in q]))
for pt in ((-A, -1.3), (-1.0, B), (3.0, -B)):
    p, n = outline(nearest_t(pt))
    pipes_.append(pipe((*(p - n * 0.1), 0.4), (*(p - n * 0.1), 2.4), 0.045))
obj("LastLight_WallPipes_NoCol", pipes_, GUN, INT, BF)
obj("LastLight_WallPipe_Brackets_NoCol", brk, GUN, INT, BF)
grates = []
for pt in ((-A, 0.6), (-0.7, -B)):
    M = local_m(*outline(nearest_t(pt)))
    grates.append(xform(box(-0.32, 0.32, -0.04, 0.0, 0.16, 0.56), M))
    grates += [xform(box(-0.28, 0.28, -0.07, -0.04, z, z + 0.03), M) for z in (0.22, 0.3, 0.38, 0.46)]
obj("LastLight_VentGrates_NoCol", grates, GUN, INT, BF)
p, n = outline(nearest_t((-A, -0.4)))
M = local_m(p, n)
obj("LastLight_WallScreen_Bezel", [xform(box(-0.48, 0.48, -0.3, 0.0, 1.12, 1.78), M)], GUN, INT, BF)
obj("LastLight_WallScreens_Screen_NoCol", [xform(box(-0.4, 0.4, -0.315, -0.3, 1.2, 1.7), M)], "screen", INT, BF)
q = p - n * 0.7
light("Light_LastLight_Interior_Screen_01", BF, (q.x, q.y, 1.45), 8.0, CYAN, radius=0.3)

# ======================================================================= two tall tables from machine parts
TT = {1: (-4.8, 1.0), 2: (3.4, -1.9)}
x, y = TT[1]                           # a piston: engine-block foot, piston rod, the piston crown as the top
obj("LastLight_TallTable_01_Base", [at(box(-0.3, 0.3, -0.24, 0.24, 0.1, 0.48), x, y, D(15)), cylz(x, y, 0.48, 0.82, 0.07, 8),
                                    cylz(x, y, 0.82, 0.97, 0.22, 12)], GUN, INT, BF)
obj("LastLight_TallTable_01_Top", [cylz(x, y, 0.97, 1.03, 0.44, 14)], "wood_dark", INT, BF)
x, y = TT[2]                           # three gas bottles strapped together with a scrap plate on top
obj("LastLight_TallTable_02_Base", [cylz(x + 0.13 * math.cos(a), y + 0.13 * math.sin(a), 0.1, 0.98, 0.1, 8) for a in (0, D(120), D(240))],
    GUN, INT, BF)
obj("LastLight_TallTable_02_Strap_NoCol", [cylz(x, y, 0.5, 0.55, 0.25, 10)], "ash_grey_dark", INT, BF)
obj("LastLight_TallTable_02_Top", [at(box(-0.4, 0.4, -0.36, 0.36, 0.98, 1.03), x, y, D(8))], "wood_dark", INT, BF)

# --- two patrons sitting in booths (on the bench behind the table, facing it)
for k, key in enumerate(("01", "02")):
    M, yaw = BOOTH[key]
    pos = M @ Vector((0.0, 0.3 + 0.76, 0.0))
    e = empty(f"NPC_Patron_{k + 1:02d}", BF, (pos.x, pos.y, 0.52), yaw + math.pi)
    e["spawn_kind"] = "npc"; e["role"] = "patron"; e["pose"] = "sit"
    e["booth"] = f"LastLight_Booth_{key}_Table"

# ======================================================================= roof beacon
BX, BY = -1.3, 0.9
bz = dome_z(0.22) + DT - 0.1
obj("LastLight_Beacon_Mast", [cylz(BX, BY, bz, bz + 1.2, 0.06, 6), cylz(BX, BY, bz, bz + 0.14, 0.26, 8)], GUN, BAR, BF)
obj("LastLight_Beacon_Lamp", [cylz(BX, BY, bz + 1.2, bz + 1.5, 0.13, 8), cylz(BX, BY, bz + 1.5, bz + 1.57, 0.17, 8, 0.06)], "amber", BAR, BF)
light("Light_LastLight_Beacon", BF, (BX, BY, bz + 1.36), 80.0, (1.0, 0.6, 0.25), radius=0.2)


# ======================================================================= cameras
def camera(name, loc, target, lens):
    remove(name)
    cd = bpy.data.cameras.new(name); cd.lens = lens; cd.clip_end = 1000
    co = bpy.data.objects.new(name, cd)
    co.location = loc
    co.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    ROOT.objects.link(co)
    return co
camera("Cam_Interior_LastLight", BF.at(DOOR_X, B + 0.4, 1.6), BF.at(-0.7, -2.4, 1.1), 13)      # from the doorway
camera("Cam_Exterior_LastLight", BF.at(13.0, 12.0, 6.5), BF.at(0.0, 0.5, 1.5), 22)

finish()
print("perimeter %.2f m, outer %.1f x %.1f m, %d wall pieces, %d dome panels, corridor opening %.2f m of arc" %
      (PER, 2 * (A + T0), 2 * (B + T0), len(walls), len(panels), 2 * W_COR))
