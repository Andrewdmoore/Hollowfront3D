## Ashfall Station v2: a walled frontier town round an open central plaza (replaces the hub + four corridors).
## ONE-TIME builder, kept as a record of how the layout was made: it ran once on hollowfront_outpost.blend
## (2026-10-22). Since then the .blend is the source of truth: edit the station by hand in Blender, then export
## (tools/blender/README.md, "Ashfall Station"). Re-running this on the saved .blend stops at the first line.
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_v2.py
## Layout (Blender XY, +y north; Godot z = -y): perimeter x -40..31, y -30..28 with a wall walkway all round
## (deck at 3.2 m) and three gates: main east (31, -7: the Reaches road), north (2, 28: the mining road), small west
## (-40, 8). The plaza (x -16..10, y -9..9) has the drill monument, the Wanted Board, benches, lamps. Round it:
## the two-storey Main Hall (north: Concourse + Tamsin's galley below, Command Post above with a balcony and an
## exterior stair), the Trade Deck (west, open front), the Drill Hall + training yard (south), the Med Bay (west
## street), The Last Light (east, door onto the plaza, raised band corner), Pip's toxic pool (the quiet north-west
## pocket), the sealed mine shaft + foreman's shack (north-east), the landing pad + shuttle (south-east), a cargo
## yard (south-west), a guard booth at each gate.
import math, random
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
from mathutils import Vector, Matrix
D = math.radians
sc = bpy.context.scene
assert not sc.get("station_v2"), "Station v2 is already built: the .blend is the source of truth now (edit it by hand)"
rnd = random.Random(2026)
NPC = "NPC_Spawns"
ROOT = bpy.data.collections["Hollowfront_Outpost"]

# ======================================================================= palette: the toxic-water tone (tile 23)
for t in ("red_optic", "toxic"):                 # red_optic: tile 22 (drones_build.py / zone_lib.py)
    if t not in TONE_NAMES:
        TONE_NAMES.append(t)
    TI[t] = TONE_NAMES.index(t)
    EMISSIVE.add(t)
TOXIC_SRGB = (0.34, 0.85, 0.10)


def paint_tile(img_name, rgb, mr=False):
    im = bpy.data.images[img_name]
    w, h = im.size
    px = list(im.pixels)
    ti = TI["toxic"]
    row, c0 = ti // 2, (ti % 2) * 8
    for y in range(row * T, row * T + T):
        for x in range(c0 * T, c0 * T + 8 * T):
            i = (y * w + x) * 4
            if mr:
                px[i:i + 4] = [0.0, 0.3, 0.0, 1.0]          # roughness 0.3, metal 0
            else:
                px[i:i + 4] = [rgb[0], rgb[1], rgb[2], 1.0]
    im.pixels = px
    im.update()
    im.pack()


paint_tile("T_Outpost_Atlas", TOXIC_SRGB)
paint_tile("T_Outpost_Atlas_MR", None, mr=True)


# ======================================================================= helpers
def sub(frame, x, y, yaw):
    """Child frame at frame-local (x, y), rotated by yaw (keeps the floor height)."""
    return Frame(frame.at(x, y, 0), frame.yaw + yaw)


def cylx(x0, x1, y, z, r, seg=10, r1=None):
    """Cylinder along X (ashfall_lib's cylx is inside out: a vertical cylz turned on its side, as last_light_cantina.py)."""
    return xform(cylz(0, 0, x0, x1, r, seg, r1), Matrix.Translation((0, y, z)) @ Matrix.Rotation(D(90), 4, "Y"))


def face_yaw(dx, dy):
    """Yaw that turns local +y (an NPC's / bench's front) towards world direction (dx, dy)."""
    return math.atan2(-dx, dy)


def drop_collection(name):
    c = bpy.data.collections.get(name)
    if c is None:
        return
    for ch in list(c.children):
        drop_collection(ch.name)
    for o in list(c.objects):
        remove(o.name)
    bpy.data.collections.remove(c)


def objs_of(name):
    c = bpy.data.collections[name]
    out = list(c.objects)
    for ch in c.children:
        out += objs_of(ch.name)
    return out


def move(objects, pivot, yaw, target):
    """Rigid move: rotate about pivot by yaw, then put the pivot at target."""
    M = Matrix.Translation(Vector(target)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Translation(-Vector(pivot))
    for o in objects:
        o.matrix_world = M @ o.matrix_world


def relink(objects, coll_name, parent=ROOT):
    c = collection(coll_name, parent)
    for o in objects:
        for uc in list(o.users_collection):
            uc.objects.unlink(o)
        c.objects.link(o)


def tag(ob, role, kind="npc", **extra):
    ob["spawn_kind"] = kind
    ob["role"] = role
    for k, v in extra.items():
        ob[k] = v
    return ob


def npc(name, x, y, z, fx, fy, role, kind="npc", **extra):
    """Spawn empty at (x, y, z) facing world direction (fx, fy) (Blender +y of the empty = Godot -Z = the NPC's front)."""
    ob = bpy.data.objects.get(name)
    if ob is None:
        ob = empty(name, WORLD, (x, y, z), 0, NPC)
    ob.location = (x, y, z)
    ob.rotation_euler = (0, 0, face_yaw(fx, fy))
    return tag(ob, role, kind, **extra)


def text_obj(name, body, size, tone, coll, frame, at, n, extrude=0.015, up=(0, 0, 1)):
    """Flat text mesh facing n (reading direction = up x n), centred at frame-local `at` (as last_light.py)."""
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
    Mx = Matrix(((r.x, u.x, n.x, 0), (r.y, u.y, n.y, 0), (r.z, u.z, n.z, 0), (0, 0, 0, 1)))
    me.transform(Mx); me.name = name
    ob = bpy.data.objects.new(name, me)
    ob.location = frame.at(*at); ob.rotation_euler = (0, 0, frame.yaw)
    ob["atlas_tone"] = tone
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


def wall_parts(axis, fixed, a0, a1, z0, z1, t, openings=(), k0=0):
    """A wall along `axis` ("x" or "y") centred on `fixed`, from a0 to a1, cut by openings [(centre, width, bottom, top)].
    Columns between opening edges, each split round the openings that cover it; neighbouring boxes overlap 1 cm and
    alternate 2 mm in thickness, so no two boxes share a face (outpost_import.gd joins coplanar shared faces)."""
    openings = [op[:4] for op in openings]
    edges = sorted({a0, a1} | {c - w / 2 for c, w, _, _ in openings} | {c + w / 2 for c, w, _, _ in openings})
    edges = [e for e in edges if a0 <= e <= a1]
    parts = []
    k = k0
    for i in range(len(edges) - 1):
        lo, hi = edges[i], edges[i + 1]
        if hi - lo < 0.02:
            continue
        mid = (lo + hi) / 2
        cuts = sorted((zb, zt) for c, w, zb, zt in openings if c - w / 2 - 1e-6 <= mid <= c + w / 2 + 1e-6)
        zs, z = [], z0
        for zb, zt in cuts:
            if zb > z + 0.01:
                zs.append((z, zb))
            z = max(z, zt)
        if z < z1 - 0.01:
            zs.append((z, z1))
        for za, zb in zs:
            th = t / 2 + (0.001 if k % 2 else 0.0)
            e0 = lo - (0.005 if i > 0 else 0.0)
            e1 = hi + (0.005 if i < len(edges) - 2 else 0.0)
            if axis == "x":
                parts.append(box(e0, e1, fixed - th, fixed + th, za, zb))
            else:
                parts.append(box(fixed - th, fixed + th, e0, e1, za, zb))
            k += 1
    return parts


def room_walls(x0, x1, y0, y1, z0, z1, t, openings):
    """Four walls round x0..x1 / y0..y1 (wall centre lines). openings: {"S"/"N"/"W"/"E": [(centre, width, bottom, top)]}.
    The south / north walls run past the corners; the west / east ones stop 5 mm inside them, 4 mm thicker."""
    p = []
    p += wall_parts("x", y0, x0 - t / 2, x1 + t / 2, z0, z1, t, openings.get("S", ()))
    p += wall_parts("x", y1, x0 - t / 2, x1 + t / 2, z0, z1, t, openings.get("N", ()), 1)
    p += wall_parts("y", x0, y0 + t / 2 - 0.005, y1 - t / 2 + 0.005, z0, z1, t + 0.004, openings.get("W", ()))
    p += wall_parts("y", x1, y0 + t / 2 - 0.005, y1 - t / 2 + 0.005, z0, z1, t + 0.004, openings.get("E", ()), 1)
    return p


def glass(openings_by_side, x0, x1, y0, y1, t):
    """Window panes (collision: you can't climb through) for the openings that aren't doors (a 5th "door" field, or
    reaching the ground)."""
    out = []
    for side, ops in openings_by_side.items():
        for op in ops:
            c, w, zb, zt = op[:4]
            if zb < 0.3 or len(op) > 4:      # doors
                continue
            if side in "SN":
                y = y0 if side == "S" else y1
                out.append(box(c - w / 2, c + w / 2, y - 0.03, y + 0.03, zb, zt))
            else:
                x = x0 if side == "W" else x1
                out.append(box(x - 0.03, x + 0.03, c - w / 2, c + w / 2, zb, zt))
    return out


def door_frames(openings_by_side, x0, x1, y0, y1, t):
    """Dark steel frames round the doors, on both wall faces (outside the opening: the doorway stays full width)."""
    out = []
    for side, ops in openings_by_side.items():
        for op in ops:
            c, w, zb, zt = op[:4]
            if zb > 0.3 and len(op) < 5:     # windows
                continue
            fz = max(zb, 0.0)
            for s in (-1, 1):
                if side in "SN":
                    y = y0 if side == "S" else y1
                    yy = (y - t / 2 - 0.06, y + t / 2 + 0.06)
                    out.append(box(c - w / 2 - 0.16, c - w / 2, yy[0], yy[1], fz, zt + 0.16) if s < 0 else
                               box(c + w / 2, c + w / 2 + 0.16, yy[0], yy[1], fz, zt + 0.16))
                else:
                    x = x0 if side == "W" else x1
                    xx = (x - t / 2 - 0.06, x + t / 2 + 0.06)
                    out.append(box(xx[0], xx[1], c - w / 2 - 0.16, c - w / 2, fz, zt + 0.16) if s < 0 else
                               box(xx[0], xx[1], c + w / 2, c + w / 2 + 0.16, fz, zt + 0.16))
            if side in "SN":
                y = y0 if side == "S" else y1
                out.append(box(c - w / 2 - 0.16, c + w / 2 + 0.16, y - t / 2 - 0.06, y + t / 2 + 0.06, zt, zt + 0.16))
            else:
                x = x0 if side == "W" else x1
                out.append(box(x - t / 2 - 0.06, x + t / 2 + 0.06, c - w / 2 - 0.16, c + w / 2 + 0.16, zt, zt + 0.16))
    return out


def exterior_trim(prefix, coll, x0, x1, y0, y1, t, top, openings, skirt=0.8, tone="rust"):
    """Rust skirting along the bottom of the outside faces and a fascia band under the roof (NoCol, cut round the
    openings like the walls): the weathering stays outside -- the walls themselves are plain, so rooms aren't streaked."""
    o = t / 2 + 0.025
    parts = []
    for side, fixed, a0, a1, axis in (("S", y0 - o, x0 - o, x1 + o, "x"), ("N", y1 + o, x0 - o, x1 + o, "x"),
                                      ("W", x0 - o, y0 - o, y1 + o, "y"), ("E", x1 + o, y0 - o, y1 + o, "y")):
        ops = openings.get(side, ())
        parts += wall_parts(axis, fixed, a0, a1, -0.05, skirt, 0.04, ops)
        parts += wall_parts(axis, fixed, a0, a1, top - 0.5, top - 0.12, 0.04, ops, 1)
    obj(prefix + "_Weathering_NoCol", parts, tone, coll, rusty=True)


def floor_slab(name, coll, x0, x1, y0, y1, top, depth, tone="floor_metal"):
    """Floor slab with its origin at the floor surface (Atmosphere's interior areas start at the floor's origin)."""
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return obj(name, [box(x0 - cx, x1 - cx, y0 - cy, y1 - cy, -depth, 0.0)], tone, coll, WORLD, (cx, cy, top))


def roof_slab(prefix, coll, x0, x1, y0, y1, z, t, over=0.25, parapet=0.45, tone="ash_grey_dark"):
    obj(prefix + "_Roof", [box(x0 - t / 2 - over, x1 + t / 2 + over, y0 - t / 2 - over, y1 + t / 2 + over, z, z + 0.25)], tone, coll, rusty=True)
    if parapet > 0:
        X0, X1, Y0, Y1 = x0 - t / 2 - over, x1 + t / 2 + over, y0 - t / 2 - over, y1 + t / 2 + over
        zt = z + 0.25
        obj(prefix + "_RoofTrim", [box(X0, X1, Y0, Y0 + 0.15, zt, zt + parapet), box(X0, X1, Y1 - 0.15, Y1, zt, zt + parapet + 0.002),
                                   box(X0, X0 + 0.15, Y0 + 0.14, Y1 - 0.14, zt, zt + parapet + 0.004),
                                   box(X1 - 0.15, X1, Y0 + 0.14, Y1 - 0.14, zt, zt + parapet + 0.006)], "dark_metal", coll)


def ceiling_lights(prefix, place, coll, pts, z, energy=260, color=(1.0, 0.93, 0.82), panel=(1.2, 0.5)):
    """Light panels under a ceiling (no collision: CeilingLight) and an interior light under each."""
    obj(prefix + "_CeilingLight", [box(x - panel[0] / 2, x + panel[0] / 2, y - panel[1] / 2, y + panel[1] / 2, z - 0.05, z) for x, y in pts],
        "white_panel", coll)
    for i, (x, y) in enumerate(pts, 1):
        light(f"Light_{place}_Interior_{i:02d}", WORLD, (x, y, z - 0.3), energy, color, radius=0.3)


def ramp_stair(name, coll, x0, x1, ya, yb, z0, z1, tone="floor_metal", treads=True, rail_sides=("E",)):
    """A straight stair along y from (ya, z0) to (yb, z1): a solid ramp wedge to walk on (navmesh: no slab over it) and
    visible treads on top (NoCol). x0..x1 its width."""
    s = 1 if yb > ya else -1
    v = [(x0, ya, z0 - 0.3), (x1, ya, z0 - 0.3), (x1, yb, z0 - 0.3), (x0, yb, z0 - 0.3), (x0, ya, z0), (x1, ya, z0), (x1, yb, z1), (x0, yb, z1)]
    f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    if s < 0:
        f = [tuple(reversed(x)) for x in f]
    obj(name, [(v, f)], "concrete", coll, rusty=True)
    if treads:
        n = max(2, round((z1 - z0) / 0.18))
        rise, run = (z1 - z0) / n, (yb - ya) / n
        tr = []
        for i in range(n):
            ya_, yb_ = ya + i * run, ya + (i + 1) * run
            tr.append(box(x0 + 0.02, x1 - 0.02, min(ya_, yb_), max(ya_, yb_), z0 + i * rise, z0 + (i + 1) * rise + 0.01))
        obj(name + "_Treads_NoCol", tr, tone, coll)
    rails = []
    for side in rail_sides:
        x = x1 - 0.05 if side == "E" else x0 + 0.05
        for i in range(5):
            t = i / 4
            y = ya + (yb - ya) * t
            z = z0 + (z1 - z0) * t
            rails.append(box(x - 0.04, x + 0.04, y - 0.04, y + 0.04, z, z + 1.0))
        L = math.hypot(yb - ya, z1 - z0)
        ang = math.atan2(z1 - z0, abs(yb - ya)) * (1 if s > 0 else -1)
        rail = box(x - 0.04, x + 0.04, -L / 2, L / 2, -0.03, 0.03)
        rail = xform(rail, Matrix.Translation(((0, (ya + yb) / 2, (z0 + z1) / 2 + 1.0))) @ Matrix.Rotation(ang, 4, "X"))
        rails.append(rail)
    if rails:
        obj(name + "_Rail", rails, "dark_metal", coll)


def railing(name, coll, pts, z, h=1.05, tone="dark_metal", gap=()):
    """Posts + top / mid rail along the polyline pts at deck height z (segments in `gap`, by index, left open)."""
    parts = []
    for i in range(len(pts) - 1):
        if i in gap:
            continue
        (ax, ay), (bx, by) = pts[i], pts[i + 1]
        L = math.hypot(bx - ax, by - ay)
        n = max(1, int(L / 2.0))
        for k in range(n + 1):
            t = k / n
            x, y = ax + (bx - ax) * t, ay + (by - ay) * t
            parts.append(box(x - 0.04, x + 0.04, y - 0.04, y + 0.04, z, z + h))
        for zz in (h - 0.05, h * 0.5):
            if abs(bx - ax) > abs(by - ay):
                parts.append(box(min(ax, bx), max(ax, bx), ay - 0.03, ay + 0.03, z + zz, z + zz + 0.05))
            else:
                parts.append(box(ax - 0.03, ax + 0.03, min(ay, by), max(ay, by), z + zz, z + zz + 0.05))
    obj(name, parts, tone, coll)


def crate(name, coll, x, y, z, s, tone="olive", yaw=0.0):
    obj(name, [box(-s[0] / 2, s[0] / 2, -s[1] / 2, s[1] / 2, 0, s[2])], tone, coll, WORLD, (x, y, z), yaw, rusty=True)


def barrel(name, coll, pts, tone="rust", r=0.3, h=0.9, z=0.0):
    obj(name, [cylz(x, y, z, z + h, r, 10) for x, y in pts], tone, coll, rusty=True)


def stool(name, coll, f, x, y):
    obj(name, [cylz(0, 0, 0, 0.03, 0.17, 10), cylz(0, 0, 0.03, 0.64, 0.035, 6)], "dark_metal", coll, f, (x, y, 0))
    obj(name + "_Seat", [cylz(0, 0, 0.64, 0.71, 0.18, 10)], "wood", coll, f, (x, y, 0))


def terminal(prefix, coll, f, x=0.0, y=0.0):
    """Small trainer terminal: pedestal + angled screen. Local +y faces the user."""
    obj(prefix + "_Terminal", [box(-0.22, 0.22, 0, 0.32, 0, 0.95), box(-0.26, 0.26, 0.0, 0.36, 0, 0.06)], "dark_metal", coll, f, (x, y, 0))
    scr = rotx(box(-0.2, 0.2, -0.02, 0.0, 0.0, 0.3), D(-35))
    obj(prefix + "_Terminal_Screen", [xform(scr, Matrix.Translation((0, 0.12, 0.97)))], "screen", coll, f, (x, y, 0))


def floor_marker(prefix, coll, f, x, y):
    obj(prefix + "_FloorMarker", [ring(0, 0, 0, 0.012, 0.48, 0.58, 28)], "cyan", coll, f, (x, y, 0))
    obj(prefix + "_FloorMarker_Inner", [ring(0, 0, 0, 0.008, 0.0, 0.40, 20)], "hazard", coll, f, (x, y, 0))


def bench(name, coll, f, x=0.0, y=0.0, half=0.75):
    """The Concourse bench (backrest at local y 0, the sitter faces +y)."""
    obj(name, [box(-half, half, 0.08, 0.52, 0.40, 0.47), box(-half, half, 0.0, 0.07, 0.47, 0.95)], "wood", coll, f, (x, y, 0))
    obj(name + "_Frame", [box(-half + 0.07, -half + 0.15, 0.12, 0.48, 0, 0.40), box(half - 0.15, half - 0.07, 0.12, 0.48, 0, 0.40)], "dark_metal", coll, f, (x, y, 0))


def sign(prefix, coll, f, at, w, h, text, size, n=(0, 1, 0), plate="rust", ink="sign_paint", stripe=True):
    """Sign plate (frame-local `at` = its centre, facing n) with flat lettering (NoCol)."""
    x, y, z = at
    if abs(n[1]) > abs(n[0]):
        obj(prefix, [box(x - w / 2, x + w / 2, y - 0.025, y + 0.025, z - h / 2, z + h / 2)], plate, coll, f, rusty=plate == "rust")
        off = (0, 0.03 * (1 if n[1] > 0 else -1), 0)
    else:
        obj(prefix, [box(x - 0.025, x + 0.025, y - w / 2, y + w / 2, z - h / 2, z + h / 2)], plate, coll, f, rusty=plate == "rust")
        off = (0.03 * (1 if n[0] > 0 else -1), 0, 0)
    if stripe:
        sz = z - h / 2 + 0.06
        if abs(n[1]) > abs(n[0]):
            obj(prefix + "_Stripe_NoCol", [box(x - w / 2, x + w / 2, y + off[1] - 0.004, y + off[1] + 0.004, sz - 0.03, sz + 0.03)], "hazard", coll, f)
        else:
            obj(prefix + "_Stripe_NoCol", [box(x + off[0] - 0.004, x + off[0] + 0.004, y - w / 2, y + w / 2, sz - 0.03, sz + 0.03)], "hazard", coll, f)
    text_obj(prefix + "_Text_NoCol", text, size, ink, coll, f, (x + off[0], y + off[1], z + 0.03), n, extrude=0.006)


# ======================================================================= the old station out
KEEP_LIGHTS = ("Light_Sun_", "Light_LastLight_", "Light_MineShaft_", "Light_LandingPad_", "Light_Shuttle_")
comms = [o for o in objs_of("Antennas_Comms") if o.name.startswith("Comms_")]
containers = objs_of("Containers")
for o in list(bpy.data.collections["Lights"].objects):
    if not o.name.startswith(KEEP_LIGHTS):
        remove(o.name)
for o in list(ROOT.objects):                        # the old cameras
    remove(o.name)
for o in [o for o in objs_of("Antennas_Comms") if not o.name.startswith("Comms_")]:
    remove(o.name)
for name in ["Hub", "Buildings", "Walkways", "PerimeterWalls", "FishingPool", "Med_Bay"]:
    drop_collection(name)
X0, X1, Y0, Y1 = -40.0, 31.0, -30.0, 28.0          # perimeter wall centre lines
for o in list(objs_of("Debris")):                   # nothing left lying inside the new walls
    p = o.matrix_world.translation
    if X0 - 2 < p.x < X1 + 2 and Y0 - 2 < p.y < Y1 + 2:
        remove(o.name)
for k in list(sc.keys()):
    if k.startswith("ashfall_") or k == "_hidden_for_look":
        del sc[k]

# ======================================================================= kept pieces, moved
# The Last Light: turned so its door (local +y) faces west onto the plaza; its throat (the old corridor link) becomes
# the back door onto the main road.
ll_objs = objs_of("Last_Light") + objs_of("Last_Light_Interior") + [o for o in bpy.data.objects if o.name.startswith("Light_LastLight_")] \
    + [bpy.data.objects[n] for n in ("NPC_Bartender", "NPC_Patron_01", "NPC_Patron_02")]
LL_PIVOT = Vector(bpy.data.objects["LastLight_Floor"].location)
LL_OLD_YAW = bpy.data.objects["LastLight_Walls"].rotation_euler.z
LL_CENTRE = Vector((16.5, 7.0, 0.0))
move(ll_objs, LL_PIVOT, D(90) - LL_OLD_YAW, LL_CENTRE)
LLF = Frame(LL_CENTRE, D(90))                       # the cantina's own frame (local +y = the door)

# the landing pad + shuttle: south-east, nose still east (a pure translation keeps the wings as they are)
pad = objs_of("LandingPad") + [o for o in bpy.data.objects if o.name.startswith(("Light_LandingPad_", "Light_Shuttle_"))]
move(pad, (14.0, -2.0, 0.0), 0.0, (17.5, -19.2, 0.0))
# the sealed mine shaft + the foreman's shack: the north-east corner, by the mining road's gate
move(objs_of("Mine_Shaft") + [o for o in bpy.data.objects if o.name.startswith("Light_MineShaft_")], (17.5, 11.0, 0.0), 0.0, (25.0, 22.5, 0.0))
move(objs_of("Foreman_Office"), (8.5, 12.6, 0.0), 0.0, (19.6, 23.4, 0.0))
# the comms dish: onto the Main Hall's roof (it stood on the old hub's dome)
move(comms, (0.0, 0.0, 6.22), 0.0, (-19.5, 20.0, 8.25))
relink(comms, "MainHall_Roof", collection("Main_Hall", ROOT))
# the containers: a cargo yard in the south-west corner
cc = Vector((0, 0, 0))
for o in containers:
    cc += o.matrix_world.translation
cc /= len(containers)
move(containers, (cc.x, cc.y, 0.0), D(30), (-31.0, -21.5, 0.0))

# ======================================================================= perimeter: walls, walkway, gates
PC = "Perimeter"
collection(PC, ROOT)
WALL_H, WALL_T = 4.4, 0.6
DECK_Z, DECK_W = 3.2, 1.8
GATES = {"East": ("E", -7.0, 6.0), "North": ("N", 2.0, 5.0), "West": ("W", 8.0, 3.5)}
GATE_TOP = 3.0
post_n = [0]


def wall_run(side, a0, a1, fixed, gaps):
    """One side's segments (~6 m) between corner / gate posts. gaps: [(a, b)] openings along the side."""
    spans, a = [], a0
    for g0, g1 in sorted(gaps):
        spans.append((a, g0)); a = g1
    spans.append((a, a1))
    for s0, s1 in spans:
        n = max(1, round((s1 - s0) / 6.0))
        for k in range(n):
            u0, u1 = s0 + (s1 - s0) * k / n, s0 + (s1 - s0) * (k + 1) / n
            post_n[0] += 1
            i = post_n[0]
            tone = "rust" if i % 5 == 2 else "concrete"
            th = WALL_T / 2 + (0.002 if i % 2 else 0.0)
            if side in "SN":
                seg = box(u0 + 0.4, u1 - 0.4, fixed - th, fixed + th, -0.4, WALL_H)
            else:
                seg = box(fixed - th, fixed + th, u0 + 0.4, u1 - 0.4, -0.4, WALL_H)
            obj(f"PerimeterWall_Seg_{i:03d}", [seg], tone, PC, rusty=True)
            px, py = (u0, fixed) if side in "SN" else (fixed, u0)
            obj(f"PerimeterWall_Post_{i:03d}", [box(-0.45, 0.45, -0.45, 0.45, -0.4, WALL_H + 0.3)], "dark_metal", PC, WORLD, (px, py, 0), rusty=True)
            if i % 3 == 0:                          # a lamp on every third post, shining in
                inward = {"S": (0, 1), "N": (0, -1), "W": (1, 0), "E": (-1, 0)}[side]
                lx, ly = px + inward[0] * 0.55, py + inward[1] * 0.55
                obj(f"PerimeterWall_Light_{i:03d}", [box(lx - 0.15, lx + 0.15, ly - 0.15, ly + 0.15, WALL_H - 0.35, WALL_H - 0.15)], "amber", PC)
                L = light(f"Light_PerimeterWall_Light_{i:03d}", WORLD, (lx + inward[0] * 0.2, ly + inward[1] * 0.2, WALL_H - 0.4), 120, (1.0, 0.75, 0.45), kind="SPOT")
                L.data.spot_size = D(110)
                d = Vector((inward[0] * 3.0, inward[1] * 3.0, -WALL_H)).normalized()
                L.rotation_euler = Vector((0, 0, -1)).rotation_difference(d).to_euler()
        # the end post of the span
        post_n[0] += 1
        i = post_n[0]
        px, py = (s1, fixed) if side in "SN" else (fixed, s1)
        obj(f"PerimeterWall_Post_{i:03d}", [box(-0.45, 0.45, -0.45, 0.45, -0.4, WALL_H + 0.3)], "dark_metal", PC, WORLD, (px, py, 0), rusty=True)


def gap(side):
    for g, (s, c, w) in GATES.items():
        if s == side:
            return [(c - w / 2 - 0.7, c + w / 2 + 0.7)]       # the gate pillars stand in the gap's ends
    return []


wall_run("S", X0, X1, Y0, gap("S"))
wall_run("E", Y0, Y1, X1, gap("E"))
wall_run("N", X0, X1, Y1, gap("N"))
wall_run("W", Y0, Y1, X0, gap("W"))

# gates: two pillars, the wall above the opening (the walkway crosses it), the open sliding doors parked outside
GC = "Gates"
collection(GC, ROOT)
for g, (side, c, w) in GATES.items():
    pre = f"Gate_{g}"
    if side in "EW":
        x = X1 if side == "E" else X0
        out = 1 if side == "E" else -1
        p0, p1 = c - w / 2 - 0.7, c + w / 2 + 0.7
        obj(pre + "_Pillars", [box(x - 0.7, x + 0.7, p0 - 0.7, p0 + 0.7, -0.4, 6.0), box(x - 0.702, x + 0.702, p1 - 0.7, p1 + 0.7, -0.4, 6.0)],
            "concrete", GC, rusty=True)
        obj(pre + "_Lintel", [box(x - 0.35, x + 0.35, p0 + 0.69, p1 - 0.69, GATE_TOP, WALL_H + 0.6)], "dark_metal", GC, rusty=True)
        obj(pre + "_Caps", [box(x - 0.8, x + 0.8, q - 0.8, q + 0.8, 6.0, 6.25) for q in (p0, p1)], "dark_metal", GC)
        doors = [box(x + out * 0.75, x + out * 0.95, p0 - 0.7 - w / 2, p0 - 0.7, 0.0, GATE_TOP - 0.1),
                 box(x + out * 0.75, x + out * 0.952, p1 + 0.7, p1 + 0.7 + w / 2, 0.0, GATE_TOP - 0.1)]
        obj(pre + "_Doors", doors, "rust", GC, rusty=True)
        obj(pre + "_Beacons", [box(x + out * 0.6 - 0.12, x + out * 0.6 + 0.12, q - 0.12, q + 0.12, 5.6, 5.85) for q in (p0, p1)], "amber", GC)
        for k, q in enumerate((p0, p1), 1):
            light(f"Light_Gate_{g}_Beacon_{k}", WORLD, (x + out * 0.9, q, 5.7), 90, (1.0, 0.66, 0.3))
        sign_frame = Frame((x + out * 0.37, c, 0), D(-90) if side == "E" else D(90))
    else:
        y = Y1 if side == "N" else Y0
        p0, p1 = c - w / 2 - 0.7, c + w / 2 + 0.7
        obj(pre + "_Pillars", [box(p0 - 0.7, p0 + 0.7, y - 0.7, y + 0.7, -0.4, 6.0), box(p1 - 0.7, p1 + 0.7, y - 0.702, y + 0.702, -0.4, 6.0)],
            "concrete", GC, rusty=True)
        obj(pre + "_Lintel", [box(p0 + 0.69, p1 - 0.69, y - 0.35, y + 0.35, GATE_TOP, WALL_H + 0.6)], "dark_metal", GC, rusty=True)
        obj(pre + "_Caps", [box(q - 0.8, q + 0.8, y - 0.8, y + 0.8, 6.0, 6.25) for q in (p0, p1)], "dark_metal", GC)
        doors = [box(p0 - 0.7 - w / 2, p0 - 0.7, y + 0.75, y + 0.95, 0.0, GATE_TOP - 0.1),
                 box(p1 + 0.7, p1 + 0.7 + w / 2, y + 0.75, y + 0.952, 0.0, GATE_TOP - 0.1)]
        obj(pre + "_Doors", doors, "rust", GC, rusty=True)
        obj(pre + "_Beacons", [box(q - 0.12, q + 0.12, y + 0.6 - 0.12, y + 0.6 + 0.12, 5.6, 5.85) for q in (p0, p1)], "amber", GC)
        for k, q in enumerate((p0, p1), 1):
            light(f"Light_Gate_{g}_Beacon_{k}", WORLD, (q, y + 0.9, 5.7), 90, (1.0, 0.66, 0.3))
        sign_frame = Frame((c, y + 0.37, 0), 0.0)
    label = {"East": "ASHFALL STATION", "North": "NORTH GATE  -  MINING ROAD", "West": "WEST GATE"}[g]
    size = 0.42 if g == "East" else 0.3
    sign(pre + "_Sign", GC, sign_frame, (0, 0.02, GATE_TOP + 0.75), min(w + 0.6, 6.4), 0.62, label, size, (0, 1, 0), plate="dark_metal", ink="amber")

# the walkway: a deck all round the inside of the wall (it crosses the gates on their lintels), posts, an inner rail
inner = WALL_T / 2
dk = [box(X0 + inner - 0.01, X1 - inner + 0.01, Y0 + inner, Y0 + inner + DECK_W, DECK_Z - 0.15, DECK_Z),
      box(X0 + inner - 0.01, X1 - inner + 0.01, Y1 - inner - DECK_W, Y1 - inner, DECK_Z - 0.152, DECK_Z),
      box(X0 + inner, X0 + inner + DECK_W, Y0 + inner + DECK_W - 0.01, Y1 - inner - DECK_W + 0.01, DECK_Z - 0.154, DECK_Z - 0.002),
      box(X1 - inner - DECK_W, X1 - inner, Y0 + inner + DECK_W - 0.01, Y1 - inner - DECK_W + 0.01, DECK_Z - 0.156, DECK_Z - 0.002)]
obj("Walkway_Deck", dk, "floor_metal", PC)
posts = []
ix0, ix1, iy0, iy1 = X0 + inner + DECK_W - 0.1, X1 - inner - DECK_W + 0.1, Y0 + inner + DECK_W - 0.1, Y1 - inner - DECK_W + 0.1
for x in [ix0 + k * (ix1 - ix0) / 11 for k in range(12)]:
    for y in (iy0, iy1):
        if not any(abs(x - GATES[g][1]) < GATES[g][2] / 2 + 0.6 for g in GATES if GATES[g][0] in "SN" and (y > 0) == (GATES[g][0] == "N")):
            posts.append(box(x - 0.1, x + 0.1, y - 0.1, y + 0.1, -0.2, DECK_Z - 0.15))
for y in [iy0 + k * (iy1 - iy0) / 9 for k in range(1, 9)]:
    for x in (ix0, ix1):
        if not any(abs(y - GATES[g][1]) < GATES[g][2] / 2 + 0.6 for g in GATES if GATES[g][0] in "EW" and (x > 0) == (GATES[g][0] == "E")):
            posts.append(box(x - 0.1, x + 0.1, y - 0.1, y + 0.1, -0.2, DECK_Z - 0.15))
obj("Walkway_Posts", posts, "dark_metal", PC, rusty=True)

# stairs up to the walkway, one beside each gate (running along the wall, inboard of the deck)
STAIRS = {"East": ("y", ix1 - 1.9, ix1 - 0.15, -11.2, -17.5), "North": ("x", 8.6, 14.9, iy1 - 1.9, iy1 - 0.15),
          "West": ("y", ix0 + 0.15, ix0 + 1.9, 5.8, -0.5)}
rail_gaps = {}
for g, st in STAIRS.items():
    if st[0] == "y":
        _, x0_, x1_, ya, yb = st
        ramp_stair(f"Walkway_Stair_{g}", PC, x0_, x1_, ya, yb, 0.0, DECK_Z, rail_sides=("W",) if g == "East" else ("E",))
    else:
        _, xa, xb, y0_, y1_ = st
        # along x: built along y, then turned -90 deg ((x, y) -> (y, -x)); its "E" rail ends up on the inboard side
        ramp_stair(f"Walkway_Stair_{g}", PC, -(y1_), -(y0_), xa, xb, 0.0, DECK_Z, rail_sides=("E",))
        for n in (f"Walkway_Stair_{g}", f"Walkway_Stair_{g}_Treads_NoCol", f"Walkway_Stair_{g}_Rail"):
            o = bpy.data.objects[n]
            o.data.transform(Matrix.Rotation(D(-90), 4, "Z"))
# the deck's inner rail (open where each stair arrives)
railing("Walkway_Rail", PC, [(ix1, iy0 + 0.1), (ix1, -17.6)], DECK_Z)
railing("Walkway_Rail_E2", PC, [(ix1, -11.0), (ix1, iy1 - 0.1)], DECK_Z)
railing("Walkway_Rail_N", PC, [(ix1 - 0.1, iy1), (15.0, iy1)], DECK_Z)
railing("Walkway_Rail_N2", PC, [(8.5, iy1), (ix0 + 0.1, iy1)], DECK_Z)
railing("Walkway_Rail_W", PC, [(ix0, iy1 - 0.1), (ix0, 6.0)], DECK_Z)
railing("Walkway_Rail_W2", PC, [(ix0, -0.6), (ix0, iy0 + 0.1)], DECK_Z)
railing("Walkway_Rail_S", PC, [(ix0 + 0.1, iy0), (ix1 - 0.1, iy0)], DECK_Z)

# guard patrol paths on the walkway (centre of the deck, at deck height) and the guard posts at each gate
GM = "Guard_Markers"
collection(GM, ROOT)
mid = inner + DECK_W / 2
paths = {"South": [(x, Y0 + mid) for x in (-37.5, -24.0, -10.0, 4.0, 18.0, 28.5)],
         "East": [(X1 - mid, y) for y in (-27.5, -16.0, -4.0, 8.0, 18.0, 25.5)],
         "North": [(x, Y1 - mid) for x in (28.5, 18.0, 6.0, -8.0, -22.0, -37.5)],
         "West": [(X0 + mid, y) for y in (25.5, 15.0, 4.0, -8.0, -18.0, -27.5)]}
for wall_name, pts in paths.items():
    for i, (x, y) in enumerate(pts, 1):
        nx, ny = pts[min(i, len(pts) - 1)]
        px_, py_ = pts[i - 2] if i == len(pts) else (x, y)
        dx, dy = (nx - x, ny - y) if i < len(pts) else (x - px_, y - py_)
        e = empty(f"GuardPatrol_{wall_name}_{i:02d}", WORLD, (x, y, DECK_Z), face_yaw(dx, dy), GM, "SINGLE_ARROW", 0.6)
        e["patrol"] = wall_name; e["index"] = i

# guard booths (one per gate) + their guard posts
BOOTHS = {"East": (25.0, 27.6, -2.8, -0.2, "S", (26.3, -4.2), (1, 0)), "North": (5.2, 7.8, 23.0, 25.6, "W", (4.4, 24.3), (0, 1)),
          "West": (-37.6, -35.0, 10.0, 12.6, "E", (-37.2, 5.2), (-1, 0))}   # (the west post beside its narrow gate, not in it)
for g, (bx0, bx1, by0, by1, door, post, look) in BOOTHS.items():
    pre = f"GuardBooth_{g}"
    col = collection(pre, collection(GC))
    ops = {door: [((bx0 + bx1) / 2 if door in "SN" else (by0 + by1) / 2, 1.4, -0.4, 2.3, "door")]}
    win_side = {"S": "N", "N": "S", "W": "E", "E": "W"}
    for s in "SNWE":
        if s != door:
            ops.setdefault(s, []).append(((bx0 + bx1) / 2 if s in "SN" else (by0 + by1) / 2, 1.3, 1.1, 1.9))
    obj(pre + "_Walls", room_walls(bx0, bx1, by0, by1, -0.3, 2.85, 0.18, ops), "ash_grey", pre)
    exterior_trim(pre, pre, bx0, bx1, by0, by1, 0.18, 2.85, ops, skirt=0.6)
    obj(pre + "_Windows_Glass", glass(ops, bx0, bx1, by0, by1, 0.18), "glass_dark", pre)
    floor_slab(pre + "_Floor", pre, bx0, bx1, by0, by1, 0.1, 0.4, "floor_metal")
    obj(pre + "_Roof", [box(bx0 - 0.3, bx1 + 0.3, by0 - 0.3, by1 + 0.3, 2.82, 3.0)], "rust", pre, rusty=True)
    obj(pre + "_Desk", [box(bx0 + 0.15, bx1 - 0.15, by1 - 0.65, by1 - 0.12, 0.0, 0.85) if door != "N" else
                        box(bx0 + 0.15, bx1 - 0.15, by0 + 0.12, by0 + 0.65, 0.0, 0.85)], "ash_grey_dark", pre)
    obj(pre + "_CeilingLight", [box((bx0 + bx1) / 2 - 0.3, (bx0 + bx1) / 2 + 0.3, (by0 + by1) / 2 - 0.15, (by0 + by1) / 2 + 0.15, 2.72, 2.78)], "white_panel", pre)
    light(f"Light_{pre}_Interior", WORLD, ((bx0 + bx1) / 2, (by0 + by1) / 2, 2.4), 40, (1.0, 0.92, 0.8), radius=0.2)
    for k, nm in enumerate(("Booth", "Gate")):
        if nm == "Booth":
            p, f = ((bx0 + bx1) / 2, (by0 + by1) / 2), look
        else:
            p, f = post, look
        e = empty(f"GuardPost_{g}_{nm}", WORLD, (p[0], p[1], 0.1 if nm == "Booth" else 0.0), face_yaw(*f), GM, "ARROWS", 0.5)
        e["gate"] = g

# ======================================================================= the plaza
PZ = "Plaza"
collection(PZ, ROOT)
PX0, PX1, PY0, PY1 = -16.0, 10.0, -9.0, 9.0
obj("Plaza_Paving", [box(PX0, PX1, PY0, PY1, -0.1, 0.06)], "concrete", PZ)
joints = [box(x - 0.03, x + 0.03, PY0, PY1, 0.06, 0.066) for x in [PX0 + 3.25 * k for k in range(1, 8)]]
joints += [box(PX0, PX1, y - 0.03, y + 0.03, 0.06, 0.066) for y in [PY0 + 3.0 * k for k in range(1, 6)]]
obj("Plaza_PavingJoints_NoCol", joints, "dark_metal", PZ)
obj("Plaza_Curb_NoCol", [box(PX0 - 0.2, PX1 + 0.2, PY0 - 0.2, PY0, 0.0, 0.05), box(PX0 - 0.2, PX1 + 0.2, PY1, PY1 + 0.2, 0.0, 0.05),
                         box(PX0 - 0.2, PX0, PY0, PY1, 0.0, 0.05), box(PX1, PX1 + 0.2, PY0, PY1, 0.0, 0.05)], "ash_grey_dark", PZ)
# streets from the gates (packed dirt, drawn on the ground)
obj("Street_East_NoCol", [box(PX1 + 0.2, X1 + 1.4, -9.6, -4.4, 0.0, 0.03)], "packed_dirt", PZ)
obj("Street_North_NoCol", [box(0.3, 4.7, PY1 + 0.2, Y1 + 1.4, 0.0, 0.03)], "packed_dirt", PZ)
obj("Street_West_NoCol", [box(X0 - 1.4, PX0 - 0.2, 5.0, 11.0, 0.0, 0.03)], "packed_dirt", PZ)
obj("Street_South_NoCol", [box(-3.0, 3.0, -13.0, PY0 - 0.2, 0.0, 0.03)], "packed_dirt", PZ)
# the drill monument: Kessler's first bore rig, "Old Stubborn", its bit driven into a plinth in the middle
MX, MY = -3.0, 0.0
obj("Plaza_Monument_Step", [prism([(MX + 2.9 * math.cos(D(22.5 + 45 * k)), MY + 2.9 * math.sin(D(22.5 + 45 * k))) for k in range(8)], 0.0, 0.22)], "concrete", PZ)
obj("Plaza_Monument_Plinth", [prism([(MX + 2.2 * math.cos(D(22.5 + 45 * k)), MY + 2.2 * math.sin(D(22.5 + 45 * k))) for k in range(8)], 0.2, 0.62)], "ash_grey", PZ, rusty=True)
bit = []
for k in range(7):                                     # a fluted bit: stacked, twisting, narrowing collars
    z0, z1 = 0.6 + k * 0.55, 0.6 + (k + 1) * 0.55
    r0, r1 = 0.18 + k * 0.09, 0.18 + (k + 1) * 0.09
    bit.append(rotz(cylz(0, 0, z0, z1, r0, 6, r1), D(17 * k)))
bit.append(cylz(0, 0, 4.45, 5.2, 0.62, 10))
bit = [xform(p, Matrix.Translation((MX, MY, 0)) @ Matrix.Rotation(D(9), 4, "Y")) for p in bit]
obj("Plaza_DrillMonument_Bit", bit, "rust", PZ, rusty=True)
legs = []
for a in (45, 135, 225, 315):
    bx, by = MX + 1.8 * math.cos(D(a)), MY + 1.8 * math.sin(D(a))
    L = math.hypot(1.55, 6.6)
    leg = box(-0.11, 0.11, -0.11, 0.11, 0, L)
    tilt = math.atan2(1.55, 6.6)
    leg = xform(leg, Matrix.Translation((bx, by, 0.62)) @ Matrix.Rotation(D(a - 90), 4, "Z") @ Matrix.Rotation(tilt, 4, "X"))
    legs.append(leg)
for z, r in ((2.6, 1.32), (4.6, 0.86)):
    legs += [box(MX - r, MX + r, MY - r - 0.06, MY - r + 0.06, z, z + 0.1), box(MX - r, MX + r, MY + r - 0.06, MY + r + 0.06, z + 0.002, z + 0.1),
             box(MX - r - 0.06, MX - r + 0.06, MY - r, MY + r, z + 0.004, z + 0.1), box(MX + r - 0.06, MX + r + 0.06, MY - r, MY + r, z + 0.006, z + 0.1)]
legs.append(box(MX - 0.45, MX + 0.45, MY - 0.45, MY + 0.45, 7.15, 7.55))
obj("Plaza_DrillMonument_Derrick", legs, "dark_metal", PZ, rusty=True)
obj("Plaza_DrillMonument_Motor", [box(MX + 0.9, MX + 1.9, MY - 0.55, MY + 0.55, 0.62, 1.6), cylx(MX + 0.5, MX + 0.95, MY, 1.15, 0.28, 10)],
    "olive", PZ, rusty=True)
obj("Plaza_DrillMonument_HazardBands_NoCol", [cylz(MX, MY, 0.62, 0.7, 2.21, 8), box(MX + 0.89, MX + 1.91, MY - 0.56, MY + 0.56, 1.45, 1.52)], "hazard", PZ)
obj("Plaza_DrillMonument_Beacon", [cylz(MX, MY, 7.55, 7.8, 0.15, 8)], "amber", PZ)
light("Light_Plaza_Monument_Beacon", WORLD, (MX, MY, 8.0), 60, (1.0, 0.62, 0.25))
sign("Plaza_DrillMonument_Plaque", PZ, Frame((MX, MY, 0), D(180)), (0, 2.06, 0.42), 2.0, 0.34,
     "KESSLER DEEPWORKS\nBORE RIG No.1  'OLD STUBBORN'", 0.08, (0, 1, 0), plate="sign_paint", ink="dark_metal", stripe=False)
# benches round the monument, facing it
for i, a in enumerate((0, 90, 180, 270), 1):
    bx, by = MX + 4.6 * math.cos(D(a)), MY + 4.6 * math.sin(D(a))
    bench(f"Plaza_Bench_{i:02d}", PZ, Frame((bx, by, 0.06), face_yaw(MX - bx, MY - by)), half=0.9)
# the Wanted Board on the plaza's east edge (it faces west across the plaza; terminal in front)
WB = Frame((8.6, 2.5, 0.06), D(90))
obj("Plaza_WantedBoard", [box(-0.9, 0.9, 0, 0.1, 0.85, 2.45), box(-0.85, -0.75, 0.0, 0.1, 0.0, 0.85), box(0.75, 0.85, 0.0, 0.1, 0.0, 0.85)], "dark_metal", PZ, WB)
obj("Plaza_WantedBoard_Screen", [box(-0.8, 0.8, 0.1, 0.12, 0.95, 2.3)], "screen", PZ, WB)
obj("Plaza_WantedBoard_Header", [box(-0.8, 0.8, 0.06, 0.14, 2.34, 2.43)], "amber", PZ, WB)
obj("Plaza_WantedBoard_Roof", [box(-1.15, 1.15, -0.25, 0.75, 2.62, 2.72)], "rust", PZ, WB, rusty=True)
posters = [box(px - 0.13, px + 0.13, 0.12, 0.132, pz - 0.18, pz + 0.18) for px, pz in
           [(-0.55, 1.85), (-0.2, 1.9), (0.15, 1.82), (0.5, 1.88), (-0.45, 1.35), (0.0, 1.4), (0.42, 1.32)]]
obj("Plaza_WantedBoard_Posters_NoCol", posters, "sign_paint", PZ, WB)
terminal("Plaza_WantedBoard", PZ, WB, 0.0, 0.45)
npc("NPC_WantedBoard", *WB.at(0.0, 0.45, 0.0), -1, 0, "wanted_board", "interactable")
# lamp posts at the corners and string lights across
LAMPS = [(PX0 + 0.6, PY0 + 0.6), (PX1 - 0.6, PY0 + 0.6), (PX0 + 0.6, PY1 - 0.6), (PX1 - 0.6, PY1 - 0.6), (-3.0, PY0 + 0.6), (-3.0, PY1 - 0.6)]
for i, (lx, ly) in enumerate(LAMPS, 1):
    obj(f"Plaza_LampPost_{i:02d}", [cylz(lx, ly, 0.0, 4.6, 0.08, 8), box(lx - 0.25, lx + 0.25, ly - 0.25, ly + 0.25, 0.0, 0.3)], "dark_metal", PZ, rusty=True)
    obj(f"Plaza_LampPost_{i:02d}_Lamp", [cylz(lx, ly, 4.6, 4.9, 0.22, 8, 0.12)], "amber", PZ)
    light(f"Light_Plaza_Lamp_{i:02d}", WORLD, (lx, ly, 4.4), 150, (1.0, 0.72, 0.42), radius=0.2)
bulbs = []
for (ax, ay), (bx, by) in (((PX0 + 0.6, PY0 + 0.6), (-3.0, PY0 + 0.6)), ((-3.0, PY0 + 0.6), (PX1 - 0.6, PY0 + 0.6)),
                           ((PX0 + 0.6, PY1 - 0.6), (-3.0, PY1 - 0.6)), ((-3.0, PY1 - 0.6), (PX1 - 0.6, PY1 - 0.6))):
    for k in range(1, 12):
        t = k / 12
        x, y = ax + (bx - ax) * t, ay + (by - ay) * t
        z = 4.5 - 1.1 * math.sin(math.pi * t)
        bulbs.append(cylz(x, y, z - 0.08, z, 0.05, 6))
obj("Plaza_StringLights_NoCol", bulbs, "bulb", PZ)
# a few planters, barrels and crates round the edge
for i, (x, y) in enumerate([(PX0 + 1.4, -4.0), (PX0 + 1.4, 4.0), (PX1 - 1.2, -0.5)], 1):
    obj(f"Plaza_Planter_{i:02d}", [box(x - 0.7, x + 0.7, y - 0.45, y + 0.45, 0.06, 0.62)], "wood_dark", PZ, rusty=True)
    obj(f"Plaza_Planter_{i:02d}_Scrub_NoCol", [rotz(cylz(x + dx, y + dy, 0.6, 0.6 + h, 0.12, 5, 0.02), D(rnd.uniform(0, 90)))
                                               for dx, dy, h in ((-0.35, 0.1, 0.6), (0.0, -0.1, 0.85), (0.35, 0.12, 0.5))], "olive", PZ)
barrel("Plaza_Barrels", PZ, [(PX1 - 0.8, -7.6), (PX1 - 1.45, -7.9), (PX0 + 0.9, 7.6)])
crate("Plaza_Crate_01", PZ, PX0 + 1.0, -7.4, 0.06, (0.9, 0.9, 0.75), "olive", 0.2)
crate("Plaza_Crate_02", PZ, PX0 + 1.1, -7.5, 0.81, (0.6, 0.6, 0.5), "rust", -0.3)

# ======================================================================= (1) the Main Hall: Concourse below, Command Post above
MH = "Main_Hall"
collection(MH, ROOT)
HX0, HX1, HY0, HY1 = -23.0, -3.0, 12.0, 24.0
HT = 0.4
G0, SLAB, UP, ROOF_Z = 0.12, 4.2, 4.5, 7.7
mh_ops = {
    "S": [(-13.0, 4.0, -0.4, 3.3), (-20.0, 3.0, 1.0, 2.6), (-6.0, 2.4, 1.0, 2.6),            # wide doors, windows below
          (-8.8, 2.4, UP, 7.1, "door"), (-20.0, 3.0, 5.4, 6.8), (-14.5, 3.0, 5.4, 6.8)],            # the balcony door, windows above
    "N": [(-8.0, 2.0, 1.2, 2.6), (-16.85, 2.0, 5.4, 6.8)],
    "W": [(18.0, 2.4, 1.2, 2.6), (18.0, 2.4, 5.4, 6.8)],
    "E": [(15.5, 2.0, 1.2, 2.6), (20.0, 2.4, 5.4, 6.8)],
}
obj("MainHall_Walls", room_walls(HX0, HX1, HY0, HY1, -0.3, ROOF_Z + 0.02, HT, mh_ops), "ash_grey", MH)
exterior_trim("MainHall", MH, HX0, HX1, HY0, HY1, HT, ROOF_Z, mh_ops)
obj("MainHall_Windows_Glass", glass(mh_ops, HX0, HX1, HY0, HY1, HT), "glass_dark", MH)
obj("MainHall_Door_Frame", door_frames(mh_ops, HX0, HX1, HY0, HY1, HT), "dark_metal", MH)
obj("MainHall_Facade_Bands_NoCol", [box(HX0 - 0.23, HX1 + 0.23, HY0 - 0.23, HY0 - 0.2, 4.05, 4.25)], "rust", MH)
floor_slab("MainHall_Floor", MH, HX0, HX1, HY0, HY1, G0, 0.42, "wood_dark")
floor_slab("CommandPost_Floor", MH, HX0 + HT / 2 - 0.005, HX1 - HT / 2 + 0.005, HY0 + HT / 2 - 0.005, HY1 - HT / 2 + 0.005, UP, UP - SLAB, "floor_metal")
roof_slab("MainHall", MH, HX0, HX1, HY0, HY1, ROOF_Z, HT, parapet=0.5)
obj("MainHall_RoofVents", [box(-9.5, -7.5, 21.0, 22.4, ROOF_Z + 0.25, ROOF_Z + 0.95), cylz(-12.0, 21.5, ROOF_Z + 0.25, ROOF_Z + 1.4, 0.3, 8)],
    "dark_metal", MH, rusty=True)
sign("MainHall_Sign", MH, WORLD, (-13.0, HY0 - 0.27, 3.8), 4.6, 0.6, "ASHFALL  CONCOURSE", 0.36, (0, -1, 0), plate="dark_metal", ink="amber")
light("Light_MainHall_Sign", WORLD, (-13.0, HY0 - 1.2, 3.4), 30, (1.0, 0.7, 0.35), kind="SPOT").rotation_euler = (D(60), 0, 0)
ceiling_lights("MainHall", "MainHall", MH, [(-19.0, 15.5), (-13.0, 15.5), (-7.0, 15.5), (-19.0, 20.5), (-13.0, 20.5), (-7.0, 20.5)], SLAB - 0.02, 220)
ceiling_lights("CommandPost", "CommandPost", MH, [(-18.5, 15.8), (-12.0, 15.8), (-6.5, 15.8), (-15.0, 20.8), (-8.0, 20.8)], ROOF_Z - 0.02, 200)
# the balcony along the front (the Command Post opens onto it), the landing and the exterior stair down the east side
BY0 = 9.5
obj("MainHall_Balcony", [box(HX0 - 0.2, HX1 + 0.01, BY0, HY0 - HT / 2 + 0.01, SLAB, UP), box(HX1, 0.5, BY0, 13.0, SLAB + 0.002, UP)], "floor_metal", MH)
obj("MainHall_Balcony_Posts", [box(x - 0.14, x + 0.14, BY0 + 0.1, BY0 + 0.38, -0.2, SLAB) for x in (-22.6, -16.0, -9.6)] +
    [box(0.08, 0.36, y - 0.14, y + 0.14, -0.2, SLAB) for y in (9.75, 12.8)], "dark_metal", MH, rusty=True)
railing("MainHall_Balcony_Rail", MH, [(HX0 - 0.15, HY0 - 0.25), (HX0 - 0.15, BY0 + 0.05), (0.45, BY0 + 0.05), (0.45, 12.95)], UP)
ramp_stair("MainHall_Stair", MH, -2.8, 0.5, 22.4, 13.0, 0.0, UP, rail_sides=("E",))
obj("MainHall_Stair_Landing_Edge_NoCol", [box(-2.8, 0.5, 12.96, 13.04, UP - 0.25, UP + 0.005)], "hazard", MH)

# ---- the Concourse (ground floor): Tamsin's galley on the back wall, benches and tables, a notice board
GZ = G0
GW = Frame((-20.2, HY1 - HT / 2, GZ), D(180))              # x along the back wall (from the east), +y into the room
G = sub(GW, 0.0, 0.0, 0)                                    # stove + hood
obj("Galley_Stove", [box(-0.55, 0.55, 0, 0.65, 0, 0.88)], "dark_metal", MH, G)
obj("Galley_Stove_Top", [box(-0.55, 0.55, 0, 0.65, 0.88, 0.91)], "floor_metal", MH, G)
obj("Galley_Stove_Burners_NoCol", [cylz(-0.25, 0.36, 0.91, 0.925, 0.12, 12), cylz(0.25, 0.36, 0.91, 0.925, 0.12, 12)], "amber", MH, G)
obj("Galley_Stove_Pots", [cylz(-0.25, 0.36, 0.925, 1.13, 0.14, 10), cylz(0.25, 0.36, 0.925, 1.02, 0.17, 10, 0.15)], "rust", MH, G)
obj("Galley_Stove_Oven", [box(-0.4, 0.4, 0.65, 0.66, 0.15, 0.6)], "glass_dark", MH, G)
obj("Galley_Hood", [box(-0.5, 0.5, 0, 0.5, 1.95, 2.15), prism([(-0.5, 0), (0.5, 0), (0.25, 0.25), (-0.25, 0.25)], 2.15, 2.35),
                    cylz(0, 0.12, 2.35, 3.9, 0.1, 8)], "dark_metal", MH, G, rusty=True)
light("Light_MainHall_Interior_Galley", G, (0, 0.9, 1.9), 55, (1.0, 0.72, 0.42), radius=0.2)
P = sub(GW, -1.6, 0.0, 0)                                   # pantry shelves (east of the stove... local x runs west)
obj("Galley_PantryShelves", [box(-0.72, -0.66, 0, 0.38, 0, 1.72), box(0.66, 0.72, 0, 0.38, 0, 1.72)]
    + [box(-0.66, 0.66, 0, 0.38, z, z + 0.035) for z in (0.12, 0.55, 0.98, 1.41)], "wood_dark", MH, P)
goods_a, goods_b, goods_c = [], [], []
rr = random.Random(11)
for z in (0.155, 0.585, 1.015, 1.445):
    x = -0.6
    while x < 0.55:
        if rr.random() < 0.45:
            r = rr.uniform(0.045, 0.065); h = rr.uniform(0.12, 0.2)
            (goods_a if rr.random() < 0.5 else goods_c).append(cylz(x + r, 0.2, z, z + h, r, 8)); x += 2 * r + 0.03
        else:
            w = rr.uniform(0.14, 0.22)
            goods_b.append(box(x, x + w, 0.06, 0.34, z, z + rr.uniform(0.14, 0.3))); x += w + 0.03
obj("Galley_PantryGoods_Cans", goods_a, "rust", MH, P)
obj("Galley_PantryGoods_Jars", goods_c, "sign_paint", MH, P)
obj("Galley_PantryGoods_Boxes", goods_b, "olive", MH, P)
C3 = sub(GW, -4.0, 0.0, 0)                                  # serving counter + stools
obj("Galley_Counter", [box(-0.9, 0.9, 0, 0.55, 0, 0.98)], "wood", MH, C3)
obj("Galley_Counter_Top", [box(-0.95, 0.95, 0, 0.66, 0.98, 1.03)], "wood_dark", MH, C3)
obj("Galley_Counter_Bowls", [cylz(-0.4, 0.35, 1.03, 1.09, 0.08, 8, 0.1), cylz(0.3, 0.3, 1.03, 1.09, 0.08, 8, 0.1)], "ash_grey", MH, C3)
for i, x in enumerate((-0.6, 0.0, 0.6), 1):
    stool(f"Galley_Stool_{i:02d}", MH, C3, x, 1.05)
npc("NPC_Tamsin", *G.at(0.0, 1.05, 0.0), 0, -1, "tamsin")
# benches along the east wall and under the front windows, tables with stools in the middle
bench("Concourse_Bench_01", MH, Frame((HX1 - HT / 2, 15.5, GZ), D(90)), half=0.9)
bench("Concourse_Bench_02", MH, Frame((HX1 - HT / 2, 19.8, GZ), D(90)), half=0.9)
bench("Concourse_Bench_03", MH, Frame((-20.0, HY0 + HT / 2, GZ), 0.0), half=1.1)
bench("Concourse_Bench_04", MH, Frame((-6.0, HY0 + HT / 2, GZ), 0.0), half=0.9)
for i, (tx, ty) in enumerate([(-9.5, 17.5), (-14.5, 18.2), (-18.5, 16.8)], 1):
    obj(f"Concourse_Table_{i:02d}", [box(tx - 0.8, tx + 0.8, ty - 0.5, ty + 0.5, 0.72, 0.78)], "wood", MH, WORLD, (0, 0, GZ))
    obj(f"Concourse_Table_{i:02d}_Legs", [box(tx + sx * 0.7 - 0.04, tx + sx * 0.7 + 0.04, ty + sy * 0.4 - 0.04, ty + sy * 0.4 + 0.04, 0.0, 0.72)
                                         for sx in (-1, 1) for sy in (-1, 1)], "dark_metal", MH, WORLD, (0, 0, GZ))
    for k, (sx, sy) in enumerate(((0, -0.95), (0, 0.95), (-1.15, 0)), 1):
        stool(f"Concourse_Stool_{i:02d}{k}", MH, Frame((tx + sx, ty + sy, GZ), 0.0), 0, 0)
obj("Concourse_NoticeBoard", [box(-11.0, -9.2, HY1 - HT / 2 - 0.06, HY1 - HT / 2, 1.0, 2.2)], "wood_dark", MH)
obj("Concourse_NoticeBoard_Notes_NoCol", [box(x - 0.14, x + 0.14, HY1 - HT / 2 - 0.075, HY1 - HT / 2 - 0.06, z - 0.18, z + 0.18)
                                          for x, z in ((-10.6, 1.8), (-10.2, 1.5), (-9.7, 1.85), (-10.4, 1.25), (-9.6, 1.35))], "sign_paint", MH)
for i, (tx, ty) in enumerate([(-12.0, 21.0), (-7.2, 14.8)], 4):
    obj(f"Concourse_Table_{i:02d}", [box(tx - 0.8, tx + 0.8, ty - 0.5, ty + 0.5, 0.72, 0.78)], "wood", MH, WORLD, (0, 0, GZ))
    obj(f"Concourse_Table_{i:02d}_Legs", [box(tx + sx * 0.7 - 0.04, tx + sx * 0.7 + 0.04, ty + sy * 0.4 - 0.04, ty + sy * 0.4 + 0.04, 0.0, 0.72)
                                         for sx in (-1, 1) for sy in (-1, 1)], "dark_metal", MH, WORLD, (0, 0, GZ))
    for k, (sx, sy) in enumerate(((0, -0.95), (0, 0.95)), 1):
        stool(f"Concourse_Stool_{i:02d}{k}", MH, Frame((tx + sx, ty + sy, GZ), 0.0), 0, 0)
obj("Concourse_Rug_NoCol", [box(-20.2, -8.0, 15.2, 20.0, 0.0, 0.012)], "olive", MH, WORLD, (0, 0, GZ), dark_variant=True)
# the galley's serving bar in front of the stove (Tamsin works behind it) and stools for the queue
obj("Galley_ServingBar", [box(-22.3, -18.4, 21.35, 21.9, 0.0, 1.0)], "wood", MH, WORLD, (0, 0, GZ), rusty=True)
obj("Galley_ServingBar_Top", [box(-22.35, -18.35, 21.25, 22.0, 1.0, 1.05)], "wood_dark", MH, WORLD, (0, 0, GZ))
obj("Galley_ServingBar_Pots", [cylz(x, 21.6, 1.05, 1.18, 0.09, 8) for x in (-21.6, -20.9)] + [box(-19.6, -19.1, 21.4, 21.8, 1.05, 1.12)], "ash_grey", MH, WORLD, (0, 0, GZ))
# (no stools at the bar: F takes the nearest seat or person, and Tamsin must be the nearest at her bar)
obj("Galley_WallShelf", [box(-22.79, -22.45, 19.2, 21.0, 1.55, 1.59), box(-22.79, -22.45, 19.2, 21.0, 1.95, 1.99)], "wood_dark", MH, WORLD, (0, 0, GZ))
obj("Galley_WallShelf_Mugs_NoCol", [cylz(-22.6, y, 1.59, 1.7, 0.045, 6) for y in (19.4, 19.7, 20.0, 20.5)] +
    [cylz(-22.6, y, 1.99, 2.14, 0.06, 6) for y in (19.5, 20.1, 20.7)], "rust", MH, WORLD, (0, 0, GZ))
# pipes along the ceiling, pendant lamps over the tables, notices and posters
obj("Concourse_Pipes_NoCol", [xform(cylx(HX0 + 0.3, HX1 - 0.3, 0, 0, r, 8), Matrix.Translation((0, y, z))) for y, z, r in
                              ((23.35, 3.85, 0.09), (23.0, 3.9, 0.06), (12.7, 3.88, 0.07))], "dark_metal", MH, rusty=True)
pend, bulbs = [], []
for tx, ty in [(-9.5, 17.5), (-14.5, 18.2), (-18.5, 16.8), (-12.0, 21.0), (-7.2, 14.8)]:
    pend += [cylz(tx, ty, 2.55, 2.75, 0.32, 8, 0.12), cylz(tx, ty, 2.75, SLAB - G0, 0.012, 4)]
    bulbs.append(cylz(tx, ty, 2.5, 2.56, 0.12, 8))
obj("Concourse_Pendants_NoCol", pend, "dark_metal", MH, WORLD, (0, 0, GZ))
obj("Concourse_PendantBulbs_NoCol", bulbs, "bulb", MH, WORLD, (0, 0, GZ))
obj("Concourse_Posters_NoCol", [box(-22.795, -22.785, y - 0.35, y + 0.35, 1.4, 2.3) for y in (14.5, 16.0)] +
    [box(-3.215, -3.205, y - 0.35, y + 0.35, 1.4, 2.3) for y in (17.6, 22.4)], "sign_paint", MH, WORLD, (0, 0, GZ))
crate("Concourse_Crate_01", MH, -4.2, 23.0, GZ, (0.8, 0.8, 0.7), "olive", 0.1)
crate("Concourse_Crate_02", MH, -4.25, 23.05, GZ + 0.7, (0.6, 0.6, 0.5), "rust", -0.2)
barrel("Concourse_WaterDrum", MH, [(-22.1, 13.3)], "ash_grey", 0.32, 1.0, GZ)

# ---- the Command Post (upper floor): the monitor wall, comms desk, drone status board, a map table; Mira
UZ = UP
M = Frame((-14.0, HY1 - HT / 2, UZ), D(180))               # monitor wall on the back wall
obj("CommandPost_MonitorWall", [box(-1.6, 1.6, 0, 0.06, 1.0, 2.55)], "dark_metal", MH, M)
scr, warn = [], []
for r_, z in enumerate((1.12, 1.82)):
    for c_, x in enumerate((-1.05, 0.0, 1.05)):
        (warn if (r_, c_) in ((0, 2), (1, 0)) else scr).append(box(x - 0.48, x + 0.48, 0.06, 0.08, z, z + 0.6))
obj("CommandPost_MonitorWall_Screens", scr, "screen", MH, M)
obj("CommandPost_MonitorWall_AlertScreens", warn, "amber", MH, M)
obj("CommandPost_MonitorDesk", [box(-1.45, 1.45, 0, 0.72, 0, 0.78), xform(rotx(box(-1.45, 1.45, -0.3, 0, 0, 0.04), D(18)), Matrix.Translation((0, 0.72, 0.78)))],
    "ash_grey_dark", MH, M)
obj("CommandPost_MonitorDesk_Keys", [box(-1.2, -0.4, 0.08, 0.38, 0.78, 0.8), box(0.4, 1.2, 0.08, 0.38, 0.78, 0.8)], "cyan", MH, M)
light("Light_CommandPost_Interior_Monitors", M, (0, 0.9, 1.8), 40, (0.35, 0.8, 1.0), radius=0.4)
K = Frame((HX0 + HT / 2, 16.2, UZ), D(-90))                 # comms desk on the west wall
obj("CommandPost_CommsDesk", [box(-1.0, 1.0, 0, 0.75, 0.74, 0.79), box(-0.95, -0.85, 0.05, 0.7, 0, 0.74), box(0.85, 0.95, 0.05, 0.7, 0, 0.74),
                              box(-0.85, 0.85, 0.05, 0.1, 0.3, 0.74)], "ash_grey_dark", MH, K)
obj("CommandPost_CommsRadio", [box(-0.75, -0.1, 0.05, 0.42, 0.79, 1.1), box(-0.7, -0.62, 0.15, 0.23, 1.1, 1.75)], "olive", MH, K)
obj("CommandPost_CommsRadio_Dials_NoCol", [box(-0.7, -0.15, 0.42, 0.43, 0.86, 1.04)], "amber", MH, K)
obj("CommandPost_CommsScreen", [xform(rotx(box(-0.32, 0.32, 0, 0.03, 0, 0.42), D(-12)), Matrix.Translation((0.45, 0.12, 0.82)))], "dark_metal", MH, K)
obj("CommandPost_CommsScreen_Display_NoCol", [xform(rotx(box(-0.28, 0.28, 0.03, 0.035, 0.03, 0.39), D(-12)), Matrix.Translation((0.45, 0.12, 0.82)))], "screen", MH, K)
obj("CommandPost_CommsMic", [cylz(0.05, 0.5, 0.79, 0.81, 0.07, 8), cylz(0.05, 0.5, 0.81, 1.05, 0.012, 6), cylz(0.05, 0.5, 1.05, 1.1, 0.03, 6)], "dark_metal", MH, K)
stool("CommandPost_CommsChair", MH, K, 0.1, 1.15)
DS = Frame((HX1 - HT / 2, 18.0, UZ), D(90))                 # drone-status display on the east wall
obj("CommandPost_DroneStatus", [box(-0.6, 0.6, 0, 0.36, 0, 0.8), box(-0.6, 0.6, 0, 0.08, 0.8, 2.2)], "dark_metal", MH, DS)
obj("CommandPost_DroneStatus_Screen", [box(-0.52, 0.52, 0.08, 0.1, 0.9, 2.1)], "glass_dark", MH, DS)
icons_ok, icons_bad = [], []
for i in range(6):
    x = -0.36 + (i % 3) * 0.36; z = 1.75 - (i // 3) * 0.5
    (icons_bad if i in (2, 4) else icons_ok).append(box(x - 0.12, x + 0.12, 0.1, 0.112, z - 0.16, z + 0.16))
obj("CommandPost_DroneStatus_Icons_NoCol", icons_ok, "cyan", MH, DS)
obj("CommandPost_DroneStatus_Alerts_NoCol", icons_bad, "amber", MH, DS)
drone = [cbox(0, 0, 0.84, 0.14, 0.14, 0.08)] + [rotz(cbox(0.1, 0, 0.84, 0.1, 0.03, 0.02), D(45 + 90 * i)) for i in range(4)]
obj("CommandPost_DroneStatus_ScoutDrone", [xform(p, Matrix.Translation((0.3, 0.23, 0))) for p in drone], "ash_grey_dark", MH, DS)
obj("CommandPost_MapTable", [box(-17.8, -15.0, 16.4, 18.2, 0.85, 0.95), box(-17.5, -15.3, 16.7, 17.9, 0.0, 0.85)], "ash_grey_dark", MH, WORLD, (0, 0, UZ))
obj("CommandPost_MapTable_Display_NoCol", [box(-17.65, -15.15, 16.55, 18.05, 0.95, 0.96)], "screen", MH, WORLD, (0, 0, UZ))
obj("CommandPost_MapTable_Markers_NoCol", [cylz(x, y, 0.96, 1.02, 0.05, 6) for x, y in ((-17.2, 16.9), (-16.0, 17.7), (-15.5, 17.0))], "amber", MH, WORLD, (0, 0, UZ))
obj("CommandPost_Lockers", [box(-22.75, -22.3, y - 0.45, y + 0.45, 0.0, 2.0) for y in (21.2, 22.2, 23.2)], "olive", MH, WORLD, (0, 0, UZ), rusty=True)
for i, (x, y, yaw) in enumerate([(-8.6, HY1 - HT / 2, D(180)), (-6.2, HY1 - HT / 2, D(180)), (-11.5, HY0 + HT / 2, 0.0)], 1):
    C = Frame((x, y, UZ), yaw)                              # consoles along the walls
    obj(f"CommandPost_Console_{i:02d}", [box(-1.0, 1.0, 0, 0.7, 0, 0.8), box(-1.0, 1.0, 0, 0.12, 0.8, 1.55)], "ash_grey_dark", MH, C)
    obj(f"CommandPost_Console_{i:02d}_Screen_NoCol", [box(-0.85, -0.05, 0.12, 0.13, 0.9, 1.45), box(0.05, 0.85, 0.12, 0.13, 0.9, 1.45)],
        "screen" if i != 2 else "amber", MH, C)
    obj(f"CommandPost_Console_{i:02d}_Keys_NoCol", [box(-0.8, 0.8, 0.25, 0.55, 0.8, 0.815)], "cyan", MH, C)
    stool(f"CommandPost_Stool_{i:02d}", MH, C, 0.0, 1.05)
WMF = Frame((-20.0, HY1 - HT / 2, UZ), D(180))              # the zone map on the back wall
obj("CommandPost_WallMap", [box(-1.9, 1.9, 0, 0.05, 1.05, 2.65)], "sign_paint", MH, WMF)
obj("CommandPost_WallMap_Marks_NoCol", [box(x - 0.06, x + 0.06, 0.05, 0.06, z - 0.06, z + 0.06) for x, z in
                                        ((-1.2, 2.2), (-0.3, 1.5), (0.6, 2.0), (1.4, 1.3), (0.2, 2.4))] +
    [box(-1.6, 1.6, 0.05, 0.055, 1.82, 1.85), box(-0.02, 0.02, 0.05, 0.055, 1.2, 2.5)], "amber", MH, WMF)
obj("CommandPost_CableRuns_NoCol", [xform(cylx(HX0 + 0.3, HX1 - 0.3, 0, 0, 0.05, 6), Matrix.Translation((0, y, ROOF_Z - 0.18))) for y in (23.3, 23.1)],
    "dark_metal", MH)
crate("CommandPost_Crate_01", MH, -4.0, 13.2, UZ, (0.8, 0.8, 0.7), "olive", 0.2)
crate("CommandPost_Crate_02", MH, -4.05, 13.25, UZ + 0.7, (0.55, 0.55, 0.45), "ash_grey_dark", -0.3)
obj("CommandPost_Cot", [box(-22.7, -21.9, 13.0, 14.95, 0.0, 0.45)], "olive", MH, WORLD, (0, 0, UZ))
npc("NPC_Mira", -13.8, 17.3, UZ, 1.0, -0.15, "mira")      # by the map table, turned to the balcony door

# ======================================================================= (2) the Trade Deck: an open-front market hall
TD = "Trade_Deck"
collection(TD, ROOT)
TX0, TX1, TY0, TY1 = -31.0, -19.0, -8.0, 4.0
TT, TH = 0.35, 4.0
td_ops = {"N": [(-21.2, 2.0, 1.3, 2.6)], "S": [(-25.0, 2.4, 1.3, 2.6)], "W": [(-2.0, 3.0, 1.3, 2.6)]}
p = []
p += wall_parts("x", TY0, TX0 - TT / 2, TX1 + TT / 2, -0.3, TH + 0.02, TT, td_ops["S"])
p += wall_parts("x", TY1, TX0 - TT / 2, TX1 + TT / 2, -0.3, TH + 0.02, TT, td_ops["N"], 1)
p += wall_parts("y", TX0, TY0 + TT / 2 - 0.005, TY1 - TT / 2 + 0.005, -0.3, TH + 0.02, TT + 0.004, td_ops["W"])
obj("TradeDeck_Walls", p, "sand_ash", TD)
exterior_trim("TradeDeck", TD, TX0, TX1, TY0, TY1, TT, TH, {**td_ops, "E": [(-2.0, 12.5, -0.4, TH + 1.0)]})
obj("TradeDeck_Windows_Glass", glass(td_ops, TX0, TX1, TY0, TY1, TT), "glass_dark", TD)
obj("TradeDeck_FrontPosts", [box(TX1 - 0.2, TX1 + 0.2, y - 0.2, y + 0.2, -0.3, TH) for y in (TY0 + 0.2, -2.0, TY1 - 0.2)] +
    [box(TX1 - 0.21, TX1 + 0.21, TY0 + 0.2, TY1 - 0.2, TH - 0.5, TH + 0.02)], "dark_metal", TD, rusty=True)
floor_slab("TradeDeck_Floor", TD, TX0, TX1 + 0.2, TY0, TY1, 0.12, 0.42, "wood_dark")
roof_slab("TradeDeck", TD, TX0, TX1, TY0, TY1, TH, TT, parapet=0.4, tone="ash_grey_dark")
obj("TradeDeck_RoofSheet_NoCol", [box(TX0 - TT / 2 - 0.1, TX1 + TT / 2 + 0.1, TY0 - TT / 2 - 0.1, TY1 + TT / 2 + 0.1, TH + 0.25, TH + 0.29)], "rust", TD, rusty=True)
aw = [(TX1 + 0.2, TY0 - 0.3, TH - 0.35), (TX1 + 2.7, TY0 - 0.3, TH - 1.05), (TX1 + 2.7, TY1 + 0.3, TH - 1.05), (TX1 + 0.2, TY1 + 0.3, TH - 0.35)]
obj("TradeDeck_Awning", [(aw + [(q[0], q[1], q[2] + 0.06) for q in aw], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])],
    "olive", TD, rusty=True)
obj("TradeDeck_Awning_Posts", [box(TX1 + 2.55, TX1 + 2.67, y - 0.06, y + 0.06, 0.0, TH - 1.0) for y in (TY0 - 0.2, TY1 + 0.2)], "dark_metal", TD)
sign("TradeDeck_Sign", TD, WORLD, (TX1 + 0.24, -2.0, TH - 0.25), 3.6, 0.42, "TRADE  DECK", 0.3, (1, 0, 0), plate="sign_paint", ink="dark_metal", stripe=False)
obj("TradeDeck_Sign_Light_NoCol", [box(TX1 + 0.27, TX1 + 0.31, -3.8, -0.2, TH - 0.5, TH - 0.46)], "amber", TD)
ceiling_lights("TradeDeck", "TradeDeck", TD, [(-27.5, -4.5), (-27.5, 0.5), (-22.5, -2.0)], TH - 0.02, 200)
# Sol's counter (customers on the east side, Sol behind it), shelves of wares behind her
CT = Frame((-26.0, -2.0, 0.12), D(-90))
obj("TradeDeck_Counter", [box(-1.6, 1.6, -0.45, 0.0, 0, 0.98)], "olive", TD, CT, rusty=True)
obj("TradeDeck_Counter_Top", [box(-1.65, 1.65, -0.5, 0.06, 0.98, 1.03)], "wood_dark", TD, CT)
obj("TradeDeck_Counter_Till", [box(0.8, 1.15, -0.38, -0.12, 1.03, 1.2)], "dark_metal", TD, CT)
obj("TradeDeck_Counter_Till_Screen_NoCol", [box(0.85, 1.1, -0.121, -0.118, 1.06, 1.18)], "screen", TD, CT)
obj("TradeDeck_Counter_Wares", [box(-1.25, -0.95, -0.4, -0.1, 1.03, 1.16), cylz(-0.5, -0.25, 1.03, 1.22, 0.07, 8), cylz(-0.25, -0.3, 1.03, 1.15, 0.06, 8)], "rust", TD, CT)
SH = Frame((TX0 + TT / 2, -2.0, 0.12), D(-90))
obj("TradeDeck_Shelves", [box(-2.4, -2.34, 0, 0.5, 0, 2.2), box(2.34, 2.4, 0, 0.5, 0, 2.2), box(-0.03, 0.03, 0, 0.5, 0, 2.2)] +
    [box(-2.34, 2.34, 0, 0.5, z, z + 0.04) for z in (0.15, 0.8, 1.45, 2.1)], "wood_dark", TD, SH)
wares = []
for z in (0.19, 0.84, 1.49):
    x = -2.25
    while x < 2.1:
        if rr.random() < 0.5:
            r = rr.uniform(0.08, 0.14); wares.append(cylz(x + r, 0.25, z, z + rr.uniform(0.2, 0.45), r, 8)); x += 2 * r + 0.06
        else:
            w = rr.uniform(0.25, 0.45); wares.append(box(x, x + w, 0.06, 0.45, z, z + rr.uniform(0.18, 0.5))); x += w + 0.06
obj("TradeDeck_Shelves_Wares", wares, "rust", TD, SH)
npc("NPC_Vendor", *CT.at(0.0, -0.95, 0.0), 1, 0, "vendor")
SH2 = Frame((-25.5, TY1 - TT / 2, 0.12), D(180))           # more shelves on the north wall, a display table, hanging wares
obj("TradeDeck_Shelves_02", [box(-2.4, -2.34, 0, 0.5, 0, 2.2), box(2.34, 2.4, 0, 0.5, 0, 2.2)] +
    [box(-2.34, 2.34, 0, 0.5, z, z + 0.04) for z in (0.15, 0.8, 1.45, 2.1)], "wood_dark", TD, SH2)
wares2 = []
for z in (0.19, 0.84, 1.49):
    x = -2.25
    while x < 2.1:
        if rr.random() < 0.5:
            r = rr.uniform(0.08, 0.14); wares2.append(cylz(x + r, 0.25, z, z + rr.uniform(0.2, 0.45), r, 8)); x += 2 * r + 0.06
        else:
            w = rr.uniform(0.25, 0.45); wares2.append(box(x, x + w, 0.06, 0.45, z, z + rr.uniform(0.18, 0.5))); x += w + 0.06
obj("TradeDeck_Shelves_02_Wares", wares2, "olive", TD, SH2)
obj("TradeDeck_DisplayTable", [box(-23.4, -21.6, -6.2, -5.0, 0.8, 0.86), box(-23.3, -21.7, -6.1, -5.1, 0.0, 0.8)], "wood", TD, WORLD, (0, 0, 0.12))
obj("TradeDeck_DisplayTable_Wares", [box(-23.2, -22.7, -5.9, -5.3, 0.86, 1.06), cylz(-22.3, -5.6, 0.86, 1.12, 0.1, 8), box(-22.1, -21.8, -6.0, -5.2, 0.86, 0.96)],
    "rust", TD, WORLD, (0, 0, 0.12))
obj("TradeDeck_HangingGoods_NoCol", [cylz(x, y, TH - 1.4, TH - 1.05, 0.13, 8) for x, y in ((-24.0, 1.8), (-22.6, 0.4), (-24.2, -5.6))] +
    [box(x - 0.01, x + 0.01, y - 0.01, y + 0.01, TH - 1.05, TH) for x, y in ((-24.0, 1.8), (-22.6, 0.4), (-24.2, -5.6))], "dark_metal", TD)
obj("TradeDeck_Rug_NoCol", [box(-25.2, -20.0, -3.6, -0.4, 0.0, 0.012)], "rust", TD, WORLD, (0, 0, 0.12), dark_variant=True)
for i, y in enumerate((-6.0, 2.0), 1):                      # two stalls out front under the awning, facing the plaza
    S = Frame((TX1 + 0.9, y, 0.0), D(-90))
    obj(f"TradeDeck_Stall_{i:02d}_Table", [box(-0.55, 0.55, 0.05, 0.62, 0.8, 0.85), box(-0.5, 0.5, 0.1, 0.55, 0.0, 0.8)], "wood", TD, S)
    obj(f"TradeDeck_Stall_{i:02d}_Frame", [box(-0.58, -0.52, 0.56, 0.62, 0, 2.1), box(0.52, 0.58, 0.56, 0.62, 0, 2.1),
                                           box(-0.58, -0.52, 0.0, 0.06, 0, 2.3), box(0.52, 0.58, 0.0, 0.06, 0, 2.3)], "dark_metal", TD, S)
    sa = [(-0.6, 0.0, 2.3), (0.6, 0.0, 2.3), (0.6, 0.72, 2.05), (-0.6, 0.72, 2.05)]
    obj(f"TradeDeck_Stall_{i:02d}_Awning", [(sa + [(q[0], q[1], q[2] + 0.04) for q in sa], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])],
        "rust" if i == 1 else "olive", TD, S)
    obj(f"TradeDeck_Stall_{i:02d}_Wares", [box(-0.45, -0.2, 0.15, 0.4, 0.85, 1.0), box(-0.1, 0.12, 0.2, 0.45, 0.85, 0.95), cylz(0.3, 0.3, 0.85, 1.05, 0.08, 8)],
        "ash_grey_dark" if i == 1 else "sign_paint", TD, S)
crate("TradeDeck_Goods_01", TD, -29.8, 2.7, 0.12, (0.9, 0.9, 0.8), "olive", 0.05)
crate("TradeDeck_Goods_02", TD, -29.8, 2.7, 0.92, (0.7, 0.7, 0.55), "rust", -0.1)
crate("TradeDeck_Goods_03", TD, -28.6, 2.9, 0.12, (0.55, 0.6, 0.6), "wood", 0.2)
crate("TradeDeck_Goods_04", TD, -29.7, -6.7, 0.12, (0.9, 0.9, 0.8), "olive", 0.3)
crate("TradeDeck_Goods_05", TD, -28.5, -6.9, 0.12, (0.7, 0.7, 0.6), "wood", -0.2)
barrel("TradeDeck_Goods_Barrels", TD, [(-22.0, 3.1), (-21.3, 3.2), (-22.0, -7.1)], "rust", 0.28, 0.9, 0.12)

# ======================================================================= (3) the Drill Hall + training yard
DH = "Drill_Hall"
collection(DH, ROOT)
DX0, DX1, DY0, DY1 = -21.0, -9.0, -27.0, -16.0
DT, DHH = 0.4, 4.4
dh_ops = {"N": [(-15.0, 3.6, -0.4, 3.0), (-19.3, 2.0, 1.3, 2.6), (-10.8, 2.0, 1.3, 2.6)], "E": [(-21.5, 2.6, -0.4, 2.7)],
          "W": [(-21.5, 2.4, 1.3, 2.6)], "S": [(-15.0, 3.0, 1.6, 2.6)]}
obj("DrillHall_Walls", room_walls(DX0, DX1, DY0, DY1, -0.3, DHH + 0.02, DT, dh_ops), "concrete", DH)
exterior_trim("DrillHall", DH, DX0, DX1, DY0, DY1, DT, DHH, dh_ops, tone="olive")
obj("DrillHall_Windows_Glass", glass(dh_ops, DX0, DX1, DY0, DY1, DT), "glass_dark", DH)
obj("DrillHall_Door_Frame", door_frames(dh_ops, DX0, DX1, DY0, DY1, DT), "dark_metal", DH)
floor_slab("DrillHall_Floor", DH, DX0, DX1, DY0, DY1, 0.12, 0.42, "floor_metal")
roof_slab("DrillHall", DH, DX0, DX1, DY0, DY1, DHH, DT, parapet=0.4, tone="ash_grey_dark")
sign("DrillHall_Sign", DH, WORLD, (-15.0, DY1 + 0.27, 3.6), 3.4, 0.5, "DRILL  HALL", 0.32, (0, 1, 0), plate="olive", ink="hazard", stripe=False)
ceiling_lights("DrillHall", "DrillHall", DH, [(-18.0, -19.5), (-12.0, -19.5), (-15.0, -24.0)], DHH - 0.02, 230)
# Kael's side: the mat and the dummies, weapon racks, his terminal
DZ = 0.12
obj("DrillHall_FloorMat", [box(-20.2, -10.0, -25.8, -21.0, 0, 0.02)], "olive", DH, WORLD, (0, 0, DZ), dark_variant=True)
obj("DrillHall_FloorLines_NoCol", [box(-20.2, -10.0, -21.08, -21.0, 0, 0.022), box(-20.2, -10.0, -25.88, -25.8, 0, 0.022)], "hazard", DH, WORLD, (0, 0, DZ))
for i, x in enumerate((-18.6, -16.6, -14.6, -12.6), 1):
    at = (x, -24.4, DZ)
    obj(f"DrillHall_Dummy_{i:02d}_Base", [cylz(0, 0, 0.02, 0.1, 0.3, 10), cylz(0, 0, 0.1, 1.0, 0.05, 6)], "dark_metal", DH, WORLD, at)
    body = [box(-0.22, 0.22, -0.14, 0.14, 1.0, 1.6), box(-0.11, 0.11, -0.11, 0.11, 1.62, 1.86), cylx(-0.42, -0.22, 0, 1.48, 0.05, 6), cylx(0.22, 0.42, 0, 1.48, 0.05, 6)]
    obj(f"DrillHall_Dummy_{i:02d}", [rotz(q, D(rnd.uniform(-20, 20))) for q in body], "wood", DH, WORLD, at, D(180))
    obj(f"DrillHall_Dummy_{i:02d}_Target_NoCol", [box(-0.09, 0.09, -0.15, -0.14, 1.25, 1.43)], "hazard", DH, WORLD, at, D(180))
for i, (x, y, yaw) in enumerate([(-20.6, -18.6, D(-90)), (-20.6, -21.2, D(-90))], 1):
    R = Frame((x, y, DZ), yaw)
    obj(f"DrillHall_WeaponRack_{i:02d}", [box(-0.5, -0.44, 0, 0.32, 0, 1.6), box(0.44, 0.5, 0, 0.32, 0, 1.6),
                                          box(-0.44, 0.44, 0, 0.32, 0.12, 0.17), box(-0.44, 0.44, 0.0, 0.06, 1.3, 1.4)], "wood_dark", DH, R)
    guns = []
    for j in range(4):
        g = [box(-0.025, 0.025, -0.05, 0.05, 0.0, 1.05), box(-0.03, 0.03, -0.09, 0.02, 0.25, 0.42), box(-0.02, 0.02, 0.02, 0.1, 0.55, 0.6)]
        guns += [xform(rotx(q, D(-6)), Matrix.Translation((-0.3 + j * 0.2, 0.2, 0.17))) for q in g]
    obj(f"DrillHall_WeaponRack_{i:02d}_Weapons", guns, "dark_metal", DH, R)
terminal("Trainer_Kael", DH, Frame((-10.0, -17.5, DZ), D(90)))
floor_marker("Trainer_Kael", DH, Frame((-11.4, -19.9, DZ), 0), 0, 0)
npc("NPC_Kael", -11.4, -19.9, DZ, -0.45, 1.0, "kael")
bench("DrillHall_Bench_01", DH, Frame((DX1 - DT / 2, -24.4, DZ), D(90)), half=1.0)
for i, (x, y) in enumerate([(-10.2, -26.2), (-11.0, -26.3)], 1):
    crate(f"DrillHall_Crate_{i:02d}", DH, x, y, DZ, (0.7, 0.7, 0.6), "olive", 0.1 * i)
# the yard: packed ground, a fence, sandbag cover, and Cyrus' firing range down to the south wall
YX0, YX1, YY0, YY1 = -8.0, 8.0, -27.6, -13.0
obj("DrillHall_Yard_Ground_NoCol", [box(YX0, YX1, YY0, YY1, 0.0, 0.025)], "packed_dirt", DH)
fence = []
for (ax, ay), (bx, by) in (((YX1, YY0), (YX1, YY1)), ((YX1, YY1), (3.2, YY1)), ((-3.2, YY1), (YX0, YY1))):
    L = math.hypot(bx - ax, by - ay); n = max(1, int(L / 2.0))
    for k in range(n + 1):
        x, y = ax + (bx - ax) * k / n, ay + (by - ay) * k / n
        fence.append(box(x - 0.06, x + 0.06, y - 0.06, y + 0.06, 0.0, 1.15))
    if abs(bx - ax) > abs(by - ay):
        fence.append(box(min(ax, bx), max(ax, bx), ay - 0.03, ay + 0.03, 0.9, 0.98))
        fence.append(box(min(ax, bx), max(ax, bx), ay - 0.031, ay + 0.031, 0.45, 0.53))
    else:
        fence.append(box(ax - 0.03, ax + 0.03, min(ay, by), max(ay, by), 0.9, 0.98))
        fence.append(box(ax - 0.031, ax + 0.031, min(ay, by), max(ay, by), 0.45, 0.53))
obj("DrillHall_Yard_Fence", fence, "wood_dark", DH, rusty=True)
obj("DrillHall_Range_FiringLine_NoCol", [box(-7.0, 7.0, -17.05, -16.95, 0.025, 0.035)], "hazard", DH)
obj("DrillHall_Range_Bench", [box(-6.5, 6.5, -16.7, -16.35, 0.95, 1.02)] + [box(x - 0.1, x + 0.1, -16.65, -16.4, 0, 0.95) for x in (-6.3, -2.2, 2.2, 6.3)],
    "wood_dark", DH)
obj("DrillHall_Range_Dividers", [box(x - 0.05, x + 0.05, -26.5, -17.2, 0, 1.3) for x in (-4.4, 0.0, 4.4)], "dark_metal", DH, rusty=True)
obj("DrillHall_Range_Backstop", [box(-7.0, 7.0, -27.2, -26.6, 0.0, 2.8)], "packed_dirt", DH)
for i, x in enumerate((-6.0, -2.2, 2.2, 6.0), 1):
    obj(f"DrillHall_Range_Target_{i:02d}", [cbox(x, -25.6, 0.55, 0.05, 0.05, 1.1), box(x - 0.12, x + 0.12, -25.72, -25.48, 0, 0.05),
                                            box(x - 0.24, x + 0.24, -25.64, -25.6, 1.1, 1.75)], "wood", DH)
    obj(f"DrillHall_Range_Target_{i:02d}_Face_NoCol", [box(x - 0.14, x + 0.14, -25.585, -25.575, 1.28, 1.56), box(x - 0.05, x + 0.05, -25.574, -25.568, 1.37, 1.47)],
        "hazard" if i != 2 else "amber", DH)
obj("DrillHall_Yard_Sandbags", [box(-7.1, -5.3, -14.9, -14.3, 0.0, 0.75), box(-7.05, -5.35, -14.88, -14.32, 0.75, 1.15)], "sand_ash", DH)
terminal("Trainer_Cyrus", DH, Frame((7.0, -15.4, 0.0), D(90)))
floor_marker("Trainer_Cyrus", DH, Frame((5.6, -15.4, 0.03), 0), 0, 0)
npc("NPC_Cyrus", 5.6, -15.4, 0.03, -1.0, 0.25, "cyrus")
for i, x in enumerate((-7.5, 7.5), 1):
    obj(f"DrillHall_Yard_FloodPole_{i:02d}", [cylz(x, -13.6, 0, 5.2, 0.09, 8)], "dark_metal", DH)
    obj(f"DrillHall_Yard_FloodPole_{i:02d}_LightHead", [box(x - 0.3, x + 0.3, -13.85, -13.55, 5.0, 5.3)], "white_panel", DH)
    L = light(f"Light_DrillHall_Yard_Flood_{i:02d}", WORLD, (x, -14.0, 5.0), 260, (1.0, 0.92, 0.8), kind="SPOT")
    L.data.spot_size = D(80)
    L.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector((-x * 0.4, -6.0, -5.0)).normalized()).to_euler()

# ======================================================================= (4) the Med Bay (Iri)
MB = "Med_Bay"
collection(MB, ROOT)
BX0, BX1, BY0_, BY1_ = -37.0, -30.0, 13.0, 20.0
BT, BH = 0.35, 3.4
mb_ops = {"S": [(-33.5, 2.4, -0.4, 2.7)], "E": [(17.0, 2.0, 1.2, 2.3)], "N": [(-33.5, 1.6, 1.4, 2.3)]}
obj("MedBay_Walls", room_walls(BX0, BX1, BY0_, BY1_, -0.3, BH + 0.02, BT, mb_ops), "ash_grey", MB)
exterior_trim("MedBay", MB, BX0, BX1, BY0_, BY1_, BT, BH, mb_ops)
obj("MedBay_Windows_Glass", glass(mb_ops, BX0, BX1, BY0_, BY1_, BT), "glass_dark", MB)
obj("MedBay_Door_Frame", door_frames(mb_ops, BX0, BX1, BY0_, BY1_, BT), "dark_metal", MB)
floor_slab("MedBay_Floor", MB, BX0, BX1, BY0_, BY1_, 0.12, 0.42, "ash_grey")
roof_slab("MedBay", MB, BX0, BX1, BY0_, BY1_, BH, BT, parapet=0.3, tone="ash_grey_dark")
obj("MedBay_Sign", [box(-34.4, -32.6, BY0_ - 0.5, BY0_ - 0.45, 3.05, 3.75)], "white_panel", MB)
obj("MedBay_Sign_Cross_NoCol", [box(-33.62, -33.38, BY0_ - 0.52, BY0_ - 0.5, 3.12, 3.68), box(-33.78, -33.22, BY0_ - 0.52, BY0_ - 0.5, 3.28, 3.52)], "coolant", MB)
L = light("Light_MedBay_Sign", WORLD, (-33.5, BY0_ - 1.4, 2.6), 18, (0.35, 1.0, 0.7), kind="SPOT", radius=0.2)
L.data.spot_size = D(70)
L.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector((0.0, 0.9, 0.6)).normalized()).to_euler()
ceiling_lights("MedBay", "MedBay", MB, [(-33.5, 16.5)], BH - 0.02, 160, (0.88, 1.0, 0.95))
F0 = 0.12
for i, cy in enumerate((15.0, 18.2), 1):                     # two cots along the west wall
    CF = Frame((-35.9, cy, 0.0), 0.0)
    nm = "MedBay_Cot" if i == 1 else f"MedBay_Cot_{i:02d}"
    legs = [box(x - 0.03, x + 0.03, y - 0.03, y + 0.03, F0, F0 + 0.38) for x in (-0.35, 0.35) for y in (-0.9, 0.9)]
    obj(nm + "_Frame", legs + [box(-0.38, 0.38, -0.95, 0.95, F0 + 0.32, F0 + 0.38)], "dark_metal", MB, CF)
    obj(nm + "_Mattress", [box(-0.34, 0.34, -0.9, 0.9, F0 + 0.38, F0 + 0.48)], "ash_grey", MB, CF)
    obj(nm + "_Blanket", [box(-0.36, 0.36, -0.88, 0.25, F0 + 0.48, F0 + 0.52)], "olive", MB, CF)
    obj(nm + "_Pillow", [box(-0.25, 0.25, 0.48, 0.82, F0 + 0.48, F0 + 0.58)], "sign_paint", MB, CF)
IV = Frame((-35.1, 16.0, 0.0), 0.0)
base = [rotz(box(-0.25, 0.25, -0.02, 0.02, F0, F0 + 0.04), D(a)) for a in (0, 60, 120)]
obj("MedBay_IVStand", base + [cylz(0, 0, F0 + 0.04, F0 + 1.9, 0.015, 6), box(-0.18, 0.18, -0.01, 0.01, F0 + 1.86, F0 + 1.88)], "dark_metal", MB, IV)
obj("MedBay_IVStand_Bag", [box(0.06, 0.18, -0.03, 0.03, F0 + 1.55, F0 + 1.82)], "glass_dark", MB, IV)
obj("MedBay_IVStand_Line_NoCol", [box(0.11, 0.12, -0.005, 0.005, F0 + 0.95, F0 + 1.55)], "ash_grey", MB, IV)
CB = Frame((-32.0, BY1_ - BT / 2, 0.0), D(180))
obj("MedBay_Cabinet", [box(-0.55, 0.55, 0, 0.45, F0, F0 + 1.9)], "ash_grey", MB, CB)
obj("MedBay_Cabinet_Doors", [box(-0.5, -0.02, 0.45, 0.47, F0 + 0.95, F0 + 1.85), box(0.02, 0.5, 0.45, 0.47, F0 + 0.95, F0 + 1.85)], "glass_dark", MB, CB)
obj("MedBay_Cabinet_Drawers", [box(-0.5, 0.5, 0.45, 0.47, F0 + z, F0 + z + 0.24) for z in (0.08, 0.36, 0.64)], "dark_metal", MB, CB)
obj("MedBay_Cabinet_Cross_NoCol", [box(-0.04, 0.04, 0.47, 0.48, F0 + 1.55, F0 + 1.79), box(-0.12, 0.12, 0.47, 0.48, F0 + 1.63, F0 + 1.71)], "coolant", MB, CB)
obj("MedBay_Curtain_NoCol", [box(-36.6, -35.0, 16.58, 16.62, F0 + 0.1, F0 + 2.0)], "olive", MB)
obj("MedBay_Curtain_Rail_NoCol", [box(-36.8, -34.9, 16.58, 16.62, F0 + 2.0, F0 + 2.04)], "dark_metal", MB)
obj("MedBay_Desk", [box(-31.2, -30.4, 17.4, 18.9, 0.74, 0.79), box(-31.15, -30.45, 17.45, 18.85, 0.0, 0.74)], "ash_grey_dark", MB, WORLD, (0, 0, F0))
obj("MedBay_Desk_Papers_NoCol", [box(-31.0, -30.7, 17.6, 17.9, 0.79, 0.8), box(-30.95, -30.6, 18.2, 18.6, 0.79, 0.81)], "sign_paint", MB, WORLD, (0, 0, F0))
terminal("Trainer_Iri", MB, Frame((BX1 - BT / 2, 15.0, F0), D(90)))
floor_marker("Trainer_Iri", MB, Frame((-31.6, 15.0, F0), 0), 0, 0)
npc("NPC_Iri", -31.6, 15.0, F0, -1.0, -0.3, "iri")

# ======================================================================= (5) The Last Light: the raised band corner for Kassius
LLI = "Last_Light_Interior"
RAISE = 0.25                                                # the stage: 0.35 -> 0.6 m, a step in front
st = bpy.data.objects["LastLight_Stage"]
for v in st.data.vertices:
    if v.co.z > 0.2:
        v.co.z += RAISE
mw = st.matrix_world
ws = [mw @ v.co for v in st.data.vertices]
far = max(ws, key=lambda w: (w.xy - LL_CENTRE.xy).length)   # the stage's corner (furthest from the hall's centre)
step = st.copy(); step.data = st.data.copy(); step.name = "LastLight_Stage_Step"; step.data.name = step.name
bpy.data.collections[LLI].objects.link(step)
for v in step.data.vertices:
    v.co.z = 0.3 if v.co.z > 0.2 else 0.0
loc_far = mw.inverted() @ far
for v in step.data.vertices:
    v.co.xy = loc_far.xy + (v.co.xy - loc_far.xy) * 1.12
for n in ["LastLight_Stage_Lip_NoCol", "LastLight_Stage_PerformerSpot", "LastLight_Stage_SpeakerStack", "LastLight_Stage_SpeakerCones_NoCol",
          "LastLight_Stage_Drums", "LastLight_Stage_PanLid_NoCol", "LastLight_Stage_StringRig_NoCol", "LastLight_Stage_Horn_NoCol",
          "LastLight_Stage_MicStand_NoCol", "Light_LastLight_Interior_Stage"]:
    o = bpy.data.objects.get(n)
    if o:
        o.location.z += RAISE
# a low rail round the band corner's open edge and an amp; Kassius' night spot at the performer spot
spot = bpy.data.objects["LastLight_Stage_PerformerSpot"].matrix_world.translation
to_c = (LL_CENTRE.xy - spot.xy).normalized()
amp_at = spot.xy - to_c * 0.9 + Vector((-to_c.y, to_c.x)) * 0.8
obj("LastLight_Stage_Amp", [box(-0.3, 0.3, -0.22, 0.22, 0.0, 0.7)], "dark_metal", LLI, WORLD, (amp_at.x, amp_at.y, 0.35 + RAISE), math.atan2(to_c.y, to_c.x) - D(90))
obj("LastLight_Stage_Amp_Grille_NoCol", [box(-0.25, 0.25, 0.22, 0.225, 0.1, 0.6)], "ash_grey_dark", LLI, WORLD, (amp_at.x, amp_at.y, 0.35 + RAISE), math.atan2(to_c.y, to_c.x) - D(90))
npc("NPC_Kassius_Night", spot.x, spot.y, 0.35 + RAISE, to_c.x, to_c.y, "kassius", schedule="night")

# ======================================================================= (6) Pip's pool: the quiet north-west pocket, toxic run-off
PP = "Pips_Pool"
collection(PP, ROOT)
PCX, PCY, PR = -26.4, 23.0, 2.0
obj("Pool_TankBottom", [cylz(PCX, PCY, -0.1, 0.05, PR, 16)], "dark_metal", PP)
obj("Pool_RimOuter", [ring(PCX, PCY, 0.0, 0.55, PR, PR + 0.3, 16)], "dark_metal", PP, rusty=True)
obj("Pool_Water", [cylz(PCX, PCY, 0.38, 0.42, PR, 16)], "toxic", PP)
obj("Pool_Scum_NoCol", [cylz(PCX + dx, PCY + dy, 0.42, 0.425, r, 7) for dx, dy, r in ((0.8, -0.6, 0.35), (-1.1, 0.4, 0.28), (0.3, 1.2, 0.22))], "olive", PP)
riv = [cbox(PCX + (PR + 0.31) * math.cos(D(a)), PCY + (PR + 0.31) * math.sin(D(a)), 0.36, 0.08, 0.08, 0.08) for a in range(0, 360, 24)]
obj("Pool_Rivets_NoCol", riv, "dark_metal", PP)
# rusted pipes down the Main Hall's west wall, out over the pool: the drips fall from their spouts
WX = HX0 - HT / 2                                           # the Main Hall's west face
pipes, spouts = [], []
for i, (py, top) in enumerate(((22.2, ROOF_Z + 0.3), (23.0, 6.2), (23.8, ROOF_Z + 0.3)), 1):
    pipes.append(cylz(WX - 0.18, py, 1.6, top, 0.11, 8))                           # down the wall
    pipes.append(xform(cylx(0, 1.65, 0, 0, 0.11, 8), Matrix.Translation((WX - 1.83, py, 1.6))))   # out over the rim
    pipes.append(cylz(WX - 1.83, py, 1.35, 1.6, 0.13, 8))                          # the elbow, pointing down
    spouts.append((WX - 1.83, py, 1.33))
    pipes.append(box(WX - 0.08, WX, py - 0.18, py + 0.18, 3.0, 3.12))               # wall brackets
    pipes.append(box(WX - 0.08, WX, py - 0.18, py + 0.18, 5.2, 5.32))
obj("Pool_Pipes", pipes, "rust", PP, rusty=True)
for i, (x, y, z) in enumerate(spouts, 1):
    e = empty(f"Pool_DripSpout_{i:02d}", WORLD, (x, y, z), 0, PP, "SINGLE_ARROW", 0.2)
obj("Pool_DripStreaks_NoCol", [box(x - 0.012, x + 0.012, y - 0.012, y + 0.012, 0.42, z) for x, y, z in spouts[::2]], "toxic", PP)
obj("Pool_Ripples_NoCol", [ring(x, y, 0.421, 0.424, 0.18, 0.22, 12) for x, y, _ in spouts] +
    [ring(x, y, 0.421, 0.424, 0.38, 0.42, 16) for x, y, _ in spouts[1:2]], "toxic", PP)
obj("Pool_ValveWheel", [xform(ring(0, 0, -0.02, 0.02, 0.17, 0.24, 10), Matrix.Translation((WX - 0.32, 23.0, 2.2)) @ Matrix.Rotation(D(90), 4, "Y"))], "dark_metal", PP)
obj("Pool_WallStain_NoCol", [box(WX - 0.01, WX, 21.6, 24.4, 0.2, 1.4)], "olive", PP)
# warning signs: NOT FOR DRINKING
sign("Pool_Sign_01", PP, WORLD, (-26.3, 18.0, 1.6), 1.25, 0.5, "NOT FOR DRINKING", 0.12, (0, -1, 0), plate="sign_paint", ink="dark_metal")
obj("Pool_Sign_01_Post", [box(x - 0.03, x + 0.03, 18.03, 18.09, 0.0, 1.35) for x in (-26.8, -25.8)], "wood_dark", PP)
obj("Pool_Sign_02", [box(-29.15, -28.2, 18.25, 18.3, 1.1, 1.8)], "hazard", PP)
text_obj("Pool_Sign_02_Text_NoCol", "TOXIC\nRUN-OFF", 0.13, "dark_metal", PP, WORLD, (-28.675, 18.22, 1.45), (0, -1, 0), extrude=0.006)
obj("Pool_Sign_02_Post", [box(-28.72, -28.63, 18.3, 18.38, 0.0, 1.15)], "wood_dark", PP)
# Pip's patched lean-to against the Med Bay's back, crates, a bench on the rim, his rod and bucket
LX0, LX1, LY0, LY1 = -33.3, -30.4, 21.2, 24.8
obj("Pool_Shack_BackWall", [box(LX0, LX0 + 0.12, LY0, LY1, 0.0, 2.6)], "ash_grey_dark", PP, rusty=True)
obj("Pool_Shack_SideWallL", [box(LX0 + 0.1, LX1, LY0, LY0 + 0.08, 0.0, 2.1)], "rust", PP, rusty=True)
obj("Pool_Shack_SideWallR", [box(LX0 + 0.1, LX1, LY1 - 0.08, LY1, 0.0, 2.1)], "olive", PP, rusty=True)
rf = [(LX0 - 0.2, LY0 - 0.3, 2.65), (LX1 + 0.5, LY0 - 0.3, 2.1), (LX1 + 0.5, LY1 + 0.3, 2.1), (LX0 - 0.2, LY1 + 0.3, 2.65)]
obj("Pool_Shack_Roof", [(rf + [(q[0], q[1], q[2] + 0.06) for q in rf], [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])],
    "dark_metal", PP, rusty=True)
obj("Pool_Shack_RoofPatches_NoCol", [box(LX0 + 0.5, LX0 + 1.4, LY0 + 0.4, LY0 + 1.3, 2.53, 2.55), box(LX0 + 1.8, LX0 + 2.6, LY0 + 2.1, LY0 + 3.0, 2.34, 2.36)],
    "wood", PP)
obj("Pool_Shack_FrontPosts", [box(LX1 + 0.3, LX1 + 0.42, y - 0.06, y + 0.06, 0.0, 2.12) for y in (LY0 - 0.1, LY1 + 0.1)], "dark_metal", PP)
obj("Pool_Shack_Cot", [box(LX0 + 0.2, LX0 + 0.95, LY0 + 0.4, LY1 - 0.4, 0.0, 0.4)], "olive", PP)
obj("Pool_Shack_Tarp_NoCol", [box(LX1 + 0.32, LX1 + 0.34, LY0 + 0.1, LY0 + 1.2, 0.9, 2.1)], "olive", PP)
obj("Pool_Lantern", [cylz(LX1 + 0.2, LY1 - 0.4, 1.85, 2.05, 0.08, 6)], "amber", PP)
L = light("Light_Pool_Shack_Warm", WORLD, (LX1 + 0.2, LY1 - 0.9, 2.0), 30, (1.0, 0.7, 0.4), kind="SPOT", radius=0.2)
L.data.spot_size = D(120)
# (the way in from the lane to Pip -- past the signs, round the pool's west rim -- stays clear: crates go north and east)
# two crates to sit on (Pool_Crate_*: tools/build_seats.gd -- each with clear ground towards the water), the rest just boxes
for i, (x, y, s, tone, yaw) in enumerate([(-29.4, 25.7, 0.45, "rust", -0.73), (-24.2, 26.1, 0.45, "olive", 0.6)], 1):
    crate(f"Pool_Crate_{i:02d}", PP, x, y, 0.0, (s, s, s), tone, yaw)
for i, (x, y, s, tone, yaw) in enumerate([(-31.6, 25.6, 0.45, "wood", -0.4), (-32.2, 25.4, 0.6, "ash_grey_dark", 1.1)], 1):
    crate(f"Pool_Box_{i:02d}", PP, x, y, 0.0, (s, s, s), tone, yaw)
obj("Pool_Bench_Seat", [box(-0.6, 0.6, -0.15, 0.15, 0.42, 0.47)], "wood", PP, WORLD, (-25.4, 19.4, 0.0))
obj("Pool_Bench_Legs", [box(x - 0.03, x + 0.03, -0.03, 0.03, 0.0, 0.42) for x in (-0.5, 0.5)], "dark_metal", PP, WORLD, (-25.4, 19.4, 0.0))
obj("Pool_Bucket", [cylz(-31.2, 24.2, 0.0, 0.42, 0.2, 8, 0.24)], "rust", PP)
obj("Pool_FishingRod", [xform(box(-0.015, 0.015, -0.015, 0.015, 0.0, 2.6), Matrix.Translation((PCX - 2.75, PCY + 0.6, 0.1)) @ Matrix.Rotation(D(28), 4, "Y"))],
    "wood_dark", PP)
barrel("Pool_Barrels", PP, [(-24.2, 18.6), (-24.55, 19.25)], "olive", 0.28, 0.85)
obj("Pool_Barrels_Hazard_NoCol", [cylz(x, y, 0.5, 0.6, 0.285, 10) for x, y in ((-24.2, 18.6), (-24.55, 19.25))], "hazard", PP)
bulbs = []
for k in range(10):
    t = k / 9
    x, y = LX1 + 0.4 + (WX - 0.4 - LX1 - 0.4) * t, LY1 - 0.2 - 2.2 * t
    bulbs.append(cylz(x, y, 2.35 - 0.6 * math.sin(math.pi * t) - 0.06, 2.35 - 0.6 * math.sin(math.pi * t), 0.04, 6))
obj("Pool_StringLights_NoCol", bulbs, "bulb", PP)
light("Light_Pool_Water_Toxic", WORLD, (PCX, PCY, 0.9), 90, (0.45, 1.0, 0.25), radius=0.6)
L = light("Light_Pool_StringLight_01", WORLD, (-27.6, 24.0, 2.1), 25, (1.0, 0.76, 0.42), kind="SPOT")
L.data.spot_size = D(120)
npc("NPC_Pip", LX1 + 0.95, 22.3, 0.0, PCX - (LX1 + 0.95), PCY - 22.3, "pip")

# ======================================================================= Kessler-era details
KD = "Kessler_Details"
collection(KD, ROOT)
hf = bpy.data.objects["MineShaft_Collar"].matrix_world.translation
sign("MineShaft_KesslerSign", KD, WORLD, (hf.x, hf.y - 2.9, 1.7), 2.2, 0.55, "KESSLER DEEPWORKS\nSHAFT 2  -  SEALED", 0.11, (0, -1, 0), plate="rust", ink="sign_paint")
obj("MineShaft_KesslerSign_Posts", [box(hf.x + dx - 0.04, hf.x + dx + 0.04, hf.y - 2.94, hf.y - 2.86, 0.0, 1.45) for dx in (-0.9, 0.9)], "dark_metal", KD)
fo = bpy.data.objects["ForemanOffice_Body"].matrix_world.translation
chev = [(0.0, 0.0), (0.35, 0.0), (0.7, 0.45), (1.05, 0.0), (1.4, 0.0), (0.88, 0.7), (0.52, 0.7)]
EX = fo.x + 1.61                                            # the shack's east face
obj("ForemanOffice_KesslerPoster_NoCol", [box(0.0, 0.012, -0.4, 0.4, 0.9, 2.0)], "sign_paint", KD, WORLD, (EX, fo.y, 0))
obj("ForemanOffice_KesslerChevron_NoCol", [xform(prism(chev, 0.0, 0.006), Matrix.Translation((EX + 0.013, fo.y - 0.28, 1.55)) @ Matrix.Rotation(D(90), 4, "Z")
                                                 @ Matrix.Rotation(D(90), 4, "X") @ Matrix.Scale(0.4, 4))], "amber", KD)
text_obj("ForemanOffice_KesslerPoster_Text_NoCol", "KESSLER\nDIGS DEEP", 0.07, "dark_metal", KD, WORLD, (EX + 0.018, fo.y, 1.25), (1, 0, 0), extrude=0.004)
c1 = bpy.data.objects.get("Container_01")
if c1:
    m = c1.matrix_world
    text_obj("Container_01_KesslerStencil_NoCol", "KESSLER", 0.5, "sign_paint", KD, Frame((0, 0, 0), 0),
             tuple(m @ Vector((0.0, 1.21, 0.2))), tuple((m.to_3x3() @ Vector((0, 1, 0))).normalized()), extrude=0.004)

# ======================================================================= the remaining NPC spawns
for n, r in [("NPC_Bartender", "bartender"), ("NPC_Patron_01", "patron"), ("NPC_Patron_02", "patron")]:
    ob = bpy.data.objects[n]
    ob["spawn_kind"] = "npc"
    ob["role"] = r

# ======================================================================= cameras (for looking round in Blender)
for nm, loc, rot in [("Cam_Aerial_Station", (32.0, -62.0, 46.0), (D(55), 0, D(28))), ("Cam_Plaza", (8.0, -8.0, 1.7), (D(88), 0, D(52)))]:
    cam = bpy.data.objects.new(nm, bpy.data.cameras.new(nm))
    cam.location = loc; cam.rotation_euler = rot
    ROOT.objects.link(cam)

finish()
sc["station_v2"] = True
print("station_v2: built; posts %d" % len([o for o in bpy.data.objects if o.name.startswith("PerimeterWall_Post_")]))
