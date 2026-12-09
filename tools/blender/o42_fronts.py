## Outpost-42's street fronts, found in the frozen .blend (the building pieces are merged meshes, so by shape):
##   door      a building's cheap door (outpost42_city_blocks Block.door): a thin HullMid panel, 1.8 x 2.8 (a shop's),
##             3.2 x 3.4 (a lobby's) or 4.4 x 4.2 (a hall's), standing on the street
##   glass     a shop's glass front (Glass, 3.4 m tall, at 0.3-3.7 m) with its lit "interior" (a ShopGlow screen) behind
##   spoke     a boulevard shopfront: its pack double door (Spoke_<k>_ShopDoor_*), the 11 m glass and glow behind
##   open      a walk-in shop (a *_Register at its counter: Block.building ground "open")
##   pack      a landmark's pack door (Academy_Medical_Door, Civic_*_Door, the Docks' garage doors)
##   neon      every street-level neon sign (Neon / NeonFlicker / NeonV quads under 9 m) with its word (neon.json)
## exec()'d by outpost42_qol.py (and runnable alone: blender -b <the .blend> --python o42_fronts.py -- <out.json>).
import bpy, bmesh, json, math, os, sys
from collections import defaultdict
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in dir() else os.path.join(os.getcwd(), "tools", "blender")
_NEONJ = json.load(open(os.path.join(_HERE, "..", "..", "assets", "models", "zones", "outpost42", "neon.json")))
DISTRICT_OF = {"CommerceRing": "Commerce", "ResidentialRing": "Residential", "CivicQuarter": "Civic", "AcademyWing": "Academy",
               "Boulevards": "Boulevards", "LeisureDeck": "Leisure", "GrandConcourse": "Concourse", "RingPromenade": "Ring",
               "ArrivalDocks": "Docks", "KesslerSpire": "Spire", "Underdecks": "Underdecks"}


def _district(ob):
    c = ob.users_collection[0].name if ob.users_collection else ""
    return c.rsplit("_", 1)[0] if "_" in c else c


def _components(me, wanted):
    """Loose parts of mesh `me` made only of faces whose material name is in `wanted`: [(material, [world-less verts])]."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    names = [m.name if m else "" for m in me.materials]
    seen = set()
    out = []
    for f in bm.faces:
        if f.index in seen or f.material_index >= len(names) or names[f.material_index] not in wanted:
            continue
        m = names[f.material_index]
        stack = [f]
        seen.add(f.index)
        vs = set()
        while stack:
            g = stack.pop()
            for v in g.verts:
                vs.add(v.index)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen and h.material_index == f.material_index:
                        seen.add(h.index)
                        stack.append(h)
        out.append((m, [bm.verts[i].co.copy() for i in vs]))
    bm.free()
    return out


def _flat_extent(vs):
    """(centre, along (unit, xy), width, thickness, z0, z1) of a thin upright box's verts."""
    zs = [v.z for v in vs]
    z0, z1 = min(zs), max(zs)
    bot = [v for v in vs if v.z < z0 + 0.05] or vs
    c = sum(vs, Vector()) / len(vs)
    best = None
    for a in bot:
        for b in bot:
            d = Vector((b.x - a.x, b.y - a.y, 0))
            if best is None or d.length > best.length:
                best = d
    along = best.normalized() if best and best.length > 1e-4 else Vector((1, 0, 0))
    n = Vector((-along.y, along.x, 0))
    ts = [(v - c).dot(n) for v in vs]
    ws = [(v - c).dot(along) for v in vs]
    return c, along, max(ws) - min(ws), max(ts) - min(ts), z0, z1


def _outward(c, n, depsgraph, scene, skip=()):
    """Which way of +-n is the street: the side a short ray finds open (the other runs into the building)."""
    best = None
    for s in (1, -1):
        d = n * s
        o = Vector((c.x, c.y, 1.4)) + d * 0.4
        hit, loc, _, _, ob, _ = scene.ray_cast(depsgraph, o, d, distance=3.0)
        free = 3.0 if not hit else (loc - o).length
        if best is None or free > best[0]:
            best = (free, d)
    return best[1]


def neon_signs():
    """Every neon quad under 9 m: {word, vertical, pos, normal, obj, face}."""
    out = []
    for ob in bpy.data.objects:
        if ob.type != "MESH" or "Neon" not in ob.name or not ob.visible_get() and ob.hide_viewport:
            continue
        me = ob.data
        names = [m.name if m else "" for m in me.materials]
        uvl = me.uv_layers.active
        if uvl is None:
            continue
        mw = ob.matrix_world
        for p in me.polygons:
            mn = names[p.material_index] if p.material_index < len(names) else ""
            if mn not in ("O42_Neon", "O42_NeonFlicker", "O42_NeonV", "O42_NeonFlickerV"):
                continue
            c = mw @ p.center
            if c.z > 9.5 or c.z < -14.0:
                continue
            vert = mn.endswith("V")
            t = _NEONJ["v" if vert else "h"]
            us = [uvl.data[li].uv for li in p.loop_indices]
            u = sum(x.x for x in us) / len(us)
            v = sum(x.y for x in us) / len(us)
            col = int(u * t["cols"])
            row = int((1.0 - v) * t["rows"])
            idx = row * t["cols"] + col
            word = next((k for k, i in t["cells"].items() if i == idx), "?")
            n = (mw.to_3x3() @ p.normal).normalized()
            out.append({"word": word, "vertical": vert, "pos": c, "normal": n, "obj": ob.name, "face": p.index,
                        "district": DISTRICT_OF.get(_district(ob), _district(ob)), "w": math.sqrt(p.area / (4.0 if vert else 0.375))})
    return out


def fronts():
    """Every street front (see the header): [{kind, pos (on the street, at the front), out (unit, xy), width, z1, district, ...}]."""
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    res = []
    for ob in bpy.data.objects:
        if ob.type != "MESH" or ob.instance_type != "NONE" or not ob.data.materials:
            continue
        cname = _district(ob)
        if cname not in DISTRICT_OF or "_Arch" not in (ob.users_collection[0].name if ob.users_collection else ""):
            continue
        mats = {m.name for m in ob.data.materials if m}
        mw = ob.matrix_world
        if "O42_HullMid" in mats:
            for m, vs in _components(ob.data, {"O42_HullMid"}):
                vs = [mw @ v for v in vs]
                if len(vs) != 8:
                    continue
                c, along, w, t, z0, z1 = _flat_extent(vs)
                if t > 0.12 or z0 > 0.3 or z0 < -0.3 or not (2.5 < z1 - z0 < 4.5) or not (1.5 < w < 4.8):
                    continue
                kind = "door_shop" if w < 2.2 else ("door_lobby" if w < 3.8 else "door_hall")
                n = Vector((-along.y, along.x, 0))
                out = _outward(c, n, dg, sc)
                res.append({"kind": kind, "pos": Vector((c.x, c.y, z0)) + out * 0.2, "out": out, "width": w, "z1": z1,
                            "district": DISTRICT_OF[cname], "obj": ob.name})
        if "O42_Glass" in mats:
            for m, vs in _components(ob.data, {"O42_Glass"}):
                vs = [mw @ v for v in vs]
                if len(vs) != 8:
                    continue
                c, along, w, t, z0, z1 = _flat_extent(vs)
                if t > 0.15 or not (0.0 < z0 < 0.8) or not (3.0 < z1 - z0 < 4.4) or not (2.0 < w < 24.0):
                    continue
                n = Vector((-along.y, along.x, 0))
                out = _outward(c, n, dg, sc)
                res.append({"kind": "glass", "pos": Vector((c.x, c.y, 0.0)) + out * 0.25, "out": out, "width": w, "z0": z0, "z1": z1,
                            "along": along, "district": DISTRICT_OF[cname], "obj": ob.name})
    for ob in bpy.data.objects:
        n = ob.name
        p = ob.matrix_world.translation
        yaw_f = (ob.matrix_world.to_3x3() @ Vector((0, 1, 0)))
        yaw_f.z = 0
        if "_Register" in n and not n.startswith("Docks_"):
            res.append({"kind": "open", "pos": Vector((p.x, p.y, 0.0)), "facing": -yaw_f.normalized(), "district": DISTRICT_OF.get(_district(ob), ""),
                        "obj": n, "building": n.split("_Register")[0]})
        elif "_ShopDoor_" in n or n in ("Academy_Medical_Door_NoCol", "Civic_MedBay_Door_NoCol", "Civic_Embassy_Door_NoCol",
                                        "Civic_Council_Door_NoCol") or n.startswith("Docks_GarageDoor_"):
            kind = "spoke" if "_ShopDoor_" in n else "pack"
            res.append({"kind": kind, "pos": Vector((p.x, p.y, 0.0)), "out": yaw_f.normalized() * (-1 if kind == "spoke" else 1),
                        "district": DISTRICT_OF.get(_district(ob), ""), "obj": n})
    return res


def _js(v):
    if isinstance(v, Vector):
        return [round(x, 3) for x in v]
    if isinstance(v, dict):
        return {k: _js(x) for k, x in v.items()}
    if isinstance(v, list):
        return [_js(x) for x in v]
    return v


if __name__ == "__main__" and "--" in sys.argv:
    out = sys.argv[sys.argv.index("--") + 1]
    for c in bpy.data.collections:
        if c.name.startswith("RO_"):
            c.hide_viewport = True
    fr = fronts()
    ns = neon_signs()
    json.dump({"fronts": _js(fr), "neon": _js(ns)}, open(out, "w"), indent=0)
    from collections import Counter
    print("[o42_fronts]", Counter(f["kind"] for f in fr), "neon", len(ns), Counter(s["word"] for s in ns))
