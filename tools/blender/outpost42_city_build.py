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
import bpy, collections, math, os, random, sys
from mathutils import Vector, Matrix

exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "o42_lib.py")).read())

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
BLEND = os.path.join(REPO, "assets", "models", "zones", "outpost42.blend")
SHIPS = os.path.join(REPO, "assets", "models", "ships")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if os.path.exists(BLEND) and "--force" not in ARGS and "--nosave" not in ARGS:
    raise SystemExit("outpost42.blend is FROZEN: it is the hand-edited source of truth (tools/blender/README.md). "
                     "-- --nosave builds in memory; -- --force overwrites it and loses every hand edit.")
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


## Stage 1d: railings are the pack's Bld_Railing_01 sections (stretched to fit, up to 1.6 x) with a Railing_Pillar_01
## at every other joint, gathered per district (from the calling Part's name) and instanced at the end (pack_pass).
RAILS = collections.defaultdict(list)          # district -> [(location, yaw degrees, scale)]
PILLARS = collections.defaultdict(list)
PREFIX_DISTRICT = {"Concourse": "GrandConcourse", "Spoke": "Boulevards", "Ring": "RingPromenade", "Tram": "RingPromenade",
                   "Commerce": "CommerceRing", "Academy": "AcademyWing", "Residential": "ResidentialRing", "Homestead": "ResidentialRing",
                   "Civic": "CivicQuarter", "Docks": "ArrivalDocks", "Spire": "KesslerSpire", "Leisure": "LeisureDeck", "Underdecks": "Underdecks"}


def railing(p, a, b, z, m="Rail", glass=None):
    a, b = Vector((a[0], a[1], z)), Vector((b[0], b[1], z))
    d = b - a
    L = d.length
    if L < 0.2:
        return
    dist = PREFIX_DISTRICT.get(p.name.split("_")[0], "Boulevards")
    yaw = math.degrees(math.atan2(d.y, d.x))
    n = max(1, round(L / 2.86 / 1.5))
    sx = L / n / 2.86
    for i in range(n):
        RAILS[dist].append(((a + d * ((i + 0.5) / n)).to_tuple(), yaw, (sx, 1.0, 1.0)))
        if i % 4 == 0:
            PILLARS[dist].append(((a + d * (i / n)).to_tuple(), yaw, (1.0, 1.0, 1.0)))
    if glass is not None:
        glass.box(((a + b) / 2) + Vector((0, 0, 0.5)), (L, 0.03, 0.8), "Glass", yaw=math.radians(yaw))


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
    # (from the drum in to r 24; inside it THE OCULUS -- a ring of walkable glass looking straight down the city's open
    # core at Ashfall -- round the Orrery's island, r < 15.5)
    arch.sector((0, 0), 24.0, R_CON + 1.0, 0, 2 * math.pi, -1.0, 0.0, "FloorDark", m_top="Floor", seg=72, ends=False)
    arch.sector((0, 0), 0.0, 15.5, 0, 2 * math.pi, -1.0, 0.0, "FloorDark", m_top="Floor", seg=36, inner=False, ends=False)
    glass.sector((0, 0), 15.5, 24.0, 0, 2 * math.pi, -0.08, 0.0, "Porthole", seg=48, inner=False, outer=False, ends=False)
    for k in range(16):
        a = k * 22.5
        arch.box(polar(19.75, a, -0.2).to_tuple(), (8.5, 0.5, 0.4), "Bronze", yaw=math.radians(a))
        lit.box(polar(19.75, a, -0.05).to_tuple(), (8.5, 0.12, 0.12), "Strip_Cyan", yaw=math.radians(a))
    arch.sector((0, 0), 23.6, 24.4, 0, 2 * math.pi, -0.2, 0.04, "Bronze", seg=48)
    arch.sector((0, 0), 15.1, 15.9, 0, 2 * math.pi, -0.2, 0.04, "Bronze", seg=48)
    marker(M, "View_ConcourseOculus", (0.0, -19.75, 0.0), 180.0, size=2.0)
    for r in (25.0, 44.0):
        arch.sector((0, 0), r, r + 1.2, 0, 2 * math.pi, 0.0, 0.02, "FloorInlay", seg=64, inner=False, outer=False, ends=False, bottom=False)
    for k in range(8):
        a = math.radians(45 * k)
        tip = 44.0 if k % 2 == 0 else 34.0
        arch.poly([polar(26.5, math.degrees(a) - 4, 0.03), polar(tip, math.degrees(a), 0.03), polar(26.5, math.degrees(a) + 4, 0.03)], "FloorInlay")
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
        # (the pack's double elevator at each of the three levels, in an open steel shaft)
        for lv in (0.0, GAL, 2 * GAL):
            place("Bld_Elevator_Double_01", X, (c.x, c.y, lv), a - 90.0, label="Concourse_Elevator_%d_%d" % (k + 1, int(lv)), nocol=False)
        for sx in (-1, 1):
            for sy in (-1, 1):
                q = c + polar(2.5 * sx, a) + polar(1.4 * sy, a + 90)
                arch.box((q.x, q.y, GAL + 1.6), (0.3, 0.3, 2 * GAL + 3.2), "HullDark")
        arch.box((c.x, c.y, 2 * GAL + 3.4), (5.4, 3.2, 0.4), "Bronze", yaw=math.radians(a))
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
                inward = -side * pp                      # (the shop's front faces the boulevard)
                lit.screen((f + Vector((0, 0, 2.2)) + inward * 0.02).to_tuple(), inward, 10.0, 3.2, rng.choice(("shop_armor", "shop_goods", "shop_food", "shop_tech")), m="ShopGlow")
                glass.box((f + Vector((0, 0, 2.2)) - side * pp * 0.1).to_tuple(), (11.0, 0.08, 3.8), "Glass", yaw=YA)
                lit.screen((f + Vector((0, 0, 12.6)) + inward * 0.02).to_tuple(), inward, 4.8, 2.7, rng.choice(screen_cells("ad_") + screen_cells("kessler_")))
                if n % 2 == 0:
                    lamp(L, "Light_O42_Spoke_%s_Shop_%d_%d" % (k, side, n), (f + inward * 2.5 + Vector((0, 0, 3.4))).to_tuple(), 1500, (1.0, 0.72, 0.45), radius=0.6)
                place(rng.choice(("Bld_Door_Double_01", "Bld_Door_Double_02", "Bld_Door_Double_01")), X, (f - side * pp * 0.3).to_tuple(), yaw + 180.0, label="Spoke_%s_ShopDoor_%d_%d" % (k, side, n))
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
                place("Prop_Hydroponic_Planter_01", X, c.to_tuple(), SPOKES[k], label="Spoke_W_Planter_%d" % n)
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
        # (a glass viewing ledge along the windows -- the planet straight below -- except over the Underdecks' Pipeway)
        ledge = not (176 <= i < 274)
        arch.sector((0, 0), 305.0, 313.0 if ledge else R_OUT + 1.0, b0, b1, -1.0, 0.0, "FloorDark", m_top="Floor" if i % 6 else "FloorInlay", seg=1, inner=False, outer=False, ends=False)
        if ledge:
            glass.sector((0, 0), 313.0, R_OUT + 1.0, b0, b1, -0.1, 0.0, "Porthole", seg=1, inner=False, outer=False, ends=False)
            if i % 3 == 0:
                arch.beam(polar(313.0, i, -0.25), polar(R_OUT + 1.0, i, -0.25), 0.4, "Bronze")
            lit.sector((0, 0), 312.8, 313.2, b0, b1, -0.02, 0.06, "Strip_Cyan", seg=1, inner=False, outer=False, ends=False, bottom=False)
    # the freight lift down to the Underdecks (its cage)
    for a in (222.0, 228.0):
        arch.box(polar(297.5, a, 5.0).to_tuple(), (15.0, 0.4, 10.0), "HullDark", yaw=math.radians(a))
    arch.sector((0, 0), 290.2, 290.6, math.radians(222), math.radians(228), 7.0, 10.0, "Hazard", seg=3)
    marker(M, "Elevator_Freight_Underdecks", polar(297.5, 225.0).to_tuple(), 45.0, levels=[UD, 0.0])
    place("Bld_Elevator_Hover_Double_02", X, polar(297.5, 225.0, -0.05).to_tuple(), 135.0, scale=1.6, label="Ring_FreightElevator", nocol=False)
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
        for lv in (0.0, TRAM_Z - 0.2):                 # (the pack's single elevator, street and platform)
            place("Bld_Elevator_Single_01", X, (lq.x, lq.y, lv), a + 90.0, label="Tram_Station_%d_Elevator_%d" % (n, int(lv)), nocol=False)
        for sx in (-1, 1):
            q = lq + polar(1.7 * sx, a + 90)
            tram.box((q.x, q.y, (TRAM_Z + 3.0) / 2), (0.3, 0.3, TRAM_Z + 3.0), "HullDark")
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
        place("Prop_Bench_Seat_01", X, b.to_tuple(), i + 3 - 90, label="Ring_Bench_%03d" % i)
        marker(M, "Sit_Ring_%03d" % i, (b.x, b.y, 0.48), i + 3 - 90)
        if i % 24 == 0:
            pl = polar(R_IN + 3.0, i)
            place("Prop_Hydroponic_Planter_01", X, pl.to_tuple(), i, label="Ring_Planter_%03d" % i)
            place("Env_Plant_Palm_0%d" % (1 + (i // 12) % 3), X, (pl.x, pl.y, 0.55), rng.uniform(0, 360), scale=0.8, label="Ring_Palm_%03d" % i)
        if i % 18 == 0:
            lamp(L, "Light_O42_Ring_%03d" % i, polar(R_IN + 8.0, i, 18.0).to_tuple(), 9000, (1.0, 0.8, 0.58), radius=1.0)
        if i % 24 == 12:
            place("Prop_Vending_Machine_0%d" % (1, 3, 4, 5)[(i // 24) % 4], X, polar(R_IN + 1.2, i).to_tuple(), i + 90 - 180, label="Ring_Vending_%03d" % i)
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


# ====================================================================== THE INNER DISTRICTS: streets and buildings
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "outpost42_city_blocks.py")).read())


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


exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "outpost42_city_docks.py")).read())


def spire():
    K = D["KesslerSpire"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Spire_Shell"), Part("Spire_Lit"), Part("Spire_Glass"), Part("Spire_Roof")
    k = "E"
    TX = 430.0                                     # the tower's axis (x)
    # the forecourt (open to the public) up to the sealed gate at x 352; the sanctum behind it
    neck_floor(arch, k, MODULE_HALF[k], 352.0, m="FloorDark")
    floor_tiles(arch, 352.0, -70.0, 510.0, 70.0, 0.0, "DeckMarble", tile=10.0)
    for i in range(16):
        a = i * 22.5
        arch.box((polar(36.0, a, 0.03, (TX, 0.0))).to_tuple(), (40.0, 0.6, 0.06), "Gold", yaw=math.radians(a))
    for s in (-1, 1):
        wall_seg(arch, (318.0, s * 30.5), (352.0, s * 30.5), 0.0, 14.0, 1.0, "HullDark")
        # (the sanctum's walls: the pack's corporate wall, 20 m sections, towers at the corners)
        for j in range(8):
            place("Bld_Corp_Wall_03", X, (362.0 + j * 19.6, s * 70.5, 0.0), 90.0, scale=(1.0, 4.0, 1.0), label="Spire_SanctumWall_%d_%d" % ((s + 1) // 2, j), nocol=False)
        place("Bld_Corp_Wall_Tower_Corner_01", X, (510.5, s * 70.5, 0.0), 0.0 if s > 0 else 270.0, label="Spire_SanctumTower_%d" % ((s + 1) // 2), nocol=False)
        place("Bld_Corp_Wall_Tower_01", X, (352.0, s * 32.0, 0.0), 90.0, label="Spire_GateTower_%d" % ((s + 1) // 2), nocol=False)
        place("Bld_Corp_Containment_01", X, (470.0, s * 46.0, 0.0), 90.0 * s, label="Spire_Containment_%d" % ((s + 1) // 2))
        place("Bld_Corp_Wall_01", X, (352.0, s * 22.0, 0.0), 90.0, fit=(2, 14.0), label="Spire_GateWall_%d" % ((s + 1) // 2), nocol=False)
        place("Bld_Corp_Wall_01", X, (352.0, s * 52.0, 0.0), 90.0, fit=(2, 14.0), label="Spire_SanctumWall_%d" % ((s + 1) // 2), nocol=False)
        lit.box((351.0, s * 11.0, 14.6), (0.4, 0.4, 0.4), "Light_Red")
        marker(M, "NPC_Guard_Spire_%d" % ((s + 1) // 2 + 1), (346.0, s * 9.0, 0.0), 270.0)
        marker(M, "NPC_Guard_Spire_%d" % ((s + 1) // 2 + 3), (334.0, s * 24.0, 0.0), 270.0 + s * 30.0)
    for j in range(7):
        place("Bld_Corp_Wall_03", X, (510.5, -59.0 + j * 19.6, 0.0), 0.0, scale=(1.0, 4.0, 1.0), label="Spire_SanctumWall_E_%d" % j, nocol=False)
    place("Bld_Corp_Generator_01", X, (480.0, -26.0, 0.0), 180.0, label="Spire_Generator", nocol=False)
    place("Bld_Corp_Radar_01", X, (488.0, 30.0, 0.0), 210.0, scale=0.6, label="Spire_Radar", nocol=False)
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
    arch.sector((0.0, YC), 0.0, HW - 14.0, math.pi, 2 * math.pi, -1.0, 0.0, "FloorDark", m_top="Floor", seg=36, inner=False, ends=False)
    # the viewing ledge: the last 14 m before the glass is a glass floor -- you look straight down at Ashfall
    glass.sector((0.0, YC), HW - 14.0, HW, math.pi, 2 * math.pi, -0.1, 0.0, "Porthole", seg=36, inner=False, outer=False, ends=False)
    for i in range(37):
        a = 180.0 + i * 5.0
        arch.beam(polar(HW - 14.0, a, -0.25, (0.0, YC)), polar(HW, a, -0.25, (0.0, YC)), 0.4, "Bronze")
    arch.sector((0.0, YC), HW - 14.4, HW - 13.6, math.pi, 2 * math.pi, -0.3, 0.05, "Bronze", seg=36)
    lit.sector((0.0, YC), HW - 13.9, HW - 13.7, math.pi, 2 * math.pi, 0.05, 0.08, "Strip_Cyan", seg=36, inner=False, outer=False, ends=False, bottom=False)
    marker(M, "View_ObservationLedge", (0.0, YC - HW + 7.0, 0.0), 180.0, size=2.0)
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
        for r, z in ((88.0, 0.6), (72.0, 1.2)):
            b = polar(r, a, z, (0.0, YC))
            place("Prop_Sofa_01", X, b.to_tuple(), a + 90.0 + 180.0, label="Leisure_Lounge_Sofa_%d_%d" % (i, int(r)))
            marker(M, "Sit_Lounge_%02d_%d" % (i, int(r)), (b.x, b.y, z + 0.45), a - 90.0 + 180.0)
        if i % 3 == 1:
            place("Prop_Table_Small_01", X, polar(96.0, a + 5.0, 0.0, (0.0, YC)).to_tuple(), a, label="Leisure_Lounge_Table_%d" % i)
    for i, a in enumerate((222.0, 252.0, 318.0)):                                       # telescopes at the glass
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
        place("Prop_Hydroponic_Planter_01", X, (pk + polar(46.5, i * 60.0)).to_tuple(), i * 60.0 + 90, label="Leisure_Arboretum_Planter_%d" % i)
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
        lit.screen((q + fwd * 0.53 + Vector((0, 0, 1.35))).to_tuple(), fwd, 0.8, 0.55, "arcade_%d" % (1 + i % 3))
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


def pod_corridor(coll, name, a, b, kind="Square", z=UD, grime=True):
    """A passage built of the pack's pod corridors (10 m sections stretched to fit, connectors at the joints), from a to
    b (xy) on the Underdecks' floor -- their grimy variant."""
    a, b = Vector((a[0], a[1], z)), Vector((b[0], b[1], z))
    d = b - a
    L = d.length
    if L < 1.0:
        return
    n = max(1, round(L / 10.0))
    sy = L / n / 10.0
    yaw = math.degrees(math.atan2(d.y, d.x)) - 90.0                 # (the sections run along their own y)
    for i in range(n):
        q = a + d * ((i + 0.5) / n)
        place("Bld_Pod_Corridor_%s_0%d" % (kind, 1 + i % 2), coll, q.to_tuple(), yaw, scale=(1.0, sy, 1.0), grime=grime,
              label="%s_%02d" % (name, i), nocol=False)
        if i:
            place("Bld_Pod_Corridor_%s_Connector_01" % kind, coll, (a + d * (i / n)).to_tuple(), yaw, grime=grime, label="%s_Joint_%02d" % (name, i), nocol=False)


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
    glass = Part("Underdecks_Portholes")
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
    # the outer wall, with small grimy portholes onto space every 4 degrees (the open ones: tunnel mouths, nooks)
    holes = []
    a = PW0 + 3.0
    while a < PW1 - 2.0:
        if not any(g0 - 1.0 <= a <= g1 + 1.0 for g0, g1 in outer_gaps):
            holes.append(a)
        a += 4.0
    ph = math.degrees(1.0 / 318.3)                                   # (a 2 m opening)
    arc_wall(arch, (0, 0), 318.3, PW0, PW1, UD, UD_TOP, 0.6, "GrimeWall", gaps=outer_gaps + [(h - ph, h + ph) for h in holes])
    for h in holes:
        b0, b1 = math.radians(h - ph), math.radians(h + ph)
        arch.sector((0, 0), 318.0, 318.6, b0, b1, UD, -8.2, "GrimeWall", seg=1)
        arch.sector((0, 0), 318.0, 318.6, b0, b1, -6.0, UD_TOP, "GrimeWall", seg=1)
        c = polar(318.3, h, -7.1)
        n = polar(1.0, h)
        t = polar(1.0, h + 90)
        ring = [c - n * 0.35 + t * (1.05 * math.cos(k * math.pi / 4 + math.pi / 8)) + Vector((0, 0, 1.05 * math.sin(k * math.pi / 4 + math.pi / 8))) for k in range(8)]
        for k in range(8):                                            # the porthole's octagonal frame
            dress.beam(ring[k], ring[(k + 1) % 8], 0.32, "Rust", t2=0.7)
        pane = [c - n * 0.2 + t * (0.95 * math.cos(k * math.pi / 4 + math.pi / 8)) + Vector((0, 0, 0.95 * math.sin(k * math.pi / 4 + math.pi / 8))) for k in range(8)]
        glass.poly(pane, "Porthole")
    marker(M, "Portholes_Pipeway", polar(318.3, (PW0 + PW1) / 2, -7.1).to_tuple(), 0.0, count=len(holes))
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
    pod_corridor(X, "Underdecks_Passage_Backwash", polar(291.4, 225.0), polar(250.0, 225.0), kind="Square")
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
    pod_corridor(X, "Underdecks_Secret1_West", (s1.x - 1.0, s1.y - 20.5), (2.0, s1.y - 20.5), kind="Square")
    pod_corridor(X, "Underdecks_Secret1_North", (2.0, s1.y - 20.5), (2.0, -318.0), kind="Round")
    marker(M, "Secret_1_Exit", (2.0, -319.5, UD), 0.0, size=1.0)
    #    Secret_2: a loose panel in the Pipeway's inner wall (210 degrees) -> a crawlway to the Backwash's west door
    pod_corridor(X, "Underdecks_Secret2", polar(291.4, 210.0), (BM[0] - 1.0, -167.0), kind="Square")
    marker(M, "Secret_2", polar(292.0, 210.0, UD).to_tuple(), 30.0, size=1.0, leads_to="The Backwash (its west door)")
    marker(M, "Secret_2_Exit", (BM[0] + 1.0, -167.0, UD), 90.0, size=1.0)
    #    Secret_3: the Backwash's back door (north wall) -> a hidden vault with the big cache
    pod_corridor(X, "Underdecks_Secret3", (BM[0] + 46.0, BM[3]), (BM[0] + 46.0, BM[3] + 14.0), kind="Square")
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
    tunnel(arch, (s4.x, s4.y - 18.5), (s4.x, s4.y - 22.0), 4.5)
    pod_corridor(X, "Underdecks_Secret4_South", (s4.x, s4.y - 20.0), (s4.x, 4.0), kind="Square")
    pod_corridor(X, "Underdecks_Secret4_East", (s4.x, 4.0), (-317.6, 4.0), kind="Round")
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
    glass.finish(A, glass=True)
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
    RR = 2600.0
    ext.sector((0, 0), RR - 40.0, RR + 40.0, 0, 2 * math.pi, -60.0, 40.0, "Hull", m_top="HullMid", m_side="HullWarm", seg=144)
    ext.sector((0, 0), RR + 40.0, RR + 44.0, 0, 2 * math.pi, -14.0, -8.0, "Bronze", seg=144)
    for i in range(144):
        a = i * 2.5 + 1.25
        a0, a1 = polar(RR - 40.3, i * 2.5), polar(RR - 40.3, (i + 1) * 2.5)
        lit.facade(a0, a1, -55.0, 28.0, -polar(1.0, a), m="FacadeA", uoff=(i % 4) * 0.25, bay=40.0, storey=28.0)
        if i % 6 == 0:
            lit.box(polar(RR - 40.4, a, 34.0).to_tuple(), (50.0, 0.3, 1.5), "Strip_Magenta" if i % 24 == 0 else "Strip_Cyan", yaw=math.radians(a + 90))
    for a in (45.0, 135.0, 225.0, 315.0):
        ext.beam(polar(340.0, a, -30.0), polar(RR - 40.0, a, -30.0), 30.0, "HullMid")
        ext.box(polar(1400.0, a, -30.0).to_tuple(), (50.0, 50.0, 50.0), "HullDark", yaw=math.radians(a))
    # the city's underside: stepped rings round an open core (the Concourse's floor oculus looks down it at Ashfall)
    for r0, r1, z0, z1, m in ((40.0, 300.0, -40.0, -16.0, "HullMid"), (40.0, 270.0, -90.0, -40.0, "HullDark"),
                              (40.0, 230.0, -140.0, -90.0, "HullMid"), (60.0, 180.0, -200.0, -140.0, "HullDark")):
        ext.sector((0, 0), r0, r1, 0, 2 * math.pi, z0, z1, m, m_side="HullDark", seg=48)
    for z in (-20.0, -45.0, -75.0, -110.0, -150.0, -190.0):         # the core shaft's light rings, down to Ashfall
        r = 39.4 if z > -140.0 else 59.4
        lit.sector((0, 0), r - 0.3, r, 0, 2 * math.pi, z - 0.4, z + 0.4, "Strip_Cyan" if z % 2 else "Strip_Amber", seg=48, top=False, bottom=False)
    for i in range(24):
        lit.box(polar(300.5, i * 15.0, -60.0).to_tuple(), (30.0, 0.5, 2.0), "Strip_Cyan", yaw=math.radians(i * 15.0 + 90))
        lit.box(polar(39.5, i * 15.0, -60.0).to_tuple(), (6.0, 0.3, 1.0), "Strip_Cyan", yaw=math.radians(i * 15.0 + 90))
    ext.finish(V, nocol=True)
    lit.finish(V, nocol=True)
    # the light from outside: Ashfall's orange glow from below, cool starlight from above (they reach in through the
    # windows, the glass roofs and the shield; the game's sky shaders draw what makes them)
    lamp(V, "Light_O42_PlanetGlow", (0.0, 0.0, -100.0), 1.6, (1.0, 0.58, 0.32), kind="SUN", rot=(math.radians(150), 0, math.radians(10)))
    lamp(V, "Light_O42_Starlight", (0.0, 0.0, 400.0), 0.35, (0.70, 0.80, 1.0), kind="SUN", rot=(math.radians(25), 0, math.radians(200)))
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
    # (distant traffic: the pack's light hull blocks -- the drop ship, 13k triangles, only where it is seen up close)
    for i, (nm, q, yaw, s) in enumerate((("Ship_Block_02", (0, 1200, 90), 180.0, 1.6), ("Ship_Block_01", (500, 1300, 120), 210.0, 2.0),
                                          ("Ship_Block_04", (-1000, -400, 95), 0.0, 1.4), ("Ship_Block_03", (1200, -820, -40), 90.0, 2.2),
                                          ("Ship_Block_04", (-900, 150, 700), 100.0, 2.5), ("Ship_Block_01", (900, 900, 250), 0.0, 1.5),
                                          ("Ship_Block_02", (-1200, -820, -40), 270.0, 2.0), ("Ship_Block_03", (0, -2600, -900), 180.0, 1.4))):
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


PLANET_R = 60000.0
PLANET_C = (0.0, -3000.0, -PLANET_R - 7000.0)      # Ashfall: 7 km under the city (as on the title screen), 60 km radius


def backdrop():
    R = RENDER
    # Ashfall below (south and down: its limb rises just over the horizon seen from the lounge)
    pl = Part("Backdrop_Ashfall")
    pl.ball(PLANET_C, PLANET_R, "Planet", subd=6)
    ob = pl.finish(R, nocol=True)
    m = _shade("RO_Ashfall", "Planet")
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 3.0
    nz.inputs["Detail"].default_value = 8.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (0.020, 0.008, 0.004, 1)
    ramp.color_ramp.elements[1].color = (0.30, 0.13, 0.05, 1)
    e = ramp.color_ramp.elements.new(0.45)
    e.color = (0.07, 0.030, 0.012, 1)
    e = ramp.color_ramp.elements.new(0.62)
    e.color = (0.16, 0.065, 0.025, 1)
    nz.inputs["Roughness"].default_value = 0.65
    nz.inputs["Scale"].default_value = 40.0
    nt.links.new(tc.outputs["Generated"], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], ramp.inputs["Fac"])
    cl = nt.nodes.new("ShaderNodeTexNoise")                      # dust storms / clouds
    cl.inputs["Scale"].default_value = 18.0
    cl.inputs["Detail"].default_value = 4.0
    cr = nt.nodes.new("ShaderNodeMapRange")
    cr.inputs["From Min"].default_value = 0.55
    cr.inputs["From Max"].default_value = 0.75
    mixc = nt.nodes.new("ShaderNodeMix")
    mixc.data_type = "RGBA"
    mixc.inputs[7].default_value = (0.40, 0.30, 0.22, 1)
    nt.links.new(tc.outputs["Generated"], cl.inputs["Vector"])
    nt.links.new(cl.outputs["Fac"], cr.inputs["Value"])
    nt.links.new(cr.outputs["Result"], mixc.inputs[0])
    nt.links.new(ramp.outputs["Color"], mixc.inputs[6])
    nt.links.new(mixc.outputs[2], bsdf.inputs["Base Color"])
    nt.links.new(mixc.outputs[2], bsdf.inputs["Emission Color"])     # (its dayside glow: the render sun is set for station night)
    bsdf.inputs["Emission Strength"].default_value = 0.9
    ob.data.materials[0] = m
    for p in ob.data.polygons:
        p.use_smooth = True
    at = Part("Backdrop_Ashfall_Atmosphere")
    at.ball(PLANET_C, PLANET_R + 900.0, "Planet", subd=6)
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
    em.inputs["Color"].default_value = (1.0, 0.40, 0.14, 1)
    em.inputs["Strength"].default_value = 4.0
    pw = nt.nodes.new("ShaderNodeMath")                       # (a thin rim only: seen nearly edge-on from 7 km up,
    pw.operation = "POWER"                                      # the whole visible shell faces away a little)
    pw.inputs[1].default_value = 10.0
    nt.links.new(lw.outputs["Facing"], pw.inputs[0])
    nt.links.new(pw.outputs[0], mix.inputs["Fac"])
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
    wv.inputs["Scale"].default_value = 5.0
    nt.links.new(tc.outputs["Generated"], wv.inputs["Vector"])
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
    vo.inputs["Scale"].default_value = 1400.0
    star = nt.nodes.new("ShaderNodeMapRange")
    star.inputs["From Min"].default_value = 0.012
    star.inputs["From Max"].default_value = 0.0
    star.inputs["To Min"].default_value = 0.0
    star.inputs["To Max"].default_value = 6.0
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 1.6
    nz.inputs["Detail"].default_value = 6.0
    neb = nt.nodes.new("ShaderNodeValToRGB")
    neb.color_ramp.elements[0].position = 0.5
    neb.color_ramp.elements[0].color = (0.0006, 0.0008, 0.0018, 1)
    neb.color_ramp.elements[1].position = 0.85
    neb.color_ramp.elements[1].color = (0.030, 0.008, 0.036, 1)
    e2 = neb.color_ramp.elements.new(0.7)
    e2.color = (0.004, 0.012, 0.022, 1)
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
    sd.energy = 1.6
    sd.color = (1.0, 0.90, 0.78)
    so = bpy.data.objects.new("RO_Sun", sd)
    so.rotation_euler = (math.radians(72), 0, math.radians(70))                 # (low, from the west: a terminator on Ashfall)
    R.objects.link(so)


# ====================================================================== build
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "outpost42_city_extras.py")).read())
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "outpost42_city_neon.py")).read())
neon = neon_pass
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "outpost42_city_pack.py")).read())
STEPS = [concourse, boulevards, promenade, commerce, academy, residential, civic, docks, spire, leisure, homestead, underdecks, views, extras, backdrop, neon, pack_pass]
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
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
_tcache = {}
for inst in dg.object_instances:                 # (instances included: the instanced floor tiles and railings)
    o = inst.object                               # (evaluated: for a geometry-nodes instance, its .data is the instanced mesh)
    if o.type != "MESH" or any(c.name in ("O42_RenderOnly", "O42_Library") for c in (inst.parent.original if inst.is_instance else o.original).users_collection):
        continue
    if o.data.name not in _tcache:
        _tcache[o.data.name] = sum(len(p.vertices) - 2 for p in o.data.polygons)
    t = _tcache[o.data.name]
    tris += t
    key = o.data.name if (o.data.original.users > 1 or inst.is_instance) else o.name
    per[key] = per.get(key, 0) + t
print("[o42] triangles (city + views):", tris)
for k, t in sorted(per.items(), key=lambda kv: -kv[1])[:20]:
    print("[o42]   %-40s %7d" % (k, t))
if "--nosave" not in ARGS:
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND, compress=True)
    print("[o42] saved", BLEND)
