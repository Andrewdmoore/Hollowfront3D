## Outpost-42: the station's ceiling carried over the last open strips (docs/OUTPOST42.md "World integrity"). Runs after
## outpost42_props_fix.py, from the audit's escaping view rays (tools/verify_world_integrity.gd city --voids ->
## assets/renders/outpost42/audit/city_void_rays.json).
## The districts' ceiling decks (outpost42_edges.py) stop at their lattices; between them and the Concourse's drum, and
## over the Ring Promenade's roof line, a player looking up saw open space -- the station had no roof there. Every view
## ray still escaping upward is followed to the ceiling height (LID); the CELL m square it crosses there, and its
## neighbours, get a tile of the districts' ceiling deck (O42Fix_Lid_<n>_Ceiling_Deck_NoCol: the game lights it
## like the other ceiling decks, O42Materials.dress). Never over the Concourse's dome (its glass shows space by design)
## or round the Kessler Spire (it rises through the roof line).
## The cells are kept (scene["o42_lid_cells"]): a ray a tile closed drops out of the next report, its tile stays.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_lid.py
import bpy, bmesh, json, math, os
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
RAYS = os.path.join(HERE, "..", "..", "assets", "renders", "outpost42", "audit", "city_void_rays.json")
SC = bpy.context.scene
LID = 31.8           # m: just over the existing ceiling decks (31.4)
CELL = 3.0
DOME_R = 46.5        # the Concourse's drum (44 m, walls up to 36.4 m) and its dome: left alone
SPIRE = (127.45, 0.0)   # Blender x, y of the Kessler Spire's axis
SPIRE_R = 26.0
MIN_UP = 0.15        # rays flatter than this aren't followed (they leave sideways, not through the roof)


def glaze(rays):
    """The escaping rays that go out level or down (through a crack, or an unglazed opening onto space): a cone of rays
    round each, ever wider, finds the rim; a narrow crack close by gets a dark plate, any opening (a viewport with no
    glass, onto the planet) a glass pane -- the view stays, the hole goes -- set across the ray at the rim (kept:
    scene["o42_glaze"])."""
    import mathutils
    dg = bpy.context.evaluated_depsgraph_get()
    panes = json.loads(SC.get("o42_glaze", "[]"))
    for r in rays:
        e = Vector((r[0], -r[2], r[1]))
        d = Vector((r[3], -r[5], r[4])).normalized()
        if d.z >= MIN_UP:
            continue
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 0.1:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(d).normalized()
        ts = []
        open_ang = 0.0
        for ang in (0.03, 0.06, 0.1, 0.16, 0.24, 0.35):    # (rings ever wider, till they meet the opening's rim)
            hits = []
            for k in range(16):
                a = 2 * math.pi * k / 16
                q = (d + (side * math.cos(a) + up * math.sin(a)) * math.tan(ang)).normalized()
                ok, loc, n, i, ob, m = SC.ray_cast(dg, e, q, distance=320.0)
                if ok and not ob.original.name.startswith("RO_"):
                    hits.append((loc - e).dot(d))
            ts += hits
            if len(hits) < 8:
                open_ang = ang                             # (most of this ring still escapes: the opening is wider)
            if len(ts) >= 12 and len(hits) >= 8:
                break
        if len(ts) < 8:
            continue
        ts.sort()
        t = ts[len(ts) // 2]
        c = e + d * t
        if any((Vector(p["c"]) - c).length < 0.3 for p in panes):
            continue
        size = max(1.0, 2.0 * t * math.tan(max(open_ang, 0.06) + 0.06) + 1.0)
        panes.append({"c": list(c), "n": list(d), "size": size, "glass": t > 3.0 or open_ang >= 0.1})
    for p in panes:                                   # (only a narrow crack gets a dark plate: an opening gets glass)
        p["glass"] = bool(p["glass"]) or p["size"] > 1.6
    SC["o42_glaze"] = json.dumps(panes)
    for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_Glaze_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    # each pane into the collection of what it closes (its district's chunk: none stretched over the city)
    dg = bpy.context.evaluated_depsgraph_get()
    for p in panes:
        c, n = Vector(p["c"]), Vector(p["n"])
        p["coll"] = ""
        best = None
        for d2 in (-n, n, Vector((0, 0, -1)), Vector((0, 0, 1)), n.cross(Vector((0, 0, 1))), -n.cross(Vector((0, 0, 1)))):
            if d2.length < 0.1:
                continue
            ok, loc, nn, i, ob, m = SC.ray_cast(dg, c, d2.normalized(), distance=6.0)
            if ok and not ob.original.name.startswith(("RO_", "O42Fix_Glaze_")) and ob.original.users_collection:
                dist = (loc - c).length
                if best is None or dist < best[0]:
                    best = (dist, ob.original.users_collection[0].name)
        p["coll"] = best[1] if best else "Underdecks_Arch"
    for kind, cname in sorted({(p["glass"], p["coll"]) for p in panes}):
        bm = bmesh.new()
        k = 0
        for p in panes:
            if p["glass"] != kind or p["coll"] != cname:
                continue
            c, n, s = Vector(p["c"]), Vector(p["n"]), p["size"]
            sd = n.cross(Vector((0, 0, 1)))
            sd = sd.normalized() if sd.length > 0.1 else Vector((1, 0, 0))
            u = sd.cross(n).normalized()
            vs = [bm.verts.new(c + (sd * a + u * b) * s / 2) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            bm.faces.new(vs)
            k += 1
        if not k:
            bm.free()
            continue
        nm = "O42Fix_Glaze_%s_%s_NoCol" % ("Glass" if kind else "Plate", cname)
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        bm.free()
        m = bpy.data.materials.get("O42_Glass" if kind else "O42_HullDark")
        if m:
            me.materials.append(m)
        ob = bpy.data.objects.new(nm, me)
        bpy.data.collections[cname].objects.link(ob)
        print("[o42_lid] %d %s over level / downward gaps (%s)" % (k, "glass panes" if kind else "dark plates", cname))


def main():
    rays = json.load(open(RAYS, encoding="utf-8"))
    cells = set(tuple(c) for c in json.loads(SC.get("o42_lid_cells", "[]")))
    old = float(SC.get("o42_lid_cell", 6.0))
    if old != CELL:                                       # (kept on a coarser grid: each cell into its finer ones)
        k = int(round(old / CELL))
        cells = {(i * k + a, j * k + b) for (i, j) in cells for a in range(k) for b in range(k)}
    SC["o42_lid_cell"] = CELL
    before = len(cells)
    for r in rays:
        e = Vector((r[0], -r[2], r[1]))
        d = Vector((r[3], -r[5], r[4]))
        if d.z < MIN_UP:
            continue
        p = e + d * ((LID - e.z) / d.z)
        i, j = math.floor(p.x / CELL), math.floor(p.y / CELL)
        for di in (-2, -1, 0, 1, 2):
            for dj in (-2, -1, 0, 1, 2):
                cx, cy = (i + di + 0.5) * CELL, (j + dj + 0.5) * CELL
                if math.hypot(cx, cy) < DOME_R or math.hypot(cx - SPIRE[0], cy - SPIRE[1]) < SPIRE_R:
                    continue
                cells.add((i + di, j + dj))
    SC["o42_lid_cells"] = json.dumps(sorted(cells))
    glaze(rays)
    # rebuilt from the kept cells, one object per district (the collection of the nearest ceiling, or the ring's)
    for o in [o for o in bpy.data.objects if o.name.startswith("O42Fix_Lid_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    ceilings = [o for o in bpy.data.objects if o.type == "MESH" and o.name.endswith("_Ceiling") and "_" in o.name]
    ring = bpy.data.objects.get("Ring_Shell")
    groups = {}
    for (i, j) in cells:
        cx, cy = (i + 0.5) * CELL, (j + 0.5) * CELL
        R = math.hypot(cx, cy)
        if ring is not None and R > 108.0:
            owner = ring
        else:
            owner = min(ceilings, key=lambda c: (c.matrix_world @ (sum((Vector(b) for b in c.bound_box), Vector()) / 8)
                                                   - Vector((cx, cy, LID))).length)
        groups.setdefault(owner.name, (owner, []))[1].append((i, j))
    for k, (owner, cs) in sorted(groups.items()):
        bm = bmesh.new()
        for (i, j) in cs:
            x0, y0 = i * CELL, j * CELL
            q = [bm.verts.new((x0, y0, LID)), bm.verts.new((x0, y0 + CELL, LID)),
                 bm.verts.new((x0 + CELL, y0 + CELL, LID)), bm.verts.new((x0 + CELL, y0, LID))]
            f = bm.faces.new(q)
            if f.normal.z > 0:
                f.normal_flip()                    # (facing down, at the people under it)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
        me = bpy.data.meshes.new("O42Fix_Lid_%s_Ceiling_Deck" % k)
        bm.to_mesh(me)
        bm.free()
        src = next((c for c in ceilings), None)
        if src and src.material_slots and src.material_slots[0].material:
            me.materials.append(src.material_slots[0].material)
        ob = bpy.data.objects.new("O42Fix_Lid_%s_Ceiling_Deck_NoCol" % k, me)
        owner.users_collection[0].objects.link(ob)
        print("[o42_lid] %s: %d tiles (%d m2) at %.1f m" % (k, len(cs), int(len(cs) * CELL * CELL), LID))
    print("[o42_lid] %d cells (%d new) from %d escaping rays" % (len(cells), len(cells) - before, len(rays)))
    bpy.ops.wm.save_mainfile()
    print("[o42_lid] saved")


main()
