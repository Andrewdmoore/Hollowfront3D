## Outpost-42: the placement pass (docs/OUTPOST42.md "Placement and glow"). One-shot on the committed .blend, after
## outpost42_open_goods_tidy.py; flagged scene["o42_placement"] = VERSION (bump to replay a section on a fresh checkout).
## The shrink left furniture at full size while the rooms around it shrank: chairs on and inside tables, sofas through
## each other, closed shop fronts across the spoke stairs, signs into walls and through each other. Each section fixes
## one kind of case, from data (markers, the audit's spots), and prints what it moved:
##   gambit      the Gambit Lounge re-laid: card and chess tables rebuilt at a size that fits the room, chairs on the
##               floor round them facing in, sofas along the south wall, pendants over the tables, the seat/table
##               markers moved with them, the old hologram slabs (white blobs) gone (the game deals holo cards)
##   fronts      closed shop fronts standing on the spoke / Underdecks stairs taken out (shutter, CLOSED neon, marker),
##               the Void Lounge stall slid off its flight
##   blades      vertical blade signs seated on their wall (inner edge on it), slid along it clear of screens, posters,
##               windows and other blades (or removed), a bracket each (O42Fix_BladeMounts_*)
##   furn        pack furniture apart: duplicates on one spot removed, pieces up on others put down, pieces through each
##               other stepped apart onto clear floor (or the seat removed); their Sit_* markers follow
##   fit (v2)    every flat sign face measured as the audit does: cut by a wall / deck / ceiling -> slid clear, shrunk to
##               the free span, or removed (blades lifted off the decks they poked through, brackets with them)
## Sections carry the version that added them: a .blend at an older version runs only the newer ones.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_placement.py [-- --dry] [-- --only gambit]
##   (FITDBG=x,y prints the fit section's rays for the sign face at plan x, y)
import bpy, bmesh, math, os, re, sys
from collections import Counter
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())                 # (Part, mat, polar)
VERSION = 4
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
            "Cable", "RO_", "Blade", "Stall", "Shutters", "Chair", "Sofa", "Table", "Lamp", "Light", "Ramp_ColOnly",
            "Wayfinding", "Kiosk", "Mounts")
FLAT_SIGN = ("Neon_NoCol", "Lit_NoCol", "Holo", "Billboard", "Sign_Plate", "Sign_Text", "Sign_Sub", "Screens")
FLAT_MATS = {"O42_Screen", "O42_HoloAd", "O42_HoloLogo", "O42_Neon", "O42_NeonFlicker", "O42_Window_Warm", "O42_Window_Cool"}
WALL_GAP = 0.03


def _wall_ray(o, d, dist, skip=None):
    """The first wall surface along o + d*t (t <= dist), skipping signs, props and the like: (t, normal) or None."""
    skip = NOT_WALL if skip is None else skip
    dg = bpy.context.evaluated_depsgraph_get()
    start = o.copy()
    gone = 0.0
    for _ in range(12):
        hit, loc, nrm, _i, ob, _m = SC.ray_cast(dg, start, d, distance=dist - gone)
        if not hit:
            return None
        t = gone + (loc - start).length
        if ob.type == "MESH" and not any(k in ob.name for k in skip) and not ob.hide_render:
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


# ------------------------------------------------------------------ signs fit their walls (stage 2)
## Every flat sign face in the merged sign meshes (screens, holo-ads, neon words, windows, the blades) measured as the
## audit does (verify_world_integrity SIGN_IN_WALL): from just in front of its face, out along its face to each edge.
## A wall, deck or ceiling met before an edge cuts it: it slides clear the other way if there's room, else it shrinks
## to the free span (centred in it), else (under half its size) it goes. A blade's bracket moves with it.
## (Composite signs -- Sign_Text letters on a Sign_Plate -- are left whole: moving one letter would break the word.)
FIT_OBJ = ("Neon_NoCol", "Lit_NoCol", "Screens", "HoloAd", "_Holo_NoCol")
FIT_MATS = FLAT_MATS | BLADE_MATS | {"O42_Sign"}
FIT_MIN = 0.08                  # (cut deeper than this: fix it)
## What the fit looks through: as the blades', but stair steps and pack props (a vending machine) are in the way.
FIT_SKIP = tuple(k for k in NOT_WALL if k not in ("Steps", "Prop_")) + ("Prop_Sign", "Prop_Billboard", "Prop_Screen",
                                                                        "Prop_Neon")


def _fit_axis(o, a, half):
    """Free room from point o along +a and -a, up to half + 2 m each way."""
    out = []
    for sgn in (1, -1):
        r = _wall_ray(o, a * sgn, half + 2.0, FIT_SKIP)
        out.append(r[0] if r else half + 2.0)
    return out


def _wall_ray_dbg(o, d, dist):
    dg = bpy.context.evaluated_depsgraph_get()
    start, gone = o.copy(), 0.0
    for _ in range(12):
        hit, loc, nrm, _i, ob, _m = SC.ray_cast(dg, start, d, distance=dist - gone)
        if not hit:
            return None
        t = gone + (loc - start).length
        if ob.type == "MESH" and not any(k in ob.name for k in NOT_WALL) and not ob.hide_render:
            return (round(t, 2), ob.name, tuple(round(x, 2) for x in nrm))
        gone = t + 0.005
        start = o + d * gone
    return None


def _xform_verts(ob, vids, fn):
    me = ob.data
    mw = ob.matrix_world
    inv = mw.inverted()
    for i in vids:
        v = me.vertices[i]
        v.co = inv @ fn(mw @ v.co)
    me.update()


def _fit_plan(c, n, pts, ob_name="", mats=()):
    """How a flat sign (its points, face normal n) fits its wall: [] (fine), None (no room: it goes), or the moves
    [(axis, shift, scale)] -- see fit()."""
    n = n.copy()
    n.z = 0.0
    if n.length < 1e-3:
        return []
    n.normalize()
    u = n.cross(Vector((0, 0, 1))).normalized()
    w = Vector((0, 0, 1))
    hu = max(abs((p - c).dot(u)) for p in pts)
    hw = max(abs((p - c).dot(w)) for p in pts)
    if max(hu, hw) < 0.12 or min(hu, hw) < 0.06:
        return []
    fb = _wall_ray(c, n, 0.5, FIT_SKIP)
    bb = _wall_ray(c, -n, 0.5, FIT_SKIP)
    front = -n if (fb and not bb) else n
    for off in (0.04, 0.1, 0.2, 0.35, 0.5):
        face = c + front * off
        r = _wall_ray(face, -front, off + 0.6, FIT_SKIP)
        if not (r and r[1].dot(-front) > 0):
            break
    else:
        return []
    moves = []
    for a, h in ((u, hu), (w, hw)):
        tp, tn = _fit_axis(face, a, h)
        if max(h - tp, h - tn) <= FIT_MIN:
            continue
        if tp + tn >= 2 * h + 0.1:
            moves.append((a, -(h - tp + 0.05) if h > tp else (h - tn + 0.05), 1.0))
        else:
            moves.append((a, (tp - tn) / 2, (tp + tn - 0.1) / (2 * h)))
    if any(k < 0.5 for (_a, _s, k) in moves):
        return None
    return moves


def _move_fn(moves, c):
    def fn(p):
        q = p.copy()
        for a, shift, k in moves:
            t = (p - c).dot(a)
            q += a * (shift + t * k - t)
        return q
    return fn


## Composite signs -- a plate, its letters (Sign_Text), its sub-line (Sign_Sub) -- fitted as one: the islands of a
## sign's objects clustered by touch (0.3 m), each cluster's plane from its biggest face, moved / shrunk / removed whole.
SIGN_PART = re.compile(r"^(.*Sign)_(Plate|Text|Sub)(_NoCol)?$")
SIGN_MAX_SLIDE = 4.0            # (the audit-driven fix only: a named sign slid along its wall out of a wall it runs into)
SIGN_MIN_SCALE = 0.6
SIGN_PLANTED = ("Homestead_Plot",)   # (plot signs on posts planted in the soil: their foot is in the ground on purpose)


def fit_signs():
    groups = {}
    for o in OB:
        if o.type == "MESH" and SIGN_PART.match(o.name):
            groups.setdefault(SIGN_PART.match(o.name).group(1), []).append(o)
    stats = Counter()
    for key, obs in groups.items():
        parts = []                                     # (ob, fidx, lo, hi)
        for o in obs:
            for fidx, lo, hi, _m in islands(o):
                parts.append((o, fidx, lo, hi))
        clusters = []
        for prt in parts:
            hit = [cl for cl in clusters if any(_boxes_meet(prt[2], prt[3], q[2], q[3], 0.3) for q in cl)]
            new = [prt]
            for cl in hit:
                new.extend(cl)
                clusters.remove(cl)
            clusters.append(new)
        for cl in clusters:
            pts, big, bign = [], 0.0, None
            for o, fidx, _lo, _hi in cl:
                me, mw = o.data, o.matrix_world
                for i in fidx:
                    pg = me.polygons[i]
                    if pg.area * mw.median_scale ** 2 > big:
                        big, bign = pg.area * mw.median_scale ** 2, (mw.to_3x3() @ pg.normal).normalized()
                pts.extend(mw @ me.vertices[v].co for i in fidx for v in me.polygons[i].vertices)
            if bign is None or abs(bign.z) > 0.7:
                continue
            c = sum(pts, Vector()) / len(pts)
            if any(k in key for k in SIGN_PLANTED):
                continue
            moves = _fit_plan(c, bign, pts)
            if moves == []:
                continue
            if moves is None or any(abs(sh) > SIGN_MAX_SLIDE or k < SIGN_MIN_SCALE for (_a, sh, k) in moves):
                log("fit", "sign %s at (%.1f, %.1f, %.1f): left -- %s" % (key, c.x, c.y, c.z, "no room" if moves is None else
                    ", ".join("%s %.2f m x%.2f" % ("up" if a.z else "along", sh, k) for a, sh, k in moves)))
                stats["left (too big a change)"] += 1
                continue
            fn = _move_fn(moves, c)
            for o, fidx, _lo, _hi in cl:
                _xform_verts(o, sorted({v for i in fidx for v in o.data.polygons[i].vertices}), fn)
            stats["shrunk" if any(k < 0.999 for (_a, _s, k) in moves) else "slid"] += 1
            for a, shift, k in moves:
                log("fit", "sign %s at (%.1f, %.1f, %.1f): %s %.2f m, scale %.2f" % (key, c.x, c.y, c.z,
                    "up" if a.z else "along", shift, k))
    log("fit", "signs: " + (", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do"))


# ------------------------------------------------------------------ nothing through a named sign's face (stage 4)
## In game (o42_shots at each named sign the audit still reported): a shopfront's lit window panels and strips stood
## through the lettering (Aegis Outfitters, Kessler Arms Exchange, the Gambit's Game Room), the Academy Quad's sign sat
## behind its colonnade, a flat plate on a curved facade sank into it at both ends. Each named sign (plate + letters, as
## fit_signs clusters them) is sampled 11 x 5 over its face: a ray from 3 m out in front comes back through it; the
## first thing that isn't the sign and stands in front of the plate's back (within CLEAR_NEAR m) pushes the whole sign
## out that far + 4 cm, at most CLEAR_MAX m. The gateway banners (BANNERS: plates spanning an opening, their ends set
## into the walls on purpose) aren't pushed: their letters are narrowed instead, about the plate's middle, to clear the
## walls they ran into (at least BANNER_MIN_SCALE).
CLEAR_NEAR = 2.2
CLEAR_MAX = 1.5
BANNERS = ("Ring_Gate_", "Residential_District", "Spire_District", "Docks_Ceremony", "Leisure_Lounge")
BANNER_MIN_SCALE = 0.6
BANNER_PUSH = "--banners" in ARGS


def _sign_clusters():
    groups = {}
    for o in OB:
        if o.type == "MESH" and SIGN_PART.match(o.name):
            groups.setdefault(SIGN_PART.match(o.name).group(1), []).append(o)
    for key, obs in groups.items():
        parts = [(o, fidx, lo, hi) for o in obs for fidx, lo, hi, _m in islands(o)]
        clusters = []
        for prt in parts:
            hit = [cl for cl in clusters if any(_boxes_meet(prt[2], prt[3], q[2], q[3], 0.3) for q in cl)]
            new = [prt]
            for cl in hit:
                new.extend(cl)
                clusters.remove(cl)
            clusters.append(new)
        for cl in clusters:
            yield key, obs, cl


def _bbox(o):
    bb = [o.matrix_world @ Vector(q) for q in o.bound_box]
    return [min(v[i] for v in bb) for i in range(3)], [max(v[i] for v in bb) for i in range(3)]


def _ray_skip(dg, a, d, dist, skip):
    """First hit from a along d within dist on anything not in `skip` (object names): (t, object) or None."""
    gone = 0.0
    for _ in range(12):
        ok, loc, _n, _i, ob, _m = SC.ray_cast(dg, a + d * gone, d, distance=dist - gone)
        if not ok:
            return None
        ob = ob.original if hasattr(ob, "original") else ob
        gone += (loc - (a + d * gone)).length
        if ob.name not in skip and not any(c.name.startswith("O42_RenderOnly") for c in ob.users_collection):
            return gone, ob
        gone += 0.005
    return None


def clearfront():
    dg = bpy.context.evaluated_depsgraph_get()
    stats = Counter()
    # the tram street-sign gantries the stairs to the platform were later built through (stations 1, 3, 5): the
    # station keeps its sign over the platform
    for o in list(OB):
        m = re.match(r"^Tram_Station_(\d+)_StreetSign_(Plate|Text)", o.name)
        st = OB.get("O42Fix_Stairs_Tram_%s_Steps_NoCol" % m.group(1)) if m else None
        if st is None:
            continue
        from mathutils.bvhtree import BVHTree
        wt = lambda x: BVHTree.FromPolygons([x.matrix_world @ v.co for v in x.data.vertices],
                                            [list(pg.vertices) for pg in x.data.polygons])
        hits = wt(o).overlap(wt(st))
        if len(hits) >= 3:
            log("clear", "%s stands in the stairs: removed" % o.name)
            bpy.data.objects.remove(o)
            stats["street sign on stairs removed"] += 1
    for key, obs, cl in list(_sign_clusters()):
        banner = any(b in key for b in BANNERS)
        if (banner and not BANNER_PUSH) or any(k in key for k in SIGN_PLANTED):
            continue
        skip = {o.name for o in obs}
        pts, big, bign = [], 0.0, None
        for o, fidx, _lo, _hi in cl:
            me, mw = o.data, o.matrix_world
            for i in fidx:
                pg = me.polygons[i]
                if pg.area * mw.median_scale ** 2 > big:
                    big, bign = pg.area * mw.median_scale ** 2, (mw.to_3x3() @ pg.normal).normalized()
            pts.extend(mw @ me.vertices[v].co for i in fidx for v in me.polygons[i].vertices)
        if bign is None or abs(bign.z) > 0.7:
            continue
        r = _rect(pts, bign)
        c = r["c"]
        fa = _ray_skip(dg, c, bign, 6.0, skip)
        fb = _ray_skip(dg, c, -bign, 6.0, skip)
        f = bign if (fa[0] if fa else 99.0) >= (fb[0] if fb else 99.0) else -bign
        dmin = min((p - c).dot(f) for p in pts)
        dmax = max((p - c).dot(f) for p in pts)
        cut = {}                                       # column -> deepest poke through the sign's slab
        near = Counter()                               # column -> samples blocked just in front (a colonnade)
        nearest = 0.0
        what = Counter()
        n = 0
        for i in range(11):
            for j in range(5):
                a = c + r["u"] * r["hu"] * (i / 5.0 - 1.0) * 0.97 + r["w"] * r["hw"] * (j / 2.0 - 1.0) * 0.9
                n += 1
                h = _ray_skip(dg, a + f * 3.0, -f, 3.0 - dmin + 0.02, skip)
                if not h or "_Sign_" in h[1].name or "ColOnly" in h[1].name:
                    continue
                dd = 3.0 - h[0]
                if dd < dmin - 0.01:
                    continue
                if dd <= dmax + 0.3:
                    cut[i] = max(cut.get(i, 0.0), dd - dmin + 0.04)
                    what[h[1].name] += 1
                elif dd - dmax < CLEAR_NEAR and not any(k in h[1].name for k in ("Tree", "Plant", "Preset", "Lamp")):
                    near[i] += 1
                    nearest = max(nearest, dd - dmin + 0.04) if nearest else dd - dmin + 0.04
                    what[h[1].name] += 1
        blocked = sum(near.values()) >= 0.3 * n
        if banner:
            # a gateway banner: out onto the face of the wall round the opening, whatever pokes through it
            cut = {i: v for i, v in cut.items()}
            blocked = False
        if not cut and not blocked:
            continue
        inner = [i for i in cut if abs(i - 5) <= 2]
        if cut and not inner and not blocked and not banner and max(cut.values()) > 0.3:
            # only its ends sink into the wall (a flat sign on a curved facade): narrowed to the clean span
            span = min(abs(i - 5) for i in cut) - 0.5
            k = span / 5.0
            if k >= BANNER_MIN_SCALE:
                fn = _move_fn([(r["u"], 0.0, k)], c)
                for o, fidx, _lo, _hi in cl:
                    _xform_verts(o, sorted({v for i in fidx for v in o.data.polygons[i].vertices}), fn)
                log("clear", "sign %s at (%.1f, %.1f, %.1f): narrowed x%.2f (its ends in %s)" % (key, c.x, c.y, c.z, k,
                    ", ".join(nm for nm, _ in what.most_common(2))))
                stats["narrowed"] += 1
                continue
        push = max(list(cut.values()) + ([nearest] if blocked else []))
        if push > CLEAR_MAX:
            log("clear", "sign %s at (%.1f, %.1f, %.1f): %.2f m out needed (%s) -- left" % (key, c.x, c.y, c.z, push,
                ", ".join(nm for nm, _ in what.most_common(3))))
            stats["left (too far)"] += 1
            continue
        fn = lambda q, _f=f * push: q + _f
        for o, fidx, _lo, _hi in cl:
            _xform_verts(o, sorted({v for i in fidx for v in o.data.polygons[i].vertices}), fn)
        log("clear", "sign %s at (%.1f, %.1f, %.1f): %.2f m out (past %s)" % (key, c.x, c.y, c.z, push,
            ", ".join(nm for nm, _ in what.most_common(3))))
        stats["pushed out"] += 1
    log("clear", ", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do")


# ------------------------------------------------------------------ no two signs in one spot (stage 3)
## Every sign as a rectangle in its plane: the named signs (a plate with its letters, clustered as in fit_signs) and the
## pack billboards are keepers; the merged fillers (screens, holo-ads, neon, lit windows, blades) give way. A filler over
## or through a keeper goes; of two fillers over or through each other the smaller goes. "Over" and "through" as the
## audit's SIGN_OVERLAP: the other's face sampled 7 x 7 in this one's frame -- in its plane over it, or across it.
UNCLASH_BB = ("Bld_Billboard", "Prop_Billboard")


def _rect(pts, n):
    n = n.normalized()
    u = n.cross(Vector((0, 0, 1)))
    u = Vector((1, 0, 0)) if u.length < 0.2 else u.normalized()
    w = n.cross(u).normalized()
    c = sum(pts, Vector()) / len(pts)
    return {"c": c, "n": n, "u": u, "w": w, "hu": max(abs((p - c).dot(u)) for p in pts),
            "hw": max(abs((p - c).dot(w)) for p in pts)}


def _clash(a, b):
    """"over", "through" or "" -- b against a."""
    if (a["c"] - b["c"]).length > a["hu"] + a["hw"] + b["hu"] + b["hw"]:
        return ""
    over = pos = neg = 0
    inside_all = True
    for i in range(7):
        for j in range(7):
            p = b["c"] + b["u"] * (b["hu"] * (i / 3.0 - 1) * 0.9) + b["w"] * (b["hw"] * (j / 3.0 - 1) * 0.9)
            q = p - a["c"]
            ins = abs(q.dot(a["u"])) < a["hu"] * 0.95 and abs(q.dot(a["w"])) < a["hw"] * 0.95
            d = q.dot(a["n"])
            if not ins:
                inside_all = False
                continue
            if abs(d) < 0.25:
                over += 1
            if d > 0.03:
                pos += 1
            elif d < -0.03:
                neg += 1
    if pos and neg and abs(a["n"].dot(b["n"])) < 0.9:
        return "through"
    if over > 5 and not inside_all:
        return "over"
    return ""


def _keepers():
    out = []
    groups = {}
    for o in OB:
        if o.type == "MESH" and SIGN_PART.match(o.name):
            groups.setdefault(SIGN_PART.match(o.name).group(1), []).append(o)
    for key, obs in groups.items():
        parts = [(o, fidx, lo, hi) for o in obs for fidx, lo, hi, _m in islands(o)]
        clusters = []
        for prt in parts:
            hit = [cl for cl in clusters if any(_boxes_meet(prt[2], prt[3], q[2], q[3], 0.3) for q in cl)]
            new = [prt]
            for cl in hit:
                new.extend(cl)
                clusters.remove(cl)
            clusters.append(new)
        for cl in clusters:
            pts, big, bign = [], 0.0, None
            for o, fidx, _lo, _hi in cl:
                me, mw = o.data, o.matrix_world
                for i in fidx:
                    if me.polygons[i].area > big:
                        big, bign = me.polygons[i].area, mw.to_3x3() @ me.polygons[i].normal
                pts.extend(mw @ me.vertices[v].co for i in fidx for v in me.polygons[i].vertices)
            if bign is not None and abs(bign.normalized().z) < 0.7:
                r = _rect(pts, bign)
                r["name"] = key
                out.append(r)
    # the pack billboards: their mesh's box, turned; the face is across its thinnest horizontal side
    for o in OB:
        if o.type != "MESH":
            continue
        k = o.get("instances_of")
        places = []
        if k and any(b in k for b in UNCLASH_BB):
            src = bpy.data.meshes.get("O42_" + k) or bpy.data.meshes.get("O42G_" + k)
            if src is None:
                continue
            me = o.data
            for i, v in enumerate(me.vertices):
                rz = me.attributes["rot"].data[i].vector.z
                sc = me.attributes["scl"].data[i].vector
                from mathutils import Matrix
                m = Matrix.Translation(o.matrix_world @ v.co) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Diagonal((sc.x, sc.y, sc.z, 1))
                places.append((src, m))
        elif not k and o.data.name.startswith("O42_") and any(b in o.data.name for b in UNCLASH_BB):
            places.append((o.data, o.matrix_world))
        for src, m in places:
            lo = Vector([min(v.co[i] for v in src.vertices) for i in range(3)])
            hi = Vector([max(v.co[i] for v in src.vertices) for i in range(3)])
            sx, sy = (hi.x - lo.x) * m.to_scale().x, (hi.y - lo.y) * m.to_scale().y
            nl = Vector((0, 1, 0)) if sy < sx else Vector((1, 0, 0))
            cs = [m @ Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
            r = _rect(cs, (m.to_3x3() @ nl))
            r["name"] = src.name
            out.append(r)
    return out


def _billboards_through_decks():
    """Pack billboards standing on one floor up through the deck over it (the spoke billboards through the walkway):
    removed -- their points dropped from the instancer / their objects deleted."""
    from mathutils import Matrix
    drop, kill = {}, []
    for o in list(OB):
        if o.type != "MESH":
            continue
        k = o.get("instances_of")
        places = []
        if k and any(b in k for b in UNCLASH_BB):
            src = bpy.data.meshes.get("O42_" + k) or bpy.data.meshes.get("O42G_" + k)
            if src is None:
                continue
            me = o.data
            for i, v in enumerate(me.vertices):
                sc = me.attributes["scl"].data[i].vector
                places.append((src, o.matrix_world @ v.co, sc.z, i))
        elif not k and o.data.name.startswith("O42_") and any(b in o.data.name for b in UNCLASH_BB):
            loc, _r, sc = o.matrix_world.decompose()
            places.append((o.data, loc, sc.z, None))
        for src, at, sz, idx in places:
            lo = min(v.co.z for v in src.vertices) * sz
            hi = max(v.co.z for v in src.vertices) * sz
            if hi - lo < 2.0:
                continue
            for dx, dy in ((0.0, 0.0), (0.6, 0.0), (-0.6, 0.0), (0.0, 0.6), (0.0, -0.6)):
                top = Vector((at.x + dx, at.y + dy, at.z + hi - 0.1))
                r = _wall_ray(top, Vector((0, 0, -1)), hi - lo - 0.6, FIT_SKIP + (o.name,))   # (not its own frame)
                if r and r[1].z > 0.7 and r[0] < hi - lo - 0.6:
                    log("unclash", "%s at (%.1f, %.1f, %.1f) removed: up through a deck %.1f m over its foot" % (
                        src.name, at.x, at.y, at.z, hi - lo - 0.1 - r[0]))
                    if idx is None:
                        kill.append(o.name)
                    else:
                        drop.setdefault(o.name, set()).add(idx)
                    break
    for nm in kill:
        bpy.data.objects.remove(OB[nm])
    for nm, idx in drop.items():
        _drop_points(OB[nm], idx)
    return len(kill) + sum(len(v) for v in drop.values())


def unclash():
    n = _billboards_through_decks()
    if n:
        log("unclash", "%d pack billboards through decks removed" % n)
    keep = _keepers()
    fill = []
    for ob in [o for o in OB if o.type == "MESH" and any(k in o.name for k in FIT_OBJ) and o.data.materials and
               FIT_MATS & {m.name for m in o.data.materials}]:
        me, mw = ob.data, ob.matrix_world
        for fidx, lo, hi, mats in islands(ob):
            if not (mats & FIT_MATS):
                continue
            big = max(fidx, key=lambda i: me.polygons[i].area)
            n = mw.to_3x3() @ me.polygons[big].normal
            if n.length < 1e-6 or abs(n.normalized().z) > 0.7:
                continue
            pts = [mw @ me.vertices[v].co for i in fidx for v in me.polygons[i].vertices]
            r = _rect(pts, n)
            if max(r["hu"], r["hw"]) < 0.12 or min(r["hu"], r["hw"]) < 0.06:
                continue
            r.update({"ob": ob, "fidx": fidx, "name": ob.name, "mat": sorted(mats)[0]})
            fill.append(r)
    grid = {}
    for i, r in enumerate(fill):
        grid.setdefault((int(r["c"].x // 6), int(r["c"].y // 6)), []).append(i)

    def near(c):
        gx, gy = int(c.x // 6), int(c.y // 6)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                yield from grid.get((gx + dx, gy + dy), ())

    gone = set()
    stats = Counter()
    for k in keep:
        for i in near(k["c"]):
            f = fill[i]
            if i in gone or abs(f["c"].z - k["c"].z) > k["hw"] + f["hw"] + 1:
                continue
            if _clash(k, f) or _clash(f, k):
                gone.add(i)
                stats["filler off a named sign / billboard"] += 1
                if stats["filler off a named sign / billboard"] <= 40:
                    log("unclash", "%s %s at (%.1f, %.1f, %.1f) removed: over %s" % (f["name"], f["mat"], f["c"].x, f["c"].y,
                        f["c"].z, k["name"]))
    for i, a in enumerate(fill):
        if i in gone:
            continue
        for j in near(a["c"]):
            if j <= i or j in gone or i in gone:
                continue
            b = fill[j]
            if b["ob"] == a["ob"] and (a["c"] - b["c"]).length < 0.12:
                continue                                    # (a double-sided twin)
            if _clash(a, b) or _clash(b, a):
                lose = i if a["hu"] * a["hw"] < b["hu"] * b["hw"] else j
                gone.add(lose)
                # its twin goes with it
                for t in near(fill[lose]["c"]):
                    if t != lose and fill[t]["ob"] == fill[lose]["ob"] and (fill[t]["c"] - fill[lose]["c"]).length < 0.12:
                        gone.add(t)
                stats["smaller of two fillers"] += 1
    dead = {}
    for i in gone:
        dead.setdefault(fill[i]["ob"].name, []).extend(fill[i]["fidx"])
    for nm, idx in dead.items():
        delete_faces(OB[nm], idx)
    log("unclash", "%d keepers, %d fillers: " % (len(keep), len(fill)) +
        (", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do"))


# ------------------------------------------------------------------ the audit's own sign findings (report-driven)
## After the sections above, what the audit (verify_world_integrity -- city) still reports, fixed from its spots file:
## SIGN_IN_WALL -- the sign (a merged face; a named sign's plate + letters whole) slid back from the wall along the
## audit's cut direction by the cut + 5 cm if the room the audit measured allows, else shrunk to the free span (a filler
## under half its size goes; a named sign is left and reported). SIGN_OVERLAP -- a filler in the pair goes (of two
## fillers the smaller). Run: --only auditfix, after an audit; it refuses a report it has applied already.
SPOTS = os.path.join(os.path.dirname(HERE), "..", "assets", "renders", "outpost42", "audit", "city_spots.json")


def _bl(v):
    return Vector((v[0], -v[2], v[1]))                  # (Godot city space -> Blender)


def _find_island(name, at, reach=0.6):
    """(object, face indices, points) of the island of `name` whose middle is nearest `at` (Blender), or None."""
    o = OB.get(name)
    if o is None or o.type != "MESH":
        return None
    best = None
    me, mw = o.data, o.matrix_world
    for fidx, lo, hi, _m in islands(o):
        c = (lo + hi) / 2
        d = (c - at).length
        if d < reach and (best is None or d < best[0]):
            best = (d, fidx)
    if best is None:
        return None
    pts = [mw @ me.vertices[v].co for i in best[1] for v in me.polygons[i].vertices]
    return o, best[1], pts


def _cluster_of(o, fidx):
    """A named sign's whole cluster (its plate, letters, sub-line) holding island fidx of o: [(ob, fidx)]."""
    m = SIGN_PART.match(o.name)
    if not m:
        return [(o, fidx)]
    key = m.group(1)
    obs = [x for x in OB if x.type == "MESH" and SIGN_PART.match(x.name) and SIGN_PART.match(x.name).group(1) == key]
    parts = [(x, fi, lo, hi) for x in obs for fi, lo, hi, _m in islands(x)]
    clusters = []
    for prt in parts:
        hit = [cl for cl in clusters if any(_boxes_meet(prt[2], prt[3], q[2], q[3], 0.3) for q in cl)]
        new = [prt]
        for cl in hit:
            new.extend(cl)
            clusters.remove(cl)
        clusters.append(new)
    want = set(fidx)
    for cl in clusters:
        if any(x is o and set(fi) == want for x, fi, _lo, _hi in cl):
            return [(x, fi) for x, fi, _lo, _hi in cl]
    return [(o, fidx)]


def _drop_placement(mesh_name, at, reach=1.5):
    """Remove the placement of pack mesh `mesh_name` (an instancer's point or an object) nearest `at` (Blender, its
    middle): True if one was within reach."""
    best = None
    for o in OB:
        if o.type != "MESH":
            continue
        k = o.get("instances_of")
        if k and mesh_name in ("O42_" + k, "O42G_" + k):
            src = bpy.data.meshes.get(mesh_name)
            mid_z = (min(v.co.z for v in src.vertices) + max(v.co.z for v in src.vertices)) / 2 if src else 0.0
            for i, v in enumerate(o.data.vertices):
                p = o.matrix_world @ v.co
                sz = o.data.attributes["scl"].data[i].vector.z
                d = (Vector((p.x, p.y, p.z + mid_z * sz)) - at).length
                if best is None or d < best[0]:
                    best = (d, o.name, i)
        elif not k and o.data.name == mesh_name:
            d = ((o.matrix_world @ (sum((Vector(c) for c in o.bound_box), Vector()) / 8)) - at).length
            if best is None or d < best[0]:
                best = (d, o.name, None)
    if best is None or best[0] > reach:
        return False
    if best[2] is None:
        bpy.data.objects.remove(OB[best[1]])
    else:
        _drop_points(OB[best[1]], {best[2]})
    # its support posts (outpost42_props_fix.py) go with it
    for o in [o for o in OB if o.name.startswith("O42Fix_BillboardPosts_")]:
        c = o.matrix_world @ (sum((Vector(x) for x in o.bound_box), Vector()) / 8)
        if (c.xy - at.xy).length < 3.0 and c.z < at.z + 1.0:
            bpy.data.objects.remove(o)
    log("audit", "%s at (%.1f, %.1f, %.1f) removed" % (mesh_name, at.x, at.y, at.z))
    return True


def auditfix():
    import hashlib, json
    raw = open(SPOTS, "rb").read()
    sig = hashlib.md5(raw).hexdigest()
    if SC.get("o42_placement_report") == sig:
        log("audit", "this report was applied already: re-run the audit first")
        return
    spots = json.loads(raw.decode("utf-8"))
    stats = Counter()
    done = set()
    banner_done = set()
    dead = {}
    for f in spots:
        if not f.get("fail") or f["type"] not in ("SIGN_IN_WALL", "SIGN_OVERLAP"):
            continue
        what = f["what"]
        if f["type"] == "SIGN_IN_WALL" and "dir" in f:
            name = what.split(" [")[0]
            if "#" not in name:
                if any(b in name for b in UNCLASH_BB + ("Prop_Sign",)) and _drop_placement(name, _bl(f["at"])):
                    stats["pack billboard removed (in a wall)"] += 1
                else:
                    stats["left (a placed prop)"] += 1
                continue
            obn = name.split("#")[0]
            hit = _find_island(obn, _bl(f["at"]))
            if hit is None:
                stats["left (not found)"] += 1
                continue
            o, fidx, _pts = hit
            cl = _cluster_of(o, fidx)
            key = tuple(sorted((x.name, min(fi)) for x, fi in cl))
            if key in done:
                continue
            done.add(key)
            pts = [x.matrix_world @ x.data.vertices[v].co for x, fi in cl for i in fi for v in x.data.polygons[i].vertices]
            c = sum(pts, Vector()) / len(pts)
            d = _bl(f["dir"]).normalized()
            if any(b in name for b in BANNERS):
                # a gateway banner: its plate spans the opening (allowlisted); its letters narrowed about the middle
                done.discard(key)
                if name.split("#")[0].split("_NoCol")[0].endswith("_Plate"):
                    stats["left (banner plate, allowlisted)"] += 1
                    continue
                base = SIGN_PART.match(obn).group(1) if SIGN_PART.match(obn) else obn
                if base in banner_done:
                    continue
                banner_done.add(base)
                vmax = max(float(g["value"]) for g in spots if g.get("fail") and g["type"] == "SIGN_IN_WALL"
                           and g["what"].startswith(base + "_") and "_Plate" not in g["what"].split(" [")[0])
                let = [(x, fi) for x, fi in cl if not x.name.split("_NoCol")[0].endswith("_Plate")]
                lp = [x.matrix_world @ x.data.vertices[v].co for x, fi in let for i in fi for v in x.data.polygons[i].vertices]
                dd = Vector((d.x, d.y, 0.0)).normalized() if abs(d.z) < 0.7 else d
                hl = max(abs((p - c).dot(dd)) for p in lp)
                k = (hl - vmax - 0.1) / hl
                if k < BANNER_MIN_SCALE:
                    stats["left (banner letters, no room)"] += 1
                    log("audit", "left banner %s: letters would need x%.2f" % (name, k))
                    continue
                fn = _move_fn([(dd, 0.0, k)], c)
                for x, fi in let:
                    _xform_verts(x, sorted({vv for i in fi for vv in x.data.polygons[i].vertices}), fn)
                log("audit", "banner %s: letters x%.2f" % (name, k))
                stats["banner letters narrowed"] += 1
                continue
            h = max(abs((p - c).dot(d)) for p in pts)
            v, room = float(f["value"]), float(f.get("room", 0.0))
            lo_t, hi_t = -h - room + 0.05, h - v - 0.05      # (the free span along d, in the sign's own frame)
            named = len(cl) > 1 or SIGN_PART.match(o.name)
            if hi_t - lo_t >= 2 * h:
                moves = [(d, -(v + 0.05), 1.0)]
            else:
                k = (hi_t - lo_t) / (2 * h)
                if k < (SIGN_MIN_SCALE if named else 0.5):
                    if named:
                        stats["left (named sign, no room)"] += 1
                        log("audit", "left %s at (%.1f, %.1f, %.1f): %.2f m in, %.2f m room" % (name, c.x, c.y, c.z, v, room))
                    else:
                        dead.setdefault(o.name, []).extend(fidx)
                        stats["removed (no room)"] += 1
                    continue
                moves = [(d, (lo_t + hi_t) / 2, k)]
            if named and abs(moves[0][1]) > SIGN_MAX_SLIDE:
                stats["left (named sign, too far)"] += 1
                log("audit", "left %s at (%.1f, %.1f, %.1f): would slide %.2f m" % (name, c.x, c.y, c.z, moves[0][1]))
                continue
            fn = _move_fn(moves, c)
            for x, fi in cl:
                _xform_verts(x, sorted({vv for i in fi for vv in x.data.polygons[i].vertices}), fn)
            stats["slid" if moves[0][2] > 0.999 else "shrunk"] += 1
        elif f["type"] == "SIGN_OVERLAP" and "ca" in f:
            a_name = what.split(" [")[0]
            b_name = what.split(" through ")[-1].split(" overlaps ")[-1]
            sides = []
            for nm, at, area in ((a_name, f["ca"], f["areas"][0]), (b_name, f["cb"], f["areas"][1])):
                filler = "#" in nm and any(k in nm for k in FIT_OBJ) and not SIGN_PART.match(nm.split("#")[0])
                sides.append((filler, area, nm, at))
            fills = [x for x in sides if x[0]]
            bb = [x for x in sides if any(b in x[2] for b in UNCLASH_BB) and "#" not in x[2]]
            if not fills and bb:
                # a named sign and a pack billboard over each other: the billboard goes (of two billboards, the second)
                if _drop_placement(bb[-1][2], _bl(bb[-1][3])):
                    stats["pack billboard removed (over a named sign)"] += 1
                    continue
            if not fills and all(SIGN_PART.match(x[2].split("#")[0]) for x in sides):
                # two named signs: the letters reaching over the other's sign narrowed (x0.85 a round, about their middle)
                txt = [x for x in sides if not x[2].split("#")[0].split("_NoCol")[0].endswith("_Plate")]
                tside = txt[-1] if txt else sides[-1]
                hit = _find_island(tside[2].split("#")[0], _bl(tside[3]))
                if hit is not None:
                    cl = _cluster_of(hit[0], hit[1])
                    allp = [x.matrix_world @ x.data.vertices[v].co for x, fi in cl for i in fi for v in x.data.polygons[i].vertices]
                    cc = sum(allp, Vector()) / len(allp)
                    big = max(((x, i) for x, fi in cl for i in fi), key=lambda t: t[0].data.polygons[t[1]].area)
                    nn = big[0].matrix_world.to_3x3() @ big[0].data.polygons[big[1]].normal
                    u = Vector((-nn.y, nn.x, 0.0)).normalized()
                    let = [(x, fi) for x, fi in cl if not x.name.split("_NoCol")[0].endswith("_Plate")]
                    fn = _move_fn([(u, 0.0, 0.85)], cc)
                    for x, fi in let:
                        _xform_verts(x, sorted({vv for i in fi for vv in x.data.polygons[i].vertices}), fn)
                    log("audit", "overlap: %s letters x0.85" % tside[2])
                    stats["named sign letters narrowed (overlap)"] += 1
                    continue
            if not fills:
                stats["left (two named signs / props)"] += 1
                log("audit", "left overlap: %s" % what)
                continue
            lose = min(fills, key=lambda x: x[1])
            hit = _find_island(lose[2].split("#")[0], _bl(lose[3]))
            if hit is None:
                stats["left (not found)"] += 1
                continue
            dead.setdefault(hit[0].name, []).extend(hit[1])
            stats["filler removed (overlap)"] += 1
    for nm, idx in dead.items():
        delete_faces(OB[nm], sorted(set(idx)))
    voidpatch(spots)
    if not DRY:
        SC["o42_placement_report"] = sig
    log("audit", ", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do")


## VOID_VIEW the audit still fails (a gap a removed sign used to cover): each escaping ray from that spot
## (city_void_rays.json, the audit's --voids dump) gets a dark panel facing the eye where the rays round it meet the
## building (their middle distance), sized to the ring that first meets something. Report-driven, with auditfix.
def voidpatch(spots):
    import json
    from mathutils import Matrix, Quaternion
    rays = json.load(open(os.path.join(os.path.dirname(SPOTS), "city_void_rays.json"), encoding="utf-8"))
    dg = bpy.context.evaluated_depsgraph_get()
    parts = {}
    n = 0
    for f in spots:
        if f["type"] != "VOID_VIEW" or not f.get("fail"):
            continue
        at = f["at"]
        for r in rays:
            if abs(r[0] - at[0]) > 1.5 or abs(r[2] - at[2]) > 1.5:
                continue
            eye = _bl(r[0:3])
            d = _bl(r[3:6]).normalized()
            t1 = d.orthogonal().normalized()
            t2 = d.cross(t1).normalized()
            for ang in (2, 4, 7, 11, 16):
                hits = []
                for k in range(12):
                    ax = (t1 * math.cos(k * math.pi / 6) + t2 * math.sin(k * math.pi / 6)).normalized()
                    q = Quaternion(ax, math.radians(ang)) @ d
                    start, gone = eye.copy(), 0.0
                    for _ in range(8):                  # (past what the game doesn't have: the render-only set)
                        ok, loc, _n, _i, ob, _m = SC.ray_cast(dg, start, q, distance=400.0 - gone)
                        if not ok:
                            break
                        ob = ob.original if hasattr(ob, "original") else ob
                        gone += (loc - start).length + 0.01
                        start = eye + q * gone
                        if any(c.name.startswith("O42_RenderOnly") for c in ob.users_collection):
                            continue
                        hits.append((gone, ob))
                        break
                if len(hits) >= 9:
                    break
            else:
                continue
            hits.sort(key=lambda h: h[0])
            dist, owner = hits[len(hits) // 2]
            dist += 0.3
            size = max(1.5, 2.4 * dist * math.tan(math.radians(ang)))
            c = eye + d * dist
            coll = owner.users_collection[0] if owner.users_collection else SC.collection
            p = parts.setdefault(coll.name, Part("O42Fix_VoidPatch_%s" % coll.name))
            mtx = Matrix.Translation(c) @ d.to_track_quat("X", "Z").to_matrix().to_4x4() @ \
                Matrix.Diagonal((0.05, size, size, 1.0))
            p._op(bmesh.ops.create_cube, "HullDark", size=1.0, matrix=mtx)
            n += 1
            log("audit", "void patch %.1f m over the gap from (%.1f, %.1f, %.1f), %.1f m wide, in %s" % (dist, eye.x, eye.y,
                eye.z, size, coll.name))
    for cname, p in parts.items():
        nm = p.name + "_NoCol"
        k = 2
        while OB.get(nm):                               # (earlier rounds' patches stay)
            p.name = "O42Fix_VoidPatch_%s_%d" % (cname, k)
            nm = p.name + "_NoCol"
            k += 1
        p.finish(bpy.data.collections.get(cname) or SC.collection, nocol=True)
    log("audit", "%d void patches" % n)


def fit():
    stats = Counter()
    mounts = [o for o in OB if o.type == "MESH" and o.name.startswith("O42Fix_BladeMounts_")]
    mount_isl = {m.name: islands(m) for m in mounts}
    for ob in [o for o in OB if o.type == "MESH" and any(k in o.name for k in FIT_OBJ) and o.data.materials and
               FIT_MATS & {m.name for m in o.data.materials}]:
        me, mw = ob.data, ob.matrix_world
        rot = mw.to_3x3()
        dead = []
        done = []                                    # (lo, hi): double-sided twins fixed once
        for fidx, lo, hi, mats in islands(ob):
            if not (mats & FIT_MATS):
                continue
            big = max(fidx, key=lambda i: me.polygons[i].area)
            n = (rot @ me.polygons[big].normal).normalized()
            if abs(n.z) > 0.7:
                continue                             # (lying flat: a floor decal, a table top)
            n.z = 0.0
            n.normalize()
            u = n.cross(Vector((0, 0, 1))).normalized()
            w = Vector((0, 0, 1))
            vids = sorted({v for i in fidx for v in me.polygons[i].vertices})
            pts = [mw @ me.vertices[v].co for v in vids]
            c = sum(pts, Vector()) / len(pts)
            hu = max(abs((p - c).dot(u)) for p in pts)
            hw = max(abs((p - c).dot(w)) for p in pts)
            if max(hu, hw) < 0.12 or min(hu, hw) < 0.06:
                continue
            if any((lo - a).length < 0.1 and (hi - b).length < 0.1 for a, b in done):
                twin = True
            else:
                twin = False
            # its front: the side away from the wall it hangs on
            fb = _wall_ray(c, n, 0.5)
            bb = _wall_ray(c, -n, 0.5)
            front = -n if (fb and not bb) else n
            for off in (0.04, 0.1, 0.2, 0.35, 0.5):    # (in open air: looking back at its wall it sees the wall's face,
                face = c + front * off                  # not the inside of a back face)
                r = _wall_ray(face, -front, off + 0.6, FIT_SKIP)
                if not (r and r[1].dot(-front) > 0):
                    break
            else:
                continue
            moves = []                               # (axis, shift, scale)
            dbg = os.environ.get("FITDBG") and (c.xy - Vector(map(float, os.environ["FITDBG"].split(",")))).length < 0.5
            for a, h in ((u, hu), (w, hw)):
                tp, tn = _fit_axis(face, a, h)
                if dbg:
                    for sgn in (1, -1):
                        r = _wall_ray_dbg(face, a * sgn, h + 2.0)
                        log("fitdbg", "%s n=%s a=%s h=%.2f hit=%s" % (ob.name, tuple(round(x, 2) for x in front), tuple(round(x, 2) for x in a * sgn), h, r))
                cut = max(h - tp, h - tn)
                if cut <= FIT_MIN:
                    continue
                if tp + tn >= 2 * h + 0.1:           # (room: slide clear)
                    shift = -(h - tp + 0.05) if h > tp else (h - tn + 0.05)
                    moves.append((a, shift, 1.0))
                else:                                # (no room: shrink to the free span, centred in it)
                    k = (tp + tn - 0.1) / (2 * h)
                    moves.append((a, (tp - tn) / 2, k))
            if not moves:
                continue
            if any(k < 0.5 for (_a, _s, k) in moves):
                dead.extend(fidx)
                stats["removed (no room)"] += 1
                log("fit", "removed %s %s at (%.1f, %.1f, %.1f) %.1f x %.1f m: no room" % (ob.name, sorted(mats)[0], c.x, c.y,
                    c.z, 2 * hu, 2 * hw))
                continue
            for a, shift, k in moves:
                if abs(shift) > 0.6 or k < 0.8:
                    log("fit", "%s %s at (%.1f, %.1f, %.1f): %s %.2f m, scale %.2f" % (ob.name, sorted(mats)[0], c.x, c.y,
                        c.z, "up" if a.z else "along", shift, k))

            def fn(p, moves=moves, c=c):
                q = p.copy()
                for a, shift, k in moves:
                    t = (p - c).dot(a)
                    q += a * (shift + t * k - t)
                return q

            _xform_verts(ob, vids, fn)
            if not twin:
                done.append((lo, hi))
                stats["shrunk" if any(k < 0.999 for (_a, _s, k) in moves) else "slid"] += 1
            # its bracket
            if mats & BLADE_MATS and not twin:
                for m in mounts:
                    for mf, mlo, mhi, _mm in mount_isl[m.name]:
                        if _boxes_meet(lo, hi, mlo, mhi, 0.12):
                            mv = sorted({v for i in mf for v in m.data.polygons[i].vertices})
                            _xform_verts(m, mv, fn)
        delete_faces(ob, dead)
    log("fit", ", ".join("%s %d" % kv for kv in sorted(stats.items())) or "nothing to do")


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


## (name, fn, the version that added it): a checkout at an older version runs only the newer sections
SECTIONS = [("gambit", gambit, 1), ("fronts", stairfronts, 1), ("blades", blades, 1), ("furn", furniture, 1),
            ("fit", fit, 2), ("fit3", fit, 3), ("signs", fit_signs, 3), ("unclash", unclash, 3), ("clear", clearfront, 4),
            ("auditfix", auditfix, None)]          # (report-driven: only with --only auditfix)


def main():
    have = SC.get("o42_placement", 0)
    if have >= VERSION and not ONLY:
        log("all", "already at version %d (scene flag): nothing to do" % VERSION)
        return
    for name, fn, ver in SECTIONS:
        if (ONLY and name not in ONLY) or (not ONLY and (ver is None or ver <= have)):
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
