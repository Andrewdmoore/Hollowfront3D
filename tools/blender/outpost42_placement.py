## Outpost-42: the placement pass (docs/OUTPOST42.md "Placement and glow"). One-shot on the committed .blend, after
## outpost42_open_goods_tidy.py; flagged scene["o42_placement"] = VERSION (bump to replay a section on a fresh checkout).
## The shrink left furniture at full size while the rooms around it shrank: chairs on and inside tables, sofas through
## each other, closed shop fronts across the spoke stairs, signs into walls and through each other. Each section fixes
## one kind of case, from data (markers, the audit's spots), and prints what it moved:
##   gambit      the Gambit Lounge re-laid: card and chess tables rebuilt at a size that fits the room, chairs on the
##               floor round them facing in, sofas along the south wall, pendants over the tables, the seat/table
##               markers moved with them, the old hologram slabs (white blobs) gone (the game deals holo cards)
##   (more sections follow below)
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_placement.py [-- --dry] [-- --only gambit]
import bpy, bmesh, math, os, sys
from collections import Counter
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())                 # (Part, mat, polar)
VERSION = 1
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRY = "--dry" in ARGS
ONLY = ARGS[ARGS.index("--only") + 1].split(",") if "--only" in ARGS else None
SC = bpy.context.scene
OB = bpy.data.objects


def log(sec, msg):
    print("[o42_placement] %-8s %s" % (sec, msg))


def yaw_to(src, dst):
    d = Vector((dst[0] - src[0], dst[1] - src[1]))
    return math.degrees(math.atan2(-d.x, d.y))


def islands(ob, box=None, keep=None):
    """The linked-face islands of mesh `ob` (world space): [(face indices, lo, hi, material names)]; only those whose
    bounds lie inside box=(lo, hi) if given."""
    me = ob.data
    mw = ob.matrix_world
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            isl.append(g)
            for v in g.verts:
                for h in v.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        pts = [mw @ v.co for g in isl for v in g.verts]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        if box and not (all(lo[i] >= box[0][i] for i in range(3)) and all(hi[i] <= box[1][i] for i in range(3))):
            continue
        mats = {me.materials[g.material_index].name if me.materials else "" for g in isl}
        out.append(([g.index for g in isl], lo, hi, mats))
    bm.free()
    return out


def delete_faces(ob, idx):
    if not idx:
        return
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in idx], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def move_faces(ob, idx, d):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    inv = ob.matrix_world.inverted().to_3x3()
    dl = inv @ d
    vs = {v for i in idx for v in bm.faces[i].verts}
    for v in vs:
        v.co += dl
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def set_marker(name, at, yaw=None):
    e = OB.get(name)
    if e is None:
        log("marker", "missing %s" % name)
        return
    e.location = at
    if yaw is not None:
        e.rotation_euler = (0, 0, math.radians(yaw))


# ------------------------------------------------------------------ the Gambit Lounge
GR_LO, GR_HI = Vector((-48.7, -140.9, -0.1)), Vector((-27.3, -126.8, 12.0))
CARD = [(-44.0, -130.2), (-39.8, -130.2), (-44.0, -135.2), (-39.8, -135.2)]        # HoloCard_Table_1..4
CHESS = [(-35.4, -130.2), (-32.4, -130.2), (-29.4, -130.2), (-35.4, -135.2), (-32.4, -135.2), (-29.4, -135.2)]
SOFA_Y = -140.1
SOFA_X = [-37.0, -34.7, -32.4, -30.1]
CARD_R, CARD_SEAT = 1.0, 1.42
CHESS_TOP, CHESS_SEAT = 1.2, 0.98


def gambit():
    shell, lit, fill = OB.get("Leisure_Shell"), OB.get("Leisure_Lit_NoCol"), OB.get("Leisure_GameRoom_Fill_NoCol")
    # 1. the old tables (felt, wood, chess squares, the pedestals) out of the shell
    gone = []
    for idx, lo, hi, mats in islands(shell, (GR_LO, GR_HI)):
        small = (hi.x - lo.x) <= 3.6 and (hi.y - lo.y) <= 3.6 and hi.z <= 0.9
        if small and (mats & {"O42_Felt", "O42_Wood", "O42_ChessDark", "O42_ChessLight"} or
                      (mats == {"O42_HullDark"} and (hi.x - lo.x) <= 0.8 and lo.z <= 0.05 and hi.z >= 0.6)):
            gone += idx
    delete_faces(shell, gone)
    log("gambit", "%d old table faces removed" % len(gone))
    # 2. the hologram slabs over the card tables
    gone = [i for idx, lo, hi, mats in islands(lit, (GR_LO, GR_HI)) if mats == {"O42_Hologram"} for i in idx]
    delete_faces(lit, gone)
    log("gambit", "%d hologram faces removed" % len(gone))
    # 3. new tables, sized for the room (collide: the chairs stand clear of them)
    tp = Part("Leisure_GameRoom_Tables")
    for (x, y) in CARD:
        tp.cyl((x, y, 0.0), 0.38, 0.38, 0.05, "HullDark", seg=12)
        tp.cyl((x, y, 0.05), 0.14, 0.14, 0.67, "HullDark", seg=8)
        tp.cyl((x, y, 0.72), CARD_R, CARD_R, 0.08, "Wood", seg=20)
        tp.cyl((x, y, 0.8), CARD_R - 0.08, CARD_R - 0.08, 0.05, "Felt", seg=20)
    for (x, y) in CHESS:
        tp.cyl((x, y, 0.0), 0.32, 0.32, 0.05, "HullDark", seg=8)
        tp.cyl((x, y, 0.05), 0.12, 0.12, 0.67, "HullDark", seg=6)
        tp.box((x, y, 0.76), (CHESS_TOP, CHESS_TOP, 0.08), "Wood")
        for a in range(8):
            for b in range(8):
                tp.box((x - 0.49 + a * 0.14, y - 0.49 + b * 0.14, 0.805), (0.14, 0.14, 0.01), "ChessLight" if (a + b) % 2 else "ChessDark")
    old = OB.get("Leisure_GameRoom_Tables")
    if old:
        bpy.data.objects.remove(old)
    tp.finish(shell.users_collection[0])
    # 4. chairs on the floor round them, facing in; the seat markers with them
    for i, (x, y) in enumerate(CARD):
        q = Vector((x, y, 0.0))
        for j in range(5):
            b = q + polar(CARD_SEAT, 90.0 + j * 72.0)
            ch = OB.get("Leisure_Cards_Chair_%d_%d_NoCol" % (i, j))
            yaw = yaw_to(b, q)
            if ch:
                ch.location = (b.x, b.y, 0.0)
                ch.rotation_euler = (0, 0, math.radians(yaw))
            set_marker("Sit_HoloCards_%d_%d" % (i + 1, j), (b.x, b.y, 0.5), yaw)
        set_marker("HoloCard_Table_%d" % (i + 1), (x, y, 0.85))
    for i, (x, y) in enumerate(CHESS):
        for s in (-1, 1):
            ch = OB.get("Leisure_Chess_Chair_%d_%d_NoCol" % (i, s))
            yaw = 0.0 if s < 0 else 180.0                    # (the seat marker's facing: +Y)
            if ch:                                           # (the pack's chairs and sofas face their -Y: turned)
                ch.location = (x, y + s * CHESS_SEAT, 0.0)
                ch.rotation_euler = (0, 0, math.radians(yaw + 180.0))
            set_marker("Sit_Chess_%d_%d" % (i + 1, (s + 1) // 2), (x, y + s * CHESS_SEAT, 0.5), yaw)
        set_marker("Chess_Table_%d" % (i + 1), (x, y, 0.81))
    # 5. the sofas side by side against the south wall, facing the room
    for i, x in enumerate(SOFA_X):
        so = OB.get("Leisure_GameRoom_Sofa_%d_NoCol" % i)
        if so:
            so.location = (x, SOFA_Y, 0.0)
            so.rotation_euler = (0, 0, math.pi)              # (back to the wall: the pack faces -Y)
        set_marker("Sit_GameRoom_%d" % i, (x, SOFA_Y, 0.45), 0.0)
    # 6. pendants: over the card tables and the chess rows, dimmer (a pool of light, not a white cone)
    want = [Vector((x, y, 0)) for (x, y) in CARD] + [Vector((-32.4, -130.2, 0)), Vector((-32.4, -135.2, 0))]
    lights = sorted([o for o in OB if o.name.startswith("Light_O42_GameRoom_Pendant_")], key=lambda o: o.name)
    fis = islands(fill, (GR_LO, GR_HI))
    moved = 0
    for lt, w in zip(lights, want):
        p = lt.location.copy()
        d = Vector((w.x - p.x, w.y - p.y, 0.0))
        idx = [i for (fidx, lo, hi, mats) in fis if lo.z > 2.4 and mats & {"O42_Lamp", "O42_Rail"}
               and (Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2)) - p.xy).length < 0.8 for i in fidx]
        if idx:
            move_faces(fill, idx, d)
            moved += 1
        lt.location = (w.x, w.y, p.z)
        lt.data.energy = min(lt.data.energy, 180.0)
    log("gambit", "%d tables rebuilt, %d chairs placed, %d pendants moved (%d lights)" % (
        len(CARD) + len(CHESS), len(CARD) * 5 + len(CHESS) * 2, moved, len(lights)))


# ------------------------------------------------------------------ fronts on the stairs
## The spoke flights (and the Underdecks stair) were laid over shop fronts: the closed ones' rolled shutters stand on
## the steps. Those fronts go (shutter, CLOSED neon, Door marker; fronts.json follows in o42_fronts_sync.py); the shop
## windows on the wall behind the flight stay. The one open stall under a flight (the Void Lounge, Spoke_E_1) slides
## up-flight, where the steps clear its sign, and its front narrows to the stall.
SHUT_ON_STAIRS = ["Door_Boulevards_%02d" % n for n in (12, 18, 24, 30, 32, 36, 42, 48)]
STALL_SLIDE = ("O42Open_Stall14", "Door_Boulevards_06", ("NPC_Shopkeeper_O14",), Vector((-2.4, 0.0, 0.0)), 7.0)


def _front_rect(e):
    c = e.matrix_world.translation.copy()
    ax = e.matrix_world.col[0].xyz.normalized()
    ax.z = 0.0
    ax.normalize()
    n = Vector((-ax.y, ax.x, 0.0))
    return c, ax, n, float(e.get("width", 2.0))


def stairfronts():
    shut = [o for o in OB if o.type == "MESH" and o.name.startswith("O42QOL_") and o.name.endswith(("_Shutters_NoCol", "_Neon_NoCol"))]
    cache = {o.name: islands(o) for o in shut}
    for name in SHUT_ON_STAIRS:
        e = OB.get(name)
        if e is None:
            log("fronts", "%s: no marker (done already?)" % name)
            continue
        c, ax, n, w = _front_rect(e)
        total = 0
        for o in shut:
            neon = o.name.endswith("_Neon_NoCol")
            idx = []
            for fidx, lo, hi, mats in cache[o.name]:
                m = (lo + hi) / 2
                d = m - c
                if abs(d.dot(ax)) <= w / 2 + 0.4 and abs(d.dot(n)) <= 0.9 and lo.z >= c.z - 0.3 and hi.z <= c.z + (4.7 if neon else 4.8):
                    if neon and (hi - lo).length > 3.5:
                        continue
                    idx += fidx
            if idx:
                delete_faces(o, idx)
                cache[o.name] = islands(o)
                total += len(idx)
        log("fronts", "%s (%s): %d shutter/neon faces removed, marker removed" % (name, e.get("label", ""), total))
        bpy.data.objects.remove(e)
    stall, door, extra, d, w = STALL_SLIDE
    parts = [o for o in OB if o.name.startswith(stall + "_")]
    if parts and OB.get(door) and abs(float(OB[door].get("width", 0)) - w) > 0.01:
        for o in parts:
            o.location += d
        for nm in (door,) + extra:
            if OB.get(nm):
                OB[nm].location += d
        OB[door]["width"] = w
        log("fronts", "%s: %d parts slid %.1f m up-flight, %s width %.1f" % (stall, len(parts), d.length, door, w))


# ------------------------------------------------------------------ blade signs
## The vertical neons (NeonV / NeonFlickerV quads, one or two faces) stand out from a wall like a shop's blade sign.
## After the warp many float off their wall, stand in it, or cut through a screen / poster on it. Each one: its wall
## found (rays along its long axis), slid along the wall to the nearest spot where it crosses no flat sign, its inner
## edge put on the wall, and a bracket (two arms and a wall plate, dark metal) added so it hangs from something.
BLADE_MATS = {"O42_NeonV", "O42_NeonFlickerV"}
NOT_WALL = ("Neon", "_Lit", "Holo", "Sign", "Billboard", "Screen", "Goods", "Tree", "Plant", "Prop_", "Rail", "Steps",
            "Cable", "RO_", "Blade", "Stall", "Shutters", "Chair", "Sofa", "Table", "Lamp", "Light", "Ramp_ColOnly")
FLAT_SIGN = ("Neon_NoCol", "Lit_NoCol", "Holo", "Billboard", "Sign_Plate", "Sign_Text", "Sign_Sub", "Screens")
FLAT_MATS = {"O42_Screen", "O42_HoloAd", "O42_HoloLogo", "O42_Neon", "O42_NeonFlicker", "O42_Window_Warm", "O42_Window_Cool"}
WALL_GAP = 0.03


def _wall_ray(o, d, dist):
    """The first wall surface along o + d*t (t <= dist), skipping signs, props and the like: (t, normal) or None."""
    dg = bpy.context.evaluated_depsgraph_get()
    start = o.copy()
    gone = 0.0
    for _ in range(12):
        hit, loc, nrm, _i, ob, _m = SC.ray_cast(dg, start, d, distance=dist - gone)
        if not hit:
            return None
        t = gone + (loc - start).length
        if ob.type == "MESH" and not any(k in ob.name for k in NOT_WALL) and not ob.hide_render:
            return (t, nrm)
        gone = t + 0.005
        start = o + d * gone
    return None


def _quad(fidx, ob):
    me, mw = ob.data, ob.matrix_world
    pts = [mw @ me.vertices[v].co for i in fidx for v in me.polygons[i].vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def _flat_signs():
    """Every flat sign island in the city (not blades): (object, lo, hi)."""
    out = []
    for ob in OB:
        if ob.type != "MESH" or not any(k in ob.name for k in FLAT_SIGN) or not ob.data.materials:
            continue
        for fidx, lo, hi, mats in islands(ob):
            if mats & BLADE_MATS:
                continue
            if "Lit_NoCol" in ob.name and not (mats & FLAT_MATS):
                continue
            if (hi - lo).length > 30.0:
                continue
            hgt, wid = hi.z - lo.z, max(hi.x - lo.x, hi.y - lo.y)
            if hgt < 0.3 or wid > 8.0 * hgt:
                continue                                    # (a strip, a band of light: not a sign to keep clear of)
            if ("Billboard" in ob.name or "Holo" in ob.name or "Sign_Plate" in ob.name) and (hgt < 0.6 or wid < 0.6):
                continue                                    # (a pack billboard's frame, struts, lamps: not its face)
            out.append((ob, lo, hi))
    return out


def _boxes_meet(alo, ahi, blo, bhi, pad=0.03):
    return all(alo[i] < bhi[i] + pad and blo[i] < ahi[i] + pad for i in range(3))


def blades():
    flats = _flat_signs()
    log("blades", "%d flat signs to keep clear of" % len(flats))
    mounts = {}
    stats = Counter()
    placed = []                      # (lo, hi) of the blades already settled
    for ob in [o for o in OB if o.type == "MESH" and o.data.materials and BLADE_MATS & {m.name for m in o.data.materials}]:
        groups = {}
        dead = []
        for fidx, lo, hi, mats in islands(ob):
            if not (mats & BLADE_MATS):
                continue
            key = None
            for k in groups:                              # (a double-sided blade: two faces a hair apart, one sign)
                if (Vector(k[:3]) - lo).length < 0.12 and (Vector(k[3:]) - hi).length < 0.12:
                    key = k
                    break
            if key is None:
                key = (lo.x, lo.y, lo.z, hi.x, hi.y, hi.z)
            groups.setdefault(key, []).extend(fidx)
        for key, fidx in groups.items():
            lo, hi = Vector(key[:3]), Vector(key[3:])
            c = (lo + hi) / 2
            span = hi - lo
            u = Vector((1, 0, 0)) if span.x >= span.y else Vector((0, 1, 0))     # (its long horizontal axis)
            half = max(span.x, span.y) / 2
            best = None
            for s in (1, -1):
                r = _wall_ray(c, u * s, half + 1.5)
                if r and (best is None or r[0] < best[0]):
                    best = (r[0], u * s)
            if best is None:
                stats["no wall"] += 1
                continue
            t, d = best
            along = d.cross(Vector((0, 0, 1))).normalized()          # (along the wall, in the blade's plane normal)
            shift_in = d * (t - half - WALL_GAP)                        # (inner edge onto the wall)
            moved = None
            for k in [0] + [j * s for j in range(1, 11) for s in (1, -1)]:
                off = shift_in + along * (k * 0.5)
                nlo, nhi = lo + off, hi + off
                if any(_boxes_meet(nlo, nhi, flo, fhi) for (fo, flo, fhi) in flats):
                    continue
                if any(_boxes_meet(nlo, nhi, plo, phi, 0.4) for (plo, phi) in placed):
                    continue
                if k:
                    r = _wall_ray(c + along * (k * 0.5), d, half + 1.5)
                    if not r or abs(r[0] - t) > 0.35:
                        continue
                    off = d * (r[0] - half - WALL_GAP) + along * (k * 0.5)
                    nlo, nhi = lo + off, hi + off
                moved = off
                break
            if moved is None:
                why = "sign" if any(_boxes_meet(lo + shift_in, hi + shift_in, flo, fhi) for (fo, flo, fhi) in flats) else "blade"
                if stats["removed"] < 12:
                    log("blades", "removed %s at (%.1f, %.1f, %.1f): no clear spot (%s in the way)" % (ob.name, c.x, c.y, c.z, why))
                dead.extend(fidx)               # (nowhere clean on its wall: it goes -- after the moves, indices hold)
                stats["removed"] += 1
                continue
            if moved.length > 0.01:
                move_faces(ob, fidx, moved)
                stats["slid" if (moved - shift_in).length > 0.01 else "seated"] += 1
            else:
                stats["fine"] += 1
            nlo, nhi = lo + moved, hi + moved
            placed.append((nlo, nhi))
            # the bracket: a plate on the wall, two arms out under / over the sign's ends
            wall_pt = (nlo + nhi) / 2 + d * (half + WALL_GAP)
            mp = mounts.setdefault(ob.name, Part("O42Fix_BladeMounts_" + ob.name.replace("_Neon_NoCol", "")))
            yaw = math.atan2(d.y, d.x)
            mp.box((wall_pt.x, wall_pt.y, (nlo.z + nhi.z) / 2), (0.04, 0.24, nhi.z - nlo.z + 0.2), "HullDark", yaw=yaw)
            for z in (nlo.z + 0.12, nhi.z - 0.12):
                a = wall_pt - d * (2 * half + 0.15) / 2
                mp.box((a.x, a.y, z), (2 * half + 0.15, 0.05, 0.05), "HullDark", yaw=yaw)
        delete_faces(ob, dead)
    for name, mp in mounts.items():
        old = OB.get(mp.name + "_NoCol")
        if old:
            bpy.data.objects.remove(old)
        mp.finish(OB[name].users_collection[0], nocol=True)
    log("blades", ", ".join("%s %d" % kv for kv in sorted(stats.items())))


# ------------------------------------------------------------------ furniture apart
## Every pack furniture piece (its own object or a point of an instancer), as a footprint (its mesh's box, turned and
## scaled): two of one model on one spot -> one goes; a piece up on another -> down to the floor; two pieces through
## each other -> the seat (or the smaller) steps away from the other, 0.1 m at a time, up to 2 m, onto floor with no
## wall in its footprint (else, a seat goes). Seat markers (Sit_*) on a piece move with it, or go with it.
FURN = ("Chair", "Stool", "Sofa", "Couch", "Bench", "Table", "Desk", "Bed_", "Bunk", "Counter", "Shelf", "Shelves",
        "Cabinet", "Locker", "Armchair", "Dresser", "Wardrobe", "Sideboard")
SEATS = ("Chair", "Stool", "Sofa", "Couch", "Bench", "Armchair")
NOT_FURN = ("Goods", "Fill", "Cup", "Mug", "Plate", "Bottle", "Sign", "Neon", "Lamp", "Screen", "Station_", "Building",
            "Barracks", "Bld_")


class Piece:
    def __init__(self, src, pos, yaw, scl, ob, idx=None):
        self.src, self.pos, self.yaw, self.scl, self.ob, self.idx = src, pos.copy(), yaw, Vector(scl), ob, idx
        lo = Vector([min(v.co[i] for v in src.vertices) for i in range(3)])
        hi = Vector([max(v.co[i] for v in src.vertices) for i in range(3)])
        self.lo = Vector((lo.x * self.scl.x, lo.y * self.scl.y, lo.z * self.scl.z))
        self.hi = Vector((hi.x * self.scl.x, hi.y * self.scl.y, hi.z * self.scl.z))
        self.seat = any(k in src.name for k in SEATS)
        self.gone = False
        self.moved = Vector()

    def name(self):
        return self.src.name

    def area(self):
        return (self.hi.x - self.lo.x) * (self.hi.y - self.lo.y)

    def corners(self, at=None):
        p = at if at is not None else self.pos
        c, s = math.cos(self.yaw), math.sin(self.yaw)
        out = []
        for (x, y) in ((self.lo.x, self.lo.y), (self.hi.x, self.lo.y), (self.hi.x, self.hi.y), (self.lo.x, self.hi.y)):
            out.append(Vector((p.x + x * c - y * s, p.y + x * s + y * c)))
        return out

    def centre(self, at=None):
        cs = self.corners(at)
        return sum(cs, Vector((0, 0))) / 4

    def zr(self, at=None):
        p = at if at is not None else self.pos
        return (p.z + self.lo.z, p.z + self.hi.z)


def _sat(a, b, shrink=0.04):
    """Do convex quads a, b (lists of 2D Vectors) overlap by more than `shrink` along every separating axis?"""
    for poly in (a, b):
        for i in range(4):
            e = poly[(i + 1) % 4] - poly[i]
            n = Vector((-e.y, e.x)).normalized()
            pa = [n.dot(p) for p in a]
            pb = [n.dot(p) for p in b]
            if min(pa) > max(pb) - shrink or min(pb) > max(pa) - shrink:
                return False
    return True


def _meet(p, q, at=None):
    qat = q.pos + q.moved
    za, zb = p.zr(at), q.zr(qat)
    if za[0] > zb[1] - 0.05 or zb[0] > za[1] - 0.05:
        return False
    return _sat(p.corners(at), q.corners(qat))


def _pieces():
    out = []
    for o in OB:
        if o.type != "MESH":
            continue
        k = o.get("instances_of")
        if k:
            if not any(m.type == "NODES" for m in o.modifiers) or not any(s in k for s in FURN) or any(s in k for s in NOT_FURN):
                continue
            src = bpy.data.meshes.get("O42_" + k) or bpy.data.meshes.get("O42G_" + k)
            if src is None:
                continue
            me = o.data
            rot = me.attributes["rot"].data
            scl = me.attributes["scl"].data
            mw = o.matrix_world
            for i, v in enumerate(me.vertices):
                out.append(Piece(src, mw @ v.co, rot[i].vector.z, scl[i].vector, o, i))
            continue
        if not o.data.name.startswith(("O42_", "O42G_")) or not any(s in o.data.name for s in FURN) or any(s in o.data.name for s in NOT_FURN):
            continue
        loc, rot, scl = o.matrix_world.decompose()
        out.append(Piece(o.data, loc, rot.to_euler().z, scl, o))
    return out


def _solid(ob):
    return ob.type == "MESH" and not ob.get("instances_of") and not any(k in ob.name for k in NOT_WALL + ("Prop_", "_Goods"))


def _floor_at(xy, z):
    dg = bpy.context.evaluated_depsgraph_get()
    o = Vector((xy.x, xy.y, z + 0.6))
    for _ in range(6):
        hit, loc, nrm, _i, ob, _m = SC.ray_cast(dg, o, Vector((0, 0, -1)), distance=1.2)
        if not hit:
            return None
        if _solid(ob) and nrm.z > 0.7:
            return loc.z
        o = loc - Vector((0, 0, 0.005))
    return None


def _clear_of_walls(p, at):
    """No wall through the footprint at `at`: rays at knee height from its middle out to each side and corner."""
    dg = bpy.context.evaluated_depsgraph_get()
    c = p.centre(at)
    z = at.z + min(0.4, (p.hi.z - p.lo.z) * 0.5)
    o = Vector((c.x, c.y, z))
    for q in p.corners(at):
        d = Vector((q.x - c.x, q.y - c.y, 0.0))
        L = d.length
        if L < 1e-3:
            continue
        start, gone = o.copy(), 0.0
        while gone < L:
            hit, loc, nrm, _i, ob, _m = SC.ray_cast(dg, start, d / L, distance=L - gone)
            if not hit:
                break
            if _solid(ob):
                return False
            gone += (loc - start).length + 0.005
            start = o + d / L * gone
    return True


def _seat_markers(p):
    c = p.centre()
    return [e for e in OB if e.type == "EMPTY" and e.name.startswith("Sit_") and
            (e.location.xy - c).length < 0.6 and abs(e.location.z - p.pos.z) < 1.2]


def _apply(p, kill):
    if p.idx is None:
        if p.gone:
            kill.update(e.name for e in _seat_markers(p))
            if p.ob.name in OB:
                bpy.data.objects.remove(p.ob)
        else:
            p.ob.location += p.moved
        return
    # (instancer points: moved here; the gone ones dropped when its mesh is rebuilt)
    if not p.gone:
        me = p.ob.data
        me.vertices[p.idx].co += p.ob.matrix_world.inverted().to_3x3() @ p.moved


def _drop_points(ob, idx):
    me = ob.data
    keep = [i for i in range(len(me.vertices)) if i not in idx]
    cos = [me.vertices[i].co.copy() for i in keep]
    rot = [me.attributes["rot"].data[i].vector.copy() for i in keep]
    scl = [me.attributes["scl"].data[i].vector.copy() for i in keep]
    extra = {a.name: [a.data[i].value if hasattr(a.data[i], "value") else a.data[i].vector.copy() for i in keep]
             for a in me.attributes if a.domain == "POINT" and a.name not in ("position", "rot", "scl")}
    new = bpy.data.meshes.new(me.name)
    new.vertices.add(len(keep))
    for i, co in enumerate(cos):
        new.vertices[i].co = co
    for nm, src in (("rot", rot), ("scl", scl)):
        at = new.attributes.new(nm, "FLOAT_VECTOR", "POINT")
        for i, v in enumerate(src):
            at.data[i].vector = v
    for nm, vals in extra.items():
        old = me.attributes[nm]
        at = new.attributes.new(nm, old.data_type, "POINT")
        for i, v in enumerate(vals):
            if hasattr(at.data[i], "value"):
                at.data[i].value = v
            else:
                at.data[i].vector = v
    ob.data = new
    bpy.data.meshes.remove(me)
    new.name = ob.name


def furniture():
    ps = _pieces()
    log("furn", "%d pieces of furniture" % len(ps))
    stats = Counter()
    grid = {}
    for p in ps:
        grid.setdefault((int(p.pos.x // 4), int(p.pos.y // 4)), []).append(p)

    def near(p):
        gx, gy = int(p.pos.x // 4), int(p.pos.y // 4)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for q in grid.get((gx + dx, gy + dy), ()):
                    if q is not p and not q.gone:
                        yield q

    for rnd in range(3):
        changed = 0
        for p in ps:
            if p.gone:
                continue
            for q in list(near(p)):
                if p.gone or q.gone or not _meet(p, q, p.pos + p.moved):
                    continue
                # duplicates: one model twice on one spot
                if p.src == q.src and (p.centre(p.pos + p.moved) - q.centre(q.pos + q.moved)).length < 0.35:
                    loser = p if (p.idx is not None) <= (q.idx is not None) and id(p) > id(q) else q
                    loser.gone = True
                    stats["duplicate removed"] += 1
                    changed += 1
                    continue
                # which one moves: up-on-another first, then the seat, then the smaller
                pz, qz = (p.pos + p.moved).z, (q.pos + q.moved).z
                if abs(pz - qz) > 0.25:
                    mv = p if pz > qz else q
                elif p.seat != q.seat:
                    mv = p if p.seat else q
                else:
                    mv = p if p.area() <= q.area() else q
                other = q if mv is p else p
                cur = mv.pos + mv.moved
                if abs(pz - qz) > 0.25:                       # down to the floor first
                    f = _floor_at(mv.centre(cur), min(pz, qz))
                    if f is not None:
                        mv.moved.z += f - cur.z
                        cur = mv.pos + mv.moved
                        stats["down off another"] += 1
                d = mv.centre(cur) - other.centre(other.pos + other.moved)
                if d.length < 0.05:
                    d = Vector((-math.sin(mv.yaw), math.cos(mv.yaw)))   # (its facing axis)
                d = Vector((d.x, d.y, 0.0)).normalized()
                side = Vector((-d.y, d.x, 0.0))
                done = False
                for dirn in (d, side, -side):
                    for k in range(1, 21):
                        at = cur + dirn * (0.1 * k)
                        if _meet(mv, other, at) or any(_meet(mv, r, at) for r in near(mv) if r is not other):
                            continue
                        f = _floor_at(mv.centre(at), at.z)
                        if f is None or abs(f - at.z) > 0.15 or not _clear_of_walls(mv, at):
                            continue
                        mv.moved = at - mv.pos
                        done = True
                        break
                    if done:
                        break
                if done:
                    stats["stepped apart"] += 1
                    changed += 1
                elif mv.seat:
                    mv.gone = True
                    stats["seat removed (no room)"] += 1
                    changed += 1
                elif _sat(mv.corners(cur), other.corners(other.pos + other.moved), 0.15):
                    mv.gone = True                              # (deep in another, nowhere to go: the smaller goes)
                    stats["removed (no room)"] += 1
                    changed += 1
                else:
                    stats["left (no room)"] += 1
                    log("furn", "no room: %s at (%.1f, %.1f, %.1f) in %s" % (mv.name(), cur.x, cur.y, cur.z, other.name()))
        if not changed:
            break
    # markers ride with their seats
    for p in ps:
        if p.moved.length > 0.001 and not p.gone:
            for e in _seat_markers(p):
                e.location += p.moved
    drop = {}
    kill = set()
    for p in ps:
        if p.gone and p.idx is not None:
            drop.setdefault(p.ob.name, set()).add(p.idx)
            kill.update(e.name for e in _seat_markers(p))
    for p in ps:
        _apply(p, kill)
    for nm in kill:
        if OB.get(nm):
            bpy.data.objects.remove(OB[nm])
    for nm, idx in drop.items():
        _drop_points(OB[nm], idx)
    if kill:
        log("furn", "%d seat markers went with their seats" % len(kill))
    log("furn", ", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do")


SECTIONS = [("gambit", gambit), ("fronts", stairfronts), ("blades", blades), ("furn", furniture)]


def main():
    if SC.get("o42_placement", 0) >= VERSION and not ONLY:
        log("all", "already at version %d (scene flag): nothing to do" % VERSION)
        return
    for name, fn in SECTIONS:
        if ONLY and name not in ONLY:
            continue
        fn()
    if DRY:
        log("all", "dry run: not saved")
        return
    if not ONLY:
        SC["o42_placement"] = VERSION
    bpy.ops.wm.save_mainfile()
    log("all", "saved")


main()
