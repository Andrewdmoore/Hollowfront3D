## Outpost-42's compact polish (docs/OUTPOST42.md "Compact polish"): ONE-TIME, after outpost42_compact.py, on the
## hand-edited assets/models/zones/outpost42.blend (refuses a second run: scene["o42_polish"]).
##   facades   the lit window facades were squeezed sideways by the warp (their UVs kept the old wall's length): each
##             facade quad's u span re-made from its wall's real length, a bay every BAY_PER_STOREY x its storey height
##   stairs    every flight the warp made too steep (the spokes' gallery stairs, the tram platforms', the Underdecks'
##             public stairwell, the two secret ladders, the Docks' catwalk stairs and the control booths' -- those were
##             steep even before -- and the ceremony stage's): its steps found where the warp put them and removed, a new
##             flight laid ending at the same landing, RISE m a step and TREAD deep (~34 degrees: the player's step-up
##             and the navmesh both take it), as wide as the warp left the old one, handrails both sides
##   guard     NPC_Guard_Residential_1, inside a squeezed building, out to the street in front of it (SPOT)
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_polish.py [-- --dry]
import bpy, bmesh, math, os, sys
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())
_src = open(os.path.join(HERE, "outpost42_compact.py"), encoding="utf-8").read()
exec(_src[_src.index("CON = 0.8"):_src.index("def Wv(v):")])          # (the compact pass's warp: W, f)
if bpy.context.scene.get("o42_shrink"):
    # (the shrink pass has run: the old layout's points go through the compact warp, then the shrink map S)
    exec(open(os.path.join(HERE, "o42_shrink_map.py"), encoding="utf-8").read())
    _W_compact = W

    def W(x, y):
        return S(*_W_compact(x, y))

    def W_plain(x, y):
        """W without the doorways' stretches (S2): a flight's width from the squeeze alone."""
        return S2(*_W_compact(x, y))
else:
    W_plain = W

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRY = "--dry" in ARGS
SC = bpy.context.scene
RISE = 0.30
TREAD = 0.45
BAY_PER_STOREY = 12.0 / 14.4
## the Residential guard's new spot (Blender x, y; tools/bake_o42_nav.gd found it reachable)
GUARD = "NPC_Guard_Residential_1"


# ------------------------------------------------------------------ facades
def facades():
    n = 0
    for o in bpy.data.objects:
        if o.type != "MESH" or not o.data.materials or not any(m and m.name.startswith("O42_Facade") for m in o.data.materials):
            continue
        me = o.data
        bm = bmesh.new()
        bm.from_mesh(me)
        uvl = bm.loops.layers.uv.active
        if uvl is None:
            bm.free()
            continue
        for fc in bm.faces:
            m = me.materials[fc.material_index] if fc.material_index < len(me.materials) else None
            if not m or not m.name.startswith("O42_Facade") or len(fc.loops) != 4:
                continue
            us = [l[uvl].uv.x for l in fc.loops]
            vs = [l[uvl].uv.y for l in fc.loops]
            u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
            zs = [l.vert.co.z for l in fc.loops]
            h = max(zs) - min(zs)
            if v1 - v0 < 1e-4 or u1 - u0 < 1e-4 or h < 0.5:
                continue
            storey = h / (v1 - v0)
            bay = storey * BAY_PER_STOREY
            lo = [l for l in fc.loops if abs(l[uvl].uv.x - u0) < 1e-4]
            hi = [l for l in fc.loops if abs(l[uvl].uv.x - u0) >= 1e-4]
            if not lo or not hi:
                continue
            a = lo[0].vert.co
            b = hi[0].vert.co
            L = math.hypot(b.x - a.x, b.y - a.y)
            for l in hi:
                l[uvl].uv.x = u0 + L / bay
            n += 1
        bm.to_mesh(me)
        bm.free()
    print("[o42_polish] facades re-mapped: %d quads" % n)


# ------------------------------------------------------------------ stairs
def sp(k, along, perp, z=0.0):
    a = math.radians({"N": 90.0, "E": 0.0, "S": 270.0, "W": 180.0}[k])
    ax = Vector((math.cos(a), math.sin(a), 0))
    return ax * along + Vector((-ax.y, ax.x, 0)) * perp + Vector((0, 0, z))


def flights():
    """Every flight the compact pass left too steep: (name, start (old), direction (old), width, rise, run, steps,
    handrails, district)."""
    out = []
    for k in ("N", "E", "S", "W"):
        a = math.radians({"N": 90.0, "E": 0.0, "S": 270.0, "W": 180.0}[k])
        ax = Vector((math.cos(a), math.sin(a), 0))
        for side in (1, -1):
            out.append(("Spoke_%s_%d" % (k, side), sp(k, 265.0, side * 16.5), -ax, 6.0, 9.0, 18.0, 24, True, "Boulevards"))
    for n, a in enumerate((90.0, 45.0, 0.0, 315.0, 270.0, 225.0, 180.0, 135.0), 1):
        b = math.radians(a + 8.0)
        foot = Vector((312.0 * math.cos(b), 312.0 * math.sin(b), 0.0))
        out.append(("Tram_%d" % n, foot, Vector((math.sin(b), -math.cos(b), 0.0)), 4.0, 10.8, 21.0, 36, True, "RingPromenade"))
    out.append(("Underdecks_Public", sp("S", 128.5, -16.5, -12.0), -Vector((0.0, -1.0, 0.0)), 5.6, 12.0, 20.0, 40, True, "Underdecks"))
    out.append(("Underdecks_Secret1", Vector((119.0, -369.0, -12.0)), Vector((0, 1, 0)), 4.0, 12.0, 17.0, 36, False, "Underdecks"))
    out.append(("Underdecks_Secret4", Vector((-348.0, 45.0, -12.0)), Vector((0, 1, 0)), 4.0, 12.0, 17.0, 36, False, "Underdecks"))
    for s in (-1, 1):
        out.append(("Docks_Catwalk_%d" % s, Vector((s * 114.0, 416.0, 0.0)), Vector((0, -1, 0)), 3.0, 10.0, 22.0, 30, True, "ArrivalDocks"))
    for x in (-70.0, 70.0):
        s = 1 if x > 0 else -1
        out.append(("Docks_Booth_%d" % s, Vector((x - 12.0 * s, 374.2, 10.0)), Vector((s, 0, 0)), 2.4, 5.0, 4.0, 12, True, "ArrivalDocks"))
    out.append(("Docks_Stage", Vector((85.0, 413.0, 0.0)), Vector((0, -1, 0)), 16.0, 1.6, 3.6, 5, False, "ArrivalDocks"))
    return out


def _islands(bm):
    seen, out = set(), []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            fc = stack.pop()
            isl.append(fc)
            for e in fc.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        out.append(isl)
    return out


def remove_old(spec, objs):
    """The old flight's steps and handrails where the warp put them: islands whose middle sits at a step's (or a
    handrail's) warped middle."""
    name, start, d, width, rise, run, n, rails, _ = spec
    d = d.normalized()
    pp = Vector((-d.y, d.x, 0))
    targets = []
    for i in range(n):
        h = rise * (i + 1) / n
        c = start + d * (run * (i + 0.5) / n)
        x, y = W(c.x, c.y)
        targets.append((x, y, start.z + h / 2, h))
    if rails:
        for s in (-1, 1):
            c = start + pp * s * (width / 2 + 0.15) + d * run / 2
            x, y = W(c.x, c.y)
            targets.append((x, y, start.z + 1.0 + rise / 2, rise))
    xs = [t[0] for t in targets]
    ys = [t[1] for t in targets]
    box = (min(xs) - 6, min(ys) - 6, max(xs) + 6, max(ys) + 6)
    gone = 0
    owner = None
    for o in objs:
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        if max(v.x for v in bb) < box[0] or min(v.x for v in bb) > box[2] or max(v.y for v in bb) < box[1] or min(v.y for v in bb) > box[3]:
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        kill = []
        for isl in _islands(bm):
            vs = {v for fc in isl for v in fc.verts}
            cx = (max(v.co.x for v in vs) + min(v.co.x for v in vs)) / 2
            cy = (max(v.co.y for v in vs) + min(v.co.y for v in vs)) / 2
            z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
            for (tx, ty, tz, th) in targets:
                if math.hypot(cx - tx, cy - ty) < 1.3 and abs((z0 + z1) / 2 - tz) < 0.45 and abs((z1 - z0) - th) < max(0.4, th * 0.2):
                    kill += isl
                    break
        if kill:
            bmesh.ops.delete(bm, geom=list(set(kill)), context="FACES")
            bm.to_mesh(o.data)
            o.data.update()
            gone += 1
            owner = owner or o
        bm.free()
    return gone, owner


def W3(x, y):
    a, b = W(x, y)
    return Vector((a, b, 0.0))


def build_new(spec, coll):
    """A new flight ending at the old one's landing: RISE a step, TREAD deep, as wide as the warp left the old one."""
    name, start, d, width, rise, run, n_old, rails, _ = spec
    d = d.normalized()
    top_old = start + d * run
    t = W3(top_old.x, top_old.y)
    f0 = W3(start.x, start.y)
    nd = (t - f0).normalized() if (t - f0).length > 0.01 else W3(start.x + d.x, start.y + d.y) - f0
    nd.normalize()
    pp_old = Vector((-d.y, d.x, 0))
    side = W3(start.x + pp_old.x, start.y + pp_old.y) - f0
    w = max(1.6, min(width, width * side.length))
    n = max(2, int(math.ceil(rise / RISE)))
    R = n * TREAD
    foot = t - nd * R
    p = Part("O42Fix_Stairs_" + name)
    yaw = math.atan2(nd.y, nd.x)
    z0 = start.z
    for i in range(n):
        h = rise * (i + 1) / n
        c = foot + nd * (TREAD * (i + 0.5))
        p.box((c.x, c.y, z0 + h / 2), (TREAD, w, h), "Floor" if z0 >= -1 else "Grate", yaw=yaw)
    if rails:
        pp = Vector((-nd.y, nd.x, 0))
        for s in (-1, 1):
            a = foot + pp * s * (w / 2 + 0.12) + Vector((0, 0, z0 + 1.0))
            b = a + nd * R + Vector((0, 0, rise))
            p.beam(a, b, 0.08, "Bronze")
    ob = p.finish(coll)
    return ob, R, w


def stairs():
    objs = [o for o in bpy.data.collections["Outpost42_City"].all_objects
            if o.type == "MESH" and not o.data.name.startswith(("O42_", "O42G_")) and not o.modifiers and o.parent is None]
    for spec in flights():
        gone, owner = remove_old(spec, objs)
        coll = owner.users_collection[0] if owner else bpy.data.collections[spec[8] + "_Arch"]
        ob, R, w = build_new(spec, coll)
        print("[o42_polish] stairs %-20s old steps removed from %d object(s); new flight %.1f m long, %.1f m wide, %d steps -> %s" % (
            spec[0], gone, R, w, int(math.ceil(spec[4] / RISE)), coll.name))


# ------------------------------------------------------------------ the guard
def guard():
    import json
    routes = json.load(open(os.path.join(REPO_ROOT, "assets", "models", "zones", "outpost42", "city", "routes.json"), encoding="utf-8"))
    spot = routes.get("npc_spots", {}).get(GUARD)
    o = bpy.data.objects.get(GUARD)
    if spot and o:
        o.location = (spot[0], -spot[2], max(0.0, spot[1] - 0.4))
        o.rotation_euler = (0, 0, float(spot[3]))         # (Godot yaw about +Y = Blender yaw about +Z)
        print("[o42_polish] %s moved out to the street: %s" % (GUARD, tuple(round(v, 1) for v in o.location)))


REPO_ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


# ------------------------------------------------------------------ stage 2: the booths' doors, the guard's street
def booth_doors(objs):
    """Each Docks control booth's side wall where its stair arrives: removed (a doorway onto the stair's landing)."""
    for x in (-70.0, 70.0):
        s = 1 if x > 0 else -1
        tx, ty = W(x - 7.8 * s, 376.5)
        for o in objs:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            kill = []
            for isl in _islands(bm):
                vs = {v for fc in isl for v in fc.verts}
                cx = (max(v.co.x for v in vs) + min(v.co.x for v in vs)) / 2
                cy = (max(v.co.y for v in vs) + min(v.co.y for v in vs)) / 2
                z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
                if math.hypot(cx - tx, cy - ty) < 1.2 and abs(z0 - 15.2) < 0.4 and abs(z1 - 20.2) < 0.4:
                    kill += isl
            if kill:
                bmesh.ops.delete(bm, geom=list(set(kill)), context="FACES")
                bm.to_mesh(o.data)
                o.data.update()
                print("[o42_polish] booth %d: its side wall opened (%s)" % (s, o.name))
            bm.free()


## NPC_Guard_Residential_1's street spot (Blender x, y): the nearest the arrival can walk to (stage 1 put it 11.6 m
## over the Underdecks inside a squeezed block).
GUARD_STREET = (-87.4, -105.1)


def stage2():
    objs = [o for o in bpy.data.collections["ArrivalDocks_Arch"].all_objects if o.type == "MESH" and o.parent is None]
    booth_doors(objs)
    o = bpy.data.objects.get(GUARD)
    if o:
        o.location = (GUARD_STREET[0], GUARD_STREET[1], 0.0)
        print("[o42_polish] %s on the street at %s" % (GUARD, GUARD_STREET))
    SC["o42_polish2"] = True


# ------------------------------------------------------------------ stage 3: the control booths rebuilt
BOOTH = (7.5, 6.0, 5.0)          # width (x), depth (y, north from the hangar's south wall), height
DOOR = (1.6, 4.0)                # the door in the side wall, from .. to (m from the back): wide enough for the navmesh
BOOTHS_VERSION = 3               # (bump it to rebuild the booths: v1 had a 0.2 m door, v2 a 1.6 m one -- too narrow)


def booths():
    """The Docks' two control booths (squeezed to 2.7 m deep with their desk inside: nobody fitted) rebuilt over the
    same spot at BOOTH size -- floor, roof, back and side walls, a glass front, a desk -- a door in the side facing the
    hangar's middle and a stair (RISE / TREAD) straight up to it from the hangar floor, clear of the catwalk; the
    controllers' markers inside."""
    arch = [o for o in bpy.data.collections["ArrivalDocks_Arch"].all_objects if o.type == "MESH" and o.parent is None]
    wall_y = W(70.0, 372.0)[1]
    for x in (-70.0, 70.0):
        s = 1 if x > 0 else -1
        cx = W(x, 376.0)[0]
        x0, x1 = cx - BOOTH[0] / 2, cx + BOOTH[0] / 2
        y0, y1 = wall_y + 0.6, wall_y + 0.6 + BOOTH[1]
        # the squeezed booth's own pieces (floor, roof, walls, glass, desk, strip) out
        for o in arch:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            kill = []
            for isl in _islands(bm):
                vs = {v for fc in isl for v in fc.verts}
                mx = (max(v.co.x for v in vs) + min(v.co.x for v in vs)) / 2
                my = (max(v.co.y for v in vs) + min(v.co.y for v in vs)) / 2
                z0, z1 = min(v.co.z for v in vs), max(v.co.z for v in vs)
                if x0 - 1.0 < mx < x1 + 1.0 and wall_y - 0.2 < my < wall_y + 3.6 and z0 > 14.5 and z1 < 21.0:
                    kill += isl
            if kill:
                bmesh.ops.delete(bm, geom=list(set(kill)), context="FACES")
                bm.to_mesh(o.data)
                o.data.update()
            bm.free()
        p = Part("O42Fix_Booth_%d" % s)
        g = Part("O42Fix_Booth_%d_Glass" % s)
        L = Part("O42Fix_Booth_%d_Lit" % s)
        cy = (y0 + y1) / 2
        p.box((cx, cy, 15.0), (BOOTH[0], BOOTH[1], 0.4), "HullDark")                       # floor (top 15.2)
        p.box((cx, cy, 15.2 + BOOTH[2] + 0.2), (BOOTH[0], BOOTH[1], 0.4), "HullDark")     # roof
        p.box((cx, y0 + 0.15, 17.7), (BOOTH[0], 0.3, BOOTH[2]), "HullMid")                 # back (the hangar wall side)
        door = cx - s * BOOTH[0] / 2                                                        # (the side facing the middle)
        p.box((cx + s * BOOTH[0] / 2, cy, 17.7), (0.3, BOOTH[1], BOOTH[2]), "HullMid")
        d0, d1 = y0 + DOOR[0], y0 + DOOR[1]                                                 # the door side: a wall each side
        p.box((door, (y0 + d0) / 2, 17.7), (0.3, d0 - y0, BOOTH[2]), "HullMid")             # of the door
        p.box((door, (d1 + y1) / 2, 17.7), (0.3, y1 - d1, BOOTH[2]), "HullMid")
        p.box((door, (d0 + d1) / 2, 19.6), (0.3, d1 - d0, 1.2), "HullMid")                  # (the lintel)
        g.box((cx, y1 - 0.1, 17.7), (BOOTH[0], 0.1, BOOTH[2]), "Glass")
        p.box((cx, y1 - 0.9, 15.9), (BOOTH[0] - 1.0, 0.9, 1.4), "HullDark")                 # the desk under the glass
        L.box((cx, y1 - 0.05, 15.35), (BOOTH[0], 0.1, 0.12), "Strip_Cyan")
        for sy in (y0 + 0.4, y1 - 0.4):                                                     # legs down to the floor
            for sx in (x0 + 0.3, x1 - 0.3):
                p.box((sx, sy, 7.4), (0.4, 0.4, 14.8), "HullDark")
        # the stair: up the hangar floor along the wall to the door
        rise = 15.2
        n = int(math.ceil(rise / RISE))
        R = n * TREAD
        sy = y0 + (DOOR[0] + DOOR[1]) / 2
        top_x = door - s * 0.15
        for i in range(n):
            h = rise * (i + 1) / n
            c = top_x - s * (R - TREAD * (i + 0.5))
            p.box((c, sy, h / 2), (TREAD, 1.6, h), "Grate")
        for side in (-1, 1):
            a = Vector((top_x - s * R, sy + side * 0.92, 1.0))
            b = Vector((top_x, sy + side * 0.92, 1.0 + rise))
            p.beam(a, b, 0.08, "Hazard")
        coll = bpy.data.collections["ArrivalDocks_Arch"]
        p.finish(coll)
        g.finish(coll, glass=True)
        L.finish(coll, nocol=True)
        m = bpy.data.objects.get("NPC_DockController_%d" % (1 if x < 0 else 2))
        if m:
            m.location = (cx + s * 1.0, cy - 0.6, 15.2)
            m.rotation_euler = (0, 0, 0)                     # (facing north: out through the glass)
        print("[o42_polish] booth %d rebuilt at x %.1f, y %.1f..%.1f; its stair %.1f m long from x %.1f" % (s, cx, y0, y1, R, top_x - s * R))
    SC["o42_polish3"] = True


def main():
    if SC.get("o42_polish3") and int(SC.get("o42_booths", 1)) < BOOTHS_VERSION:
        for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_Booth_")]:
            bpy.data.objects.remove(o, do_unlink=True)
        booths()
        SC["o42_booths"] = BOOTHS_VERSION
        if not DRY:
            bpy.ops.wm.save_mainfile()
            print("[o42_polish] saved")
        return
    if SC.get("o42_polish2") and not SC.get("o42_polish3"):
        booths()
        if not DRY:
            bpy.ops.wm.save_mainfile()
            print("[o42_polish] saved")
        return
    if SC.get("o42_polish") and not SC.get("o42_polish2"):
        stage2()
        if not DRY:
            bpy.ops.wm.save_mainfile()
            print("[o42_polish] saved")
        return
    if SC.get("o42_polish"):
        raise SystemExit("outpost42.blend is already polished (scene['o42_polish']): this pass runs once.")
    if not SC.get("o42_compact"):
        raise SystemExit("run outpost42_compact.py first")
    facades()
    stairs()
    guard()
    SC["o42_polish"] = True
    stage2()
    booths()
    SC["o42_booths"] = BOOTHS_VERSION
    if not DRY:
        bpy.ops.wm.save_mainfile()
        print("[o42_polish] saved")


main()
