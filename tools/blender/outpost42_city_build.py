## Outpost-42, the capital city (stage 1: architecture, layout, views, tram, basic dressing). docs/OUTPOST42.md.
## Builds assets/models/zones/outpost42.blend ONCE; from then on the .blend is the hand-edited source of truth (this
## refuses to overwrite it without --force).
##   "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python tools/blender/outpost42_city_build.py [-- --force]
## Blender metres, +Z up, +Y north (Godot: +Y up, -Z north). The city deck is z = 0; galleries z = 9; the tram z = 11;
## the Underdecks' floor z = -12.
## Layout (polar round the Concourse at the origin; spokes N / E / S / W):
##   Grand Concourse     r < 72, under the glass dome; the Orrery at the centre; galleries at z 9 and 18
##   the four spokes     Arrival Way (N), Meridian Avenue (E), Horizon Walk (S), Hearth Row (W): r 72..290, 24 m
##                       boulevards between galleried shopfronts, glass barrel vaults
##   Ring Promenade      r 290..320 round the whole city, the maglev tram above it (8 stations)
##   inner quadrants     Commerce Ring (NE), Academy Wing (SE), Residential Ring (SW), Civic Quarter (NW)
##   outer modules       Arrival Docks (N), the Kessler Spire (E), the Leisure Deck (S), Homestead Terraces (W:
##                       the Residential Ring's housing reserve)
##   the Underdecks      below the south spoke, the ring's SW quarter and the Residential Ring
## Every district is its own collection (O42_<District>: _Arch, _Dress, _Lights, _Markers) so the game can stream / cull
## it. O42_Views (ship paths, distant traffic, the station's own outer ring and docking arms seen from the windows) is
## scenery; O42_RenderOnly (the planet, the gas giant, map labels, cameras) is for the review renders only.
import bpy, math, os, random, sys
from mathutils import Vector, Matrix

exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "o42_lib.py")).read())

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BLEND = os.path.join(REPO, "assets", "models", "zones", "outpost42.blend")
SHIPS = os.path.join(REPO, "assets", "models", "ships")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if os.path.exists(BLEND) and "--force" not in ARGS:
    raise SystemExit("outpost42.blend exists: it is the hand-edited source now (pass -- --force to rebuild it)")
rng = random.Random(42)

bpy.ops.wm.read_factory_settings(use_empty=True)
SC = bpy.context.scene
SC.unit_settings.system = "METRIC"

# ------------------------------------------------------------------ constants
R_CON = 72.0            # the Concourse's drum (inner face)
R_IN = 290.0            # the Ring Promenade, inner wall
R_OUT = 320.0           # ... outer wall
SPOKE = 12.0            # half the boulevard's width
FAC = 20.0              # the shopfronts' line (half the spoke's width with its arcades)
GAL = 9.0               # gallery deck height
TRAM_Z = 11.0
R_TRAM = 305.0
CEIL = 30.0             # the inner quadrants' ceiling
UD = -12.0              # the Underdecks' floor
UD_TOP = -2.5           # ... their ceiling
SPOKES = {"N": 90.0, "E": 0.0, "S": 270.0, "W": 180.0}
SPOKE_NAMES = {"N": "ARRIVAL WAY", "E": "MERIDIAN AVENUE", "S": "HORIZON WALK", "W": "HEARTH ROW"}
SPOKE_TO = {"N": "ARRIVAL DOCKS", "E": "KESSLER SPIRE", "S": "LEISURE DECK", "W": "HOMESTEAD TERRACES"}

DISTRICTS = ["ArrivalDocks", "GrandConcourse", "CommerceRing", "AcademyWing", "LeisureDeck", "KesslerSpire",
             "Underdecks", "ResidentialRing", "CivicQuarter", "RingPromenade", "Boulevards"]
ROOT = collection("Outpost42_City")
D = {}
for d in DISTRICTS:
    c = collection("O42_" + d, ROOT)
    D[d] = {k: collection("%s_%s" % (d, k), c) for k in ("Arch", "Dress", "Lights", "Markers")}
VIEWS = collection("O42_Views", ROOT)
RENDER = collection("O42_RenderOnly")
RENDER["render_only"] = True


def spoke_frame(k):
    """(axis, perpendicular) unit vectors of spoke k (perp = the axis turned 90 degrees anticlockwise)."""
    a = math.radians(SPOKES[k])
    ax = Vector((math.cos(a), math.sin(a), 0))
    return ax, Vector((-ax.y, ax.x, 0))


def sp(k, along, perp, z=0.0):
    ax, pp = spoke_frame(k)
    return ax * along + pp * perp + Vector((0, 0, z))


def yaw_to(src, dst):
    """The yaw (degrees) that turns a marker's +Y (its facing) from src towards dst (xy only)."""
    d = Vector((dst[0] - src[0], dst[1] - src[1]))
    return math.degrees(math.atan2(-d.x, d.y))


def sign_facing(coll, name, body, at, look, **kw):
    """A sign at `at` readable from `look` (its lettering faces -Y: turned so -Y points at `look`)."""
    d = Vector((look[0] - at[0], look[1] - at[1]))
    yaw = math.degrees(math.atan2(d.x, -d.y))
    return sign(coll, name, body, at, yaw, **kw)


def wall_seg(p, a, b, z0, z1, t, m):
    """A wall `t` thick along a..b (xy)."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    c = (a + b) / 2
    p.box((c.x, c.y, (z0 + z1) / 2), (d.length, t, z1 - z0), m, yaw=math.atan2(d.y, d.x))


def wall_gaps(p, a, b, z0, z1, t, m, gaps=(), lintel=None, m_lintel=None):
    """A straight wall a..b with openings: gaps = [(from, to)] metres along it; lintel: the opening's top (a wall
    over it up to z1), else open to the top."""
    a, b = Vector(a[:2]), Vector(b[:2])
    L = (b - a).length
    d = (b - a) / L
    cut = 0.0
    for g0, g1 in sorted(gaps) + [(L, L)]:
        if g0 > cut:
            wall_seg(p, a + d * cut, a + d * g0, z0, z1, t, m)
        if lintel is not None and g1 > g0 and g1 <= L and g0 < L:
            wall_seg(p, a + d * g0, a + d * g1, lintel, z1, t, m_lintel or m)
        cut = max(cut, g1)


def arc_wall(p, c, r, a0, a1, z0, z1, t, m, gaps=(), lintel=None, seg_len=6.0):
    """A curved wall (radius r, t thick) from angle a0 to a1 (degrees), with gaps [(deg0, deg1)]."""
    pieces = []
    cut = a0
    for g0, g1 in sorted(gaps):
        if g0 > cut:
            pieces.append((cut, g0, z0))
        if lintel is not None:
            pieces.append((g0, g1, lintel))
        cut = max(cut, g1)
    if a1 > cut:
        pieces.append((cut, a1, z0))
    for b0, b1, zb in pieces:
        n = max(1, int(math.radians(b1 - b0) * r / seg_len))
        p.sector(c, r - t / 2, r + t / 2, math.radians(b0), math.radians(b1), zb, z1, m, seg=n)


def stairs(p, start, direction, width, rise, run, m, steps=None, m_side=None):
    """A flight of stairs from `start` (the foot of the flight: its front edge's centre, on the lower floor) up `rise`
    (> 0) over `run` along `direction` (xy); each step solid down to the lower floor."""
    d = Vector((direction[0], direction[1], 0)).normalized()
    n = steps or max(2, int(abs(rise) / 0.3))
    yaw = math.atan2(d.y, d.x)
    z0 = Vector(start).z
    for i in range(n):
        h = rise * (i + 1) / n
        c = Vector(start) + d * (run * (i + 0.5) / n)
        p.box((c.x, c.y, z0 + h / 2), (run / n, width, h), m, yaw=yaw)
    if m_side:
        pp = Vector((-d.y, d.x, 0))
        for s in (-1, 1):
            a = Vector(start) + pp * s * (width / 2 + 0.15)
            b = a + d * run + Vector((0, 0, rise))
            p.beam(a + Vector((0, 0, 1.0)), b + Vector((0, 0, 1.0)), 0.12, m_side)


def railing(p, a, b, z, m="Rail", glass=None):
    a, b = Vector((a[0], a[1], z)), Vector((b[0], b[1], z))
    p.beam(a + Vector((0, 0, 1.05)), b + Vector((0, 0, 1.05)), 0.09, m)
    L = (b - a).length
    n = max(1, int(L / 2.0))
    for i in range(n + 1):
        q = a.lerp(b, i / n)
        p.beam(q, q + Vector((0, 0, 1.05)), 0.06, m)
    if glass is not None:
        d = (b - a).normalized()
        glass.box(((a + b) / 2) + Vector((0, 0, 0.55)), (L, 0.03, 0.9), "Glass", yaw=math.atan2(d.y, d.x))


def arc_railing(p, c, r, a0, a1, z, m="Rail", glass=None, seg_len=4.0):
    n = max(1, int(math.radians(a1 - a0) * r / seg_len))
    for i in range(n):
        q0 = polar(r, a0 + (a1 - a0) * i / n, 0, c)
        q1 = polar(r, a0 + (a1 - a0) * (i + 1) / n, 0, c)
        railing(p, q0, q1, z, m, glass)


def building(p, lit, c, w, d, h, yaw_deg, m="Hull", trim="HullDark", win="Window_Warm", fill=0.6, floors=3.4, strips="Strip_Cyan", roof_m=None):
    """A building block with lit window rows on its four sides, a trim band and a strip on top."""
    yaw = math.radians(yaw_deg)
    p.box((c[0], c[1], c[2] + h / 2 if len(c) > 2 else h / 2), (w, d, h), m, yaw=yaw)
    z0 = c[2] if len(c) > 2 else 0.0
    R = Matrix.Rotation(yaw, 3, "Z")
    p.box((c[0], c[1], z0 + h + 0.3), (w + 0.4, d + 0.4, 0.6), roof_m or trim, yaw=yaw)
    if strips:
        lit.box((c[0], c[1], z0 + h - 0.6), (w + 0.12, d + 0.12, 0.25), strips, yaw=yaw)
    for (lx, ly, nx, ny, span) in ((0, -d / 2, 0, -1, w), (0, d / 2, 0, 1, w), (-w / 2, 0, -1, 0, d), (w / 2, 0, 1, 0, d)):
        nn = R @ Vector((nx, ny, 0))
        t = R @ Vector((-ny, nx, 0))
        cols = max(1, int(span / 3.2))
        z = z0 + floors * 0.8
        while z < z0 + h - 1.6:
            for i in range(cols):
                if rng.random() < fill:
                    off = -span / 2 + (i + 0.5) * span / cols
                    q = Vector((c[0], c[1], 0)) + R @ Vector((lx, ly, 0)) + t * off + nn * 0.05
                    lit.box((q.x, q.y, z), (1.8 if abs(nx) < 0.5 else 0.08, 0.08 if abs(nx) < 0.5 else 1.8, 1.3), rng.choice((win, win, win, "Window_Cool")), yaw=yaw)
            z += floors


def shopfront(arch, lit, glass, dress, name, title, at, facing_yaw, w=16.0, d=12.0, h=9.0, m="HullWarm", sub=None, door="Bld_Door_Double_01", awning="Cloth_Kessler"):
    """A shop: a block with a glass front, a pack double door, an awning and a lit name sign; facing_yaw: the way its
    front faces (degrees, 0 = +Y)."""
    yaw = math.radians(facing_yaw)
    R = Matrix.Rotation(yaw, 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    c = Vector(at)
    body = c - fwd * (d / 2)
    arch.box((body.x, body.y, h / 2), (w, d, h), m, yaw=yaw)
    arch.box((body.x, body.y, h + 0.3), (w + 0.6, d + 0.6, 0.6), "HullDark", yaw=yaw)
    front = c + fwd * 0.06
    glass.box((front.x, front.y, 2.4), (w - 2.0, 0.08, 3.6), "Glass", yaw=yaw)
    lit.box((front.x, front.y, 2.4), (w - 2.4, 0.04, 3.2), "Window_Warm", yaw=yaw)
    aw = c + fwd * 1.4
    arch.box((aw.x, aw.y, 4.6), (w - 1.0, 2.8, 0.18), awning, yaw=yaw)
    lit.box(((c + fwd * 2.8).x, (c + fwd * 2.8).y, 4.5), (w - 1.0, 0.1, 0.12), "Strip_Amber", yaw=yaw)
    place(door, dress, (front + fwd * 0.3).to_tuple(), facing_yaw, label=name + "_Door")
    s = sign(dress, name + "_Sign", title, (c + fwd * 0.4 + Vector((0, 0, 6.6))).to_tuple(), facing_yaw + 180.0, size=1.1, sub=sub)
    return c + fwd * 3.0                        # (where its keeper stands outside... the counter spot is inside)


def floor_tiles(p, x0, y0, x1, y1, z, m, holes=(), tile=8.0, m_alt=None):
    """A floor of tiles over a rectangle, skipping the tiles inside `holes` [(x0, y0, x1, y1)] (stairwells, hatches)."""
    nx = max(1, int(round((x1 - x0) / tile)))
    ny = max(1, int(round((y1 - y0) / tile)))
    for i in range(nx):
        for j in range(ny):
            a, b = x0 + (x1 - x0) * i / nx, x0 + (x1 - x0) * (i + 1) / nx
            c, d = y0 + (y1 - y0) * j / ny, y0 + (y1 - y0) * (j + 1) / ny
            cx, cy = (a + b) / 2, (c + d) / 2
            if any(h[0] <= cx <= h[2] and h[1] <= cy <= h[3] for h in holes):
                continue
            p.poly([(a, c, z), (b, c, z), (b, d, z), (a, d, z)], m_alt if (m_alt and (i + j) % 2) else m)


def wedge_floor(p, a_from, a_to, r0, r1, z, m, half=FAC):
    """An inner quadrant's floor: between the spokes at a_from and a_to (degrees, anticlockwise), clear of their
    arcades (half), from the Concourse's drum (r0) to the ring's inner wall (r1)."""
    pts = []
    i0 = a_from + math.degrees(math.asin(half / r0))
    i1 = a_to - math.degrees(math.asin(half / r0))
    o0 = a_from + math.degrees(math.asin(half / r1))
    o1 = a_to - math.degrees(math.asin(half / r1))
    n = 16
    for k in range(n + 1):
        pts.append(polar(r0, i0 + (i1 - i0) * k / n, z))
    for k in range(n * 3 + 1):
        pts.append(polar(r1, o1 + (o0 - o1) * k / (n * 3), z))
    p.poly(pts[::-1] if False else pts[::-1], m)


def in_wedge(x, y, a_from, a_to, r0, r1, half=FAC):
    r = math.hypot(x, y)
    if r < r0 or r > r1:
        return False
    a = math.degrees(math.atan2(y, x)) % 360.0
    lo, hi = a_from % 360.0, a_to % 360.0
    inside = (lo <= a <= hi) if lo < hi else (a >= lo or a <= hi)
    if not inside:
        return False
    for k in SPOKES:
        ax, pp = spoke_frame(k)
        v = Vector((x, y, 0))
        if v.dot(ax) > 0 and abs(v.dot(pp)) < half:
            return False
    return True


def quadrant_roof(arch, glass, a_from, a_to, z=CEIL):
    """The quadrant's ceiling: hull bands and skylights in a checker, clear of the spokes' vaults."""
    rs = [74.0, 110.0, 150.0, 190.0, 230.0, 270.0, 290.0]
    for i in range(len(rs) - 1):
        r0, r1 = rs[i], rs[i + 1]
        rm = (r0 + r1) / 2
        lo = a_from + math.degrees(math.asin(FAC / r0))
        hi = a_to - math.degrees(math.asin(FAC / r0))
        nseg = max(2, int(math.radians(hi - lo) * rm / 20.0))
        for j in range(nseg):
            b0 = math.radians(lo + (hi - lo) * j / nseg)
            b1 = math.radians(lo + (hi - lo) * (j + 1) / nseg)
            if (i + j) % 2:
                glass.sector((0, 0), r0, r1, b0, b1, z + 0.4, z + 0.5, "GlassDome", seg=2, inner=False, outer=False, ends=False)
                arch.sector((0, 0), r0, r0 + 0.8, b0, b1, z, z + 1.0, "HullMid", seg=2)
            else:
                arch.sector((0, 0), r0, r1, b0, b1, z, z + 1.0, "HullMid", m_top="Hull", seg=2)
            lb = polar(r0, math.degrees(b0), z)
            arch.beam(lb, polar(r1, math.degrees(b0), z), 0.8, "HullDark")


# ====================================================================== THE GRAND CONCOURSE
def concourse():
    K = D["GrandConcourse"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass = Part("Concourse_Shell"), Part("Concourse_Lit"), Part("Concourse_Glass")
    # floor: polished plating, bronze inlay rings and a compass star pointing down the four spokes
    arch.sector((0, 0), 0.0, R_CON + 1.0, 0, 2 * math.pi, -1.0, 0.0, "FloorDark", m_top="Floor", seg=72, inner=False, ends=False)
    for r in (24.0, 44.0):
        arch.sector((0, 0), r, r + 1.2, 0, 2 * math.pi, 0.0, 0.02, "FloorInlay", seg=64, inner=False, outer=False, ends=False, bottom=False)
    for k in range(8):
        a = math.radians(45 * k)
        tip = 44.0 if k % 2 == 0 else 30.0
        arch.poly([polar(14.5, math.degrees(a) - 6, 0.03), polar(tip, math.degrees(a), 0.03), polar(14.5, math.degrees(a) + 6, 0.03)], "FloorInlay")
    # the drum: spokes' openings (ground and gallery) 0..16, closed above to the dome's springing line at 26
    opens = [(SPOKES[k] - 16.2, SPOKES[k] + 16.2) for k in SPOKES]
    opens = [(a % 360, b % 360) if a >= 0 else (a + 360, b + 360) for a, b in opens]
    gaps = []
    for a, b in sorted(opens):
        if b > 360:
            gaps += [(a, 360.0), (0.0, b - 360)]
        else:
            gaps.append((a, b))
    arc_wall(arch, (0, 0), R_CON + 1.0, 0.0, 360.0, 0.0, 26.0, 2.0, "Hull", gaps=gaps, lintel=16.0)
    for z in (15.6, 25.4):
        arch.sector((0, 0), R_CON - 0.2, R_CON + 0.4, 0, 2 * math.pi, z, z + 0.6, "Bronze", seg=72)
    for k in range(36):                       # cyan strips round the drum under the dome (the exterior's eaves)
        lit.box(polar(R_CON - 0.05, k * 10 + 5, 24.4).to_tuple(), (5.0, 0.1, 0.35), "Strip_Cyan", yaw=math.radians(k * 10 + 5 + 90))
    # galleries: z 9 (r 56..72) and z 18 (r 63..72); railings, columns under them
    arch.sector((0, 0), 56.0, R_CON, 0, 2 * math.pi, GAL - 0.8, GAL, "HullMid", m_top="Floor", seg=72)
    arch.sector((0, 0), 63.0, R_CON, 0, 2 * math.pi, 2 * GAL - 0.8, 2 * GAL, "HullMid", m_top="Floor", seg=72)
    arc_railing(arch, (0, 0), 56.3, 0, 360, GAL, glass=glass)
    arc_railing(arch, (0, 0), 63.3, 0, 360, 2 * GAL, glass=glass)
    for k in range(24):
        a = k * 15 + 7.5
        arch.cyl(polar(57.2, a, 0).to_tuple(), 0.7, 0.7, GAL - 0.8, "Hull", seg=8)
        arch.cyl(polar(64.2, a, GAL).to_tuple(), 0.55, 0.55, GAL - 0.8, "Hull", seg=8)
        lit.box(polar(56.1, a, GAL - 1.1).to_tuple(), (2.5, 0.1, 0.2), "Strip_Amber", yaw=math.radians(a + 90))
    # the four grand staircases (ground -> gallery), diagonal, 10 m wide
    for k in range(4):
        a = 45 + 90 * k
        d = polar(1.0, a)
        stairs(arch, polar(37.0, a, 0.0), d, 10.0, GAL, 19.4, "Floor", steps=24, m_side="Bronze")
        for s in (-1, 1):
            pp = Vector((-d.y, d.x, 0)) * s * 5.4
            arch.box((polar(46.5, a) + pp + Vector((0, 0, 4.5))).to_tuple(), (19.4, 0.5, 0.4), "Bronze", yaw=math.radians(a))
    # elevators to both galleries (glass tubes)
    for k in range(4):
        a = 22.5 + 90 * k
        c = polar(52.0, a)
        glass.cyl((c.x, c.y, 0), 2.6, 2.6, 2 * GAL + 3, "Glass", seg=10)
        arch.cyl((c.x, c.y, 0), 3.0, 3.0, 0.4, "HullDark", seg=10)
        arch.cyl((c.x, c.y, 2 * GAL + 3), 3.0, 3.0, 0.6, "Bronze", seg=10)
        arch.box((polar(54.0, a) + Vector((0, 0, GAL - 0.4))).to_tuple(), (4.0, 4.0, 0.8), "HullMid", yaw=math.radians(a))
        marker(M, "Elevator_Concourse_%d" % (k + 1), (c.x, c.y, 0), yaw_to(c, (0, 0)), levels=[0.0, GAL, 2 * GAL])
    # the dome: glass panes on bronze ribs from the drum (z 26) to an oculus ring; two cyan bands
    RD, ZD, SQ = R_CON + 1.0, 26.0, 0.62
    NM, NP = 32, 7
    def dp(i, j):
        ph = math.radians(90.0 * j / NP) if j < NP else math.radians(84.0)
        a = 2 * math.pi * i / NM
        return Vector((RD * math.cos(ph) * math.cos(a), RD * math.cos(ph) * math.sin(a), ZD + RD * SQ * math.sin(ph)))
    jtop = NP - 1
    for i in range(NM):
        for j in range(jtop):
            glass.poly([dp(i, j), dp(i + 1, j), dp(i + 1, j + 1), dp(i, j + 1)], "GlassDome")
            arch.beam(dp(i, j), dp(i, j + 1), 0.7, "Bronze")
            arch.beam(dp(i, j), dp(i + 1, j), 0.5, "HullDark" if j not in (2, 4) else "Bronze")
    for j in (2, 4):
        for i in range(NM):
            lit.beam(dp(i, j) + Vector((0, 0, -0.6)), dp(i + 1, j) + Vector((0, 0, -0.6)), 0.25, "Strip_Cyan")
    top = dp(0, jtop)
    r_ocu = math.hypot(top.x, top.y)
    arch.sector((0, 0), r_ocu - 1.5, r_ocu + 0.5, 0, 2 * math.pi, top.z - 0.6, top.z + 0.6, "Bronze", seg=NM)
    glass.cyl((0, 0, top.z), r_ocu, r_ocu * 0.3, 3.0, "GlassDome", seg=NM)
    lit.sector((0, 0), r_ocu - 1.6, r_ocu - 1.3, 0, 2 * math.pi, top.z - 0.7, top.z - 0.4, "Strip_Cyan", seg=NM)
    # the Orrery: the city's monument -- a pool, a stepped plinth, a bronze spire, a glowing Ashfall in three orbits
    arch.sector((0, 0), 9.0, 15.0, 0, 2 * math.pi, 0.0, 0.7, "Hull", m_top="FloorInlay", seg=40)
    arch.sector((0, 0), 9.3, 14.4, 0, 2 * math.pi, 0.0, 0.45, "Water", seg=40, inner=False, outer=False, ends=False, bottom=False)
    for i, (r, h) in enumerate(((9.0, 1.0), (7.4, 2.0), (5.8, 3.0))):
        arch.cyl((0, 0, 0), r, r, h, "Hull" if i != 1 else "HullWarm", seg=24)
    arch.cyl((0, 0, 3.0), 5.9, 5.9, 0.4, "Bronze", seg=24)
    arch.cyl((0, 0, 3.4), 1.8, 0.5, 26.0, "Bronze", seg=8)
    orr = Part("Concourse_Orrery")
    orr.ball((0, 0, 0), 3.4, "Strip_Amber", subd=2)
    for r, tilt, spin in ((7.0, 18, 0), (10.0, -32, 40), (13.5, 58, 110)):
        ring = Part("Concourse_Orrery_Ring_%d" % int(r))
        ring.sector((0, 0), r - 0.35, r + 0.35, 0, 2 * math.pi, -0.25, 0.25, "Bronze", seg=40)
        ring.ball(polar(r, spin, 0), 0.9, rng.choice(("Strip_Cyan", "Hull", "Bronze")), subd=1)
        ob = ring.finish(X, nocol=True)
        ob.location = (0, 0, 20.0)
        ob.rotation_euler = (math.radians(tilt), 0, math.radians(spin))
    ob = orr.finish(X, nocol=True)
    ob.location = (0, 0, 20.0)
    for k in range(4):                        # the Orrery's four lit plaques
        lit.box(polar(5.95, 45 + 90 * k, 1.6).to_tuple(), (2.6, 0.1, 0.8), "Strip_Amber", yaw=math.radians(135 + 90 * k))
    # OUTPOST-42 over the north arch, facing the hall; the district's own sign at each spoke mouth
    text_mesh("OUTPOST-42", 5.0, X, "Concourse_Title", polar(R_CON - 0.6, 90, 20.8).to_tuple(), yaw=0.0, m="Sign", extrude=0.3)
    for k, a in SPOKES.items():
        at = polar(R_CON - 4.0, a, 0.0) + Vector(spoke_frame(k)[1]) * 10.0 + Vector((0, 0, 2.6))
        sign_facing(X, "Concourse_Sign_%s" % k, "THE GRAND CONCOURSE", at.to_tuple(), (0, 0, 2.6), size=0.8, posts=1.9)
        # notice boards beside each spoke's mouth (the hub's news, wanted posters, events)
        nb = polar(R_CON - 5.0, a, 0) - Vector(spoke_frame(k)[1]) * 10.0
        place("Prop_Billboard_01", X, nb.to_tuple(), yaw_to(nb, (0, 0)) + 180.0, label="Concourse_NoticeBoard_%s" % k)
        marker(M, "NoticeBoard_%s" % k, nb.to_tuple(), yaw_to(nb, (0, 0)))
    # reserved spots under the gallery: bank, auction house, mail (and the concierge, a cafe)
    reserved = [("Bank", "FIRST ORBITAL BANK", 67.5), ("AuctionHouse", "THE EXCHANGE - AUCTIONS", 112.5),
                ("Mail", "STATION POST", 22.5), ("Concierge", "CONCIERGE", 157.5)]
    for key, title, a in reserved:
        c = polar(66.0, a)
        arch.box((c.x, c.y, 0.03), (14.0, 9.0, 0.06), "FloorInlay", yaw=math.radians(a + 90))
        arch.box(polar(69.5, a, 1.1).to_tuple(), (12.0, 1.4, 2.2), "Wood", yaw=math.radians(a + 90))     # its counter
        lit.box(polar(69.5, a, 2.25).to_tuple(), (12.0, 1.5, 0.1), "Strip_Amber", yaw=math.radians(a + 90))
        sign_facing(X, "Concourse_%s_Sign" % key, title, polar(71.0, a, 6.4).to_tuple(), (0, 0, 6.4), size=0.9)
        marker(M, ("NPC_Concierge" if key == "Concierge" else "Reserved_" + key), polar(70.6, a).to_tuple(), yaw_to(polar(70.6, a), (0, 0)))
    cafe = polar(64.0, 202.5)
    for i in range(5):
        t = cafe + polar(4.0, 202.5 + 90 + (i - 2) * 13, 0) * 0.0 + polar(2.0 + (i % 2) * 4.5, 202.5 + (i - 2) * 9)
        place("Prop_Table_Small_01", X, t.to_tuple(), rng.uniform(0, 90), label="Concourse_Cafe_Table_%d" % i)
    sign_facing(X, "Concourse_Cafe_Sign", "ORBIT CAFE", polar(71.0, 202.5, 6.4).to_tuple(), (0, 0, 6.4), size=0.9)
    # benches round the pool, planters with trees on the inlay ring, lamps
    for k in range(12):
        a = k * 30 + 15
        b = polar(19.0, a)
        place("Prop_Bench_Seat_01", X, b.to_tuple(), yaw_to(b, (0, 0)) + 180, label="Concourse_Bench_%02d" % k)
        marker(M, "Sit_Concourse_%02d" % k, (b.x, b.y, 0.48), yaw_to(b, (0, 0)) + 180)
        pl = polar(34.0, a)
        place("Prop_Hydroponic_Planter_01", X, pl.to_tuple(), a, label="Concourse_Planter_%02d" % k)
        place("Generic_Tree_0%d" % (1 + k % 4), X, (pl.x, pl.y, 0.5), rng.uniform(0, 360), scale=1.6, label="Concourse_Tree_%02d" % k)
    for k in range(16):
        a = k * 22.5
        q = polar(48.0, a)
        place("Bld_Light_01", X, q.to_tuple(), a, scale=2.0, label="Concourse_LampPost_%02d" % k)
    # light: the dome's warm glow, the Orrery's, under the galleries
    lamp(L, "Light_O42_Concourse_Orrery", (0, 0, 20), 60000, AMBER, radius=3.4)
    for k in range(8):
        lamp(L, "Light_O42_Concourse_Hall_%d" % k, polar(40.0, k * 45 + 22.5, 14.0).to_tuple(), 40000, (1.0, 0.82, 0.62), radius=2.0)
        lamp(L, "Light_O42_Concourse_Gallery_%d" % k, polar(64.0, k * 45, GAL - 1.5).to_tuple(), 6000, (1.0, 0.78, 0.55), radius=1.0)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    marker(M, "District_GrandConcourse", (0, 0, 0), 0.0, size=8.0, display="The Grand Concourse")
    marker(M, "Discovery_GrandConcourse", (0, -30, 0), 0.0, size=4.0, kind="SPHERE", radius=40.0)
    marker(M, "Discovery_TheOrrery", (0, 0, 0), 0.0, size=3.0, kind="SPHERE", radius=16.0)
    for k in range(4):
        q = polar(26.0, 45 + 90 * k)
        marker(M, "NPC_Guard_Concourse_%d" % (k + 1), q.to_tuple(), yaw_to((0, 0), q))
    marker(M, "NPC_TownCrier", (0, -17, 0.7), 180.0)


# ====================================================================== THE SPOKES (boulevards)
def boulevards():
    K = D["Boulevards"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    for k in SPOKES:
        arch, lit, glass = Part("Spoke_%s_Shell" % k), Part("Spoke_%s_Lit" % k), Part("Spoke_%s_Glass" % k)
        ax, pp = spoke_frame(k)
        a0 = math.sqrt(R_CON ** 2 - FAC ** 2) + 1.0
        a1 = math.sqrt(R_IN ** 2 - FAC ** 2)
        # floor in tiles (the south spoke has the Underdecks' public stairwell in its west arcade)
        holes = []
        if k == "S":
            holes = [(108.0, -FAC + 0.5, 128.0, -13.5)]
        for i in range(int((a1 - a0) / 8.0) + 1):
            s0 = a0 + i * 8.0
            s1 = min(a1 + 2.0, s0 + 8.0)
            for (p0, p1, m) in ((-SPOKE, SPOKE, "Floor"), (SPOKE, FAC, "FloorDark"), (-FAC, -SPOKE, "FloorDark")):
                if any(h[0] <= (s0 + s1) / 2 <= h[2] and h[1] <= (p0 + p1) / 2 <= h[3] for h in holes):
                    continue
                arch.poly([sp(k, s0, p0), sp(k, s1, p0), sp(k, s1, p1), sp(k, s0, p1)], m)
            if i % 3 == 0:
                arch.poly([sp(k, s0, -1.0, 0.02), sp(k, s0 + 4.0, -1.0, 0.02), sp(k, s0 + 4.0, 1.0, 0.02), sp(k, s0, 1.0, 0.02)], "FloorInlay")
        # the shopfront walls at +-FAC: 0..18, a gate through to the quadrant behind each (8 m, 7 m high)
        for side in (1, -1):
            gate = 182.0
            wall_gaps(arch, sp(k, a0, side * FAC), sp(k, a1, side * FAC), 0.0, 18.0, 1.0, "HullWarm",
                      gaps=[(gate - a0 - 4.0, gate - a0 + 4.0)], lintel=7.0)
            g = sp(k, gate, side * FAC)
            for s in (-1, 1):
                arch.box((g + ax * s * 4.6 + Vector((0, 0, 3.6))).to_tuple(), (1.2, 1.6, 7.2), "Bronze", yaw=math.radians(SPOKES[k]))
            arch.box((g + Vector((0, 0, 7.4))).to_tuple(), (10.4, 1.6, 0.8), "Bronze", yaw=math.radians(SPOKES[k]))
            # galleries (z 9, the arcade's width) with glass railings, columns, stairs down near the ring
            arch.poly([sp(k, a0, side * SPOKE, GAL), sp(k, a1, side * SPOKE, GAL), sp(k, a1, side * FAC, GAL), sp(k, a0, side * FAC, GAL)][::(1 if side > 0 else -1)], "Floor")
            arch.poly([sp(k, a0, side * SPOKE, GAL - 0.6), sp(k, a0, side * FAC, GAL - 0.6), sp(k, a1, side * FAC, GAL - 0.6), sp(k, a1, side * SPOKE, GAL - 0.6)][::(1 if side > 0 else -1)], "HullMid")
            wall_seg(arch, sp(k, a0, side * (SPOKE + 0.1)), sp(k, a1, side * (SPOKE + 0.1)), GAL - 0.6, GAL, 0.25, "HullMid")
            railing(arch, sp(k, a0, side * (SPOKE + 0.2)), sp(k, 246.0, side * (SPOKE + 0.2)), GAL, glass=glass)
            railing(arch, sp(k, 266.0, side * (SPOKE + 0.2)), sp(k, a1, side * (SPOKE + 0.2)), GAL, glass=glass)
            s = 0.0
            while a0 + s < a1:
                q = sp(k, a0 + s + 6.0, side * (SPOKE + 0.6))
                arch.cyl((q.x, q.y, 0), 0.45, 0.45, GAL - 0.6, "Hull", seg=8)
                lit.box((sp(k, a0 + s + 6.0, side * (SPOKE + 0.15), GAL - 1.0)).to_tuple(), (8.0, 0.08, 0.18), "Strip_Amber", yaw=math.radians(SPOKES[k]))
                s += 12.0
            stairs(arch, sp(k, 265.0, side * 16.5, 0.0), -ax, 6.0, GAL, 18.0, "Floor", steps=24, m_side="Bronze")
            # shopfronts on the boulevard (the city's everyday shops; the trade the districts hold is behind them)
            for n, along in enumerate(range(int(a0) + 18, int(a1) - 16, 30)):
                if abs(along - gate) < 14:
                    continue
                f = sp(k, along, side * (FAC - 0.55))
                yaw = math.degrees(math.atan2(-(-side * pp).x, (-side * pp).y))
                YA = math.radians(SPOKES[k])     # (boxes along the wall: local x = the spoke's axis)
                lit.box((f + Vector((0, 0, 2.2))).to_tuple(), (10.0, 0.1, 3.2), rng.choice(("Window_Warm", "Window_Warm", "Window_Cool")), yaw=YA)
                glass.box((f + Vector((0, 0, 2.2)) - side * pp * 0.1).to_tuple(), (11.0, 0.08, 3.8), "Glass", yaw=YA)
                lit.box((f + Vector((0, 0, 12.2))).to_tuple(), (9.0, 0.1, 1.2), rng.choice(("Window_Warm", "Window_Cool")), yaw=YA)
                place(rng.choice(("Bld_Door_Double_01", "Bld_Door_Double_02", "Bld_Door_Double_04")), X, (f - side * pp * 0.3).to_tuple(), yaw + 180.0, label="Spoke_%s_ShopDoor_%d_%d" % (k, side, n))
                if n % 2 == 0:
                    place("Bld_Billboard_0%d" % (7 + n % 3), X, (f + Vector((0, 0, 5.4)) - side * pp * 0.5).to_tuple(), yaw + 180.0, scale=1.6, label="Spoke_%s_Holo_%d_%d" % (k, side, n))
            # warm upper-floor windows on the wall above the gallery
            for along in range(int(a0) + 6, int(a1), 9):
                if rng.random() < 0.7 and abs(along - gate) > 8:
                    lit.box((sp(k, along, side * (FAC - 0.53), 13.5)).to_tuple(), (2.4, 0.1, 2.4), rng.choice(("Window_Warm", "Window_Warm", "Window_Cool")), yaw=math.radians(SPOKES[k]))
        # the glass barrel vault: arches every 12 m, glass between, a cyan spine
        NA = 8
        def vp(along, i):
            t = math.pi * i / NA
            return sp(k, along, -FAC * math.cos(t), 18.0 + 8.0 * math.sin(t))
        s = a0
        while s < a1 - 0.1:
            e = min(a1, s + 12.0)
            for i in range(NA):
                glass.poly([vp(s, i), vp(e, i), vp(e, i + 1), vp(s, i + 1)], "GlassDome")
                arch.beam(vp(s, i), vp(s, i + 1), 0.5, "Bronze")
            lit.beam(vp(s, NA // 2) - Vector((0, 0, 0.4)), vp(e, NA // 2) - Vector((0, 0, 0.4)), 0.25, "Strip_Cyan")
            arch.beam(vp(s, 0), vp(e, 0), 0.6, "HullDark")
            arch.beam(vp(s, NA), vp(e, NA), 0.6, "HullDark")
            s = e
        # the boulevard's own character down its middle
        for n, along in enumerate(range(int(a0) + 12, int(a1) - 6, 18)):
            c = sp(k, along, 0.0)
            if k == "N":                          # Arrival Way: Kessler banners hung from the vault, lamp pairs
                arch.box((c + Vector((0, 0, 19.0))).to_tuple(), (0.12, 3.0, 9.0), "Cloth_Kessler" if n % 2 else "Cloth_Blue", yaw=math.radians(SPOKES[k]))
                for s2 in (-1, 1):
                    place("Bld_Light_01", X, (c + pp * s2 * 7.0).to_tuple(), SPOKES[k], scale=2.2, label="Spoke_N_Lamp_%d_%d" % (n, s2))
            elif k == "E":                        # Meridian Avenue: bronze obelisks lit cyan, towards the Spire
                arch.cyl(c.to_tuple(), 1.0, 0.25, 7.0, "Bronze", seg=4)
                lit.box((c + Vector((0, 0, 6.0))).to_tuple(), (0.3, 0.3, 0.6), "Strip_Cyan")
            elif k == "S":                        # Horizon Walk: a water channel, trees
                arch.box((c + Vector((0, 0, 0.15))).to_tuple(), (18.0, 8.0, 0.3), "Hull", yaw=math.radians(SPOKES[k]))
                arch.box((c + Vector((0, 0, 0.32))).to_tuple(), (17.0, 6.4, 0.05), "Water", yaw=math.radians(SPOKES[k]))
                for s2 in (-1, 1):
                    place("Generic_Tree_0%d" % (1 + (n + s2) % 4), X, (c + pp * s2 * 7.5).to_tuple(), rng.uniform(0, 360), scale=1.8, label="Spoke_S_Tree_%d_%d" % (n, s2))
            else:                                 # Hearth Row: planters, benches, warm lamps
                place("Prop_Hydroponic_Planter_02", X, c.to_tuple(), SPOKES[k], label="Spoke_W_Planter_%d" % n)
                for s2 in (-1, 1):
                    b = c + pp * s2 * 6.0
                    place("Prop_Bench_Seat_01", X, b.to_tuple(), SPOKES[k] + (90 if s2 > 0 else -90), label="Spoke_W_Bench_%d_%d" % (n, s2))
                    marker(M, "Sit_HearthRow_%02d_%d" % (n, (s2 + 1) // 2), (b.x, b.y, 0.48), SPOKES[k] + (90 if s2 > 0 else -90))
            if n % 2 == 0:
                lamp(L, "Light_O42_Spoke_%s_%02d" % (k, n), (c + Vector((0, 0, 14.0))).to_tuple(), 9000, (1.0, 0.8, 0.58), radius=1.0)
        # street signs: the boulevard's name and where it leads, at both ends
        for along, look in ((a0 + 8.0, -1), (a1 - 10.0, 1)):
            at = sp(k, along, 0.0, 8.0)
            sign_facing(X, "Spoke_%s_Sign_%d" % (k, 0 if look < 0 else 1), SPOKE_NAMES[k], at.to_tuple(), (at - ax * look * 20.0).to_tuple(),
                        size=1.4, sub="TO THE GRAND CONCOURSE" if look > 0 else "TO THE " + SPOKE_TO[k])
        arch.finish(A)
        lit.finish(A, nocol=True)
        glass.finish(A, glass=True, roof=True)
        marker(M, "Discovery_%s" % SPOKE_NAMES[k].title().replace(" ", ""), sp(k, 180.0, 0.0).to_tuple(), SPOKES[k] - 90, size=3.0, kind="SPHERE", radius=24.0)
        marker(M, "NPC_Guard_Spoke_%s" % k, sp(k, 140.0, 9.0).to_tuple(), SPOKES[k] - 90)


# ====================================================================== THE RING PROMENADE and THE TRAM
MODULE_HALF = {"N": 44.0, "E": 30.0, "S": 52.0, "W": 34.0}       # the outer modules' openings (half width, m)
QUAD_GATES = [45.0, 135.0, 225.0, 315.0]
STATIONS = [(90.0, "ARRIVAL DOCKS"), (45.0, "COMMERCE RING"), (0.0, "SPIRE GATE"), (315.0, "ACADEMY WING"),
            (270.0, "LEISURE DECK"), (225.0, "RESIDENTIAL RING"), (180.0, "HOMESTEAD TERRACES"), (135.0, "CIVIC QUARTER")]


def promenade():
    K = D["RingPromenade"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass = Part("Ring_Shell"), Part("Ring_Lit"), Part("Ring_Glass")
    # floor in two bands (the inner band leaves the Underdecks' freight lift shaft open at 225 degrees)
    for i in range(360):
        b0, b1 = math.radians(i), math.radians(i + 1)
        arch.sector((0, 0), R_IN - 1.0, 305.0, b0, b1, -1.0, 0.0, "FloorDark", m_top="Floor", seg=1, inner=False, outer=False, ends=False) \
            if not (222 <= i < 228) else None
        arch.sector((0, 0), 305.0, R_OUT + 1.0, b0, b1, -1.0, 0.0, "FloorDark", m_top="Floor" if i % 6 else "FloorInlay", seg=1, inner=False, outer=False, ends=False)
    # the freight lift down to the Underdecks (its cage)
    for a in (222.0, 228.0):
        arch.box(polar(297.5, a, 5.0).to_tuple(), (15.0, 0.4, 10.0), "HullDark", yaw=math.radians(a))
    arch.sector((0, 0), 290.2, 290.6, math.radians(222), math.radians(228), 7.0, 10.0, "Hazard", seg=3)
    marker(M, "Elevator_Freight_Underdecks", polar(297.5, 225.0).to_tuple(), 45.0, levels=[UD, 0.0])
    # inner wall: openings at the spokes (0..18) and the quadrant gates (12 m, 0..8)
    gaps = []
    for k, a in SPOKES.items():
        h = math.degrees(math.asin(FAC / R_IN))
        gaps.append(((a - h) % 360, (a - h) % 360 + 2 * h))
    for a in QUAD_GATES:
        h = math.degrees(6.0 / R_IN)
        gaps.append((a - h, a + h))
    gaps2 = []
    for g0, g1 in gaps:
        if g1 > 360:
            gaps2 += [(g0, 360.0), (0.0, g1 - 360)]
        else:
            gaps2.append((g0, g1))
    arc_wall(arch, (0, 0), R_IN - 1.0, 0.0, 360.0, 0.0, 22.0, 2.0, "HullWarm", gaps=gaps2)
    for g0, g1 in gaps2:                      # over the spokes' openings: a lintel from 18 m
        if g1 - g0 > 3.0:
            arch.sector((0, 0), R_IN - 2.0, R_IN, math.radians(g0), math.radians(g1), 18.0, 22.0, "HullWarm", seg=3)
    for a in QUAD_GATES:                     # the quadrant gates: their own lintels (8 m) and bronze frames
        h = math.degrees(6.0 / R_IN)
        arch.sector((0, 0), R_IN - 2.0, R_IN, math.radians(a - h), math.radians(a + h), 8.0, 22.0, "HullWarm", seg=2)
        for s in (-1, 1):
            arch.box(polar(R_IN - 1.0, a + s * h, 4.0).to_tuple(), (1.4, 2.6, 8.0), "Bronze", yaw=math.radians(a))
    # outer wall: floor-to-ceiling windows onto space between the modules' openings
    ogaps = []
    for k, a in SPOKES.items():
        h = math.degrees(math.asin(MODULE_HALF[k] / R_OUT))
        ogaps += [((a - h) % 360, (a - h) % 360 + 2 * h)]
    og = []
    for g0, g1 in ogaps:
        og += [(g0, 360.0), (0.0, g1 - 360)] if g1 > 360 else [(g0, g1)]
    og.sort()
    cut = 0.0
    spans = []
    for g0, g1 in og + [(360.0, 360.0)]:
        if g0 > cut:
            spans.append((cut, g0))
        cut = max(cut, g1)
    for s0, s1 in spans:
        n = max(1, int((s1 - s0) / 1.0))
        glass.sector((0, 0), R_OUT + 0.4, R_OUT + 0.5, math.radians(s0), math.radians(s1), 0.8, 21.0, "Glass", seg=n, top=False, bottom=False, ends=False)
        arch.sector((0, 0), R_OUT, R_OUT + 1.2, math.radians(s0), math.radians(s1), 0.0, 0.8, "HullDark", seg=n)
        arch.sector((0, 0), R_OUT, R_OUT + 1.2, math.radians(s0), math.radians(s1), 21.0, 22.0, "HullDark", seg=n)
        a = s0
        while a <= s1:
            arch.box(polar(R_OUT + 0.6, a, 11.0).to_tuple(), (0.5, 0.8, 22.0), "HullMid", yaw=math.radians(a + 90))
            a += 1.5
        for z in (7.5, 14.5):
            arch.sector((0, 0), R_OUT + 0.3, R_OUT + 0.7, math.radians(s0), math.radians(s1), z - 0.15, z + 0.15, "HullMid", seg=n)
    # the glass vault over the promenade: radial ribs, glass, a cyan seam
    for i in range(0, 360, 3):
        b0, b1 = math.radians(i), math.radians(i + 3)
        glass.sector((0, 0), R_IN - 2.0, R_OUT + 1.2, b0, b1, 25.9, 26.0, "GlassDome", seg=1, inner=False, outer=False, ends=False)
        arch.beam(polar(R_IN - 2.0, i, 22.0), polar(R_TRAM, i, 26.0), 0.6, "Bronze")
        arch.beam(polar(R_TRAM, i, 26.0), polar(R_OUT + 1.2, i, 22.0), 0.6, "Bronze")
    arch.sector((0, 0), R_IN - 2.0, R_IN - 0.5, 0, 2 * math.pi, 22.0, 22.6, "Bronze", seg=180)
    lit.sector((0, 0), R_TRAM - 0.3, R_TRAM + 0.3, 0, 2 * math.pi, 25.4, 25.6, "Strip_Cyan", seg=180)
    # the maglev: a deck on pylons, two rails, cyan edge strips
    tram = Part("Tram_Track")
    tram.sector((0, 0), R_TRAM - 3.0, R_TRAM + 3.0, 0, 2 * math.pi, TRAM_Z - 1.2, TRAM_Z - 0.2, "HullDark", m_top="HullMid", seg=240)
    for rr in (R_TRAM - 1.6, R_TRAM + 1.4):
        tram.sector((0, 0), rr, rr + 0.25, 0, 2 * math.pi, TRAM_Z - 0.2, TRAM_Z + 0.15, "Rail", seg=240)
    for rr in (R_TRAM - 3.05, R_TRAM + 3.0):
        lit.sector((0, 0), rr, rr + 0.05, 0, 2 * math.pi, TRAM_Z - 0.9, TRAM_Z - 0.6, "Strip_Cyan", seg=240)
    for i in range(0, 360, 4):
        q = polar(R_TRAM, i + 2)
        tram.cyl((q.x, q.y, 0), 1.0, 0.8, TRAM_Z - 1.2, "HullMid", seg=8)
        tram.cyl((q.x, q.y, TRAM_Z - 2.4), 1.4, 2.6, 1.2, "Bronze", seg=8)
    # the stations: an outer-side platform (z TRAM_Z), canopy, stairs down, a lift, the station's name
    for n, (a, title) in enumerate(STATIONS, 1):
        h = 4.0
        p0, p1 = math.radians(a - h), math.radians(a + h)
        tram.sector((0, 0), R_TRAM + 3.1, R_TRAM + 10.0, p0, p1, TRAM_Z - 1.0, TRAM_Z - 0.2, "HullMid", m_top="Floor", seg=6)
        lit.sector((0, 0), R_TRAM + 3.1, R_TRAM + 3.6, p0, p1, TRAM_Z - 0.19, TRAM_Z - 0.17, "Hazard", seg=6)
        tram.sector((0, 0), R_TRAM + 2.0, R_TRAM + 10.5, p0, p1, TRAM_Z + 4.2, TRAM_Z + 4.6, "Hull", seg=6)
        for b in (a - h + 0.5, a, a + h - 0.5):
            q = polar(R_TRAM + 9.3, b)
            tram.cyl((q.x, q.y, 0), 0.5, 0.5, TRAM_Z + 4.2, "Hull", seg=8)
        arc_railing(tram, (0, 0), R_TRAM + 9.8, a - h, a + h - 2.2, TRAM_Z - 0.2, glass=glass)
        # stairs: from the promenade floor beside the platform's end, up along the ring
        foot = polar(R_TRAM + 7.0, a + h + 4.0)
        tang = polar(1.0, a + h + 4.0 - 90.0) - polar(0.0, 0.0)
        stairs(tram, foot, polar(1.0, a + h + 4.0 + 270.0 + 180.0 - 180.0) * 0 + Vector((math.sin(math.radians(a + h + 4.0)), -math.cos(math.radians(a + h + 4.0)), 0)),
               4.0, TRAM_Z - 0.2, 21.0, "Floor", steps=36, m_side="Bronze")
        lq = polar(R_TRAM + 7.0, a - h - 1.6)
        glass.cyl((lq.x, lq.y, 0), 1.8, 1.8, TRAM_Z + 3.0, "Glass", seg=10)
        tram.cyl((lq.x, lq.y, TRAM_Z + 3.0), 2.1, 2.1, 0.5, "Bronze", seg=10)
        sign_facing(X, "Tram_Station_%d_Sign" % n, "TRAM", polar(R_TRAM + 2.6, a, TRAM_Z + 3.3).to_tuple(), polar(R_TRAM - 5.0, a, TRAM_Z + 3.3).to_tuple(), size=0.9, sub=title, m="SignCyan")
        sign_facing(X, "Tram_Station_%d_StreetSign" % n, "TRAM - " + title, polar(R_TRAM + 7.0, a + h + 2.0, 4.0).to_tuple(), polar(R_TRAM - 12.0, a + h + 2.0, 4.0).to_tuple(), size=0.7, posts=3.0, m="SignCyan")
        marker(M, "Tram_Station_%d" % n, polar(R_TRAM + 6.0, a, TRAM_Z - 0.2).to_tuple(), a + 180.0, size=3.0, station=title, track_angle=a)
        marker(M, "Elevator_Tram_%d" % n, (lq.x, lq.y, 0), a + 180.0, levels=[0.0, TRAM_Z - 0.2])
        lamp(L, "Light_O42_Tram_%d" % n, polar(R_TRAM + 6.0, a, TRAM_Z + 3.6).to_tuple(), 6000, (0.85, 0.95, 1.0), radius=1.5)
    tram.finish(A)
    # the train: three sleek cars waiting at the Docks station
    for c in range(3):
        car = Part("Tram_Car_%d" % (c + 1))
        car.box((0, 0, 1.9), (14.0, 3.2, 2.8), "White")
        car.box((0, 0, 0.35), (13.6, 2.6, 0.5), "HullDark")
        car.box((0, 0, 3.45), (13.0, 2.4, 0.3), "Hull")
        for sx in (-1, 1):
            car.box((0, sx * 1.62, 2.3), (12.0, 0.05, 1.1), "Window_Cool")
            car.box((0, sx * 1.62, 1.3), (13.6, 0.05, 0.12), "Strip_Cyan")
        if c in (0, 2):
            s = 1 if c == 0 else -1
            car.cone((s * 7.0, 0, 1.9), 1.6, 0.4, 3.0, "White", seg=8, direction=(s, 0, 0)) if hasattr(car, "cone") else car.cyl((s * 7.0, 0, 1.9), 1.6, 0.4, 3.0, "White", seg=8, axis=(s, 0, 0))
        ob = car.finish(X, nocol=False)
        a = 90.0 + (c - 1) * 2.9
        q = polar(R_TRAM, a, TRAM_Z + 0.2)
        ob.location = q
        ob.rotation_euler = (0, 0, math.radians(a + 90))
    # dressing along the promenade: benches facing the windows, planters, lamps, holo signs
    for i in range(0, 360, 6):
        if any(abs(((i - a + 180) % 360) - 180) < 9 for a in list(SPOKES.values())):
            continue
        b = polar(R_OUT - 3.0, i + 3)
        place("Prop_Bench_Seat_02", X, b.to_tuple(), i + 3 - 90, label="Ring_Bench_%03d" % i)
        marker(M, "Sit_Ring_%03d" % i, (b.x, b.y, 0.48), i + 3 - 90)
        if i % 12 == 0:
            pl = polar(R_IN + 3.0, i)
            place("Prop_Hydroponic_Planter_01", X, pl.to_tuple(), i, label="Ring_Planter_%03d" % i)
            place("Env_Plant_Palm_0%d" % (1 + (i // 12) % 3), X, (pl.x, pl.y, 0.55), rng.uniform(0, 360), scale=0.8, label="Ring_Palm_%03d" % i)
        if i % 18 == 0:
            lamp(L, "Light_O42_Ring_%03d" % i, polar(R_IN + 8.0, i, 18.0).to_tuple(), 9000, (1.0, 0.8, 0.58), radius=1.0)
        if i % 24 == 12:
            place("Prop_Vending_Machine_0%d" % (1 + (i // 24) % 5), X, polar(R_IN + 1.2, i).to_tuple(), i + 90 - 180, label="Ring_Vending_%03d" % i)
    for a, title in ((45.0, "COMMERCE RING"), (135.0, "CIVIC QUARTER"), (225.0, "RESIDENTIAL RING"), (315.0, "ACADEMY WING")):
        sign_facing(X, "Ring_Gate_%d_Sign" % int(a), title, polar(R_IN - 0.4, a, 10.2).to_tuple(), polar(R_IN + 20, a, 10.2).to_tuple(), size=1.6)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    for n, (a, title) in enumerate(STATIONS, 1):
        marker(M, "Discovery_Ring_%s" % title.title().replace(" ", ""), polar(R_TRAM, a).to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=20.0) if n == 1 else None
    marker(M, "District_RingPromenade", polar(R_TRAM, 112.0).to_tuple(), 0.0, size=6.0, display="The Ring Promenade")


# ====================================================================== THE INNER QUADRANTS
def quadrant_shell(K, name, a_from, a_to, floor_m="Floor"):
    arch, roof, glass = Part(name + "_Floor"), Part(name + "_Ceiling"), Part(name + "_Skylights")
    wedge_floor(arch, a_from, a_to, R_CON + 2.0, R_IN - 1.0, 0.0, floor_m)
    quadrant_roof(roof, glass, a_from, a_to)
    ob = arch.finish(K["Arch"])
    roof.finish(K["Arch"], roof=True)
    glass.finish(K["Arch"], glass=True, roof=True)
    return ob


def roofpart(K, name):
    return Part(name)


def commerce():
    K = D["CommerceRing"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    quadrant_shell(K, "Commerce", 0.0, 90.0)
    arch, lit, glass = Part("Commerce_Buildings"), Part("Commerce_Lit"), Part("Commerce_Glass")
    roof = Part("Commerce_Roofs")
    # the Market Arc: shops facing a curved lane at r ~140, the lane paved in inlay
    for i in range(14):
        a0, a1 = math.radians(14 + i * 4.5), math.radians(14 + (i + 1) * 4.5)
        arch.sector((0, 0), 132.0, 148.0, a0, a1, 0.0, 0.03, "FloorInlay" if i % 2 else "FloorDark", seg=1, inner=False, outer=False, ends=False, bottom=False)
    shops = [("Commerce_Armorer", "AEGIS OUTFITTERS", "ARMOR", "NPC_Vendor_Armor", 22.0),
             ("Commerce_Weapons", "KESSLER ARMS EXCHANGE", "WEAPONS", "NPC_Vendor_Weapons", 34.0),
             ("Commerce_Provisions", "STARLIGHT PROVISIONS", "FOOD - MEDICINE - CONSUMABLES", "NPC_Vendor_Consumables", 46.0),
             ("Commerce_Supplies", "GUILDSMITH SUPPLY CO.", "PROFESSION SUPPLIES", "NPC_Vendor_ProfessionSupplies", 58.0),
             ("Commerce_Sundries", "ORBITAL SUNDRIES", "GENERAL GOODS", "NPC_Vendor_General", 70.0)]
    for nm, title, sub, npc, a in shops:
        front = polar(150.0, a)
        face = yaw_to(front, (0, 0)) + 0.0
        spot = shopfront(arch, lit, glass, X, nm, title, front.to_tuple(), face, w=16.0, d=14.0, h=10.0, sub=sub)
        marker(M, npc, (front + (Vector((0, 0, 0)) - front).normalized() * -4.0).to_tuple(), face + 180.0)
        roof.box((front - front.normalized() * -7.0 + Vector((0, 0, 10.3))).to_tuple(), (16.6, 14.6, 0.6), "HullDark", yaw=math.radians(face))
    # the inner side of the arc: market stalls under canopies (clean, colourful) and a crafting court behind
    for i in range(9):
        a = 18 + i * 6.5
        c = polar(126.0, a)
        yaw = math.radians(a + 90)
        arch.box((c.x, c.y, 0.55), (5.0, 2.0, 1.1), "Wood", yaw=yaw)
        for sx in (-1, 1):
            q = c + polar(2.3, a + 90) * sx - polar(0, 0)
            arch.cyl((q.x, q.y, 0), 0.1, 0.1, 3.4, "Bronze", seg=6)
        arch.box((c.x, c.y, 3.5), (5.6, 3.0, 0.12), rng.choice(("Cloth_Kessler", "Cloth_Blue", "Cloth_Red")), yaw=yaw)
        place("Prop_Crate_0%d" % (1 + i % 9), X, (c + polar(1.6, a)).to_tuple(), a, scale=0.6, label="Commerce_Stall_Crate_%d" % i)
        marker(M, "NPC_Vendor_Stall_%d" % (i + 1), (c + polar(-1.4, a)).to_tuple(), a)
    # the Artisans' Court: crafting stations round a court at r ~220
    cc = polar(222.0, 45.0)
    arch.sector(cc.to_tuple()[:2], 0.0, 26.0, 0, 2 * math.pi, 0.0, 0.04, "FloorInlay", seg=32, inner=False, outer=False, ends=False, bottom=False)
    sign_facing(X, "Commerce_ArtisansCourt_Sign", "ARTISANS' COURT", (cc + Vector((0, 0, 9.0))).to_tuple(), (0, 0, 9.0), size=1.6, sub="CRAFTING STATIONS")
    stations = [("Forge", "Strip_Amber"), ("Workbench", None), ("ChemLab", "Strip_Cyan"), ("CookingRange", "Strip_Amber"),
                ("EngineeringBench", "Strip_Cyan"), ("SalvagePress", None), ("Loom", None), ("Workbench2", None)]
    for i, (st, glow) in enumerate(stations):
        a = i * 45.0
        q = cc + polar(17.0, a)
        yaw = yaw_to(q, cc)
        if st == "Forge":
            arch.box((q.x, q.y, 1.2), (3.0, 2.4, 2.4), "HullDark", yaw=math.radians(yaw))
            lit.box((q.x, q.y, 1.6), (1.6, 2.5, 0.8), "Strip_Amber", yaw=math.radians(yaw))
            arch.cyl((q.x, q.y, 2.4), 0.6, 0.4, 6.0, "HullMid", seg=6)
        elif st == "ChemLab":
            place("Prop_Projection_Table_01", X, q.to_tuple(), yaw, scale=0.8, label="Commerce_Craft_ChemLab")
        elif st == "CookingRange":
            arch.box((q.x, q.y, 0.5), (3.2, 1.4, 1.0), "Hull", yaw=math.radians(yaw))
            for sx in (-1, 0, 1):
                lit.cyl((q + polar(sx * 0.9, yaw)).to_tuple()[:2] + (1.0,), 0.3, 0.3, 0.04, "Strip_Amber", seg=8)
        else:
            place("Prop_Table_Large_01", X, q.to_tuple(), yaw + 90, label="Commerce_Craft_%s" % st)
        marker(M, "Craft_%s" % st, q.to_tuple(), yaw)
        if glow:
            lamp(L, "Light_O42_Craft_%s" % st, (q.x, q.y, 3.0), 800, AMBER if glow == "Strip_Amber" else CYAN, radius=0.5)
    # the landmark: the Exchange Tower (monitor tower), lit billboards on the walls behind the shops
    place("Bld_Tower_Monitors_01", X, polar(108.0, 45.0).to_tuple(), 225.0, fit=(2, 26.0), label="Commerce_ExchangeTower", nocol=False)
    for i, a in enumerate((26, 40, 54, 68)):
        place("Prop_Billboard_Large_01", X, polar(178.0, a, 12.0).to_tuple(), a + 90, scale=0.7, label="Commerce_Billboard_%d" % i)
    for i in range(6):
        b = polar(184.0, 20 + i * 10)
        building(arch, lit, (b.x, b.y, 0.0), 18.0, 12.0, rng.uniform(16, 26), 20 + i * 10 + 90, m=rng.choice(("Hull", "HullWarm")))
    for i in range(10):
        q = polar(100.0 + (i % 2) * 70.0, 16 + i * 7.5)
        lamp(L, "Light_O42_Commerce_%d" % i, (q.x, q.y, 14.0), 14000, (1.0, 0.8, 0.58), radius=1.5)
    for i in range(6):
        q = polar(138.0, 20 + i * 10)
        place("Bld_Light_0%d" % (1 + i % 2), X, q.to_tuple(), 0, scale=2.0, label="Commerce_LampPost_%d" % i)
        place("Prop_Vending_Machine_0%d" % (1 + i % 5), X, polar(160.0, 23 + i * 10).to_tuple(), 20 + i * 10 + 90, label="Commerce_Vending_%d" % i)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    sign_facing(X, "Commerce_District_Sign", "COMMERCE RING", polar(96.0, 45.0, 18.0).to_tuple(), (0, 0, 18.0), size=3.0, sub="SHOPS - TRADERS - ARTISANS")
    marker(M, "District_CommerceRing", polar(150.0, 45.0).to_tuple(), 225.0, size=8.0, display="The Commerce Ring")
    marker(M, "Discovery_CommerceRing", polar(140.0, 45.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=50.0)
    marker(M, "Discovery_ArtisansCourt", cc.to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=26.0)
    marker(M, "NPC_Guard_Commerce_1", polar(120.0, 30.0).to_tuple(), 210.0)
    marker(M, "NPC_Guard_Commerce_2", polar(200.0, 60.0).to_tuple(), 240.0)


def academy():
    K = D["AcademyWing"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    quadrant_shell(K, "Academy", 270.0, 360.0)
    arch, lit, glass = Part("Academy_Buildings"), Part("Academy_Lit"), Part("Academy_Glass")
    roof = Part("Academy_Roofs")
    # SOLDIER BARRACKS: four barrack blocks round a drill yard
    yard = polar(150.0, 340.0)
    arch.box((yard.x, yard.y, 0.03), (44.0, 32.0, 0.06), "FloorDark", yaw=math.radians(340))
    for sx in (-1, 1):
        for sy in (-1, 1):
            lit.box((yard + Vector(Matrix.Rotation(math.radians(340), 3, "Z") @ Vector((sx * 20.0, sy * 14.0, 0)))).to_tuple()[:2] + (0.07,), (2.0, 2.0, 0.02), "Hazard")
    for i, (dx, dy, yw) in enumerate(((-30, 0, 90), (30, 0, 270), (0, 24, 180), (-14, -26, 0))):
        q = yard + Vector(Matrix.Rotation(math.radians(340), 3, "Z") @ Vector((dx, dy, 0)))
        place("Bld_Corp_Barracks_01", X, q.to_tuple(), 340 + yw, scale=1.4, label="Academy_Barracks_%d" % i, nocol=False)
    for i in range(6):
        q = yard + Vector(Matrix.Rotation(math.radians(340), 3, "Z") @ Vector((-12 + i * 5.0, -8.0, 0)))
        arch.cyl((q.x, q.y, 0), 0.12, 0.12, 1.2, "Wood", seg=6)                          # training dummies
        arch.box((q.x, q.y, 1.6), (0.6, 0.4, 0.8), "Cloth_Kessler")
        arch.ball((q.x, q.y, 2.25), 0.25, "Cloth_Kessler", subd=1)
        marker(M, "TrainingDummy_%d" % (i + 1), q.to_tuple(), 160.0)
    for i in range(4):
        place("Prop_Locker_01", X, (yard + Vector(Matrix.Rotation(math.radians(340), 3, "Z") @ Vector((14 + i * 0.8, 10.0, 0)))).to_tuple(), 160, label="Academy_WeaponRack_%d" % i)
    sign_facing(X, "Academy_Barracks_Sign", "SOLDIER BARRACKS", (yard + Vector((0, 0, 7.0)) + polar(-18.0, 340.0 - 90.0) * 0).to_tuple(), (0, 0, 7.0), size=1.6, posts=4.0)
    marker(M, "NPC_Trainer_Soldier", (yard + Vector(Matrix.Rotation(math.radians(340), 3, "Z") @ Vector((0, 10, 0)))).to_tuple(), 160.0)
    # CORPSMAN MEDICAL INSTITUTE: a white hall with a green cross, beds inside, a glass front
    mi = polar(150.0, 300.0)
    myaw = yaw_to(mi, (0, 0))
    R = Matrix.Rotation(math.radians(myaw), 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    arch.box((mi.x, mi.y, 7.0), (40.0, 24.0, 14.0), "MedWhite", yaw=math.radians(myaw))
    roof.box((mi.x, mi.y, 14.3), (40.6, 24.6, 0.6), "MedGreen", yaw=math.radians(myaw))
    cross = mi + fwd * 12.1 + Vector((0, 0, 10.0))
    lit.box(cross.to_tuple(), (5.0, 0.2, 1.4), "Strip_Cyan", yaw=math.radians(myaw))
    lit.box(cross.to_tuple(), (1.4, 0.2, 5.0), "Strip_Cyan", yaw=math.radians(myaw))
    glass.box((mi + fwd * 12.1 + Vector((0, 0, 3.0))).to_tuple(), (20.0, 0.1, 5.0), "Glass", yaw=math.radians(myaw))
    lit.box((mi + fwd * 12.05 + Vector((0, 0, 3.0))).to_tuple(), (19.0, 0.05, 4.4), "Window_Cool", yaw=math.radians(myaw))
    place("Bld_Door_Double_03", X, (mi + fwd * 12.3).to_tuple(), myaw, label="Academy_Medical_Door")
    for i in range(6):
        q = mi + fwd * 16.0 + (R @ Vector((-14 + i * 5.6, 0, 0)))
        place("Prop_Bed_Single_01", X, q.to_tuple(), myaw, label="Academy_Medical_Bed_%d" % i)
    sign_facing(X, "Academy_Medical_Sign", "CORPSMAN MEDICAL INSTITUTE", (mi + fwd * 12.4 + Vector((0, 0, 15.5))).to_tuple(), (mi + fwd * 40).to_tuple(), size=1.3)
    marker(M, "NPC_Trainer_Corpsman", (mi + fwd * 15.0).to_tuple(), myaw + 180.0)
    # OPERATOR TACTICAL RANGE: a long hall open on its long side, firing booths, targets at 50 m
    rg = polar(225.0, 320.0)
    ryaw = 320.0 + 90.0
    R = Matrix.Rotation(math.radians(ryaw), 3, "Z")
    ex, ey = R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0))
    arch.box((rg - ey * 9.0 + Vector((0, 0, 5.0))).to_tuple(), (70.0, 1.0, 10.0), "HullDark", yaw=math.radians(ryaw))
    for s in (-1, 1):
        arch.box((rg + ex * s * 35.0 + Vector((0, 0, 5.0))).to_tuple(), (1.0, 18.0, 10.0), "HullDark", yaw=math.radians(ryaw))
    roof.box((rg + Vector((0, 0, 10.3))).to_tuple(), (71.0, 19.0, 0.6), "HullMid", yaw=math.radians(ryaw))
    for i in range(8):
        lane = -28.0 + i * 8.0
        q = rg + ex * lane
        arch.box((q + ey * 6.0 + Vector((0, 0, 0.55))).to_tuple(), (6.0, 1.0, 1.1), "Wood", yaw=math.radians(ryaw))           # booth counter
        arch.box((q + ex * 4.0 + ey * 6.5 + Vector((0, 0, 1.2))).to_tuple(), (0.2, 3.0, 2.4), "HullMid", yaw=math.radians(ryaw))
        t = q - ey * 7.6
        arch.box((t + Vector((0, 0, 1.6))).to_tuple(), (1.8, 0.1, 2.4), "Target", yaw=math.radians(ryaw))
        for rr, mm in ((0.7, "TargetRed"), (0.45, "Target"), (0.2, "TargetRed")):
            arch.cyl((t + ey * 0.06 + Vector((0, 0, 1.9))).to_tuple(), rr, rr, 0.02, mm, seg=12, axis=tuple(ey))
        marker(M, "RangeTarget_%d" % (i + 1), t.to_tuple(), ryaw)
        lit.box((q + ey * 8.6 + Vector((0, 0, 9.0))).to_tuple(), (5.0, 0.2, 0.2), "Strip_Amber", yaw=math.radians(ryaw))
    sign_facing(X, "Academy_Range_Sign", "OPERATOR TACTICAL RANGE", (rg + ey * 9.6 + Vector((0, 0, 11.6))).to_tuple(), (rg + ey * 40).to_tuple(), size=1.3)
    marker(M, "NPC_Trainer_Operator", (rg + ey * 10.0).to_tuple(), ryaw + 180.0)
    # profession guild workshops along the ring side
    guilds = [("Salvaging", "SALVAGERS' GUILD", "HullMid"), ("Botany", "BOTANY CONSERVATORY", "MedGreen"), ("Chemistry", "CHEMISTS' HALL", "White"),
              ("FieldEngineering", "FIELD ENGINEERS' WORKSHOP", "HullWarm"), ("Cooking", "CULINARY HALL", "Wood")]
    for i, (key, title, m) in enumerate(guilds):
        a = 282.0 + i * 15.5
        c = polar(258.0, a)
        yaw = yaw_to(c, (0, 0))
        if key == "Botany":
            glass.box((c.x, c.y, 4.5), (16.0, 12.0, 9.0), "Glass", yaw=math.radians(yaw))
            arch.box((c.x, c.y, 0.2), (16.4, 12.4, 0.4), "HullDark", yaw=math.radians(yaw))
            for j in range(4):
                place("Prop_Hydroponic_Planter_0%d" % (1 + j % 2), X, (c + polar(-4.5 + j * 3.0, yaw)).to_tuple(), yaw, label="Academy_Botany_Planter_%d" % j)
        else:
            building(arch, lit, (c.x, c.y, 0.0), 16.0, 12.0, 9.0, yaw, m=m, strips="Strip_Amber", fill=0.5)
        front = c + polar(6.4, yaw + 90.0)
        sign_facing(X, "Academy_Guild_%s_Sign" % key, title, (front + Vector((0, 0, 10.6))).to_tuple(), (0, 0, 10.6), size=0.9)
        marker(M, "NPC_ProfTrainer_%s" % key, (c + polar(8.5, yaw + 90.0)).to_tuple(), yaw + 180.0)
    # the landmark: the Academy Spire (research tower) in the middle of the wing
    place("Bld_Pod_Research_01", X, polar(205.0, 300.0).to_tuple(), 120.0, fit=(2, 28.0), label="Academy_Tower", nocol=False)
    sign_facing(X, "Academy_District_Sign", "ACADEMY WING", polar(96.0, 315.0, 18.0).to_tuple(), (0, 0, 18.0), size=3.0, sub="SOLDIER - CORPSMAN - OPERATOR - GUILDS")
    for i in range(10):
        q = polar(110.0 + (i % 2) * 90.0, 278 + i * 8)
        lamp(L, "Light_O42_Academy_%d" % i, (q.x, q.y, 14.0), 14000, (1.0, 0.82, 0.62), radius=1.5)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    marker(M, "District_AcademyWing", polar(170.0, 315.0).to_tuple(), 135.0, size=8.0, display="The Academy Wing")
    marker(M, "Discovery_AcademyWing", polar(170.0, 315.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)


def residential():
    K = D["ResidentialRing"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    quadrant_shell(K, "Residential", 180.0, 270.0)
    arch, lit, glass = Part("Residential_Buildings"), Part("Residential_Lit"), Part("Residential_Glass")
    # apartment towers along two curved streets, balconies, roof gardens; a pocket park between
    n = 0
    for r in (130.0, 215.0):
        for a in range(196, 262, 13 if r < 200 else 10):
            c = polar(r + rng.uniform(-6, 6), a + rng.uniform(-2, 2))
            if math.hypot(c.x + 150, c.y + 150) < 26:
                continue                       # (the park)
            h = rng.uniform(20.0, 27.0)
            yaw = yaw_to(c, (0, 0))
            building(arch, lit, (c.x, c.y, 0.0), 16.0, 14.0, h, yaw, m=rng.choice(("HullWarm", "Hull", "White")), fill=0.55, floors=3.2,
                     strips=rng.choice(("Strip_Cyan", "Strip_Amber", "Strip_Magenta")))
            fwd = polar(1.0, yaw + 90.0)
            for z in range(4, int(h) - 2, 6):
                arch.box((c + fwd * 7.6 + Vector((0, 0, z))).to_tuple(), (10.0, 1.6, 0.25), "HullDark", yaw=math.radians(yaw))
            place("Bld_Door_Single_0%d" % (1 + n % 5), X, (c + fwd * 7.1).to_tuple(), yaw, label="Residential_Door_%02d" % n)
            n += 1
    park = Vector((-150.0, -150.0, 0.0))
    arch.sector(park.to_tuple()[:2], 0.0, 24.0, 0, 2 * math.pi, 0.0, 0.25, "Soil", m_top="Grass", seg=24, inner=False, ends=False)
    for i in range(7):
        q = park + polar(rng.uniform(5, 19), i * 51.0)
        place("Generic_Tree_0%d" % (1 + i % 4), X, (q.x, q.y, 0.25), rng.uniform(0, 360), scale=2.2, label="Residential_Park_Tree_%d" % i)
    for i in range(6):
        b = park + polar(21.0, i * 60 + 30)
        place("Prop_Bench_Seat_01", X, (b.x, b.y, 0.25), yaw_to(b, park) + 180, label="Residential_Park_Bench_%d" % i)
        marker(M, "Sit_ResidentialPark_%d" % i, (b.x, b.y, 0.73), yaw_to(b, park) + 180)
    lamp(L, "Light_O42_Residential_Park", (park.x, park.y, 16.0), 16000, (1.0, 0.82, 0.62), radius=2.0)
    for i in range(10):
        q = polar(170.0, 186 + i * 9)
        lamp(L, "Light_O42_Residential_%d" % i, (q.x, q.y, 12.0), 9000, (1.0, 0.78, 0.55), radius=1.0)
        place("Bld_Light_01", X, q.to_tuple(), 0, scale=2.0, label="Residential_LampPost_%d" % i)
    sign_facing(X, "Residential_District_Sign", "RESIDENTIAL RING", polar(96.0, 225.0, 18.0).to_tuple(), (0, 0, 18.0), size=3.0, sub="HOMES OF OUTPOST-42")
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    marker(M, "District_ResidentialRing", polar(170.0, 225.0).to_tuple(), 45.0, size=8.0, display="The Residential Ring")
    marker(M, "Discovery_ResidentialRing", polar(170.0, 225.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)
    marker(M, "NPC_Guard_Residential_1", polar(150.0, 240.0).to_tuple(), 60.0)


def civic():
    K = D["CivicQuarter"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    quadrant_shell(K, "Civic", 90.0, 180.0)
    arch, lit, glass = Part("Civic_Buildings"), Part("Civic_Lit"), Part("Civic_Glass")
    roof = Part("Civic_Roofs")
    # SECURITY HQ: the control tower inside a walled compound with a gate
    hq = polar(200.0, 150.0)
    hyaw = yaw_to(hq, (0, 0))
    place("Bld_Corp_Control_Tower_01", X, hq.to_tuple(), hyaw + 180.0, label="Civic_SecurityHQ_Tower", nocol=False)
    R = Matrix.Rotation(math.radians(hyaw), 3, "Z")
    for i, (dx, dy, yw) in enumerate(((-26, 0, 90), (26, 0, 90), (0, -28, 0))):
        place("Bld_Corp_Wall_01", X, (hq + R @ Vector((dx, dy, 0))).to_tuple(), hyaw + yw, fit=(2, 8.0), label="Civic_SecurityHQ_Wall_%d" % i, nocol=False)
    place("Bld_Corp_Wall_Gate_01", X, (hq + R @ Vector((0, 26, 0))).to_tuple(), hyaw, fit=(2, 12.0), label="Civic_SecurityHQ_Gate", nocol=False)
    place("Bld_Corp_Comms_Tower_01", X, (hq + R @ Vector((-16, -16, 0))).to_tuple(), hyaw, fit=(2, 27.0), label="Civic_SecurityHQ_Comms", nocol=False)
    sign_facing(X, "Civic_SecurityHQ_Sign", "SECURITY HQ", (hq + R @ Vector((0, 30, 0)) + Vector((0, 0, 13.5))).to_tuple(), (0, 0, 13.5), size=1.6, sub="OUTPOST-42 STATION SECURITY")
    marker(M, "NPC_Guard_Captain", (hq + R @ Vector((0, 14, 0))).to_tuple(), hyaw)
    for i in range(2):
        marker(M, "NPC_Guard_SecurityHQ_%d" % (i + 1), (hq + R @ Vector((-7 + 14 * i, 30, 0))).to_tuple(), hyaw)
    # MED BAY: a clinic, green strips, a cross, beds behind the glass front
    mb = polar(130.0, 115.0)
    myaw = yaw_to(mb, (0, 0))
    R = Matrix.Rotation(math.radians(myaw), 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    arch.box((mb.x, mb.y, 5.0), (30.0, 20.0, 10.0), "MedWhite", yaw=math.radians(myaw))
    roof.box((mb.x, mb.y, 10.3), (30.6, 20.6, 0.6), "MedGreen", yaw=math.radians(myaw))
    glass.box((mb + fwd * 10.1 + Vector((0, 0, 2.6))).to_tuple(), (16.0, 0.1, 4.2), "Glass", yaw=math.radians(myaw))
    lit.box((mb + fwd * 10.05 + Vector((0, 0, 2.6))).to_tuple(), (15.0, 0.05, 3.8), "Window_Cool", yaw=math.radians(myaw))
    lit.box((mb + fwd * 10.12 + Vector((0, 0, 7.6))).to_tuple(), (3.6, 0.1, 1.0), "MedGreen", yaw=math.radians(myaw))
    lit.box((mb + fwd * 10.12 + Vector((0, 0, 7.6))).to_tuple(), (1.0, 0.1, 3.6), "MedGreen", yaw=math.radians(myaw))
    place("Bld_Door_Double_05", X, (mb + fwd * 10.3).to_tuple(), myaw, label="Civic_MedBay_Door")
    sign_facing(X, "Civic_MedBay_Sign", "MED BAY", (mb + fwd * 10.4 + Vector((0, 0, 11.4))).to_tuple(), (mb + fwd * 40).to_tuple(), size=1.5)
    marker(M, "NPC_Medic", (mb + fwd * 13.0).to_tuple(), myaw + 180.0)
    marker(M, "Spawn_Graveyard", (mb + fwd * 18.0).to_tuple(), myaw + 180.0)
    # EMBASSY HALL: a colonnaded hall, the factions' banners (reserved for the alien embassies to come)
    eh = polar(215.0, 112.0)
    eyaw = yaw_to(eh, (0, 0))
    R = Matrix.Rotation(math.radians(eyaw), 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    rt = R @ Vector((1, 0, 0))
    arch.box((eh.x, eh.y, 8.0), (50.0, 30.0, 16.0), "White", yaw=math.radians(eyaw))
    roof.box((eh.x, eh.y, 16.4), (54.0, 34.0, 0.8), "Gold", yaw=math.radians(eyaw))
    arch.box((eh + fwd * 19.0 + Vector((0, 0, 0.4))).to_tuple(), (52.0, 8.0, 0.8), "Floor", yaw=math.radians(eyaw))
    arch.box((eh + fwd * 19.0 + Vector((0, 0, 15.6))).to_tuple(), (52.0, 8.0, 1.2), "White", yaw=math.radians(eyaw))
    for i in range(8):
        q = eh + fwd * 21.5 + rt * (-21.0 + i * 6.0)
        arch.cyl((q.x, q.y, 0.8), 1.0, 0.85, 14.2, "White", seg=10)
        arch.cyl((q.x, q.y, 14.2), 1.3, 1.3, 0.8, "Gold", seg=10)
    for i, cm in enumerate(("Cloth_Blue", "Cloth_Red", "Cloth_Kessler", "Cloth_Blue", "Cloth_Red")):
        q = eh + fwd * 15.2 + rt * (-16.0 + i * 8.0)
        arch.box((q + Vector((0, 0, 9.0))).to_tuple(), (2.6, 0.1, 8.0), cm, yaw=math.radians(eyaw))
        marker(M, "Reserved_Embassy_%d" % (i + 1), (eh + fwd * 8.0 + rt * (-16.0 + i * 8.0)).to_tuple(), eyaw)
    place("Bld_Door_Double_01", X, (eh + fwd * 15.1).to_tuple(), eyaw, scale=1.4, label="Civic_Embassy_Door")
    sign_facing(X, "Civic_Embassy_Sign", "EMBASSY HALL", (eh + fwd * 23.2 + Vector((0, 0, 17.8))).to_tuple(), (eh + fwd * 60).to_tuple(), size=2.0, sub="OF THE OUTER WORLDS")
    marker(M, "NPC_Ambassador_Kessler", (eh + fwd * 18.0).to_tuple(), eyaw)
    sign_facing(X, "Civic_District_Sign", "CIVIC QUARTER", polar(96.0, 135.0, 18.0).to_tuple(), (0, 0, 18.0), size=3.0, sub="SECURITY HQ - MED BAY - EMBASSY HALL")
    for i in range(10):
        q = polar(110.0 + (i % 2) * 90.0, 98 + i * 8)
        lamp(L, "Light_O42_Civic_%d" % i, (q.x, q.y, 14.0), 14000, (1.0, 0.82, 0.62), radius=1.5)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    marker(M, "District_CivicQuarter", polar(170.0, 135.0).to_tuple(), 315.0, size=8.0, display="The Civic Quarter")
    marker(M, "Discovery_CivicQuarter", polar(170.0, 135.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)


# ====================================================================== THE OUTER MODULES
def up_poly(p, pts, m):
    """A floor polygon, turned to face up."""
    area = sum(pts[i].x * pts[(i + 1) % len(pts)].y - pts[(i + 1) % len(pts)].x * pts[i].y for i in range(len(pts)))
    p.poly(pts if area > 0 else pts[::-1], m)


def neck_floor(p, k, half, to_along, z=0.0, m="Floor"):
    """The floor from the ring's outer edge out to `to_along`, `half` wide each side (the ring's edge is curved)."""
    pts = []
    n = 12
    for i in range(n + 1):
        q = -half + 2 * half * i / n
        pts.append(sp(k, math.sqrt((R_OUT + 1.0) ** 2 - q * q), q, z))
    pts += [sp(k, to_along, half, z), sp(k, to_along, -half, z)]
    up_poly(p, pts, m)


def local_wall(p, k, a0, q0, a1, q1, z0, z1, t, m, gaps=(), lintel=None):
    wall_gaps(p, sp(k, a0, q0), sp(k, a1, q1), z0, z1, t, m, gaps=gaps, lintel=lintel)


def glass_wall(arch, glass, a, b, z0, z1, bay=6.0, transoms=(), m_frame="HullMid"):
    """A window wall a..b (xy): glass, mullions every `bay` m, transoms at the given heights."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    L = d.length
    yaw = math.atan2(d.y, d.x)
    c = (a + b) / 2
    glass.box((c.x, c.y, (z0 + z1) / 2), (L, 0.1, z1 - z0), "Glass", yaw=yaw)
    n = max(1, int(L / bay))
    for i in range(n + 1):
        q = a + d * (i / n)
        arch.box((q.x, q.y, (z0 + z1) / 2), (0.5, 0.7, z1 - z0), m_frame, yaw=yaw)
    for z in (z0,) + tuple(transoms) + (z1,):
        arch.box((c.x, c.y, z), (L, 0.8, 0.5), m_frame, yaw=yaw)


def docks():
    K = D["ArrivalDocks"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Docks_Shell"), Part("Docks_Lit"), Part("Docks_Glass"), Part("Docks_Roof")
    k = "N"
    HW, H0, H1 = 120.0, 372.0, 600.0               # the hangar: |x| < 120, y 372..600, 56 m high
    # customs hall (the neck): |x| < 44, from the ring to y 372, 18 m high
    neck_floor(arch, k, MODULE_HALF[k], H0, m="Floor")
    for s in (-1, 1):
        wall_seg(arch, (s * 44.5, 316.0), (s * 44.5, H0), 0.0, 18.0, 1.0, "Hull")
        glass_wall(arch, glass, (s * 45.2, 326.0), (s * 45.2, 366.0), 4.0, 14.0, bay=5.0, transoms=(9.0,))
    roof.slab(-45.0, 316.0, 45.0, H0, 18.0, 19.0, "HullMid")
    for i in range(6):
        lit.box((0, 322.0 + i * 9.0, 17.8), (60.0, 0.4, 0.2), "Strip_Cyan")
    for i, x in enumerate((-27.0, -9.0, 9.0, 27.0)):
        place("Bld_Portal_01", X, (x, 344.0, 0.0), 0.0, label="Docks_Customs_Scanner_%d" % (i + 1), nocol=False)
        marker(M, "NPC_CustomsOfficer_%d" % (i + 1), (x + 5.0, 350.0, 0.0), 180.0)
    for x in (-36.0, -18.0, 0.0, 18.0, 36.0):
        place("Bld_Platform_Barrier_Long_01", X, (x, 336.0, 0.0), 90.0, label="Docks_Customs_Barrier_%d" % int(x + 50))
    sign(X, "Docks_Customs_Sign", "CUSTOMS", (0.0, 330.0, 12.0), 180.0, size=2.2, sub="ARRIVALS - PLEASE PRESENT YOUR PAPERS", m="SignCyan")
    # the hangar
    floor_tiles(arch, -HW, H0, HW, H1, 0.0, "FloorDark", tile=12.0, m_alt="HullMid")
    for x in range(-108, 109, 24):              # painted lane lines
        lit.box((x, (H0 + H1) / 2, 0.02), (0.4, H1 - H0 - 20, 0.02), "Hazard")
    for s in (-1, 1):
        wall_seg(arch, (s * (HW + 0.5), H0), (s * (HW + 0.5), H1), 0.0, 56.0, 1.0, "Hull")
        glass_wall(arch, glass, (s * (HW + 1.2), H0 + 14.0), (s * (HW + 1.2), H1 - 14.0), 22.0, 50.0, bay=10.0, transoms=(36.0,))
        wall_seg(arch, (s * 44.0, H0), (s * HW, H0), 0.0, 56.0, 1.0, "Hull")
    wall_seg(arch, (-44.0, H0), (44.0, H0), 18.0, 56.0, 1.0, "Hull")
    # the north wall: a window wall onto the docking cradles, the hangar mouth (a cyan force field) in the middle
    glass_wall(arch, glass, (-HW, H1 + 0.5), (-42.0, H1 + 0.5), 0.0, 54.0, bay=9.75, transoms=(18.0, 36.0))
    glass_wall(arch, glass, (42.0, H1 + 0.5), (HW, H1 + 0.5), 0.0, 54.0, bay=9.75, transoms=(18.0, 36.0))
    glass_wall(arch, glass, (-42.0, H1 + 0.5), (42.0, H1 + 0.5), 32.0, 54.0, bay=8.4, transoms=(43.0,))
    arch.box((0.0, H1 + 0.5, 31.0), (86.0, 3.0, 2.0), "HullDark")
    for s in (-1, 1):
        arch.box((s * 42.0, H1 + 0.5, 15.5), (3.0, 3.0, 31.0), "HullDark")
        for z in range(2, 30, 4):
            lit.box((s * 40.4, H1 + 0.5, z), (0.2, 3.1, 1.2), "Light_Red" if s > 0 else "Light_Green")
    field = Part("Docks_ForceField")
    field.box((0.0, H1 + 0.6, 15.0), (82.0, 0.1, 30.0), "Hologram")
    field.finish(A, nocol=True).visible_shadow = False
    arch.box((0.0, H1 + 0.5, 55.0), (2 * HW + 2, 1.0, 2.0), "HullDark")
    # roof: hull with skylight strips; gantries and a crane under it
    for i in range(8):
        y0 = H0 + i * (H1 - H0) / 8
        y1 = y0 + (H1 - H0) / 8
        if i % 2:
            glass.box((0.0, (y0 + y1) / 2, 56.4), (2 * HW, y1 - y0, 0.1), "GlassDome")
        else:
            roof.slab(-HW - 1, y0, HW + 1, y1, 56.0, 57.0, "HullMid")
        arch.box((0.0, y0, 54.5), (2 * HW, 1.6, 3.0), "HullDark")
    arch.box((0.0, 430.0, 46.0), (2 * HW, 3.0, 3.0), "Hazard")
    arch.box((30.0, 430.0, 43.0), (6.0, 6.0, 3.0), "HullMid")
    arch.beam((30.0, 430.0, 41.5), (30.0, 430.0, 20.0), 0.15, "Rail")
    # the landing pad and the Ashfall shuttle on it
    pad = Vector((0.0, 480.0, 0.0))
    arch.cyl(pad.to_tuple(), 26.0, 26.0, 0.4, "HullDark", seg=24)
    arch.sector(pad.to_tuple()[:2], 21.5, 23.0, 0, 2 * math.pi, 0.4, 0.43, "Hazard", seg=24, inner=False, outer=False, ends=False, bottom=False)
    for i in range(24):
        lit.box((pad + polar(24.6, i * 15, 0.5)).to_tuple(), (0.6, 0.6, 0.15), "Strip_Cyan")
    t = text_mesh("42", 9.0, X, "Docks_Pad_Number", (pad.x, pad.y - 10.0, 0.45), yaw=0.0, m="Hazard", extrude=0.02, rot_x=0.0)
    marker(M, "Spawn_Arrival", (0.0, 452.0, 0.4), 180.0, size=2.0)
    marker(M, "ShuttlePad_Ashfall", (pad.x, pad.y, 0.4), 180.0, size=4.0)
    # the ceremony stage (east side): a raised stage, a podium, Kessler banners, benches for the crowd
    st = Vector((96.0, 445.0, 0.0))
    arch.box((st.x, st.y, 0.8), (30.0, 46.0, 1.6), "Wood")
    arch.box((st.x - 15.2, st.y, 0.8), (0.4, 46.4, 1.7), "Gold")
    stairs(arch, (st.x - 19.0, st.y, 0.0), (1, 0, 0), 16.0, 1.6, 3.6, "Floor", steps=5)
    arch.box((st.x + 4.0, st.y, 2.4), (1.6, 2.4, 1.6), "Bronze")                               # the podium
    lit.box((st.x + 3.15, st.y, 3.0), (0.1, 1.8, 0.2), "Strip_Amber")
    arch.box((st.x + 14.6, st.y, 14.0), (0.6, 46.0, 28.0), "HullDark")                          # the backdrop
    for i, cm in enumerate(("Cloth_Kessler", "Cloth_Blue", "Cloth_Kessler", "Cloth_Blue", "Cloth_Kessler")):
        arch.box((st.x + 14.2, st.y - 18.0 + i * 9.0, 15.0), (0.12, 4.0, 18.0), cm)
    sign(X, "Docks_Ceremony_Sign", "IN HONOR OF ASHFALL", (st.x + 13.9, st.y, 26.0), 270.0, size=2.4, sub="OUTPOST-42 THANKS ITS DEFENDERS")
    marker(M, "NPC_CeremonySpeaker", (st.x + 5.6, st.y, 1.6), 90.0)
    marker(M, "Ceremony_HonoreeSpot", (st.x - 4.0, st.y, 1.6), 270.0)
    for row in range(5):
        for j in range(6):
            b = (st.x - 32.0 - row * 3.0, st.y - 16.0 + j * 6.4, 0.0)
            place("Prop_Bench_Seat_01", X, b, 90.0, label="Docks_Ceremony_Bench_%d_%d" % (row, j))
            marker(M, "Sit_Ceremony_%d_%d" % (row, j), (b[0], b[1], 0.48), 270.0)
    # the ship terminal (west side): gate desks, the departure board, seating, a gangway to a docked ship outside
    tx = -98.0
    arch.box((tx, 460.0, 0.03), (40.0, 90.0, 0.06), "CarpetBlue")
    place("Prop_Billboard_Large_01", X, (-HW + 1.5, 460.0, 6.0), 270.0, scale=0.9, label="Docks_Terminal_DepartureBoard")
    for i in range(3):
        y = 425.0 + i * 35.0
        arch.box((tx + 6.0, y, 0.55), (2.0, 8.0, 1.1), "Wood")
        lit.box((tx + 6.0, y, 1.12), (2.0, 8.0, 0.05), "Strip_Cyan")
        sign(X, "Docks_Terminal_Gate_%d_Sign" % (i + 1), "GATE %d" % (i + 1), (tx + 4.0, y, 5.5), 270.0, size=1.2, m="SignCyan", posts=3.0)
        marker(M, "Reserved_ShipTerminal_Gate_%d" % (i + 1), (tx + 8.0, y, 0.0), 90.0)
        for r in range(2):
            for j in range(4):
                b = (tx - 6.0 - r * 4.0, y - 6.0 + j * 4.0, 0.0)
                place("Prop_Sofa_01", X, b, 90.0, label="Docks_Terminal_Seat_%d_%d_%d" % (i, r, j))
                marker(M, "Sit_Terminal_%d_%d_%d" % (i, r, j), (b[0], b[1], 0.45), 90.0)
    marker(M, "NPC_ShipTerminalAttendant", (tx + 7.5, 460.0, 0.0), 90.0)
    sign(X, "Docks_Terminal_Sign", "SHIP TERMINAL", (tx, 508.0, 14.0), 0.0, size=2.4, sub="DEPARTURES TO OTHER WORLDS", m="SignCyan")
    wall_seg(arch, (-HW - 1.5, 486.0), (-150.0, 486.0), 0.0, 6.0, 0.4, "HullMid")              # the gangway tube
    wall_seg(arch, (-HW - 1.5, 494.0), (-150.0, 494.0), 0.0, 6.0, 0.4, "HullMid")
    glass.box((-136.0, 490.0, 6.2), (30.0, 8.4, 0.2), "Glass")
    arch.box((-136.0, 490.0, -0.2), (30.0, 8.4, 0.4), "HullDark")
    place("Veh_DropShip_01", X, (-172.0, 490.0, -6.0), 90.0, scale=1.3, label="Docks_Terminal_DockedShip")
    # cargo: crates, loaders, hover craft parked by the walls
    for i in range(14):
        q = (rng.uniform(-110, -60) if i % 2 else rng.uniform(55, 110), rng.uniform(380, 410) if i < 7 else rng.uniform(560, 590), 0.0)
        place("Prop_Crate_%02d" % (1 + i % 15), X, q, rng.choice((0, 90)), scale=1.4, label="Docks_Cargo_%02d" % i)
    for i, q in enumerate(((60.0, 560.0), (-60.0, 560.0), (100.0, 390.0))):
        place("Veh_HoverCraft_01", X, (q[0], q[1], 0.0), rng.uniform(0, 360), label="Docks_Hovercraft_%d" % i)
    # outside: the docking cradles and ships beyond the window wall (the exterior's docking arms)
    out = Part("Docks_Cradles")
    for i, x in enumerate((-160.0, -60.0, 60.0, 160.0)):
        out.box((x, 690.0, -20.0), (40.0, 30.0, 18.0), "HullMid")
        out.box((x, 690.0, -10.4), (36.0, 26.0, 1.0), "HullDark")
        out.beam((x, 620.0, -30.0), (x, 690.0, -30.0), 4.0, "HullDark")
        lit.box((x - 18.0, 676.0, -10.0), (1.2, 1.2, 1.2), "Light_Red")
        lit.box((x + 18.0, 676.0, -10.0), (1.2, 1.2, 1.2), "Light_Green")
    out.beam((-200.0, 620.0, -30.0), (200.0, 620.0, -30.0), 6.0, "HullDark")
    out.finish(A, nocol=True)
    place("Veh_DropShip_01", X, (-160.0, 690.0, -9.9), 180.0, scale=1.5, label="Docks_Cradle_Ship_1")
    place("Ship_Block_02", X, (160.0, 690.0, -9.9), 0.0, scale=1.2, label="Docks_Cradle_Ship_2")
    for i in range(6):
        lamp(L, "Light_O42_Docks_Hangar_%d" % i, ((i % 3 - 1) * 70.0, 420.0 + (i // 3) * 120.0, 48.0), 120000, (1.0, 0.9, 0.78), radius=4.0)
    lamp(L, "Light_O42_Docks_Customs", (0.0, 344.0, 15.0), 25000, (0.85, 0.95, 1.0), radius=2.0)
    lamp(L, "Light_O42_Docks_Stage", (st.x - 6.0, st.y, 12.0), 30000, AMBER, radius=2.0)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    sign(X, "Docks_District_Sign", "ARRIVAL DOCKS", (0.0, 371.0, 30.0), 180.0, size=4.0, sub="WELCOME TO OUTPOST-42")
    marker(M, "District_ArrivalDocks", (0.0, 470.0, 0.0), 180.0, size=8.0, display="The Arrival Docks")
    marker(M, "Discovery_ArrivalDocks", (0.0, 470.0, 0.0), 0.0, kind="SPHERE", size=3.0, radius=90.0)
    for i, q in enumerate(((-40.0, 378.0), (40.0, 378.0), (-30.0, 322.0), (30.0, 322.0))):
        marker(M, "NPC_Guard_Docks_%d" % (i + 1), (q[0], q[1], 0.0), 180.0)


def spire():
    K = D["KesslerSpire"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Spire_Shell"), Part("Spire_Lit"), Part("Spire_Glass"), Part("Spire_Roof")
    k = "E"
    TX = 430.0                                     # the tower's axis (x)
    # the forecourt (open to the public) up to the sealed gate at x 352; the sanctum behind it
    neck_floor(arch, k, MODULE_HALF[k], 352.0, m="FloorDark")
    floor_tiles(arch, 352.0, -70.0, 510.0, 70.0, 0.0, "FloorDark", tile=10.0, m_alt="Floor")
    for i in range(16):
        a = i * 22.5
        arch.box((polar(36.0, a, 0.03, (TX, 0.0))).to_tuple(), (40.0, 0.6, 0.06), "Gold", yaw=math.radians(a))
    for s in (-1, 1):
        wall_seg(arch, (318.0, s * 30.5), (352.0, s * 30.5), 0.0, 14.0, 1.0, "HullDark")
        wall_seg(arch, (352.0, s * 70.5), (510.0, s * 70.5), 0.0, 14.0, 1.0, "HullDark")
        place("Bld_Corp_Wall_01", X, (352.0, s * 22.0, 0.0), 90.0, fit=(2, 14.0), label="Spire_GateWall_%d" % ((s + 1) // 2), nocol=False)
        place("Bld_Corp_Wall_01", X, (352.0, s * 52.0, 0.0), 90.0, fit=(2, 14.0), label="Spire_SanctumWall_%d" % ((s + 1) // 2), nocol=False)
        lit.box((351.0, s * 11.0, 14.6), (0.4, 0.4, 0.4), "Light_Red")
        marker(M, "NPC_Guard_Spire_%d" % ((s + 1) // 2 + 1), (346.0, s * 9.0, 0.0), 270.0)
        marker(M, "NPC_Guard_Spire_%d" % ((s + 1) // 2 + 3), (334.0, s * 24.0, 0.0), 270.0 + s * 30.0)
    wall_seg(arch, (510.5, -70.0), (510.5, 70.0), 0.0, 14.0, 1.0, "HullDark")
    place("Bld_Corp_Wall_Gate_01", X, (352.0, 0.0, 0.0), 90.0, fit=(2, 16.0), label="Spire_SealedGate", nocol=False)
    marker(M, "Spire_SealedGate", (350.0, 0.0, 0.0), 270.0, sealed=True)
    sign(X, "Spire_Gate_Sign", "KESSLER DEEPWORKS", (347.0, 0.0, 18.5), 270.0, size=2.2, sub="AUTHORIZED PERSONNEL ONLY", m="Sign")
    # the tower: a podium, an octagonal shaft tapering up, bronze rings, cyan strips, the crown and its dome, a needle
    arch.cyl((TX, 0.0, 0.0), 28.0, 26.0, 6.0, "Hull", seg=16)
    arch.cyl((TX, 0.0, 5.8), 26.5, 26.5, 0.5, "Bronze", seg=16)
    segs = [(6.0, 40.0, 16.0, 14.5), (40.0, 75.0, 14.5, 12.5), (75.0, 108.0, 12.5, 10.5)]
    for z0, z1, r0, r1 in segs:
        arch.cyl((TX, 0.0, z0), r0, r1, z1 - z0, "HullWarm", seg=8)
        arch.cyl((TX, 0.0, z1 - 0.6), r1 + 1.6, r1 + 1.6, 1.2, "Bronze", seg=8)
        for i in range(8):
            a = 22.5 + i * 45
            for z in range(int(z0) + 3, int(z1) - 2, 4):
                f = (z - z0) / (z1 - z0)
                rr = r0 + (r1 - r0) * f
                if rng.random() < 0.75:
                    lit.box(polar(rr * math.cos(math.pi / 8) + 0.05, a, z, (TX, 0.0)).to_tuple(), (rr * 0.55, 0.1, 1.3), "Window_Warm", yaw=math.radians(a + 90))
            lit.beam(polar(r0 + 0.1, i * 45, z0 + 1.0, (TX, 0.0)), polar(r1 + 0.1, i * 45, z1 - 1.5, (TX, 0.0)), 0.3, "Strip_Cyan" if i % 4 else "Strip_Magenta")
    arch.cyl((TX, 0.0, 108.0), 18.0, 20.0, 12.0, "HullDark", seg=16)                              # the crown
    for i in range(16):
        lit.box(polar(19.2, i * 22.5 + 11.25, 114.0, (TX, 0.0)).to_tuple(), (5.0, 0.1, 2.0), "Window_Warm", yaw=math.radians(i * 22.5 + 11.25 + 90))
    glass.ball((TX, 0.0, 120.0), 17.0, "GlassDome", subd=2, squash=0.8)
    lit.sector((TX, 0.0), 17.0, 17.6, 0, 2 * math.pi, 124.0, 124.6, "Strip_Cyan", seg=24)
    arch.cyl((TX, 0.0, 132.0), 3.2, 0.4, 70.0, "HullDark", seg=6)
    for z in (146.0, 162.0, 178.0):
        arch.cyl((TX, 0.0, z), 5.0 - (z - 146) * 0.08, 5.0 - (z - 146) * 0.08, 1.0, "Bronze", seg=8)
    lit.box((TX, 0.0, 202.5), (1.4, 1.4, 1.4), "Light_Red")
    for i in range(4):
        a = 45 + i * 90
        base = polar(14.0, a, 120.0, (TX, 0.0))
        arch.beam(base, base + polar(5.0, a, 30.0 + 8 * (i % 2)) - polar(0.0, 0.0), 0.6, "HullDark")
    # the module's pressure dome round the tower (glass on bronze ribs), the tower through its collar
    RD = 82.0
    for i in range(24):
        for j in range(5):
            def q(ii, jj):
                ph = math.radians(80.0 * jj / 5)
                a = 2 * math.pi * ii / 24
                return Vector((TX + RD * math.cos(ph) * math.cos(a), RD * math.cos(ph) * math.sin(a), RD * 1.15 * math.sin(ph)))
            if q(i, j).x < 330.0 and q(i + 1, j).x < 330.0:
                continue
            glass.poly([q(i, j), q(i + 1, j), q(i + 1, j + 1), q(i, j + 1)], "GlassDome")
            arch.beam(q(i, j), q(i, j + 1), 0.6, "Bronze")
    lamp(L, "Light_O42_Spire_Forecourt", (335.0, 0.0, 12.0), 20000, (1.0, 0.85, 0.65), radius=2.0)
    for i in range(4):
        lamp(L, "Light_O42_Spire_Up_%d" % i, polar(32.0, 45 + i * 90, 2.0, (TX, 0.0)).to_tuple(), 60000, (0.75, 0.9, 1.0), radius=1.0,
             kind="SPOT", rot=(math.radians(15), 0, math.radians(45 + i * 90 + 90)))
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True, roof=True)
    sign_facing(X, "Spire_District_Sign", "THE KESSLER SPIRE", (322.0, 26.0, 9.0), (300.0, 0.0, 9.0), size=1.4, posts=6.0)
    marker(M, "District_KesslerSpire", (335.0, 0.0, 0.0), 270.0, size=8.0, display="The Kessler Spire")
    marker(M, "Discovery_KesslerSpire", (334.0, 0.0, 0.0), 0.0, kind="SPHERE", size=3.0, radius=26.0)
    marker(M, "NPC_Kessler_Receptionist", (342.0, -14.0, 0.0), 270.0)


def leisure():
    K = D["LeisureDeck"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Leisure_Shell"), Part("Leisure_Lit"), Part("Leisure_Glass"), Part("Leisure_Roof")
    k = "S"
    HW, Y0, YC = 130.0, -340.0, -470.0             # the hall: |x| < 130, y -340..-470; the lounge: a half-disc beyond
    SEC1 = (114.0, -356.0, 124.0, -346.0)          # the Event Horizon's back-room hatch (Secret_1)
    neck_floor(arch, k, MODULE_HALF[k], -Y0, m="Floor")
    floor_tiles(arch, -HW, YC, HW, Y0, 0.0, "Floor", holes=[SEC1], tile=10.0)
    arch.sector((0.0, YC), 0.0, HW, math.pi, 2 * math.pi, -1.0, 0.0, "FloorDark", m_top="Floor", seg=36, inner=False, ends=False)
    for s in (-1, 1):
        wall_seg(arch, (s * 52.5, -316.0), (s * 52.5, Y0), 0.0, 30.0, 1.0, "HullWarm")
        wall_seg(arch, (s * 52.0, Y0 - 0.5), (s * HW, Y0 - 0.5), 0.0, 30.0, 1.0, "HullWarm")
        wall_seg(arch, (s * (HW + 0.5), Y0), (s * (HW + 0.5), YC), 0.0, 30.0, 1.0, "HullWarm")
        glass_wall(arch, glass, (s * (HW + 1.2), Y0 - 70.0), (s * (HW + 1.2), YC + 4.0), 12.0, 27.0, bay=7.0)
    # THE OBSERVATION LOUNGE: a half-ring of floor-to-ceiling glass onto the planet, tiered terraces facing it
    for i in range(45):
        a0, a1 = 180.0 + i * 4.0, 180.0 + (i + 1) * 4.0
        glass.sector((0.0, YC), HW + 0.3, HW + 0.4, math.radians(a0), math.radians(a1), 0.0, 32.0, "Glass", seg=1, top=False, bottom=False, ends=False)
        arch.box(polar(HW + 0.6, a0, 16.0, (0.0, YC)).to_tuple(), (0.45, 0.6, 32.0), "HullMid", yaw=math.radians(a0 + 90))
    arch.sector((0.0, YC), HW, HW + 1.2, math.pi, 2 * math.pi, 31.5, 33.0, "HullDark", seg=45)
    for r, z in ((62.0, 1.2), (78.0, 0.6)):
        arch.sector((0.0, YC), r, r + 16.0, math.radians(200), math.radians(340), 0.0, z, "HullMid", m_top="CarpetBlue", seg=20)
    for i in range(14):
        a = 205.0 + i * 10.0
        for r, z in ((88.0, 0.6), (72.0, 1.2), (104.0, 0.0)):
            b = polar(r, a, z, (0.0, YC))
            place("Prop_Sofa_01", X, b.to_tuple(), a + 90.0 + 180.0, label="Leisure_Lounge_Sofa_%d_%d" % (i, int(r)))
            marker(M, "Sit_Lounge_%02d_%d" % (i, int(r)), (b.x, b.y, z + 0.45), a - 90.0 + 180.0)
        if i % 3 == 1:
            place("Prop_Table_Small_01", X, polar(96.0, a + 5.0, 0.0, (0.0, YC)).to_tuple(), a, label="Leisure_Lounge_Table_%d" % i)
    for i, a in enumerate((230.0, 270.0, 310.0)):                                       # telescopes at the glass
        q = polar(HW - 6.0, a, 0.0, (0.0, YC))
        arch.cyl(q.to_tuple(), 0.15, 0.15, 1.4, "Bronze", seg=6)
        arch.cyl((q + Vector((0, 0, 1.4))).to_tuple(), 0.22, 0.18, 1.6, "HullDark", seg=8, axis=tuple(polar(1.0, a, 0.5)))
        marker(M, "Telescope_%d" % (i + 1), q.to_tuple(), a - 90.0)
    sign(X, "Leisure_Lounge_Sign", "OBSERVATION LOUNGE", (0.0, YC + 36.0, 16.0), 180.0, size=2.0, m="SignCyan")
    marker(M, "View_ObservationLounge", (0.0, YC - 90.0, 1.7), 180.0, size=2.0)
    marker(M, "Discovery_ObservationLounge", (0.0, YC - 70.0, 0.0), 0.0, kind="SPHERE", size=3.0, radius=60.0)
    # THE ARBORETUM: a grassy island with trees, a pond for fishing, benches, paths
    pk = Vector((0.0, -405.0, 0.0))
    arch.sector(pk.to_tuple()[:2], 0.0, 46.0, 0, 2 * math.pi, 0.0, 0.4, "Soil", m_top="Grass", seg=36, inner=False, ends=False)
    for a in (0.0, 90.0):
        arch.box((pk + Vector((0, 0, 0.42))).to_tuple(), (92.0, 4.0, 0.04), "Floor", yaw=math.radians(a))
    pond = pk + Vector((16.0, -12.0, 0.0))
    arch.sector(pond.to_tuple()[:2], 12.5, 14.0, 0, 2 * math.pi, 0.0, 0.7, "HullWarm", seg=24)
    arch.sector(pond.to_tuple()[:2], 0.0, 12.5, 0, 2 * math.pi, 0.0, 0.5, "Water", seg=24, inner=False, ends=False, outer=False, bottom=False)
    for i in range(4):
        q = pond + polar(14.6, i * 90 + 45)
        marker(M, "Fishing_Spot_%d" % (i + 1), (q.x, q.y, 0.7), yaw_to(q, pond), pool="arboretum_pond")
    trees = ["Generic_Tree_01", "Generic_Tree_02", "Generic_Tree_03", "Generic_Tree_04", "Env_Plant_Palm_01", "Env_Plant_Palm_02",
             "Env_Plant_Large_Spiral_Preset_01", "Env_Plant_Tall_01", "Env_Plant_Flower_Large_01"]
    for i in range(26):
        q = pk + polar(rng.uniform(8.0, 43.0), rng.uniform(0, 360))
        if (q - pond).length < 17.0 or abs(q.x - pk.x) < 3.5 or abs(q.y - pk.y) < 3.5:
            continue
        nm = trees[i % len(trees)]
        place(nm, X, (q.x, q.y, 0.4), rng.uniform(0, 360), scale=2.6 if "Generic" in nm else 1.2, label="Leisure_Arboretum_%s_%02d" % (nm.split("_")[-2], i))
    for i in range(10):
        a = i * 36.0 + 18.0
        b = pk + polar(30.0, a)
        if (b - pond).length < 17.0:
            continue
        place("Prop_Bench_Seat_01", X, (b.x, b.y, 0.4), yaw_to(b, pk) + 180.0, label="Leisure_Arboretum_Bench_%d" % i)
        marker(M, "Sit_Arboretum_%d" % i, (b.x, b.y, 0.88), yaw_to(b, pk) + 180.0)
    for i in range(6):
        place("Prop_Hydroponic_Planter_02", X, (pk + polar(46.5, i * 60.0)).to_tuple(), i * 60.0 + 90, label="Leisure_Arboretum_Planter_%d" % i)
    sign(X, "Leisure_Arboretum_Sign", "THE ARBORETUM", (0.0, -357.0, 6.0), 180.0, size=1.4, posts=4.0)
    marker(M, "Discovery_Arboretum", pk.to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=46.0)
    # THE EVENT HORIZON (east): the bar, its stage, booths, a back room
    ex0, ex1, ey0, ey1 = 72.0, 128.0, -410.0, -344.0
    wall_gaps(arch, (ex0, ey0), (ex0, ey1), 0.0, 10.0, 0.6, "HullDark", gaps=[(28.0, 38.0)], lintel=4.5)
    wall_seg(arch, (ex0, ey0), (ex1, ey0), 0.0, 10.0, 0.6, "HullDark")
    wall_seg(arch, (ex0, ey1), (ex1, ey1), 0.0, 10.0, 0.6, "HullDark")
    wall_gaps(arch, (110.0, ey1), (110.0, -358.0), 0.0, 10.0, 0.4, "HullDark", gaps=[(5.0, 8.0)], lintel=3.0)     # the back room
    wall_seg(arch, (110.0, -358.0), (ex1, -358.0), 0.0, 10.0, 0.4, "HullDark")
    roof.slab(ex0, ey0, ex1 + 1.0, ey1, 10.0, 10.6, "HullDark")
    arch.box(((ex0 + ex1) / 2, (ey0 + ey1) / 2, 0.02), (ex1 - ex0, ey1 - ey0, 0.04), "Carpet")
    arch.box((122.0, -385.0, 0.6), (2.0, 30.0, 1.2), "Wood")                         # the bar
    arch.box((121.8, -385.0, 1.25), (2.6, 30.4, 0.12), "Gold")
    lit.box((122.9, -385.0, 0.4), (0.05, 30.0, 0.1), "Strip_Magenta")
    arch.box((127.4, -385.0, 2.5), (1.0, 30.0, 5.0), "Wood")                         # the back shelf
    for i in range(40):
        lit.box((126.8, -399.0 + i * 0.7, 1.6 + (i % 3) * 1.1), (0.15, 0.15, 0.35), rng.choice(("Strip_Amber", "Strip_Cyan", "Window_Warm", "Strip_Magenta")))
    for i in range(10):
        q = (119.0, -398.0 + i * 2.9, 0.0)
        place("Prop_Chair_0%d" % (1 + i % 2), X, q, 270.0, scale=0.9, label="Leisure_Bar_Stool_%d" % i)
        marker(M, "Sit_EventHorizon_Bar_%d" % i, (q[0], q[1], 0.75), 90.0)
    marker(M, "NPC_Bartender", (125.0, -385.0, 0.0), 270.0)
    stg = (88.0, -402.0)
    arch.box((stg[0], stg[1], 0.45), (22.0, 10.0, 0.9), "HullDark")
    arch.box((stg[0], stg[1] - 4.8, 4.0), (22.0, 0.4, 8.0), "Cloth_Red")
    lit.box((stg[0], stg[1] + 4.9, 0.85), (22.0, 0.1, 0.1), "Strip_Cyan")
    arch.cyl((stg[0], stg[1] + 1.0, 0.9), 0.04, 0.04, 1.6, "Rail", seg=6)
    marker(M, "Stage_EventHorizon", (stg[0], stg[1] + 1.0, 0.9), 0.0)
    marker(M, "NPC_Kassius_EventHorizon", (stg[0] - 3.0, stg[1], 0.9), 0.0, reserved=True)
    for i in range(5):
        q = Vector((80.0 + (i % 2) * 14.0, -380.0 + (i // 2) * 12.0, 0.0))
        place("Prop_Table_Medium_01", X, q.to_tuple(), 0.0, label="Leisure_Bar_Table_%d" % i)
        for s in (-1, 1):
            b = q + Vector((0, s * 1.4, 0))
            place("Prop_Sofa_01", X, b.to_tuple(), 0.0 if s < 0 else 180.0, label="Leisure_Bar_Booth_%d_%d" % (i, s))
            marker(M, "Sit_EventHorizon_Booth_%d_%d" % (i, (s + 1) // 2), (b.x, b.y, 0.45), 0.0 if s < 0 else 180.0)
    sign(X, "Leisure_EventHorizon_Sign", "THE EVENT HORIZON", (ex0 - 0.6, -376.0, 7.6), 270.0, size=1.5, m="SignCyan")
    lit.box((ex0 - 0.5, -376.0, 6.3), (0.1, 16.0, 0.2), "Strip_Magenta")
    marker(M, "Secret_1", ((SEC1[0] + SEC1[2]) / 2, (SEC1[1] + SEC1[3]) / 2, 0.0), 180.0, size=1.5, leads_to="Underdecks (the Pipeway's south end)")
    arch.box(((SEC1[0] + SEC1[2]) / 2, SEC1[3] - 0.2, 0.05), (SEC1[2] - SEC1[0], 0.3, 0.1), "Hazard")
    for i in range(3):
        lamp(L, "Light_O42_EventHorizon_%d" % i, (85.0 + i * 15.0, -377.0, 8.5), 3000, (1.0, 0.45, 0.85) if i == 1 else AMBER, radius=0.6)
    # THE GAME ROOM (west): chess, holo-cards, arcade cabinets
    gx0, gx1, gy0, gy1 = -128.0, -72.0, -410.0, -344.0
    wall_gaps(arch, (gx1, gy0), (gx1, gy1), 0.0, 10.0, 0.6, "HullDark", gaps=[(28.0, 38.0)], lintel=4.5)
    wall_seg(arch, (gx0, gy0), (gx1, gy0), 0.0, 10.0, 0.6, "HullDark")
    wall_seg(arch, (gx0, gy1), (gx1, gy1), 0.0, 10.0, 0.6, "HullDark")
    roof.slab(gx0 - 1.0, gy0, gx1, gy1, 10.0, 10.6, "HullDark")
    arch.box(((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.02), (gx1 - gx0, gy1 - gy0, 0.04), "CarpetBlue")
    for i in range(6):
        q = Vector((-112.0 + (i % 3) * 12.0, -400.0 + (i // 3) * 10.0, 0.0))
        arch.cyl(q.to_tuple(), 0.25, 0.25, 0.72, "HullDark", seg=6)
        arch.box((q.x, q.y, 0.76), (1.3, 1.3, 0.08), "Wood")
        for a in range(8):
            for b in range(8):
                arch.box((q.x - 0.49 + a * 0.14, q.y - 0.49 + b * 0.14, 0.805), (0.14, 0.14, 0.01), "ChessLight" if (a + b) % 2 else "ChessDark")
        for s in (-1, 1):
            place("Prop_Chair_03", X, (q.x, q.y + s * 1.3, 0.0), 0.0 if s < 0 else 180.0, scale=0.9, label="Leisure_Chess_Chair_%d_%d" % (i, s))
            marker(M, "Sit_Chess_%d_%d" % (i + 1, (s + 1) // 2), (q.x, q.y + s * 1.3, 0.5), 0.0 if s < 0 else 180.0)
        marker(M, "Chess_Table_%d" % (i + 1), (q.x, q.y, 0.81), 0.0)
    for i in range(4):
        q = Vector((-112.0 + (i % 2) * 18.0, -370.0 + (i // 2) * 12.0, 0.0))
        arch.cyl(q.to_tuple(), 1.5, 1.5, 0.85, "Felt", seg=12)
        arch.cyl(q.to_tuple(), 1.6, 1.6, 0.8, "Wood", seg=12)
        for j in range(5):
            lit.box((q.x + math.cos(j * 1.25) * 0.8, q.y + math.sin(j * 1.25) * 0.8, 1.3 + (j % 2) * 0.12), (0.35, 0.02, 0.5), "Hologram", yaw=j * 1.25)
        for j in range(5):
            b = q + polar(2.1, j * 72.0)
            place("Prop_Chair_04", X, b.to_tuple(), yaw_to(b, q), scale=0.9, label="Leisure_Cards_Chair_%d_%d" % (i, j))
            marker(M, "Sit_HoloCards_%d_%d" % (i + 1, j), (b.x, b.y, 0.5), yaw_to(b, q))
        marker(M, "HoloCard_Table_%d" % (i + 1), (q.x, q.y, 0.85), 0.0)
    for i in range(10):
        q = Vector((-127.0, -404.0 + i * 3.2, 0.0)) if i < 6 else Vector((-120.0 + (i - 6) * 3.2, -345.5, 0.0))
        yaw = 90.0 if i < 6 else 180.0
        arch.box((q.x, q.y, 1.0), (1.0, 1.0, 2.0), "HullDark", yaw=math.radians(yaw))
        fwd = polar(1.0, yaw + 90.0)
        lit.box((q + fwd * 0.52 + Vector((0, 0, 1.35))).to_tuple(), (0.75, 0.04, 0.55), rng.choice(("Window_Cool", "Strip_Magenta", "Strip_Cyan")), yaw=math.radians(yaw))
        lit.box((q + fwd * 0.45 + Vector((0, 0, 1.92))).to_tuple(), (0.9, 0.04, 0.16), rng.choice(("Strip_Amber", "Strip_Magenta")), yaw=math.radians(yaw))
        marker(M, "Arcade_Cabinet_%d" % (i + 1), (q + fwd * 0.9).to_tuple(), yaw + 180.0)
    sign(X, "Leisure_GameRoom_Sign", "THE GAMBIT LOUNGE", (gx1 + 0.6, -376.0, 7.6), 90.0, size=1.4, sub="GAME ROOM", m="SignCyan")
    # roof: glass over the hall on bronze ribs, the lounge's half-dome of glass
    for i in range(14):
        y0 = Y0 - i * 10.0
        glass.box((0.0, y0 - 5.0, 31.0), (2 * HW, 10.0, 0.1), "GlassDome")
        arch.box((0.0, y0, 30.6), (2 * HW, 1.0, 1.2), "Bronze")
    for i in range(18):
        glass.sector((0.0, YC), 0.0, HW + 0.4, math.radians(180 + i * 10), math.radians(190 + i * 10), 32.4, 32.5, "GlassDome", seg=1, inner=False, outer=False, ends=False)
        arch.beam(polar(0.0, 0, 31.8, (0.0, YC)), polar(HW, 180 + i * 10, 31.8, (0.0, YC)), 0.7, "Bronze")
    for i in range(8):
        lamp(L, "Light_O42_Leisure_%d" % i, ((i % 4 - 1.5) * 60.0, -360.0 - (i // 4) * 80.0, 24.0), 30000, (1.0, 0.82, 0.62), radius=2.0)
    lamp(L, "Light_O42_Lounge", (0.0, YC - 40.0, 20.0), 30000, (0.8, 0.88, 1.0), radius=3.0)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    sign(X, "Leisure_District_Sign", "LEISURE DECK", (0.0, -341.0, 20.0), 180.0, size=3.2, sub="LOUNGE - ARBORETUM - THE EVENT HORIZON - GAMES")
    marker(M, "District_LeisureDeck", (0.0, -380.0, 0.0), 180.0, size=8.0, display="The Leisure Deck")
    marker(M, "Discovery_EventHorizon", (100.0, -377.0, 0.0), 0.0, kind="SPHERE", size=2.0, radius=20.0)
    marker(M, "Discovery_GambitLounge", (-100.0, -377.0, 0.0), 0.0, kind="SPHERE", size=2.0, radius=20.0)


def homestead():
    K = D["ResidentialRing"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Homestead_Shell"), Part("Homestead_Lit"), Part("Homestead_Glass"), Part("Homestead_Roof")
    k = "W"
    X0, X1, HW = -340.0, -480.0, 90.0
    SEC4 = (-352.0, 58.0, -344.0, 68.0)
    neck_floor(arch, k, MODULE_HALF[k], -X0, m="Floor")
    floor_tiles(arch, X1, -HW, X0, HW, 0.0, "Floor", holes=[SEC4], tile=10.0)
    for s in (-1, 1):
        wall_seg(arch, (-316.0, s * 34.5), (X0, s * 34.5), 0.0, 24.0, 1.0, "HullWarm")
        wall_seg(arch, (X0 + 0.5, s * 34.0), (X0 + 0.5, s * HW), 0.0, 24.0, 1.0, "HullWarm")
        wall_seg(arch, (X0, s * (HW + 0.5)), (X1, s * (HW + 0.5)), 0.0, 24.0, 1.0, "HullWarm")
    glass_wall(arch, glass, (X1 - 0.5, -HW), (X1 - 0.5, HW), 0.0, 24.0, bay=7.5, transoms=(12.0,))
    # the upper terrace (z 4) at the far end, a ramp up to it
    arch.slab(X1, -HW, -420.0, HW, 0.0, 4.0, "HullWarm")
    arch.poly([Vector((-420.0, -8.0, 4.0)), Vector((-420.0, 8.0, 4.0)), Vector((-396.0, 8.0, 0.0)), Vector((-396.0, -8.0, 0.0))][::-1], "Floor")
    for s in (-1, 1):
        railing(arch, (-420.0, s * 8.0), (-420.0, s * (HW - 2.0)), 4.0, glass=glass)
    # the plots (the Residential Ring's player housing, reserved)
    n = 0
    for (cx, z) in ((-372.0, 0.0), (-452.0, 4.0)):
        for cy in (-62.0, -32.0, 32.0, 62.0) if z == 0.0 else (-62.0, -32.0, 32.0, 62.0):
            n += 1
            arch.box((cx, cy, z + 0.03), (22.0, 24.0, 0.06), "Grass")
            for (dx, dy, w, d) in ((0, -12, 22, 0.7), (0, 12, 22, 0.7), (-11, 0, 0.7, 24)):
                arch.box((cx + dx, cy + dy, z + 0.45), (w, d, 0.9), "Grass")
            sign(X, "Homestead_Plot_%02d_Sign" % n, "PLOT %d" % n, (cx + 11.5, cy - 9.0, z + 1.6), 270.0, size=0.6, sub="RESERVED", posts=1.0)
            marker(M, "Reserved_Housing_%02d" % n, (cx, cy, z), 90.0, size=3.0)
    for i in range(6):
        b = Vector((-400.0 + (i % 3) * -10.0 - 2.0, (i // 3) * 6.0 - 3.0 + (20.0 if i % 2 else -20.0), 0.0))
        place("Prop_Bench_Seat_02", X, b.to_tuple(), 0.0, label="Homestead_Bench_%d" % i)
        marker(M, "Sit_Homestead_%d" % i, (b.x, b.y, 0.48), 0.0)
    # vault roof
    for i in range(15):
        x0 = X0 - i * 10.0
        glass.box((x0 - 5.0, 0.0, 24.4), (10.0, 2 * HW, 0.1), "GlassDome")
        arch.box((x0, 0.0, 24.0), (1.0, 2 * HW, 1.2), "Bronze")
    marker(M, "Secret_4", ((SEC4[0] + SEC4[2]) / 2, (SEC4[1] + SEC4[3]) / 2, 0.0), 180.0, size=1.5, leads_to="Underdecks (the Pipeway's west end)")
    arch.box(((SEC4[0] + SEC4[2]) / 2, SEC4[3] + 0.2, 0.05), (SEC4[2] - SEC4[0], 0.3, 0.1), "Hazard")
    for i in range(4):
        lamp(L, "Light_O42_Homestead_%d" % i, (-370.0 - i * 30.0, 0.0, 18.0), 20000, (1.0, 0.82, 0.62), radius=2.0)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True, roof=True)
    sign(X, "Homestead_District_Sign", "HOMESTEAD TERRACES", (-341.0, 0.0, 14.0), 90.0, size=2.4, sub="RESIDENTIAL RING - HOUSING (COMING SOON)")
    marker(M, "Discovery_HomesteadTerraces", (-400.0, 0.0, 0.0), 0.0, kind="SPHERE", size=3.0, radius=60.0)


# ====================================================================== THE UNDERDECKS
def tunnel(p, a, b, w, m_floor="Grime", m_wall="GrimeWall", m_ceil="Grime", z0=UD, z1=UD_TOP, walls=(True, True)):
    """A corridor a..b (xy), w wide: floor, ceiling, side walls (open ends)."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    L = d.length
    yaw = math.atan2(d.y, d.x)
    c = (a + b) / 2
    pp = Vector((-d.y, d.x, 0)).normalized()
    p.box((c.x, c.y, z0 - 0.3), (L, w, 0.6), m_floor, yaw=yaw)
    p.box((c.x, c.y, z1 + 0.3), (L, w, 0.6), m_ceil, yaw=yaw)
    for s, keep in zip((-1, 1), walls):
        if keep:
            q = c + pp * s * (w / 2 + 0.3)
            p.box((q.x, q.y, (z0 + z1) / 2), (L, 0.6, z1 - z0), m_wall, yaw=yaw)
    return yaw, pp


def pipes_along(p, a, b, w, z, n=3, mats=("Pipe", "PipeCopper", "Rust")):
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = (b - a).normalized()
    pp = Vector((-d.y, d.x, 0))
    for i in range(n):
        s = 1 if i % 2 == 0 else -1
        off = pp * s * (w / 2 - 0.4 - 0.5 * (i // 2))
        zz = z - 0.55 * (i // 2)
        r = 0.22 + 0.08 * (i % 2)
        p.cyl((a + off).to_tuple()[:2] + (zz,), r, r, (b - a).length, mats[i % len(mats)], seg=6, axis=tuple(d))


def underdecks():
    K = D["Underdecks"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, dress = Part("Underdecks_Shell"), Part("Underdecks_Lit"), Part("Underdecks_Pipes")
    ZM = (UD + UD_TOP) / 2
    # 1. the public stairwell from Horizon Walk (the south spoke's west arcade) down to the south corridor
    stairs(arch, sp("S", 128.5, -16.5, UD), -spoke_frame("S")[0], 5.6, -UD, 20.0, "Grate", steps=40, m_side="Hazard")
    for s in (-1, 1):
        q = sp("S", 118.0, -16.5 + s * 3.1, 0.0)
        arch.box((q.x, q.y, 0.55), (0.2, 20.0, 1.1), "Hazard")
    sign_facing(X, "Underdecks_Stair_Sign", "MAINTENANCE - UNDERDECKS", sp("S", 107.0, -16.5, 4.2).to_tuple(), sp("S", 90.0, -16.5, 4.2).to_tuple(), size=0.7, posts=3.0, m="Sign")
    # 2. the south corridor under Horizon Walk (x -20..4) and the Steamworks hall at its north end
    tunnel(arch, (-8.0, -90.0), (-8.0, -292.0), 24.0)
    pipes_along(dress, (-8.0, -90.0), (-8.0, -292.0), 24.0, UD_TOP - 0.7, n=4)
    arch.slab(-30.0, -90.0, 30.0, -60.0, UD - 0.6, UD, "Grate")
    arch.slab(-30.0, -90.0, 30.0, -60.0, UD_TOP, UD_TOP + 0.6, "Grime")
    for (x0, y0, x1, y1) in ((-30.6, -90.0, -30.0, -60.0), (30.0, -90.0, 30.6, -60.0), (-30.0, -60.6, 30.0, -60.0)):
        arch.slab(x0, y0, x1, y1, UD, UD_TOP, "GrimeWall")
    for (x0, x1) in ((-30.0, -20.6), (4.6, 30.0)):
        arch.slab(x0, -90.6, x1, -90.0, UD, UD_TOP, "GrimeWall")
    for i in range(5):                                                           # the Steamworks' boilers and steam
        c = (-22.0 + i * 11.0, -72.0)
        dress.cyl((c[0], c[1], UD), 2.6, 2.6, 6.0, rng.choice(("Pipe", "Rust", "PipeCopper")), seg=10)
        dress.cyl((c[0], c[1], UD + 6.0), 1.0, 0.6, UD_TOP - UD - 6.0, "Pipe", seg=8)
        lit.box((c[0], c[1] - 2.65, UD + 1.2), (1.2, 0.1, 0.6), "Strip_Amber")
        st = Part("Underdecks_Steam_%d" % i)
        st.cyl((0, 0, 0), 0.4, 1.6, 4.0, "Steam", seg=8)
        ob = st.finish(X, nocol=True)
        ob.location = (c[0] + 2.5, c[1] + 1.5, UD + 3.0)
        ob.visible_shadow = False
        marker(M, "Steam_%d" % (i + 1), (c[0] + 2.5, c[1] + 1.5, UD + 3.0), 0.0, size=1.0)
    sign(X, "Underdecks_Steamworks_Sign", "STEAMWORKS", (0.0, -60.9, UD + 6.0), 180.0, size=1.2, plate="Grime")
    marker(M, "Discovery_Steamworks", (0.0, -75.0, UD), 0.0, kind="SPHERE", size=2.0, radius=20.0)
    # 3. the Pipeway: under the ring from the west spoke (178 degrees) to the south (272)
    PW0, PW1 = 178.0, 272.0
    arch.sector((0, 0), 292.0, 318.0, math.radians(PW0), math.radians(PW1), UD - 0.6, UD, "Grime", m_top="Grate", seg=60)
    arch.sector((0, 0), 292.0, 318.0, math.radians(PW0), math.radians(PW1), UD_TOP, UD_TOP + 0.6, "Grime", seg=60)
    inner_gaps = [(266.0, 271.0), (223.5, 226.5), (209.0, 211.0)]                # corridor, market passage, secret 2
    outer_gaps = [(194.0, 195.6), (244.0, 245.6), (257.0, 258.6), (181.0, 182.4), (269.2, 270.8)]
    arc_wall(arch, (0, 0), 291.7, PW0, PW1, UD, UD_TOP, 0.6, "GrimeWall", gaps=inner_gaps)
    arc_wall(arch, (0, 0), 318.3, PW0, PW1, UD, UD_TOP, 0.6, "GrimeWall", gaps=outer_gaps)
    for a in (PW0, PW1):
        arch.box(polar(305.0, a, ZM).to_tuple(), (26.0, 0.6, UD_TOP - UD), "GrimeWall", yaw=math.radians(a))
    for i in range(int(PW0), int(PW1), 2):                                      # pipes along the Pipeway's walls
        for r, z, m in ((293.2, UD_TOP - 0.8, "Pipe"), (293.2, UD_TOP - 1.6, "PipeCopper"), (316.8, UD_TOP - 0.8, "Rust"), (316.8, UD + 1.0, "Pipe")):
            dress.beam(polar(r, i, z), polar(r, i + 2, z), 0.45 if m != "PipeCopper" else 0.3, m)
        if i % 8 == 0:
            dress.beam(polar(293.2, i, UD), polar(293.2, i, UD_TOP), 0.5, "Pipe")
            lamp(L, "Light_O42_Underdecks_Pipeway_%03d" % i, polar(305.0, i, UD_TOP - 1.0).to_tuple(), 1500, AMBER, radius=0.4)
            lit.box(polar(305.0, i, UD_TOP - 0.05).to_tuple(), (1.2, 0.4, 0.1), "Lamp", yaw=math.radians(i))
        if i % 10 == 4:
            for j in range(3):
                place("Prop_Crate_%02d" % (1 + (i + j) % 15), X, polar(315.0 - j * 1.4, i + 0.4 * j, UD).to_tuple(), rng.uniform(0, 90), grime=True, label="Underdecks_Pipeway_Crate_%03d_%d" % (i, j))
        if i % 12 == 6:
            place("Bld_Greeble_%02d" % (1 + (i // 12) % 28), X, polar(316.9, i, UD + 2.0).to_tuple(), i + 90, grime=True, label="Underdecks_Pipeway_Greeble_%03d" % i)
    for i, a in enumerate(range(186, 270, 14)):
        st = Part("Underdecks_PipewaySteam_%d" % i)
        st.cyl((0, 0, 0), 0.3, 1.2, 3.0, "Steam", seg=8)
        ob = st.finish(X, nocol=True)
        ob.location = polar(316.0, a, UD_TOP - 3.4)
        ob.visible_shadow = False
        marker(M, "Steam_Pipeway_%d" % (i + 1), polar(316.0, a, UD_TOP - 3.4).to_tuple(), 0.0)
    sign_facing(X, "Underdecks_Pipeway_Sign", "THE PIPEWAY", polar(293.0, 268.5, UD + 5.5).to_tuple(), polar(305.0, 262.0, UD + 5.5).to_tuple(), size=1.0, plate="Grime")
    marker(M, "Discovery_Pipeway", polar(305.0, 225.0, UD).to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=30.0)
    marker(M, "Elevator_Freight_Underdecks_Bottom", polar(297.5, 225.0, UD).to_tuple(), 45.0)
    # 4. smugglers' nooks off the Pipeway's outer wall, each with a cache
    for n, a in enumerate((194.8, 244.8, 257.8), 1):
        c = polar(324.0, a, 0)
        arch.box((c.x, c.y, UD - 0.3), (12.0, 8.0, 0.6), "Grime", yaw=math.radians(a))
        arch.box((c.x, c.y, UD_TOP + 0.3), (12.0, 8.0, 0.6), "Grime", yaw=math.radians(a))
        for s in (-1, 1):
            q = c + polar(4.3, a + 90 * s)
            arch.box((q.x, q.y, ZM), (12.0, 0.6, UD_TOP - UD), "GrimeWall", yaw=math.radians(a))
        q = c + polar(6.3, a)
        arch.box((q.x, q.y, ZM), (0.6, 9.2, UD_TOP - UD), "GrimeWall", yaw=math.radians(a))
        for j in range(4):
            place("Prop_Crate_%02d" % (3 + j + n), X, (c + polar(3.0, a + 60 + j * 40)).to_tuple()[:2] + (UD,), rng.uniform(0, 90), grime=True, label="Underdecks_Nook_%d_Crate_%d" % (n, j))
        lamp(L, "Light_O42_Underdecks_Nook_%d" % n, (c.x, c.y, UD_TOP - 1.0), 600, AMBER, radius=0.3)
        marker(M, "Smugglers_Nook_%d" % n, (c.x, c.y, UD), a + 180.0)
        marker(M, "Cache_%d" % n, (c + polar(4.5, a)).to_tuple()[:2] + (UD + 0.3,), a + 180.0, size=0.6, kind="CUBE")
        marker(M, "NPC_Smuggler_%d" % n, (c + polar(-2.0, a)).to_tuple()[:2] + (UD,), a + 180.0)
    # 5. the passage to the black market (225 degrees) and THE BACKWASH, the black market hall
    tunnel(arch, polar(291.4, 225.0), polar(250.0, 225.0), 10.0)
    pipes_along(dress, polar(291.4, 225.0), polar(250.0, 225.0), 10.0, UD_TOP - 0.7, n=2)
    BM = (-205.0, -205.0, -145.0, -145.0)               # x0, y0, x1, y1 (axis-aligned; the passage meets its SW corner)
    arch.slab(BM[0], BM[1], BM[2], BM[3], UD - 0.6, UD, "Grime")
    arch.slab(BM[0], BM[1], BM[2], BM[3], UD + 9.0, UD + 9.6, "Grime")
    wall_gaps(arch, (BM[0], BM[1]), (BM[2], BM[1]), UD, UD + 9.0, 0.6, "GrimeWall", gaps=[(0.0, 10.0)])
    wall_gaps(arch, (BM[0], BM[1]), (BM[0], BM[3]), UD, UD + 9.0, 0.6, "GrimeWall", gaps=[(0.0, 10.0), (36.0, 40.0)])
    wall_gaps(arch, (BM[0], BM[3]), (BM[2], BM[3]), UD, UD + 9.0, 0.6, "GrimeWall", gaps=[(44.0, 48.0)])
    wall_seg(arch, (BM[2], BM[1]), (BM[2], BM[3]), UD, UD + 9.0, 0.6, "GrimeWall")
    for i in range(8):                                    # stalls under tarps, rugs, lanterns
        c = Vector((-195.0 + (i % 4) * 14.0, -190.0 + (i // 4) * 24.0, UD))
        arch.box((c.x, c.y, UD + 0.55), (5.0, 1.8, 1.1), "Wood")
        arch.box((c.x, c.y + 1.4, UD + 0.02), (6.0, 4.0, 0.04), "Carpet")
        arch.box((c.x, c.y - 0.4, UD + 3.4), (6.0, 3.4, 0.1), rng.choice(("Cloth_Red", "Cloth_Kessler", "Cloth_Blue")))
        for s in (-1, 1):
            arch.cyl((c.x + s * 2.8, c.y - 2.0, UD), 0.08, 0.08, 3.4, "Rust", seg=5)
        lit.box((c.x, c.y - 1.0, UD + 2.8), (0.3, 0.3, 0.4), "Strip_Amber")
        place("Prop_Crate_%02d" % (1 + i), X, (c.x + 1.5, c.y - 2.4, UD), rng.uniform(0, 90), scale=0.8, grime=True, label="Underdecks_Market_Crate_%d" % i)
        marker(M, "NPC_BlackMarket_Vendor_%d" % (i + 1), (c.x, c.y - 1.6, UD), 0.0)
        lamp(L, "Light_O42_Underdecks_Market_%d" % i, (c.x, c.y - 1.0, UD + 2.6), 900, AMBER, radius=0.3)
    for i in range(6):
        place("Prop_Locker_01", X, (BM[2] - 1.0, -200.0 + i * 1.0, UD), 90.0, grime=True, label="Underdecks_Market_Locker_%d" % i)
    pipes_along(dress, (BM[0], -150.0), (BM[2], -150.0), 6.0, UD + 8.0, n=2)
    sign(X, "Underdecks_Backwash_Sign", "THE BACKWASH", (-175.0, -146.0, UD + 6.4), 180.0, size=1.6, plate="Grime", m="Strip_Amber")
    marker(M, "Discovery_TheBackwash", (-175.0, -175.0, UD), 0.0, kind="SPHERE", size=2.0, radius=30.0)
    marker(M, "NPC_BlackMarket_Boss", (-150.0, -160.0, UD), 270.0)
    # 6. the secret ways
    #    Secret_1: the Event Horizon's back-room hatch -> a stair down -> a crawlway west and north to the Pipeway's south end
    s1 = Vector((119.0, -351.0, 0.0))
    stairs(arch, (s1.x, s1.y - 18.0, UD), (0, 1, 0), 4.0, -UD, 17.0, "Grate", steps=36)
    tunnel(arch, (s1.x, s1.y - 18.5), (s1.x, s1.y - 22.0), 4.5)
    tunnel(arch, (s1.x + 2.2, s1.y - 20.5), (2.0, s1.y - 20.5), 3.0, z1=UD + 3.2)
    tunnel(arch, (2.0, s1.y - 19.0), (2.0, -318.0), 3.0, z1=UD + 3.2)
    marker(M, "Secret_1_Exit", (2.0, -319.5, UD), 0.0, size=1.0)
    #    Secret_2: a loose panel in the Pipeway's inner wall (210 degrees) -> a crawlway to the Backwash's west door
    tunnel(arch, polar(291.4, 210.0), (BM[0] - 1.0, -167.0), 2.6, z1=UD + 3.0)
    marker(M, "Secret_2", polar(292.0, 210.0, UD).to_tuple(), 30.0, size=1.0, leads_to="The Backwash (its west door)")
    marker(M, "Secret_2_Exit", (BM[0] + 1.0, -167.0, UD), 90.0, size=1.0)
    #    Secret_3: the Backwash's back door (north wall) -> a hidden vault with the big cache
    tunnel(arch, (BM[0] + 46.0, BM[3]), (BM[0] + 46.0, BM[3] + 14.0), 3.0, z1=UD + 3.0)
    arch.slab(BM[0] + 40.0, BM[3] + 14.0, BM[0] + 52.0, BM[3] + 24.0, UD - 0.6, UD, "Grime")
    arch.slab(BM[0] + 40.0, BM[3] + 14.0, BM[0] + 52.0, BM[3] + 24.0, UD + 4.0, UD + 4.6, "Grime")
    for (a, b) in (((BM[0] + 40.0, BM[3] + 14.0), (BM[0] + 44.5, BM[3] + 14.0)), ((BM[0] + 47.5, BM[3] + 14.0), (BM[0] + 52.0, BM[3] + 14.0)),
                   ((BM[0] + 40.0, BM[3] + 24.0), (BM[0] + 52.0, BM[3] + 24.0)), ((BM[0] + 40.0, BM[3] + 14.0), (BM[0] + 40.0, BM[3] + 24.0)),
                   ((BM[0] + 52.0, BM[3] + 14.0), (BM[0] + 52.0, BM[3] + 24.0))):
        wall_seg(arch, a, b, UD, UD + 4.0, 0.6, "GrimeWall")
    marker(M, "Secret_3", (BM[0] + 46.0, BM[3] - 0.5, UD), 0.0, size=1.0, leads_to="the smugglers' vault")
    marker(M, "Cache_4", (BM[0] + 46.0, BM[3] + 22.0, UD + 0.3), 180.0, size=0.8, kind="CUBE")
    for j in range(5):
        place("Prop_Crate_%02d" % (10 + j), X, (BM[0] + 42.0 + j * 2.0, BM[3] + 22.5, UD), 0.0, grime=True, label="Underdecks_Vault_Crate_%d" % j)
    lamp(L, "Light_O42_Underdecks_Vault", (BM[0] + 46.0, BM[3] + 19.0, UD + 3.4), 400, AMBER, radius=0.3)
    #    Secret_4: the Homestead Terraces' hatch -> a stair down -> a crawlway south and east into the Pipeway's west end
    s4 = Vector((-348.0, 63.0, 0.0))
    stairs(arch, (s4.x, s4.y - 18.0, UD), (0, 1, 0), 4.0, -UD, 17.0, "Grate", steps=36)
    tunnel(arch, (s4.x, s4.y - 18.5), (s4.x, 4.0), 3.0, z1=UD + 3.2)
    tunnel(arch, (s4.x - 1.5, 4.0), (-317.6, 4.0), 3.0, z1=UD + 3.2)
    marker(M, "Secret_4_Exit", (-317.0, 4.0, UD), 90.0, size=1.0)
    for n, q in enumerate((polar(316.0, 200.0, UD + 0.3), polar(316.0, 236.0, UD + 0.3), Vector((26.0, -86.0, UD + 0.3))), 5):
        marker(M, "Cache_%d" % n, tuple(q), 0.0, size=0.6, kind="CUBE")
    lamp(L, "Light_O42_Underdecks_Steamworks", (0.0, -75.0, UD_TOP - 1.0), 5000, AMBER, radius=1.0)
    for i in range(6):
        lamp(L, "Light_O42_Underdecks_South_%d" % i, (-8.0, -110.0 - i * 32.0, UD_TOP - 1.0), 1800, AMBER, radius=0.4)
        lit.box((-8.0, -110.0 - i * 32.0, UD_TOP - 0.05), (1.2, 0.4, 0.1), "Lamp")
    arch.finish(A)
    lit.finish(A, nocol=True)
    dress.finish(A, nocol=True)
    marker(M, "District_Underdecks", (-175.0, -175.0, UD), 0.0, size=8.0, display="The Underdecks")
    marker(M, "Discovery_Underdecks", (-8.0, -140.0, UD), 0.0, kind="SPHERE", size=3.0, radius=30.0)


# ====================================================================== THE VIEWS: the station outside, traffic, ship paths
def import_ship(kind, coll, name=None):
    """One of our own ships (assets/models/ships/<kind>.glb, the title screen's): its root object, or None."""
    path = os.path.join(SHIPS, kind + ".glb")
    if not os.path.exists(path):
        return None
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        coll.objects.link(o)
        if o.type == "MESH":
            for slot in o.material_slots:
                if slot.material and not slot.material.name.startswith("Ship_"):
                    slot.material.name = "Ship_" + slot.material.name
    roots = [o for o in new if o.parent is None]
    if not roots:
        return None
    if len(roots) > 1:
        root = bpy.data.objects.new((name or "Ship_" + kind) + "_NoCol", None)
        coll.objects.link(root)
        for o in roots:
            o.parent = root
        return root
    roots[0].name = (name or "Ship_" + kind) + "_NoCol"
    return roots[0]


def views():
    V = VIEWS
    ext, lit = Part("Station_OuterRing"), Part("Station_OuterRing_Lit")
    # the station's habitat ring round the city (the title screen exterior's RingA), its spokes, the city's underside
    RR = 1500.0
    ext.sector((0, 0), RR - 40.0, RR + 40.0, 0, 2 * math.pi, -160.0, 40.0, "Hull", m_top="HullMid", m_side="HullWarm", seg=144)
    ext.sector((0, 0), RR + 40.0, RR + 44.0, 0, 2 * math.pi, -64.0, -56.0, "Bronze", seg=144)
    for i in range(144):
        a = i * 2.5 + 1.25
        for z in (-140.0, -110.0, -80.0, -30.0, 0.0, 25.0):
            if rng.random() < 0.55:
                lit.box(polar(RR - 40.3, a, z).to_tuple(), (18.0, 0.3, 6.0), rng.choice(("Window_Warm", "Window_Warm", "Window_Cool")), yaw=math.radians(a + 90))
        if i % 6 == 0:
            lit.box(polar(RR - 40.4, a, 34.0).to_tuple(), (50.0, 0.3, 1.5), "Strip_Magenta" if i % 24 == 0 else "Strip_Cyan", yaw=math.radians(a + 90))
    for a in (45.0, 135.0, 225.0, 315.0):
        ext.beam(polar(340.0, a, -90.0), polar(RR - 40.0, a, -90.0), 40.0, "HullMid")
        ext.box(polar(900.0, a, -90.0).to_tuple(), (60.0, 60.0, 60.0), "HullDark", yaw=math.radians(a))
    ext.cyl((0, 0, -140.0), 260.0, 330.0, 124.0, "HullMid", seg=48)
    ext.cyl((0, 0, -220.0), 120.0, 260.0, 80.0, "HullDark", seg=32)
    ext.cyl((0, 0, -420.0), 30.0, 120.0, 200.0, "HullMid", seg=16)
    for i in range(24):
        lit.box(polar(300.0, i * 15.0, -60.0).to_tuple(), (30.0, 0.5, 2.0), "Strip_Cyan", yaw=math.radians(i * 15.0 + 90))
    ext.finish(V, nocol=True)
    lit.finish(V, nocol=True)
    # ship paths: ShipPath_<n> (an empty) and its points ShipPath_<n>_<k>, in order; Godot flies traffic along them
    paths = {
        1: ("approach to the Arrival Docks (the Ashfall shuttle lands here)", [(0, 2400, 260), (0, 1500, 120), (0, 950, 50), (0, 700, 22), (0, 612, 16), (0, 540, 8), (0, 480, 2)]),
        2: ("departure from the Arrival Docks", [(0, 480, 2), (0, 560, 12), (0, 640, 24), (240, 1100, 90), (900, 1900, 220), (1800, 2800, 420)]),
        3: ("orbit round the station", [tuple(polar(2100.0, a, 160.0 + 60.0 * math.sin(math.radians(a * 2)))) for a in range(0, 360, 24)]),
        4: ("traffic lane past the Observation Lounge", [(-3000, -900, -60), (-1200, -820, -40), (0, -800, -30), (1200, -820, -40), (3000, -950, -80)]),
        5: ("traffic lane past the Kessler Spire", [(950, -2200, 320), (900, -600, 260), (880, 600, 240), (920, 2200, 300)]),
        6: ("traffic lane in the west", [(-1050, -2400, 60), (-1000, -700, 90), (-980, 700, 110), (-1050, 2400, 150)]),
        7: ("the high lane over the dome", [(-2600, 400, 760), (-900, 150, 700), (900, -150, 680), (2600, -400, 720)]),
        8: ("the shuttle lane down to Ashfall", [(0, -650, -40), (0, -1400, -300), (0, -2600, -900), (0, -4200, -2000), (0, -6000, -3600)]),
    }
    for n, (desc, pts) in paths.items():
        root = marker(V, "ShipPath_%d" % n, pts[0], 0.0, size=20.0, kind="PLAIN_AXES", description=desc, loop=(n == 3))
        for i, q in enumerate(pts):
            e = marker(V, "ShipPath_%d_%02d" % (n, i), (0, 0, 0), 0.0, size=12.0, kind="SPHERE")
            e.parent = root
            e.location = Vector(q) - Vector(pts[0])
    # traffic frozen along the paths (Godot animates them later): pack ships and our own (from the title screen)
    for i, (nm, q, yaw, s) in enumerate((("Veh_DropShip_01", (0, 1200, 90), 180.0, 1.6), ("Ship_Block_01", (500, 1300, 120), 210.0, 2.0),
                                          ("Veh_DropShip_01", (-1000, -400, 95), 0.0, 1.4), ("Ship_Block_03", (1200, -820, -40), 90.0, 2.2),
                                          ("Ship_Block_04", (-900, 150, 700), 100.0, 2.5), ("Veh_DropShip_01", (900, 900, 250), 0.0, 1.5),
                                          ("Ship_Block_02", (-1200, -820, -40), 270.0, 2.0), ("Veh_DropShip_01", (0, -2600, -900), 180.0, 1.4))):
        place(nm, V, q, yaw, scale=s, label="Traffic_%02d_%s" % (i + 1, nm))
    for kind, q, yaw in (("hauler", (-400, 900, 140), 30.0), ("courier", (300, -1400, -300), 200.0), ("courier", (1500, 400, 200), 120.0)):
        ob = import_ship(kind, V, name="Traffic_%s_%d" % (kind, int(q[0])))
        if ob:
            ob.location = q
            ob.rotation_euler = (0, 0, math.radians(yaw))
            ob.scale = (2.0, 2.0, 2.0)


# ====================================================================== render-only: the planet, the gas giant, the sky
def _shade(mat_name, base):
    m = mat(base).copy()
    m.name = mat_name
    return m


def backdrop():
    R = RENDER
    # Ashfall below (south and down: its limb rises just over the horizon seen from the lounge)
    pl = Part("Backdrop_Ashfall")
    pl.ball((0.0, -6000.0, -9200.0), 9500.0, "Planet", subd=5)
    ob = pl.finish(R, nocol=True)
    m = _shade("RO_Ashfall", "Planet")
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 8.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.16, 0.08, 0.04, 1)
    ramp.color_ramp.elements[1].color = (0.62, 0.42, 0.24, 1)
    e = ramp.color_ramp.elements.new(0.62)
    e.color = (0.85, 0.80, 0.70, 1)
    nt.links.new(tc.outputs["Object"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    ob.data.materials[0] = m
    for p in ob.data.polygons:
        p.use_smooth = True
    at = Part("Backdrop_Ashfall_Atmosphere")
    at.ball((0.0, -6000.0, -9200.0), 9680.0, "Planet", subd=5)
    ob2 = at.finish(R, nocol=True)
    ma = bpy.data.materials.new("RO_Atmosphere")
    ma.use_nodes = True
    nt = ma.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.25
    em.inputs["Color"].default_value = (1.0, 0.55, 0.30, 1)
    em.inputs["Strength"].default_value = 3.0
    nt.links.new(lw.outputs["Facing"], mix.inputs["Fac"])
    nt.links.new(tr.outputs["BSDF"], mix.inputs[1])
    nt.links.new(em.outputs["Emission"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    try:
        ma.surface_render_method = "BLENDED"
    except (AttributeError, TypeError):
        ma.blend_method = "BLEND"
    ob2.data.materials[0] = ma
    for p in ob2.data.polygons:
        p.use_smooth = True
    ob2.visible_shadow = False
    # the ringed gas giant, high in the north-east
    gg = Part("Backdrop_GasGiant")
    gg.ball((16000.0, 30000.0, 11000.0), 5200.0, "GasGiant", subd=5)
    ob3 = gg.finish(R, nocol=True)
    mg = _shade("RO_GasGiant", "GasGiant")
    nt = mg.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.wave_type = "BANDS"
    wv.bands_direction = "Z"
    wv.inputs["Scale"].default_value = 1.2
    wv.inputs["Distortion"].default_value = 6.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.45, 0.30, 0.18, 1)
    ramp.color_ramp.elements[1].color = (0.92, 0.82, 0.62, 1)
    nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
    nt.links.new(wv.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    ob3.data.materials[0] = mg
    for p in ob3.data.polygons:
        p.use_smooth = True
    rg = Part("Backdrop_GasGiant_Rings")
    rg.sector((0, 0), 6600.0, 10400.0, 0, 2 * math.pi, -2.0, 2.0, "GasRing", seg=96)
    ob4 = rg.finish(R, nocol=True)
    ob4.location = (16000.0, 30000.0, 11000.0)
    ob4.rotation_euler = (math.radians(68), math.radians(12), math.radians(30))
    ob4.visible_shadow = False
    # the sky: stars and a faint nebula (the game draws its own: assets/shaders/space_sky)
    w = bpy.data.worlds.new("O42_Space")
    SC.world = w
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 420.0
    star = nt.nodes.new("ShaderNodeMapRange")
    star.inputs["From Min"].default_value = 0.035
    star.inputs["From Max"].default_value = 0.0
    star.inputs["To Min"].default_value = 0.0
    star.inputs["To Max"].default_value = 4.0
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 1.6
    nz.inputs["Detail"].default_value = 6.0
    neb = nt.nodes.new("ShaderNodeValToRGB")
    neb.color_ramp.elements[0].position = 0.45
    neb.color_ramp.elements[0].color = (0.004, 0.006, 0.014, 1)
    neb.color_ramp.elements[1].position = 0.8
    neb.color_ramp.elements[1].color = (0.10, 0.03, 0.12, 1)
    e2 = neb.color_ramp.elements.new(0.65)
    e2.color = (0.02, 0.06, 0.10, 1)
    add = nt.nodes.new("ShaderNodeMix")
    add.data_type = "RGBA"
    add.blend_type = "ADD"
    add.inputs[0].default_value = 1.0
    nt.links.new(tc.outputs["Generated"], vo.inputs["Vector"])
    nt.links.new(vo.outputs["Distance"], star.inputs["Value"])
    nt.links.new(tc.outputs["Generated"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], neb.inputs["Fac"])
    nt.links.new(neb.outputs["Color"], add.inputs[6])
    nt.links.new(star.outputs["Result"], add.inputs[7])
    nt.links.new(add.outputs[2], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    sd = bpy.data.lights.new("RO_Sun", "SUN")
    sd.energy = 3.0
    sd.color = (1.0, 0.92, 0.82)
    so = bpy.data.objects.new("RO_Sun", sd)
    so.rotation_euler = (math.radians(55), 0, math.radians(150))
    R.objects.link(so)


# ====================================================================== build
STEPS = [concourse, boulevards, promenade, commerce, academy, residential, civic, docks, spire, leisure, homestead, underdecks, views, backdrop]
ONLY = [a for a in ARGS if not a.startswith("--")]
for fn in STEPS:
    if ONLY and fn.__name__ not in ONLY:
        continue
    fn()
    print("[o42] built", fn.__name__)
for d in DISTRICTS:
    print("[o42] %-16s %5d objects" % (d, len(bpy.data.collections["O42_" + d].all_objects)))
print("[o42] pack meshes converted:", len([m for m in bpy.data.meshes if m.name.startswith(("O42_", "O42G_"))]))
tris = 0
per = {}
for o in SC.objects:
    if o.type == "MESH" and not any(c.name == "O42_RenderOnly" for c in o.users_collection):
        t = sum(len(p.vertices) - 2 for p in o.data.polygons)
        tris += t
        key = o.data.name if o.data.users > 1 else o.name
        per[key] = per.get(key, 0) + t
print("[o42] triangles (city + views):", tris)
for k, t in sorted(per.items(), key=lambda kv: -kv[1])[:20]:
    print("[o42]   %-40s %7d" % (k, t))
if "--nosave" not in ARGS:
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    print("[o42] saved", BLEND)
